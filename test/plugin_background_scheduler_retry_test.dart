import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_marketplace.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_store_service.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_background_scheduler.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_background_tasks.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_storage.dart';

const String _pluginId = 'org.demo.retry';

class _FailingTransport implements NetworkTransport {
  _FailingTransport(this.code);

  final String code;
  int calls = 0;

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    calls++;
    throw PluginFailure(code, '合成失败 $code');
  }
}

class _OkTransport implements NetworkTransport {
  int calls = 0;

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    calls++;
    return const TransportResponse(status: 200, body: 'ok');
  }
}

class _Store extends PluginStoreService {
  _Store(Directory rootDirectory, this.plugin)
    : super(rootDirectory: rootDirectory);

  final ExternalPlugin plugin;
  bool isInstalled = true;
  bool isEnabled = true;

  @override
  Future<List<InstalledPlugin>> listInstalled() async => isInstalled
      ? [
          InstalledPlugin(
            pluginId: plugin.manifest.id,
            activeVersion: plugin.manifest.version,
            enabled: isEnabled,
            versions: [plugin.manifest.version],
            previousVersion: null,
            source: null,
          ),
        ]
      : const [];

  @override
  Future<ExternalPlugin> describeInstalled(String pluginId) async {
    if (!isInstalled) {
      throw const MarketException('PLUGIN_NOT_INSTALLED', '插件已卸载');
    }
    return plugin;
  }
}

/// 在写入 running 状态后立即清理任务记录，模拟运行期间插件被卸载。
class _RevokingRegistry extends PluginBackgroundTaskRegistry {
  _RevokingRegistry({required super.dataDirProvider});

  bool revoked = false;

  @override
  Future<bool> write(
    PluginBackgroundTaskState task, {
    int? expectedGeneration,
  }) async {
    final accepted = await super.write(
      task,
      expectedGeneration: expectedGeneration,
    );
    if (!revoked && task.phase == PluginBackgroundTaskPhase.running) {
      revoked = true;
      await pruneToInstalled(const <String>{});
    }
    return accepted;
  }
}

Map<String, Object?> _requestFlow(String id) => {
  'id': id,
  'steps': [
    {
      'id': 'fetch',
      'op': 'request',
      'method': 'GET',
      'url': 'https://example.com/data',
      'responseType': 'text',
      'saveAs': 'body',
    },
  ],
};

ExternalPlugin _plugin({
  required List<Map<String, Object?>> contributes,
  Map<String, Map<String, Object?>> flows = const {},
  List<Map<String, Object?>> permissions = const [
    {
      'capability': 'network.request',
      'origins': ['https://example.com'],
    },
  ],
}) {
  final manifest = {
    'schemaVersion': 2,
    'id': _pluginId,
    'name': '后台重试',
    'description': 'background retry',
    'functionType': 'page',
    'category': 'tools',
    'version': '0.1.0',
    'hostRange': '>=1.0.0 <2.0.0',
    'license': 'MIT',
    'permissions': permissions,
    'dependencies': <Object?>[],
    'entry': {'flows': 'flows.json', 'views': 'views.json'},
    'contributes': contributes,
  };
  final flowDoc = {
    'schemaVersion': 2,
    'flows': {
      'preview': {
        'id': 'preview',
        'steps': [
          {'id': 's', 'op': 'set', 'value': 'ok', 'saveAs': 'status'},
        ],
      },
      ...flows,
    },
  };
  final views = {
    'schemaVersion': 2,
    'pages': {
      'home': {
        'title': '后台',
        'root': {'type': 'styledText', 'value': 'ok'},
      },
    },
  };
  return ExternalPlugin.fromJson(
    manifestSource: jsonEncode(manifest),
    flowsSource: jsonEncode(flowDoc),
    viewsSource: jsonEncode(views),
  );
}

/// Windows 上在途写入会短暂占用临时目录，逐次重试后放弃。
Future<void> _deleteTemp(Directory dir) async {
  for (var attempt = 0; attempt < 20; attempt++) {
    if (!await dir.exists()) return;
    try {
      await dir.delete(recursive: true);
      return;
    } catch (_) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }
}

Future<_Harness> _harness({
  required List<Map<String, Object?>> contributes,
  required List<String> flowIds,
  required NetworkTransport transport,
  required DateTime start,
  PluginBackgroundTaskRegistry Function(Directory dataDir)? registryBuilder,
}) async {
  final dataDir = await Directory.systemTemp.createTemp('plugin_retry_');
  final storeRoot = await Directory.systemTemp.createTemp('plugin_retry_s_');
  addTearDown(() async {
    await _deleteTemp(dataDir);
    await _deleteTemp(storeRoot);
  });
  final plugin = _plugin(
    contributes: contributes,
    flows: {for (final id in flowIds) id: _requestFlow(id)},
  );
  final store = _Store(storeRoot, plugin);
  await store.consentStore.rememberInstallConsent(
    pluginId: plugin.manifest.id,
    permissions: plugin.manifest.permissions,
  );
  return _Harness(
    dataDir: dataDir,
    store: store,
    plugin: plugin,
    storage: FilePluginStorage(
      Directory('${dataDir.path}${Platform.pathSeparator}plugin_state'),
    ),
    current: start,
    transport: transport,
    registryBuilder: registryBuilder,
  );
}

class _Harness {
  _Harness({
    required this.dataDir,
    required this.store,
    required this.plugin,
    required this.storage,
    required this.current,
    required this.transport,
    PluginBackgroundTaskRegistry Function(Directory dataDir)? registryBuilder,
  }) : _registryBuilder = registryBuilder;

  final PluginBackgroundTaskRegistry Function(Directory dataDir)?
  _registryBuilder;
  PluginBackgroundTaskRegistry? _registry;

  final Directory dataDir;
  final _Store store;
  final ExternalPlugin plugin;
  final PluginStorage storage;
  final NetworkTransport transport;
  DateTime current;

  PluginBackgroundTaskRegistry get tasks => _registry ??=
      (_registryBuilder ??
      (dataDir) => PluginBackgroundTaskRegistry(
        dataDirProvider: () => dataDir,
      ))(dataDir);

  PluginBackgroundScheduler scheduler({
    int maxRetryAttempts = PluginBackgroundScheduler.defaultMaxRetryAttempts,
    Duration tickInterval = const Duration(days: 1),
  }) => PluginBackgroundScheduler(
    storeProvider: () => store,
    transport: transport,
    dataDirProvider: () => dataDir,
    tickInterval: tickInterval,
    maxRetryAttempts: maxRetryAttempts,
    now: () => current,
    taskRegistry: tasks,
  );
}

Map<String, Object?> _sync({
  String id = 'light',
  String? mode,
  int interval = 30,
  Map<String, Object?> extra = const {},
}) => {
  'slot': 'background.sync',
  'flow': 'lightFlow',
  'view': 'home',
  'id': id,
  'mode': ?mode,
  'intervalMinutes': interval,
  ...extra,
};

void main() {
  test('轻量档位在先、全量间隔被抬到轻量间隔且缺省 mode 记作轻量', () async {
    final withBoth = _plugin(
      contributes: [
        _sync(id: 'light', mode: 'light', interval: 60),
        {
          'slot': 'background.sync',
          'flow': 'fullFlow',
          'view': 'home',
          'id': 'full',
          'mode': 'full',
          'intervalMinutes': 5,
        },
        {'slot': 'ui.page', 'flow': 'preview', 'view': 'home'},
      ],
      flows: {
        'lightFlow': _requestFlow('lightFlow'),
        'fullFlow': _requestFlow('fullFlow'),
      },
    );
    final routes = PluginBackgroundSyncRoute.fromManifest(withBoth);
    expect(routes.map((route) => route.id), ['light', 'full']);
    expect(routes.first.isFull, isFalse);
    expect(routes.last.isFull, isTrue);
    expect(routes.first.interval, const Duration(minutes: 60));
    expect(routes.last.interval, const Duration(minutes: 60));
    expect(
      routes.every(
        (route) =>
            route.maxRequests ==
            PluginBackgroundSyncRoute.backgroundDefaultMaxRequests,
      ),
      isTrue,
    );

    final legacy = PluginBackgroundSyncRoute.fromManifest(
      _plugin(
        contributes: [
          _sync(interval: 120),
          {'slot': 'ui.page', 'flow': 'preview', 'view': 'home'},
        ],
        flows: {'lightFlow': _requestFlow('lightFlow')},
      ),
    ).single;
    expect(legacy.mode, 'light');
    expect(legacy.isFull, isFalse);
    expect(legacy.interval, const Duration(minutes: 120));
  });

  test('轻量先跑，下一轮才轮到全量，各自记录档位时间', () async {
    final transport = _OkTransport();
    final harness = await _harness(
      contributes: [
        _sync(id: 'light', mode: 'light', interval: 30),
        {
          'slot': 'background.sync',
          'flow': 'fullFlow',
          'view': 'home',
          'id': 'full',
          'mode': 'full',
          'intervalMinutes': 1440,
        },
        {'slot': 'ui.page', 'flow': 'preview', 'view': 'home'},
      ],
      flowIds: const ['lightFlow', 'fullFlow'],
      transport: transport,
      start: DateTime.utc(2026, 12, 26, 8),
    );
    final scheduler = harness.scheduler();
    await scheduler.runDue();
    expect(transport.calls, 1);
    expect(
      await harness.storage.read(_pluginId, 'sync.light.last'),
      harness.current.toIso8601String(),
    );
    expect(await harness.storage.read(_pluginId, 'sync.full.last'), isNull);

    await scheduler.runDue();
    expect(transport.calls, 2);
    expect(
      await harness.storage.read(_pluginId, 'sync.full.last'),
      harness.current.toIso8601String(),
    );
    expect((await harness.tasks.read(_pluginId, 'full'))?.flowId, 'fullFlow');
  });

  test('网络类失败按 5 分钟起翻倍退避，退避未到不重跑', () async {
    final transport = _FailingTransport('SESSION_TRANSPORT_NETWORK');
    final harness = await _harness(
      contributes: [
        _sync(),
        {'slot': 'ui.page', 'flow': 'preview', 'view': 'home'},
      ],
      flowIds: const ['lightFlow'],
      transport: transport,
      start: DateTime.utc(2026, 12, 26, 9),
    );
    final scheduler = harness.scheduler();
    await scheduler.runDue();
    var task = await harness.tasks.read(_pluginId, 'light');
    expect(task?.phase, PluginBackgroundTaskPhase.failed);
    expect(task?.errorCode, 'SESSION_TRANSPORT_NETWORK');
    expect(task?.attempts, 1);
    expect(
      task?.nextAttemptAt,
      harness.current.add(const Duration(minutes: 5)),
    );

    harness.current = harness.current.add(const Duration(minutes: 4));
    await scheduler.runDue();
    expect(transport.calls, 1);

    harness.current = harness.current.add(const Duration(minutes: 1));
    await scheduler.runDue();
    expect(transport.calls, 2);
    task = await harness.tasks.read(_pluginId, 'light');
    expect(task?.attempts, 2);
    expect(
      task?.nextAttemptAt,
      harness.current.add(const Duration(minutes: 10)),
    );
  });

  test('非网络类失败不进入退避，等常规间隔再跑', () async {
    final transport = _FailingTransport('FLOW_RESPONSE_INVALID');
    final harness = await _harness(
      contributes: [
        _sync(interval: 30),
        {'slot': 'ui.page', 'flow': 'preview', 'view': 'home'},
      ],
      flowIds: const ['lightFlow'],
      transport: transport,
      start: DateTime.utc(2026, 12, 26, 10),
    );
    final scheduler = harness.scheduler();
    await scheduler.runDue();
    final task = await harness.tasks.read(_pluginId, 'light');
    expect(task?.phase, PluginBackgroundTaskPhase.failed);
    expect(task?.errorCode, 'FLOW_RESPONSE_INVALID');
    expect(task?.attempts, 1);
    expect(task?.nextAttemptAt, isNull);

    harness.current = harness.current.add(const Duration(minutes: 6));
    await scheduler.runDue();
    expect(transport.calls, 1);
    harness.current = harness.current.add(const Duration(minutes: 25));
    await scheduler.runDue();
    expect(transport.calls, 2);
  });

  test('重试次数有界，达到上限后回到常规间隔调度', () async {
    final transport = _FailingTransport('SESSION_TRANSPORT_TIMEOUT');
    final harness = await _harness(
      contributes: [
        _sync(interval: 30),
        {'slot': 'ui.page', 'flow': 'preview', 'view': 'home'},
      ],
      flowIds: const ['lightFlow'],
      transport: transport,
      start: DateTime.utc(2026, 12, 26, 11),
    );
    final bound = PluginBackgroundScheduler.defaultMaxRetryAttempts;
    await harness.tasks.write(
      PluginBackgroundTaskState(
        pluginId: _pluginId,
        taskId: 'light',
        flowId: 'lightFlow',
        phase: PluginBackgroundTaskPhase.failed,
        errorCode: 'SESSION_TRANSPORT_TIMEOUT',
        attempts: bound - 1,
        nextAttemptAt: harness.current,
        updatedAt: harness.current,
      ),
    );
    final scheduler = harness.scheduler();
    await scheduler.runDue();
    var task = await harness.tasks.read(_pluginId, 'light');
    expect(task?.attempts, bound);
    expect(task?.nextAttemptAt, isNull);

    harness.current = harness.current.add(const Duration(minutes: 10));
    await scheduler.runDue();
    expect(transport.calls, 1);
    harness.current = harness.current.add(const Duration(minutes: 21));
    await scheduler.runDue();
    expect(transport.calls, 2);
    task = await harness.tasks.read(_pluginId, 'light');
    expect(task?.attempts, bound + 1);
  });

  test('成功一次即清零 attempts 与 nextAttemptAt', () async {
    final transport = _OkTransport();
    final harness = await _harness(
      contributes: [
        _sync(),
        {'slot': 'ui.page', 'flow': 'preview', 'view': 'home'},
      ],
      flowIds: const ['lightFlow'],
      transport: transport,
      start: DateTime.utc(2026, 12, 26, 12),
    );
    await harness.tasks.write(
      PluginBackgroundTaskState(
        pluginId: _pluginId,
        taskId: 'light',
        flowId: 'lightFlow',
        phase: PluginBackgroundTaskPhase.failed,
        errorCode: 'SESSION_TRANSPORT_NETWORK',
        attempts: 3,
        nextAttemptAt: harness.current,
        updatedAt: harness.current,
      ),
    );
    await harness.scheduler().runDue();
    final task = await harness.tasks.read(_pluginId, 'light');
    expect(task?.phase, PluginBackgroundTaskPhase.succeeded);
    expect(task?.attempts, 0);
    expect(task?.nextAttemptAt, isNull);
    expect(await harness.storage.read(_pluginId, 'sync.light.status'), 'ok');
    expect(await harness.storage.read(_pluginId, 'sync.light.error'), isNull);
  });

  test('停用插件的任务记录随调度清理，且不再运行其流程', () async {
    final transport = _OkTransport();
    final harness = await _harness(
      contributes: [
        _sync(),
        {'slot': 'ui.page', 'flow': 'preview', 'view': 'home'},
      ],
      flowIds: const ['lightFlow'],
      transport: transport,
      start: DateTime.utc(2026, 12, 26, 13),
    );
    await harness.tasks.write(
      PluginBackgroundTaskState(
        pluginId: _pluginId,
        taskId: 'light',
        flowId: 'lightFlow',
        phase: PluginBackgroundTaskPhase.succeeded,
        updatedAt: harness.current,
      ),
    );
    harness.store.isEnabled = false;
    final scheduler = harness.scheduler();
    await scheduler.runDue();
    expect(await harness.tasks.read(_pluginId, 'light'), isNull);
    expect(transport.calls, 0);

    harness.store.isInstalled = false;
    await scheduler.runDue();
    expect(await harness.tasks.list(), isEmpty);
  });

  test('运行期间插件被清理时丢弃过期写回，不复活任务记录', () async {
    final transport = _OkTransport();
    final harness = await _harness(
      contributes: [
        _sync(),
        {'slot': 'ui.page', 'flow': 'preview', 'view': 'home'},
      ],
      flowIds: const ['lightFlow'],
      transport: transport,
      start: DateTime.utc(2026, 12, 26, 14),
      registryBuilder: (dataDir) =>
          _RevokingRegistry(dataDirProvider: () => dataDir),
    );
    final revoking = harness.tasks as _RevokingRegistry;
    await harness.scheduler().runDue();
    expect(revoking.revoked, isTrue);
    expect(transport.calls, 1);
    expect(await harness.tasks.read(_pluginId, 'light'), isNull);
    expect(await harness.storage.read(_pluginId, 'sync.light.status'), isNull);
    expect(await harness.storage.read(_pluginId, 'sync.light.last'), isNull);
    final reloaded = await PluginBackgroundTaskRegistry(
      dataDirProvider: () => harness.dataDir,
    ).list();
    expect(reloaded, isEmpty);
  });

  test('任务代次变化后旧代次写回被拒绝', () async {
    final dir = await Directory.systemTemp.createTemp('plugin_gen_');
    addTearDown(() async {
      await _deleteTemp(dir);
    });
    final registry = PluginBackgroundTaskRegistry(dataDirProvider: () => dir);
    final stamp = DateTime.utc(2026, 12, 26, 15);
    final task = PluginBackgroundTaskState(
      pluginId: _pluginId,
      taskId: 'light',
      flowId: 'lightFlow',
      phase: PluginBackgroundTaskPhase.running,
      updatedAt: stamp,
    );
    final generation = registry.generationOf(_pluginId, 'light');
    expect(await registry.write(task, expectedGeneration: generation), isTrue);
    expect(registry.generationOf(_pluginId, 'light'), generation);
    await registry.pruneToInstalled(const <String>{});
    expect(registry.generationOf(_pluginId, 'light'), generation + 1);
    final stale = await registry.write(
      task.copyWith(phase: PluginBackgroundTaskPhase.succeeded),
      expectedGeneration: generation,
    );
    expect(stale, isFalse);
    expect(await registry.read(_pluginId, 'light'), isNull);
  });

  test('stop 后不再持有订阅与定时器，商店变化不再触发清理', () async {
    final transport = _OkTransport();
    final harness = await _harness(
      contributes: [
        _sync(interval: 120),
        {'slot': 'ui.page', 'flow': 'preview', 'view': 'home'},
      ],
      flowIds: const ['lightFlow'],
      transport: transport,
      start: DateTime.utc(2026, 12, 26, 16),
    );
    final scheduler = harness.scheduler(
      tickInterval: const Duration(milliseconds: 20),
    );
    scheduler.start();
    expect(scheduler.running, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    final callsWhileRunning = transport.calls;
    expect(callsWhileRunning, greaterThanOrEqualTo(1));
    scheduler.stop();
    expect(scheduler.running, isFalse);

    await harness.tasks.write(
      PluginBackgroundTaskState(
        pluginId: 'org.gone.plugin',
        taskId: 'light',
        flowId: 'lightFlow',
        phase: PluginBackgroundTaskPhase.succeeded,
        updatedAt: harness.current,
      ),
    );
    harness.store.isEnabled = false;
    harness.store.revision.value++;
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(await harness.tasks.read('org.gone.plugin', 'light'), isNotNull);

    scheduler.start();
    expect(scheduler.running, isTrue);
    scheduler.stop();
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });
}
