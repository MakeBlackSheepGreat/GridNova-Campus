import '../../core/campus_time.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../data/schedule_resolver.dart';

/// 课程、课表格子与调课记录的只读领域查询。
class CourseQueries {
  CourseQueries({
    required Repository? Function() repository,
    Semester? Function()? activeSemester,
    int Function()? selectedWeek,
    Schedule Function()? schedule,
    bool Function()? showWeekend,
    bool Function()? smartWeekend,
  }) : _repository = repository,
       _activeSemester = activeSemester ?? (() => repository()?.activeSemester),
       _selectedWeek = selectedWeek ?? (() => 1),
       _schedule = schedule ?? (() => repository()!.schedule),
       _showWeekend =
           showWeekend ??
           (() => repository()?.document.settings.showWeekend ?? true),
       _smartWeekend =
           smartWeekend ??
           (() => repository()?.document.settings.smartWeekend ?? false);

  final Repository? Function() _repository;
  final Semester? Function() _activeSemester;
  final int Function() _selectedWeek;
  final Schedule Function() _schedule;
  final bool Function() _showWeekend;
  final bool Function() _smartWeekend;

  /// 全部课程（含自定义）。
  List<Course> get courses => _repository()?.document.courses ?? const [];

  /// 全部时段。
  List<CourseSession> get sessions =>
      _repository()?.document.sessions ?? const [];

  /// 当前学期的自定义课程。
  List<Course> get customCourses {
    final repo = _repository();
    final sem = _activeSemester();
    if (repo == null || sem == null) return const [];
    return repo.customCoursesOf(sem.id);
  }

  /// 当前查看学期是否有课表数据。
  bool get hasTimetable {
    final repo = _repository();
    final sem = _activeSemester();
    if (repo == null || sem == null) return false;
    return repo.sessionsOf(sem.id).isNotEmpty;
  }

  /// 指定周次的某天课程。
  ///
  /// 翻页动画需要同时渲染相邻两周，所以不能只读当前选中周。
  List<CourseSession> sessionsAtWeek(int week, int weekday) {
    final sem = _activeSemester();
    final repo = _repository();
    if (sem == null || repo == null) return const [];

    return repo.sessionsAt(sem.id, week, weekday);
  }

  /// 指定学期的全部时段（按学期读取的内部入口）。
  ///
  /// 课表写回按学期分档后，历史学期要能被查出来看，但不影响当前学期视图。
  List<CourseSession> sessionsForSemester(String semesterId) {
    final repo = _repository();
    if (repo == null || semesterId.isEmpty) return const [];
    return repo.sessionsOf(semesterId);
  }

  /// 指定学期、指定周次某天的时段（含调课结果，与当前学期视图同口径）。
  List<CourseSession> sessionsAtWeekForSemester(
    String semesterId,
    int week,
    int weekday,
  ) {
    final repo = _repository();
    if (repo == null || semesterId.isEmpty) return const [];
    return repo.sessionsAt(semesterId, week, weekday);
  }

  /// 当前查看周某天的课程。
  List<CourseSession> sessionsAt(int weekday) {
    final sem = _activeSemester();
    if (sem == null) return const [];
    return _repository()?.sessionsAt(sem.id, _selectedWeek(), weekday) ??
        const [];
  }

  /// 某条时段对应的课程。
  Course? courseOf(CourseSession session) =>
      _repository()?.courseOfSession(session);

  /// 当前查看学期的课表冲突。
  List<SessionConflict> get conflicts {
    final sem = _activeSemester();
    if (sem == null) return const [];
    return _repository()?.conflictsOf(sem.id) ?? const [];
  }

  /// 某节课当前是否正在进行。
  bool isSessionInProgress(CourseSession session, {DateTime? now}) {
    final repo = _repository();
    if (repo == null) return false;
    final at = now ?? DateTime.now();
    final semester = repo.semesterOf(at);
    if (semester == null ||
        semester.id != session.semesterId ||
        session.weekday != at.weekday ||
        !session.inWeek(semester.weekOf(at))) {
      return false;
    }
    final start = repo.startOfSession(at, session);
    if (start == null) return false;
    final endSlot = _schedule().slotAt(session.endSlot);
    final endTime = endSlot.endTime;
    final end = DateTime(
      at.year,
      at.month,
      at.day,
      endTime.hour,
      endTime.minute,
    );
    return !at.isBefore(start) && at.isBefore(end);
  }

  /// 课表里是否要显示周末列。
  bool get showWeekendInGrid {
    final repo = _repository();
    final sem = _activeSemester();
    if (repo == null || sem == null || !_smartWeekend()) return _showWeekend();
    final week = _selectedWeek();
    for (final day in [6, 7]) {
      if (repo
          .effectiveSessions(sem.id)
          .any((session) => session.weekday == day && session.inWeek(week))) {
        return true;
      }
      final date = sem.dateOf(week, day);
      if (repo.document.exams.any((exam) {
        final examDate = exam.examDate;
        return examDate != null &&
            examDate.year == date.year &&
            examDate.month == date.month &&
            examDate.day == date.day;
      })) {
        return true;
      }
      if (repo.document.calendarEvents.any((event) {
        return event.startAt.year == date.year &&
            event.startAt.month == date.month &&
            event.startAt.day == date.day;
      })) {
        return true;
      }
    }
    return false;
  }

  /// 课程显示名：有自定义别名时用别名，否则用课程原名。
  String displayCourseName(Course course) {
    final alias = _repository()?.document.settings.courseAliases[course.id];
    return alias?.trim().isNotEmpty == true ? alias!.trim() : course.name;
  }

  /// 某节课的调课历史，最新在前。
  List<AdjustmentHistoryEntry> adjustmentHistoryFor(CourseSession session) {
    final repo = _repository();
    if (repo == null) return const [];
    final source =
        parseAdjustment(session.adjustedFrom)?.source ?? session.slotKey;
    return repo.document.adjustmentHistory
        .where(
          (entry) =>
              entry.semesterId == session.semesterId &&
              entry.sourceSlotKey == source,
        )
        .toList()
      ..sort((a, b) => b.changedAt.compareTo(a.changedAt));
  }

  /// 调课记录的原时间，用于在详情里说明「这节是从哪调来的」。
  ///
  /// 返回 (原星期, 原始节, 原结束节, 起始周, 是否该周及之后)。
  /// 不是调课记录或格式对不上时返回 null。
  (int, int, int, int, bool)? originOfAdjusted(CourseSession session) {
    final af = session.adjustedFrom;
    if (af == null) return null;
    final parsed = parseAdjustment(af);
    if (parsed == null) return null;
    final slotKey = parsed.source;
    final from = parsed.week;
    final open = parsed.recurring;
    // slotKey 形如 `courseId|weekday|startSlot|endSlot`。
    // courseId 本身可能含 `|`，所以从右往左切三段。
    final parts = slotKey.split('|');
    if (parts.length < 4) return null;
    final tail = parts.sublist(parts.length - 3);
    final weekday = int.tryParse(tail[0]);
    final startSlot = int.tryParse(tail[1]);
    final endSlot = int.tryParse(tail[2]);
    if (weekday == null || startSlot == null || endSlot == null) return null;
    return (weekday, startSlot, endSlot, from, open);
  }
}
