/// 外部插件 v2 后台同步调度器：按 background.sync 贡献周期运行只读 flow，
/// 不直接写保险库；仅把运行时间/状态记录在插件私有存储中。
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import '../marketplace/plugin_store_service.dart';
import '../marketplace/plugin_marketplace.dart';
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

  /// 全量任务间隔不得短于轻量，避免高开销流程频繁触发；
  /// 声明更短时按轻量档位的最小间隔抬升。
  static List<PluginBackgroundSyncRoute> fromManifest(
    ExternalPlugin plugin, {
    int defaultIntervalMinutes = 30,
  }) {
    final routes = <PluginBackgroundSyncRoute>[];
    final seen = <String>{};
    for (final c in plugin.manifest.contributes) {
      if (c.slot != 'background.sync' || c.id == null) continue;
      final flow = c.flow;
      if (flow == null) continue;
      if (!seen.add(c.id!)) continue;
      routes.add(
        PluginBackgroundSyncRoute(
          id: c.id!,
          flow: flow,
          mode: c.mode ?? 'light',
          interval: Duration(
            minutes: c.intervalMinutes ?? defaultIntervalMinutes,
          ),
          maxRequests: c.maxRequests ?? backgroundDefaultMaxRequests,
        ),
      );
    }
    final lightFloor =
        routes
            .where((route) => !route.isFull)
            .fold<Duration?>(
              null,
              (floor, route) => floor == null || route.interval < floor
                  ? route.interval
                  : floor,
            ) ??
        Duration(minutes: defaultIntervalMinutes);
    return List.unmodifiable([
      for (final route in routes)
        if (route.isFull && route.interval < lightFloor)
          PluginBackgroundSyncRoute(
            id: route.id,
            flow: route.flow,
            mode: route.mode,
            interval: lightFloor,
            maxRequests: route.maxRequests,
          )
        else
          route,
    ]);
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
    this.maxRetryAttempts = defaultMaxRetryAttempts,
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

  /// 连续失败的重试上限；达到后不再退避重试，回到常规间隔。
  final int maxRetryAttempts;

  /// 宿主注入的只读上下文（如 `activeSemesterId`）；为空时流程只拿到插件存储。
  final Map<String, Object?> Function(String pluginId)? hostContext;
  final DateTime Function() now;
  final PluginBackgroundTaskRegistry taskRegistry;
  final void Function(PluginBackgroundTaskState task)? onTaskStateChanged;

  /// 可重试错误码：仅网络/传输类瞬时故障，其余失败按常规间隔等待。
  static const Set<String> retryableErrorCodes = {
    'SESSION_TRANSPORT_NETWORK',
    'SESSION_TRANSPORT_TIMEOUT',
    'SESSION_TRANSPORT_HTTP',
    'SESSION_TRANSPORT_TLS',
    'TRANSPORT_ERROR',
    'FLOW_HTTP_STATUS',
    'TASK_INTERRUPTED',
  };

  static const int defaultMaxRetryAttempts = 8;

  Timer? _timer;
  bool _ticking = false;
  int _lifecycle = 0;
  PluginStorage? _memoryFallback;
  PluginStoreService? _watchedStore;
  void Function()? _revisionListener;

  bool get running => _timer != null;

  void start() {
    if (_timer != null) return;
    _lifecycle++;
    _watchStoreRevision();
    final lifecycle = _lifecycle;
    _timer = Timer.periodic(tickInterval, (_) {
      if (_timer == null) return;
      unawaited(_runDue(lifecycle));
    });
    unawaited(_runDue(lifecycle));
  }

  void stop() {
    _lifecycle++;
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

  /// 按当前已安装且启用的插件清理任务记录；
  /// 停用与卸载都会清掉对应记录，宿主可主动调用。
  Future<void> pruneTasksForInstalled() async {
    final store = storeProvider();
    if (store == null) return;
    final installed = await store.listInstalled();
    await taskRegistry.pruneToInstalled(enabledPluginIds(installed));
  }

  /// 只保留安装且启用的插件；停用插件的任务记录随下一轮调度清理。
  static Set<String> enabledPluginIds(Iterable<InstalledPlugin> installed) => {
    for (final item in installed)
      if (item.enabled) item.pluginId,
  };

  static bool isRetryableError(String? code) =>
      code != null && retryableErrorCodes.contains(code);

  /// 仅网络类失败且未达上限时退避重试，其余返回空表示按常规间隔调度。
  DateTime? _nextAttemptFor({
    required DateTime current,
    required String errorCode,
    required int attempts,
  }) {
    if (!isRetryableError(errorCode)) return null;
    if (attempts <= 0 || attempts >= maxRetryAttempts) return null;
    return current.add(_retryDelay(attempts));
  }

  PluginStorage _storage() {
    final dir = dataDirProvider();
    if (dir == null) return _memoryFallback ??= MemoryPluginStorage();
    return FilePluginStorage(
      Directory('${dir.path}${Platform.pathSeparator}plugin_state'),
    );
  }

  /// 写回任务状态；插件在运行期间被清理时返回 false，调用方据此丢弃过期写回。
  Future<bool> _record(
    PluginBackgroundTaskState task, {
    int? generation,
  }) async {
    var accepted = false;
    try {
      accepted = await taskRegistry.write(task, expectedGeneration: generation);
    } catch (_) {
      // 状态登记失败不应中断后台同步本身。
      accepted = false;
    }
    if (!accepted) return false;
    try {
      onTaskStateChanged?.call(task);
    } catch (_) {
      // 观察者异常不得影响调度。
    }
    return true;
  }

  Future<void> _markSuccess({
    required PluginStorage storage,
    required String pluginId,
    required String keyBase,
    required DateTime current,
  }) async {
    await storage.write(pluginId, '$keyBase.last', current.toIso8601String());
    await storage.write(pluginId, '$keyBase.status', 'ok');
    await storage.remove(pluginId, '$keyBase.error');
  }

  Future<void> _markFailure({
    required PluginStorage storage,
    required String pluginId,
    required String keyBase,
    required DateTime current,
    required PluginBackgroundTaskState live,
    required String errorCode,
    required int generation,
  }) async {
    final stamp = now().toUtc();
    final attempts = live.attempts + 1;
    final failed = live.copyWith(
      phase: PluginBackgroundTaskPhase.failed,
      errorCode: errorCode,
      attempts: attempts,
      nextAttemptAt: _nextAttemptFor(
        current: stamp,
        errorCode: errorCode,
        attempts: attempts,
      ),
      finishedAt: stamp,
      updatedAt: stamp,
    );
    if (!await _record(failed, generation: generation)) return;
    await storage.write(pluginId, '$keyBase.last', current.toIso8601String());
    await storage.write(pluginId, '$keyBase.status', 'error');
    await storage.write(pluginId, '$keyBase.error', errorCode);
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
  Future<void> runDue() => _runDue(null);

  bool _isLifecycleActive(int? lifecycle) =>
      lifecycle == null || lifecycle == _lifecycle;

  Future<void> _runDue(int? lifecycle) async {
    if (_ticking) return;
    _ticking = true;
    try {
      if (!_isLifecycleActive(lifecycle)) return;
      _watchStoreRevision();
      final store = storeProvider();
      if (store == null) return;
      final installed = await store.listInstalled();
      // stop 后不再执行本轮的清理与新任务，避免 dispose 后继续改动任务记录。
      if (!_isLifecycleActive(lifecycle)) return;
      try {
        await taskRegistry.pruneToInstalled(enabledPluginIds(installed));
      } catch (_) {
        // 残留清理失败不阻断本轮调度。
      }
      if (!_isLifecycleActive(lifecycle)) return;
      final storage = _storage();
      final current = now().toUtc();
      for (final item in installed.where((p) => p.enabled)) {
        if (!_isLifecycleActive(lifecycle)) return;
        final ExternalPlugin plugin;
        try {
          plugin = await store.describeInstalled(item.pluginId);
        } catch (_) {
          continue;
        }
        if (!_isLifecycleActive(lifecycle)) return;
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
        final due = <({PluginBackgroundSyncRoute route, int generation})>[];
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
          final generation = taskRegistry.generationOf(item.pluginId, route.id);
          if (previous?.phase == PluginBackgroundTaskPhase.running) {
            final interrupted = previous!.copyWith(
              phase: PluginBackgroundTaskPhase.failed,
              errorCode: 'TASK_INTERRUPTED',
              finishedAt: current,
              updatedAt: current,
            );
            await _record(interrupted, generation: generation);
          }
          due.add((route: route, generation: generation));
        }
        if (due.isEmpty) continue;
        // 每插件每轮只跑一个到期档位，轻量优先。
        final selected = due.firstWhere(
          (candidate) => !candidate.route.isFull,
          orElse: () => due.first,
        );
        if (!_isLifecycleActive(lifecycle)) return;
        await _runRoute(
          pluginId: item.pluginId,
          plugin: plugin,
          route: selected.route,
          storage: storage,
          current: current,
          generation: selected.generation,
          lifecycle: lifecycle,
        );
      }
    } finally {
      _ticking = false;
    }
  }

  Future<void> _runRoute({
    required String pluginId,
    required ExternalPlugin plugin,
    required PluginBackgroundSyncRoute route,
    required PluginStorage storage,
    required DateTime current,
    required int generation,
    required int? lifecycle,
  }) async {
    final keyBase = 'sync.${route.id}';
    final previous = await taskRegistry.read(pluginId, route.id);
    if (!_isLifecycleActive(lifecycle)) return;
    var live = PluginBackgroundTaskState(
      pluginId: pluginId,
      taskId: route.id,
      flowId: route.flow,
      phase: PluginBackgroundTaskPhase.running,
      attempts: previous?.attempts ?? 0,
      startedAt: current,
      updatedAt: current,
    );
    await _record(live, generation: generation);
    try {
      Map<String, Object?>? initialVars;
      final contextReader = hostContext;
      if (contextReader != null) {
        try {
          initialVars = Map.unmodifiable(contextReader(pluginId));
        } catch (_) {
          initialVars = null;
        }
      }
      final broker = HostBroker(
        transport: transport,
        grants: {
          plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
        },
        storage: storage,
      );
      await plugin.runFlow(
        route.flow,
        broker: broker,
        prompts: (_) async =>
            throw const PluginFailure('FLOW_PROMPT_UNSUPPORTED', '后台同步不支持交互表单'),
        maxRequests: route.maxRequests,
        initialVars: initialVars,
        onStep: (completed, total, stepId) async {
          live = live.copyWith(
            completedSteps: completed,
            totalSteps: total,
            currentStep: stepId,
            updatedAt: now().toUtc(),
          );
          await _record(live, generation: generation);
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
      if (!await _record(finished, generation: generation)) return;
      await _markSuccess(
        storage: storage,
        pluginId: pluginId,
        keyBase: keyBase,
        current: current,
      );
    } on PluginFailure catch (e) {
      await _markFailure(
        storage: storage,
        pluginId: pluginId,
        keyBase: keyBase,
        current: current,
        live: live,
        errorCode: e.code,
        generation: generation,
      );
    } catch (_) {
      await _markFailure(
        storage: storage,
        pluginId: pluginId,
        keyBase: keyBase,
        current: current,
        live: live,
        errorCode: 'TASK_FAILED',
        generation: generation,
      );
    }
  }
}
