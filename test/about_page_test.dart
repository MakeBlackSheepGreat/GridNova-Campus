import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/app_plugins.dart';
import 'package:gridnova_campus/ui/about_page.dart';
import 'package:gridnova_campus/ui/settings_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

Widget _host(AppState state, Widget home) =>
    ChangeNotifierProvider<AppState>.value(
      value: state,
      child: MaterialApp(home: home),
    );

void main() {
  setUp(() async => appPlugins.detachStore());
  tearDown(() async => appPlugins.detachStore());

  testWidgets('设置页只保留一个关于入口，长内容移到关于二级页', (tester) async {
    final state = AppState();
    addTearDown(state.dispose);
    tester.view.physicalSize = const Size(1080, 9600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(state, const Scaffold(body: SettingsPage())));
    await tester.pump();
    expect(find.text('格新校园'), findsOneWidget);
    for (final hidden in ['检查更新', '开源鸣谢', '开源项目', '问题反馈', '给个 Star', '作者与鸣谢']) {
      expect(find.text(hidden), findsNothing, reason: '设置页不应平铺 $hidden');
    }
    await tester.tap(find.text('格新校园'));
    await tester.pumpAndSettle();
    expect(find.text('关于格新校园'), findsOneWidget);
  });

  testWidgets('关于二级页聚合版本、更新、star、许可与作者社区入口', (tester) async {
    final state = AppState();
    addTearDown(state.dispose);
    tester.view.physicalSize = const Size(1080, 3600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(state, const AboutPage()));
    await tester.pumpAndSettle();
    for (final text in [
      '版本',
      '检查更新',
      '自动检查更新',
      '给格新校园点个 star',
      '开源许可',
      '作者与社区',
      'LiteBlackSheep',
      '项目主页',
      '问题反馈',
      '特别鸣谢',
    ]) {
      expect(find.text(text), findsOneWidget, reason: '关于页应包含 $text');
    }
    expect(find.textContaining('本机累计打开'), findsOneWidget);
    expect(find.textContaining('万物皆插件'), findsOneWidget);
    await tester.tap(find.text('开源许可'));
    await tester.pumpAndSettle();
    expect(find.text('Flutter'), findsOneWidget);
    expect(find.textContaining('BSD-3-Clause'), findsWidgets);
  });

  testWidgets('停用更新插件后关于页隐藏检查更新但其他信息保留', (tester) async {
    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(_host(state, const AboutPage()));
    await tester.pumpAndSettle();
    expect(find.text('检查更新'), findsOneWidget);
    await tester.runAsync(() => appPlugins.setEnabled('update', false));
    await tester.pump();
    expect(find.text('检查更新'), findsNothing);
    expect(find.text('自动检查更新'), findsOneWidget);
    expect(find.text('开源许可'), findsOneWidget);
  });
}
