/// 外部插件 v2 后台同步调度器：按 background.sync 贡献周期运行只读 flow，
/// 不直接写保险库；仅把运行时间/状态记录在插件私有存储中。
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import '../marketplace/plugin_store_service.dart';
import 'external_plugin.dart';
import 'host_broker.dart';
import 'plugin_background_tasks.dart';
import 'plugin_manifest.dart';
import 'plugin_storage.dart';

/// 后台同步档位：`light` 走轻量流程，`full` 走全量流程。
class PluginBackgroundSyncRoute {
  const PluginBackgroundSyncRoute({
    required this.id,
    required this.flow,
    required this.mode,
    required this.interval,
    required this.maxRequests,
  });

  final String id;
  final String flow;
  final String mode;
  final Duration interval;

  /// 该档位单轮允许的 HTTP 请求数；未声明按宿主默认 8。
  final int maxRequests;

  bool get isFull => mode == 'full';

  /// 全量任务间隔不得短于轻量，避免高开销流程频繁触发。
  static List<PluginBackgroundSyncRoute> fromManifest(
    ExternalPlugin plugin, {
    int defaultIntervalMinutes = 30,
  }) {
    final routes = <PluginBackgroundSyncRoute>[];
    final seen = <String>{};
    for (final c in plugin.manifest.contributes) {
      if (c.slot != 'background.sync' || c.id == null) continue;
      if (!seen.add(c.id!)) continue;
      routes.add(
        PluginBackgroundSyncRoute(
          id: c.id!,
          flow: c.flow,
          mode: c.mode ?? 'light',
          interval: Duration(
            minutes: c.intervalMinutes ?? defaultIntervalMinutes,
          ),
          maxRequests: c.maxRequests ?? backgroundDefaultMaxRequests,
        ),
      );
    }
    return List.unmodifiable(routes);
  }

  /// 插件未显式声明预算时的默认单轮请求上限。
  static const int backgroundDefaultMaxRequests = 8;
}

class PluginBackgroundScheduler {
  PluginBackgroundScheduler({
    required this.storeProvider,
    required this.transport,
    required this.dataDirProvider,
    this.tickInterval = const Duration(minutes: 1),
    this.defaultIntervalMinutes = 30,
    this.retryBaseDelay = const Duration(minutes: 5),
    this.retryMaxDelay = const Duration(minutes: 60),
    this.hostContext,
    this.now = DateTime.now,
    PluginBackgroundTaskRegistry? taskRegistry,
    this.onTaskStateChanged,
  }) : taskRegistry =
           taskRegistry ??
           PluginBackgroundTaskRegistry(dataDirProvider: dataDirProvider);

  final PluginStoreService? Function() storeProvider;
  final NetworkTransport transport;
  final Directory? Function() dataDirProvider;
  final Duration tickInterval;
  final int defaultIntervalMinutes;
  final Duration retryBaseDelay;
  final Duration retryMaxDelay;

  /// 宿主注入的只读上下文（如 `activeSemesterId`）；为空时流程只拿到插件存储。
  final Map<String, Object?> Function(String pluginId)? hostContext;
  final DateTime Function() now;
  final PluginBackgroundTaskRegistry taskRegistry;
  final void Function(PluginBackgroundTaskState task)? onTaskStateChanged;
  Timer? _timer;
  bool _ticking = false;
  PluginStorage? _memoryFallback;
  PluginStoreService? _watchedStore;
  void Function()? _revisionListener;

  bool get running => _timer != null;

  void start() {
    if (_timer != null) return;
    _watchStoreRevision();
    _timer = Timer.periodic(tickInterval, (_) => unawaited(runDue()));
    unawaited(runDue());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _detachStoreRevision();
  }

  /// 插件商店发生安装/卸载/回滚/授权变化时立即收敛任务记录，
  /// 不依赖下一轮调度的 `pruneToInstalled` 兜底。
  void _watchStoreRevision() {
    final store = storeProvider();
    if (identical(store, _watchedStore)) return;
    _detachStoreRevision();
    _watchedStore = store;
    if (store == null) return;
    void listener() {
      unawaited(_pruneQuietly());
    }

    _revisionListener = listener;
    store.revision.addListener(listener);
  }

  void _detachStoreRevision() {
    final listener = _revisionListener;
    if (listener != null) {
      try {
        _watchedStore?.revision.removeListener(listener);
      } catch (_) {
        // 观察者解绑失败不影响调度器本身。
      }
    }
    _revisionListener = null;
    _watchedStore = null;
  }

  Future<void> _pruneQuietly() async {
    try {
      await pruneTasksForInstalled();
    } catch (_) {
      // 商店不可读时保留记录，下一轮调度会再试。
    }
  }

  /// 按当前已安装插件集合清理任务记录；宿主可在卸载后主动调用。
  Future<void> pruneTasksForInstalled() async {
    final store = storeProvider();
    if (store == null) return;
    final installed = await store.listInstalled();
    await taskRegistry.pruneToInstalled(
      installed.map((plugin) => plugin.pluginId).toSet(),
    );
  }

  PluginStorage _storage() {
    final dir = dataDirProvider();
    if (dir == null) return _memoryFallback ??= MemoryPluginStorage();
    return FilePluginStorage(
      Directory('${dir.path}${Platform.pathSeparator}plugin_state'),
    );
  }

  Future<void> _record(PluginBackgroundTaskState task) async {
    try {
      await taskRegistry.write(task);
    } catch (_) {
      // 状态登记失败不应中断后台同步本身。
    }
    try {
      onTaskStateChanged?.call(task);
    } catch (_) {
      // 观察者异常不得影响调度。
    }
  }

  /// 到期判定：失败后退避优先，退避到点即重试，其余按常规间隔。
  bool _isDue({
    required DateTime current,
    required DateTime? last,
    required Duration interval,
    required PluginBackgroundTaskState? previous,
  }) {
    final retryAt = previous?.nextAttemptAt;
    if (previous?.phase == PluginBackgroundTaskPhase.failed &&
        retryAt != null) {
      return !retryAt.isAfter(current);
    }
    if (last == null) return true;
    return current.difference(last) >= interval;
  }

  /// 指数退避：5 分钟起步，每次翻倍，上限 60 分钟。
  Duration _retryDelay(int attempts) {
    if (attempts <= 0) return Duration.zero;
    final exponent = math.min(attempts - 1, 8);
    final seconds = retryBaseDelay.inSeconds * math.pow(2, exponent);
    final capped = math.min(
      seconds.toDouble(),
      retryMaxDelay.inSeconds.toDouble(),
    );
    return Duration(seconds: capped.round());
  }

  /// 扫描当前启用插件，只运行到期的 background.sync 任务。
  Future<void> runDue() async {
    if (_ticking) return;
    _ticking = true;
    try {
      _watchStoreRevision();
      final store = storeProvider();
      if (store == null) return;
      final installed = await store.listInstalled();
      try {
        await taskRegistry.pruneToInstalled(
          installed.map((plugin) => plugin.pluginId).toSet(),
        );
      } catch (_) {
        // 残留清理失败不阻断本轮调度。
      }
      final storage = _storage();
      final current = now().toUtc();
      for (final item in installed.where((p) => p.enabled)) {
        final ExternalPlugin plugin;
        try {
          plugin = await store.describeInstalled(item.pluginId);
        } catch (_) {
          continue;
        }
        final permissions = plugin.manifest.permissions;
        if (permissions.isNotEmpty) {
          var authorized = false;
          try {
            authorized = await store.consentStore.hasRuntimeAuthorization(
              pluginId: item.pluginId,
              publisherKeyId: plugin.publisherKeyId,
              source: plugin.source,
              permissions: permissions,
            );
          } catch (_) {
            authorized = false;
          }
          if (!authorized) continue;
        }
        final routes = PluginBackgroundSyncRoute.fromManifest(
          plugin,
          defaultIntervalMinutes: defaultIntervalMinutes,
        );
        final due = <PluginBackgroundSyncRoute>[];
        for (final route in routes) {
          final keyBase = 'sync.${route.id}';
          final lastRaw = await storage.read(item.pluginId, '$keyBase.last');
          final last = lastRaw is String ? DateTime.tryParse(lastRaw) : null;
          final previous = await taskRegistry.read(item.pluginId, route.id);
          if (!_isDue(
            current: current,
            last: last,
            interval: route.interval,
            previous: previous,
          )) {
            continue;
          }
          if (previous?.phase == PluginBackgroundTaskPhase.running) {
            final interrupted = previous!.copyWith(
              phase: PluginBackgroundTaskPhase.failed,
              errorCode: 'TASK_INTERRUPTED',
              finishedAt: current,
              updatedAt: current,
            );
            await _record(interrupted);
          }
          due.add(route);
        }
        if (due.isEmpty) continue;
        due.sort((a, b) {
          if (a.isFull == b.isFull) return 0;
          return a.isFull ? 1 : -1;
        });
        final c = due.first;
        final keyBase = 'sync.${c.id}';
        {
          final previous = await taskRegistry.read(item.pluginId, c.id);
          var live = PluginBackgroundTaskState(
            pluginId: item.pluginId,
            taskId: c.id,
            flowId: c.flow,
            phase: PluginBackgroundTaskPhase.running,
            attempts: previous?.attempts ?? 0,
            startedAt: current,
            updatedAt: current,
          );
          await _record(live);
          try {
            Map<String, Object?>? initialVars;
            final contextReader = hostContext;
            if (contextReader != null) {
              try {
                initialVars = Map.unmodifiable(contextReader(item.pluginId));
              } catch (_) {
                initialVars = null;
              }
            }
            final broker = HostBroker(
              transport: transport,
              grants: {
                plugin.manifest.id: PluginGrant.fromManifestApproved(
                  plugin.manifest,
                ),
              },
              storage: storage,
            );
            await plugin.runFlow(
              c.flow,
              broker: broker,
              prompts: (_) async => throw const PluginFailure(
                'FLOW_PROMPT_UNSUPPORTED',
                '后台同步不支持交互表单',
              ),
              maxRequests: c.maxRequests,
              initialVars: initialVars,
              onStep: (completed, total, stepId) async {
                live = live.copyWith(
                  completedSteps: completed,
                  totalSteps: total,
                  currentStep: stepId,
                  updatedAt: now().toUtc(),
                );
                await _record(live);
              },
            );
            final finished = live.copyWith(
              phase: PluginBackgroundTaskPhase.succeeded,
              completedSteps: live.totalSteps,
              currentStep: '',
              errorCode: null,
              attempts: 0,
              nextAttemptAt: null,
              finishedAt: now().toUtc(),
              updatedAt: now().toUtc(),
            );
            await _record(finished);
            await storage.write(
              item.pluginId,
              '$keyBase.last',
              current.toIso8601String(),
            );
            await storage.write(item.pluginId, '$keyBase.status', 'ok');
            await storage.remove(item.pluginId, '$keyBase.error');
          } on PluginFailure catch (e) {
            final attempts = live.attempts + 1;
            final failed = live.copyWith(
              phase: PluginBackgroundTaskPhase.failed,
              errorCode: e.code,
              attempts: attempts,
              nextAttemptAt: now().toUtc().add(_retryDelay(attempts)),
              finishedAt: now().toUtc(),
              updatedAt: now().toUtc(),
            );
            await _record(failed);
            await storage.write(
              item.pluginId,
              '$keyBase.last',
              current.toIso8601String(),
            );
            await storage.write(item.pluginId, '$keyBase.status', 'error');
            await storage.write(item.pluginId, '$keyBase.error', e.code);
          } catch (_) {
            final attempts = live.attempts + 1;
            final failed = live.copyWith(
              phase: PluginBackgroundTaskPhase.failed,
              errorCode: 'TASK_FAILED',
              attempts: attempts,
              nextAttemptAt: now().toUtc().add(_retryDelay(attempts)),
              finishedAt: now().toUtc(),
              updatedAt: now().toUtc(),
            );
            await _record(failed);
            await storage.write(
              item.pluginId,
              '$keyBase.last',
              current.toIso8601String(),
            );
            await storage.write(item.pluginId, '$keyBase.status', 'error');
            await storage.write(item.pluginId, '$keyBase.error', 'TASK_FAILED');
          }
        }
      }
    } finally {
      _ticking = false;
    }
  }
}
