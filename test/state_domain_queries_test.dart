import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/core/campus_time.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

VaultDocument _document() => VaultDocument();

Semester _semester(
  String id, {
  required DateTime startDate,
  int totalWeeks = 20,
}) => Semester(
  id: id,
  name: '学期 $id',
  startDate: startDate,
  totalWeeks: totalWeeks,
);

Course _course(String id, String semesterId, String name) =>
    Course(id: id, semesterId: semesterId, name: name);

CourseSession _session({
  required String id,
  required String courseId,
  required String semesterId,
  required int weekday,
  required int startSlot,
  required int endSlot,
  Set<int> weeks = const {},
  String? adjustedFrom,
}) => CourseSession(
  id: id,
  courseId: courseId,
  semesterId: semesterId,
  weekday: weekday,
  startSlot: startSlot,
  endSlot: endSlot,
  weeks: weeks,
  adjustedFrom: adjustedFrom,
);

void main() {
  group('GradeExamQueries', () {
    test('空库保持空列表与零值统计', () {
      final queries = GradeExamQueries(
        repository: () => null,
        activeSemester: () => null,
      );
      expect(queries.currentStats.courseCount, 0);
      expect(queries.currentStats.gpa, 0);
      expect(queries.cumulativeStats.earnedCredit, 0);
      expect(queries.statsFor(null).gpa, 0);
      expect(queries.statsFor('missing').gpa, 0);
      expect(queries.gradesFor(null), isEmpty);
      expect(queries.gradesFor('missing'), isEmpty);
      expect(queries.semestersWithGrades, isEmpty);
      expect(queries.examsFor(null), isEmpty);
      expect(queries.examsFor('missing'), isEmpty);
      expect(queries.semestersWithExams, isEmpty);
      expect(queries.grades, isEmpty);
      expect(queries.exams, isEmpty);
      expect(queries.upcomingExamsAt(DateTime(2026, 9, 10)), isEmpty);
      expect(queries.hasAnyExam, isFalse);
    });

    test('按学期和全部范围查询成绩、统计、考试与最近考试', () {
      final doc = _document();
      final s1 = _semester('s1', startDate: DateTime(2026, 9, 7));
      final s2 = _semester('s2', startDate: DateTime(2027, 2, 22));
      final s3 = _semester('s3', startDate: DateTime(2027, 9, 6));
      doc.semesters.addAll([s1, s2, s3]);
      doc.grades.addAll(const [
        GradeRecord(
          id: 'g1',
          semesterId: 's1',
          courseName: '高等数学',
          credit: 2,
          score: 80,
          courseType: '必修',
        ),
        GradeRecord(
          id: 'g2',
          semesterId: 's1',
          courseName: '大学物理',
          credit: 1,
          score: 50,
        ),
        GradeRecord(
          id: 'g3',
          semesterId: 's2',
          courseName: '线性代数',
          credit: 3,
          score: 90,
        ),
      ]);
      doc.exams.addAll([
        ExamRecord(
          id: 'eA',
          semesterId: 's1',
          courseName: '高数',
          examDate: DateTime(2026, 9, 10),
          startTime: '09:00',
          endTime: '11:00',
        ),
        ExamRecord(
          id: 'eC',
          semesterId: 's1',
          courseName: '线代',
          examDate: DateTime(2026, 9, 11),
          startTime: '14:00',
          endTime: '16:00',
        ),
        ExamRecord(
          id: 'eD',
          semesterId: 's1',
          courseName: '物理',
          examDate: DateTime(2026, 10, 15),
          startTime: '09:00',
          endTime: '11:00',
        ),
        ExamRecord(
          id: 'eB',
          semesterId: 's1',
          courseName: '时间待定',
          examDate: DateTime(2026, 9, 12),
        ),
        ExamRecord(
          id: 'e2',
          semesterId: 's2',
          courseName: '第二学期考试',
          examDate: DateTime(2027, 3, 1),
          startTime: '09:00',
          endTime: '11:00',
        ),
      ]);
      final repo = Repository(doc);
      repo.setActiveSemester('s1');
      final queries = GradeExamQueries(
        repository: () => repo,
        activeSemester: () => repo.activeSemester,
      );

      expect(queries.currentStats.courseCount, 2);
      expect(queries.currentStats.totalCredit, closeTo(3, 1e-9));
      expect(queries.currentStats.earnedCredit, closeTo(2, 1e-9));
      expect(queries.currentStats.gpa, closeTo(3.0, 1e-9));
      expect(queries.currentStats.weightedAverage, closeTo(70.0, 1e-9));
      expect(queries.currentStats.failedCount, 1);
      expect(queries.currentStats.requiredGpa, closeTo(3.0, 1e-9));
      expect(queries.currentStats.requiredCredit, closeTo(2, 1e-9));

      expect(queries.cumulativeStats.courseCount, 3);
      expect(queries.cumulativeStats.totalCredit, closeTo(6, 1e-9));
      expect(queries.cumulativeStats.earnedCredit, closeTo(5, 1e-9));
      expect(queries.cumulativeStats.failedCount, 1);
      expect(queries.cumulativeStats.gpa, closeTo(3.6, 1e-9));
      expect(queries.cumulativeStats.weightedAverage, closeTo(80.0, 1e-9));
      expect(queries.statsFor(null).courseCount, 3);
      expect(queries.statsFor('s2').courseCount, 1);
      expect(queries.statsFor('s2').gpa, closeTo(4.0, 1e-9));
      expect(queries.statsFor('missing').courseCount, 0);

      expect(queries.grades.map((g) => g.id), ['g1', 'g2']);
      expect(queries.gradesFor(null).map((g) => g.id), ['g1', 'g2', 'g3']);
      expect(queries.gradesFor('s2').map((g) => g.id), ['g3']);
      expect(queries.gradesFor('missing'), isEmpty);
      expect(queries.semestersWithGrades.map((s) => s.id), ['s2', 's1']);

      expect(queries.exams.map((e) => e.id), ['eA', 'eC', 'eD', 'eB']);
      expect(queries.examsFor(null).length, 5);
      expect(queries.examsFor('s2').map((e) => e.id), ['e2']);
      expect(queries.examsFor('missing'), isEmpty);
      expect(queries.semestersWithExams.map((s) => s.id), ['s2', 's1']);
      expect(queries.hasAnyExam, isTrue);

      final now = DateTime(2026, 9, 10, 9, 30);
      expect(queries.upcomingExamsAt(now).map((e) => e.id), ['eA', 'eC']);
    });
  });

  group('TodayScheduleQueries / NextClassQueries', () {
    test('今日剩余课程只保留尚未开始的课，并按开始时间排序', () {
      final doc = _document();
      final sem = _semester(
        's1',
        startDate: DateTime(2026, 9, 7),
        totalWeeks: 4,
      );
      doc.semesters.add(sem);
      doc.courses.addAll([
        _course('c1', 's1', '数学'),
        _course('c2', 's1', '物理'),
      ]);
      final sA = _session(
        id: 'sA',
        courseId: 'c1',
        semesterId: 's1',
        weekday: 1,
        startSlot: 1,
        endSlot: 2,
        weeks: const {1, 2},
      );
      final sB = _session(
        id: 'sB',
        courseId: 'c2',
        semesterId: 's1',
        weekday: 1,
        startSlot: 3,
        endSlot: 4,
        weeks: const {1, 2},
      );
      doc.sessions.addAll([sA, sB]);
      final repo = Repository(doc);
      repo.setActiveSemester('s1');
      final queries = TodayScheduleQueries(repository: () => repo);
      final day = sem.dateOf(1, 1);
      final startA = repo.startOfSession(day, sA)!;
      final startB = repo.startOfSession(day, sB)!;

      final before = queries.remainingClassesToday(
        startA.subtract(const Duration(minutes: 1)),
      );
      expect(before.map((e) => e.session.id), ['sA', 'sB']);
      expect(before.first.course.id, 'c1');
      expect(before.first.semester.id, 's1');
      expect(before.first.week, 1);
      expect(before.first.startsAt, startA);
      expect(before.last.startsAt, startB);

      final duringA = queries.remainingClassesToday(
        startA.add(const Duration(minutes: 1)),
      );
      expect(duringA.map((e) => e.session.id), ['sB']);

      final after = queries.remainingClassesToday(
        startB.add(const Duration(minutes: 1)),
      );
      expect(after, isEmpty);

      final empty = TodayScheduleQueries(repository: () => null);
      expect(empty.todaySessions, isEmpty);
      expect(empty.remainingClassesToday(startA), isEmpty);
    });

    test('今日日程按实际日期命中当前学期课程（空周次集合表示每周）', () {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final monday = today.subtract(Duration(days: now.weekday - 1));
      final doc = _document();
      doc.semesters.add(_semester('now', startDate: monday, totalWeeks: 20));
      doc.courses.add(_course('c', 'now', '今天的课'));
      doc.sessions.add(
        _session(
          id: 'today',
          courseId: 'c',
          semesterId: 'now',
          weekday: now.weekday,
          startSlot: 1,
          endSlot: 2,
        ),
      );
      final repo = Repository(doc);
      repo.setActiveSemester('now');
      final queries = TodayScheduleQueries(repository: () => repo);
      expect(queries.todaySessions.map((s) => s.id), ['today']);
    });

    test('下一节课跨周查找并合并同时间冲突课，空库返回空列表', () {
      final doc = _document();
      final sem = _semester(
        's1',
        startDate: DateTime(2026, 9, 7),
        totalWeeks: 4,
      );
      doc.semesters.add(sem);
      doc.courses.addAll([
        _course('c1', 's1', '数学'),
        _course('c2', 's1', '物理'),
        _course('c3', 's1', '英语'),
      ]);
      final sA = _session(
        id: 'sA',
        courseId: 'c1',
        semesterId: 's1',
        weekday: 1,
        startSlot: 1,
        endSlot: 2,
        weeks: const {1, 2},
      );
      final sC = _session(
        id: 'sC',
        courseId: 'c3',
        semesterId: 's1',
        weekday: 1,
        startSlot: 1,
        endSlot: 2,
        weeks: const {1, 2},
      );
      final sB = _session(
        id: 'sB',
        courseId: 'c2',
        semesterId: 's1',
        weekday: 1,
        startSlot: 3,
        endSlot: 4,
        weeks: const {1, 2},
      );
      doc.sessions.addAll([sA, sC, sB]);
      final repo = Repository(doc);
      repo.setActiveSemester('s1');
      final queries = NextClassQueries(repository: () => repo);
      final day = sem.dateOf(1, 1);
      final startA = repo.startOfSession(day, sA)!;
      final startB = repo.startOfSession(day, sB)!;

      final first = queries.nextClasses(
        now: startA.subtract(const Duration(minutes: 1)),
      );
      expect(first.map((e) => e.session.id).toSet(), {'sA', 'sC'});
      expect(first.every((e) => e.startsAt == startA), isTrue);
      expect(first.every((e) => e.week == 1), isTrue);

      final second = queries.nextClasses(
        now: startA.add(const Duration(minutes: 1)),
      );
      expect(second.map((e) => e.session.id), ['sB']);
      expect(second.single.startsAt, startB);

      final nextWeekStart = repo.startOfSession(sem.dateOf(2, 1), sA)!;
      final third = queries.nextClasses(
        now: startB.add(const Duration(minutes: 1)),
      );
      expect(third.map((e) => e.session.id).toSet(), {'sA', 'sC'});
      expect(third.every((e) => e.week == 2), isTrue);
      expect(third.every((e) => e.startsAt == nextWeekStart), isTrue);

      final beforeSemester = queries.nextClasses(now: DateTime(2026, 8, 1));
      expect(beforeSemester.map((e) => e.session.id).toSet(), {'sA', 'sC'});
      expect(beforeSemester.every((e) => e.week == 1), isTrue);

      final empty = NextClassQueries(repository: () => null);
      expect(empty.nextClasses(now: startA), isEmpty);
    });
  });

  group('CourseQueries', () {
    test('空库下所有课程查询保持空值和默认显示名', () {
      final queries = CourseQueries(repository: () => null);
      final course = _course('c1', 's1', '课程原名');
      final session = _session(
        id: 's1',
        courseId: 'c1',
        semesterId: 's1',
        weekday: 1,
        startSlot: 1,
        endSlot: 2,
      );
      expect(queries.courses, isEmpty);
      expect(queries.sessions, isEmpty);
      expect(queries.customCourses, isEmpty);
      expect(queries.hasTimetable, isFalse);
      expect(queries.sessionsAtWeek(1, 1), isEmpty);
      expect(queries.sessionsAt(1), isEmpty);
      expect(queries.courseOf(session), isNull);
      expect(queries.conflicts, isEmpty);
      expect(queries.isSessionInProgress(session), isFalse);
      expect(queries.showWeekendInGrid, isTrue);
      expect(queries.displayCourseName(course), '课程原名');
      expect(queries.adjustmentHistoryFor(session), isEmpty);
      expect(queries.originOfAdjusted(session), isNull);
    });

    test('查询课表、冲突、进行中课程、别名、调课记录和周末列', () {
      final doc = _document();
      final sem = _semester(
        's1',
        startDate: DateTime(2026, 9, 7),
        totalWeeks: 4,
      );
      doc.semesters.add(sem);
      final c1 = _course('c1', 's1', '高等数学');
      final c2 = _course('c2', 's1', '大学物理');
      final custom = Course(
        id: 'custom-1',
        semesterId: 's1',
        name: '自定义课',
        provenance: Provenance(
          sourceId: Repository.customSourceId,
          fetchedAt: DateTime(2026, 9, 1),
        ),
      );
      doc.courses.addAll([c1, c2, custom]);
      final s1 = _session(
        id: 's1',
        courseId: 'c1',
        semesterId: 's1',
        weekday: 1,
        startSlot: 1,
        endSlot: 2,
        weeks: const {1, 2},
      );
      final s2 = _session(
        id: 's2',
        courseId: 'c2',
        semesterId: 's1',
        weekday: 2,
        startSlot: 3,
        endSlot: 4,
        weeks: const {1, 2},
      );
      final overlap = _session(
        id: 'overlap',
        courseId: 'c2',
        semesterId: 's1',
        weekday: 1,
        startSlot: 2,
        endSlot: 3,
        weeks: const {2, 3},
      );
      final customSession = _session(
        id: 'custom-s',
        courseId: 'custom-1',
        semesterId: 's1',
        weekday: 3,
        startSlot: 1,
        endSlot: 2,
      );
      final weekend = _session(
        id: 'weekend',
        courseId: 'c1',
        semesterId: 's1',
        weekday: 6,
        startSlot: 1,
        endSlot: 2,
        weeks: const {2},
      );
      doc.sessions.addAll([s1, s2, overlap, customSession, weekend]);
      doc.settings = doc.settings.copyWith(
        courseAliases: const {'c1': '  高数  '},
      );
      doc.adjustmentHistory.addAll([
        AdjustmentHistoryEntry(
          id: 'hOld',
          semesterId: 's1',
          sourceSlotKey: s1.slotKey,
          startWeek: 1,
          previousAdjustments: const [],
          changedAt: DateTime(2026, 9, 2),
        ),
        AdjustmentHistoryEntry(
          id: 'hNew',
          semesterId: 's1',
          sourceSlotKey: s1.slotKey,
          startWeek: 1,
          previousAdjustments: const [],
          changedAt: DateTime(2026, 9, 3),
        ),
        AdjustmentHistoryEntry(
          id: 'hOther',
          semesterId: 's2',
          sourceSlotKey: s1.slotKey,
          startWeek: 1,
          previousAdjustments: const [],
          changedAt: DateTime(2026, 9, 4),
        ),
      ]);
      final repo = Repository(doc);
      repo.setActiveSemester('s1');

      var selectedWeek = 2;
      var showWeekend = false;
      var smartWeekend = true;
      final queries = CourseQueries(
        repository: () => repo,
        activeSemester: () => repo.activeSemester,
        selectedWeek: () => selectedWeek,
        schedule: () => repo.schedule,
        showWeekend: () => showWeekend,
        smartWeekend: () => smartWeekend,
      );

      expect(queries.courses.map((c) => c.id), ['c1', 'c2', 'custom-1']);
      expect(queries.sessions.length, 5);
      expect(queries.customCourses.map((c) => c.id), ['custom-1']);
      expect(queries.hasTimetable, isTrue);
      expect(queries.sessionsAtWeek(1, 1).map((s) => s.id), ['s1']);
      expect(queries.sessionsAtWeek(2, 1).map((s) => s.id), ['s1', 'overlap']);
      expect(queries.sessionsAt(1).map((s) => s.id), ['s1', 'overlap']);
      selectedWeek = 1;
      expect(queries.sessionsAt(1).map((s) => s.id), ['s1']);
      selectedWeek = 4;
      expect(queries.sessionsAt(1), isEmpty);
      selectedWeek = 2;

      expect(queries.courseOf(s1)?.id, 'c1');
      expect(
        queries.courseOf(
          _session(
            id: 'missing',
            courseId: 'missing',
            semesterId: 's1',
            weekday: 1,
            startSlot: 1,
            endSlot: 2,
          ),
        ),
        isNull,
      );

      expect(queries.conflicts.length, 1);
      expect(queries.conflicts.single.a.id, 's1');
      expect(queries.conflicts.single.b.id, 'overlap');
      expect(queries.conflicts.single.weeks, [2]);

      final day = sem.dateOf(1, 1);
      final start = repo.startOfSession(day, s1)!;
      final endTime = repo.schedule.slotAt(s1.endSlot).endTime;
      final end = DateTime(
        day.year,
        day.month,
        day.day,
        endTime.hour,
        endTime.minute,
      );
      expect(
        queries.isSessionInProgress(
          s1,
          now: start.subtract(const Duration(minutes: 1)),
        ),
        isFalse,
      );
      expect(
        queries.isSessionInProgress(
          s1,
          now: start.add(const Duration(minutes: 1)),
        ),
        isTrue,
      );
      expect(queries.isSessionInProgress(s1, now: end), isFalse);
      expect(
        queries.isSessionInProgress(
          s2,
          now: start.add(const Duration(minutes: 1)),
        ),
        isFalse,
      );

      expect(queries.displayCourseName(c1), '高数');
      expect(queries.displayCourseName(c2), '大学物理');

      expect(queries.adjustmentHistoryFor(s1).map((e) => e.id), [
        'hNew',
        'hOld',
      ]);
      final adjusted = _session(
        id: 'adjusted',
        courseId: 'c1',
        semesterId: 's1',
        weekday: 5,
        startSlot: 3,
        endSlot: 4,
        weeks: const {2},
        adjustedFrom: 'c1|1|1|2#2',
      );
      expect(queries.adjustmentHistoryFor(adjusted).map((e) => e.id), [
        'hNew',
        'hOld',
      ]);
      expect(queries.originOfAdjusted(s1), isNull);
      expect(queries.originOfAdjusted(adjusted), (1, 1, 2, 2, false));
      final recurring = _session(
        id: 'recurring',
        courseId: 'c1',
        semesterId: 's1',
        weekday: 5,
        startSlot: 5,
        endSlot: 6,
        weeks: const {2, 3},
        adjustedFrom: 'c1|3|3|4#6+',
      );
      expect(queries.originOfAdjusted(recurring), (3, 3, 4, 6, true));

      expect(queries.showWeekendInGrid, isTrue);
      selectedWeek = 1;
      expect(queries.showWeekendInGrid, isFalse);
      selectedWeek = 2;
      smartWeekend = false;
      expect(queries.showWeekendInGrid, isFalse);
      showWeekend = true;
      expect(queries.showWeekendInGrid, isTrue);
    });
  });

  group('TimetableCommands 与 AppState', () {
    test('周次导航收敛到 1..totalWeeks，重复选择不通知', () {
      var week = 1;
      var notifications = 0;
      final commands = TimetableCommands(
        selectedWeek: () => week,
        setSelectedWeek: (value) => week = value,
        totalWeeks: () => 12,
        notify: () => notifications++,
      );
      commands.selectWeek(0);
      expect(week, 1);
      expect(notifications, 0);
      commands.selectWeek(5);
      expect(week, 5);
      expect(notifications, 1);
      commands.selectWeek(5);
      expect(notifications, 1);
      commands.selectWeek(99);
      expect(week, 12);
      expect(notifications, 2);
      commands.nextWeek();
      expect(week, 12);
      expect(notifications, 2);
      commands.prevWeek();
      expect(week, 11);
      expect(notifications, 3);
    });

    test('空库 AppState 的领域查询保持空、零值与默认语义', () {
      final state = AppState();
      addTearDown(state.dispose);
      final now = DateTime(2026, 12, 14, 10);
      final course = _course('c1', 's1', '课程');
      final session = _session(
        id: 's1',
        courseId: 'c1',
        semesterId: 's1',
        weekday: 1,
        startSlot: 1,
        endSlot: 2,
      );

      expect(state.courses, isEmpty);
      expect(state.sessions, isEmpty);
      expect(state.customCourses, isEmpty);
      expect(state.hasTimetable, isFalse);
      expect(state.sessionsAtWeek(1, 1), isEmpty);
      expect(state.sessionsAt(1), isEmpty);
      expect(state.todaySessions, isEmpty);
      expect(state.remainingClassesToday(now), isEmpty);
      expect(state.courseOf(session), isNull);
      expect(state.nextClasses(now: now), isEmpty);
      expect(state.conflicts, isEmpty);
      expect(state.showWeekendInGrid, isTrue);
      expect(state.displayCourseName(course), '课程');
      expect(state.adjustmentHistoryFor(session), isEmpty);
      expect(state.originOfAdjusted(session), isNull);

      expect(state.grades, isEmpty);
      expect(state.exams, isEmpty);
      expect(state.gradesFor(null), isEmpty);
      expect(state.gradesFor('s1'), isEmpty);
      expect(state.examsFor(null), isEmpty);
      expect(state.examsFor('s1'), isEmpty);
      expect(state.semestersWithGrades, isEmpty);
      expect(state.semestersWithExams, isEmpty);
      expect(state.upcomingExams, isEmpty);
      expect(state.hasAnyExam, isFalse);
      expect(state.currentStats.courseCount, 0);
      expect(state.currentStats.gpa, 0);
      expect(state.cumulativeStats.courseCount, 0);
      expect(state.statsFor(null).gpa, 0);
      expect(state.statsFor('s1').gpa, 0);
      expect(state.realWeekInActiveSemester, isNull);
      expect(state.canReturnToToday(1), isFalse);
      expect(state.isSessionInProgress(session, now: now), isFalse);
    });

    test('AppState 周次命令保持通知、边界与可覆盖性', () {
      final state = AppState();
      addTearDown(state.dispose);
      var notifications = 0;
      state.addListener(() => notifications++);
      state.selectWeek(0);
      expect(state.selectedWeek, 1);
      expect(notifications, 0);
      state.selectWeek(5);
      expect(state.selectedWeek, 5);
      expect(notifications, 1);
      state.selectWeek(5);
      expect(notifications, 1);
      state.nextWeek();
      expect(state.selectedWeek, 6);
      expect(notifications, 2);
      state.prevWeek();
      expect(state.selectedWeek, 5);
      expect(notifications, 3);
      state.selectWeek(999);
      expect(state.selectedWeek, 20);
      expect(notifications, 4);

      final bounded = _BoundedState();
      addTearDown(bounded.dispose);
      bounded.selectWeek(999);
      expect(bounded.selectedWeek, 7);
    });

    test('子类覆盖 selectWeek 时 nextWeek/prevWeek 仍走覆盖实现', () {
      final state = _RecordingSelectWeekState();
      addTearDown(state.dispose);
      state.nextWeek();
      state.prevWeek();
      expect(state.calls, [2, 0]);
    });

    test('AppState 查询通过可覆盖的 repository/semester/selectedWeek/schedule 工作', () {
      final doc = _document();
      final s1 = _semester(
        's1',
        startDate: DateTime(2026, 9, 7),
        totalWeeks: 20,
      );
      final s2 = _semester(
        's2',
        startDate: DateTime(2027, 2, 22),
        totalWeeks: 10,
      );
      doc.semesters.addAll([s1, s2]);
      doc.courses.addAll([
        _course('c1', 's1', '第一学期课'),
        _course('c2', 's2', '第二学期课'),
      ]);
      final s2Session1 = _session(
        id: 's2-1',
        courseId: 'c2',
        semesterId: 's2',
        weekday: 1,
        startSlot: 1,
        endSlot: 2,
        weeks: const {1},
      );
      final s2Session2 = _session(
        id: 's2-2',
        courseId: 'c2',
        semesterId: 's2',
        weekday: 1,
        startSlot: 3,
        endSlot: 4,
        weeks: const {2},
      );
      final s2Weekend = _session(
        id: 's2-weekend',
        courseId: 'c2',
        semesterId: 's2',
        weekday: 6,
        startSlot: 1,
        endSlot: 2,
        weeks: const {2},
      );
      doc.sessions.addAll([
        _session(
          id: 's1-1',
          courseId: 'c1',
          semesterId: 's1',
          weekday: 1,
          startSlot: 1,
          endSlot: 2,
          weeks: const {1},
        ),
        s2Session1,
        s2Session2,
        s2Weekend,
      ]);
      doc.grades.addAll(const [
        GradeRecord(
          id: 'g1',
          semesterId: 's1',
          courseName: '一',
          credit: 2,
          score: 60,
        ),
        GradeRecord(
          id: 'g2',
          semesterId: 's2',
          courseName: '二',
          credit: 3,
          score: 90,
          courseType: '必修',
        ),
      ]);
      doc.exams.addAll([
        ExamRecord(
          id: 'e1',
          semesterId: 's1',
          courseName: '一',
          examDate: DateTime(2026, 9, 10),
          startTime: '09:00',
        ),
        ExamRecord(
          id: 'e2',
          semesterId: 's2',
          courseName: '二',
          examDate: DateTime(2027, 3, 1),
          startTime: '09:00',
        ),
      ]);
      final repo = Repository(doc);
      repo.setActiveSemester('s1');
      final state = _OverriddenState(repo, s2);

      expect(state.currentStats.courseCount, 1);
      expect(state.currentStats.gpa, closeTo(4.0, 1e-9));
      expect(state.grades.map((g) => g.id), ['g2']);
      expect(state.exams.map((e) => e.id), ['e2']);
      expect(state.statsFor('s1').courseCount, 1);
      expect(state.statsFor('s1').gpa, closeTo(1.0, 1e-9));
      expect(state.customCourses, isEmpty);
      expect(state.hasTimetable, isTrue);
      expect(state.sessionsAtWeek(1, 1).map((s) => s.id), ['s2-1']);
      expect(state.sessionsAt(1).map((s) => s.id), ['s2-2']);
      expect(state.conflicts, isEmpty);
      expect(state.showWeekendInGrid, isTrue);
      expect(state.displayCourseName(doc.courses[1]), '第二学期课');

      final day = s2.dateOf(1, 1);
      final start = repo.startOfSession(day, s2Session1)!;
      expect(state.isSessionInProgress(s2Session1, now: start), isTrue);
      // 覆盖的 semester/repository 来自 s2；周一第 1-2 节尚未开始时应能查到。
      final beforeStart = start.subtract(const Duration(minutes: 1));
      expect(
        state.remainingClassesToday(beforeStart).map((e) => e.session.id),
        ['s2-1'],
      );
      final next = state.nextClasses(now: beforeStart);
      expect(next.map((e) => e.session.id), ['s2-1']);
    });
  });
}

class _BoundedState extends AppState {
  @override
  int get totalWeeks => 7;
}

class _RecordingSelectWeekState extends AppState {
  final calls = <int>[];
  @override
  void selectWeek(int week) {
    calls.add(week);
  }
}

class _OverriddenState extends AppState {
  _OverriddenState(this._repo, this._sem);

  final Repository _repo;
  final Semester _sem;

  @override
  Repository? get repository => _repo;

  @override
  Semester? get semester => _sem;

  @override
  int get selectedWeek => 2;

  @override
  Schedule get schedule => _repo.schedule;

  @override
  bool get showWeekend => false;

  @override
  bool get smartWeekend => true;
}
