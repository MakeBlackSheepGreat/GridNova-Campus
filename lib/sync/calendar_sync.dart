import '../data/course_location.dart';
import '../core/campus_time.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../platform/platform_bridge.dart';

/// Builds date-accurate exports and commits them only after Android confirms
/// that the dedicated calendar replacement completed.
class CalendarSync {
  CalendarSync({
    Future<PlatformPermissions> Function()? permissions,
    Future<int> Function(List<CalendarEventSpec>)? export,
    Future<bool> Function()? clear,
  }) : _permissions = permissions ?? PlatformBridge.permissions,
       _export = export ?? PlatformBridge.exportCalendar,
       _clear = clear ?? PlatformBridge.clearCalendar;

  final Future<PlatformPermissions> Function() _permissions;
  final Future<int> Function(List<CalendarEventSpec>) _export;
  final Future<bool> Function() _clear;

  Future<int> export(
    Repository repository,
    String? semesterId, {
    bool allowEmpty = false,
  }) async {
    final semester = repository.semesters
        .where((item) => item.id == semesterId)
        .firstOrNull;
    if (semester == null) return -2;
    final permission = await _permissions();
    if (!permission.calendar) return -1;
    final events = buildCalendarEvents(repository, semester);
    if (events.length != repository.effectiveSessions(semester.id).length) {
      return -2;
    }
    if (events.isEmpty) {
      if (!allowEmpty) return 0;
      return await _clear() ? 1 : -2;
    }
    return _export(events);
  }

  Future<bool> clear() async {
    final permission = await _permissions();
    if (!permission.calendar) return false;
    return _clear();
  }
}

List<CalendarEventSpec> buildCalendarEvents(
  Repository repository,
  Semester semester,
) {
  final schedule = repository.schedule;
  final events = <CalendarEventSpec>[];
  for (final session in repository.effectiveSessions(semester.id)) {
    if (session.weekday < 1 ||
        session.weekday > 7 ||
        session.startSlot < 1 ||
        session.endSlot < session.startSlot ||
        session.endSlot > schedule.slotCount) {
      continue;
    }
    final course = repository.courseById(session.courseId);
    if (course == null) continue;
    // 节次时刻解析走 Schedule 的唯一实现（越界与脏数据都返回 null）。
    final startClock = Schedule.clockOf(
      schedule.slotAt(session.startSlot).start,
    );
    final endClock = Schedule.clockOf(schedule.slotAt(session.endSlot).end);
    if (startClock == null || endClock == null) continue;
    final sh = startClock.$1, sm = startClock.$2;
    final eh = endClock.$1, em = endClock.$2;
    final weeks =
        session.weeks.isEmpty
              ? List.generate(semester.totalWeeks, (index) => index + 1)
              : session.weeks
                    .where((week) => week > 0 && week <= semester.totalWeeks)
                    .toList()
          ..sort();
    weeks.removeWhere(
      (w) =>
          repository.semesterOf(semester.dateOf(w, session.weekday))?.id !=
          semester.id,
    );
    if (weeks.isEmpty) continue;
    final day = semester.dateOf(weeks.first, session.weekday);
    final start = DateTime(day.year, day.month, day.day, sh, sm);
    final minutes = (eh * 60 + em) - (sh * 60 + sm);
    if (minutes <= 0) continue;
    events.add(
      CalendarEventSpec(
        name: course.name,
        start: start,
        minutes: minutes,
        weeks: weeks,
        location: session.displayLocation,
        teacher: session.teacher ?? course.teacher,
      ),
    );
  }
  return events;
}
