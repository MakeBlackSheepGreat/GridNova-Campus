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

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) =>
      throw StateError('unused');
}

class _FailingTransport implements NetworkTransport {
  int calls = 0;

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    calls++;
    throw const PluginFailure('SESSION_TRANSPORT_NETWORK', '会话网络连接失败');
  }
}

class _Store extends PluginStoreService {
  _Store(Directory rootDirectory, this.plugin)
    : super(rootDirectory: rootDirectory);
  final ExternalPlugin plugin;
  @override
  Future<List<InstalledPlugin>> listInstalled() async => [
    InstalledPlugin(
      pluginId: plugin.manifest.id,
      activeVersion: plugin.manifest.version,
      enabled: true,
      versions: [plugin.manifest.version],
      previousVersion: null,
      source: null,
    ),
  ];
  @override
  Future<ExternalPlugin> describeInstalled(String pluginId) async => plugin;
}

void main() {
  test('后台同步按 intervalMinutes 到期运行只读 flow，并把状态写入插件隔离存储', () async {
    final dir = await Directory.systemTemp.createTemp('plugin_bg_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final manifest = {
      'schemaVersion': 2,
      'id': 'org.demo.bg',
      'name': '后台演示',
      'description': 'background sync',
      'functionType': 'page',
      'category': 'tools',
      'version': '0.1.0',
      'hostRange': '>=1.0.0 <2.0.0',
      'license': 'MIT',
      'permissions': [
        {'capability': 'storage.plugin', 'origins': <Object?>[]},
      ],
      'dependencies': <Object?>[],
      'entry': {'flows': 'flows.json', 'views': 'views.json'},
      'contributes': [
        {
          'slot': 'background.sync',
          'flow': 'bg',
          'view': 'home',
          'id': 'daily-check',
          'label': '后台检查',
          'intervalMinutes': 30,
        },
        {'slot': 'ui.page', 'flow': 'preview', 'view': 'home'},
      ],
    };
    final flows = {
      'schemaVersion': 2,
      'flows': {
        'preview': {
          'id': 'preview',
          'steps': [
            {'id': 's', 'op': 'set', 'value': 'ok', 'saveAs': 'status'},
          ],
        },
        'bg': {
          'id': 'bg',
          'steps': [
            {'id': 'v', 'op': 'set', 'value': 'done', 'saveAs': 'result'},
            {
              'id': 'w',
              'op': 'storage_write',
              'key': 'lastResult',
              'input': 'result',
            },
          ],
        },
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
    final plugin = ExternalPlugin.fromJson(
      manifestSource: jsonEncode(manifest),
      flowsSource: jsonEncode(flows),
      viewsSource: jsonEncode(views),
    );
    var current = DateTime.utc(2026, 12, 23, 10);
    final storeRoot = await Directory.systemTemp.createTemp('plugin_bg_store_');
    addTearDown(() async {
      if (await storeRoot.exists()) await storeRoot.delete(recursive: true);
    });
    final store = _Store(storeRoot, plugin);
    await store.consentStore.rememberInstallConsent(
      pluginId: plugin.manifest.id,
      permissions: plugin.manifest.permissions,
    );
    final states = <PluginBackgroundTaskState>[];
    final scheduler = PluginBackgroundScheduler(
      storeProvider: () => store,
      transport: _NoTransport(),
      dataDirProvider: () => dir,
      tickInterval: const Duration(days: 1),
      now: () => current,
      onTaskStateChanged: states.add,
    );
    await scheduler.runDue();
    final storage = FilePluginStorage(
      Directory('${dir.path}${Platform.pathSeparator}plugin_state'),
    );
    expect(await storage.read('org.demo.bg', 'sync.daily-check.status'), 'ok');
    expect(
      await storage.read('org.demo.bg', 'sync.daily-check.last'),
      current.toIso8601String(),
    );
    expect(await storage.read('org.demo.bg', 'lastResult'), 'done');
    expect(
      states.any(
        (state) =>
            state.phase == PluginBackgroundTaskPhase.running &&
            state.currentStep == 'v' &&
            state.completedSteps == 0 &&
            state.totalSteps == 2,
      ),
      isTrue,
    );
    expect(
      states.any(
        (state) =>
            state.phase == PluginBackgroundTaskPhase.running &&
            state.currentStep == 'w' &&
            state.completedSteps == 1 &&
            state.totalSteps == 2 &&
            state.progress == 0.5,
      ),
      isTrue,
    );
    final persisted = await scheduler.taskRegistry.read(
      'org.demo.bg',
      'daily-check',
    );
    expect(persisted?.phase, PluginBackgroundTaskPhase.succeeded);
    expect(persisted?.flowId, 'bg');
    expect(persisted?.completedSteps, 2);
    expect(persisted?.totalSteps, 2);
    expect(persisted?.progress, 1);
    await storage.write('org.demo.bg', 'lastResult', 'marker');
    current = current.add(const Duration(minutes: 10));
    await scheduler.runDue();
    expect(await storage.read('org.demo.bg', 'lastResult'), 'marker');
    current = current.add(const Duration(minutes: 25));
    await scheduler.runDue();
    expect(await storage.read('org.demo.bg', 'lastResult'), 'done');
    expect(
      await storage.read('org.demo.bg', 'sync.daily-check.last'),
      current.toIso8601String(),
    );
  });

  test('后台任务无有效安装授权时跳过且不写状态', () async {
    final dir = await Directory.systemTemp.createTemp('plugin_bg_noauth_');
    final storeRoot = await Directory.systemTemp.createTemp(
      'plugin_bg_store2_',
    );
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
      if (await storeRoot.exists()) await storeRoot.delete(recursive: true);
    });
    final manifest = {
      'schemaVersion': 2,
      'id': 'org.demo.bg',
      'name': '后台演示',
      'description': 'background sync',
      'functionType': 'page',
      'category': 'tools',
      'version': '0.1.0',
      'hostRange': '>=1.0.0 <2.0.0',
      'license': 'MIT',
      'permissions': [
        {'capability': 'storage.plugin', 'origins': <Object?>[]},
      ],
      'dependencies': <Object?>[],
      'entry': {'flows': 'flows.json', 'views': 'views.json'},
      'contributes': [
        {
          'slot': 'background.sync',
          'flow': 'bg',
          'view': 'home',
          'id': 'daily-check',
          'label': '后台检查',
          'intervalMinutes': 30,
        },
        {'slot': 'ui.page', 'flow': 'preview', 'view': 'home'},
      ],
    };
    final flows = {
      'schemaVersion': 2,
      'flows': {
        'preview': {
          'id': 'preview',
          'steps': [
            {'id': 's', 'op': 'set', 'value': 'ok', 'saveAs': 'status'},
          ],
        },
        'bg': {
          'id': 'bg',
          'steps': [
            {'id': 'v', 'op': 'set', 'value': 'done', 'saveAs': 'result'},
            {
              'id': 'w',
              'op': 'storage_write',
              'key': 'lastResult',
              'input': 'result',
            },
          ],
        },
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
    final plugin = ExternalPlugin.fromJson(
      manifestSource: jsonEncode(manifest),
      flowsSource: jsonEncode(flows),
      viewsSource: jsonEncode(views),
    );
    final scheduler = PluginBackgroundScheduler(
      storeProvider: () => _Store(storeRoot, plugin),
      transport: _NoTransport(),
      dataDirProvider: () => dir,
      tickInterval: const Duration(days: 1),
      now: () => DateTime.utc(2026, 12, 23, 10),
    );
    await scheduler.runDue();
    final storage = FilePluginStorage(
      Directory('${dir.path}${Platform.pathSeparator}plugin_state'),
    );
    expect(await storage.read('org.demo.bg', 'lastResult'), isNull);
    expect(await storage.read('org.demo.bg', 'sync.daily-check.last'), isNull);
  });

  test('后台任务失败时登记 failed 与稳定错误码，并按指数退避重试', () async {
    final dir = await Directory.systemTemp.createTemp('plugin_bg_fail_');
    final storeRoot = await Directory.systemTemp.createTemp(
      'plugin_bg_fail_store_',
    );
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
      if (await storeRoot.exists()) await storeRoot.delete(recursive: true);
    });
    final manifest = {
      'schemaVersion': 2,
      'id': 'org.demo.bgfail',
      'name': '后台失败演示',
      'description': 'background failure',
      'functionType': 'page',
      'category': 'tools',
      'version': '0.1.0',
      'hostRange': '>=1.0.0 <2.0.0',
      'license': 'MIT',
      'permissions': [
        {
          'capability': 'network.request',
          'origins': ['https://example.com'],
        },
      ],
      'dependencies': <Object?>[],
      'entry': {'flows': 'flows.json', 'views': 'views.json'},
      'contributes': [
        {
          'slot': 'background.sync',
          'flow': 'bg',
          'view': 'home',
          'id': 'daily-check',
          'label': '后台检查',
          'intervalMinutes': 30,
        },
      ],
    };
    final flows = {
      'schemaVersion': 2,
      'flows': {
        'bg': {
          'id': 'bg',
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
        },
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
    final plugin = ExternalPlugin.fromJson(
      manifestSource: jsonEncode(manifest),
      flowsSource: jsonEncode(flows),
      viewsSource: jsonEncode(views),
    );
    var current = DateTime.utc(2026, 12, 24, 10);
    final store = _Store(storeRoot, plugin);
    await store.consentStore.rememberInstallConsent(
      pluginId: plugin.manifest.id,
      permissions: plugin.manifest.permissions,
    );
    final transport = _FailingTransport();
    final scheduler = PluginBackgroundScheduler(
      storeProvider: () => store,
      transport: transport,
      dataDirProvider: () => dir,
      tickInterval: const Duration(days: 1),
      now: () => current,
    );
    await scheduler.runDue();
    final storage = FilePluginStorage(
      Directory('${dir.path}${Platform.pathSeparator}plugin_state'),
    );
    expect(
      await storage.read('org.demo.bgfail', 'sync.daily-check.status'),
      'error',
    );
    expect(
      await storage.read('org.demo.bgfail', 'sync.daily-check.error'),
      'SESSION_TRANSPORT_NETWORK',
    );
    final failed = await scheduler.taskRegistry.read(
      'org.demo.bgfail',
      'daily-check',
    );
    expect(failed?.phase, PluginBackgroundTaskPhase.failed);
    expect(failed?.errorCode, 'SESSION_TRANSPORT_NETWORK');
    expect(failed?.attempts, 1);
    expect(failed?.nextAttemptAt, current.add(const Duration(minutes: 5)));
    current = current.add(const Duration(minutes: 4));
    await scheduler.runDue();
    expect(transport.calls, 1);
    current = current.add(const Duration(minutes: 1));
    await scheduler.runDue();
    expect(transport.calls, 2);
    final retried = await scheduler.taskRegistry.read(
      'org.demo.bgfail',
      'daily-check',
    );
    expect(retried?.attempts, 2);
    expect(retried?.nextAttemptAt, current.add(const Duration(minutes: 10)));
    current = current.add(const Duration(minutes: 9));
    await scheduler.runDue();
    expect(transport.calls, 2);
    current = current.add(const Duration(minutes: 1));
    await scheduler.runDue();
    expect(transport.calls, 3);
  });

  test('连续失败退避按指数翻倍并封顶 60 分钟', () async {
    final dir = await Directory.systemTemp.createTemp('plugin_bg_cap_');
    final storeRoot = await Directory.systemTemp.createTemp(
      'plugin_bg_cap_store_',
    );
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
      if (await storeRoot.exists()) await storeRoot.delete(recursive: true);
    });
    final manifest = {
      'schemaVersion': 2,
      'id': 'org.demo.bgcap',
      'name': '退避封顶演示',
      'description': 'background retry cap',
      'functionType': 'page',
      'category': 'tools',
      'version': '0.1.0',
      'hostRange': '>=1.0.0 <2.0.0',
      'license': 'MIT',
      'permissions': [
        {
          'capability': 'network.request',
          'origins': ['https://example.com'],
        },
      ],
      'dependencies': <Object?>[],
      'entry': {'flows': 'flows.json', 'views': 'views.json'},
      'contributes': [
        {
          'slot': 'background.sync',
          'flow': 'bg',
          'view': 'home',
          'id': 'light',
          'intervalMinutes': 30,
        },
      ],
    };
    final flows = {
      'schemaVersion': 2,
      'flows': {
        'bg': {
          'id': 'bg',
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
        },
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
    final plugin = ExternalPlugin.fromJson(
      manifestSource: jsonEncode(manifest),
      flowsSource: jsonEncode(flows),
      viewsSource: jsonEncode(views),
    );
    var current = DateTime.utc(2026, 12, 25, 6);
    final store = _Store(storeRoot, plugin);
    await store.consentStore.rememberInstallConsent(
      pluginId: plugin.manifest.id,
      permissions: plugin.manifest.permissions,
    );
    final registry = PluginBackgroundTaskRegistry(dataDirProvider: () => dir);
    await registry.write(
      PluginBackgroundTaskState(
        pluginId: 'org.demo.bgcap',
        taskId: 'light',
        flowId: 'bg',
        phase: PluginBackgroundTaskPhase.failed,
        errorCode: 'SESSION_TRANSPORT_NETWORK',
        attempts: 3,
        nextAttemptAt: current,
        updatedAt: current,
      ),
    );
    final scheduler = PluginBackgroundScheduler(
      storeProvider: () => store,
      transport: _FailingTransport(),
      dataDirProvider: () => dir,
      tickInterval: const Duration(days: 1),
      now: () => current,
      taskRegistry: registry,
    );

    await scheduler.runDue();
    var task = await registry.read('org.demo.bgcap', 'light');
    expect(task?.attempts, 4);
    expect(task?.nextAttemptAt, current.add(const Duration(minutes: 40)));

    current = task!.nextAttemptAt!;
    await scheduler.runDue();
    task = await registry.read('org.demo.bgcap', 'light');
    expect(task?.attempts, 5);
    expect(task?.nextAttemptAt, current.add(const Duration(minutes: 60)));

    current = task!.nextAttemptAt!;
    await scheduler.runDue();
    task = await registry.read('org.demo.bgcap', 'light');
    expect(task?.attempts, 6);
    expect(task?.nextAttemptAt, current.add(const Duration(minutes: 60)));
  });
}
