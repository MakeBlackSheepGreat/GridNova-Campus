import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/core/campus_time.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:gridnova_campus/ui/timetable_clock.dart';
import 'package:gridnova_campus/ui/timetable_grid.dart';

void main() {
  test('视图模式和课程简称随保险库设置往返，旧设置保留默认周视图', () {
    const settings = AppSettings(
      timetableViewMode: 'day',
      courseAliases: {'course-id': '简称'},
    );
    final restored = AppSettings.fromJson(settings.toJson());
    expect(restored.timetableViewMode, 'day');
    expect(restored.courseAliases['course-id'], '简称');
    expect(AppSettings.fromJson({}).timetableViewMode, 'comfortable');
    expect(
      AppSettings.fromJson({'timetableViewMode': 'invalid'}).timetableViewMode,
      'comfortable',
    );
  });

  test('作息时间线按实际节次时间定位，并在课间和课后隐藏', () {
    const schedule = Schedule.defaults;
    const height = 50.0;
    final first = schedule.slotAt(1);
    final middle = DateTime(2026, 12, 14, 8, 22);
    expect(
      timetableClockOffset(schedule, height, middle),
      closeTo(height * (22 / 45), height * 0.001),
    );

    final laterSlot = schedule.slotAt(3);
    final laterMidpoint = TimeOfDay(
      hour: laterSlot.startTime.hour,
      minute: laterSlot.startTime.minute + laterSlot.durationMinutes ~/ 2,
    );
    final laterNow = DateTime(
      2026,
      12,
      14,
      laterMidpoint.hour,
      laterMidpoint.minute,
    );
    expect(
      timetableClockOffset(schedule, height, laterNow),
      closeTo(slotOffset(3, height, 0) + height / 2, 1),
    );

    final breakTime = DateTime(
      2026,
      12,
      14,
      first.endTime.hour,
      first.endTime.minute + 5,
    );
    expect(timetableClockOffset(schedule, height, breakTime), isNull);
    expect(
      timetableClockOffset(schedule, height, DateTime(2026, 12, 14, 23)),
      isNull,
    );
  });

  test('当前课程状态依实际学期、周次、星期和作息边界判定', () {
    final semester = Semester(
      id: 'active',
      name: 'active',
      startDate: DateTime(2026, 12, 7),
      totalWeeks: 18,
    );
    final session = CourseSession(
      id: 'session',
      courseId: 'course',
      semesterId: semester.id,
      weekday: 1,
      startSlot: 1,
      endSlot: 1,
      weeks: const {1},
    );
    final repo = Repository(
      VaultDocument(semesters: [semester], sessions: [session]),
    );
    final state = _ScheduleState(repo);

    expect(
      state.isSessionInProgress(session, now: DateTime(2026, 12, 7, 8, 1)),
      true,
    );
    expect(
      state.isSessionInProgress(session, now: DateTime(2026, 12, 7, 9, 0)),
      false,
    );
    expect(
      state.isSessionInProgress(session, now: DateTime(2026, 12, 14, 8, 1)),
      false,
    );
    expect(
      state.isSessionInProgress(session, now: DateTime(2026, 12, 8, 8, 1)),
      false,
    );
  });
}

class _ScheduleState extends AppState {
  _ScheduleState(this.repo);

  final Repository repo;

  @override
  Repository get repository => repo;

  @override
  Semester? get semester => repo.activeSemester;

  @override
  Schedule get schedule => repo.schedule;
}
