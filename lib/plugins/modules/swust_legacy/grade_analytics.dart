import '../../../data/models.dart';

class GradeBucket {
  const GradeBucket(this.label, this.count);
  final String label;
  final int count;
}

class SemesterGradeSummary {
  const SemesterGradeSummary({
    required this.semesterId,
    required this.count,
    required this.credit,
    required this.gpa,
    required this.weightedAverage,
  });

  final String semesterId;
  final int count;
  final double credit;
  final double gpa;
  final double weightedAverage;
}

class GradeCalculation {
  const GradeCalculation({
    required this.included,
    required this.explanation,
    this.weight,
  });
  final bool included;
  final String explanation;
  final double? weight;
}

class GpaSimulation {
  const GpaSimulation({
    required this.currentGpa,
    required this.projectedGpa,
    required this.requiredGradePoint,
    required this.requiredScore,
    required this.reachable,
    required this.sampleCount,
  });

  final double currentGpa;
  final double projectedGpa;
  final double requiredGradePoint;
  final double? requiredScore;
  final bool reachable;
  final int sampleCount;
}

List<GradeBucket> gradeDistribution(Iterable<GradeRecord> grades) {
  const ranges = [
    ('90–100', 90.0, 100.0),
    ('80–89', 80.0, 90.0),
    ('70–79', 70.0, 80.0),
    ('60–69', 60.0, 70.0),
    ('0–59', 0.0, 60.0),
  ];
  final counts = List<int>.filled(ranges.length, 0);
  var nonNumeric = 0;
  for (final grade in grades) {
    final score = grade.score;
    if (score == null || score < 0 || score > 100) {
      nonNumeric++;
      continue;
    }
    for (var index = 0; index < ranges.length; index++) {
      final range = ranges[index];
      if (score >= range.$2 && score < range.$3 ||
          index == 0 && score == range.$3) {
        counts[index]++;
        break;
      }
    }
  }
  return [
    for (var index = 0; index < ranges.length; index++)
      GradeBucket(ranges[index].$1, counts[index]),
    GradeBucket('非数值成绩', nonNumeric),
  ];
}

List<SemesterGradeSummary> semesterGradeTrend(Iterable<GradeRecord> grades) {
  final grouped = <String, List<GradeRecord>>{};
  for (final grade in grades) {
    grouped.putIfAbsent(grade.semesterId, () => []).add(grade);
  }
  final result = <SemesterGradeSummary>[];
  for (final entry in grouped.entries) {
    final included = entry.value
        .where(
          (grade) =>
              (grade.credit ?? 0) > 0 &&
              (grade.score != null || grade.gradePoint != null),
        )
        .toList();
    final credit = included.fold<double>(0, (sum, item) => sum + item.credit!);
    if (credit == 0) continue;
    final points = included.fold<double>(
      0,
      (sum, item) => sum + item.effectiveGradePoint * item.credit!,
    );
    final weighted = included
        .where((item) => item.score != null)
        .fold<double>(0, (sum, item) => sum + item.score! * item.credit!);
    final scoreCredit = included
        .where((item) => item.score != null)
        .fold<double>(0, (sum, item) => sum + item.credit!);
    result.add(
      SemesterGradeSummary(
        semesterId: entry.key,
        count: included.length,
        credit: credit,
        gpa: points / credit,
        weightedAverage: scoreCredit == 0 ? 0 : weighted / scoreCredit,
      ),
    );
  }
  result.sort((a, b) => a.semesterId.compareTo(b.semesterId));
  return result;
}

GradeCalculation explainGradeCalculation(GradeRecord grade) {
  if ((grade.credit ?? 0) <= 0) {
    return const GradeCalculation(
      included: false,
      explanation: '学分为零或缺失，不计入学分加权统计',
    );
  }
  if (grade.score == null && grade.gradePoint == null) {
    return const GradeCalculation(
      included: false,
      explanation: '成绩为文字状态，且没有教务绩点，不计入数值绩点',
    );
  }
  final source = grade.gradePoint != null
      ? '采用教务系统提供的原始绩点'
      : grade.score! < 60
      ? '成绩低于 60，按学校五分制公式计为 0'
      : '按学校五分制公式“成绩 / 10 - 5”换算';
  return GradeCalculation(
    included: true,
    explanation: '$source；按 ${grade.credit} 学分加权',
    weight: grade.effectiveGradePoint * grade.credit!,
  );
}

GpaSimulation simulateGpa({
  required Iterable<GradeRecord> grades,
  required double targetGpa,
  required double projectedCredits,
  required double projectedScore,
}) {
  if (targetGpa < 0 ||
      targetGpa > 5 ||
      projectedCredits <= 0 ||
      projectedScore < 0 ||
      projectedScore > 100) {
    throw ArgumentError('成绩模拟参数超出有效范围');
  }
  final included = grades.where(
    (grade) =>
        (grade.credit ?? 0) > 0 &&
        (grade.score != null || grade.gradePoint != null),
  );
  final credits = included.fold<double>(0, (sum, item) => sum + item.credit!);
  final points = included.fold<double>(
    0,
    (sum, item) => sum + item.effectiveGradePoint * item.credit!,
  );
  final currentGpa = credits == 0 ? 0.0 : points / credits;
  final expectedGpa = projectedScore < 60
      ? 0
      : (projectedScore / 10 - 5).clamp(0, 5).toDouble();
  final projectedGpa =
      (points + expectedGpa * projectedCredits) / (credits + projectedCredits);
  final required =
      (targetGpa * (credits + projectedCredits) - points) / projectedCredits;
  final reachable = required <= 5;
  final requiredScore = !reachable
      ? null
      : required <= 0
      ? 0.0
      : required < 1
      ? 60.0
      : ((required + 5) * 10).clamp(0, 100).toDouble();
  return GpaSimulation(
    currentGpa: currentGpa,
    projectedGpa: projectedGpa,
    requiredGradePoint: required,
    requiredScore: requiredScore,
    reachable: reachable,
    sampleCount: included.length,
  );
}
