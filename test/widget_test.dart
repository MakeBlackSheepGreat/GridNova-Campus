import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/ui/theme.dart';
import 'package:gridnova_campus/ui/widgets/empty_state.dart';

void main() {
  testWidgets('空状态渲染标题、说明与操作按钮', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: EmptyState(
            icon: Icons.calendar_month_outlined,
            title: '还没有课表数据',
            message: '去配置数据源',
            actionLabel: '去配置数据源',
            onAction: () => tapped = true,
          ),
        ),
      ),
    );

    expect(find.text('还没有课表数据'), findsOneWidget);
    expect(find.text('去配置数据源'), findsNWidgets(2));

    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(tapped, isTrue);
  });

  testWidgets('信息行同时显示标签与值', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(
          body: InfoRow(label: '地点', value: '东1-101'),
        ),
      ),
    );

    expect(find.text('地点'), findsOneWidget);
    expect(find.text('东1-101'), findsOneWidget);
  });
}
