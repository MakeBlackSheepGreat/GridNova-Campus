import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_marketplace.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_store_service.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_package_bridge.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_package.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_signing.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_source.dart';
import 'package:gridnova_campus/ui/external_plugin_page.dart';
import 'package:gridnova_campus/ui/plugin_manager_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

const String _pluginId = 'org.demo.tlsui';
const String _origin = 'https://selfsigned.example:8443';
const String _otherOrigin = 'https://other.example';

class _ScriptedTransport implements NetworkTransport {
  final List<Uri> requests = <Uri>[];
  final Map<String, List<PluginFailure?>> failuresByOrigin =
      <String, List<PluginFailure?>>{};

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    requests.add(request.url);
    final origin = originOf(request.url);
    final queue = failuresByOrigin[origin];
    final failure = queue != null && queue.isNotEmpty
        ? queue.removeAt(0)
        : null;
    if (failure != null) throw failure;
    return const TransportResponse(status: 200, body: '{"ok":true}');
  }
}

class _TestTlsStore extends PluginStoreService {
  _TestTlsStore({
    required super.rootDirectory,
    required this.installedItem,
    required this.externalPlugin,
  });

  InstalledPlugin installedItem;
  final ExternalPlugin externalPlugin;

  @override
  Future<List<InstalledPlugin>> listInstalled() async => [installedItem];

  @override
  Future<InstalledPlugin?> installed(String pluginId) async =>
      pluginId == installedItem.pluginId ? installedItem : null;

  @override
  Future<ExternalPlugin> describeInstalled(String pluginId) async =>
      externalPlugin;

  @override
  Future<ExternalPlugin> loadActive(String pluginId) async => externalPlugin;
}

Map<String, Object?> _manifest(List<String> origins) => {
  'schemaVersion': 2,
  'id': _pluginId,
  'name': '自签证书 UI 测试',
  'description': '合成 TLS 例外 UI 测试',
  'functionType': 'page',
  'category': 'tools',
  'version': '0.1.0',
  'hostRange': '>=1.0.0 <2.0.0',
  'license': 'MIT',
  'permissions': [
    {'capability': 'network.request', 'origins': origins},
  ],
  'dependencies': <Object?>[],
  'entry': {'flows': 'flows.json', 'views': 'views.json'},
  'contributes': [
    {'slot': 'ui.page', 'flow': 'load', 'view': 'home'},
  ],
};

List<Map<String, Object?>> _requestSteps(List<String> urls) => [
  for (var i = 0; i < urls.length; i++)
    {
      'id': 'req$i',
      'op': 'request',
      'method': 'GET',
      'url': urls[i],
      'responseType': 'json',
      'saveAs': 'resp$i',
    },
  {'id': 'emitOk', 'op': 'set', 'value': '完成', 'saveAs': 'statusText'},
  {'id': 'out', 'op': 'emit', 'input': 'statusText', 'saveAs': 'statusText'},
];

Map<String, Object?> _views() => {
  'schemaVersion': 2,
  'pages': {
    'home': {
      'title': 'TLS',
      'actions': {'run': 'load'},
      'root': {
        'type': 'column',
        'children': [
          {'type': 'button', 'label': '开始加载', 'action': 'run'},
          {'type': 'styledText', 'value': '待命'},
        ],
      },
    },
  },
};

class _Fixture {
  _Fixture({
    required this.store,
    required this.state,
    required this.plugin,
    required this.root,
  });

  final _TestTlsStore store;
  final AppState state;
  final ExternalPlugin plugin;
  final Directory root;

  Future<void> dispose() async {
    state.dispose();
    store.close();
    if (root.existsSync()) root.deleteSync(recursive: true);
  }
}

Future<_Fixture> _fixture({
  List<String> origins = const [_origin, _otherOrigin],
  List<String> urls = const ['$_origin/login'],
}) async {
  final root = Directory.systemTemp.createTempSync('tls_ui_');
  final keyPair = await PublisherKeyPair.generate();
  final source = const PluginSourceRef(
    provider: PluginSourceProvider.github,
    owner: 'demo',
    repo: 'plugins',
  );
  final manifest = _manifest(origins);
  final flows = {
    'schemaVersion': 2,
    'flows': {
      'load': {'id': 'load', 'steps': _requestSteps(urls)},
    },
  };
  final package = PluginPackage.fromSources(
    manifest: manifest,
    flows: flows,
    views: _views(),
  );
  final plugin = package.toExternalPlugin().withInstallIdentity(
    publisherKeyId: keyPair.keyId,
    source: source.canonical,
  );
  final store = _TestTlsStore(
    rootDirectory: Directory('${root.path}${Platform.pathSeparator}host'),
    installedItem: InstalledPlugin(
      pluginId: _pluginId,
      activeVersion: '0.1.0',
      enabled: true,
      versions: const ['0.1.0'],
      previousVersion: null,
      source: source.canonical,
    ),
    externalPlugin: plugin,
  );
  await store.consentStore.rememberInstallConsent(
    pluginId: _pluginId,
    publisherKeyId: keyPair.keyId,
    source: source.canonical,
    permissions: plugin.manifest.permissions,
  );
  final state = AppState(pluginStore: store);
  return _Fixture(store: store, state: state, plugin: plugin, root: root);
}

Future<void> _settle(WidgetTester tester, [int turns = 8]) async {
  for (var i = 0; i < turns; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
}

Future<void> _tapStart(WidgetTester tester) async {
  await _settle(tester, 6);
  await tester.tap(find.text('开始加载'));
  await _settle(tester, 8);
}

void main() {
  const tlsFailure = PluginFailure('SESSION_TRANSPORT_TLS', '会话 TLS 握手失败');
  const networkFailure = PluginFailure('SESSION_TRANSPORT_NETWORK', '会话网络连接失败');

  testWidgets('默认取消不写入授权，保持严格策略且不自动重试', (tester) async {
    final f = (await tester.runAsync(_fixture))!;
    addTearDown(f.dispose);
    final transport = _ScriptedTransport()
      ..failuresByOrigin[_origin] = [tlsFailure, tlsFailure];
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: f.state,
        child: MaterialApp(
          home: ExternalPluginPage(
            pluginId: _pluginId,
            store: f.store,
            transportOverride: transport,
          ),
        ),
      ),
    );
    await _tapStart(tester);

    expect(find.text('信任此自签证书站点？'), findsOneWidget);
    expect(find.text(_origin), findsOneWidget);
    expect(find.textContaining('会话 Cookie、登录凭据'), findsOneWidget);
    expect(transport.requests, hasLength(1));

    await tester.tap(find.byKey(const Key('tls-exception-cancel')));
    await _settle(tester, 6);
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('信任此自签证书站点？'), findsNothing);
    expect(find.textContaining('SESSION_TRANSPORT_TLS'), findsWidgets);
    expect(transport.requests, hasLength(1));
    expect(f.state.pluginSessionTransport.tlsExceptionPolicy.isStrict, isTrue);
    expect(
      await tester.runAsync(
        () => f.state.hasPluginTlsException(_pluginId, _origin),
      ),
      isFalse,
    );
  });

  testWidgets('确认后持久化精确 origin，retry 只一次且二次失败不再弹窗', (tester) async {
    final f = (await tester.runAsync(() => _fixture(origins: [_origin])))!;
    addTearDown(f.dispose);
    // 每次点击消耗「首轮 + 自动重试」两次请求，排队四次才能让第二次点击也
    // 真的两次都失败；否则第二次点击会失败一次后成功，断言就落到成功反馈上。
    final transport = _ScriptedTransport()
      ..failuresByOrigin[_origin] = [
        tlsFailure,
        tlsFailure,
        tlsFailure,
        tlsFailure,
      ];
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: f.state,
        child: MaterialApp(
          home: ExternalPluginPage(
            pluginId: _pluginId,
            store: f.store,
            transportOverride: transport,
          ),
        ),
      ),
    );
    await _tapStart(tester);
    expect(find.text('仅信任此站点并重试'), findsOneWidget);

    await tester.tap(find.byKey(const Key('tls-exception-trust')));
    await _settle(tester, 10);

    expect(transport.requests, hasLength(2));
    expect(find.text('信任此自签证书站点？'), findsNothing);
    expect(find.textContaining('已重试一次仍失败'), findsOneWidget);
    expect(
      await tester.runAsync(
        () => f.state.hasPluginTlsException(_pluginId, _origin),
      ),
      isTrue,
    );
    expect(
      f.state.pluginSessionTransport.tlsExceptionPolicy.originsForSession(
        '$_pluginId#session',
      ),
      {_origin},
    );

    await _tapStart(tester);
    expect(transport.requests, hasLength(4));
    expect(find.text('信任此自签证书站点？'), findsNothing);
    expect(find.textContaining('已重试一次仍失败'), findsOneWidget);
  });

  testWidgets('同 scope 已记录时自动重试不再问，网络错误与多候选 origin 不误弹', (tester) async {
    final f = (await tester.runAsync(() async {
      final created = await _fixture();
      await created.state.authorizePluginTlsException(_pluginId, _origin);
      return created;
    }))!;
    addTearDown(f.dispose);
    expect(
      await tester.runAsync(
        () => f.state.hasPluginTlsException(_pluginId, _origin),
      ),
      isTrue,
    );

    final reuseTransport = _ScriptedTransport()
      ..failuresByOrigin[_origin] = [tlsFailure, null];
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: f.state,
        child: MaterialApp(
          home: ExternalPluginPage(
            key: const Key('reuse'),
            pluginId: _pluginId,
            store: f.store,
            transportOverride: reuseTransport,
          ),
        ),
      ),
    );
    await _tapStart(tester);
    await _settle(tester, 6);
    expect(reuseTransport.requests, hasLength(2));
    expect(find.text('信任此自签证书站点？'), findsNothing);
    // 自动重试成功后要有可见反馈；该流程没有声明 info 变量，走通用文案。
    expect(find.text('操作已完成'), findsOneWidget);

    final networkTransport = _ScriptedTransport()
      ..failuresByOrigin[_origin] = [networkFailure];
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: f.state,
        child: MaterialApp(
          home: ExternalPluginPage(
            key: const Key('network'),
            pluginId: _pluginId,
            store: f.store,
            transportOverride: networkTransport,
          ),
        ),
      ),
    );
    await _tapStart(tester);
    expect(find.text('信任此自签证书站点？'), findsNothing);
    expect(find.textContaining('SESSION_TRANSPORT_NETWORK'), findsOneWidget);

    final multiTransport = _ScriptedTransport()
      ..failuresByOrigin[_otherOrigin] = [tlsFailure];
    final multiFixture = (await tester.runAsync(
      () => _fixture(urls: ['$_origin/login', '$_otherOrigin/home']),
    ))!;
    addTearDown(multiFixture.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: multiFixture.state,
        child: MaterialApp(
          home: ExternalPluginPage(
            key: const Key('multi'),
            pluginId: _pluginId,
            store: multiFixture.store,
            transportOverride: multiTransport,
          ),
        ),
      ),
    );
    await _tapStart(tester);
    expect(find.text('信任此自签证书站点？'), findsNothing);
    expect(find.textContaining('SESSION_TRANSPORT_TLS'), findsOneWidget);
  });

  testWidgets('插件管理页撤回已授权源后立即恢复 strict', (tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final f = (await tester.runAsync(() async {
      final created = await _fixture(origins: [_origin]);
      await created.state.authorizePluginTlsException(_pluginId, _origin);
      return created;
    }))!;
    addTearDown(f.dispose);
    await _settle(tester, 4);
    expect(
      await tester.runAsync(
        () async => f.state.pluginSessionTransport.tlsExceptionPolicy.isStrict,
      ),
      isFalse,
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: f.state,
        child: MaterialApp(home: PluginManagerPage(store: f.store)),
      ),
    );
    await _settle(tester, 8);

    expect(find.text(_origin), findsOneWidget);
    await tester.tap(find.byKey(Key('revoke-tls-$_origin')));
    await _settle(tester, 10);

    expect(f.state.pluginSessionTransport.tlsExceptionPolicy.isStrict, isTrue);
    expect(
      await tester.runAsync(
        () => f.state.hasPluginTlsException(_pluginId, _origin),
      ),
      isFalse,
    );
    expect(find.byKey(Key('revoke-tls-$_origin')), findsNothing);
  });
}
