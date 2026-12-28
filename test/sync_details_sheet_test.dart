import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/ui/external_plugin_page.dart';

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('变更明细显示新增/移除/更新标记与旧值→新值', (tester) async {
    await _pump(
      tester,
      const PluginSyncDetailsSheet(
        items: [],
        records: 12,
        changes: [
          (
            category: '成绩',
            title: '高等数学 · 2026-2027-1',
            before: '85',
            after: '90',
          ),
          (
            category: '课程',
            title: '线性代数 · 2026-2027-1',
            before: null,
            after: '新增课程',
          ),
          (
            category: '考试',
            title: '大学物理 · 2026-2027-1',
            before: '第 10 周',
            after: null,
          ),
        ],
      ),
    );
    expect(find.text('同步详情'), findsOneWidget);
    expect(find.text('本次同步读取 12 条记录，发现 3 项变化。'), findsOneWidget);
    expect(find.text('更新'), findsOneWidget);
    expect(find.text('新增'), findsOneWidget);
    expect(find.text('移除'), findsOneWidget);
    expect(find.text('原来 85'), findsOneWidget);
    expect(find.text('现在 90'), findsOneWidget);
    expect(find.text('成绩 · 高等数学 · 2026-2027-1'), findsOneWidget);
    // 增删各只有一侧的值，另一侧不渲染。
    expect(find.text('原来 第 10 周'), findsOneWidget);
    expect(find.text('现在 新增课程'), findsOneWidget);
    expect(find.text(PluginSyncDetailsSheet.noChangesText), findsNothing);
  });

  testWidgets('无变更时首行是空态文案，warning 分区取「：」前文本作标题', (tester) async {
    await _pump(
      tester,
      const PluginSyncDetailsSheet(
        items: [
          (
            label: '实验教务',
            status: '部分成功',
            summary: '',
            tone: 'warning',
            warnings: ['实验课表访问失败：已保留本地记录'],
          ),
        ],
        records: 0,
      ),
    );
    expect(find.text(PluginSyncDetailsSheet.noChangesText), findsOneWidget);
    expect(find.text('实验课表访问失败'), findsOneWidget);
    expect(find.text('已保留本地记录'), findsOneWidget);
    // 空态文案在 warning 分区之上。
    final noChangesY = tester
        .getTopLeft(find.text(PluginSyncDetailsSheet.noChangesText))
        .dy;
    final warningY = tester.getTopLeft(find.text('实验课表访问失败')).dy;
    expect(noChangesY, lessThan(warningY));
  });

  testWidgets('失败数据集用错误图标，摘要为空时显示「同步失败」', (tester) async {
    await _pump(
      tester,
      const PluginSyncDetailsSheet(
        items: [
          (
            label: '新教务',
            status: '同步失败',
            summary: '',
            tone: 'danger',
            warnings: [],
          ),
        ],
      ),
    );
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(find.text('同步失败'), findsWidgets);
  });

  testWidgets('标题与副标题走制品声明的文案', (tester) async {
    await _pump(
      tester,
      const PluginSyncDetailsSheet(
        items: [],
        title: '同步变更',
        subtitle: '本次同步读取 3 条记录，发现 1 项变化。',
      ),
    );
    expect(find.text('同步变更'), findsOneWidget);
    expect(find.text('本次同步读取 3 条记录，发现 1 项变化。'), findsOneWidget);
  });
}
