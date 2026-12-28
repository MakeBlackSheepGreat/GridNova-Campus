import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_store_service.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_marketplace.dart';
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

class _CountingTransport implements NetworkTransport {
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

  /// 模拟卸载：置为 false 后商店不再列出该插件。
  bool isInstalled = true;

  @override
  Future<List<InstalledPlugin>> listInstalled() async => isInstalled
      ? [
          InstalledPlugin(
            pluginId: plugin.manifest.id,
            activeVersion: plugin.manifest.version,
            enabled: true,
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

ExternalPlugin _plugin({
  required List<Map<String, Object?>> contributes,
  Map<String, Map<String, Object?>> flows = const {},
  List<Map<String, Object?>> permissions = const [
    {'capability': 'storage.plugin', 'origins': <Object?>[]},
  ],
}) {
  final manifest = {
    'schemaVersion': 2,
    'id': 'org.demo.route',
    'name': '双档位后台',
    'description': 'background routing',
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

Map<String, Object?> _markerFlow(String flowId, String storageKey) => {
  'id': flowId,
  'steps': [
    {'id': 'v', 'op': 'set', 'value': storageKey, 'saveAs': 'result'},
    {'id': 'w', 'op': 'storage_write', 'key': storageKey, 'input': 'result'},
  ],
};

void main() {
  test('同一插件每轮只跑一个到期档位，轻量先于全量，档位各自记录时间', () async {
    final dir = await Directory.systemTemp.createTemp('plugin_route_');
    final storeRoot = await Directory.systemTemp.createTemp('plugin_route_s_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
      if (await storeRoot.exists()) await storeRoot.delete(recursive: true);
    });
    final plugin = _plugin(
      contributes: [
        {
          'slot': 'background.sync',
          'flow': 'lightFlow',
          'view': 'home',
          'id': 'light',
          'mode': 'light',
          'intervalMinutes': 30,
        },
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
      flows: {
        'lightFlow': _markerFlow('lightFlow', 'lightRun'),
        'fullFlow': _markerFlow('fullFlow', 'fullRun'),
      },
    );
    var current = DateTime.utc(2026, 12, 25, 8);
    final store = _Store(storeRoot, plugin);
    await store.consentStore.rememberInstallConsent(
      pluginId: plugin.manifest.id,
      permissions: plugin.manifest.permissions,
    );
    final scheduler = PluginBackgroundScheduler(
      storeProvider: () => store,
      transport: _NoTransport(),
      dataDirProvider: () => dir,
      tickInterval: const Duration(days: 1),
      now: () => current,
    );
    final storage = FilePluginStorage(
      Directory('${dir.path}${Platform.pathSeparator}plugin_state'),
    );
    await scheduler.runDue();
    expect(await storage.read('org.demo.route', 'lightRun'), 'lightRun');
    expect(await storage.read('org.demo.route', 'fullRun'), isNull);
    expect(
      await storage.read('org.demo.route', 'sync.light.last'),
      current.toIso8601String(),
    );
    await scheduler.runDue();
    expect(await storage.read('org.demo.route', 'fullRun'), 'fullRun');
    expect(
      await storage.read('org.demo.route', 'sync.full.last'),
      current.toIso8601String(),
    );
    current = current.add(const Duration(minutes: 31));
    await scheduler.runDue();
    expect(
      await storage.read('org.demo.route', 'sync.light.last'),
      current.toIso8601String(),
    );
    expect(
      await storage.read('org.demo.route', 'sync.full.last'),
      DateTime.utc(2026, 12, 25, 8).toIso8601String(),
    );
    final lightTask = await scheduler.taskRegistry.read(
      'org.demo.route',
      'light',
    );
    final fullTask = await scheduler.taskRegistry.read(
      'org.demo.route',
      'full',
    );
    expect(lightTask?.phase, PluginBackgroundTaskPhase.succeeded);
    expect(lightTask?.flowId, 'lightFlow');
    expect(lightTask?.attempts, 0);
    expect(lightTask?.nextAttemptAt, isNull);
    expect(fullTask?.phase, PluginBackgroundTaskPhase.succeeded);
    expect(fullTask?.flowId, 'fullFlow');
  });

  test('调度前清掉已卸载插件的任务记录，保留仍安装插件', () async {
    final dir = await Directory.systemTemp.createTemp('plugin_prune_');
    final storeRoot = await Directory.systemTemp.createTemp('plugin_prune_s_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
      if (await storeRoot.exists()) await storeRoot.delete(recursive: true);
    });
    final plugin = _plugin(
      contributes: [
        {
          'slot': 'background.sync',
          'flow': 'lightFlow',
          'view': 'home',
          'id': 'light',
          'intervalMinutes': 60,
        },
        {'slot': 'ui.page', 'flow': 'preview', 'view': 'home'},
      ],
      flows: {'lightFlow': _markerFlow('lightFlow', 'lightRun')},
    );
    final registry = PluginBackgroundTaskRegistry(dataDirProvider: () => dir);
    final now = DateTime.utc(2026, 12, 25, 9);
    await registry.write(
      PluginBackgroundTaskState(
        pluginId: 'org.removed.plugin',
        taskId: 'light',
        flowId: 'lightFlow',
        phase: PluginBackgroundTaskPhase.succeeded,
        updatedAt: now,
      ),
    );
    await registry.write(
      PluginBackgroundTaskState(
        pluginId: 'org.demo.route',
        taskId: 'kept',
        flowId: 'lightFlow',
        phase: PluginBackgroundTaskPhase.succeeded,
        updatedAt: now,
      ),
    );
    final store = _Store(storeRoot, plugin);
    await store.consentStore.rememberInstallConsent(
      pluginId: plugin.manifest.id,
      permissions: plugin.manifest.permissions,
    );
    final scheduler = PluginBackgroundScheduler(
      storeProvider: () => store,
      transport: _NoTransport(),
      dataDirProvider: () => dir,
      tickInterval: const Duration(days: 1),
      now: () => now,
      taskRegistry: registry,
    );
    await scheduler.runDue();
    expect(await registry.read('org.removed.plugin', 'light'), isNull);
    expect(await registry.read('org.demo.route', 'kept'), isNotNull);
    expect(await registry.read('org.demo.route', 'light'), isNotNull);
  });

  test('mode 只允许 background.sync 使用，同档位不可重复，且必须声明 id', () async {
    Map<String, Object?> page(Object? mode) => {
      'slot': 'ui.page',
      'flow': 'preview',
      'view': 'home',
      'mode': ?mode,
    };
    Map<String, Object?> sync({
      String? id = 'light',
      Object? mode,
      int interval = 30,
      Object? maxRequests,
    }) => {
      'slot': 'background.sync',
      'flow': 'lightFlow',
      'view': 'home',
      'id': ?id,
      'mode': ?mode,
      'intervalMinutes': interval,
      'maxRequests': ?maxRequests,
    };
    ExternalPlugin build(List<Map<String, Object?>> contributes) {
      final manifest = {
        'schemaVersion': 2,
        'id': 'org.demo.route',
        'name': '双档位后台',
        'description': 'background routing',
        'functionType': 'page',
        'category': 'tools',
        'version': '0.1.0',
        'hostRange': '>=1.0.0 <2.0.0',
        'license': 'MIT',
        'permissions': <Object?>[],
        'dependencies': <Object?>[],
        'entry': {'flows': 'flows.json', 'views': 'views.json'},
        'contributes': contributes,
      };
      final flows = {
        'schemaVersion': 2,
        'flows': {
          'lightFlow': _markerFlow('lightFlow', 'lightRun'),
          'preview': {
            'id': 'preview',
            'steps': [
              {'id': 's', 'op': 'set', 'value': 'ok', 'saveAs': 'status'},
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
      return ExternalPlugin.fromJson(
        manifestSource: jsonEncode(manifest),
        flowsSource: jsonEncode(flows),
        viewsSource: jsonEncode(views),
      );
    }

    expect(
      () => build([page('full'), sync()]),
      throwsA(
        isA<PluginFailure>().having(
          (e) => e.message,
          'message',
          contains('mode 仅 background.sync 支持'),
        ),
      ),
    );
    expect(
      () => build([sync(mode: 'hourly')]),
      throwsA(
        isA<PluginFailure>().having(
          (e) => e.message,
          'message',
          contains('须为 light 或 full'),
        ),
      ),
    );
    expect(
      () => build([sync(mode: 'full'), sync(mode: 'full'), page(null)]),
      throwsA(
        isA<PluginFailure>().having(
          (e) => e.message,
          'message',
          contains('同一档位只能声明一项'),
        ),
      ),
    );
    expect(
      () => build([sync(id: null), page(null)]),
      throwsA(
        isA<PluginFailure>().having(
          (e) => e.message,
          'message',
          contains('须声明稳定 id'),
        ),
      ),
    );
    final plugin = build([sync(mode: 'full'), page(null)]);
    final contribution = plugin.manifest.contributes.firstWhere(
      (c) => c.slot == 'background.sync',
    );
    expect(contribution.mode, 'full');
    expect(contribution.toJson()['mode'], 'full');
    expect(contribution.maxRequests, isNull);
    final routes = PluginBackgroundSyncRoute.fromManifest(plugin);
    expect(routes, hasLength(1));
    expect(routes.single.isFull, isTrue);
    expect(routes.single.interval, const Duration(minutes: 30));
    expect(
      routes.single.maxRequests,
      PluginBackgroundSyncRoute.backgroundDefaultMaxRequests,
    );
    final declared = build([
      sync(mode: 'full', maxRequests: 24),
      page(null),
    ]).manifest.contributes.firstWhere((c) => c.slot == 'background.sync');
    expect(declared.maxRequests, 24);
    expect(declared.toJson()['maxRequests'], 24);
  });

  test('maxRequests 仅 background.sync 可用，须为 1..32 整数', () {
    Map<String, Object?> page(Object? maxRequests) => {
      'slot': 'ui.page',
      'flow': 'preview',
      'view': 'home',
      'maxRequests': ?maxRequests,
    };
    Map<String, Object?> sync(Object? maxRequests) => {
      'slot': 'background.sync',
      'flow': 'lightFlow',
      'view': 'home',
      'id': 'light',
      'maxRequests': ?maxRequests,
    };
    ExternalPlugin build(List<Map<String, Object?>> contributes) {
      final manifest = {
        'schemaVersion': 2,
        'id': 'org.demo.route',
        'name': '双档位后台',
        'description': 'background routing',
        'functionType': 'page',
        'category': 'tools',
        'version': '0.1.0',
        'hostRange': '>=1.0.0 <2.0.0',
        'license': 'MIT',
        'permissions': <Object?>[],
        'dependencies': <Object?>[],
        'entry': {'flows': 'flows.json', 'views': 'views.json'},
        'contributes': contributes,
      };
      final flows = {
        'schemaVersion': 2,
        'flows': {
          'lightFlow': _markerFlow('lightFlow', 'lightRun'),
          'preview': {
            'id': 'preview',
            'steps': [
              {'id': 's', 'op': 'set', 'value': 'ok', 'saveAs': 'status'},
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
      return ExternalPlugin.fromJson(
        manifestSource: jsonEncode(manifest),
        flowsSource: jsonEncode(flows),
        viewsSource: jsonEncode(views),
      );
    }

    expect(
      () => build([sync(8), page(8)]),
      throwsA(
        isA<PluginFailure>().having(
          (e) => e.message,
          'message',
          contains('maxRequests 仅 background.sync 支持'),
        ),
      ),
    );
    for (final invalid in <Object>[0, 33, '8']) {
      expect(
        () => build([sync(invalid), page(null)]),
        throwsA(
          isA<PluginFailure>().having(
            (e) => e.message,
            'message',
            contains('须为 1..32 整数'),
          ),
        ),
      );
    }
  });

  test('后台单轮请求预算来自贡献声明，缺省 8，超预算按稳定错误码失败', () async {
    final dir = await Directory.systemTemp.createTemp('plugin_budget_');
    final storeRoot = await Directory.systemTemp.createTemp('plugin_budget_s_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
      if (await storeRoot.exists()) await storeRoot.delete(recursive: true);
    });
    final plugin = _plugin(
      permissions: [
        {'capability': 'storage.plugin', 'origins': <Object?>[]},
        {
          'capability': 'network.request',
          'origins': ['https://example.com'],
        },
      ],
      contributes: [
        {
          'slot': 'background.sync',
          'flow': 'threeCalls',
          'view': 'home',
          'id': 'light',
          'intervalMinutes': 30,
          'maxRequests': 2,
        },
        {'slot': 'ui.page', 'flow': 'preview', 'view': 'home'},
      ],
      flows: {
        'threeCalls': {
          'id': 'threeCalls',
          'steps': [
            for (final index in [1, 2, 3])
              {
                'id': 'r$index',
                'op': 'request',
                'method': 'GET',
                'url': 'https://example.com/$index',
                'responseType': 'text',
                'saveAs': 'body$index',
              },
          ],
        },
      },
    );
    final store = _Store(storeRoot, plugin);
    await store.consentStore.rememberInstallConsent(
      pluginId: plugin.manifest.id,
      permissions: plugin.manifest.permissions,
    );
    final transport = _CountingTransport();
    final scheduler = PluginBackgroundScheduler(
      storeProvider: () => store,
      transport: transport,
      dataDirProvider: () => dir,
      tickInterval: const Duration(days: 1),
      now: () => DateTime.utc(2026, 12, 25, 11),
    );
    await scheduler.runDue();
    expect(transport.calls, 2);
    final failed = await scheduler.taskRegistry.read('org.demo.route', 'light');
    expect(failed?.phase, PluginBackgroundTaskPhase.failed);
    expect(failed?.errorCode, 'FLOW_BUDGET_EXCEEDED');
    final route = PluginBackgroundSyncRoute.fromManifest(plugin).single;
    expect(route.maxRequests, 2);
    final defaultRoute = PluginBackgroundSyncRoute.fromManifest(
      _plugin(
        contributes: [
          {
            'slot': 'background.sync',
            'flow': 'lightFlow',
            'view': 'home',
            'id': 'light',
          },
          {'slot': 'ui.page', 'flow': 'preview', 'view': 'home'},
        ],
        flows: {'lightFlow': _markerFlow('lightFlow', 'lightRun')},
      ),
    ).single;
    expect(
      defaultRoute.maxRequests,
      PluginBackgroundSyncRoute.backgroundDefaultMaxRequests,
    );
  });

  test('后台只读上下文由宿主注入，未注入时流程按缺省值运行', () async {
    final dir = await Directory.systemTemp.createTemp('plugin_ctx_');
    final storeRoot = await Directory.systemTemp.createTemp('plugin_ctx_s_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
      if (await storeRoot.exists()) await storeRoot.delete(recursive: true);
    });
    final plugin = _plugin(
      contributes: [
        {
          'slot': 'background.sync',
          'flow': 'readContext',
          'view': 'home',
          'id': 'light',
          'intervalMinutes': 30,
        },
        {'slot': 'ui.page', 'flow': 'preview', 'view': 'home'},
      ],
      flows: {
        'readContext': {
          'id': 'readContext',
          'steps': [
            {
              'id': 'd',
              'op': 'default_var',
              'input': 'activeSemesterId',
              'default': 'MISSING',
              'saveAs': 'seen',
            },
            {'id': 'w', 'op': 'storage_write', 'key': 'seen', 'input': 'seen'},
          ],
        },
      },
    );
    final store = _Store(storeRoot, plugin);
    await store.consentStore.rememberInstallConsent(
      pluginId: plugin.manifest.id,
      permissions: plugin.manifest.permissions,
    );
    var current = DateTime.utc(2026, 12, 25, 12);
    final storage = FilePluginStorage(
      Directory('${dir.path}${Platform.pathSeparator}plugin_state'),
    );
    final withoutContext = PluginBackgroundScheduler(
      storeProvider: () => store,
      transport: _NoTransport(),
      dataDirProvider: () => dir,
      tickInterval: const Duration(days: 1),
      now: () => current,
    );
    await withoutContext.runDue();
    expect(await storage.read('org.demo.route', 'seen'), 'MISSING');
    current = current.add(const Duration(minutes: 31));
    final withContext = PluginBackgroundScheduler(
      storeProvider: () => store,
      transport: _NoTransport(),
      dataDirProvider: () => dir,
      tickInterval: const Duration(days: 1),
      now: () => current,
      hostContext: (pluginId) => {
        'activeSemesterId': '2025-2026-1',
        'activeSemesterName': '2025-2026 学年第一学期',
      },
    );
    await withContext.runDue();
    expect(await storage.read('org.demo.route', 'seen'), '2025-2026-1');
  });

  test('任务状态持久化 attempts 与 nextAttemptAt，旧记录按零值读取', () async {
    final dir = await Directory.systemTemp.createTemp('plugin_taskjson_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final next = DateTime.utc(2026, 12, 25, 10, 5);
    final registry = PluginBackgroundTaskRegistry(dataDirProvider: () => dir);
    await registry.write(
      PluginBackgroundTaskState(
        pluginId: 'org.demo.route',
        taskId: 'light',
        flowId: 'lightFlow',
        phase: PluginBackgroundTaskPhase.failed,
        errorCode: 'SESSION_TRANSPORT_NETWORK',
        attempts: 3,
        nextAttemptAt: next,
        updatedAt: DateTime.utc(2026, 12, 25, 10),
      ),
    );
    final reread = await PluginBackgroundTaskRegistry(
      dataDirProvider: () => dir,
    ).read('org.demo.route', 'light');
    expect(reread?.attempts, 3);
    expect(reread?.nextAttemptAt, next);
    final legacy = PluginBackgroundTaskState.fromJson({
      'pluginId': 'org.demo.route',
      'taskId': 'old',
      'flowId': 'lightFlow',
      'phase': 'succeeded',
    });
    expect(legacy?.attempts, 0);
    expect(legacy?.nextAttemptAt, isNull);
    expect(
      PluginBackgroundTaskState.fromJson({
        'pluginId': 'org.demo.route',
        'taskId': 'bad',
        'flowId': 'lightFlow',
        'phase': 'unknown',
      }),
      isNull,
    );
  });

  test('卸载后商店 revision 变化立即清理该插件任务记录，不等下一轮调度', () async {
    final dir = await Directory.systemTemp.createTemp('plugin_uninstall_');
    final storeRoot = await Directory.systemTemp.createTemp(
      'plugin_uninstall_s_',
    );
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
      if (await storeRoot.exists()) await storeRoot.delete(recursive: true);
    });
    final plugin = _plugin(
      contributes: [
        {
          'slot': 'background.sync',
          'flow': 'lightFlow',
          'view': 'home',
          'id': 'light',
          'intervalMinutes': 60,
        },
      ],
      flows: {'lightFlow': _markerFlow('lightFlow', 'lightRun')},
    );
    final store = _Store(storeRoot, plugin);
    await store.consentStore.rememberInstallConsent(
      pluginId: plugin.manifest.id,
      permissions: plugin.manifest.permissions,
    );
    final now = DateTime.utc(2026, 12, 25, 11);
    final registry = PluginBackgroundTaskRegistry(dataDirProvider: () => dir);
    await registry.write(
      PluginBackgroundTaskState(
        pluginId: 'org.demo.route',
        taskId: 'light',
        flowId: 'lightFlow',
        phase: PluginBackgroundTaskPhase.succeeded,
        updatedAt: now,
      ),
    );
    final scheduler = PluginBackgroundScheduler(
      storeProvider: () => store,
      transport: _NoTransport(),
      dataDirProvider: () => dir,
      tickInterval: const Duration(days: 1),
      now: () => now,
      taskRegistry: registry,
    );
    // 首轮调度建立商店订阅；此时插件仍安装，记录保留。
    await scheduler.runDue();
    expect(await registry.read('org.demo.route', 'light'), isNotNull);

    store.isInstalled = false;
    store.revision.value++;
    for (var i = 0; i < 200; i++) {
      if (await registry.read('org.demo.route', 'light') == null) break;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(await registry.read('org.demo.route', 'light'), isNull);
    // 落盘也同步清理，冷启动不会恢复已卸载插件的任务记录。
    final reloaded = await PluginBackgroundTaskRegistry(
      dataDirProvider: () => dir,
    ).list();
    expect(reloaded, isEmpty);
  });
}
