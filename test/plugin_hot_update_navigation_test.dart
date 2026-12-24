import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_marketplace.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_store_service.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/ui/home_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

const String _pluginId = 'org.demo.hotnav';

ExternalPlugin _navPlugin({
  required String version,
  required List<String> origins,
  required String calcValue,
}) => ExternalPlugin.fromJson(
  manifestSource: jsonEncode({
    'schemaVersion': 2,
    'id': _pluginId,
    'name': '热更新演示',
    'description': '热更新导航缓存回归',
    'functionType': 'page',
    'category': 'tools',
    'version': version,
    'hostRange': '>=1.0.0 <2.0.0',
    'license': 'MIT',
    'permissions': [
      {'capability': 'network.request', 'origins': origins},
    ],
    'dependencies': <Object?>[],
    'entry': {'flows': 'flows.json', 'views': 'views.json'},
    'contributes': [
      {
        'slot': 'ui.navTab',
        'flow': 'load',
        'view': 'grades',
        'id': 'hotnav',
        'label': '热更新页',
        'icon': 'star',
        'order': 25,
      },
    ],
  }),
  flowsSource: jsonEncode({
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
          {'id': 'compute', 'op': 'set', 'value': calcValue, 'saveAs': 'sum'},
          {'id': 'publish', 'op': 'emit', 'input': 'sum', 'saveAs': 'sum'},
        ],
      },
    },
  }),
  viewsSource: jsonEncode({
    'schemaVersion': 2,
    'pages': {
      'grades': {
        'title': '热更新成绩',
        'onLoad': 'calc',
        'actions': {'calc': 'calc'},
        'root': {
          'type': 'styledText',
          'value': {'field': 'sum'},
        },
      },
    },
  }),
);

class _HotStore extends PluginStoreService {
  _HotStore(Directory rootDirectory, this._current)
    : super(rootDirectory: rootDirectory);

  ExternalPlugin _current;

  void hotUpdate(ExternalPlugin next) {
    _current = next;
    revision.value++;
  }

  InstalledPlugin _installed() => InstalledPlugin(
    pluginId: _pluginId,
    activeVersion: _current.manifest.version,
    enabled: true,
    versions: [_current.manifest.version],
    previousVersion: null,
    source: 'local://bundle/hotnav.zip',
  );

  @override
  Future<List<InstalledPlugin>> listInstalled() async => [_installed()];

  @override
  Future<ExternalPlugin> describeInstalled(String pluginId) async => _current;

  @override
  Future<ExternalPlugin> loadActive(String pluginId) async => _current;
}

class _HotState extends AppState {
  _HotState(this.service);
  final PluginStoreService service;
  @override
  PluginStoreService? get pluginStore => service;
}

Future<void> _pumpFrames(WidgetTester tester, [int frames = 12]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('热更新后导航页重建插件实例并获得新权限授权，不沿用旧实例', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final root = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('plugin_hotnav_'),
    ))!;
    final oldPlugin = _navPlugin(
      version: '0.1.33',
      origins: ['https://jw1.example', 'https://jw2.example'],
      calcValue: 'old',
    );
    final newPlugin = _navPlugin(
      version: '0.1.34',
      origins: [
        'https://jw1.example',
        'https://jw2.example',
        'https://jw3.example',
        'https://jw4.example',
      ],
      calcValue: 'new',
    );
    final store = _HotStore(root, oldPlugin);
    await store.consentStore.rememberInstallConsent(
      pluginId: _pluginId,
      permissions: newPlugin.manifest.permissions,
    );
    final state = _HotState(store);
    addTearDown(() {
      state.dispose();
      store.close();
      if (root.existsSync()) root.deleteSync(recursive: true);
    });
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const MaterialApp(home: HomePage()),
      ),
    );
    await _pumpFrames(tester);
    expect(find.text('热更新页'), findsOneWidget);
    expect(
      find.textContaining('尚未获得本机运行授权', skipOffstage: false),
      findsOneWidget,
    );

    store.hotUpdate(newPlugin);
    await _pumpFrames(tester);
    expect(
      find.textContaining('尚未获得本机运行授权', skipOffstage: false),
      findsNothing,
    );
    await tester.tap(find.text('热更新页'));
    await _pumpFrames(tester, 16);

    expect(find.text('new'), findsOneWidget);
    expect(find.text('old'), findsNothing);
    expect(find.textContaining('允许运行「热更新演示」'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('已打开插件页热更新后重新加载新清单与新授权状态', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final root = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('plugin_hotnav_active_'),
    ))!;
    final oldPlugin = _navPlugin(
      version: '0.1.33',
      origins: ['https://jw1.example', 'https://jw2.example'],
      calcValue: 'old',
    );
    final newPlugin = _navPlugin(
      version: '0.1.34',
      origins: [
        'https://jw1.example',
        'https://jw2.example',
        'https://jw3.example',
        'https://jw4.example',
      ],
      calcValue: 'new',
    );
    final store = _HotStore(root, oldPlugin);
    await store.consentStore.rememberInstallConsent(
      pluginId: _pluginId,
      permissions: newPlugin.manifest.permissions,
    );
    final state = _HotState(store);
    addTearDown(() {
      state.dispose();
      store.close();
      if (root.existsSync()) root.deleteSync(recursive: true);
    });
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const MaterialApp(home: HomePage()),
      ),
    );
    await _pumpFrames(tester);
    await tester.tap(find.text('热更新页'));
    await _pumpFrames(tester, 16);
    expect(find.textContaining('尚未获得本机运行授权'), findsOneWidget);
    expect(find.text('new'), findsNothing);

    store.hotUpdate(newPlugin);
    await _pumpFrames(tester, 16);
    expect(find.textContaining('尚未获得本机运行授权'), findsNothing);
    expect(find.text('new'), findsOneWidget);
    expect(find.text('old'), findsNothing);
    expect(find.textContaining('允许运行「热更新演示」'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
