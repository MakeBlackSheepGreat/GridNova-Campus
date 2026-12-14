import '../../data/repository.dart';
import 'browsing_state.dart';

/// 下一节课的领域查询。
///
/// 从所有已缓存学期里找最近一次开课，同一时间的冲突课一起返回。
class NextClassQueries {
  NextClassQueries({required Repository? Function() repository})
    : _repository = repository;

  final Repository? Function() _repository;

  List<UpcomingClass> nextClasses({DateTime? now}) {
    final repo = _repository();
    if (repo == null) return const [];
    final current = now ?? DateTime.now();
    final next = <UpcomingClass>[];
    for (final sem in repo.semesters) {
      final currentWeek = sem.weekOf(current);
      if (sem.totalWeeks < 1 || currentWeek > sem.totalWeeks) continue;
      final from = currentWeek == 0 ? 1 : currentWeek;
      for (final session in repo.effectiveSessions(sem.id)) {
        final course = repo.courseById(session.courseId);
        if (course == null) continue;
        for (var week = from; week <= sem.totalWeeks; week++) {
          if (!session.inWeek(week)) continue;
          final day = sem.dateOf(week, session.weekday);
          if (repo.semesterOf(day)?.id != sem.id) continue;
          final start = repo.startOfSession(day, session);
          if (start == null || !start.isAfter(current)) continue;
          if (next.isEmpty || start.isBefore(next.first.startsAt)) next.clear();
          if (next.isEmpty || start == next.first.startsAt) {
            next.add((
              course: course,
              session: session,
              semester: sem,
              week: week,
              startsAt: start,
            ));
          }
          break;
        }
      }
    }
    return next;
  }
}
