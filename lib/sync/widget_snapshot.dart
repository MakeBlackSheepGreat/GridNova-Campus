import 'dart:convert';

import '../data/course_location.dart';
import '../data/models.dart';
import '../data/repository.dart';

typedef _WidgetUpcoming = ({
  Course course,
  CourseSession session,
  Semester semester,
  int week,
  DateTime startsAt,
});

/// Public, minimal projection for Android launcher widgets.
/// It intentionally omits student identity, grades, credentials, and source data.
class WidgetSnapshot {
  const WidgetSnapshot({
    required this.generatedAt,
    required this.nextClasses,
    required this.today,
    required this.exams,
  });

  final DateTime generatedAt;
  final List<Map<String, Object?>> nextClasses;
  final List<Map<String, Object?>> today;
  final List<Map<String, Object?>> exams;

  Map<String, Object?> toJson() => {
    'generatedAt': generatedAt.millisecondsSinceEpoch,
    'nextClasses': nextClasses,
    'today': today,
    'exams': exams,
  };

  String encode() => jsonEncode(toJson());

  factory WidgetSnapshot.fromRepository(
    Repository repository, {
    DateTime? now,
  }) {
    final at = now ?? DateTime.now();
    Map<String, Object?> entry(_WidgetUpcoming item) => {
      'name':
          repository.document.settings.courseAliases[item.course.id]
                  ?.trim()
                  .isNotEmpty ==
              true
          ? repository.document.settings.courseAliases[item.course.id]!.trim()
          : item.course.name,
      'startAt': item.startsAt.millisecondsSinceEpoch,
      'week': item.week,
      'weekday': item.session.weekday,
      'location': item.session.compactLocation ?? '',
      'endSlot': item.session.endSlot,
    };

    final upcoming = <_WidgetUpcoming>[];
    for (final semester in repository.semesters) {
      final week = semester.weekOf(at);
      if (week > semester.totalWeeks) continue;
      final startWeek = week < 1 ? 1 : week;
      for (final session in repository.effectiveSessions(semester.id)) {
        final course = repository.courseById(session.courseId);
        if (course == null) continue;
        for (
          var candidateWeek = startWeek;
          candidateWeek <= semester.totalWeeks;
          candidateWeek++
        ) {
          if (!session.inWeek(candidateWeek)) continue;
          final day = semester.dateOf(candidateWeek, session.weekday);
          if (repository.semesterOf(day)?.id != semester.id) continue;
          final startsAt = repository.startOfSession(day, session);
          if (startsAt == null || !startsAt.isAfter(at)) continue;
          upcoming.add((
            course: course,
            session: session,
            semester: semester,
            week: candidateWeek,
            startsAt: startsAt,
          ));
          break;
        }
      }
    }
    upcoming.sort((a, b) => a.startsAt.compareTo(b.startsAt));
    final nextAt = upcoming.isEmpty ? null : upcoming.first.startsAt;
    final next = nextAt == null
        ? <Map<String, Object?>>[]
        : upcoming.where((item) => item.startsAt == nextAt).map(entry).toList();

    final today = upcoming
        .where(
          (item) =>
              item.startsAt.year == at.year &&
              item.startsAt.month == at.month &&
              item.startsAt.day == at.day,
        )
        .map(entry)
        .toList();

    final exams = repository.document.exams.where((exam) {
      final date = exam.examDate;
      if (date == null || exam.isCustom) return false;
      final day = DateTime(date.year, date.month, date.day);
      final todayDate = DateTime(at.year, at.month, at.day);
      return !day.isBefore(todayDate) &&
          !day.isAfter(todayDate.add(const Duration(days: 14)));
    }).toList()..sort((a, b) => a.examDate!.compareTo(b.examDate!));
    return WidgetSnapshot(
      generatedAt: at,
      nextClasses: next,
      today: today,
      exams: exams
          .take(5)
          .map(
            (exam) => <String, Object?>{
              'name': exam.courseName,
              'startAt': exam.examDate!.millisecondsSinceEpoch,
              'time': [
                exam.startTime,
                exam.endTime,
              ].whereType<String>().join('-'),
              'location': exam.location ?? '',
            },
          )
          .toList(),
    );
  }

  static const cleared = '{"locked":true}';
}
