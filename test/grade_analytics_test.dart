import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/ui/grade_analytics.dart';

GradeRecord grade(
  String id, {
  required String semester,
  required double? score,
  double credit = 3,
  double? gradePoint,
  String? scoreText,
}) => GradeRecord(
  id: id,
  semesterId: semester,
  courseName: id,
  score: score,
  scoreText: scoreText,
  credit: credit,
  gradePoint: gradePoint,
);

void main() {
  test(
    'distribution respects score boundaries and groups non-numeric grades',
    () {
      final buckets = gradeDistribution([
        grade('100', semester: 's1', score: 100),
        grade('90', semester: 's1', score: 90),
        grade('89', semester: 's1', score: 89.5),
        grade('60', semester: 's1', score: 60),
        grade('59', semester: 's1', score: 59),
        grade('pass', semester: 's1', score: null, scoreText: '通过'),
      ]);
      expect(buckets.map((item) => item.count), [2, 1, 0, 1, 1, 1]);
    },
  );

  test(
    'semester summary uses weighted GPA and excludes zero-credit text rows',
    () {
      final trend = semesterGradeTrend([
        grade('a', semester: '2026-1', score: 90, credit: 3),
        grade('b', semester: '2026-1', score: 60, credit: 1),
        grade('text', semester: '2026-1', score: null, scoreText: '通过'),
        grade('zero', semester: '2026-1', score: 100, credit: 0),
        grade('empty', semester: '2026-2', score: null, credit: 0),
      ]);
      expect(trend, hasLength(1));
      expect(trend.single.count, 2);
      expect(trend.single.gpa, closeTo((4 * 3 + 1) / 4, 0.001));
      expect(trend.single.weightedAverage, 82.5);
    },
  );

  test('grade calculation explains official points and excluded rows', () {
    final official = explainGradeCalculation(
      grade('official', semester: 's1', score: 80, gradePoint: 3.3),
    );
    expect(official.included, isTrue);
    expect(official.explanation, contains('教务系统提供'));
    expect(official.weight, closeTo(9.9, 0.001));

    final noCredit = explainGradeCalculation(
      grade('zero', semester: 's1', score: 90, credit: 0),
    );
    expect(noCredit.included, isFalse);
  });

  test(
    'GPA simulation does not mutate source grades and reports unreachable target',
    () {
      final source = grade('existing', semester: 's1', score: 80, credit: 3);
      final before = source.toJson();
      final result = simulateGpa(
        grades: [source],
        targetGpa: 3.5,
        projectedCredits: 3,
        projectedScore: 90,
      );
      expect(result.currentGpa, 3);
      expect(result.projectedGpa, 3.5);
      expect(result.requiredScore, 90);
      expect(source.toJson(), before);

      final unreachable = simulateGpa(
        grades: [source],
        targetGpa: 4.5,
        projectedCredits: 1,
        projectedScore: 100,
      );
      expect(unreachable.reachable, isFalse);
      expect(unreachable.requiredScore, isNull);
    },
  );

  test('empty, zero-credit and out-of-range scenarios are handled', () {
    final result = simulateGpa(
      grades: const [],
      targetGpa: 3,
      projectedCredits: 2,
      projectedScore: 70,
    );
    expect(result.currentGpa, 0);
    expect(result.projectedGpa, 2);
    expect(
      () => simulateGpa(
        grades: const [],
        targetGpa: 3,
        projectedCredits: 0,
        projectedScore: 70,
      ),
      throwsArgumentError,
    );
  });
}
