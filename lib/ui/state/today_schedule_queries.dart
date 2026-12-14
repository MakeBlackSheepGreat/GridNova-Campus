import '../../data/models.dart';
import '../../data/repository.dart';
import 'browsing_state.dart';

/// 今日课程与今日剩余课程的领域查询。
class TodayScheduleQueries {
  TodayScheduleQueries({required Repository? Function() repository})
    : _repository = repository;

  final Repository? Function() _repository;

  /// 今天的全部课程（按实际日期，不受浏览学期/周次影响）。
  List<CourseSession> get todaySessions =>
      _repository()?.sessionsOn(DateTime.now()) ?? const [];

  /// [now] 当天尚未开始的课程，按开始时间升序。
  List<UpcomingClass> remainingClassesToday(DateTime now) {
    final repo = _repository();
    final sem = repo?.semesterOf(now);
    if (repo == null || sem == null) return const [];
    final result = <UpcomingClass>[];
    for (final session in repo.sessionsOn(now)) {
      final course = repo.courseById(session.courseId);
      final start = repo.startOfSession(now, session);
      if (course == null || start == null || !start.isAfter(now)) continue;
      result.add((
        course: course,
        session: session,
        semester: sem,
        week: sem.weekOf(now),
        startsAt: start,
      ));
    }
    return result..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }
}
