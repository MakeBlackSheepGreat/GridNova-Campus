import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

import 'package:gridnova_campus/sync/reminder_service.dart';

void main() {
  late AppState state;
  test('reopening after lock restores the browsing week and tab', () async {
    state.selectWeek(7);
    state.browsing.tab = 2;
    state.browsing.segment = 1;
    state.browsing.gradeQuery = '物理';
    state.lock();
    expect((await state.openVault()).ok, isTrue);
    expect(state.selectedWeek, 7);
    expect(state.browsing.tab, 2);
    expect(state.browsing.segment, 1);
    expect(state.browsing.gradeQuery, '物理');
  });
  test('周二开学时仍按周一换周，开学前不排课', () {
    final sem = Semester(
      id: 'fall',
      name: 'fall',
      startDate: DateTime(2026, 9, 1),
      totalWeeks: 20,
    );
    expect(sem.weekOf(DateTime(2026, 8, 31)), 0);
    expect(sem.dateOf(1, 5), DateTime(2026, 9, 4));
    expect(sem.weekOf(DateTime(2026, 9, 7)), 2);
  });
  test('旧版关闭总开关时迁移不会打开通知', () {
    final settings = AppSettings.fromJson({
      'notificationsEnabled': false,
      'notifyOnExamDay': true,
    });
    expect(settings.notifyOnExamDay, false);
    expect(settings.eventReminders, false);
    final next = settings.copyWith(eventReminders: true, notifyOnExamDay: true);
    final saved = AppSettings.fromJson(next.toJson());
    expect(saved.eventReminders && saved.notifyOnExamDay, true);
    expect(saved.notificationsEnabled, false);
  });
  test('浏览历史学期不影响下月课程提醒', () {
    final repo = state.repository!;
    final sem = state.semester!;
    repo.document.semesters.add(
      Semester(
        id: 'past',
        name: 'past',
        startDate: DateTime(2021),
        totalWeeks: 20,
      ),
    );
    repo.document.settings = repo.document.settings.copyWith(
      activeSemesterId: 'past',
      notificationsEnabled: true,
    );
    final plan = ReminderService.plan(repo, sem.dateOf(2, 1));
    expect(plan.map((r) => sem.weekOf(r.triggerAt)), [6, 8]);
  });
  test('原位编辑保留 ID 和备注，日程可单独排程', () async {
    final repo = state.repository!;
    final date = DateTime(2026, 10, 20, 12);
    repo.document.settings = repo.document.settings.copyWith(
      eventReminders: true,
      notificationsEnabled: false,
    );
    repo.document.calendarEvents.add(
      CalendarEvent(
        id: 'e',
        title: 'old',
        startAt: date,
        endAt: date.add(const Duration(hours: 1)),
        note: 'keep',
      ),
    );
    expect(
      await state.addCalendarEvent(
        existingId: 'e',
        title: 'new',
        startAt: date,
        endAt: date.add(const Duration(hours: 1)),
        remindBeforeMinutes: 15,
      ),
      isTrue,
    );
    expect(state.calendarEvents.single.id, 'e');
    expect(state.calendarEvents.single.note, 'keep');
    expect(
      ReminderService.plan(repo, DateTime(2026, 10)).single.triggerAt,
      DateTime(2026, 10, 20, 11, 45),
    );
  });
  late Directory temp;
  late CourseSession orig;
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('gridnova_review_');
    state = AppState(
      vault: Vault(
        directory: temp,
        keyStore: InMemoryKeyStore(),
        crypto: CryptoService(),
      ),
    );
    await state.init();
    await state.createVault();
    final repo = state.repository!;
    final sem = state.semester!;
    repo.document.courses.add(
      Course(id: 'c', semesterId: sem.id, name: 'Test'),
    );
    orig = CourseSession(
      id: 's',
      courseId: 'c',
      semesterId: sem.id,
      weekday: 3,
      startSlot: 3,
      endSlot: 4,
      weeks: {6, 8},
    );
    repo.document.sessions.add(orig);
    repo.invalidateIndex();
  });
  tearDown(() async {
    state.dispose();
    await temp.delete(recursive: true);
  });
  test('one lesson moved Wed to Fri should have one reminder', () async {
    final sem = state.semester!;
    await state.adjustSession(
      session: orig,
      week: 6,
      onlyThisWeek: true,
      weekday: 5,
      startSlot: 5,
      endSlot: 6,
    );
    final monday = sem.dateOf(6, 1);
    expect(state.sessionsAtWeek(6, 3), isEmpty);
    expect(state.sessionsAtWeek(6, 5), hasLength(1));
    final specs = ReminderService.buildSpecs(
      repo: state.repository!,
      semester: sem,
      now: monday,
      beforeMinutes: 10,
      examBeforeMinutes: 30,
      notifyOnExamDay: true,
      quietHoursEnabled: false,
      quietStart: 23,
      quietEnd: 7,
    );
    expect(specs.map((e) => e.triggerAt.weekday).toList(), [5]);
  });
  test('move subsequent occurrences: weeks 6 and 8', () async {
    await state.adjustSession(
      session: orig,
      week: 6,
      onlyThisWeek: false,
      weekday: 5,
      startSlot: 5,
      endSlot: 6,
    );
    expect(
      [
        for (var w = 6; w <= state.semester!.totalWeeks; w++)
          if (state.sessionsAtWeek(w, 5).isNotEmpty) w,
      ],
      [6, 8],
    );
  });
  test('move an already moved lesson again', () async {
    await state.adjustSession(
      session: orig,
      week: 6,
      onlyThisWeek: true,
      weekday: 5,
      startSlot: 5,
      endSlot: 6,
    );
    final adj = state.sessionsAtWeek(6, 5).single;
    await state.adjustSession(
      session: adj,
      week: 6,
      onlyThisWeek: true,
      weekday: 4,
      startSlot: 5,
      endSlot: 6,
    );
    expect(
      [
        for (var d = 1; d <= 7; d++)
          if (state.sessionsAtWeek(6, d).isNotEmpty) d,
      ],
      [4],
    );
  });
  test('next class returns all classes at the closest start time', () {
    final repo = state.repository!;
    final sem = state.semester!;
    repo.document.courses.add(
      Course(id: 'parallel', semesterId: sem.id, name: 'Parallel'),
    );
    repo.document.sessions.add(
      CourseSession(
        id: 'parallel-session',
        courseId: 'parallel',
        semesterId: sem.id,
        weekday: orig.weekday,
        startSlot: orig.startSlot,
        endSlot: orig.endSlot,
        weeks: orig.weeks,
      ),
    );
    repo.invalidateIndex();

    final monday = sem.dateOf(6, 1);
    final next = state.nextClasses(now: monday);

    expect(next, hasLength(2));
    expect(next.map((item) => item.course.name).toSet(), {'Test', 'Parallel'});
    expect(next.map((item) => item.week).toSet(), {6});
  });

  test('next class skips a session once its start time has passed', () {
    final repo = state.repository!;
    final sem = state.semester!;
    final firstStart = repo.startOfSession(sem.dateOf(6, 3), orig)!;

    final next = state.nextClasses(now: firstStart);

    expect(next, hasLength(1));
    expect(next.single.week, 8);
  });

  test('next class follows a moved session location and time', () async {
    final sem = state.semester!;
    await state.adjustSession(
      session: orig,
      week: 6,
      onlyThisWeek: true,
      weekday: 5,
      startSlot: 5,
      endSlot: 6,
    );
    final monday = sem.dateOf(6, 1);

    final next = state.nextClasses(now: monday);

    expect(next, hasLength(1));
    expect(next.single.session.weekday, 5);
    expect(next.single.session.startSlot, 5);
    expect(next.single.week, 6);
  });

  test('next class is empty after the final scheduled occurrence', () {
    final sem = state.semester!;
    final finalStart = state.repository!.startOfSession(
      sem.dateOf(8, orig.weekday),
      orig,
    )!;

    expect(state.nextClasses(now: finalStart), isEmpty);
  });
}
