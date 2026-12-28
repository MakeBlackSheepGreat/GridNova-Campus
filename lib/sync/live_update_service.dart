import '../data/repository.dart';

class LiveCourseUpdate {
  const LiveCourseUpdate({
    required this.key,
    required this.title,
    required this.subtitle,
    required this.startedAt,
    required this.endsAt,
  });

  final String key;
  final String title;
  final String subtitle;
  final DateTime startedAt;
  final DateTime endsAt;
}

class LiveUpdateService {
  const LiveUpdateService._();

  static LiveCourseUpdate? activeCourse(Repository repository, DateTime now) {
    final matches = _updatesForDay(repository, now, now);
    final active = matches.where(
      (update) =>
          !now.isBefore(update.startedAt) && now.isBefore(update.endsAt),
    );
    return active.isEmpty ? null : active.first;
  }

  static List<LiveCourseUpdate> upcomingCourses(
    Repository repository,
    DateTime now, {
    int horizonDays = 7,
  }) {
    final updates = <LiveCourseUpdate>[];
    final until = DateTime(now.year, now.month, now.day + horizonDays + 1);
    for (final semester in repository.semesters) {
      for (
        var day = DateTime(now.year, now.month, now.day);
        day.isBefore(until);
        day = day.add(const Duration(days: 1))
      ) {
        final week = semester.weekOf(day);
        if (week < 1 || week > semester.totalWeeks) continue;
        updates.addAll(_updatesForDay(repository, day, now));
      }
    }
    final unique = <String, LiveCourseUpdate>{};
    for (final update in updates) {
      if (update.endsAt.isAfter(now)) unique[update.key] = update;
    }
    return unique.values.toList()
      ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
  }

  static List<LiveCourseUpdate> _updatesForDay(
    Repository repository,
    DateTime day,
    DateTime now,
  ) {
    final matches = <LiveCourseUpdate>[];
    final semester = repository.semesterOf(day);
    if (semester == null) return matches;
    for (final session in repository.sessionsAt(
      semester.id,
      semester.weekOf(day),
      day.weekday,
    )) {
      final course = repository.courseById(session.courseId);
      if (course == null) continue;
      final startsAt = repository.startOfSession(day, session);
      if (startsAt == null) continue;
      final endParts = repository.schedule
          .slotAt(session.endSlot)
          .end
          .split(':');
      if (endParts.length != 2) continue;
      final hour = int.tryParse(endParts[0]);
      final minute = int.tryParse(endParts[1]);
      if (hour == null || minute == null) continue;
      final endsAt = DateTime(day.year, day.month, day.day, hour, minute);
      if (!endsAt.isAfter(now)) continue;
      final teacher = session.teacher ?? course.teacher;
      final details = [
        if (session.location?.trim().isNotEmpty == true)
          session.location!.trim(),
        if (teacher?.trim().isNotEmpty == true) teacher!.trim(),
      ];
      matches.add(
        LiveCourseUpdate(
          key:
              '${session.semesterId}:${session.id}:${startsAt.millisecondsSinceEpoch}',
          title: course.name,
          subtitle: details.isEmpty ? '课程进行中' : details.join(' · '),
          startedAt: startsAt,
          endsAt: endsAt,
        ),
      );
    }
    matches.sort((a, b) => a.startedAt.compareTo(b.startedAt));
    return matches;
  }
}
