/// 学分统计的分类与聚合逻辑。
///
/// ## 分类维度
///
/// 1. **修读状态**：已修 / 在修 / 未修
/// 2. **课程性质**：必修 / 限选 / 任选
/// 3. **学期**：按 `semesterName` 分组
///
/// ## 通识选修
///
/// 学校要求每个学生额外修 5 学分通识选修：
///   * 国家安全教育 1 学分
///   * 美育通识课 2 学分
///   * 其他任选通识课 2 学分
///
/// 这 5 学分**不在培养方案数据里**（教务系统只返回本专业的计划课程），
/// 所以单独作为一个硬编码的要求项展示。
library;

import '../data/models.dart';

/// 修读状态。
enum StudyStatus {
  /// 已修完（有成绩）。
  completed('已修'),

  /// 在修（本学期选了但还没出成绩）。
  ongoing('在修'),

  /// 未修。
  pending('未修');

  const StudyStatus(this.label);
  final String label;

  static StudyStatus of(PlanCourse c) {
    if (c.completed) return StudyStatus.completed;
    // XDZT=1 表示已选课但未出成绩；XDZT=3 表示还没选
    if (c.status == '1') return StudyStatus.ongoing;
    return StudyStatus.pending;
  }
}

/// 一个通识选修要求项。
class GeneralRequirement {
  const GeneralRequirement({
    required this.name,
    required this.required,
    required this.earned,
    this.note,
  });

  final String name;
  final double required;
  final double earned;
  final String? note;

  bool get satisfied => earned >= required;
  double get remaining => (required - earned).clamp(0.0, double.infinity);
}

/// 学校要求的通识选修 5 学分。
///
/// 这三项是硬性规定，不随专业变化：
///   1 分 国家安全教育
///   2 分 美育通识课
///   2 分 其他任选通识课
const List<GeneralRequirement> kGeneralRequirements = [
  GeneralRequirement(
    name: '国家安全教育',
    required: 1,
    earned: 0,
    note: '通常由「国家安全教育」课程满足',
  ),
  GeneralRequirement(
    name: '美育通识课',
    required: 2,
    earned: 0,
    note: '艺术鉴赏、音乐、美术类',
  ),
  GeneralRequirement(
    name: '其他任选通识课',
    required: 2,
    earned: 0,
    note: '其余通识类任选课',
  ),
];

/// 按学期聚合的一组课程。
class SemesterGroup {
  SemesterGroup({
    required this.semester,
    required this.courses,
  });

  final String semester;
  final List<PlanCourse> courses;

  double get credit =>
      courses.fold(0.0, (s, c) => s + (c.credit ?? c.planCredit ?? 0));

  int get count => courses.length;

  /// 这组里已修的门数与学分。
  double get completedCredit => courses
      .where((c) => StudyStatus.of(c) == StudyStatus.completed)
      .fold(0.0, (s, c) => s + (c.credit ?? 0));

  bool get allCompleted =>
      courses.every((c) => StudyStatus.of(c) == StudyStatus.completed);
}

/// 把课程按学期分组。
///
/// 未修的课程没有真实学期，归到「未安排」组。
List<SemesterGroup> groupBySemester(List<PlanCourse> courses) {
  final map = <String, List<PlanCourse>>{};
  for (final c in courses) {
    final key = c.semesterName ?? '未安排学期';
    map.putIfAbsent(key, () => []).add(c);
  }
  final groups = map.entries
      .map((e) => SemesterGroup(semester: e.key, courses: e.value))
      .toList();
  // 「未安排学期」永远排最后，其余按学期倒序
  groups.sort((a, b) {
    if (a.semester == '未安排学期') return 1;
    if (b.semester == '未安排学期') return -1;
    return b.semester.compareTo(a.semester);
  });
  return groups;
}

/// 学分总览。
class CreditSummary {
  const CreditSummary({
    required this.earned,
    required this.ongoing,
    required this.pending,
    required this.requiredTotal,
    required this.requiredEarned,
    required this.electiveEarned,
    required this.electiveTotal,
  });

  /// 已修学分（全部课程）。
  final double earned;

  /// 在修学分。
  final double ongoing;

  /// 未修学分。
  final double pending;

  /// 培养方案要求总学分（计划内）。
  final double requiredTotal;

  /// 必修已修。
  final double requiredEarned;

  /// 选修已修。
  final double electiveEarned;

  /// 选修要求总学分。
  final double electiveTotal;

  /// 还差多少学分。
  double get remaining => (requiredTotal - earned).clamp(0.0, double.infinity);

  /// 完成比例。
  double get ratio =>
      requiredTotal > 0 ? (earned / requiredTotal).clamp(0.0, 1.0) : 0.0;

  /// 从课程列表算出总览。
  factory CreditSummary.from(List<PlanCourse> courses) {
    final planOnly = courses.where((c) => c.inPlan).toList();

    double sum(Iterable<PlanCourse> list) =>
        list.fold(0.0, (s, c) => s + (c.credit ?? c.planCredit ?? 0));

    final completed = courses
        .where((c) => StudyStatus.of(c) == StudyStatus.completed)
        .toList();
    final ongoing =
        courses.where((c) => StudyStatus.of(c) == StudyStatus.ongoing).toList();
    final pending = planOnly
        .where((c) => StudyStatus.of(c) == StudyStatus.pending)
        .toList();

    bool isRequired(PlanCourse c) => (c.courseType ?? '').contains('必修');

    // 必修 / 选修的「已修」算全部，不只计划内。
    //
    // 与顶部的「已修」保持同一口径，否则用户会看到
    // 「已修 57.0」但「必修 14.0 + 选修 0.0 = 14.0」对不上。
    // 转专业、跨专业修的课也是实打实的学分，只是可能抵不了本专业要求。
    return CreditSummary(
      earned: sum(completed),
      ongoing: sum(ongoing),
      pending: sum(pending),
      requiredTotal: sum(planOnly),
      requiredEarned: sum(completed.where(isRequired)),
      electiveEarned: sum(completed.where((c) => !isRequired(c))),
      electiveTotal: sum(planOnly.where((c) => !isRequired(c))),
    );
  }
}
