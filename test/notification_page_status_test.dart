import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:gridnova_campus/ui/notification_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

void main() {
  testWidgets('通知页展示未知系统状态与可展开的空提醒预览', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState();
    addTearDown(state.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const MaterialApp(home: NotificationPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('部分厂商会批量延后后台闹钟'), findsOneWidget);

    await tester.ensureVisible(find.text('系统排程状态'));
    await tester.pumpAndSettle();
    expect(find.text('系统排程状态'), findsOneWidget);
    expect(find.textContaining('Android 排程状态暂不可用'), findsOneWidget);
    final preview = find.byType(ExpansionTile).first;
    await tester.ensureVisible(preview);
    await tester.pumpAndSettle();
    await tester.tap(preview);
    await tester.pumpAndSettle();
    expect(find.text('暂无待提醒事项'), findsOneWidget);
  });
}
