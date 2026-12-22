part of 'app_state.dart';

extension AppStateAcademicGettersPart on AppState {
  // ── 培养方案 / 学分统计 ──────────────────────────────

  /// 学分要求节点。
  List<PlanRequirement> get planRequirements =>
      _repository?.document.planRequirements ?? const [];

  /// 是否拿到了培养方案数据。
  bool get hasPlan => planCourses.isNotEmpty;

  /// 计划内课程（培养方案要求修读的）。
  ///
  /// 教务系统里 `SFJHKC` 标记是否属于培养方案。计划外的课程是
  /// 跨专业选修、通识任选之类，不计入毕业学分要求，
  /// 所以「需修学分」只算计划内。
  List<PlanCourse> get _planOnly => planCourses.where((c) => c.inPlan).toList();

  /// 已修学分。
  ///
  /// 算**全部**已修课程，不只计划内——转专业、跨专业选修修到的课
  /// 也是实打实的学分，只是可能抵不了本专业的毕业要求。
  ///
  /// 与成绩页的「已获学分」应当一致（都是 57.0）。
  double get earnedCredit => planCourses
      .where((c) => c.completed)
      .fold(0.0, (sum, c) => sum + (c.credit ?? 0));

  /// 培养方案总学分（计划内）。
  double get planTotalCredit =>
      _planOnly.fold(0.0, (sum, c) => sum + (c.planCredit ?? c.credit ?? 0));

  /// 计划外已修学分（跨专业选修等，不计入毕业要求）。
  double get extraCredit => planCourses
      .where((c) => !c.inPlan && c.completed)
      .fold(0.0, (sum, c) => sum + (c.credit ?? 0));

  /// 必修已修学分。
  double get earnedRequiredCredit => planCourses
      .where((c) => c.completed && (c.courseType ?? '').contains('必修'))
      .fold(0.0, (sum, c) => sum + (c.credit ?? 0));

  /// 选修已修学分（含限选 / 任选）。
  double get earnedElectiveCredit => planCourses
      .where(
        (c) =>
            c.completed &&
            !(c.courseType ?? '').contains('必修') &&
            (c.courseType ?? '').isNotEmpty,
      )
      .fold(0.0, (sum, c) => sum + (c.credit ?? 0));

  /// 必修总学分。
  double get planRequiredCredit => _planOnly
      .where((c) => (c.courseType ?? '').contains('必修'))
      .fold(0.0, (sum, c) => sum + (c.planCredit ?? c.credit ?? 0));

  /// 选修总学分。
  double get planElectiveCredit => _planOnly
      .where(
        (c) =>
            !(c.courseType ?? '').contains('必修') &&
            (c.courseType ?? '').isNotEmpty,
      )
      .fold(0.0, (sum, c) => sum + (c.planCredit ?? c.credit ?? 0));

  /// 未修学分。
  double get remainingCredit =>
      (planTotalCredit - earnedCredit).clamp(0.0, double.infinity);
}
