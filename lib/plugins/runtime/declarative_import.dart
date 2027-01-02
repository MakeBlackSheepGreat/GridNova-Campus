/// 声明式插件抓取结果 → 通用 FetchBundle 的宿主映射与写回结果类型。
///
/// 插件只输出中性的 normalized JSON（semesters/courses/sessions/grades/exams）；
/// 宿主不包含任何学校字段名或解析规则。
library;

import '../../data/models.dart';
import '../../fetch/adapter.dart';

class DeclarativeImportException implements Exception {
  const DeclarativeImportException(this.code, this.message);
  final String code;
  final String message;
  @override
  String toString() => 'DeclarativeImportException($code): $message';
}

class DeclarativeWritebackResult {
  const DeclarativeWritebackResult({
    required this.addedCourses,
    required this.addedSessions,
    required this.addedGrades,
    required this.addedExams,
    required this.updated,
    required this.dryRun,
    required this.saved,
    this.addedPlanCourses = 0,
    this.addedPlanRequirements = 0,
    this.profileUpdated = false,
  });
  final int addedCourses;
  final int addedSessions;
  final int addedGrades;
  final int addedExams;
  final int updated;
  final bool dryRun;
  final bool saved;
  final int addedPlanCourses;
  final int addedPlanRequirements;
  final bool profileUpdated;
  int get totalAdded =>
      addedCourses +
      addedSessions +
      addedGrades +
      addedExams +
      addedPlanCourses +
      addedPlanRequirements +
      (profileUpdated ? 1 : 0);
  bool get hasChanges => totalAdded > 0 || updated > 0;
  Map<String, Object?> toJson() => {
    'addedCourses': addedCourses,
    'addedSessions': addedSessions,
    'addedGrades': addedGrades,
    'addedExams': addedExams,
    'addedPlanCourses': addedPlanCourses,
    'addedPlanRequirements': addedPlanRequirements,
    'profileUpdated': profileUpdated,
    'updated': updated,
    'dryRun': dryRun,
    'saved': saved,
  };
}

class DeclarativeImportMapper {
  const DeclarativeImportMapper._();

  /// 培养方案的学期文本。
  ///
  /// 教务给的是「学年 + 学期」两列（`JYXDXNMC`=2026-2027、`JYXDXQMC`=2），
  /// 而界面按「2026-2027-2」分组。插件侧没有字符串拼接算子，所以在这里拼：
  /// 显式给了学期文本就用它，否则用学年 + 学期两段合成。
  static String? _planSemester(String? explicit, String? year, String? term) {
    final given = explicit?.trim() ?? '';
    if (given.isNotEmpty) return given;
    final y = year?.trim() ?? '';
    if (y.isEmpty) return null;
    final t = term?.trim() ?? '';
    return t.isEmpty ? y : '$y-$t';
  }
  static const int maxRows = 5000;

  /// 插件可声明的 warning 条数与单条长度上限。
  ///
  /// warning 是「部分失败仍可继续」的通道，不能反过来变成新的失败原因，因此
  /// 超限条目按条数截断、按长度截断，而不是抛错。
  static const int maxWarnings = 16;
  static const int maxWarningLength = 240;

  static final RegExp _sourceIdPattern = RegExp(
    r'^[a-z][a-zA-Z0-9_.:-]{1,95}$',
  );
  static final RegExp _sourceKeyPattern = RegExp(r'^[a-z][a-z0-9_-]{0,31}$');

  /// 将插件输出的短 sourceId 限定在插件命名空间内，避免跨插件碰撞。
  /// 未提供 sourceId 时保留既有插件来源；`pluginId:sourceId` 中的冒号
  /// 不属于合法插件 ID 字符，因此不会与其它插件 ID 拼接冲突。
  static String effectiveSourceId({
    required String pluginId,
    required Map<String, Object?> outputs,
  }) {
    if (!_sourceIdPattern.hasMatch(pluginId)) {
      throw const DeclarativeImportException(
        'IMPORT_SOURCE_INVALID',
        '插件 sourceId 无效',
      );
    }
    final raw = outputs['sourceId'];
    if (raw == null) return pluginId;
    if (raw is! String || !_sourceKeyPattern.hasMatch(raw)) {
      throw const DeclarativeImportException(
        'IMPORT_SOURCE_INVALID',
        '输出 sourceId 无效',
      );
    }
    if (raw == pluginId) return pluginId;
    final scoped = '$pluginId:$raw';
    if (!_sourceIdPattern.hasMatch(scoped)) {
      throw const DeclarativeImportException(
        'IMPORT_SOURCE_INVALID',
        '输出 sourceId 过长或无效',
      );
    }
    return scoped;
  }

  /// 读取插件声明的 `warnings`（字符串或字符串数组）。
  ///
  /// 逐条 trim、去空、去重并保持声明顺序；非字符串条目忽略。返回不可变列表。
  static List<String> warningsFrom(Map<String, Object?> outputs) {
    final raw = outputs['warnings'];
    final items = <Object?>[
      if (raw is List) ...raw,
      if (raw != null && raw is! List) raw,
    ];
    final out = <String>[];
    for (final item in items) {
      if (item is! String) continue;
      final text = item.trim();
      if (text.isEmpty || out.contains(text)) continue;
      out.add(
        text.length > maxWarningLength
            ? '${text.substring(0, maxWarningLength)}…'
            : text,
      );
      if (out.length >= maxWarnings) break;
    }
    return List.unmodifiable(out);
  }

  /// 插件显式确认「本次抓取结果就是空的」。
  ///
  /// 缺省 false：没有该标记的空结果按「未确认空」处理，页面跳过写回并保留
  /// 上次数据，避免合法空结果把全部课表/成绩清空。
  static bool confirmedEmptyFrom(Map<String, Object?> outputs) {
    final raw = outputs['confirmedEmpty'];
    if (raw is bool) return raw;
    if (raw is String) {
      final text = raw.trim().toLowerCase();
      return text == 'true' || text == '1';
    }
    return false;
  }

  /// 非致命的解析问题文案（培养方案 PDF 读取失败等）。
  static String? planIssueFrom(Map<String, Object?> outputs) {
    final raw = outputs['planIssue'];
    if (raw is! String) return null;
    final text = raw.trim();
    if (text.isEmpty) return null;
    return text.length > 512 ? text.substring(0, 512) : text;
  }

  /// 输出里是否声明了至少一条可写回的标准化记录。
  ///
  /// 页面在写回前用它区分「合法空」与「未取到数据」：四个核心列表、培养方案
  /// 两类记录与学籍都为空，且没有 `confirmedEmpty` 时不该进入写回事务。
  static bool declaresRecords(Map<String, Object?> outputs) {
    for (final key in const [
      'semesters',
      'courses',
      'sessions',
      'grades',
      'exams',
      'planCourses',
      'planRequirements',
    ]) {
      final raw = outputs[key];
      if (raw is List && raw.isNotEmpty) return true;
    }
    final profile = outputs['profile'];
    if (profile is Map && profile.isNotEmpty) return true;
    return false;
  }

  /// 输出里是否出现了任一类记录键（即使数组为空）。
  ///
  /// 用来区分两种「没有记录」：键存在但列表为空说明「抓到了、本次确实没有数据」
  /// （走保留上次结果的通道）；一个记录键都没有的流程根本不产出记录（例如只写
  /// 会话或日历的动作），不能当成空结果拦下来。
  static bool declaresRecordIntent(Map<String, Object?> outputs) {
    for (final key in const [
      'semesters',
      'courses',
      'sessions',
      'grades',
      'exams',
      'planCourses',
      'planRequirements',
      'profile',
    ]) {
      if (outputs.containsKey(key)) return true;
    }
    return false;
  }

  static FetchBundle fromOutputs(
    Map<String, Object?> outputs, {
    required String sourceId,
    DateTime? fetchedAt,

    /// 行内没有 `semesterId` 时使用的学期（宿主传当前学期）。
    ///
    /// 缺省值只为兼容旧负载：不带学期标识的记录仍按旧行为落到当前学期；
    /// 显式给出 `semesterId` 的行按该学期分档写回，不会被当前学期顶掉。
    String? defaultSemesterId,
  }) {
    if (!_sourceIdPattern.hasMatch(sourceId)) {
      throw const DeclarativeImportException(
        'IMPORT_SOURCE_INVALID',
        'sourceId 无效',
      );
    }
    final at = fetchedAt ?? DateTime.now();
    final provenance = Provenance(sourceId: sourceId, fetchedAt: at);
    final warnings = warningsFrom(outputs);
    final confirmedEmpty = confirmedEmptyFrom(outputs);
    final planIssue = planIssueFrom(outputs);
    // `planIssue` 是「某个子流程失败但整体还能用」的通知，和 warning 一样必须
    // 让用户看见；单独加进列表，避免只落在 pdfPlanIssue 里无处展示。
    final notices = <String>[
      ...warnings,
      if (planIssue != null && !warnings.contains(planIssue)) planIssue,
    ];
    final semesters = <Semester>[];
    for (final row in _rows(outputs, 'semesters')) {
      final id = _required(row, 'id');
      final name = _optional(row, 'name') ?? id;
      final start = DateTime.tryParse(_required(row, 'startDate'));
      if (start == null) {
        throw const DeclarativeImportException(
          'IMPORT_INVALID',
          'semester.startDate 无效',
        );
      }
      final weeks = _optionalInt(row, 'totalWeeks') ?? 20;
      if (weeks < 1 || weeks > 60) {
        throw const DeclarativeImportException(
          'IMPORT_INVALID',
          'semester.totalWeeks 越界',
        );
      }
      semesters.add(
        Semester(id: id, name: name, startDate: start, totalWeeks: weeks),
      );
    }
    final courses = <Course>[];
    // 课程 id 只由「学期 + 课程名」派生：sourceId 与课程号都不进 id。
    // 学校同一门课会被不同数据源各抓一次（新教务按课程号、实验教务按课程名），
    // 旧口径把 sourceId 与 code 也放进派生键，于是同一门课出现两条记录、
    // 时段分别挂在各自课程上，课表里看起来就是重复。
    final courseIdsByName = <String, String>{};
    for (final row in _rows(outputs, 'courses')) {
      final semesterId = _semesterIdOf(row, defaultSemesterId);
      final name = _required(row, 'name');
      final id =
          _optional(row, 'id') ??
          'plugin-course-${stableId([semesterId, name])}';
      courseIdsByName.putIfAbsent('$semesterId|$name', () => id);
      courses.add(
        Course(
          id: id,
          semesterId: semesterId,
          name: name,
          code: _optional(row, 'code'),
          teacher: _optional(row, 'teacher'),
          credit: _optionalDouble(row, 'credit'),
          hours: _optionalInt(row, 'hours'),
          courseType: _optional(row, 'courseType'),
          campus: _optional(row, 'campus'),
          remark: _optional(row, 'remark'),
          provenance: provenance,
        ),
      );
    }
    final sessions = <CourseSession>[];
    var skippedSessions = 0;
    var remappedSessions = 0;
    var orphanSessions = 0;
    final bundleCourseIds = courses.map((c) => c.id).toSet();
    for (final row in _rows(outputs, 'sessions')) {
      final semesterId = _semesterIdOf(row, defaultSemesterId);
      final courseName = _optional(row, 'courseName') ?? '';
      var courseId = _optional(row, 'courseId') ?? '';
      // 跨源对齐：插件给的 courseId 不在本次课程列表里（例如实验教务用
      // 「学期|课程名」自带 id），按同学期同名课程改名到派生 id，避免同一门课
      // 因 id 不同被拆成两条。
      if (courseName.isNotEmpty &&
          !courseIdsByName.containsValue(courseId)) {
        final mapped = courseIdsByName['$semesterId|$courseName'];
        if (mapped != null && mapped != courseId) {
          courseId = mapped;
          remappedSessions++;
        }
      }
      final weekday = _optionalInt(row, 'weekday') ?? 0;
      final startSlot = _optionalInt(row, 'startSlot') ?? 0;
      final endSlot = _optionalInt(row, 'endSlot') ?? 0;
      // 单行时间解析失败不再让整次同步失败：跳过并计数，结果里给出可读提示。
      if (courseId.isEmpty ||
          weekday < 1 ||
          weekday > 7 ||
          startSlot < 1 ||
          endSlot < startSlot ||
          endSlot > 24) {
        skippedSessions++;
        continue;
      }
      // 孤儿时段：引用的 courseId 不在本次课程列表里，且没有课程名可用来
      // 对齐（例如课表里实验课行的课程名列为空）。继续写会生成一条挂在
      // 不存在课程上的时段，界面上显示为「未命名课程」——宁可跳过并计数。
      if (!bundleCourseIds.contains(courseId)) {
        orphanSessions++;
        continue;
      }
      final weeks = _weeks(row['weeks']);
      final id =
          _optional(row, 'id') ??
          // 学期必须进派生 id：教务课程号跨学期重复，同样的星期/节次/周次
          // 在两个学期是两条不同的时段记录。
          'plugin-session-${stableId([sourceId, semesterId, courseId, '$weekday', '$startSlot', '$endSlot', weeks.join(',')])}';
      sessions.add(
        CourseSession(
          id: id,
          courseId: courseId,
          semesterId: semesterId,
          weekday: weekday,
          startSlot: startSlot,
          endSlot: endSlot,
          weeks: weeks,
          location: _optional(row, 'location'),
          teacher: _optional(row, 'teacher'),
          topic: _optional(row, 'topic'),
          provenance: provenance,
        ),
      );
    }
    if (skippedSessions > 0) {
      notices.add('已跳过 $skippedSessions 条时间信息无效的时段');
    }
    if (orphanSessions > 0) {
      notices.add('已跳过 $orphanSessions 条找不到对应课程的时段');
    }
    if (remappedSessions > 0) {
      notices.add('已把 $remappedSessions 条时段对齐到同学期同名课程');
    }
    final grades = <GradeRecord>[];
    for (final row in _rows(outputs, 'grades')) {
      final semesterId = _semesterIdOf(row, defaultSemesterId);
      final courseName = _required(row, 'courseName');
      final id =
          _optional(row, 'id') ??
          'plugin-grade-${stableId([sourceId, semesterId, courseName, _optional(row, 'courseCode') ?? ''])}';
      grades.add(
        GradeRecord(
          id: id,
          semesterId: semesterId,
          courseName: courseName,
          courseCode: _optional(row, 'courseCode'),
          credit: _optionalDouble(row, 'credit'),
          score: _optionalDouble(row, 'score'),
          scoreText: _optional(row, 'scoreText'),
          gradePoint: _optionalDouble(row, 'gradePoint'),
          courseType: _optional(row, 'courseType'),
          nature: _optional(row, 'nature'),
          examType: _optional(row, 'examType'),
          remark: _optional(row, 'remark'),
          provenance: provenance,
        ),
      );
    }
    final exams = <ExamRecord>[];
    for (final row in _rows(outputs, 'exams')) {
      final semesterId = _semesterIdOf(row, defaultSemesterId);
      final courseName = _required(row, 'courseName');
      final rawDate = _optional(row, 'examDate');
      final date = rawDate == null ? null : DateTime.tryParse(rawDate);
      if (rawDate != null && date == null) {
        throw const DeclarativeImportException(
          'IMPORT_INVALID',
          'exam.examDate 无效',
        );
      }
      final id =
          _optional(row, 'id') ??
          'plugin-exam-${stableId([sourceId, semesterId, courseName, rawDate ?? '', _optional(row, 'startTime') ?? ''])}';
      exams.add(
        ExamRecord(
          id: id,
          semesterId: semesterId,
          courseName: courseName,
          examDate: date,
          startTime: _optional(row, 'startTime'),
          endTime: _optional(row, 'endTime'),
          location: _optional(row, 'location'),
          seatNo: _optional(row, 'seatNo'),
          examType: _optional(row, 'examType'),
          examBatch: _optional(row, 'examBatch'),
          remark: _optional(row, 'remark'),
          provenance: provenance,
        ),
      );
    }
    final planCourses = <PlanCourse>[];
    for (final row in _rows(outputs, 'planCourses')) {
      planCourses.add(
        PlanCourse(
          courseName: _required(row, 'courseName'),
          courseCode: _optional(row, 'courseCode'),
          credit: _optionalDouble(row, 'credit'),
          planCredit: _optionalDouble(row, 'planCredit'),
          courseType: _optional(row, 'courseType'),
          category: _optional(row, 'category'),
          status: _optional(row, 'status'),
          score: _optionalDouble(row, 'score'),
          scoreText: _optional(row, 'scoreText'),
          semesterName: _planSemester(
            _optional(row, 'semesterName'),
            _optional(row, 'actualYear'),
            _optional(row, 'actualTerm'),
          ),
          suggestedSemester: _planSemester(
            _optional(row, 'suggestedSemester'),
            _optional(row, 'suggestedYear'),
            _optional(row, 'suggestedTerm'),
          ),
          inPlan: _optionalBool(row, 'inPlan') ?? true,
          sourceId: sourceId,
        ),
      );
    }

    final planRequirements = <PlanRequirement>[];
    for (final row in _rows(outputs, 'planRequirements')) {
      final id = _required(row, 'id');
      planRequirements.add(
        PlanRequirement(
          id: id,
          name: _optional(row, 'name') ?? id,
          requiredCredit: _optionalDouble(row, 'requiredCredit'),
          earnedCredit: _optionalDouble(row, 'earnedCredit'),
          passed: _optionalBool(row, 'passed') ?? false,
          sourceId: sourceId,
        ),
      );
    }
    StudentProfile? profile;
    final rawProfile = outputs['profile'];
    if (rawProfile != null) {
      if (rawProfile is! Map) {
        throw const DeclarativeImportException(
          'IMPORT_INVALID',
          'profile 须为对象',
        );
      }
      final row = rawProfile.map(
        (key, value) => MapEntry(key.toString(), value),
      );
      final parsed = StudentProfile(
        studentNo: _optional(row, 'studentNo'),
        name: _optional(row, 'name'),
        college: _optional(row, 'college'),
        major: _optional(row, 'major'),
        className: _optional(row, 'className'),
        grade: _optional(row, 'grade'),
        education: _optional(row, 'education'),
        enrollmentDate: _optionalDate(row, 'enrollmentDate'),
        updatedAt: _optionalDate(row, 'updatedAt') ?? at,
        sourceId: sourceId,
      );
      if (!parsed.isEmpty) profile = parsed;
    }
    final bundle = FetchBundle(
      semesters: semesters,
      courses: courses,
      sessions: sessions,
      grades: grades,
      exams: exams,
      planCourses: planCourses,
      planRequirements: planRequirements,
      profile: profile,
      pdfPlanIssue: planIssue,
      confirmedEmpty: confirmedEmpty,
      warnings: notices,
    );
    if (semesters.isEmpty &&
        courses.isEmpty &&
        sessions.isEmpty &&
        grades.isEmpty &&
        exams.isEmpty &&
        planCourses.isEmpty &&
        planRequirements.isEmpty &&
        profile == null) {
      // 合法空（confirmedEmpty）与部分失败（warnings/planIssue）都不是整源失败：
      // 只有「什么都没抓到、也没给出任何说明」才按 IMPORT_EMPTY 拒绝。
      if (!confirmedEmpty && notices.isEmpty) {
        throw const DeclarativeImportException(
          'IMPORT_EMPTY',
          '抓取结果没有可写回的标准化记录',
        );
      }
    }
    return bundle;
  }

  /// 行所属学期：显式 `semesterId` 优先，其次用宿主下发的缺省学期。
  ///
  /// 两者都没有时仍然报错，而不是静默写进某个学期——静默兜底会让
  /// 插件里漏了学期参数的课表数据落错档，事后无法判断归属。
  static String _semesterIdOf(Map<String, Object?> row, String? fallback) {
    final explicit = _optional(row, 'semesterId');
    if (explicit != null) return explicit;
    final trimmed = fallback?.trim() ?? '';
    if (trimmed.isNotEmpty) return trimmed;
    throw const DeclarativeImportException(
      'IMPORT_INVALID',
      '缺少必填字段 semesterId',
    );
  }

  static List<Map<String, Object?>> _rows(
    Map<String, Object?> outputs,
    String key,
  ) {
    final raw = outputs[key];
    if (raw == null) return const [];
    if (raw is! List || raw.length > maxRows) {
      throw DeclarativeImportException(
        'IMPORT_INVALID',
        '$key 须为不超过 $maxRows 项的数组',
      );
    }
    final out = <Map<String, Object?>>[];
    for (final item in raw) {
      if (item is! Map) {
        throw DeclarativeImportException('IMPORT_INVALID', '$key 每项须为对象');
      }
      out.add(item.map((k, v) => MapEntry(k.toString(), v)));
    }
    return out;
  }

  static String? _optional(Map<String, Object?> row, String key) {
    final value = row[key];
    if (value == null) return null;
    if (value is! String) {
      throw DeclarativeImportException('IMPORT_INVALID', '$key 须为文本');
    }
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.length > 512) {
      throw DeclarativeImportException('IMPORT_INVALID', '$key 过长');
    }
    return trimmed;
  }

  static String _required(Map<String, Object?> row, String key) =>
      _optional(row, key) ??
      (throw DeclarativeImportException('IMPORT_INVALID', '缺少必填字段 $key'));

  static int? _optionalInt(Map<String, Object?> row, String key) {
    final value = row[key];
    if (value == null) return null;
    if (value is int) return value;
    if (value is num && value == value.roundToDouble()) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    throw DeclarativeImportException('IMPORT_INVALID', '$key 须为整数');
  }


  static double? _optionalDouble(Map<String, Object?> row, String key) {
    final value = row[key];
    if (value == null) return null;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.trim());
    throw DeclarativeImportException('IMPORT_INVALID', '$key 须为数字');
  }

  static bool? _optionalBool(Map<String, Object?> row, String key) {
    final value = row[key];
    if (value == null) return null;
    if (value is bool) return value;
    if (value is String) {
      final text = value.trim().toLowerCase();
      if (text == 'true' || text == '1') return true;
      if (text == 'false' || text == '0') return false;
    }
    throw DeclarativeImportException('IMPORT_INVALID', '$key 须为布尔值');
  }

  static DateTime? _optionalDate(Map<String, Object?> row, String key) {
    final value = row[key];
    if (value == null) return null;
    if (value is! String) {
      throw DeclarativeImportException('IMPORT_INVALID', '$key 须为日期文本');
    }
    final text = value.trim();
    if (text.isEmpty) return null;
    final date = DateTime.tryParse(text);
    if (date == null) {
      throw DeclarativeImportException('IMPORT_INVALID', '$key 日期无效');
    }
    return date;
  }

  static Set<int> _weeks(Object? raw) {
    if (raw == null) return const {};
    if (raw is List) {
      final out = <int>{};
      for (final item in raw) {
        final v = item is int
            ? item
            : (item is num && item == item.roundToDouble()
                  ? item.toInt()
                  : int.tryParse('$item'));
        if (v == null || v < 1 || v > 60) {
          throw const DeclarativeImportException('IMPORT_INVALID', 'weeks 项越界');
        }
        out.add(v);
      }
      return out;
    }
    if (raw is String) {
      final out = <int>{};
      for (final part in raw.split(',')) {
        final seg = part.trim();
        if (seg.isEmpty) continue;
        final m = RegExp(r'^(\d{1,2})(?:-(\d{1,2}))?$').firstMatch(seg);
        if (m == null) {
          throw const DeclarativeImportException(
            'IMPORT_INVALID',
            'weeks 格式无效',
          );
        }
        final a = int.parse(m.group(1)!);
        final b = int.parse(m.group(2) ?? m.group(1)!);
        if (a < 1 || b < a || b > 60) {
          throw const DeclarativeImportException(
            'IMPORT_INVALID',
            'weeks 范围无效',
          );
        }
        for (var w = a; w <= b; w++) {
          out.add(w);
        }
      }
      return out;
    }
    throw const DeclarativeImportException('IMPORT_INVALID', 'weeks 须为数组或范围文本');
  }
}
