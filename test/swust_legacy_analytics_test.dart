import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/plugins/modules/swust_legacy/grade_analytics.dart';

GradeRecord _g(
  String id,
  String sem,
  double? credit,
  double? score,
  double? point,
) => GradeRecord(
  id: id,
  semesterId: sem,
  courseName: '课程$id',
  credit: credit,
  score: score,
  gradePoint: point,
);

void main() {
  test('归档成绩分布、学期趋势与绩点模拟恢复后计算正确', () {
    final grades = [
      _g('1', '2025-1', 3, 92, null),
      _g('2', '2025-1', 2, 78, null),
      _g('3', '2025-2', 4, 88, 3.8),
      _g('4', '2025-2', 1, 55, null),
      _g('5', '2025-2', 2, null, null),
      _g('6', '2025-2', 0, 100, null),
    ];
    final dist = gradeDistribution(grades);
    expect(dist.map((b) => b.count).toList(), [2, 1, 1, 0, 1, 1]);
    final trend = semesterGradeTrend(grades);
    expect(trend, hasLength(2));
    expect(trend.first.credit, 5);
    expect(trend.first.weightedAverage, closeTo((92 * 3 + 78 * 2) / 5, 0.001));
    expect(trend.first.gpa, closeTo((4.2 * 3 + 2.8 * 2) / 5, 0.001));
    expect(trend.last.credit, 5);
    expect(trend.last.gpa, closeTo((3.8 * 4) / 5, 0.001));
    expect(explainGradeCalculation(grades[4]).included, isFalse);
    expect(explainGradeCalculation(grades[2]).included, isTrue);
    final sim = simulateGpa(
      grades: grades,
      targetGpa: 3.5,
      projectedCredits: 3,
      projectedScore: 90,
    );
    expect(sim.reachable, isTrue);
    expect(sim.projectedGpa, greaterThan(sim.currentGpa));
  });
}
