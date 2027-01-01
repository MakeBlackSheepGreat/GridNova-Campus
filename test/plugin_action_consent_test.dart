import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_marketplace.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_store_service.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_consent.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_package.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_signing.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_source.dart';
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
  {'capability': 'data.write', 'origins': <Object?>[]},
];

Map<String, Object?> _manifest({
  String version = '0.1.0',
  List<Map<String, Object?>> permissions = _defaultPermissions,
}) => {
  'schemaVersion': 2,
  'id': _pluginId,
  'name': '授权复用演示',
  'description': '合成插件授权回归',
  'functionType': 'page',
  'category': 'tools',
  'version': version,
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
  },
};

Map<String, Object?> _views() => {
  'schemaVersion': 2,
  'pages': {
    'home': {
      'title': '综合',
      'actions': {'calc': 'calc'},
      'root': {
        'type': 'column',
        'children': [
          {
            'type': 'styledText',
            'value': {'field': 'sum'},
            'style': 'headline',
          },
          {'type': 'button', 'label': '开始计算', 'action': 'calc'},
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
  String version = '0.1.0',
  List<Map<String, Object?>> permissions = _defaultPermissions,
  String? publisherKeyId,
  String? source,
}) => ExternalPlugin.fromJson(
  manifestSource: jsonEncode(
    _manifest(version: version, permissions: permissions),
  ),
  flowsSource: jsonEncode(_flows()),
  viewsSource: jsonEncode(_views()),
).withInstallIdentity(publisherKeyId: publisherKeyId, source: source);

Future<(PublisherKeyPair, ResolvedPluginCandidate)> _signedCandidate({
  PublisherKeyPair? key,
  String version = '0.1.0',
  List<Map<String, Object?>> permissions = _defaultPermissions,
}) async {
  final publisherKey = key ?? await PublisherKeyPair.generate();
  final package = PluginPackage.fromSources(
    manifest: _manifest(version: version, permissions: permissions),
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
    signature: await publisherKey.sign(package),
    publisher: PublisherDescriptor.fromKey(publisherKey.publicKey),
  );
  return (publisherKey, candidate);
}

Future<void> _pumpFrames(WidgetTester tester, [int frames = 8]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _settleIo(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 200)),
  );
  await _pumpFrames(tester, 10);
}

class _NoopTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) async =>
      const TransportResponse(status: 200, body: '{}');
}

class _StaticStore extends PluginStoreService {
  _StaticStore(Directory rootDirectory, this.plugin)
    : super(rootDirectory: rootDirectory);

  ExternalPlugin plugin;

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

  @override
  Future<ExternalPlugin> loadActive(String pluginId) async => plugin;
}

Directory _tempDir(String prefix) {
  final dir = Directory.systemTemp.createTempSync(prefix);
  addTearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });
  return dir;
}

void main() {
  test('授权指纹区分安装确认与旧运行记录，按插件/发布者/来源/权限源隔离并可撤回', () async {
    final dir = _tempDir('plugin_consent_unit_');
    final store = PluginConsentStore(dir);
    final permissions = [
      const PermissionRequest(
        capability: PluginCapability.networkRequest,
        origins: ['https://a.example'],
      ),
      const PermissionRequest(capability: PluginCapability.dataWrite),
    ];
    await store.rememberInstallConsent(
      pluginId: _pluginId,
      publisherKeyId: 'ed25519:abcdef0123456789',
      source: 'local://bundle/demo.zip',
      permissions: permissions,
    );
    expect(
      await store.hasRuntimeAuthorization(
        pluginId: _pluginId,
        publisherKeyId: 'ed25519:abcdef0123456789',
        source: 'local://bundle/demo.zip',
        permissions: permissions.reversed,
      ),
      isTrue,
    );
    final restarted = PluginConsentStore(dir);
    expect(
      await restarted.hasInstallConsent(
        pluginId: _pluginId,
        publisherKeyId: 'ed25519:abcdef0123456789',
        source: 'local://bundle/demo.zip',
        permissions: permissions,
      ),
      isTrue,
    );
    expect(
      await restarted.hasRuntimeAuthorization(
        pluginId: _pluginId,
        publisherKeyId: 'ed25519:ffffffffffffffff',
        source: 'local://bundle/demo.zip',
        permissions: permissions,
      ),
      isFalse,
    );
    // 本地安装包换文件名不算范围变化：来源按插件身份归一，否则每次升级
    // 都会撤销授权并连带清掉宿主会话。
    expect(
      await restarted.hasRuntimeAuthorization(
        pluginId: _pluginId,
        publisherKeyId: 'ed25519:abcdef0123456789',
        source: 'local://bundle/other.zip',
        permissions: permissions,
      ),
      isTrue,
    );
    // 托管来源不同仍然判定为不同范围。
    expect(
      await restarted.hasRuntimeAuthorization(
        pluginId: _pluginId,
        publisherKeyId: 'ed25519:abcdef0123456789',
        source: 'https://github.com/other/plugins',
        permissions: permissions,
      ),
      isFalse,
    );
    expect(
      await restarted.hasRuntimeAuthorization(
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

    await restarted.remember(
      pluginId: _pluginId,
      publisherKeyId: 'ed25519:abcdef0123456789',
      source: 'local://bundle/demo.zip',
      permissions: permissions,
      kind: 'page',
    );
    expect(
      await restarted.hasRuntimeAuthorization(
        pluginId: _pluginId,
        publisherKeyId: 'ed25519:abcdef0123456789',
        source: 'local://bundle/demo.zip',
        permissions: permissions,
      ),
      isTrue,
    );
    await restarted.revokePlugin(_pluginId);
    expect(
      await PluginConsentStore(dir).hasRuntimeAuthorization(
        pluginId: _pluginId,
        publisherKeyId: 'ed25519:abcdef0123456789',
        source: 'local://bundle/demo.zip',
        permissions: permissions,
      ),
      isFalse,
    );
  });

  test('损坏的授权记录按未授权处理，重新写入后恢复可用', () async {
    final dir = _tempDir('plugin_consent_bad_');
    await File(
      '${dir.path}${Platform.pathSeparator}plugin_consents.json',
    ).writeAsString('{not-json');
    final store = PluginConsentStore(dir);
    final plugin = _plugin();
    expect(
      await store.hasRuntimeAuthorization(
        pluginId: _pluginId,
        permissions: plugin.manifest.permissions,
      ),
      isFalse,
    );
    await store.rememberInstallConsent(
      pluginId: _pluginId,
      permissions: plugin.manifest.permissions,
    );
    expect(
      await PluginConsentStore(dir).hasInstallConsent(
        pluginId: _pluginId,
        permissions: plugin.manifest.permissions,
      ),
      isTrue,
    );
  });

  test('HostBroker 仍拒绝授权范围外的源与未授权能力', () async {
    final plugin = _plugin();
    final grant = PluginGrant.fromManifestApproved(plugin.manifest);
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

  testWidgets('商店安装确认写入安装授权，页面/onLoad/重建/冷启动均不再弹窗', (tester) async {
    late Directory root;
    late PluginStoreService service;
    late ResolvedPluginCandidate candidate;
    late ExternalPlugin loaded;
    late PublisherKeyPair key;
    await tester.runAsync(() async {
      root = await Directory.systemTemp.createTemp('plugin_consent_install_');
      final signed = await _signedCandidate();
      key = signed.$1;
      candidate = signed.$2;
      service = PluginStoreService(
        rootDirectory: Directory('${root.path}${Platform.pathSeparator}host'),
      );
      await service.installOrUpdate(
        candidate,
        userApproved: true,
        permissionsConfirmed: true,
      );
      loaded = await service.loadActive(_pluginId);
      expect(
        await service.consentStore.hasInstallConsent(
          pluginId: _pluginId,
          publisherKeyId: key.keyId,
          source: loaded.source,
          permissions: loaded.manifest.permissions,
        ),
        isTrue,
      );
      expect(loaded.source, candidate.source.canonical);
    });
    final state = AppState();
    addTearDown(() async {
      state.dispose();
      service.close();
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    Future<void> pumpPage(
      Key keyValue,
      String viewId,
      ExternalPlugin plugin,
    ) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: state,
          child: MaterialApp(
            home: ExternalPluginPage(
              key: keyValue,
              pluginId: _pluginId,
              viewId: viewId,
              pluginOverride: plugin,
              consentStoreOverride: service.consentStore,
            ),
          ),
        ),
      );
      await _pumpFrames(tester, 10);
    }

    await pumpPage(const Key('first'), 'grades', loaded);
    expect(find.textContaining('允许运行「授权复用演示」'), findsNothing);
    expect(find.textContaining('尚未获得本机运行授权'), findsNothing);
    expect(find.text('42'), findsOneWidget);

    await pumpPage(const Key('rebuilt'), 'home', loaded);
    expect(find.textContaining('尚未获得本机运行授权'), findsNothing);
    await tester.tap(find.text('开始计算'));
    await _pumpFrames(tester, 8);
    expect(find.text('42'), findsOneWidget);
    expect(find.textContaining('允许运行「授权复用演示」'), findsNothing);

    late PluginStoreService restarted;
    late ExternalPlugin reloaded;
    await tester.runAsync(() async {
      restarted = PluginStoreService(
        rootDirectory: Directory('${root.path}${Platform.pathSeparator}host'),
      );
      reloaded = await restarted.loadActive(_pluginId);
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
    await _pumpFrames(tester, 12);
    expect(find.text('42'), findsOneWidget);
    expect(find.textContaining('尚未获得本机运行授权'), findsNothing);
  });

  testWidgets('旧版已保存的明确同意记录继续有效，不重复询问', (tester) async {
    final dir = _tempDir('plugin_consent_legacy_');
    final store = PluginConsentStore(dir);
    final plugin = _plugin(
      publisherKeyId: 'ed25519:abcdef0123456789',
      source: 'local://bundle/demo.zip',
    );
    await store.remember(
      pluginId: _pluginId,
      publisherKeyId: 'ed25519:abcdef0123456789',
      source: 'local://bundle/demo.zip',
      permissions: plugin.manifest.permissions,
      kind: 'page',
    );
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
    await _pumpFrames(tester);
    expect(find.textContaining('尚未获得本机运行授权'), findsNothing);
    await tester.tap(find.text('开始计算'));
    await _pumpFrames(tester);
    expect(find.text('42'), findsOneWidget);
    expect(find.textContaining('允许运行「授权复用演示」'), findsNothing);
  });

  testWidgets('Agent 安装/无授权时显示非阻塞提示与去管理页启用入口，启用后正常使用', (tester) async {
    final dir = _tempDir('plugin_consent_agent_');
    final store = _StaticStore(
      Directory('${dir.path}${Platform.pathSeparator}host'),
      _plugin(),
    );
    addTearDown(store.close);
    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: ExternalPluginPage(
            pluginId: _pluginId,
            viewId: 'home',
            store: store,
          ),
        ),
      ),
    );
    await _pumpFrames(tester);
    expect(find.textContaining('允许运行「授权复用演示」'), findsNothing);
    expect(find.textContaining('尚未获得本机运行授权'), findsOneWidget);
    expect(find.text('去插件管理启用'), findsOneWidget);
    await tester.tap(find.text('开始计算'));
    await _pumpFrames(tester);
    expect(find.text('42'), findsNothing);

    await tester.tap(find.text('去插件管理启用'));
    await _pumpFrames(tester, 12);
    expect(find.byType(PluginManagerPage), findsOneWidget);
    expect(find.text('启用运行授权'), findsOneWidget);
    await tester.tap(find.text('启用运行授权'));
    await _settleIo(tester);
    expect(find.text('撤回授权'), findsOneWidget);
    expect(find.textContaining('已启用运行授权'), findsOneWidget);

    Navigator.of(tester.element(find.byType(PluginManagerPage))).pop();
    await _pumpFrames(tester, 10);
    expect(find.textContaining('尚未获得本机运行授权'), findsNothing);
    await tester.tap(find.text('开始计算'));
    await _pumpFrames(tester);
    expect(find.text('42'), findsOneWidget);
  });

  testWidgets('管理页撤回授权后页面回退为提示，权限/来源变化自动失效', (tester) async {
    final dir = _tempDir('plugin_consent_revoke_');
    final store = _StaticStore(
      Directory('${dir.path}${Platform.pathSeparator}host'),
      _plugin(),
    );
    addTearDown(store.close);
    await store.consentStore.rememberInstallConsent(
      pluginId: _pluginId,
      permissions: store.plugin.manifest.permissions,
    );
    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: ExternalPluginPage(
            pluginId: _pluginId,
            viewId: 'home',
            store: store,
          ),
        ),
      ),
    );
    await _pumpFrames(tester);
    expect(find.textContaining('尚未获得本机运行授权'), findsNothing);
    await tester.tap(find.text('开始计算'));
    await _pumpFrames(tester);
    expect(find.text('42'), findsOneWidget);

    await tester.pumpWidget(MaterialApp(home: PluginManagerPage(store: store)));
    await _pumpFrames(tester, 12);
    expect(find.text('撤回授权'), findsOneWidget);
    await tester.tap(find.text('撤回授权'));
    await _settleIo(tester);
    expect(find.text('启用运行授权'), findsOneWidget);
    expect(find.textContaining('已撤回运行授权'), findsOneWidget);
    expect(
      await store.consentStore.hasRuntimeAuthorization(
        pluginId: _pluginId,
        permissions: store.plugin.manifest.permissions,
      ),
      isFalse,
    );

    store.plugin = _plugin(
      permissions: const [
        {
          'capability': 'network.request',
          'origins': ['https://school.example', 'https://new.example'],
        },
        {'capability': 'data.write', 'origins': <Object?>[]},
      ],
    );
    await store.consentStore.rememberInstallConsent(
      pluginId: _pluginId,
      permissions: _plugin().manifest.permissions,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: ExternalPluginPage(
            key: const ValueKey('changed'),
            pluginId: _pluginId,
            viewId: 'home',
            store: store,
          ),
        ),
      ),
    );
    await _pumpFrames(tester);
    expect(find.textContaining('尚未获得本机运行授权'), findsOneWidget);
    await tester.tap(find.text('开始计算'));
    await _pumpFrames(tester);
    expect(find.text('42'), findsNothing);
  });

  test('权限扩展在安装/更新确认时生效；未确认的扩展不会自动授权', () async {
    final root = Directory.systemTemp.createTempSync('plugin_consent_expand_');
    addTearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });
    final service = PluginStoreService(
      rootDirectory: Directory('${root.path}${Platform.pathSeparator}host'),
    );
    addTearDown(service.close);
    final first = await _signedCandidate();
    final key = first.$1;
    await service.installOrUpdate(
      first.$2,
      userApproved: true,
      permissionsConfirmed: true,
    );
    final loadedFirst = await service.loadActive(_pluginId);
    expect(loadedFirst.source, first.$2.source.canonical);
    expect(
      await service.consentStore.hasInstallConsent(
        pluginId: _pluginId,
        publisherKeyId: key.keyId,
        source: loadedFirst.source,
        permissions: loadedFirst.manifest.permissions,
      ),
      isTrue,
    );

    const expanded = [
      {
        'capability': 'network.request',
        'origins': ['https://school.example', 'https://new.example'],
      },
      {'capability': 'data.write', 'origins': <Object?>[]},
    ];
    final second = await _signedCandidate(
      key: key,
      version: '0.1.1',
      permissions: expanded,
    );
    await service.installOrUpdate(
      second.$2,
      userApproved: true,
      permissionsConfirmed: true,
    );
    final loadedSecond = await service.loadActive(_pluginId);
    expect(loadedSecond.source, second.$2.source.canonical);
    expect(
      await service.consentStore.hasRuntimeAuthorization(
        pluginId: _pluginId,
        publisherKeyId: key.keyId,
        source: loadedSecond.source,
        permissions: loadedSecond.manifest.permissions,
      ),
      isTrue,
    );

    const expandedAgain = [
      {
        'capability': 'network.request',
        'origins': [
          'https://school.example',
          'https://new.example',
          'https://third.example',
        ],
      },
      {'capability': 'data.write', 'origins': <Object?>[]},
    ];
    final third = await _signedCandidate(
      key: key,
      version: '0.1.2',
      permissions: expandedAgain,
    );
    await service.installOrUpdate(
      third.$2,
      userApproved: true,
      permissionsConfirmed: false,
    );
    final loadedThird = await service.loadActive(_pluginId);
    expect(
      await service.consentStore.hasRuntimeAuthorization(
        pluginId: _pluginId,
        publisherKeyId: key.keyId,
        source: loadedThird.source,
        permissions: loadedThird.manifest.permissions,
      ),
      isFalse,
    );
  });

  test('停用再启用与同范围回滚复用授权，显式撤回和卸载清除', () async {
    final root = await Directory.systemTemp.createTemp(
      'plugin_consent_lifecycle_',
    );
    addTearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });
    final service = PluginStoreService(
      rootDirectory: Directory('${root.path}${Platform.pathSeparator}host'),
    );
    addTearDown(service.close);

    Future<bool> authorized(ExternalPlugin plugin) =>
        service.consentStore.hasRuntimeAuthorization(
          pluginId: _pluginId,
          publisherKeyId: plugin.publisherKeyId,
          source: plugin.source,
          permissions: plugin.manifest.permissions,
        );

    final first = await _signedCandidate();
    final key = first.$1;
    await service.installOrUpdate(
      first.$2,
      userApproved: true,
      permissionsConfirmed: true,
    );
    final initial = await service.loadActive(_pluginId);
    expect(await authorized(initial), isTrue);

    await service.setEnabled(_pluginId, false);
    expect((await service.installed(_pluginId))!.enabled, isFalse);
    expect(await authorized(initial), isTrue);
    await service.setEnabled(_pluginId, true);
    expect(await authorized(await service.loadActive(_pluginId)), isTrue);

    final sameScope = await _signedCandidate(key: key, version: '0.1.1');
    await service.installOrUpdate(
      sameScope.$2,
      userApproved: true,
      permissionsConfirmed: false,
    );
    final updated = await service.loadActive(_pluginId);
    expect(updated.manifest.version, '0.1.1');
    expect(await authorized(updated), isTrue);
    final rolled = await service.rollback(_pluginId);
    expect(rolled.activeVersion, '0.1.0');
    expect(await authorized(await service.loadActive(_pluginId)), isTrue);

    await service.revokeConsent(_pluginId);
    final revoked = await service.loadActive(_pluginId);
    expect(await authorized(revoked), isFalse);

    await service.consentStore.rememberInstallConsent(
      pluginId: _pluginId,
      publisherKeyId: revoked.publisherKeyId,
      source: revoked.source,
      permissions: revoked.manifest.permissions,
    );
    expect(await authorized(revoked), isTrue);
    await service.uninstall(_pluginId);
    expect(
      await service.consentStore.hasRuntimeAuthorization(
        pluginId: _pluginId,
        publisherKeyId: revoked.publisherKeyId,
        source: revoked.source,
        permissions: revoked.manifest.permissions,
      ),
      isFalse,
    );
  });

  test('恢复权限更大的旧版本前旧范围授权已失效，须重新授权', () async {
    final root = await Directory.systemTemp.createTemp(
      'plugin_consent_rollback_scope_',
    );
    addTearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });
    final service = PluginStoreService(
      rootDirectory: Directory('${root.path}${Platform.pathSeparator}host'),
    );
    addTearDown(service.close);

    Future<bool> authorized(ExternalPlugin plugin) =>
        service.consentStore.hasRuntimeAuthorization(
          pluginId: _pluginId,
          publisherKeyId: plugin.publisherKeyId,
          source: plugin.source,
          permissions: plugin.manifest.permissions,
        );

    const expanded = [
      {
        'capability': 'network.request',
        'origins': ['https://school.example', 'https://extra.example'],
      },
      {'capability': 'data.write', 'origins': <Object?>[]},
    ];
    final expandedFirst = await _signedCandidate(permissions: expanded);
    await service.installOrUpdate(
      expandedFirst.$2,
      userApproved: true,
      permissionsConfirmed: true,
    );
    expect(await authorized(await service.loadActive(_pluginId)), isTrue);

    final reduced = await _signedCandidate(
      key: expandedFirst.$1,
      version: '0.1.1',
    );
    await service.installOrUpdate(
      reduced.$2,
      userApproved: true,
      permissionsConfirmed: true,
    );
    expect(await authorized(await service.loadActive(_pluginId)), isTrue);

    final rolled = await service.rollback(_pluginId);
    expect(rolled.activeVersion, '0.1.0');
    expect(await authorized(await service.loadActive(_pluginId)), isFalse);
  });
}
