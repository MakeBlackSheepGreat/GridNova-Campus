import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/ui/settings_page.dart';
import 'package:gridnova_campus/ui/widgets/glass.dart';
import 'package:gridnova_campus/ui/widgets/theme_page_kit.dart';
import 'package:gridnova_campus/ui/widgets/week_header.dart';
import 'package:gridnova_campus/ui/session_edit_sheet.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

class _State extends AppState {
  @override
  StudentProfile get profile =>
      const StudentProfile(name: '测试', major: '一段比较长的专业名称');
  @override
  final Repository repository = Repository(
    VaultDocument(
      grades: [
        for (var i = 0; i < 25; i++)
          GradeRecord(
            id: '$i',
            semesterId: 'fall',
            courseName: '课程$i',
            credit: 2,
            score: 80,
          ),
      ],
    ),
  );
  @override
  List<GradeRecord> gradesFor(String? semesterId) => repository.document.grades;
}

class _HistoryState extends _State {
  final List<AdjustmentHistoryEntry> _history = [
    AdjustmentHistoryEntry(
      id: 'h1',
      semesterId: 'a',
      sourceSlotKey: '1-3-3',
      startWeek: 3,
      changedAt: DateTime(2026, 12, 26, 9, 5),
      previousAdjustments: const [
        CourseSession(
          id: 'prev1',
          courseId: 'c',
          semesterId: 'a',
          weeks: {3},
          weekday: 2,
          startSlot: 3,
          endSlot: 3,
        ),
        CourseSession(
          id: 'prev2',
          courseId: 'c',
          semesterId: 'a',
          weeks: {3},
          weekday: 5,
          startSlot: 7,
          endSlot: 8,
        ),
      ],
    ),
  ];

  @override
  List<AdjustmentHistoryEntry> adjustmentHistoryFor(CourseSession session) =>
      _history;
}

Widget _app(Widget child) => ChangeNotifierProvider<AppState>(
  create: (_) => _State(),
  child: MaterialApp(home: Scaffold(body: child)),
);

void main() {
  testWidgets('调课地点在键盘逐帧打开和关闭时保留输入焦点与内容', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showSessionEditSheet(
              context,
              course: const Course(id: 'c', semesterId: 'a', name: '数学'),
              session: const CourseSession(
                id: 's',
                courseId: 'c',
                semesterId: 'a',
                weeks: {1},
                weekday: 1,
                startSlot: 1,
                endSlot: 2,
              ),
            ),
            child: const Text('调课'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('调课'));
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    await tester.enterText(field, 'A101');
    final focus = tester
        .widget<EditableText>(find.byType(EditableText))
        .focusNode;
    for (final height in [80.0, 280.0, 320.0, 150.0, 0.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: height);
      await tester.pumpAndSettle();
      expect(focus.hasFocus, isTrue);
      expect(find.text('A101'), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('调课修改历史星期不重复周字前缀且保留节次与多条拼接', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(480, 800);
    addTearDown(tester.view.reset);
    const session = CourseSession(
      id: 's',
      courseId: 'c',
      semesterId: 'a',
      weeks: {3},
      weekday: 1,
      startSlot: 3,
      endSlot: 3,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>(
        create: (_) => _HistoryState(),
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showSessionEditSheet(
                  context,
                  course: const Course(id: 'c', semesterId: 'a', name: '数学'),
                  session: session,
                ),
                child: const Text('打开调课'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开调课'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('修改历史'));
    await tester.pumpAndSettle();

    expect(find.text('调课修改历史'), findsOneWidget);
    expect(find.text('周二 第3-3节、周五 第7-8节'), findsOneWidget);
    expect(find.textContaining('周周'), findsNothing);
    expect(find.byIcon(Icons.restore_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('周次按钮紧凑且保留点击范围，右侧本周固定并可返回', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.reset);
    var week = 16;
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, setState) {
            return WeekHeader(
              semester: null,
              week: week,
              currentWeek: 16,
              totalWeeks: 20,
              onWeekSelected: (w) => setState(() => week = w),
              onPrev: () {},
              onNext: () {},
              onToday: week == 16 ? null : () => setState(() => week = 16),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('回到本周'), findsNothing);
    final face = find
        .ancestor(of: find.text('16'), matching: find.byType(Container))
        .first;
    // 周次数字 chip 高度统一走 kChipHeight（G20 在 40 高时半径正好等于半高，
    // 圆角不会被引擎压成胶囊）；宽度保持紧凑，配合 withNoTextScaling 保证
    // 不随全局字号撑破。
    final faceSize = tester.getSize(face);
    expect(faceSize.height, kChipHeight);
    expect(faceSize.width, inInclusiveRange(34, 40));
    await tester.tap(find.text('15'));
    await tester.pumpAndSettle();
    final today = find.widgetWithText(TextButton, '本周');
    final rect = tester.getRect(today);
    final strip = tester.getRect(find.byType(ListView));
    expect(rect.left, greaterThanOrEqualTo(strip.right));
    expect(rect.center.dy, strip.center.dy);
    expect(rect.height, greaterThanOrEqualTo(48));
    await tester.drag(find.byType(ListView), const Offset(160, 0));
    await tester.pumpAndSettle();
    expect(tester.getRect(today), rect);
    await tester.tap(today);
    await tester.pumpAndSettle();
    expect(find.text('第 16 周'), findsOneWidget);
    expect(today, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('周次条适配首周、末周、学期中间和宽度变化', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final (width, week) in [
      (360.0, 16),
      (320.0, 16),
      (320.0, 1),
      (320.0, 20),
      (740.0, 12),
    ]) {
      tester.view.physicalSize = Size(width, 480);
      await tester.pumpWidget(
        _app(
          WeekHeader(
            semester: null,
            week: week,
            currentWeek: 16,
            totalWeeks: 20,
            onWeekSelected: (_) {},
            onPrev: () {},
            onNext: () {},
            onToday: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      final strip = tester.getRect(find.byType(ListView));
      final chip = tester.getRect(
        find
            .ancestor(
              of: find.text('$week'),
              matching: find.byType(GestureDetector),
            )
            .first,
      );
      expect(chip.width, greaterThanOrEqualTo(48));
      expect(chip.left, greaterThanOrEqualTo(strip.left - .01));
      expect(chip.right, lessThanOrEqualTo(strip.right + .01));
      if (week != 1 && week != 20) {
        expect(
          (chip.center.dx - strip.center.dx).abs(),
          lessThanOrEqualTo(chip.width / 2 + .01),
        );
      }
    }
  });
  testWidgets('默认设置页不再显示账号学籍，同组核心入口位于同一卡片中', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 1250);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(const SettingsPage()));
    Finder card(String label) =>
        find.ancestor(of: find.text(label), matching: find.byType(GlassCard));
    expect(find.text('姓名'), findsNothing);
    expect(find.text('账号与同步'), findsNothing);
    expect(find.text('未登录'), findsNothing);
    expect(card('主题').evaluate().single, same(card('手势与触感').evaluate().single));
    expect(find.text('数据与备份'), findsOneWidget);
    expect(find.text('导出备份'), findsNothing);
    expect(find.text('培养方案'), findsNothing);
    expect(card('提醒'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
