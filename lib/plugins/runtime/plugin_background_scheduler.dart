/// 外部插件 v2 后台同步调度器：按 background.sync 贡献周期运行只读 flow，
/// 不直接写保险库；仅把运行时间/状态记录在插件私有存储中。
library;

import 'dart:async';
import 'dart:io';

import '../marketplace/plugin_store_service.dart';
import 'external_plugin.dart';
import 'host_broker.dart';
import 'plugin_background_tasks.dart';
import 'plugin_manifest.dart';
import 'plugin_storage.dart';

class PluginBackgroundScheduler {
  PluginBackgroundScheduler({
    required this.storeProvider,
    required this.transport,
    required this.dataDirProvider,
    this.tickInterval = const Duration(minutes: 1),
    this.defaultIntervalMinutes = 30,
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
  final DateTime Function() now;
  final PluginBackgroundTaskRegistry taskRegistry;
  final void Function(PluginBackgroundTaskState task)? onTaskStateChanged;
  Timer? _timer;
  bool _ticking = false;
  PluginStorage? _memoryFallback;

  bool get running => _timer != null;

  void start() {
    if (_timer != null) return;
    _timer = Timer.periodic(tickInterval, (_) => unawaited(runDue()));
    unawaited(runDue());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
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

  /// 扫描当前启用插件，只运行到期的 background.sync 任务。
  Future<void> runDue() async {
    if (_ticking) return;
    _ticking = true;
    try {
      final store = storeProvider();
      if (store == null) return;
      final installed = await store.listInstalled();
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
        for (final c in plugin.manifest.contributes) {
          if (c.slot != 'background.sync' || c.id == null) continue;
          final keyBase = 'sync.${c.id}';
          final lastRaw = await storage.read(item.pluginId, '$keyBase.last');
          final last = lastRaw is String ? DateTime.tryParse(lastRaw) : null;
          final interval = Duration(
            minutes: c.intervalMinutes ?? defaultIntervalMinutes,
          );
          if (last != null && current.difference(last) < interval) continue;
          final previous = await taskRegistry.read(item.pluginId, c.id!);
          if (previous?.phase == PluginBackgroundTaskPhase.running) {
            final interrupted = previous!.copyWith(
              phase: PluginBackgroundTaskPhase.failed,
              errorCode: 'TASK_INTERRUPTED',
              finishedAt: current,
              updatedAt: current,
            );
            await _record(interrupted);
          }
          var live = PluginBackgroundTaskState(
            pluginId: item.pluginId,
            taskId: c.id!,
            flowId: c.flow,
            phase: PluginBackgroundTaskPhase.running,
            startedAt: current,
            updatedAt: current,
          );
          await _record(live);
          try {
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
              maxRequests: 8,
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
            final failed = live.copyWith(
              phase: PluginBackgroundTaskPhase.failed,
              errorCode: e.code,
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
            final failed = live.copyWith(
              phase: PluginBackgroundTaskPhase.failed,
              errorCode: 'TASK_FAILED',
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
