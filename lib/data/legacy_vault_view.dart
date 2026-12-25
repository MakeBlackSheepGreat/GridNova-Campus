/// 旧版保险库字段的只读兼容投影。
///
/// v5.1.1 及更早版本把培养方案 PDF 解析结果、旧数据源配置与旧认证状态
/// 直接写在保险库里（`pdfPlan`/`sources`/`campus`）。拆分插件后这些字段
/// 仍原样保存在保险库中，本类只做中性归一化读取，供声明式插件按自己的
/// 校本规则展示或决定是否采用。
///
/// 约束：
/// - 只读。不写入保险库、插件状态或插件会话，避免宿主替插件编造数据。
/// - 不输出 Cookie、原始手机号、学号与姓名；旧会话无法恢复，见 [notes]。
/// - 不推断修读状态或学期学年，未知字段只计入 [LegacyPlanView.unparsed]。
library;

import 'models.dart';
import 'vault.dart';

/// 旧版培养方案课程（`DegreeCourse` 等价物）的中性投影。
class LegacyPlanCourseView {
  const LegacyPlanCourseView({
    required this.name,
    this.code,
    this.credit,
    this.semester,
    this.hours,
    this.isDegree,
  });

  final String name;
  final String? code;
  final double? credit;

  /// 旧版方案里的「第 N 学期」序号，原样保留，不换算成学年。
  final int? semester;
  final int? hours;
  final bool? isDegree;

  Map<String, Object?> toJson() => {
    'name': name,
    if (code != null) 'code': code,
    if (credit != null) 'credit': credit,
    if (semester != null) 'semester': semester,
    if (hours != null) 'hours': hours,
    if (isDegree != null) 'isDegree': isDegree,
  };
}

/// 旧版培养方案（`DegreeCoursePlan` 等价物）的只读视图。
class LegacyPlanView {
  const LegacyPlanView({
    required this.courses,
    required this.sourceKey,
    required this.unparsed,
    required this.duplicates,
    required this.gradeMatchedCount,
    required this.gradeMatchedCredit,
    required this.adopted,
    this.major,
    this.college,
    this.version,
    this.totalCredits,
    this.fetchedAt,
    this.issue,
  });

  final List<LegacyPlanCourseView> courses;

  /// 实际读取的键：`allCourses`、`courses` 或 `degreeCourses`。
  final String sourceKey;

  /// 无课程名等无法投影的行数。
  final int unparsed;

  /// 完全重复（课程号 + 学期 + 名称）而被合并的行数。
  final int duplicates;

  /// 与当前成绩按课程号或去空白名称匹配上的门数。
  final int gradeMatchedCount;

  /// 匹配上的成绩学分合计，供插件展示旧方案完成进度。
  final double gradeMatchedCredit;

  /// 保险库中是否已有插件写入的 `planCourses`。
  final bool adopted;

  final String? major;
  final String? college;
  final String? version;
  final double? totalCredits;
  final DateTime? fetchedAt;
  final String? issue;

  bool get isEmpty => courses.isEmpty;

  Map<String, Object?> toJson() => {
    'sourceKey': sourceKey,
    'courseCount': courses.length,
    'unparsedCount': unparsed,
    'duplicateCount': duplicates,
    'gradeMatchedCount': gradeMatchedCount,
    'gradeMatchedCredit': gradeMatchedCredit,
    'adopted': adopted,
    if (major != null) 'major': major,
    if (college != null) 'college': college,
    if (version != null) 'version': version,
    if (totalCredits != null) 'totalCredits': totalCredits,
    if (fetchedAt != null) 'fetchedAt': fetchedAt!.toIso8601String(),
    if (issue != null) 'issue': issue,
    'courses': [for (final course in courses) course.toJson()],
  };
}

/// 旧版数据源配置的只读投影；不含任何会话凭据。
class LegacySourceView {
  const LegacySourceView({
    required this.id,
    required this.kind,
    required this.label,
    required this.baseUrl,
    required this.enabled,
    required this.status,
    this.lastSyncAt,
    this.hasError = false,
  });

  final String id;
  final String kind;
  final String label;
  final String baseUrl;
  final bool enabled;
  final String status;
  final DateTime? lastSyncAt;
  final bool hasError;

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind,
    'label': label,
    'baseUrl': baseUrl,
    'enabled': enabled,
    'status': status,
    if (lastSyncAt != null) 'lastSyncAt': lastSyncAt!.toIso8601String(),
    'hasError': hasError,
  };
}

/// 旧版统一认证状态的脱敏投影。
class LegacyCampusView {
  const LegacyCampusView({
    required this.cookieCount,
    required this.hasStudentNo,
    required this.hasDisplayName,
    required this.smsAvailable,
    required this.rememberedServiceCount,
    this.phoneMasked,
    this.lastAuthAt,
  });

  final int cookieCount;
  final bool hasStudentNo;
  final bool hasDisplayName;
  final bool smsAvailable;
  final int rememberedServiceCount;
  final String? phoneMasked;
  final DateTime? lastAuthAt;

  bool get hasSession => cookieCount > 0;

  Map<String, Object?> toJson() => {
    'hasSession': hasSession,
    'cookieCount': cookieCount,
    'hasPhone': phoneMasked != null,
    if (phoneMasked != null) 'phoneMasked': phoneMasked,
    if (lastAuthAt != null) 'lastAuthAt': lastAuthAt!.toIso8601String(),
    'smsAvailable': smsAvailable,
    'rememberedServiceCount': rememberedServiceCount,
    'hasStudentNo': hasStudentNo,
    'hasDisplayName': hasDisplayName,
  };
}

/// 旧版保险库字段的只读视图。
class LegacyVaultView {
  const LegacyVaultView({
    this.plan,
    this.sources = const <LegacySourceView>[],
    this.campus,
    this.notes = const <String>[],
  });

  /// 机器可读说明码，由插件决定展示文案。
  static const String noteSessionNotRestorable =
      'legacy.session.not_restorable';
  static const String notePlanNotAdopted = 'legacy.plan.not_adopted';

  final LegacyPlanView? plan;
  final List<LegacySourceView> sources;
  final LegacyCampusView? campus;
  final List<String> notes;

  bool get isEmpty => plan == null && sources.isEmpty && campus == null;

  static LegacyVaultView fromDocument(VaultDocument? document) {
    if (document == null) return const LegacyVaultView();
    final plan = _plan(document);
    final sources = [for (final source in document.sources) _source(source)];
    final campus = _campus(document.campus);
    final notes = <String>[
      if (campus != null && campus.hasSession) noteSessionNotRestorable,
      if (plan != null && !plan.adopted) notePlanNotAdopted,
    ];
    return LegacyVaultView(
      plan: plan,
      sources: List.unmodifiable(sources),
      campus: campus,
      notes: List.unmodifiable(notes),
    );
  }

  Map<String, Object?> toJson() => {
    if (plan != null) 'plan': plan!.toJson(),
    if (sources.isNotEmpty)
      'sources': [for (final source in sources) source.toJson()],
    if (campus != null) 'campus': campus!.toJson(),
    if (notes.isNotEmpty) 'notes': notes,
  };

  static LegacyPlanView? _plan(VaultDocument document) {
    final raw = document.pdfPlan;
    if (raw == null) return null;
    final keyed = _planCourses(raw);
    if (keyed == null) return null;
    final courses = <LegacyPlanCourseView>[];
    final seen = <String>{};
    var unparsed = 0;
    var duplicates = 0;
    for (final item in keyed.courses) {
      final course = _planCourse(item);
      if (course == null) {
        unparsed++;
        continue;
      }
      final key = [
        course.code ?? '',
        course.semester?.toString() ?? '',
        course.name.replaceAll(RegExp(r'\s+'), ''),
      ].join('|');
      if (!seen.add(key)) {
        duplicates++;
        continue;
      }
      courses.add(course);
    }
    final matched = _matchGrades(courses, document.grades);
    return LegacyPlanView(
      courses: List.unmodifiable(courses),
      sourceKey: keyed.key,
      unparsed: unparsed,
      duplicates: duplicates,
      gradeMatchedCount: matched.count,
      gradeMatchedCredit: matched.credit,
      adopted: document.planCourses.isNotEmpty,
      major: _string(raw['major']),
      college: _string(raw['college']),
      version: _string(raw['version']),
      totalCredits: _double(raw['totalCredits']),
      fetchedAt: _date(raw['fetchedAt']),
      issue: _string(raw['issue']),
    );
  }

  /// 旧版写 `courses`，`DegreeCoursePlan.toJson` 写 `allCourses`，
  /// 更早的读取路径先看 `degreeCourses`。按信息量从大到小取第一个非空列表，
  /// 全部缺省时返回 null，不把空方案当成「有方案」。
  static ({String key, List<Map<String, dynamic>> courses})? _planCourses(
    Map<String, dynamic> raw,
  ) {
    for (final key in const ['allCourses', 'courses', 'degreeCourses']) {
      final value = raw[key];
      if (value is! List) continue;
      final rows = <Map<String, dynamic>>[];
      for (final item in value) {
        if (item is! Map) continue;
        rows.add(item.cast<String, dynamic>());
      }
      if (rows.isEmpty) continue;
      return (key: key, courses: rows);
    }
    return null;
  }

  static LegacyPlanCourseView? _planCourse(Map<String, dynamic> row) {
    final name = _string(
      row['name'] ?? row['courseName'] ?? row['kcmc'] ?? row['KCMC'],
    );
    if (name == null) return null;
    return LegacyPlanCourseView(
      name: name,
      code: _string(row['code'] ?? row['courseCode'] ?? row['kch']),
      credit: _double(row['credit'] ?? row['xf'] ?? row['XF']),
      semester: _int(row['semester'] ?? row['semesterNumber'] ?? row['xq']),
      hours: _int(row['hours'] ?? row['totalHours'] ?? row['zxs']),
      isDegree: _bool(
        row['isDegree'] ?? row['degree'] ?? row['isDegreeCourse'],
      ),
    );
  }

  /// 只按课程号或去空白名称匹配当前成绩，用于让插件展示旧方案的完成度。
  /// 不修改成绩、不写回方案。
  static ({int count, double credit}) _matchGrades(
    List<LegacyPlanCourseView> courses,
    List<GradeRecord> grades,
  ) {
    if (courses.isEmpty || grades.isEmpty) return (count: 0, credit: 0);
    final byCode = <String, GradeRecord>{};
    final byName = <String, GradeRecord>{};
    for (final grade in grades) {
      final code = grade.courseCode?.trim();
      if (code != null && code.isNotEmpty) {
        byCode.putIfAbsent(code, () => grade);
      }
      final name = _compact(grade.courseName);
      if (name.isNotEmpty) byName.putIfAbsent(name, () => grade);
    }
    var count = 0;
    var credit = 0.0;
    for (final course in courses) {
      final code = course.code?.trim();
      final matched =
          (code != null && code.isNotEmpty ? byCode[code] : null) ??
          byName[_compact(course.name)];
      if (matched == null) continue;
      count++;
      credit += matched.credit ?? course.credit ?? 0;
    }
    return (count: count, credit: credit);
  }

  static LegacySourceView _source(SourceAccount source) => LegacySourceView(
    id: source.id,
    kind: source.kind,
    label: source.label,
    baseUrl: source.baseUrl,
    enabled: source.enabled,
    status: source.status.name,
    lastSyncAt: source.lastSyncAt,
    hasError: (source.lastError ?? '').trim().isNotEmpty,
  );

  static LegacyCampusView? _campus(CampusAccount campus) {
    final hasAnything =
        campus.hasPhone ||
        campus.hasSession ||
        campus.lastAuthAt != null ||
        (campus.studentNo ?? '').trim().isNotEmpty ||
        (campus.displayName ?? '').trim().isNotEmpty ||
        campus.rememberedServices.isNotEmpty;
    if (!hasAnything) return null;
    return LegacyCampusView(
      cookieCount: campus.cookies.length,
      hasStudentNo: (campus.studentNo ?? '').trim().isNotEmpty,
      hasDisplayName: (campus.displayName ?? '').trim().isNotEmpty,
      smsAvailable: campus.smsAvailable,
      rememberedServiceCount: campus.rememberedServices.length,
      phoneMasked: campus.hasPhone ? _mask(campus.phone) : null,
      lastAuthAt: campus.lastAuthAt,
    );
  }

  static String? _string(Object? value) {
    if (value is! String) return null;
    final text = value.trim();
    return text.isEmpty ? null : text;
  }

  static double? _double(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.trim());
    return null;
  }

  static int? _int(Object? value) {
    if (value is int) return value;
    if (value is num) return value.round();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  static bool? _bool(Object? value) {
    if (value is bool) return value;
    if (value is String) {
      final text = value.trim().toLowerCase();
      if (text == 'true' || text == '1' || text == 'yes') return true;
      if (text == 'false' || text == '0' || text == 'no') return false;
    }
    return null;
  }

  static DateTime? _date(Object? value) =>
      value is String ? DateTime.tryParse(value.trim()) : null;

  static String _compact(String? value) =>
      (value ?? '').replaceAll(RegExp(r'\s+'), '');

  static String _mask(String raw) {
    final text = raw.trim();
    final digits = text.replaceAll(RegExp(r'[^0-9]'), '');
    if (RegExp(r'^\+?[0-9]{7,20}$').hasMatch(text) && digits.length >= 7) {
      return '${digits.substring(0, 3)}****'
          '${digits.substring(digits.length - 4)}';
    }
    if (text.length <= 2) return '***';
    return '${text.substring(0, 1)}***${text.substring(text.length - 1)}';
  }
}
