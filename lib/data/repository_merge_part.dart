part of 'repository.dart';

extension RepositoryMergePart on Repository {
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

    // 培养方案/学分要求：按来源替换快照，保留其他来源与旧库无来源条目。
    // 空快照直接跳过，避免部分同步或空结果覆盖已有方案。
    if (bundle.planCourses.isNotEmpty) {
      _replacePlanCourses(bundle.planCourses, sourceId);
    }
    if (bundle.planRequirements.isNotEmpty) {
      _replacePlanRequirements(bundle.planRequirements, sourceId);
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
      courseIndex[_courseKey(_doc.courses[i].semesterId, _doc.courses[i].id)] =
          i;
    }
    for (final c in bundle.courses) {
      final key = _courseKey(c.semesterId, c.id);
      final idx = courseIndex[key];
      if (idx == null) {
        courseIndex[key] = _doc.courses.length;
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
        sessionIndex[_sessionKey(_doc.sessions[i])] = i;
      }
    }
    for (final s in bundle.sessions) {
      final key = _sessionKey(s);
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
      _mergeScopedProfile(profile, sourceId);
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

  /// 课程去重键：(学期, 业务 id)。
  ///
  /// 教务的课程号跨学期重复，只按 id 去重会把历史学期的课程并进当前学期
  /// 那条记录（`copyWith` 不改学期），历史学期就一条课程都读不到。
  String _courseKey(String semesterId, String id) =>
      '${semesterKeyOf(semesterId)}\u0000$id';

  /// 时段去重键：(学期, 时段签名)。
  ///
  /// 签名本身不含学期，同一门课同星期同节次同周次在两个学期是完全一样
  /// 的签名；不分档就会互相覆盖，历史学期写回直接改掉当前学期的格子。
  String _sessionKey(CourseSession session) =>
      '${semesterKeyOf(session.semesterId)}\u0000${session.signature}';

  void _replacePlanCourses(List<PlanCourse> incoming, String? sourceId) {
    final scopes = _planScopes(
      sourceId,
      incoming.map((course) => _normalizeSource(course.sourceId)),
    );
    _doc.planCourses.removeWhere(
      (course) => scopes.contains(_normalizeSource(course.sourceId)),
    );
    for (final course in incoming) {
      final normalized = sourceId == null
          ? course
          : (course.sourceId == sourceId
                ? course
                : course.withSourceId(sourceId));
      _doc.planCourses.add(normalized);
    }
  }

  void _replacePlanRequirements(
    List<PlanRequirement> incoming,
    String? sourceId,
  ) {
    final scopes = _planScopes(
      sourceId,
      incoming.map((requirement) => _normalizeSource(requirement.sourceId)),
    );
    _doc.planRequirements.removeWhere(
      (requirement) => scopes.contains(_normalizeSource(requirement.sourceId)),
    );
    for (final requirement in incoming) {
      final normalized = sourceId == null
          ? requirement
          : (requirement.sourceId == sourceId
                ? requirement
                : requirement.withSourceId(sourceId));
      _doc.planRequirements.add(normalized);
    }
  }

  Set<String?> _planScopes(String? sourceId, Iterable<String?> itemSources) {
    final explicit = _normalizeSource(sourceId);
    if (explicit != null) return {explicit};
    return itemSources.map(_normalizeSource).toSet();
  }

  String? _normalizeSource(String? sourceId) {
    if (sourceId == null) return null;
    final trimmed = sourceId.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// 兼容主记录 profile 仅在空记录、同来源更新或历史无来源调用时变化；
  /// 其他来源只写 profilesBySource[sourceId]，避免多插件互相覆盖。
  void _mergeScopedProfile(StudentProfile incoming, String? sourceId) {
    if (incoming.isEmpty) return;
    final explicitSource = _normalizeSource(sourceId);
    final source = explicitSource ?? _normalizeSource(incoming.sourceId);
    final normalized = incoming.withSourceId(source);

    if (source == null) {
      final owner = _normalizeSource(_doc.profile.sourceId);
      if (_doc.profile.isEmpty) {
        final old = _doc.profile;
        _doc.profile = normalized;
        _clearPdfPlanIfIdentityChanged(old, normalized);
      } else if (owner == null) {
        final old = _doc.profile;
        final merged = old.merge(normalized).withSourceId(null);
        _doc.profile = merged;
        _clearPdfPlanIfIdentityChanged(old, merged);
      }
      return;
    }

    final old = _doc.profile;
    final owner = _normalizeSource(old.sourceId);
    if (old.isEmpty) {
      final previous = _doc.profilesBySource[source];
      final merged = previous == null
          ? normalized
          : previous.merge(normalized).withSourceId(source);
      _doc.profile = merged;
      _doc.profilesBySource[source] = merged;
      _clearPdfPlanIfIdentityChanged(old, merged);
      return;
    }
    if (owner == source) {
      final merged = old.merge(normalized).withSourceId(source);
      final changed = merged.toJson().toString() != old.toJson().toString();
      if (changed || _doc.profilesBySource.containsKey(source)) {
        _doc.profilesBySource[source] = merged;
      }
      _doc.profile = merged;
      _clearPdfPlanIfIdentityChanged(old, merged);
      return;
    }

    // 其他来源或旧库手工学籍仍占用兼容主记录：只更新该来源自己的快照。
    final previous = _doc.profilesBySource[source];
    final merged = previous == null
        ? normalized
        : previous.merge(normalized).withSourceId(source);
    _doc.profilesBySource[source] = merged;
  }

  void _clearPdfPlanIfIdentityChanged(
    StudentProfile before,
    StudentProfile after,
  ) {
    if (before.studentNo != after.studentNo ||
        before.major != after.major ||
        before.grade != after.grade) {
      _doc.pdfPlan = null;
      _doc.pdfPlanIssue = null;
    }
  }
}
