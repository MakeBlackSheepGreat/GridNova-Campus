import '../../data/models.dart';
import '../../data/repository.dart';

/// 成绩与考试的只读领域查询。
///
/// 不依赖 UI 状态，只通过回调读取当前仓库/当前学期，便于单独测试，
/// 也让 [AppState] 的公开查询方法保持可覆盖。
class GradeExamQueries {
  GradeExamQueries({
    required Repository? Function() repository,
    Semester? Function()? activeSemester,
  }) : _repository = repository,
       _activeSemester = activeSemester ?? (() => repository()?.activeSemester);

  final Repository? Function() _repository;
  final Semester? Function() _activeSemester;

  static const _emptyStats = AcademicStats(
    courseCount: 0,
    totalCredit: 0,
    earnedCredit: 0,
    gpa: 0,
    weightedAverage: 0,
    failedCount: 0,
  );

  /// 当前查看学期的学业统计。
  AcademicStats get currentStats {
    final sem = _activeSemester();
    if (sem == null) return _emptyStats;
    return _repository()?.statsOf(sem.id) ?? _emptyStats;
  }

  /// 全部修读记录的累计统计。
  AcademicStats get cumulativeStats =>
      _repository()?.cumulativeStats() ?? _emptyStats;

  /// 按学期取统计。[semesterId] 为 null 表示全部修读记录。
  AcademicStats statsFor(String? semesterId) {
    final repo = _repository();
    if (repo == null) return _emptyStats;
    if (semesterId == null) return repo.cumulativeStats();
    return repo.statsOf(semesterId);
  }

  /// 按学期取成绩列表。[semesterId] 为 null 表示全部。
  List<GradeRecord> gradesFor(String? semesterId) {
    final repo = _repository();
    if (repo == null) return const [];
    if (semesterId == null) return repo.document.grades;
    return repo.gradesOf(semesterId);
  }

  /// 所有**真的有成绩**的学期，按时间倒序。用于成绩页的学期下拉。
  List<Semester> get semestersWithGrades {
    final repo = _repository();
    if (repo == null) return const [];
    final ids = repo.document.grades.map((g) => g.semesterId).toSet();
    final list = repo.document.semesters
        .where((s) => ids.contains(s.id))
        .toList();
    list.sort((a, b) => b.startDate.compareTo(a.startDate));
    return list;
  }

  /// 按学期取考试。[semesterId] 为 null 表示全部。
  List<ExamRecord> examsFor(String? semesterId) {
    final repo = _repository();
    if (repo == null) return const [];
    if (semesterId == null) return repo.document.exams;
    return repo.document.exams
        .where((e) => e.semesterId == semesterId)
        .toList();
  }

  /// 所有**真的有考试**的学期，按时间倒序。
  List<Semester> get semestersWithExams {
    final repo = _repository();
    if (repo == null) return const [];
    final ids = repo.document.exams.map((e) => e.semesterId).toSet();
    final list = repo.document.semesters
        .where((s) => ids.contains(s.id))
        .toList();
    list.sort((a, b) => b.startDate.compareTo(a.startDate));
    return list;
  }

  /// 当前查看学期的成绩。
  List<GradeRecord> get grades {
    final sem = _activeSemester();
    if (sem == null) return const [];
    return _repository()?.gradesOf(sem.id) ?? const [];
  }

  /// 当前查看学期的考试，按开始时间排序，时间待定的排最后。
  List<ExamRecord> get exams {
    final sem = _activeSemester();
    if (sem == null) return const [];
    final list = _repository()?.examsOf(sem.id) ?? const <ExamRecord>[];
    return [...list]..sort((a, b) {
      final ad = a.startsAt;
      final bd = b.startsAt;
      if (ad == null && bd == null) return 0;
      if (ad == null) return 1;
      if (bd == null) return -1;
      return ad.compareTo(bd);
    });
  }

  /// 是否有任何考试数据。
  bool get hasAnyExam => (_repository()?.document.exams ?? const []).isNotEmpty;

  /// 相对 [now] 未来 21 天及正在进行的考试。
  List<ExamRecord> upcomingExamsAt(DateTime now) {
    final limit = now.add(const Duration(days: 21));
    return exams.where((e) {
      final t = e.startsAt;
      if (t == null) return false;
      return t.isBefore(limit) &&
          (t.isAfter(now) || e.phaseAt(now) == ExamPhase.ongoing);
    }).toList();
  }

  /// 未来 21 天及正在进行的考试。
  List<ExamRecord> get upcomingExams => upcomingExamsAt(DateTime.now());
}
