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
      (m[c.semesterId] ??= []).add(c);
    }
    return m;
  }();

  Map<String, List<CourseSession>> get _sessionIndex => _sessionsBySem ??= () {
    final m = <String, List<CourseSession>>{};
    for (final s in _doc.sessions) {
      (m[s.semesterId] ??= []).add(s);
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
      (m[g.semesterId] ??= []).add(g);
    }
    return m;
  }();

  Map<String, List<ExamRecord>> get _examIndex => _examsBySem ??= () {
    final m = <String, List<ExamRecord>>{};
    for (final e in _doc.exams) {
      (m[e.semesterId] ??= []).add(e);
    }
    return m;
  }();

  Map<String, Course> get _courseMap =>
      _courseById ??= {for (final c in _doc.courses) c.id: c};

  List<Semester> get semesters =>
      [..._doc.semesters]..sort((a, b) => b.startDate.compareTo(a.startDate));

  Semester? get activeSemester => _doc.activeSemester;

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

  /// 合并一个抓取结果。
  ///
  /// 返回实际新增/更新的条目数量，便于给用户看到"这次同步拿到了什么"。
  MergeReport merge(FetchBundle bundle, {String? sourceId}) {
    // 数据要变了，先丢弃索引，避免读到陈旧缓存。
    invalidateIndex();

    var addedCourses = 0;
    var addedSessions = 0;
    var addedGrades = 0;
    var addedExams = 0;
    var updated = 0;

    // 轻量同步和部分失败时，只替换确实取到的学期与类别。
    if (sourceId != null) {
      final timetableTerms = bundle.sessions.map((s) => s.semesterId).toSet();
      final courseTerms = bundle.courses.map((c) => c.semesterId).toSet();
      final gradeTerms = bundle.grades.map((g) => g.semesterId).toSet();
      final examTerms = bundle.exams.map((e) => e.semesterId).toSet();
      final courseIds = bundle.courses.map((c) => c.id).toSet();
      final gradeIds = bundle.grades.map((g) => g.id).toSet();
      _doc.sessions.removeWhere(
        (s) =>
            s.provenance?.sourceId == sourceId &&
            s.adjustedFrom == null &&
            timetableTerms.contains(s.semesterId),
      );
      _doc.courses.removeWhere(
        (c) =>
            c.provenance?.sourceId == sourceId &&
            courseTerms.contains(c.semesterId) &&
            timetableTerms.contains(c.semesterId) &&
            !courseIds.contains(c.id),
      );
      _doc.grades.removeWhere(
        (g) =>
            g.provenance?.sourceId == sourceId &&
            gradeTerms.contains(g.semesterId) &&
            !gradeIds.contains(g.id),
      );
      _doc.exams.removeWhere(
        (e) =>
            !e.isCustom &&
            e.provenance?.sourceId == sourceId &&
            examTerms.contains(e.semesterId),
      );
    }

    // 培养方案：整体替换，不做增量。
    //
    // 它是教务系统按当前培养方案算出来的快照，不是逐条累积的记录。
    // 增量合并会在培养方案调整后留下已删除的课程。
    if (bundle.planCourses.isNotEmpty) {
      _doc.planCourses
        ..clear()
        ..addAll(bundle.planCourses);
    }
    if (bundle.planRequirements.isNotEmpty) {
      _doc.planRequirements
        ..clear()
        ..addAll(bundle.planRequirements);
    }

    // 学期
    for (final s in bundle.semesters) {
      final idx = _doc.semesters.indexWhere((e) => e.id == s.id);
      if (idx < 0) {
        _doc.semesters.add(s);
      } else {
        final existing = _doc.semesters[idx];
        // 只要开学日或周数不同就更新。
        //
        // 之前写的是「新日期必须比旧日期晚一天以上」，方向是单向的：
        // 本地存了 9/1（旧版推算值），校历给出 8/31（更早），
        // 条件不成立，就永远改不过来。日期差异本身就是需要更新的信号。
        final sameDay =
            s.startDate.year == existing.startDate.year &&
            s.startDate.month == existing.startDate.month &&
            s.startDate.day == existing.startDate.day;
        if (!sameDay || s.totalWeeks != existing.totalWeeks) {
          _doc.semesters[idx] = existing.copyWith(
            startDate: s.startDate,
            totalWeeks: s.totalWeeks,
            name: s.name,
          );
        }
      }
    }

    // 课程
    final courseIndex = <String, int>{};
    for (var i = 0; i < _doc.courses.length; i++) {
      courseIndex[_doc.courses[i].id] = i;
    }
    for (final c in bundle.courses) {
      final idx = courseIndex[c.id];
      if (idx == null) {
        courseIndex[c.id] = _doc.courses.length;
        _doc.courses.add(c);
        addedCourses++;
      } else {
        final old = _doc.courses[idx];
        // 只在新数据更完整时覆盖。
        final merged = old.copyWith(
          name: c.name.trim().isEmpty ? old.name : c.name,
          code: c.code,
          remark: c.remark,
          teacher: c.teacher ?? old.teacher,
          credit: c.credit ?? old.credit,
          hours: c.hours ?? old.hours,
          courseType: c.courseType ?? old.courseType,
          campus: c.campus ?? old.campus,
          provenance: _newer(c.provenance, old.provenance),
        );
        if (merged.toJson().toString() != old.toJson().toString()) {
          _doc.courses[idx] = merged;
          updated++;
        }
      }
    }

    // 时段：按签名去重。
    final sessionIndex = <String, int>{};
    for (var i = 0; i < _doc.sessions.length; i++) {
      if (_doc.sessions[i].adjustedFrom == null) {
        sessionIndex[_doc.sessions[i].signature] = i;
      }
    }
    for (final s in bundle.sessions) {
      final key = s.signature;
      final idx = sessionIndex[key];
      if (idx == null) {
        sessionIndex[key] = _doc.sessions.length;
        _doc.sessions.add(s);
        addedSessions++;
      } else {
        final old = _doc.sessions[idx];
        final newer = _newer(s.provenance, old.provenance) ?? s.provenance;
        final merged = old.copyWith(
          location: s.location ?? old.location,
          teacher: s.teacher ?? old.teacher,
          provenance: newer,
        );
        _doc.sessions[idx] = merged;
      }
    }

    // 成绩：同 id 覆盖（成绩会变化，后抓的为准）。
    final gradeIndex = <String, int>{};
    for (var i = 0; i < _doc.grades.length; i++) {
      gradeIndex[_doc.grades[i].id] = i;
    }
    for (final g in bundle.grades) {
      final idx = gradeIndex[g.id];
      if (idx == null) {
        gradeIndex[g.id] = _doc.grades.length;
        _doc.grades.add(g);
        addedGrades++;
      } else {
        final old = _doc.grades[idx];
        final oldAt =
            old.provenance?.fetchedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final newAt = g.provenance?.fetchedAt ?? DateTime.now();
        if (!newAt.isBefore(oldAt)) {
          _doc.grades[idx] = g;
          updated++;
        }
      }
    }

    // 考试
    final examIndex = <String, int>{};
    for (var i = 0; i < _doc.exams.length; i++) {
      examIndex[_doc.exams[i].id] = i;
    }
    for (final e in bundle.exams) {
      final idx = examIndex[e.id];
      if (idx == null) {
        examIndex[e.id] = _doc.exams.length;
        _doc.exams.add(e);
        addedExams++;
      } else {
        _doc.exams[idx] = e;
      }
    }

    // 学籍
    final profile = bundle.profile;
    if (profile != null && !profile.isEmpty) {
      final old = _doc.profile;
      _doc.profile = old.merge(profile);
      if (old.studentNo != _doc.profile.studentNo ||
          old.major != _doc.profile.major ||
          old.grade != _doc.profile.grade) {
        _doc.pdfPlan = null;
        _doc.pdfPlanIssue = null;
      }
    }
    if (bundle.pdfPlan != null || bundle.pdfPlanIssue != null) {
      _doc.pdfPlan = bundle.pdfPlan ?? _doc.pdfPlan;
      _doc.pdfPlanIssue = bundle.pdfPlanIssue;
    }

    // 清理「三无」学期：没有课表、没有成绩、也没有考试。
    //
    // 这类学期是早期版本枚举学年时凭空造出来的（比如入学前的 2023-2024），
    // 会在学期下拉里留下一个点进去是空白的条目。
    // 只删完全没有数据的，任何一类有记录都保留。
    final usedSemIds = <String>{
      ..._doc.sessions.map((s) => s.semesterId),
      ..._doc.grades.map((g) => g.semesterId),
      ..._doc.exams.map((e) => e.semesterId),
      ..._doc.courses.map((c) => c.semesterId),
    };
    _doc.semesters.removeWhere((s) => !usedSemIds.contains(s.id));

    // 首次同步时选定学期。
    if (_doc.settings.activeSemesterId.isEmpty && _doc.semesters.isNotEmpty) {
      final sorted = [..._doc.semesters]
        ..sort((a, b) => b.startDate.compareTo(a.startDate));
      _doc.settings = _doc.settings.copyWith(activeSemesterId: sorted.first.id);
    }

    return MergeReport(
      addedCourses: addedCourses,
      addedSessions: addedSessions,
      addedGrades: addedGrades,
      addedExams: addedExams,
      updated: updated,
      warnings: bundle.warnings,
    );
  }

  Provenance? _newer(Provenance? a, Provenance? b) {
    if (a == null) return b;
    if (b == null) return a;
    return a.fetchedAt.isAfter(b.fetchedAt) ? a : b;
  }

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

  /// 学期学分与加权平均绩点。
  AcademicStats statsOf(String semesterId) {
    final grades = gradesOf(semesterId);
    var totalCredit = 0.0;
    var earnedCredit = 0.0;
    var weightedPoints = 0.0;
    var gradedCredit = 0.0;
    var hundredScaleCredit = 0.0;
    var hundredScaleSum = 0.0;

    for (final g in grades) {
      final cr = g.credit ?? 0;
      totalCredit += cr;
      if (g.passed) earnedCredit += cr;
      if (g.effectiveGradePoint > 0) {
        weightedPoints += g.effectiveGradePoint * cr;
        gradedCredit += cr;
      }
      final s = g.score;
      if (s != null && cr > 0) {
        hundredScaleSum += s * cr;
        hundredScaleCredit += cr;
      }
    }

    final gpa = gradedCredit > 0 ? weightedPoints / gradedCredit : 0.0;
    final avgScore = hundredScaleCredit > 0
        ? hundredScaleSum / hundredScaleCredit
        : 0.0;

    final req = _requiredStats(grades);

    return AcademicStats(
      courseCount: grades.length,
      totalCredit: totalCredit,
      earnedCredit: earnedCredit,
      gpa: gpa,
      weightedAverage: avgScore,
      failedCount: grades.where((g) => !g.passed).length,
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
    var totalCredit = 0.0;
    var earned = 0.0;
    var weighted = 0.0;
    var graded = 0.0;
    var sum = 0.0;
    var sumCredit = 0.0;
    for (final g in all) {
      final cr = g.credit ?? 0;
      totalCredit += cr;
      if (g.passed) earned += cr;
      if (g.effectiveGradePoint > 0) {
        weighted += g.effectiveGradePoint * cr;
        graded += cr;
      }
      if (g.score != null && cr > 0) {
        sum += g.score! * cr;
        sumCredit += cr;
      }
    }
    final req = _requiredStats(all);
    return AcademicStats(
      courseCount: all.length,
      totalCredit: totalCredit,
      earnedCredit: earned,
      gpa: graded > 0 ? weighted / graded : 0.0,
      weightedAverage: sumCredit > 0 ? sum / sumCredit : 0.0,
      failedCount: all.where((g) => !g.passed).length,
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

  DateTime? startOfSession(DateTime day, CourseSession session) {
    if (session.weekday < 1 ||
        session.weekday > 7 ||
        session.startSlot < 1 ||
        session.endSlot < session.startSlot ||
        session.endSlot > schedule.slotCount) {
      return null;
    }
    final parts = schedule.slotAt(session.startSlot).start.split(':');
    if (parts.length != 2) return null;
    final h = int.tryParse(parts.first), m = int.tryParse(parts.last);
    if (h == null || h < 0 || h > 23 || m == null || m < 0 || m > 59) {
      return null;
    }
    return DateTime(day.year, day.month, day.day, h, m);
  }

  Schedule get schedule => _doc.settings.schedule;
}

/// 合并结果摘要。
class MergeReport {
  MergeReport({
    this.addedCourses = 0,
    this.addedSessions = 0,
    this.addedGrades = 0,
    this.addedExams = 0,
    this.updated = 0,
    List<String>? warnings,
  }) : warnings = warnings ?? [];

  final int addedCourses;
  final int addedSessions;
  final int addedGrades;
  final int addedExams;
  final int updated;
  final List<String> warnings;

  int get totalAdded => addedCourses + addedSessions + addedGrades + addedExams;

  String get summary {
    final parts = <String>[];
    if (addedCourses > 0) parts.add('课程 +$addedCourses');
    if (addedSessions > 0) parts.add('时段 +$addedSessions');
    if (addedGrades > 0) parts.add('成绩 +$addedGrades');
    if (addedExams > 0) parts.add('考试 +$addedExams');
    if (updated > 0) parts.add('更新 $updated');
    if (parts.isEmpty) return '没有新数据';
    return parts.join('，');
  }
}

/// 学业统计。
class AcademicStats {
  const AcademicStats({
    required this.courseCount,
    required this.totalCredit,
    required this.earnedCredit,
    required this.gpa,
    required this.weightedAverage,
    required this.failedCount,
    this.requiredGpa = 0,
    this.requiredCredit = 0,
  });

  final int courseCount;
  final double totalCredit;
  final double earnedCredit;
  final double gpa;
  final double weightedAverage;
  final int failedCount;

  /// 必修课平均绩点（按学分加权）。
  ///
  /// 单独算是因为保研、评奖学金看的是必修绩点，
  /// 而不是含选修的总绩点——混在一起会虚高。
  final double requiredGpa;

  /// 必修课总学分，用于说明 requiredGpa 的样本量。
  final double requiredCredit;
}

/// 课表冲突。
class SessionConflict {
  const SessionConflict({
    required this.a,
    required this.b,
    required this.weeks,
  });

  final CourseSession a;
  final CourseSession b;
  final List<int> weeks;
}
