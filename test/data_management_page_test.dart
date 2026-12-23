import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/ui/data_management_page.dart';
import 'package:gridnova_campus/ui/settings_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('设置页数据管理收拢为单一入口，点按进入二级页', (tester) async {
    tester.view.physicalSize = const Size(1080, 6000);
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
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('数据与备份'), findsOneWidget);
    expect(find.text('导出备份'), findsNothing);
    expect(find.text('从备份恢复'), findsNothing);
    expect(find.text('销毁本地数据'), findsNothing);
    await tester.tap(find.text('数据与备份'));
    await tester.pumpAndSettle();
    expect(find.text('数据管理'), findsOneWidget);
    for (final text in [
      '课表导入与导出',
      '数据密钥',
      '导出备份',
      '加密跨设备迁移',
      '从备份恢复',
      '销毁本地数据',
    ]) {
      expect(find.text(text), findsOneWidget, reason: '数据管理页应包含 $text');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('数据管理二级页在深色模式下也可渲染且无溢出', (tester) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(home: const DataManagementPage()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('销毁本地数据'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
