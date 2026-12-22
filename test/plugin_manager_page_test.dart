import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/app_plugins.dart';
import 'package:gridnova_campus/ui/plugin_manager_page.dart';
import 'package:gridnova_campus/ui/settings_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

void main() {
  setUp(() async => appPlugins.detachStore());
  tearDown(() async => appPlugins.detachStore());

  testWidgets('插件管理页列出已接入模块与默认状态，提示迁移范围', (tester) async {
    tester.view.physicalSize = const Size(1080, 7200);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: PluginManagerPage()));
    await tester.pump();
    expect(find.text('插件管理'), findsOneWidget);
    expect(find.text('应用更新'), findsOneWidget);
    expect(find.text('外观与交互'), findsOneWidget);
    expect(find.textContaining('停用只撤对应入口或页面'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('设置页系统入口可打开插件管理页面', (tester) async {
    tester.view.physicalSize = const Size(1080, 9600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const MaterialApp(home: Scaffold(body: SettingsPage())),
      ),
    );
    await tester.pump();
    expect(find.text('插件管理'), findsOneWidget);
    await tester.tap(find.text('插件管理'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PluginManagerPage), findsOneWidget);
  });
}
