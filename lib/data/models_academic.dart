part of 'models.dart';

// ─────────────────────────────────────────────────────────────
// 成绩
// ─────────────────────────────────────────────────────────────

/// 一条成绩记录。
class GradeRecord {
  const GradeRecord({
    required this.id,
    required this.semesterId,
    required this.courseName,
    this.courseCode,
    this.credit,
    this.score,
    this.scoreText,
    this.gradePoint,
    this.courseType,
    this.nature,
    this.examType,
    this.remark,
    this.provenance,
  });

  final String id;
  final String semesterId;
  final String courseName;
  final String? courseCode;

  /// 学分。
  final double? credit;

  /// 百分制分数。非数字成绩（优秀/合格/通过）为 null。
  final double? score;

  /// 原始成绩文本，例如 "优秀"、"85"、"通过"。
  final String? scoreText;

  /// 绩点。
  final double? gradePoint;

  /// 课程性质：必修/选修。
  final String? courseType;

  /// 修读性质：正常修读/重修/补考。
  final String? nature;

  /// 考试性质：考试/考查。
  final String? examType;

  final String? remark;
  final Provenance? provenance;

  // 「学位课」判断已移出本类。
  //
  // 原来这里有个 `isDegreeCourse` getter，按「必修 + 备注不含公共」推断。
  // 但 `remark` 实际上几乎总是空，条件退化成「是必修就算学位课」——
  // 标出来的「学位」标签比真实名单多得多。
  //
  // 教务系统本身没有学位课字段，官方名单只存在于各学院培养方案里。
  // 所以判断改成由 DegreeCourseCatalog 查询教务 PDF 记录（见
  // lib/school/degree_courses.dart），没有数据就不标。

  /// 是否通过。
  bool get passed {
    if (score != null) return score! >= 60;
    final t = scoreText ?? '';
    if (t.contains('不及格') || t.contains('未通过') || t.contains('不合格')) {
      return false;
    }
    if (t.contains('及格') || t.contains('通过') || t.contains('合格')) return true;
    const excellent = ['优秀', '良好', '中等', 'A', 'B', 'C'];
    return excellent.any(t.contains);
  }

  /// 有效绩点。
  ///
  /// 有教务给的原生 `gradePoint` 就直接用（那是权威值）；没有才按
  /// 学校官方公式换算：
  ///
  /// ```
  /// 课程绩点 = (课程成绩 - 60) / 10 + 1    课程成绩 ≥ 60
  ///           0                          课程成绩 < 60
  /// ```
  ///
  /// 下面写的 `分数/10 - 5` 和它代数等价：
  ///   (s - 60)/10 + 1 = (s - 50)/10 = s/10 - 5
  /// 保留这个更短的写法，是为了和 `clamp(0, 5)`（五分制上限）挨在一起
  /// 读起来直观。
  ///
  /// 等价性不是推理出来的结论，是钉死的：`test/gpa_formula_test.dart`
  /// 用官方公式手算 0~100 每 0.5 分一个点逐点比对，改换算逻辑会立刻红。
  double get effectiveGradePoint {
    if (gradePoint != null) return gradePoint!;
    final s = score;
    if (s == null) return 0;
    if (s < 60) return 0;
    // 五分制。100 分 → 5.0，60 分 → 1.0。
    return ((s / 10) - 5).clamp(0, 5).toDouble();
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'semesterId': semesterId,
    'courseName': courseName,
    'courseCode': courseCode,
    'credit': credit,
    'score': score,
    'scoreText': scoreText,
    'gradePoint': gradePoint,
    'courseType': courseType,
    'nature': nature,
    'examType': examType,
    'remark': remark,
    if (provenance != null) 'provenance': provenance!.toJson(),
  };

  factory GradeRecord.fromJson(Map<String, dynamic> json) => GradeRecord(
    id: json['id'] as String,
    semesterId: json['semesterId'] as String? ?? '',
    courseName: json['courseName'] as String? ?? '',
    courseCode: json['courseCode'] as String?,
    credit: (json['credit'] as num?)?.toDouble(),
    score: (json['score'] as num?)?.toDouble(),
    scoreText: json['scoreText'] as String?,
    gradePoint: (json['gradePoint'] as num?)?.toDouble(),
    courseType: json['courseType'] as String?,
    nature: json['nature'] as String?,
    examType: json['examType'] as String?,
    remark: json['remark'] as String?,
    provenance: json['provenance'] == null
        ? null
        : Provenance.fromJson(
            (json['provenance'] as Map).cast<String, dynamic>(),
          ),
  );
}

// ─────────────────────────────────────────────────────────────
// 考试
// ─────────────────────────────────────────────────────────────

enum ExamPhase { ongoing, upcoming, pending, finished }

/// 一场考试安排。
class ExamRecord {
  const ExamRecord({
    required this.id,
    required this.semesterId,
    required this.courseName,
    this.examDate,
    this.startTime,
    this.endTime,
    this.location,
    this.seatNo,
    this.examType,
    this.examBatch,
    this.remark,
    this.provenance,
    this.isCustom = false,
  });

  final String id;
  final String semesterId;
  final String courseName;

  /// 是否用户手动添加（教务系统里没有的小考试）。
  ///
  /// 自定义考试不会被同步覆盖——`Repository.merge` 清理旧考试时
  /// 会跳过这类记录。
  final bool isCustom;

  /// 考试日期（本地 0 点）。
  final DateTime? examDate;

  /// HH:mm。
  final String? startTime;
  final String? endTime;

  final String? location;
  final String? seatNo;

  /// 考试/考查。
  final String? examType;

  /// 场次，例如 "第一场"。
  final String? examBatch;

  final String? remark;
  final Provenance? provenance;

  DateTime? _time(String? value) {
    final d = examDate;
    final match = RegExp(
      r'^(\d{1,2}):(\d{2})(?::\d{2})?$',
    ).firstMatch(value?.trim() ?? '');
    if (d == null || match == null) return null;
    final h = int.parse(match[1]!), m = int.parse(match[2]!);
    if (h > 23 || m > 59) {
      return null;
    }
    return DateTime(d.year, d.month, d.day, h, m);
  }

  DateTime? get startsAt => _time(startTime);
  DateTime? get endsAt => _time(endTime);

  ExamPhase phaseAt(DateTime now) {
    final date = examDate;
    if (date == null) return ExamPhase.pending;
    if (date.isBefore(DateTime(now.year, now.month, now.day))) {
      return ExamPhase.finished;
    }
    final start = startsAt;
    if (start == null) return ExamPhase.pending;
    if (now.isBefore(start)) return ExamPhase.upcoming;
    final end = endsAt;
    // 缺少有效结束时刻时，只能确定已经开始。
    if (end == null || !end.isAfter(start)) return ExamPhase.pending;
    return now.isBefore(end) ? ExamPhase.ongoing : ExamPhase.finished;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'semesterId': semesterId,
    'courseName': courseName,
    'examDate': examDate?.toIso8601String(),
    'startTime': startTime,
    'endTime': endTime,
    'location': location,
    'seatNo': seatNo,
    'examType': examType,
    'examBatch': examBatch,
    'remark': remark,
    'isCustom': isCustom,
    if (provenance != null) 'provenance': provenance!.toJson(),
  };

  factory ExamRecord.fromJson(Map<String, dynamic> json) => ExamRecord(
    id: json['id'] as String,
    semesterId: json['semesterId'] as String? ?? '',
    courseName: json['courseName'] as String? ?? '',
    examDate: DateTime.tryParse(json['examDate'] as String? ?? ''),
    startTime: json['startTime'] as String?,
    endTime: json['endTime'] as String?,
    location: json['location'] as String?,
    seatNo: json['seatNo'] as String?,
    examType: json['examType'] as String?,
    examBatch: json['examBatch'] as String?,
    remark: json['remark'] as String?,
    provenance: json['provenance'] == null
        ? null
        : Provenance.fromJson(
            (json['provenance'] as Map).cast<String, dynamic>(),
          ),
    isCustom: json['isCustom'] as bool? ?? false,
  );
}
