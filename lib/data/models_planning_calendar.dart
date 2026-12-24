part of 'models.dart';

// ─────────────────────────────────────────────────────────────
// 学籍
// ─────────────────────────────────────────────────────────────

/// 学生基本信息。
class StudentProfile {
  const StudentProfile({
    this.studentNo,
    this.name,
    this.college,
    this.major,
    this.className,
    this.grade,
    this.education,
    this.enrollmentDate,
    this.updatedAt,
    this.sourceId,
  });

  final String? studentNo;
  final String? name;
  final String? college;
  final String? major;
  final String? className;
  final String? grade;
  final String? education;
  final DateTime? enrollmentDate;
  final DateTime? updatedAt;
  final String? sourceId;

  bool get isEmpty =>
      (studentNo == null || studentNo!.trim().isEmpty) &&
      (name == null || name!.trim().isEmpty) &&
      (college == null || college!.trim().isEmpty) &&
      (major == null || major!.trim().isEmpty) &&
      (className == null || className!.trim().isEmpty) &&
      (grade == null || grade!.trim().isEmpty) &&
      (education == null || education!.trim().isEmpty) &&
      enrollmentDate == null;

  StudentProfile withSourceId(String? sourceId) => StudentProfile(
    studentNo: studentNo,
    name: name,
    college: college,
    major: major,
    className: className,
    grade: grade,
    education: education,
    enrollmentDate: enrollmentDate,
    updatedAt: updatedAt,
    sourceId: sourceId,
  );

  StudentProfile merge(StudentProfile other) => StudentProfile(
    studentNo: other.studentNo?.isNotEmpty == true
        ? other.studentNo
        : studentNo,
    name: other.name?.isNotEmpty == true ? other.name : name,
    college: other.college?.isNotEmpty == true ? other.college : college,
    major: other.major?.isNotEmpty == true ? other.major : major,
    className: other.className?.isNotEmpty == true
        ? other.className
        : className,
    grade: other.grade?.isNotEmpty == true ? other.grade : grade,
    education: other.education?.isNotEmpty == true
        ? other.education
        : education,
    enrollmentDate: other.enrollmentDate ?? enrollmentDate,
    updatedAt: other.updatedAt ?? updatedAt,
    sourceId: other.sourceId ?? sourceId,
  );

  Map<String, dynamic> toJson() => {
    'studentNo': studentNo,
    'name': name,
    'college': college,
    'major': major,
    'className': className,
    'grade': grade,
    'education': education,
    'enrollmentDate': enrollmentDate?.toIso8601String(),
    'updatedAt': updatedAt?.toIso8601String(),
    'sourceId': sourceId,
  };

  factory StudentProfile.fromJson(Map<String, dynamic> json) => StudentProfile(
    studentNo: json['studentNo'] as String?,
    name: json['name'] as String?,
    college: json['college'] as String?,
    major: json['major'] as String?,
    className: json['className'] as String?,
    grade: json['grade'] as String?,
    education: json['education'] as String?,
    enrollmentDate: DateTime.tryParse(json['enrollmentDate'] as String? ?? ''),
    updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? ''),
    sourceId: json['sourceId'] as String?,
  );
}

// ─────────────────────────────────────────────────────────────
// 工具
// ─────────────────────────────────────────────────────────────

/// 稳定 ID：由若干字段拼出的确定性散列，保证同一实体多次抓取得到同一 id。
String stableId(List<String> parts) {
  var h = 0x811c9dc5;
  final input = parts.join('\u0001');
  for (final unit in utf8.encode(input)) {
    h ^= unit;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h.toRadixString(16).padLeft(8, '0');
}

/// 安全解析 double（教务系统常返回空串、"——"、"-"）。
double? parseDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  final t = value.toString().trim();
  if (t.isEmpty) return null;
  final m = RegExp(r'-?\d+(\.\d+)?').firstMatch(t);
  if (m == null) return null;
  return double.tryParse(m.group(0)!);
}

/// 安全解析 int。
int? parseInt(dynamic value) {
  final d = parseDouble(value);
  if (d == null) return null;
  return d.round();
}

/// 培养方案里的一门课程（可能已修，也可能未修）。
///
/// 数据来自教务系统的「学业情况」页（gnmkdm=N105515），
/// 接口 `/xsxy/xsxyqk_cxJxzxjhxfyqKcxx.html` 按「学分要求节点」返回。
///
/// 字段对应：
///   KCMC    课程名称
///   KCH     课程号
///   XF      学分
///   JHXF    计划学分（与 XF 相同，教务系统这两列是同一个值）
///   KCXZMC  课程性质（必修 / 选修 / 限选 / 任选）
///   KCLBMC  课程类别（通识必修 / 专业必修 / 实验课 …）
///   XDZT    修读状态：1=未修 3=未修 4=已修完（4 一定带成绩）
///   CJ      成绩
///   XNMC / XQMMC  修读学年 / 学期
///   SFJHKC  是否计划内课程
class PlanCourse {
  const PlanCourse({
    required this.courseName,
    this.courseCode,
    this.credit,
    this.planCredit,
    this.courseType,
    this.category,
    this.status,
    this.score,
    this.scoreText,
    this.semesterName,
    this.suggestedSemester,
    this.inPlan = true,
    this.sourceId,
  });

  final String courseName;
  final String? courseCode;

  /// 学分。
  final double? credit;

  /// 计划学分（教务系统里与 credit 相同）。
  final double? planCredit;

  /// 课程性质：必修 / 选修 / 限选 / 任选。
  final String? courseType;

  /// 课程类别：通识必修 / 专业必修 / 实验课 …
  final String? category;

  /// 修读状态：1/3 = 未修，4 = 已修完。
  final String? status;

  final double? score;
  final String? scoreText;

  /// 实际修读学期，形如 "2025-2026-1"。未修课程为 null。
  final String? semesterName;

  /// **建议**修读学期，形如 "2026-2027-1"。
  ///
  /// 来自教务系统的 `JYXDXNMC` + `JYXDXQMC`。培养方案给每门课排了
  /// 建议修读时间，未修的课也能按这个分学期——之前只抓了实际修读
  /// 学期（XNMC/XQMMC），所以未修课程全挤在「未安排」里。
  final String? suggestedSemester;

  /// 是否属于培养方案内的计划课程。
  final bool inPlan;

  /// 写入该快照的来源（宿主下发的 sourceId）；旧库条目为 null。
  final String? sourceId;

  /// 是否已修完。
  bool get completed => status == '4';

  PlanCourse withSourceId(String? sourceId) => PlanCourse(
    courseName: courseName,
    courseCode: courseCode,
    credit: credit,
    planCredit: planCredit,
    courseType: courseType,
    category: category,
    status: status,
    score: score,
    scoreText: scoreText,
    semesterName: semesterName,
    suggestedSemester: suggestedSemester,
    inPlan: inPlan,
    sourceId: sourceId,
  );

  Map<String, dynamic> toJson() => {
    'courseName': courseName,
    if (courseCode != null) 'courseCode': courseCode,
    if (credit != null) 'credit': credit,
    if (planCredit != null) 'planCredit': planCredit,
    if (courseType != null) 'courseType': courseType,
    if (category != null) 'category': category,
    if (status != null) 'status': status,
    if (score != null) 'score': score,
    if (scoreText != null) 'scoreText': scoreText,
    if (semesterName != null) 'semesterName': semesterName,
    if (suggestedSemester != null) 'suggestedSemester': suggestedSemester,
    'inPlan': inPlan,
    if (sourceId != null) 'sourceId': sourceId,
  };

  factory PlanCourse.fromJson(Map<String, dynamic> j) => PlanCourse(
    courseName: j['courseName'] as String? ?? '',
    courseCode: j['courseCode'] as String?,
    credit: (j['credit'] as num?)?.toDouble(),
    planCredit: (j['planCredit'] as num?)?.toDouble(),
    courseType: j['courseType'] as String?,
    category: j['category'] as String?,
    status: j['status'] as String?,
    score: (j['score'] as num?)?.toDouble(),
    scoreText: j['scoreText'] as String?,
    semesterName: j['semesterName'] as String?,
    suggestedSemester: j['suggestedSemester'] as String?,
    inPlan: j['inPlan'] as bool? ?? true,
    sourceId: j['sourceId'] as String?,
  );
}

/// 一个学分要求节点（培养方案的分组）。
///
/// 教务系统把培养方案拆成树：根 → 学年 → 学分要求节点。
/// 每个节点下挂一批课程，带「要求学分」与「已修学分」。
class PlanRequirement {
  const PlanRequirement({
    required this.id,
    required this.name,
    this.requiredCredit,
    this.earnedCredit,
    this.passed = false,
    this.sourceId,
  });

  final String id;
  final String name;

  /// 要求学分。
  final double? requiredCredit;

  /// 已修学分。
  final double? earnedCredit;

  /// 是否已满足要求。
  final bool passed;

  /// 写入该快照的来源（宿主下发的 sourceId）；旧库条目为 null。
  final String? sourceId;

  PlanRequirement withSourceId(String? sourceId) => PlanRequirement(
    id: id,
    name: name,
    requiredCredit: requiredCredit,
    earnedCredit: earnedCredit,
    passed: passed,
    sourceId: sourceId,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (requiredCredit != null) 'requiredCredit': requiredCredit,
    if (earnedCredit != null) 'earnedCredit': earnedCredit,
    'passed': passed,
    if (sourceId != null) 'sourceId': sourceId,
  };

  factory PlanRequirement.fromJson(Map<String, dynamic> j) => PlanRequirement(
    id: j['id'] as String? ?? '',
    name: j['name'] as String? ?? '',
    requiredCredit: (j['requiredCredit'] as num?)?.toDouble(),
    earnedCredit: (j['earnedCredit'] as num?)?.toDouble(),
    passed: j['passed'] as bool? ?? false,
    sourceId: j['sourceId'] as String?,
  );
}

/// 用户自建的日历事件。
///
/// 和教务数据分开存：这是用户自己加的（AI 语音建的、手动建的），
/// 同步教务不会覆盖它。
class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.title,
    required this.startAt,
    required this.endAt,
    this.location,
    this.remindBeforeMinutes,
    this.note,
    this.relatedExamId,
    this.relatedExamAt,
    this.completed = false,
  });

  final String id;
  final String title;
  final DateTime startAt;
  final DateTime endAt;

  /// 提前多少分钟提醒。null 表示不提醒。
  ///
  /// 0 是合法值（「到点提醒」），所以不能用 0 表示关闭。
  final int? remindBeforeMinutes;

  /// 地点，如「东八」「图书馆」。
  ///
  /// 和 [note] 分开：地点是结构化信息，日历页、课表事件块、.ics 导出
  /// 都要单独取用；混进备注里就只能当一段文本显示。
  final String? location;

  final String? note;
  final String? relatedExamId;

  /// 创建考试复习任务时的考试日期，用于发现教务改期。
  final DateTime? relatedExamAt;
  final bool completed;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'startAt': startAt.toIso8601String(),
    'endAt': endAt.toIso8601String(),
    if (location != null) 'location': location,
    if (remindBeforeMinutes != null) 'remindBeforeMinutes': remindBeforeMinutes,
    if (note != null) 'note': note,
    if (relatedExamId != null) 'relatedExamId': relatedExamId,
    if (relatedExamAt != null)
      'relatedExamAt': relatedExamAt!.toIso8601String(),
    if (completed) 'completed': completed,
  };

  factory CalendarEvent.fromJson(Map<String, dynamic> j) => CalendarEvent(
    id: j['id'] as String? ?? '',
    title: j['title'] as String? ?? '',
    startAt: DateTime.tryParse(j['startAt'] as String? ?? '') ?? DateTime.now(),
    endAt: DateTime.tryParse(j['endAt'] as String? ?? '') ?? DateTime.now(),
    location: j['location'] as String?,
    remindBeforeMinutes: (j['remindBeforeMinutes'] as num?)?.toInt(),
    note: j['note'] as String?,
    relatedExamId: j['relatedExamId'] as String?,
    relatedExamAt: DateTime.tryParse(j['relatedExamAt'] as String? ?? ''),
    completed: j['completed'] as bool? ?? false,
  );
}
