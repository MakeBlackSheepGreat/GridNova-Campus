import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/sync/sync_engine.dart';
import 'package:gridnova_campus/ui/widgets/sync_changes_sheet.dart';
import 'package:gridnova_campus/ui/widgets/week_header.dart';

void compact(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('单学期窄屏仍可打开下节课和导入导出', (tester) async {
    compact(tester);
    final sem = Semester(
      id: 'fall',
      name: '2026-2027学年第一学期',
      startDate: DateTime(2026, 9, 7),
      totalWeeks: 20,
    );
    var next = false, transfer = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WeekHeader(
            semester: sem,
            semesters: [sem],
            week: 15,
            currentWeek: 15,
            totalWeeks: 20,
            onWeekSelected: (_) {},
            onPrev: () {},
            onNext: () {},
            onToday: () {},
            onCreateEvent: () {},
            onOpenStyle: () {},
            onNextClass: () => next = true,
            onTransfer: () => transfer = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final button in [
      find.byType(IconButton).first,
      find.widgetWithText(TextButton, '下节课'),
    ]) {
      expect(tester.getSize(button).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
    }
    final weekChip = find.ancestor(
      of: find.text('15'),
      matching: find.byType(GestureDetector),
    ).first;
    expect(tester.getSize(weekChip).height, greaterThanOrEqualTo(48));
    await tester.tap(find.text('下节课'));
    expect(next, isTrue);
    await tester.tap(find.byTooltip('切换学期'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('导入 / 导出'));
    await tester.pumpAndSettle();
    expect(transfer, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('同步详情展示新旧值并区分缺失板块和失败来源', (tester) async {
    compact(tester);
    final outcome = SyncOutcome([
      SourceSyncResult(
        sourceId: 's',
        sourceLabel: '教务',
        ok: true,
        recordCount: 4,
        report: MergeReport(warnings: const ['成绩未取到：请求超时']),
        changes: const [
          (category: '上课安排', title: '数学', before: '旧教室', after: '新教室'),
        ],
      ),
      const SourceSyncResult(
        sourceId: 'lab',
        sourceLabel: '实验',
        ok: false,
        message: '未取到实验课',
      ),
    ]);
    expect(outcome.allOk, isFalse);
    expect(outcome.changeCount, 1);
    expect(outcome.totalRecords, 4);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showSyncChangesSheet(context, outcome),
              child: const Text('详情'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('详情'));
    await tester.pumpAndSettle();
    for (final text in ['原来  旧教室', '现在  新教室', '成绩未取到', '未取到实验课']) {
      expect(find.text(text), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
}
