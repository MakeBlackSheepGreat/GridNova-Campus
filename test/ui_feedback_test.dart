import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/ui/campus_hub_page.dart';
import 'package:gridnova_campus/ui/settings_page.dart';
import 'package:gridnova_campus/ui/widgets/glass.dart';
import 'package:gridnova_campus/ui/widgets/week_header.dart';
import 'package:gridnova_campus/school/swust_school.dart';
import 'package:gridnova_campus/ui/grades_page.dart';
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

Widget _app(Widget child) => ChangeNotifierProvider<AppState>(
  create: (_) => _State(),
  child: MaterialApp(home: Scaffold(body: child)),
);

void main() {
  registerBuiltinSchools();
  testWidgets('成绩列表滚动后切换考试再返回，分析展开状态与滚动位置独立', (tester) async {
    await tester.pumpWidget(_app(const GradesPage()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('成绩分析'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -155));
    await tester.pumpAndSettle();
    double offset() => tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(ListView),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position
        .pixels;
    final before = offset();
    expect(before, greaterThan(0));
    await tester.tap(find.text('考试'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('成绩'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(offset(), closeTo(before, 1));
    expect(find.text('各学期绩点趋势'), findsOneWidget);
  });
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
    expect(tester.getSize(face), const Size(36, 32));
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
  testWidgets('设置页资料留出边距，同组项目位于同一卡片中', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 1250);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(const SettingsPage()));
    Finder card(String label) =>
        find.ancestor(of: find.text(label), matching: find.byType(GlassCard));
    expect(
      tester.getTopLeft(find.text('姓名')).dx - tester.getTopLeft(card('姓名')).dx,
      greaterThanOrEqualTo(16),
    );
    expect(
      card('全局字号').evaluate().single,
      same(card('手势与触感').evaluate().single),
    );
    expect(card('培养方案').evaluate().single, same(card('提醒').evaluate().single));
    expect(tester.takeException(), isNull);
  });
  testWidgets('综合入口在窄屏和横屏大字号下能切换状态、恢复默认和取消', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final size in [const Size(320, 640), const Size(640, 320)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(_app(const CampusHubPage()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('管理综合页'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('固定').first);
      await tester.pumpAndSettle();
      expect(find.byTooltip('取消固定'), findsOneWidget);
      await tester.tap(find.byTooltip('隐藏入口').first);
      await tester.pumpAndSettle();
      expect(find.byTooltip('显示入口'), findsOneWidget);
      await tester.tap(find.text('恢复默认'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('显示入口'), findsNothing);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.text('管理综合页入口'), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });
}
