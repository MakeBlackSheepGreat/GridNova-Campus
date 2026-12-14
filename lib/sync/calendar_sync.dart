import '../data/course_location.dart';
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
    final slot = schedule.slotAt(session.startSlot);
    final endSlot = schedule.slotAt(session.endSlot);
    final startParts = slot.start.split(':');
    final endParts = endSlot.end.split(':');
    if (startParts.length != 2 || endParts.length != 2) continue;
    final sh = int.tryParse(startParts[0]), sm = int.tryParse(startParts[1]);
    final eh = int.tryParse(endParts[0]), em = int.tryParse(endParts[1]);
    if (sh == null ||
        sm == null ||
        eh == null ||
        em == null ||
        sh < 0 ||
        sh > 23 ||
        eh < 0 ||
        eh > 23 ||
        sm < 0 ||
        sm > 59 ||
        em < 0 ||
        em > 59) {
      continue;
    }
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
