/// 数据仓库：把多个教务系统的抓取结果合并成一份一致视图。
///
/// 合并规则（多系统并存时）：
///   * 学期：按 id 合并，开学日期以最新抓取为准；
///   * 课程：按 `学期 + 课程名 + 教师 + 来源` 生成稳定 id，同 id 保留最新一条；
///   * 时段：按 `课程 + 星期 + 节次 + 周次` 作为签名去重，新数据覆盖旧数据；
///   * 成绩：按 `学期 + 课程名` 去重，新成绩覆盖旧成绩；
///   * 考试：按 `学期 + 课程名` 去重；
///   * 学籍：字段级合并，空值不覆盖非空值。
library;

import '../core/campus_time.dart';
import '../fetch/adapter.dart';
import 'models.dart';
import 'schedule_resolver.dart';
import 'vault.dart';

part 'repository_merge_part.dart';

part 'repository_summaries.dart';

class Repository {
  Repository(this._doc);

  final VaultDocument _doc;

  VaultDocument get document => _doc;

  // ── 索引 ────────────────────────────────────────────────────
  //
  // 课表渲染时 sessionsAt 会被调用「每天 × 每页」次（7 天 × 3 页 = 21），
  // courseOf 则对每条 session 调用一次。不做索引的话，一帧就是几百次
  // 全表扫描——数据涨到几百条时肉眼可见地卡。
  //
  // 这里把「按学期分组」和「id → Course」缓存成 Map，
  // 首次访问时建一次，之后都是 O(1)。
  //
  // 失效策略：merge / 直接改 document 后调用 invalidateIndex()。
  // 没有做成自动感知是因为 document 是可变对象，
  // 无法可靠地侦测外部改动——显式失效比隐式魔法更可维护。

  Map<String, List<Course>>? _coursesBySem;
  Map<String, List<CourseSession>>? _sessionsBySem;
  Map<String, List<GradeRecord>>? _gradesBySem;
  Map<String, List<ExamRecord>>? _examsBySem;
  Map<String, Course>? _courseById;
  final _resolved = <(String, int), List<CourseSession>>{};

  /// 丢弃索引缓存。数据变更后必须调用。
  void invalidateIndex() {
    _resolved.clear();
    _coursesBySem = null;
    _sessionsBySem = null;
    _gradesBySem = null;
    _examsBySem = null;
    _courseById = null;
  }

  Map<String, List<Course>> get _courseIndex => _coursesBySem ??= () {
    final m = <String, List<Course>>{};
    for (final c in _doc.courses) {
      (m[semesterKeyOf(c.semesterId)] ??= []).add(c);
    }
    return m;
  }();

  Map<String, List<CourseSession>> get _sessionIndex => _sessionsBySem ??= () {
    final m = <String, List<CourseSession>>{};
    for (final s in _doc.sessions) {
      (m[semesterKeyOf(s.semesterId)] ??= []).add(s);
    }
    // 组内按 (星期, 起始节) 预排序，sessionsAt 就不用每次再排
    for (final list in m.values) {
      list.sort((a, b) {
        final w = a.weekday.compareTo(b.weekday);
        return w != 0 ? w : a.startSlot.compareTo(b.startSlot);
      });
    }
    return m;
  }();

  Map<String, List<GradeRecord>> get _gradeIndex => _gradesBySem ??= () {
    final m = <String, List<GradeRecord>>{};
    for (final g in _doc.grades) {
      (m[semesterKeyOf(g.semesterId)] ??= []).add(g);
    }
    return m;
  }();

  Map<String, List<ExamRecord>> get _examIndex => _examsBySem ??= () {
    final m = <String, List<ExamRecord>>{};
    for (final e in _doc.exams) {
      (m[semesterKeyOf(e.semesterId)] ??= []).add(e);
    }
    return m;
  }();

  Map<String, Course> get _courseMap =>
      _courseById ??= {for (final c in _doc.courses) c.id: c};

  List<Semester> get semesters =>
      [..._doc.semesters]..sort((a, b) => b.startDate.compareTo(a.startDate));

  Semester? get activeSemester => _doc.activeSemester;

  /// 记录实际归属的学期键。
  ///
  /// 旧保险库没有学期标识（空串）的记录按当前学期处理：只在读取与去重时
  /// 归一，不改写底层 `semesterId`，保证旧库原样保存、不丢记录
  /// （见 `docs/DATA_COMPATIBILITY.md`）。
  String semesterKeyOf(String semesterId) {
    if (semesterId.isNotEmpty) return semesterId;
    return _doc.activeSemester?.id ?? '';
  }

  /// 指定学期的全部课程。
  List<Course> coursesOf(String semesterId) =>
      List.unmodifiable(_courseIndex[semesterId] ?? const <Course>[]);

  /// 指定学期的全部时段。
  List<CourseSession> sessionsOf(String semesterId) =>
      List.unmodifiable(_sessionIndex[semesterId] ?? const <CourseSession>[]);

  List<CourseSession> effectiveSessions(String semesterId) {
    final sem = _doc.semesters.where((s) => s.id == semesterId).firstOrNull;
    if (sem == null) return sessionsOf(semesterId);
    return _resolved.putIfAbsent(
      (semesterId, sem.totalWeeks),
      () => resolveSchedule(sessionsOf(semesterId), sem.totalWeeks, courseById),
    );
  }

  List<GradeRecord> gradesOf(String semesterId) =>
      List.unmodifiable(_gradeIndex[semesterId] ?? const <GradeRecord>[]);

  List<ExamRecord> examsOf(String semesterId) =>
      List.unmodifiable(_examIndex[semesterId] ?? const <ExamRecord>[]);

  /// 按 id 取课程。O(1)。
  Course? courseById(String id) => _courseMap[id];

  /// 某条时段对应的课程：优先同一学期的那条记录。
  ///
  /// 教务课程号跨学期重复（同一门课两个学期同一个 `kch`），按 id 直接取可能
  /// 拿到别的学期那条（教师/名称改过就会显示错）。先在本学期里找，找不到再
  /// 退回 id 索引兼容缺学期标识的旧记录。
  Course? courseOfSession(CourseSession session) {
    final semesterId = semesterKeyOf(session.semesterId);
    for (final course in coursesOf(semesterId)) {
      if (course.id == session.courseId) return course;
    }
    return courseById(session.courseId);
  }

  /// 某学期某周某天的时段（已按节次排序）。
  ///
  /// 只遍历该学期的 session（索引已预排序），不再全表扫描 + 每次排序。
  List<CourseSession> sessionsAt(String semesterId, int week, int weekday) {
    final all = effectiveSessions(semesterId);
    if (all.isEmpty) return const [];
    final out = <CourseSession>[];
    for (final s in all) {
      if (s.weekday != weekday) continue;
      if (s.inWeek(week)) out.add(s);
    }
    return out;
  }

  /// 按实际日期取课，不受浏览学期、周次或显示筛选影响。
  List<CourseSession> sessionsOn(DateTime date) {
    final sem = semesterOf(date);
    if (sem == null) return const [];
    return sessionsAt(sem.id, sem.weekOf(date), date.weekday);
  }

  /// 自定义课程的来源标识。
  ///
  /// 用固定 id 而不是真实系统 id，merge 清理时按 sourceId 精确匹配，
  /// 所以自定义课程不会被任何一次同步删掉。
  static const String customSourceId = 'custom';

  /// 新增一门自定义课程及其时段。
  ///
  /// [weeks] 为空表示「每周都有」。
  /// 返回新课程的 id。
  String addCustomCourse({
    required String semesterId,
    required String name,
    String? teacher,
    String? location,
    required int weekday,
    required int startSlot,
    required int endSlot,
    Set<int> weeks = const {},
  }) {
    final now = DateTime.now();
    final courseId =
        'custom-${stableId([semesterId, name, '${now.microsecondsSinceEpoch}'])}';
    final province = Provenance(sourceId: customSourceId, fetchedAt: now);

    _doc.courses.add(
      Course(
        id: courseId,
        semesterId: semesterId,
        name: name,
        teacher: (teacher?.trim().isEmpty ?? true) ? null : teacher!.trim(),
        provenance: province,
      ),
    );

    _doc.sessions.add(
      CourseSession(
        id: 'custom-s-${stableId([courseId, '$weekday', '$startSlot', '$endSlot'])}',
        courseId: courseId,
        semesterId: semesterId,
        weekday: weekday,
        startSlot: startSlot,
        endSlot: endSlot,
        // 空集合 = 每周都有
        weeks: weeks,
        location: (location?.trim().isEmpty ?? true) ? null : location!.trim(),
        teacher: (teacher?.trim().isEmpty ?? true) ? null : teacher!.trim(),
        provenance: province,
      ),
    );

    invalidateIndex();
    return courseId;
  }

  /// 删除一门自定义课程及其全部时段。
  ///
  /// 只允许删自定义课程——教务同步来的数据删了也会在下次同步回来，
  /// 让用户以为自己删掉了反而更困惑。
  bool removeCustomCourse(String courseId) {
    final course = courseById(courseId);
    if (course == null) return false;
    if (course.provenance?.sourceId != customSourceId) return false;

    _doc.sessions.removeWhere((s) => s.courseId == courseId);
    _doc.courses.removeWhere((c) => c.id == courseId);
    invalidateIndex();
    return true;
  }

  /// 该学期的自定义课程。
  List<Course> customCoursesOf(String semesterId) => coursesOf(
    semesterId,
  ).where((c) => c.provenance?.sourceId == customSourceId).toList();

  // ───────────────────────────────────────────────────────────
  // 数据源管理
  // ───────────────────────────────────────────────────────────

  void upsertSource(SourceAccount account) {
    final idx = _doc.sources.indexWhere((e) => e.id == account.id);
    if (idx < 0) {
      _doc.sources.add(account);
    } else {
      _doc.sources[idx] = account;
    }
  }

  void removeSource(String id) {
    _doc.sources.removeWhere((e) => e.id == id);
    invalidateIndex();
    _doc.profilesBySource.remove(id);
    _doc.planCourses.removeWhere((course) => course.sourceId == id);
    _doc.planRequirements.removeWhere(
      (requirement) => requirement.sourceId == id,
    );
    if (_doc.profile.sourceId == id) {
      _doc.profile = const StudentProfile();
    }
    // 连带清理该来源的课程与时段（成绩/考试保留，属于历史记录）。
    final removedCourseIds = _doc.courses
        .where((c) => c.provenance?.sourceId == id)
        .map((c) => c.id)
        .toSet();
    _doc.courses.removeWhere((c) => removedCourseIds.contains(c.id));
    _doc.sessions.removeWhere(
      (s) =>
          removedCourseIds.contains(s.courseId) || s.provenance?.sourceId == id,
    );
  }

  SourceAccount? sourceById(String id) {
    for (final s in _doc.sources) {
      if (s.id == id) return s;
    }
    return null;
  }

  // ───────────────────────────────────────────────────────────
  // 统计
  // ───────────────────────────────────────────────────────────

  /// 学分与加权绩点的唯一累加实现。
  ///
  /// 之前 statsOf 与 cumulativeStats 各抄一遍同样六行的累加循环，
  /// 口径改动要同步两处；现在两个对外入口只负责选数据源。
  ({
    double totalCredit,
    double earnedCredit,
    double gpa,
    double avgScore,
    int failedCount,
  })
  _accumulate(Iterable<GradeRecord> grades) {
    var totalCredit = 0.0;
    var earnedCredit = 0.0;
    var weightedPoints = 0.0;
    var gradedCredit = 0.0;
    var hundredScaleCredit = 0.0;
    var hundredScaleSum = 0.0;
    var failedCount = 0;
    for (final g in grades) {
      final cr = g.credit ?? 0;
      totalCredit += cr;
      if (g.passed) {
        earnedCredit += cr;
      } else {
        failedCount += 1;
      }
      if (g.effectiveGradePoint > 0) {
        weightedPoints += g.effectiveGradePoint * cr;
        gradedCredit += cr;
      }
      final score = g.score;
      if (score != null && cr > 0) {
        hundredScaleSum += score * cr;
        hundredScaleCredit += cr;
      }
    }
    return (
      totalCredit: totalCredit,
      earnedCredit: earnedCredit,
      gpa: gradedCredit > 0 ? weightedPoints / gradedCredit : 0.0,
      avgScore: hundredScaleCredit > 0
          ? hundredScaleSum / hundredScaleCredit
          : 0.0,
      failedCount: failedCount,
    );
  }

  /// 学期学分与加权平均绩点。
  AcademicStats statsOf(String semesterId) {
    final grades = gradesOf(semesterId);
    final sum = _accumulate(grades);
    final req = _requiredStats(grades);
    return AcademicStats(
      courseCount: grades.length,
      totalCredit: sum.totalCredit,
      earnedCredit: sum.earnedCredit,
      gpa: sum.gpa,
      weightedAverage: sum.avgScore,
      failedCount: sum.failedCount,
      requiredGpa: req.$1,
      requiredCredit: req.$2,
    );
  }

  /// 必修课的 (平均绩点, 总学分)，按学分加权。
  ///
  /// 「必修」的判定与成绩页筛选共用同一套规则：courseType 或 nature
  /// 里含「必修」。不同学期教务写法略有差异（必修 / 必修课 / 公共必修），
  /// 用包含匹配最稳。
  (double, double) _requiredStats(List<GradeRecord> grades) {
    var points = 0.0;
    var credit = 0.0;
    for (final g in grades) {
      final t = '${g.courseType ?? ''}${g.nature ?? ''}';
      if (!t.contains('必修')) continue;
      final cr = g.credit ?? 0;
      if (cr <= 0) continue;
      if (g.effectiveGradePoint <= 0) continue;
      points += g.effectiveGradePoint * cr;
      credit += cr;
    }
    return (credit > 0 ? points / credit : 0.0, credit);
  }

  /// 全部学期累计统计。
  AcademicStats cumulativeStats() {
    final all = _doc.grades;
    final sum = _accumulate(all);
    final req = _requiredStats(all);
    return AcademicStats(
      courseCount: all.length,
      totalCredit: sum.totalCredit,
      earnedCredit: sum.earnedCredit,
      gpa: sum.gpa,
      weightedAverage: sum.avgScore,
      failedCount: sum.failedCount,
      requiredGpa: req.$1,
      requiredCredit: req.$2,
    );
  }

  /// 课表冲突检测。
  List<SessionConflict> conflictsOf(String semesterId) {
    final sessions = effectiveSessions(semesterId);
    final out = <SessionConflict>[];
    for (var i = 0; i < sessions.length; i++) {
      for (var j = i + 1; j < sessions.length; j++) {
        final a = sessions[i];
        final b = sessions[j];
        if (a.courseId == b.courseId) continue;
        if (a.conflictsWith(b)) {
          final weeks = a.weeks.intersection(b.weeks).toList()..sort();
          out.add(SessionConflict(a: a, b: b, weeks: weeks));
        }
      }
    }
    return out;
  }

  /// 当前是第几周。
  ///
  /// 结果是 clamp 过的：早于开学给 1，晚于结束给 totalWeeks。
  /// 想区分「真的在这一周」和「被压到边界」，用 [weekOn]。
  int currentWeek({DateTime? now}) {
    final sem = activeSemester;
    if (sem == null) return 1;
    final manual = _doc.settings.manualWeek;
    if (manual != null && manual > 0) {
      return manual.clamp(1, sem.totalWeeks);
    }
    final w = sem.weekOf(now ?? DateTime.now());
    if (w < 1) return 1;
    if (w > sem.totalWeeks) return sem.totalWeeks;
    return w;
  }

  /// [now] 落在 [sem] 的第几周，不做 clamp；不在范围内返回 null。
  int? weekOn(Semester sem, {DateTime? now}) {
    final w = sem.weekOf(now ?? DateTime.now());
    if (w < 1 || w > sem.totalWeeks) return null;
    return w;
  }

  /// [now] 落在哪个学期里（按开学日区间判断，不看 activeSemester）。
  ///
  /// 「回本周」需要它：在历史学期里点回本周时，必须先知道
  /// 今天到底属于哪个学期，不能靠 [currentWeek] 判断——
  /// 那个值被 clamp 在 1..totalWeeks，任何过去的学期都会返回
  /// totalWeeks，看起来都像「本周」。
  ///
  /// 重叠时取开学日最晚的那个（新学期优先）；都不匹配返回 null
  /// （寒暑假、或日期在所有学期区间之外）。
  Semester? semesterOf(DateTime now) {
    Semester? best;
    for (final s in _doc.semesters) {
      final w = s.weekOf(now);
      if (w < 1 || w > s.totalWeeks) continue;
      if (best == null || s.startDate.isAfter(best.startDate)) best = s;
    }
    return best;
  }

  void setActiveSemester(String id) {
    _doc.settings = _doc.settings.copyWith(activeSemesterId: id);
  }

  void updateSettings(AppSettings settings) {
    _doc.settings = settings;
  }

  /// 越界节次或脏数据一律返回 null（调用方据此跳过该时段）。
  /// 时刻解析本身在 Schedule.startOf/endOf 里只有一份实现。
  DateTime? startOfSession(DateTime day, CourseSession session) {
    if (session.weekday < 1 || session.weekday > 7) return null;
    if (session.startSlot < 1 || session.endSlot < session.startSlot) {
      return null;
    }
    return schedule.startOf(session.startSlot, day);
  }

  /// 与 [startOfSession] 同一套越界守卫的结束时刻。
  DateTime? endOfSession(DateTime day, CourseSession session) {
    if (session.weekday < 1 || session.weekday > 7) return null;
    if (session.startSlot < 1 || session.endSlot < session.startSlot) {
      return null;
    }
    return schedule.endOf(session.endSlot, day);
  }

  Schedule get schedule => _doc.settings.schedule;
}
