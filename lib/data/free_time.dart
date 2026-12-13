import '../core/campus_time.dart';
import 'repository.dart';

class BusyInterval {
  const BusyInterval({
    required this.start,
    required this.end,
    required this.title,
  });

  final DateTime start;
  final DateTime end;
  final String title;
}

class FreeInterval {
  const FreeInterval({required this.start, required this.end});

  final DateTime start;
  final DateTime end;
  int get minutes => end.difference(start).inMinutes;
}

class FreeTimeResult {
  const FreeTimeResult({required this.busy, required this.free});

  final List<BusyInterval> busy;
  final List<FreeInterval> free;
}

/// Computes a day's free intervals from the same effective schedule used by
/// the timetable, including moved sessions and user-created events.
FreeTimeResult queryFreeTime(
  Repository repository,
  Schedule schedule,
  DateTime day, {
  int minMinutes = 30,
  int fromHour = 8,
  int toHour = 22,
}) {
  if (minMinutes < 1 || fromHour < 0 || toHour > 24 || fromHour >= toHour) {
    throw ArgumentError('Invalid free-time query range');
  }
  final date = DateTime(day.year, day.month, day.day);
  final windowStart = DateTime(date.year, date.month, date.day, fromHour);
  final windowEnd = DateTime(date.year, date.month, date.day, toHour);
  final busy = <BusyInterval>[];

  for (final session in repository.sessionsOn(date)) {
    final start = repository.startOfSession(date, session);
    if (start == null) continue;
    final endTime = schedule.slotAt(session.endSlot).endTime;
    final end = DateTime(
      date.year,
      date.month,
      date.day,
      endTime.hour,
      endTime.minute,
    );
    if (end.isAfter(start)) {
      busy.add(
        BusyInterval(
          start: start,
          end: end,
          title: repository.courseById(session.courseId)?.name ?? '课程',
        ),
      );
    }
  }

  for (final exam in repository.document.exams) {
    final start = exam.startsAt;
    final end = exam.endsAt;
    if (start == null || end == null || !end.isAfter(start)) continue;
    if (start.year == date.year &&
        start.month == date.month &&
        start.day == date.day) {
      busy.add(BusyInterval(start: start, end: end, title: exam.courseName));
    }
  }

  for (final event in repository.document.calendarEvents) {
    if (!event.startAt.isBefore(windowEnd) ||
        !event.endAt.isAfter(windowStart)) {
      continue;
    }
    final start = event.startAt.isBefore(windowStart)
        ? windowStart
        : event.startAt;
    final end = event.endAt.isAfter(windowEnd) ? windowEnd : event.endAt;
    if (end.isAfter(start)) {
      busy.add(BusyInterval(start: start, end: end, title: event.title));
    }
  }

  busy.sort((a, b) => a.start.compareTo(b.start));
  final merged = <BusyInterval>[];
  for (final interval in busy) {
    if (merged.isEmpty || interval.start.isAfter(merged.last.end)) {
      merged.add(interval);
    } else {
      final previous = merged.removeLast();
      final titles = <String>{
        ...previous.title.split('、'),
        ...interval.title.split('、'),
      };
      merged.add(
        BusyInterval(
          start: previous.start,
          end: interval.end.isAfter(previous.end) ? interval.end : previous.end,
          title: titles.join('、'),
        ),
      );
    }
  }

  final free = <FreeInterval>[];
  var cursor = windowStart;
  for (final interval in merged) {
    if (interval.start.isAfter(cursor) &&
        interval.start.difference(cursor).inMinutes >= minMinutes) {
      free.add(FreeInterval(start: cursor, end: interval.start));
    }
    if (interval.end.isAfter(cursor)) cursor = interval.end;
  }
  if (windowEnd.isAfter(cursor) &&
      windowEnd.difference(cursor).inMinutes >= minMinutes) {
    free.add(FreeInterval(start: cursor, end: windowEnd));
  }
  return FreeTimeResult(
    busy: List.unmodifiable(merged),
    free: List.unmodifiable(free),
  );
}
