import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/app_plugins.dart';
import 'package:gridnova_campus/plugins/plugin_kernel.dart';
import 'package:gridnova_campus/plugins/ui_contracts.dart';
import 'package:gridnova_campus/ui/ai_chat_page.dart';
import 'package:gridnova_campus/ui/home_page.dart';
import 'package:gridnova_campus/ui/settings_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:gridnova_campus/ui/timetable_page.dart';
import 'package:provider/provider.dart';

class _NavigationHost extends StatelessWidget {
  const _NavigationHost({required this.state, required this.child});

  final AppState state;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<AppState>.value(
      value: state,
      child: MaterialApp(home: child),
    );
  }
}

void main() {
  setUp(() async {
    await appPlugins.detachStore();
  });

  tearDown(() async {
    await appPlugins.detachStore();
  });

  test('默认导航只包含课表与统一 AI，旧校本模块不再注册，设置由宿主保留', () async {
    final navs = appPlugins.slot<NavTabContribution>(Slots.navTab)
      ..sort((a, b) => a.order.compareTo(b.order));
    expect(navs.map((tab) => tab.id), ['timetable', 'ai']);
    expect(navs.map((tab) => tab.label), ['课表', 'AI']);
    expect(navs.any((tab) => tab.id == kSettingsTabId), isFalse);
    expect(appPlugins.plugin('swustLegacy'), isNull);
    expect(implementedPluginIds.contains('swustLegacy'), isFalse);
    expect(
      appPlugins.roots.any((plugin) => plugin.id == 'swustLegacy'),
      isFalse,
    );

    await appPlugins.setEnabled('timetable', false);
    expect(
      appPlugins.slot<NavTabContribution>(Slots.navTab).map((tab) => tab.id),
      unorderedEquals(['ai']),
    );
    expect(
      appPlugins.slot<SettingsEntryContribution>(Slots.settingsEntry),
      isNotEmpty,
      reason: '关闭业务页不影响其他插件的设置贡献',
    );
  });

  testWidgets('主壳按导航槽位渲染页面，停用插件后即时重排且旧数字页序号安全回落', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final directory = Directory.systemTemp.createTempSync('plugin_nav_');
    final keyStore = InMemoryKeyStore();
    addTearDown(() async {
      if (await directory.exists()) await directory.delete(recursive: true);
    });
    final state = AppState(
      vault: Vault(
        directory: directory,
        keyStore: keyStore,
        crypto: CryptoService(),
      ),
    );
    await tester.runAsync(() => state.init());
    await tester.runAsync(() => state.createVault());
    addTearDown(state.dispose);
    await tester.pumpWidget(
      _NavigationHost(state: state, child: const HomePage()),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 80));
    }

    IndexedStack stack() =>
        tester.widget<IndexedStack>(find.byType(IndexedStack).first);
    List<Widget> pageChildren() => [
      for (final child in stack().children)
        (((child as KeyedSubtree).child as TickerMode).child),
    ];
    List<Type> pageTypes() => [
      for (final child in pageChildren()) child.runtimeType,
    ];
    expect(pageTypes(), [TimetablePage, AiChatPage, SettingsPage]);
    expect(stack().index, 0);
    expect(
      [
        for (final child in stack().children)
          ((child as KeyedSubtree).child as TickerMode).enabled,
      ],
      [true, false, false],
    );
    expect(state.browsing.tabId, 'timetable');
    expect(find.text('课表'), findsOneWidget);
    expect(find.text('AI'), findsOneWidget);
    expect(find.text('设置'), findsOneWidget);
    expect(find.text('成绩'), findsNothing);
    expect(find.text('综合'), findsNothing);

    await tester.tap(find.text('设置'));
    await tester.pump();
    expect(stack().index, 2);
    expect(state.browsing.tab, 2);
    expect(state.browsing.tabId, kSettingsTabId);

    for (final legacyTab in [1, 2]) {
      state.browsing.tab = legacyTab;
      state.refreshUi();
      await tester.pump();
      await tester.pump();
      expect(stack().index, 0, reason: '旧序号 $legacyTab 应回落到课表');
      expect(state.browsing.tabId, 'timetable');
    }
    state.browsing.tab = 3;
    state.refreshUi();
    await tester.pump();
    await tester.pump();
    expect(stack().index, 2);
    expect(state.browsing.tabId, kSettingsTabId);

    await tester.runAsync(() => appPlugins.setEnabled('timetable', false));
    await tester.pump();
    await tester.pump();
    expect(pageTypes(), [AiChatPage, SettingsPage]);
    expect(stack().index, 1);
    expect(state.browsing.tabId, kSettingsTabId);
    expect(tester.takeException(), isNull);

    // 展开大屏切换到侧栏，停用课表后仍只有通用业务页与宿主设置页面可用。
    tester.view.physicalSize = const Size(1062, 677);
    tester.view.devicePixelRatio = 1;
    await tester.pump();
    await tester.pump();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('设置'), findsWidgets);
    expect(find.text('课表'), findsNothing);
    expect(find.text('成绩'), findsNothing);
    expect(find.text('综合'), findsNothing);
    expect(tester.takeException(), isNull, reason: '展开大屏导航布局不应溢出或抛异常');
  });
}
