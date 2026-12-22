part of 'repository.dart';

/// 合并结果摘要。
class MergeReport {
  MergeReport({
    this.addedCourses = 0,
    this.addedSessions = 0,
    this.addedGrades = 0,
    this.addedExams = 0,
    this.updated = 0,
    List<String>? warnings,
  }) : warnings = warnings ?? [];

  final int addedCourses;
  final int addedSessions;
  final int addedGrades;
  final int addedExams;
  final int updated;
  final List<String> warnings;

  int get totalAdded => addedCourses + addedSessions + addedGrades + addedExams;

  String get summary {
    final parts = <String>[];
    if (addedCourses > 0) parts.add('课程 +$addedCourses');
    if (addedSessions > 0) parts.add('时段 +$addedSessions');
    if (addedGrades > 0) parts.add('成绩 +$addedGrades');
    if (addedExams > 0) parts.add('考试 +$addedExams');
    if (updated > 0) parts.add('更新 $updated');
    if (parts.isEmpty) return '没有新数据';
    return parts.join('，');
  }
}

/// 学业统计。
class AcademicStats {
  const AcademicStats({
    required this.courseCount,
    required this.totalCredit,
    required this.earnedCredit,
    required this.gpa,
    required this.weightedAverage,
    required this.failedCount,
    this.requiredGpa = 0,
    this.requiredCredit = 0,
  });

  final int courseCount;
  final double totalCredit;
  final double earnedCredit;
  final double gpa;
  final double weightedAverage;
  final int failedCount;

  /// 必修课平均绩点（按学分加权）。
  ///
  /// 单独算是因为保研、评奖学金看的是必修绩点，
  /// 而不是含选修的总绩点——混在一起会虚高。
  final double requiredGpa;

  /// 必修课总学分，用于说明 requiredGpa 的样本量。
  final double requiredCredit;
}

/// 课表冲突。
class SessionConflict {
  const SessionConflict({
    required this.a,
    required this.b,
    required this.weeks,
  });

  final CourseSession a;
  final CourseSession b;
  final List<int> weeks;
}
