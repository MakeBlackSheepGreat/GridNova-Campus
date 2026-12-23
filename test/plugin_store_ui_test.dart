import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_marketplace.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_store_service.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_package.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_signing.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_source.dart';
import 'package:gridnova_campus/ui/plugin_manager_page.dart';
import 'package:gridnova_campus/ui/external_plugin_page.dart';
import 'package:gridnova_campus/ui/home_page.dart';
import 'package:gridnova_campus/ui/plugin_store_page.dart';
import 'package:gridnova_campus/ui/settings_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

const _fixtureDir = 'prototypes/p1_runtime/fixtures/demo_school';

Map<String, Object?> _fixture(String name) =>
    (jsonDecode(File('$_fixtureDir/$name').readAsStringSync()) as Map)
        .cast<String, Object?>();

/// 只验证界面状态机；真实下载/验签/持久化由 plugin_store_service_test 覆盖。
class _FakeStore extends PluginStoreService {
  _FakeStore(this.prepared) : super(rootDirectory: Directory.systemTemp);
  final ResolvedPluginCandidate prepared;
  final Map<String, InstalledPlugin> items = {};
  final Set<String> trusted = {};

  @override
  Future<ResolvedPluginCandidate> downloadAndVerify(
    PluginCatalogEntry entry,
  ) async => prepared;

  @override
  Future<bool> isTrustedPublisher(String keyId) async =>
      trusted.contains(keyId);

  @override
  Future<InstalledPlugin?> installed(String pluginId) async => items[pluginId];

  @override
  Future<ExternalPlugin> describeInstalled(String pluginId) async =>
      prepared.package.toExternalPlugin();

  @override
  Future<List<InstalledPlugin>> listInstalled() async {
    final list = items.values.toList()
      ..sort((a, b) => a.pluginId.compareTo(b.pluginId));
    return list;
  }

  @override
  Future<InstalledPlugin> installOrUpdate(
    ResolvedPluginCandidate candidate, {
    required bool userApproved,
  }) async {
    if (!userApproved) {
      throw const MarketException('USER_APPROVAL_REQUIRED', '需要用户确认');
    }
    trusted.add(candidate.publisher.keyId);
    final id = candidate.package.pluginId;
    final version = candidate.package.version;
    final existing = items[id];
    if (existing != null && existing.activeVersion == version) return existing;
    final next = InstalledPlugin(
      pluginId: id,
      activeVersion: version,
      enabled: existing?.enabled ?? true,
      versions: existing == null ? [version] : [...existing.versions, version],
      previousVersion: existing?.activeVersion,
      source: candidate.source.canonical,
    );
    items[id] = next;
    return next;
  }

  @override
  Future<void> setEnabled(String pluginId, bool enabled) async {
    final e = items[pluginId]!;
    items[pluginId] = InstalledPlugin(
      pluginId: e.pluginId,
      activeVersion: e.activeVersion,
      enabled: enabled,
      versions: e.versions,
      previousVersion: e.previousVersion,
      source: e.source,
    );
    revision.value++;
  }

  @override
  Future<void> uninstall(String pluginId, {bool purgeData = false}) async {
    items.remove(pluginId);
  }

  @override
  Future<InstalledPlugin> rollback(String pluginId) async {
    final e = items[pluginId]!;
    if (e.previousVersion == null) {
      throw const MarketException('NO_ROLLBACK', '没有可回滚版本');
    }
    final next = InstalledPlugin(
      pluginId: e.pluginId,
      activeVersion: e.previousVersion!,
      enabled: e.enabled,
      versions: e.versions,
      previousVersion: e.activeVersion,
      source: e.source,
    );
    items[pluginId] = next;
    return next;
  }
}

class _StoreState extends AppState {
  _StoreState(this.service);
  final PluginStoreService service;
  @override
  PluginStoreService? get pluginStore => service;
}

class _UiFixture {
  _UiFixture(this.service, this.catalogJson, this.keyId, this.candidate);
  final _FakeStore service;
  final String catalogJson;
  final String keyId;
  final ResolvedPluginCandidate candidate;

  Future<void> dispose() async => service.close();
}

Future<_UiFixture> _fixtureUi() async {
  final key = await PublisherKeyPair.generate();
  final package = PluginPackage.fromSources(
    manifest: {
      ..._fixture('manifest.json'),
      'id': 'org.demo.store',
      'name': '演示商店插件',
      'version': '0.1.0',
      'hostRange': '>=1.0.0 <2.0.0',
      'features': ['教务系统同步', '成绩与考试'],
    },
    flows: _fixture('flows.json'),
    views: _fixture('views.json'),
  );
  final signature = await key.sign(package);
  final base = 'plugins/org.demo.store/0.1.0';
  final catalog = <String, Object?>{
    'schemaVersion': 1,
    'repositories': [
      {
        'provider': 'github',
        'url': 'https://github.com/demo/plugins',
        'rawBase': 'https://raw.githubusercontent.com/demo/plugins/main/',
      },
    ],
    'plugins': [
      {
        'id': 'org.demo.store',
        'name': '演示商店插件',
        'summary': '合成安装界面测试插件',
        'version': '0.1.0',
        'channel': 'beta',
        'hostRange': '>=1.0.0 <2.0.0',
        'supportedAppVersions': '>=5.2.0-pre.1 <6.0.0',
        'tags': ['gridnova.campus.plugin', 'tools', 'demo'],
        'functionType': 'page',
        'category': 'tools',
        'sizeBytes': package.bytes.length,
        'sha256': sha256Hex(package.bytes),
        'publisherKeyId': key.keyId,
        'permissions': <Object?>[],
        'features': <Object?>['合成入口'],
        'privacy': {
          'collectsAccount': false,
          'collectsCookies': false,
          'readsAcademicData': false,
        },
        'paths': {
          'artifact': '$base/plugin.gnplugin',
          'signature': '$base/plugin.sig.json',
          'publisher': '$base/publisher.json',
        },
      },
    ],
  };
  final origins = parseCatalogOrigins(catalog);
  final candidate = ResolvedPluginCandidate(
    source: origins.single.source,
    descriptorUri: Uri.parse(
      'https://raw.githubusercontent.com/demo/plugins/main/$base/publisher.json',
    ),
    artifactUri: Uri.parse(
      'https://raw.githubusercontent.com/demo/plugins/main/$base/plugin.gnplugin',
    ),
    package: package,
    signature: signature,
    publisher: PublisherDescriptor.fromKey(key.publicKey),
  );
  return _UiFixture(
    _FakeStore(candidate),
    jsonEncode(catalog),
    key.keyId,
    candidate,
  );
}

Future<void> _waitForText(WidgetTester tester, String text) async {
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    if (find.text(text).evaluate().isNotEmpty) return;
  }
}

void main() {
  testWidgets('商店页下载验签后弹出确认，取消不安装，确认后显示已安装', (tester) async {
    tester.view.physicalSize = const Size(1080, 7200);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final fixture = (await tester.runAsync(_fixtureUi))!;
    addTearDown(fixture.dispose);
    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: PluginStorePage(
            loader: () async => fixture.catalogJson,
            store: fixture.service,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('演示商店插件'), findsOneWidget);
    expect(find.textContaining('插件版本 0.1.0 · beta'), findsOneWidget);
    expect(find.textContaining('支持基础软件 >=5.2.0-pre.1 <6.0.0'), findsOneWidget);
    expect(
      find.textContaining('标签：gridnova.campus.plugin · tools · demo'),
      findsOneWidget,
    );
    expect(find.widgetWithText(FilledButton, '安装'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '安装'));
    await _waitForText(tester, '确认安装 演示商店插件');
    expect(find.text('确认安装 演示商店插件'), findsOneWidget);
    expect(find.textContaining('支持基础软件 >=5.2.0-pre.1 <6.0.0'), findsWidgets);
    expect(
      find.textContaining('标签：gridnova.campus.plugin · tools · demo'),
      findsWidgets,
    );
    expect(find.textContaining('首次信任该发布者'), findsOneWidget);
    expect(find.textContaining(fixture.keyId), findsWidgets);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(await fixture.service.listInstalled(), isEmpty);
    expect(fixture.service.trusted, isEmpty);

    await tester.tap(find.widgetWithText(FilledButton, '安装'));
    await _waitForText(tester, '确认安装 演示商店插件');
    await tester.tap(find.widgetWithText(FilledButton, '信任并安装'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, '已安装'), findsOneWidget);
    final installed = await fixture.service.listInstalled();
    expect(installed.single.activeVersion, '0.1.0');
    expect(fixture.service.trusted, contains(fixture.keyId));
  });

  testWidgets('插件管理页展示第三方插件并可停用、卸载', (tester) async {
    tester.view.physicalSize = const Size(1080, 12000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final fixture = (await tester.runAsync(_fixtureUi))!;
    addTearDown(fixture.dispose);
    await fixture.service.installOrUpdate(
      fixture.candidate,
      userApproved: true,
    );
    await tester.pumpWidget(
      MaterialApp(home: PluginManagerPage(store: fixture.service)),
    );
    await tester.pumpAndSettle();
    expect(find.text('第三方插件 · 1'), findsOneWidget);
    expect(find.text('org.demo.store'), findsOneWidget);
    expect(find.text('教务系统同步'), findsOneWidget);
    expect(find.text('成绩与考试'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('第三方插件 · 1')).dy,
      lessThan(tester.getTopLeft(find.text('内置模块')).dy),
    );
    final card = find.ancestor(
      of: find.text('org.demo.store'),
      matching: find.byType(Card),
    );
    expect(
      find.descendant(of: card, matching: find.text('卸载')),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(of: card, matching: find.byType(SwitchListTile)),
    );
    await tester.pumpAndSettle();
    final disabled = await fixture.service.listInstalled();
    expect(disabled.single.enabled, isFalse);

    await tester.tap(find.descendant(of: card, matching: find.text('卸载')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '保留数据卸载'));
    await tester.pumpAndSettle();
    expect(find.text('尚未安装第三方插件'), findsOneWidget);
    expect(await fixture.service.listInstalled(), isEmpty);
  });

  testWidgets('设置页动态展示已安装外部插件入口，安装/启用后界面可见变化', (tester) async {
    tester.view.physicalSize = const Size(1080, 8000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final fixture = (await tester.runAsync(_fixtureUi))!;
    addTearDown(fixture.dispose);
    await fixture.service.installOrUpdate(
      fixture.candidate,
      userApproved: true,
    );
    final state = _StoreState(fixture.service);
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const MaterialApp(home: Scaffold(body: SettingsPage())),
      ),
    );
    await _waitForText(tester, '已安装插件');
    expect(find.text('已安装插件'), findsOneWidget);
    expect(find.text('演示商店插件'), findsOneWidget);
    expect(find.textContaining('点按运行同步'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('外部插件 manifest v2 可动态贡献主导航，停用后标签撤下', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final key = await tester.runAsync(PublisherKeyPair.generate);
    final package = PluginPackage.fromSources(
      manifest: {
        ..._fixture('manifest.json'),
        'schemaVersion': 2,
        'id': 'org.demo.nav',
        'name': '演示导航插件',
        'version': '0.1.0',
        'hostRange': '>=1.0.0 <2.0.0',
        'features': <Object?>[],
        'contributes': [
          {
            'slot': 'ui.navTab',
            'flow': 'loginAndFetch',
            'view': 'timetable',
            'id': 'demo-nav',
            'label': '演示',
            'icon': 'star',
            'order': 25,
          },
        ],
      },
      flows: _fixture('flows.json'),
      views: _fixture('views.json'),
    );
    final signature = await tester.runAsync(() => key!.sign(package));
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
      signature: signature!,
      publisher: PublisherDescriptor.fromKey(key!.publicKey),
    );
    final store = _FakeStore(candidate);
    addTearDown(store.close);
    await store.installOrUpdate(candidate, userApproved: true);
    final state = _StoreState(store);
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const MaterialApp(home: HomePage()),
      ),
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    expect(find.text('演示'), findsOneWidget);
    await tester.tap(find.text('演示'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(state.browsing.tabId, 'demo-nav');
    expect(find.text('演示导航插件'), findsNothing);
    await tester.runAsync(() => store.setEnabled('org.demo.nav', false));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('演示'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('外部插件 manifest v2 可贡献独立设置条目并打开指定页面', (tester) async {
    tester.view.physicalSize = const Size(1080, 5000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final key = await tester.runAsync(PublisherKeyPair.generate);
    final package = PluginPackage.fromSources(
      manifest: {
        ..._fixture('manifest.json'),
        'schemaVersion': 2,
        'id': 'org.demo.settings',
        'name': '设置贡献插件',
        'version': '0.1.0',
        'hostRange': '>=1.0.0 <2.0.0',
        'features': <Object?>[],
        'contributes': [
          {
            'slot': 'settings.entry',
            'flow': 'loginAndFetch',
            'view': 'timetable',
            'id': 'demo-settings',
            'label': '演示设置入口',
            'icon': 'star',
            'order': 15,
          },
        ],
      },
      flows: _fixture('flows.json'),
      views: _fixture('views.json'),
    );
    final signature = await tester.runAsync(() => key!.sign(package));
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
      signature: signature!,
      publisher: PublisherDescriptor.fromKey(key!.publicKey),
    );
    final store = _FakeStore(candidate);
    addTearDown(store.close);
    await store.installOrUpdate(candidate, userApproved: true);
    final state = _StoreState(store);
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const MaterialApp(home: Scaffold(body: SettingsPage())),
      ),
    );
    await _waitForText(tester, '演示设置入口');
    expect(find.text('演示设置入口'), findsOneWidget);
    expect(find.text('v0.1.0 · 设置贡献插件'), findsOneWidget);
    // 外部插件贡献 settings.entry 后，原生 swustLegacy 过渡设置分组自动避让。
    expect(find.text('西南科技大学校本工具'), findsNothing);
    await tester.tap(find.text('演示设置入口'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(ExternalPluginPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
