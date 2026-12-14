/// 教务系统 PDF 中的课程。仅使用文档中明确标记的学位课。
library;

import '../data/models.dart';

/// 一条学位课记录。
class DegreeCourse {
  const DegreeCourse({
    this.code,
    required this.name,
    this.credit,
    this.semester,
    this.hours,
    this.isDegree,
  });

  /// 课程代码。教务系统有时不给，可能为 null。
  final String? code;

  /// 课程名称。匹配主要靠它。
  final String name;

  final double? credit;

  /// 开课学期。培养方案里有，教务系统成绩单里没有。
  final int? semester;

  /// 总学时。
  final int? hours;

  /// 是不是学位课。
  ///
  /// 没有明确标记的课程保留未知状态。
  final bool? isDegree;

  factory DegreeCourse.fromJson(Map<String, dynamic> j) => DegreeCourse(
    code: (j['code'] as String?)?.trim(),
    name: (j['name'] as String? ?? '').trim(),
    credit: (j['credit'] as num?)?.toDouble(),
    semester: (j['semester'] as num?)?.toInt(),
    hours: (j['hours'] as num?)?.toInt(),
    isDegree: j['isDegree'] as bool?,
  );
}

class DegreeCoursePlan {
  const DegreeCoursePlan({
    required this.major,
    this.college,
    this.version,
    this.courses = const [],
    this.allCourses = const [],
    this.totalCredits,
    this.fetchedAt,
  });

  final String major;
  final DateTime? fetchedAt;
  final String? college;

  /// 培养方案版本，如 `2024`。不同年级的学位课不同，所以必须带。
  final String? version;

  /// 官方学位课。
  final List<DegreeCourse> courses;

  /// 整份课程表。
  final List<DegreeCourse> allCourses;

  /// 方案要求的总学分。
  final double? totalCredits;

  /// 从课程表里筛出学位课。
  ///
  /// 优先用 [allCourses] 上的 isDegree 标记；老格式（只存学位课名单）
  /// 没有这个标记，就退回 [courses] 字段。
  List<DegreeCourse> get degreeCourses {
    final marked = allCourses.where((c) => c.isDegree == true).toList();
    return marked.isNotEmpty ? marked : courses;
  }

  /// 按学期分组的课程表。
  Map<int, List<DegreeCourse>> get bySemester {
    final m = <int, List<DegreeCourse>>{};
    for (final c in allCourses) {
      final s = c.semester;
      if (s == null) continue;
      (m[s] ??= []).add(c);
    }
    return m;
  }

  Map<String, dynamic> toJson() => {
    'major': major,
    'college': college,
    'version': version,
    'totalCredits': totalCredits,
    'fetchedAt': fetchedAt?.toIso8601String(),
    'courses': [
      for (final c in allCourses)
        {
          'code': c.code,
          'name': c.name,
          'credit': c.credit,
          'semester': c.semester,
          'hours': c.hours,
          'isDegree': c.isDegree,
        },
    ],
  };

  factory DegreeCoursePlan.fromJson(Map<String, dynamic> j) {
    List<DegreeCourse> read(String key) => [
      for (final c in (j[key] as List? ?? const []))
        if (c is Map<String, dynamic>) DegreeCourse.fromJson(c),
    ];
    return DegreeCoursePlan(
      fetchedAt: DateTime.tryParse(j['fetchedAt'] as String? ?? ''),
      major: (j['major'] as String? ?? '').trim(),
      college: (j['college'] as String?)?.trim(),
      version: (j['version'] as String?)?.trim(),
      courses: read('degreeCourses'),
      allCourses: read('courses'),
      totalCredits: (j['totalCredits'] as num?)?.toDouble(),
    );
  }
}

/// 仅对传入的方案执行匹配，不持有全局用户数据。
class DegreeCourseCatalog {
  DegreeCourseCatalog.fromPlans(this._plans);
  final List<DegreeCoursePlan> _plans;
  bool get isEmpty => _plans.isEmpty;
  List<DegreeCoursePlan> get plans => List.unmodifiable(_plans);

  /// 这门课是不是学位课。
  ///
  /// 匹配顺序：课程代码 → 课程名。
  ///
  /// 教务系统经常不给课程代码（`courseCode` 为 null），所以名字是主力。
  /// 名字比对前统一去掉空白和全角空格——培养方案 PDF 里常有换行和
  /// 「高等数学 A[1]」这种带空格的写法，教务系统里是「高等数学A[1]」。
  bool isDegreeCourse(GradeRecord grade) {
    if (_plans.isEmpty) return false;

    final code = grade.courseCode?.trim();
    final name = _norm(grade.courseName);
    if (name.isEmpty) return false;

    for (final plan in _plans) {
      for (final c in plan.degreeCourses) {
        if (code != null &&
            code.isNotEmpty &&
            (c.code?.trim().isNotEmpty ?? false)) {
          if (c.code!.trim() == code) return true;
          continue;
        }
        if (_norm(c.name) == name) return true;
      }
    }
    return false;
  }

  /// 去掉所有空白（含全角空格）后比较。
  static String _norm(String s) =>
      s.replaceAll(RegExp(r'[\s\u3000]+'), '').trim();

  /// 找出与专业名匹配的方案。
  ///
  /// 教务系统的专业名和培养方案的写法常有出入（「计算机科学与技术」对
  /// 「计算机类」），所以双向包含都算命中，取名字最长的那个。
  DegreeCoursePlan? planFor(String? major) {
    if (major == null) return null;
    final target = _norm(major);
    if (target.isEmpty) return null;
    DegreeCoursePlan? best;
    for (final p in _plans) {
      final name = _norm(p.major);
      if (name.isEmpty) continue;
      if (name == target) return p;
      if (target.contains(name) || name.contains(target)) {
        if (best == null || name.length > _norm(best.major).length) best = p;
      }
    }
    return best;
  }
}

/// 一份培养方案对照成绩单算出来的进度。
class CreditProgress {
  const CreditProgress({
    required this.plan,
    required this.requiredCredits,
    required this.earnedCredits,
    required this.completed,
    required this.remaining,
    required this.unknown,
  });

  final DegreeCoursePlan plan;

  /// 方案要求的总学分。PDF 里没读到就是 null。
  final double? requiredCredits;

  /// 按方案课程表算出的已修学分。
  final double earnedCredits;

  /// 成绩单里能对上方案的课。
  final List<DegreeCourse> completed;

  /// 方案里有、成绩单里没有的课。
  final List<DegreeCourse> remaining;

  /// 成绩单里有、方案里对不上的课（重修、跨专业选修、方案版本不符）。
  final List<String> unknown;

  double? get ratio {
    final r = requiredCredits;
    if (r == null || r <= 0) return null;
    return (earnedCredits / r).clamp(0.0, 1.0);
  }

  /// 还差多少学分。
  double? get missingCredits {
    final r = requiredCredits;
    if (r == null) return null;
    final v = r - earnedCredits;
    return v > 0 ? v : 0;
  }
}

/// 把方案课程表和成绩单对一遍。
///
/// 匹配先把课程代码对齐，代码对不上再比课程名（去掉空白和全角空格）。
/// 教务系统经常不给课程代码，所以名字是主力。
CreditProgress computeProgress(
  DegreeCoursePlan plan,
  Iterable<GradeRecord> grades,
) {
  final byCode = <String, DegreeCourse>{};
  final byName = <String, DegreeCourse>{};
  for (final c in plan.allCourses) {
    final code = c.code?.trim();
    if (code != null && code.isNotEmpty) byCode[code] = c;
    byName[DegreeCourseCatalog._norm(c.name)] = c;
  }

  final doneCodes = <String>{};
  final doneNames = <String>{};
  final unknown = <String>[];

  for (final g in grades) {
    final code = g.courseCode?.trim();
    final name = DegreeCourseCatalog._norm(g.courseName);
    final hit = (code != null && byCode.containsKey(code))
        ? byCode[code]
        : byName[name];
    if (hit == null) {
      if (g.courseName.trim().isNotEmpty) unknown.add(g.courseName);
      continue;
    }
    final hc = hit.code?.trim();
    if (hc != null && hc.isNotEmpty) doneCodes.add(hc);
    doneNames.add(DegreeCourseCatalog._norm(hit.name));
  }

  final completed = <DegreeCourse>[];
  final remaining = <DegreeCourse>[];
  var earned = 0.0;
  for (final c in plan.allCourses) {
    final code = c.code?.trim();
    final done =
        (code != null && doneCodes.contains(code)) ||
        doneNames.contains(DegreeCourseCatalog._norm(c.name));
    if (done) {
      completed.add(c);
      earned += c.credit ?? 0;
    } else {
      remaining.add(c);
    }
  }

  return CreditProgress(
    plan: plan,
    requiredCredits: plan.totalCredits,
    earnedCredits: earned,
    completed: completed,
    remaining: remaining,
    unknown: unknown,
  );
}
