import 'dart:io';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:provider/provider.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:gridnova_campus/ui/timetable_page.dart';
import 'package:gridnova_campus/ui/timetable_cards.dart';
import 'package:gridnova_campus/ui/credit_page.dart';
import 'package:gridnova_campus/school/swust_school.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/sync/reminder_service.dart';
import 'package:gridnova_campus/ui/credit_model.dart';
import 'package:gridnova_campus/ui/theme.dart';

class Fixture extends AppState {
  Fixture(this.repo);
  final Repository repo;
  @override
  Repository get repository => repo;
  @override
  List<CalendarEvent> get calendarEvents => repo.document.calendarEvents;
  @override
  Semester get semester => repo.document.semesters.first;
  @override
  int get selectedWeek => 6;
  @override
  int get currentWeek => 6;
  @override
  int get totalWeeks => 20;
  @override
  List<Semester> get semesters => [semester];
  @override
  bool get hasTimetable => true;
  @override
  List<CourseSession> sessionsAtWeek(int w, int d) =>
      repo.sessionsAt('a', w, d);
  @override
  Course? courseOf(CourseSession session) => repo.courseById(session.courseId);
  @override
  List<PlanCourse> get planCourses => repo.document.planCourses;
}

Widget mount(Repository repo, Widget page) => ChangeNotifierProvider<AppState>(
  create: (_) => Fixture(repo),
  child: MaterialApp(home: Scaffold(body: page)),
);
void main() {
  registerBuiltinSchools();
  test('默认标准色卡与页面提示文字在深浅两种模式均达到 4.5', () {
    double ratio(Color text, Color bg) {
      final values = [
        Color.alphaBlend(text, bg).computeLuminance(),
        bg.computeLuminance(),
      ]..sort();
      return (values.last + .05) / (values.first + .05);
    }

    final original = AppTheme.isDark ? Brightness.dark : Brightness.light;
    addTearDown(() => AppTheme.apply(original));
    for (final mode in Brightness.values) {
      AppTheme.apply(mode);
      expect(
        ratio(AppTheme.textTertiary, AppTheme.bg),
        greaterThanOrEqualTo(4.5),
      );
      for (final c in CoursePalette.standard.colors) {
        final color = CourseColors(c);
        expect(ratio(color.text, color.soft), greaterThanOrEqualTo(4.5));
      }
    }
  });
  testWidgets('计划外已修学分不抵扣计划内缺口', (tester) async {
    const input = [
      PlanCourse(
        courseName: 'required',
        courseType: '必修',
        credit: 3,
        status: '3',
      ),
      PlanCourse(
        courseName: 'extra',
        inPlan: false,
        credit: 3,
        status: '4',
        score: 85,
      ),
    ];
    final c = CreditSummary.from(input);
    await tester.pumpWidget(
      mount(Repository(VaultDocument(planCourses: input)), const CreditPage()),
    );
    await tester.pumpAndSettle();
    final row = find
        .ancestor(of: find.text('还差'), matching: find.byType(Row))
        .first;
    expect(
      find.descendant(of: row, matching: find.text('3.0')),
      findsOneWidget,
    );
    expect(c.earned, 3);
    expect(c.planEarned, 0);
    expect(c.ratio, 0);
    expect(c.remaining, 3);
  });
  final sem = Semester(
    id: 'a',
    name: '2026-2027学年第一学期',
    startDate: DateTime(2026, 9, 1),
    totalWeeks: 20,
  );
  testWidgets('compare real timetable against notification count', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 806);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = Repository(
      VaultDocument(
        semesters: [sem],
        settings: const AppSettings(notificationsEnabled: true),
        courses: [
          for (final id in ['x', 'y'])
            Course(id: id, semesterId: 'a', name: 'demo'),
        ],
        sessions: [
          for (final id in ['x', 'y'])
            CourseSession(
              id: id,
              semesterId: 'a',
              courseId: id,
              weekday: 3,
              startSlot: 3,
              endSlot: 4,
              weeks: {6},
              location: 'A',
              provenance: Provenance(sourceId: id, fetchedAt: DateTime(2026)),
            ),
        ],
      ),
    );
    await tester.pumpWidget(mount(repo, const TimetablePage()));
    await tester.pumpAndSettle();
    final ui = tester.widgetList<CourseBlock>(find.byType(CourseBlock));
    expect(ui, hasLength(1));
    final plan = ReminderService.plan(repo, sem.dateOf(6, 1));
    final day = sem.dateOf(6, 3);
    final state = Fixture(repo);
    addTearDown(state.dispose);
    expect(state.remainingClassesToday(day), hasLength(1));
    expect(state.nextClasses(now: day), hasLength(1));
    expect(plan.length, ui.length);
  });
  testWidgets('课表中较矮的日程块仍显示已有地点', (tester) async {
    tester.view.physicalSize = const Size(360, 806);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final day = sem.dateOf(6, 3);
    final repo = Repository(
      VaultDocument(
        semesters: [sem],
        calendarEvents: [
          CalendarEvent(
            id: 'event-with-location',
            title: '图书馆学习',
            startAt: DateTime(day.year, day.month, day.day, 10),
            endAt: DateTime(day.year, day.month, day.day, 10, 40),
            location: '图书馆三楼',
          ),
        ],
      ),
    );

    await tester.pumpWidget(mount(repo, const TimetablePage()));
    await tester.pumpAndSettle();
    expect(find.text('图书馆学习'), findsOneWidget);
    expect(find.text('@图书馆三楼'), findsOneWidget);
  });
  testWidgets('showCustomCoursesOnly applied on real timetable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 806);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final temp = Directory.systemTemp.createTempSync('campus-audit-');
    final state = AppState(
      vault: Vault(directory: temp, keyStore: InMemoryKeyStore()),
    );
    addTearDown(() async {
      state.dispose();
      await temp.delete(recursive: true);
    });
    await tester.runAsync(() async {
      await state.init();
      await state.createVault();
      final doc = state.repository!.document;
      final id = state.semester!.id;
      final source = Provenance(sourceId: 'school', fetchedAt: DateTime(2026));
      doc.courses.add(
        Course(
          id: 'school',
          semesterId: id,
          name: 'school',
          provenance: source,
        ),
      );
      doc.sessions.add(
        CourseSession(
          id: 'school',
          courseId: 'school',
          semesterId: id,
          weekday: 2,
          startSlot: 1,
          endSlot: 2,
          weeks: {6},
          provenance: source,
        ),
      );
      await state.addCustomCourse(
        name: 'custom',
        weekday: 3,
        startSlot: 1,
        endSlot: 2,
        weeks: {6},
      );
      state.selectWeek(6);
      await state.updateAppearance(showCustomCoursesOnly: true);
    });
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const MaterialApp(home: Scaffold(body: TimetablePage())),
      ),
    );
    await tester.pumpAndSettle();
    final cards = tester
        .widgetList<CourseBlock>(find.byType(CourseBlock))
        .map((b) => b.course.name)
        .toList();
    expect(state.sessionsAtWeek(6, 2).single.courseId, 'school');
    expect(
      state.repository!.effectiveSessions(state.semester!.id),
      hasLength(2),
    );
    expect(state.showCustomCoursesOnly, isTrue);
    expect(cards, ['custom']);
  });

  test('同名不同教室保留冲突，调课覆盖另一来源的原始课次，其余周保留', () {
    for (final order in [
      ['a', 'b'],
      ['b', 'a'],
    ]) {
      final repo = Repository(
        VaultDocument(
          semesters: [sem],
          courses: [
            for (final id in ['a', 'b', 'c'])
              Course(id: id, semesterId: 'a', name: 'demo'),
          ],
          sessions: [
            for (final id in [...order, 'c'])
              CourseSession(
                id: id,
                semesterId: 'a',
                courseId: id,
                weekday: 3,
                startSlot: 3,
                endSlot: 4,
                weeks: {6, 8},
                location: id == 'c' ? 'B' : 'A',
                provenance: Provenance(sourceId: id, fetchedAt: DateTime(2026)),
              ),
            const CourseSession(
              id: 'moved',
              semesterId: 'a',
              courseId: 'a',
              weekday: 5,
              startSlot: 3,
              endSlot: 4,
              adjustedFrom: 'a|3|3|4#6',
              weeks: {6},
              location: 'C',
            ),
          ],
        ),
      );
      expect(repo.sessionsAt('a', 6, 3).single.location, 'B');
      expect(repo.sessionsAt('a', 6, 5).single.location, 'C');
      expect(
        repo.sessionsAt('a', 8, 3).map((e) => e.location),
        unorderedEquals(['A', 'B']),
      );
      expect(repo.conflictsOf('a').single.weeks, [8]);
    }
  });
  test('今日清单按日期选学期并排除已开课课次，倒计时向上取整', () {
    final day = sem.dateOf(6, 3);
    final repo = Repository(
      VaultDocument(
        semesters: [
          sem,
          Semester(
            id: 'old',
            name: 'old',
            startDate: DateTime(2020),
            totalWeeks: 20,
          ),
        ],
        settings: const AppSettings(activeSemesterId: 'old'),
      ),
    );
    for (final slot in [5, 1, 3]) {
      repo.addCustomCourse(
        semesterId: 'a',
        name: '第$slot节',
        weekday: 3,
        startSlot: slot,
        endSlot: slot + 1,
        weeks: {6},
      );
    }
    final state = Fixture(repo);
    addTearDown(state.dispose);
    final first = state.nextClasses(now: day).single.startsAt;
    expect(repo.activeSemester!.id, 'old');
    expect(state.remainingClassesToday(first).map((e) => e.session.startSlot), [
      3,
      5,
    ]);
    expect(state.remainingClassesToday(sem.dateOf(7, 3)), isEmpty);
    expect(
      timeUntilClass(first, first.subtract(const Duration(seconds: 1))),
      '距上课还有 1 分钟',
    );
    expect(
      timeUntilClass(
        first,
        first.subtract(const Duration(hours: 25, minutes: 5)),
      ),
      '距上课还有 1 天 1 小时 5 分钟',
    );
  });
}
