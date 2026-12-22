/// 通用抓取结果包：默认核心只消费中性的课程、成绩、考试与个人计划数据，
/// 不包含任何具体学校或教务系统的适配器实现。
library;

import '../data/models.dart';

/// 一次抓取或第三方数据源返回的全部产出。
class FetchBundle {
  FetchBundle({
    List<Semester>? semesters,
    List<Course>? courses,
    List<CourseSession>? sessions,
    List<GradeRecord>? grades,
    List<ExamRecord>? exams,
    List<PlanCourse>? planCourses,
    List<PlanRequirement>? planRequirements,
    this.profile,
    this.pdfPlan,
    this.pdfPlanIssue,
    this.confirmedEmpty = false,
    List<String>? warnings,
  }) : semesters = List.of(semesters ?? const []),
       courses = List.of(courses ?? const []),
       sessions = List.of(sessions ?? const []),
       grades = List.of(grades ?? const []),
       exams = List.of(exams ?? const []),
       planCourses = List.of(planCourses ?? const []),
       planRequirements = List.of(planRequirements ?? const []),
       warnings = List.of(warnings ?? const []);

  final List<Semester> semesters;
  final List<Course> courses;
  final List<CourseSession> sessions;
  final List<GradeRecord> grades;
  final List<ExamRecord> exams;
  final List<PlanCourse> planCourses;
  final List<PlanRequirement> planRequirements;
  StudentProfile? profile;

  /// 旧版培养方案解析结果的原始 JSON；默认核心只做兼容合并与保留。
  Map<String, dynamic>? pdfPlan;
  String? pdfPlanIssue;

  bool confirmedEmpty;
  final List<String> warnings;

  int get _pdfPlanCourseCount {
    final raw = pdfPlan?['courses'];
    return raw is List ? raw.length : 0;
  }

  bool get isEmpty =>
      courses.isEmpty &&
      sessions.isEmpty &&
      grades.isEmpty &&
      exams.isEmpty &&
      pdfPlan == null &&
      planCourses.isEmpty &&
      planRequirements.isEmpty &&
      (profile?.isEmpty ?? true);

  int get totalRecords =>
      courses.length +
      sessions.length +
      grades.length +
      exams.length +
      _pdfPlanCourseCount +
      planCourses.length +
      planRequirements.length +
      ((profile?.isEmpty ?? true) ? 0 : 1);

  void addWarning(String message) {
    if (!warnings.contains(message)) warnings.add(message);
  }

  void merge(FetchBundle other) {
    semesters.addAll(other.semesters);
    courses.addAll(other.courses);
    sessions.addAll(other.sessions);
    grades.addAll(other.grades);
    exams.addAll(other.exams);
    pdfPlan ??= other.pdfPlan;
    pdfPlanIssue ??= other.pdfPlanIssue;
    planCourses.addAll(other.planCourses);
    planRequirements.addAll(other.planRequirements);
    final incoming = other.profile;
    if (incoming != null) profile = profile?.merge(incoming) ?? incoming;
    warnings.addAll(other.warnings);
  }
}
