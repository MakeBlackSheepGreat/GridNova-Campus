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

import '../../../data/models.dart';
import 'swust_general_requirements.dart';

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

/// 某项通识学分要求的达成情况。
///
/// [requirement] 来自学校档案（[SchoolProfile.generalRequirements]），
/// [earned] 是从真实成绩数据里现算的——不再硬编码 0。
///
/// ## 为什么不再有第二份 GeneralRequirement
///
/// 这个文件原来自己定义了一个同名的 `GeneralRequirement`
/// （required/earned/note），和 `school/school.dart` 里的
/// （name/credit/note）字段完全不兼容。结果是：
///
///   * `school.dart` 那份只有学校档案在用，界面一次都没读；
///   * `credit_model.dart` 这份 `earned` 全写死 0，接进界面也永远是
///     「未满足」。
///
/// 两份并存了两个月，学分页从来没展示过这 5 学分。现在合并成一份。
class GeneralRequirementStatus {
  const GeneralRequirementStatus({
    required this.requirement,
    required this.earned,
    required this.matchedCourses,
  });

  final GeneralRequirement requirement;

  /// 已修学分（只统计有成绩的课程）。
  final double earned;

  /// 命中的课程名，用来在界面上说明「凭什么算这 1 分」。
  final List<String> matchedCourses;

  String get name => requirement.name;
  double get required => requirement.credit;

  /// 是否已满足。命中不到任何课程时也算未满足（earned 为 0）。
  bool get satisfied => earned >= required;

  double get remaining => (required - earned).clamp(0.0, double.infinity);

  /// 从课程列表算出某一项要求的达成情况。
  ///
  /// 只统计**已修完**（有成绩）的课程——在修的课还没出分，
  /// 算进去会让用户以为学分已经到手。
  factory GeneralRequirementStatus.from(
    GeneralRequirement requirement,
    List<PlanCourse> courses,
  ) {
    final hits = <PlanCourse>[];
    for (final c in courses) {
      if (!c.completed) continue;
      if (!requirement.matches(c.courseName, c.category)) continue;
      hits.add(c);
    }
    return GeneralRequirementStatus(
      requirement: requirement,
      earned: hits.fold(0.0, (s, c) => s + (c.credit ?? c.planCredit ?? 0)),
      matchedCourses: hits.map((c) => c.courseName).toList(growable: false),
    );
  }
}

/// 把学校档案里的通识要求逐项算出达成情况。
List<GeneralRequirementStatus> evaluateGeneralRequirements(
  List<GeneralRequirement> requirements,
  List<PlanCourse> courses,
) => requirements
    .map((r) => GeneralRequirementStatus.from(r, courses))
    .toList(growable: false);

/// 按学期聚合的一组课程。
class SemesterGroup {
  SemesterGroup({required this.semester, required this.courses});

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

  /// 计划外课程保留在累计已修中，不推定学校已认定抵扣。
  double get planEarned => requiredEarned + electiveEarned;

  /// 还差多少学分。
  double get remaining =>
      (requiredTotal - planEarned).clamp(0.0, double.infinity);

  /// 完成比例。
  double get ratio =>
      requiredTotal > 0 ? (planEarned / requiredTotal).clamp(0.0, 1.0) : 0.0;

  /// 从课程列表算出总览。
  factory CreditSummary.from(List<PlanCourse> courses) {
    final planOnly = courses.where((c) => c.inPlan).toList();

    double sum(Iterable<PlanCourse> list) =>
        list.fold(0.0, (s, c) => s + (c.credit ?? c.planCredit ?? 0));

    final completed = courses
        .where((c) => StudyStatus.of(c) == StudyStatus.completed)
        .toList();
    final ongoing = courses
        .where((c) => StudyStatus.of(c) == StudyStatus.ongoing)
        .toList();
    final pending = planOnly
        .where((c) => StudyStatus.of(c) == StudyStatus.pending)
        .toList();

    bool isRequired(PlanCourse c) => (c.courseType ?? '').contains('必修');

    final planCompleted = completed.where((c) => c.inPlan);
    return CreditSummary(
      earned: sum(completed),
      ongoing: sum(ongoing.where((c) => c.inPlan)),
      pending: sum(pending),
      requiredTotal: sum(planOnly),
      requiredEarned: sum(planCompleted.where(isRequired)),
      electiveEarned: sum(planCompleted.where((c) => !isRequired(c))),
      electiveTotal: sum(planOnly.where((c) => !isRequired(c))),
    );
  }
}
