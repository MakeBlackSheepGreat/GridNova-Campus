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

    // 同名课程收敛：见 _collapseDuplicateCourses 的说明。
    if (bundle.courses.isNotEmpty || bundle.sessions.isNotEmpty) {
      _collapseDuplicateCourses();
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

  /// 把同一学期里「名称相同、id 不同」的课程行收敛成一条。
  ///
  /// 课程 id 的归属在同步侧改过几次（先是教务课程号，后改为按学期 + 课程名派生），
  /// 按旧规则写进库的行不会因为规则变化自动消失：真机上的表现是课程列表里
  /// 同一门课出现两条、时段各挂各的，课表看起来重复（2027-01-02 实测 32 门里 7 对同名）。
  /// 这里以「挂着时段最多的那条」为准，把其余行上的时段改挂过来再删掉它们，
  /// 最后按时段签名再收敛一次，避免改挂后同一格出现两遍。
  ///
  /// 自定义课程（来源 `custom`）不参与：用户自己建的同名课程是两条正当记录。
  void _collapseDuplicateCourses() {
    final sessionCount = <String, int>{};
    for (final session in _doc.sessions) {
      if (session.adjustedFrom != null) continue;
      sessionCount[session.courseId] = (sessionCount[session.courseId] ?? 0) + 1;
    }
    final groups = <String, List<int>>{};
    for (var i = 0; i < _doc.courses.length; i++) {
      final course = _doc.courses[i];
      if (course.provenance?.sourceId == 'custom') continue;
      final name = course.name.trim();
      if (name.isEmpty) continue;
      (groups['${semesterKeyOf(course.semesterId)}\u0000$name'] ??= []).add(i);
    }
    final drop = <int>{};
    final remap = <String, String>{};
    for (final group in groups.values) {
      if (group.length < 2) continue;
      group.sort((a, b) {
        final ca = sessionCount[_doc.courses[a].id] ?? 0;
        final cb = sessionCount[_doc.courses[b].id] ?? 0;
        if (ca != cb) return cb.compareTo(ca);
        return a.compareTo(b);
      });
      final winner = _doc.courses[group.first];
      for (final index in group.skip(1)) {
        // 教师不同且都不为空时按两门课处理：同名不同老师往往真是两个教学班，
        // 合并会把其中一个班从课表上抹掉。
        final winnerTeacher = winner.teacher?.trim() ?? '';
        final otherTeacher = _doc.courses[index].teacher?.trim() ?? '';
        if (winnerTeacher.isNotEmpty &&
            otherTeacher.isNotEmpty &&
            winnerTeacher != otherTeacher) {
          continue;
        }
        remap[_doc.courses[index].id] = winner.id;
        drop.add(index);
      }
    }
    if (drop.isEmpty) return;
    for (var i = 0; i < _doc.sessions.length; i++) {
      final session = _doc.sessions[i];
      final target = remap[session.courseId];
      if (target == null) continue;
      _doc.sessions[i] = CourseSession(
        id: session.id,
        courseId: target,
        semesterId: session.semesterId,
        weekday: session.weekday,
        startSlot: session.startSlot,
        endSlot: session.endSlot,
        weeks: session.weeks,
        location: session.location,
        teacher: session.teacher,
        topic: session.topic,
        provenance: session.provenance,
        adjustedFrom: session.adjustedFrom,
      );
    }
    final dropSorted = drop.toList()..sort((a, b) => b.compareTo(a));
    for (final index in dropSorted) {
      _doc.courses.removeAt(index);
    }
    final seen = <String>{};
    _doc.sessions.removeWhere((session) {
      if (session.adjustedFrom != null) return false;
      return !seen.add(_sessionKey(session));
    });
  }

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

    // 培养方案只有一份真理：换了来源（例如原先从 PDF 导入，后来改成教务同步）时，
    // 另一来源的同课程号 / 同课程名行必须让位，否则两套方案叠加会把「需修学分」翻倍。
    // 真机实测（2027-01-02）：教务同步给出必修 139.5 + 限选 54 + 其他 43 = 236.5，
    // 与旧的 177.5/59 两套并存，学分页显示成「需修 430 / 必修 317」。
    final incomingKeys = <String>{
      for (final course in incoming) _planCourseKey(course),
    }..removeWhere((key) => key.isEmpty);
    if (incomingKeys.isNotEmpty) {
      _doc.planCourses.removeWhere(
        (course) =>
            !scopes.contains(_normalizeSource(course.sourceId)) &&
            incomingKeys.contains(_planCourseKey(course)),
      );
    }
  }

  /// 培养方案课程的跨来源去重键：优先课程号，没有课程号时退化为课程名。
  String _planCourseKey(PlanCourse course) {
    final code = (course.courseCode ?? '').trim();
    if (code.isNotEmpty) return 'c:$code';
    final name = course.courseName.trim();
    return name.isEmpty ? '' : 'n:$name';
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

    // 与培养方案课程同理：换了来源后，另一来源的同一学分要求节点要让位，
    // 否则「需修学分」的必修/选修拆分还是旧方案的数字（真机：177.5 / 59）。
    final incomingIds = <String>{
      for (final requirement in incoming) requirement.id.trim(),
    }..removeWhere((id) => id.isEmpty);
    if (incomingIds.isNotEmpty) {
      _doc.planRequirements.removeWhere(
        (requirement) =>
            !scopes.contains(_normalizeSource(requirement.sourceId)) &&
            incomingIds.contains(requirement.id.trim()),
      );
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
