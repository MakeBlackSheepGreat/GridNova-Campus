import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_marketplace.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_store_service.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_import.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_consent.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_package.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_signing.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_source.dart';
import 'package:gridnova_campus/ui/declarative_plugin_run_page.dart';
import 'package:gridnova_campus/ui/external_plugin_page.dart';
import 'package:gridnova_campus/ui/plugin_manager_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

const String _pluginId = 'org.demo.consent';
const List<Map<String, Object?>> _defaultPermissions = [
  {
    'capability': 'network.request',
    'origins': ['https://school.example'],
  },
];

Map<String, Object?> _manifest({
  List<Map<String, Object?>> permissions = _defaultPermissions,
}) => {
  'schemaVersion': 2,
  'id': _pluginId,
  'name': '授权复用演示',
  'description': '合成插件动作授权回归',
  'functionType': 'page',
  'category': 'tools',
  'version': '0.1.0',
  'hostRange': '>=1.0.0 <2.0.0',
  'license': 'MIT',
  'permissions': permissions,
  'dependencies': <Object?>[],
  'entry': {'flows': 'flows.json', 'views': 'views.json'},
  'contributes': [
    {'slot': 'ui.page', 'flow': 'load', 'view': 'home'},
  ],
};

Map<String, Object?> _flows() => {
  'schemaVersion': 2,
  'flows': {
    'load': {
      'id': 'load',
      'steps': [
        {'id': 'seed', 'op': 'set', 'value': 'ready', 'saveAs': 'status'},
      ],
    },
    'calc': {
      'id': 'calc',
      'steps': [
        {'id': 'compute', 'op': 'set', 'value': '42', 'saveAs': 'sum'},
        {'id': 'publish', 'op': 'emit', 'input': 'sum', 'saveAs': 'sum'},
      ],
    },
    'sync': {
      'id': 'sync',
      'steps': [
        {'id': 'marker', 'op': 'set', 'value': true, 'saveAs': 'writeback'},
        {'id': 'e0', 'op': 'emit', 'input': 'writeback', 'saveAs': 'writeback'},
      ],
    },
  },
};

Map<String, Object?> _views() => {
  'schemaVersion': 2,
  'pages': {
    'home': {
      'title': '综合',
      'actions': {'calc': 'calc', 'sync': 'sync'},
      'root': {
        'type': 'column',
        'children': [
          {
            'type': 'styledText',
            'value': {'field': 'sum'},
            'style': 'headline',
          },
          {'type': 'button', 'label': '开始计算', 'action': 'calc'},
          {'type': 'button', 'label': '执行同步', 'action': 'sync'},
        ],
      },
    },
    'grades': {
      'title': '成绩',
      'onLoad': 'calc',
      'actions': {'calc': 'calc'},
      'root': {
        'type': 'column',
        'children': [
          {
            'type': 'styledText',
            'value': {'field': 'sum'},
            'style': 'headline',
          },
          {'type': 'button', 'label': '刷新成绩', 'action': 'calc'},
        ],
      },
    },
  },
};

ExternalPlugin _plugin({
  List<Map<String, Object?>> permissions = _defaultPermissions,
  String? publisherKeyId,
  String? source,
}) => ExternalPlugin.fromJson(
  manifestSource: jsonEncode(_manifest(permissions: permissions)),
  flowsSource: jsonEncode(_flows()),
  viewsSource: jsonEncode(_views()),
).withInstallIdentity(publisherKeyId: publisherKeyId, source: source);

Future<(PublisherKeyPair, ResolvedPluginCandidate)> _signedCandidate({
  List<Map<String, Object?>> permissions = _defaultPermissions,
}) async {
  final key = await PublisherKeyPair.generate();
  final package = PluginPackage.fromSources(
    manifest: _manifest(permissions: permissions),
    flows: _flows(),
    views: _views(),
  );
  final candidate = ResolvedPluginCandidate(
    source: const PluginSourceRef(
      provider: PluginSourceProvider.github,
      owner: 'demo',
      repo: 'plugins',
    ),
    descriptorUri: Uri.parse(
      'https://raw.githubusercontent.com/demo/plugins/main/publisher.json',
    ),
    artifactUri: Uri.parse(
      'https://raw.githubusercontent.com/demo/plugins/main/plugin.gnplugin',
    ),
    package: package,
    signature: await key.sign(package),
    publisher: PublisherDescriptor.fromKey(key.publicKey),
  );
  return (key, candidate);
}

Future<void> _settleIo(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 40)),
  );
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

class _NoopTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) async =>
      const TransportResponse(status: 200, body: '{}');
}

class _WritebackState extends AppState {
  bool committed = false;

  @override
  Future<DeclarativeWritebackResult> applyDeclarativeImport({
    required String sourceId,
    required Map<String, Object?> outputs,
    bool dryRun = true,
  }) async {
    if (dryRun) {
      return const DeclarativeWritebackResult(
        addedCourses: 0,
        addedSessions: 0,
        addedGrades: 0,
        addedExams: 0,
        updated: 0,
        dryRun: true,
        saved: false,
      );
    }
    committed = true;
    return const DeclarativeWritebackResult(
      addedCourses: 0,
      addedSessions: 0,
      addedGrades: 0,
      addedExams: 0,
      updated: 0,
      dryRun: false,
      saved: true,
    );
  }
}

class _StaticStore extends PluginStoreService {
  _StaticStore(Directory rootDirectory, this.plugin)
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
      source: plugin.source,
    ),
  ];

  @override
  Future<ExternalPlugin> describeInstalled(String pluginId) async => plugin;
}

void main() {
  test('授权指纹按插件/发布者/来源/权限快照隔离，可重启复用与撤回', () async {
    final dir = await Directory.systemTemp.createTemp('plugin_consent_unit_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final permissions = [
      const PermissionRequest(
        capability: PluginCapability.networkRequest,
        origins: ['https://a.example'],
      ),
      const PermissionRequest(capability: PluginCapability.dataRead),
    ];
    final store = PluginConsentStore(dir);
    await store.remember(
      pluginId: _pluginId,
      publisherKeyId: 'ed25519:abcdef0123456789',
      source: 'local://bundle/demo.zip',
      permissions: permissions,
      kind: 'page',
    );
    expect(
      await store.hasConsent(
        pluginId: _pluginId,
        publisherKeyId: 'ed25519:abcdef0123456789',
        source: 'local://bundle/demo.zip',
        permissions: permissions.reversed,
      ),
      isTrue,
    );
    final restarted = PluginConsentStore(dir);
    expect(
      await restarted.hasConsent(
        pluginId: _pluginId,
        publisherKeyId: 'ed25519:abcdef0123456789',
        source: 'local://bundle/demo.zip',
        permissions: permissions,
      ),
      isTrue,
    );
    expect(
      await restarted.hasConsent(
        pluginId: _pluginId,
        publisherKeyId: 'ed25519:ffffffffffffffff',
        source: 'local://bundle/demo.zip',
        permissions: permissions,
      ),
      isFalse,
    );
    expect(
      await restarted.hasConsent(
        pluginId: _pluginId,
        publisherKeyId: 'ed25519:abcdef0123456789',
        source: 'local://bundle/other.zip',
        permissions: permissions,
      ),
      isFalse,
    );
    expect(
      await restarted.hasConsent(
        pluginId: _pluginId,
        publisherKeyId: 'ed25519:abcdef0123456789',
        source: 'local://bundle/demo.zip',
        permissions: [
          ...permissions,
          const PermissionRequest(
            capability: PluginCapability.networkRequest,
            origins: ['https://b.example'],
          ),
        ],
      ),
      isFalse,
    );
    await restarted.revokePlugin(_pluginId);
    expect(
      await PluginConsentStore(dir).hasConsent(
        pluginId: _pluginId,
        publisherKeyId: 'ed25519:abcdef0123456789',
        source: 'local://bundle/demo.zip',
        permissions: permissions,
      ),
      isFalse,
    );
  });

  test('损坏的授权记录按未授权处理，重新确认后恢复可用', () async {
    final dir = await Directory.systemTemp.createTemp('plugin_consent_bad_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    await File(
      '${dir.path}${Platform.pathSeparator}plugin_consents.json',
    ).writeAsString('{not-json');
    final store = PluginConsentStore(dir);
    expect(
      await store.hasConsent(
        pluginId: _pluginId,
        publisherKeyId: 'ed25519:abcdef0123456789',
        source: 'local://x',
        permissions: _plugin().manifest.permissions,
      ),
      isFalse,
    );
    await store.remember(
      pluginId: _pluginId,
      publisherKeyId: 'ed25519:abcdef0123456789',
      source: 'local://x',
      permissions: _plugin().manifest.permissions,
      kind: 'page',
    );
    expect(
      await PluginConsentStore(dir).hasConsent(
        pluginId: _pluginId,
        publisherKeyId: 'ed25519:abcdef0123456789',
        source: 'local://x',
        permissions: _plugin().manifest.permissions,
      ),
      isTrue,
    );
  });

  test('HostBroker 仍拒绝授权范围外的源与未授权能力', () async {
    final plugin = _plugin();
    final grant = PluginGrant.fromApprovedPermissions(
      plugin.manifest.permissions,
    );
    final broker = HostBroker(
      transport: _NoopTransport(),
      grants: {plugin.manifest.id: grant},
    );
    await expectLater(
      broker.request(
        pluginId: plugin.manifest.id,
        capability: PluginCapability.networkRequest,
        method: 'GET',
        url: Uri.parse('https://other.example/data'),
      ),
      throwsA(
        isA<PluginFailure>().having(
          (error) => error.code,
          'code',
          'PERMISSION_ORIGIN_DENIED',
        ),
      ),
    );
    await expectLater(
      broker.request(
        pluginId: plugin.manifest.id,
        capability: PluginCapability.browserSession,
        method: 'GET',
        url: Uri.parse('https://school.example/data'),
      ),
      throwsA(
        isA<PluginFailure>().having(
          (error) => error.code,
          'code',
          'PERMISSION_DENIED',
        ),
      ),
    );
  });

  testWidgets('安装记录不自动授权，首次明确同意后重建/换页/冷启动均复用', (tester) async {
    late Directory root;
    late PluginStoreService service;
    late ResolvedPluginCandidate candidate;
    late ExternalPlugin loaded;
    await tester.runAsync(() async {
      root = await Directory.systemTemp.createTemp('plugin_consent_ui_');
      final signed = await _signedCandidate();
      candidate = signed.$2;
      service = PluginStoreService(
        rootDirectory: Directory('${root.path}${Platform.pathSeparator}host'),
      );
      await service.installOrUpdate(candidate, userApproved: true);
      loaded = await service.loadActive(_pluginId);
      expect(
        await service.consentStore.hasConsent(
          pluginId: _pluginId,
          publisherKeyId: signed.$1.keyId,
          source: candidate.source.canonical,
          permissions: loaded.manifest.permissions,
        ),
        isFalse,
      );
    });
    final state = AppState();
    addTearDown(() async {
      state.dispose();
      service.close();
      if (await root.exists()) await root.delete(recursive: true);
    });

    Future<void> pumpPage(Key key, String viewId, ExternalPlugin plugin) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: state,
          child: MaterialApp(
            home: ExternalPluginPage(
              key: key,
              pluginId: _pluginId,
              viewId: viewId,
              pluginOverride: plugin,
              consentStoreOverride: service.consentStore,
            ),
          ),
        ),
      );
      await tester.pump();
    }

    expect(loaded.views.page('grades')!.onLoad, 'calc');
    expect(loaded.views.page('grades')!.actions['calc'], 'calc');
    await pumpPage(const Key('first'), 'grades', loaded);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.textContaining('允许运行「授权复用演示」'), findsOneWidget);
    expect(find.text('42'), findsNothing);
    await tester.tap(find.text('同意并运行'));
    await _settleIo(tester);
    expect(find.text('42'), findsOneWidget);
    expect(find.textContaining('允许运行「授权复用演示」'), findsNothing);

    await pumpPage(const Key('rebuilt'), 'grades', loaded);
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('42'), findsOneWidget);
    expect(find.textContaining('允许运行「授权复用演示」'), findsNothing);

    await pumpPage(const Key('switched'), 'home', loaded);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.text('开始计算'));
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('42'), findsOneWidget);
    expect(find.textContaining('允许运行「授权复用演示」'), findsNothing);

    late PluginStoreService restarted;
    late ExternalPlugin reloaded;
    await tester.runAsync(() async {
      restarted = PluginStoreService(
        rootDirectory: Directory('${root.path}${Platform.pathSeparator}host'),
      );
      reloaded = await restarted.loadActive(_pluginId);
      expect(
        await restarted.consentStore.hasConsent(
          pluginId: _pluginId,
          publisherKeyId: reloaded.publisherKeyId,
          source: reloaded.source,
          permissions: reloaded.manifest.permissions,
        ),
        isTrue,
      );
    });
    addTearDown(restarted.close);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: ExternalPluginPage(
            key: const Key('restarted'),
            pluginId: _pluginId,
            viewId: 'grades',
            pluginOverride: reloaded,
            consentStoreOverride: restarted.consentStore,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('42'), findsOneWidget);
    expect(find.textContaining('允许运行「授权复用演示」'), findsNothing);
  });

  testWidgets('取消不记为同意；撤回后同页下一次动作重新确认', (tester) async {
    late Directory dir;
    late PluginConsentStore store;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('plugin_consent_cancel_');
      store = PluginConsentStore(dir);
      await store.hasConsent(
        pluginId: _pluginId,
        publisherKeyId: 'ed25519:abcdef0123456789',
        source: 'local://bundle/demo.zip',
        permissions: _plugin().manifest.permissions,
      );
    });
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final state = AppState();
    addTearDown(state.dispose);
    final plugin = _plugin(
      publisherKeyId: 'ed25519:abcdef0123456789',
      source: 'local://bundle/demo.zip',
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: ExternalPluginPage(
            pluginId: _pluginId,
            viewId: 'home',
            pluginOverride: plugin,
            consentStoreOverride: store,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 80));

    await tester.tap(find.text('开始计算'));
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.textContaining('允许运行「授权复用演示」'), findsOneWidget);
    await tester.tap(find.text('暂不运行'));
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('42'), findsNothing);
    expect(
      await tester.runAsync(
        () => store.hasConsent(
          pluginId: _pluginId,
          publisherKeyId: 'ed25519:abcdef0123456789',
          source: 'local://bundle/demo.zip',
          permissions: plugin.manifest.permissions,
        ),
      ),
      isFalse,
    );

    await tester.tap(find.text('开始计算'));
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.textContaining('允许运行「授权复用演示」'), findsOneWidget);
    await tester.tap(find.text('同意并运行'));
    await _settleIo(tester);
    expect(find.text('42'), findsOneWidget);

    await tester.runAsync(() => store.revokePlugin(_pluginId));
    await tester.tap(find.text('开始计算'));
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.textContaining('允许运行「授权复用演示」'), findsOneWidget);
    await tester.tap(find.text('暂不运行'));
    await tester.pump(const Duration(milliseconds: 120));
  });

  testWidgets('新增权限或源时重新确认，越权源仍被拒绝', (tester) async {
    late Directory dir;
    late PluginConsentStore store;
    final plugin = _plugin(
      publisherKeyId: 'ed25519:abcdef0123456789',
      source: 'local://bundle/demo.zip',
    );
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('plugin_consent_change_');
      store = PluginConsentStore(dir);
      await store.remember(
        pluginId: _pluginId,
        publisherKeyId: 'ed25519:abcdef0123456789',
        source: 'local://bundle/demo.zip',
        permissions: plugin.manifest.permissions,
        kind: 'page',
      );
    });
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final state = AppState();
    addTearDown(state.dispose);

    final changed = _plugin(
      permissions: const [
        {
          'capability': 'network.request',
          'origins': ['https://school.example', 'https://new.example'],
        },
        {'capability': 'data.read', 'origins': <Object?>[]},
      ],
      publisherKeyId: 'ed25519:abcdef0123456789',
      source: 'local://bundle/demo.zip',
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: ExternalPluginPage(
            pluginId: _pluginId,
            viewId: 'home',
            pluginOverride: changed,
            consentStoreOverride: store,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.text('开始计算'));
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.textContaining('允许运行「授权复用演示」'), findsOneWidget);
    expect(find.textContaining('data.read'), findsOneWidget);
    expect(find.textContaining('https://new.example'), findsOneWidget);
    await tester.tap(find.text('暂不运行'));
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('42'), findsNothing);

    await tester.tap(find.text('开始计算'));
    await tester.pump(const Duration(milliseconds: 120));
    await tester.tap(find.text('同意并运行'));
    await _settleIo(tester);
    expect(find.text('42'), findsOneWidget);
    expect(
      await tester.runAsync(
        () => store.hasConsent(
          pluginId: _pluginId,
          publisherKeyId: 'ed25519:abcdef0123456789',
          source: 'local://bundle/demo.zip',
          permissions: changed.manifest.permissions,
        ),
      ),
      isTrue,
    );
  });

  testWidgets('并发打开同一插件页面只弹一次授权确认', (tester) async {
    late Directory dir;
    late PluginConsentStore store;
    final plugin = _plugin(
      publisherKeyId: 'ed25519:abcdef0123456789',
      source: 'local://bundle/demo.zip',
    );
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('plugin_consent_race_');
      store = PluginConsentStore(dir);
      await store.hasConsent(
        pluginId: _pluginId,
        publisherKeyId: 'ed25519:abcdef0123456789',
        source: 'local://bundle/demo.zip',
        permissions: plugin.manifest.permissions,
      );
    });
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: Column(
            children: [
              Expanded(
                child: ExternalPluginPage(
                  key: const Key('page-a'),
                  pluginId: _pluginId,
                  viewId: 'grades',
                  pluginOverride: plugin,
                  consentStoreOverride: store,
                ),
              ),
              Expanded(
                child: ExternalPluginPage(
                  key: const Key('page-b'),
                  pluginId: _pluginId,
                  viewId: 'grades',
                  pluginOverride: plugin,
                  consentStoreOverride: store,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.textContaining('允许运行「授权复用演示」'), findsOneWidget);
    await tester.tap(find.text('同意并运行'));
    await _settleIo(tester);
    expect(find.text('42'), findsNWidgets(2));
    expect(find.textContaining('允许运行「授权复用演示」'), findsNothing);
  });

  testWidgets('已有运行授权时写回仍需每次显式确认', (tester) async {
    late Directory dir;
    late PluginConsentStore store;
    final permissions = const [
      {
        'capability': 'network.request',
        'origins': ['https://school.example'],
      },
      {'capability': 'data.write', 'origins': <Object?>[]},
    ];
    final plugin = _plugin(
      permissions: permissions,
      publisherKeyId: 'ed25519:abcdef0123456789',
      source: 'local://bundle/demo.zip',
    );
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('plugin_consent_writeback_');
      store = PluginConsentStore(dir);
      await store.remember(
        pluginId: _pluginId,
        publisherKeyId: 'ed25519:abcdef0123456789',
        source: 'local://bundle/demo.zip',
        permissions: plugin.manifest.permissions,
        kind: 'page',
      );
    });
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final state = _WritebackState();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: ExternalPluginPage(
            pluginId: _pluginId,
            viewId: 'home',
            pluginOverride: plugin,
            consentStoreOverride: store,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.text('执行同步'));
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.textContaining('允许运行「授权复用演示」'), findsNothing);
    expect(find.text('确认写回同步结果？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pump(const Duration(milliseconds: 150));
    expect(state.committed, isFalse);
    await tester.tap(find.text('执行同步'));
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('确认写回同步结果？'), findsOneWidget);
    await tester.tap(find.text('确认写回'));
    await tester.pump(const Duration(milliseconds: 150));
    expect(state.committed, isTrue);
  });

  testWidgets('运行页复用授权记录并在撤回后重新确认', (tester) async {
    late Directory dir;
    late PluginConsentStore store;
    final plugin =
        ExternalPlugin.fromJson(
          manifestSource: jsonEncode({
            ..._manifest(),
            'contributes': [
              {'slot': 'source.adapter', 'flow': 'calc', 'view': 'home'},
            ],
          }),
          flowsSource: jsonEncode(_flows()),
          viewsSource: jsonEncode(_views()),
        ).withInstallIdentity(
          publisherKeyId: 'ed25519:abcdef0123456789',
          source: 'local://bundle/demo.zip',
        );
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('plugin_consent_run_');
      store = PluginConsentStore(dir);
      await store.hasConsent(
        pluginId: _pluginId,
        publisherKeyId: 'ed25519:abcdef0123456789',
        source: 'local://bundle/demo.zip',
        permissions: plugin.manifest.permissions,
      );
    });
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final state = _WritebackState();
    addTearDown(state.dispose);

    Future<void> pumpRun(Key key) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: state,
          child: MaterialApp(
            home: DeclarativePluginRunPage(
              key: key,
              pluginId: _pluginId,
              pluginOverride: plugin,
              transportOverride: _NoopTransport(),
              consentStoreOverride: store,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
    }

    await pumpRun(const Key('run-first'));
    await tester.tap(find.text('运行并生成预览'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.textContaining('允许运行「授权复用演示」'), findsOneWidget);
    await tester.tap(find.text('同意并运行'));
    await _settleIo(tester);
    expect(find.textContaining('写回预览 · 综合'), findsOneWidget);

    await pumpRun(const Key('run-second'));
    await tester.tap(find.text('运行并生成预览'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.textContaining('允许运行「授权复用演示」'), findsNothing);
    expect(find.textContaining('写回预览 · 综合'), findsOneWidget);

    await tester.runAsync(() => store.revokePlugin(_pluginId));
    await tester.tap(find.text('运行并生成预览'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.textContaining('允许运行「授权复用演示」'), findsOneWidget);
  });

  testWidgets('插件管理页提供可见的撤回授权入口', (tester) async {
    late Directory dir;
    late _StaticStore store;
    final plugin = _plugin(
      publisherKeyId: 'ed25519:abcdef0123456789',
      source: 'local://bundle/demo.zip',
    );
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('plugin_consent_manage_');
      store = _StaticStore(
        Directory('${dir.path}${Platform.pathSeparator}host'),
        plugin,
      );
      await store.consentStore.remember(
        pluginId: _pluginId,
        publisherKeyId: 'ed25519:abcdef0123456789',
        source: 'local://bundle/demo.zip',
        permissions: plugin.manifest.permissions,
        kind: 'page',
      );
    });
    addTearDown(() async {
      store.close();
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    await tester.pumpWidget(MaterialApp(home: PluginManagerPage(store: store)));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('撤回授权'), findsOneWidget);
    await tester.tap(find.text('撤回授权'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.textContaining('已撤回运行授权'), findsOneWidget);
    expect(
      await tester.runAsync(
        () => store.consentStore.hasConsent(
          pluginId: _pluginId,
          publisherKeyId: 'ed25519:abcdef0123456789',
          source: 'local://bundle/demo.zip',
          permissions: plugin.manifest.permissions,
        ),
      ),
      isFalse,
    );
  });

  testWidgets('动作表单先完成授权确认，不在表单上叠加权限弹窗', (tester) async {
    late Directory dir;
    late PluginConsentStore store;
    final permissions = const [
      {
        'capability': 'network.request',
        'origins': ['https://school.example'],
      },
    ];
    final views = {
      'schemaVersion': 2,
      'pages': {
        'home': {
          'title': '综合',
          'actions': {'calc': 'calc'},
          'root': {
            'type': 'column',
            'children': [
              {
                'type': 'dialog',
                'label': '打开试算',
                'title': '试算表单',
                'action': 'calc',
                'fields': [
                  {'name': 'x', 'label': 'X'},
                ],
                'children': [
                  {'type': 'styledText', 'value': '表单内容'},
                ],
              },
            ],
          },
        },
      },
    };
    final plugin =
        ExternalPlugin.fromJson(
          manifestSource: jsonEncode(_manifest(permissions: permissions)),
          flowsSource: jsonEncode(_flows()),
          viewsSource: jsonEncode(views),
        ).withInstallIdentity(
          publisherKeyId: 'ed25519:abcdef0123456789',
          source: 'local://bundle/demo.zip',
        );
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('plugin_consent_dialog_');
      store = PluginConsentStore(dir);
      await store.hasConsent(
        pluginId: _pluginId,
        publisherKeyId: 'ed25519:abcdef0123456789',
        source: 'local://bundle/demo.zip',
        permissions: plugin.manifest.permissions,
      );
    });
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: ExternalPluginPage(
            pluginId: _pluginId,
            viewId: 'home',
            pluginOverride: plugin,
            consentStoreOverride: store,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.text('打开试算'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.textContaining('允许运行「授权复用演示」'), findsOneWidget);
    expect(find.text('试算表单'), findsNothing);
    await tester.tap(find.text('暂不运行'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('试算表单'), findsNothing);

    await tester.tap(find.text('打开试算'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.tap(find.text('同意并运行'));
    await _settleIo(tester);
    expect(find.text('试算表单'), findsOneWidget);
    expect(find.textContaining('允许运行「授权复用演示」'), findsNothing);
  });
}
