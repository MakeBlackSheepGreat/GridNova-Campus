import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/grade_metrics.dart';

/// v5.1.1 成绩口径对拍：《SWUST_V511_TEST_VECTORS.md》第 1、2、4 节的向量。
///
/// 矩阵 `G-28`（趋势分组/排序）、`G-29`~`G-31`（口径文案）与 `G-01`
/// （五分制换算）此前只记「未逐项对拍」，这里把向量固化成断言。
Map<String, Object?> _grade({
  String semesterId = '',
  String courseName = '课程',
  double? credit,
  double? score,
  String? scoreText,
  double? gradePoint,
  String? courseType,
  String? nature,
}) => {
  'semesterId': semesterId,
  'courseName': courseName,
  'credit': credit,
  'score': score,
  'scoreText': scoreText,
  'gradePoint': gradePoint,
  'courseType': courseType,
  'nature': nature,
};

void main() {
  test('逐课口径文案与有效绩点按 1-1~1-12 向量', () {
    final cases =
        <
          ({
            String id,
            Map<String, Object?> grade,
            double point,
            bool included,
            String explanation,
            double? weight,
            bool? passed,
          })
        >[
          (
            id: '1-1',
            grade: _grade(credit: 3, score: 100),
            point: 5.0,
            included: true,
            explanation: '按学校五分制公式“成绩 / 10 - 5”换算；按 3.0 学分加权',
            weight: 15.0,
            passed: true,
          ),
          (
            id: '1-2',
            grade: _grade(credit: 1, score: 60),
            point: 1.0,
            included: true,
            explanation: '按学校五分制公式“成绩 / 10 - 5”换算；按 1.0 学分加权',
            weight: 1.0,
            passed: true,
          ),
          (
            id: '1-3',
            grade: _grade(credit: 3, score: 59.9),
            point: 0.0,
            included: true,
            explanation: '成绩低于 60，按学校五分制公式计为 0；按 3.0 学分加权',
            weight: 0.0,
            passed: false,
          ),
          (
            id: '1-4',
            grade: _grade(credit: 2, score: 0),
            point: 0.0,
            included: true,
            explanation: '成绩低于 60，按学校五分制公式计为 0；按 2.0 学分加权',
            weight: 0.0,
            passed: false,
          ),
          (
            id: '1-5',
            grade: _grade(credit: 2, scoreText: '优秀'),
            point: 0.0,
            included: false,
            explanation: '成绩为文字状态，且没有教务绩点，不计入数值绩点',
            weight: null,
            passed: true,
          ),
          (
            id: '1-6',
            grade: _grade(credit: 3, score: 98, gradePoint: 4.8),
            point: 4.8,
            included: true,
            explanation: '采用教务系统提供的原始绩点；按 3.0 学分加权',
            weight: 14.4,
            passed: true,
          ),
          (
            id: '1-7',
            grade: _grade(credit: 3, score: 85.5),
            point: 3.55,
            included: true,
            explanation: '按学校五分制公式“成绩 / 10 - 5”换算；按 3.0 学分加权',
            weight: 10.65,
            passed: true,
          ),
          (
            id: '1-8',
            grade: _grade(credit: 0, score: 90),
            point: 4.0,
            included: false,
            explanation: '学分为零或缺失，不计入学分加权统计',
            weight: null,
            passed: true,
          ),
          (
            id: '1-9',
            grade: _grade(credit: 3, scoreText: '通过'),
            point: 0.0,
            included: false,
            explanation: '成绩为文字状态，且没有教务绩点，不计入数值绩点',
            weight: null,
            passed: true,
          ),
          (
            id: '1-10',
            grade: _grade(credit: 3, score: 80, gradePoint: 3.3),
            point: 3.3,
            included: true,
            explanation: '采用教务系统提供的原始绩点；按 3.0 学分加权',
            weight: 9.9,
            passed: true,
          ),
          (
            id: '1-11',
            grade: _grade(credit: 2, score: 60),
            point: 1.0,
            included: true,
            explanation: '按学校五分制公式“成绩 / 10 - 5”换算；按 2.0 学分加权',
            weight: 2.0,
            passed: true,
          ),
          (
            id: '1-12',
            grade: _grade(credit: 3, score: 59.9),
            point: 0.0,
            included: true,
            explanation: '成绩低于 60，按学校五分制公式计为 0；按 3.0 学分加权',
            weight: 0.0,
            passed: false,
          ),
        ];

    for (final item in cases) {
      final explained = explainGradeCalculationOf(item.grade);
      expect(
        effectiveGradePointOf(item.grade),
        closeTo(item.point, 1e-9),
        reason: '${item.id} 有效绩点',
      );
      expect(
        explained['included'],
        item.included,
        reason: '${item.id} included',
      );
      expect(
        explained['explanation'],
        item.explanation,
        reason: '${item.id} 文案',
      );
      if (item.weight == null) {
        expect(explained['weight'], isNull, reason: '${item.id} weight');
      } else {
        expect(
          explained['weight'] as double,
          closeTo(item.weight!, 1e-9),
          reason: '${item.id} weight',
        );
      }
      if (item.passed != null) {
        expect(passedOf(item.grade), item.passed, reason: '${item.id} passed');
      }
    }
  });

  test('统计卡按 2-1~2-6 向量：GPA、加权均分与必修绩点', () {
    final cases =
        <
          ({
            String id,
            List<Map<String, Object?>> grades,
            double totalCredit,
            double earnedCredit,
            double gpa,
            double weightedAverage,
            double requiredGpa,
            double requiredCredit,
            int failedCount,
          })
        >[
          (
            id: '2-1',
            grades: [
              _grade(courseType: '必修', credit: 3, score: 90),
              _grade(courseType: '选修', credit: 2, score: 80),
              _grade(courseType: '必修', credit: 1, score: 50),
              _grade(courseType: '选修', credit: 2, scoreText: '通过'),
              _grade(courseType: '选修', credit: 0, score: 100),
              _grade(courseType: '必修', credit: 2, score: 70, gradePoint: 3.3),
            ],
            totalCredit: 10,
            earnedCredit: 9,
            gpa: 24.6 / 7,
            weightedAverage: 77.5,
            requiredGpa: 18.6 / 5,
            requiredCredit: 5,
            failedCount: 1,
          ),
          (
            id: '2-2',
            grades: [_grade(courseType: '必修', credit: 1, score: 59.9)],
            totalCredit: 1,
            earnedCredit: 0,
            gpa: 0,
            weightedAverage: 59.9,
            requiredGpa: 0,
            requiredCredit: 0,
            failedCount: 1,
          ),
          (
            id: '2-3',
            grades: [
              _grade(courseType: '必修', credit: 2, scoreText: '优秀'),
              _grade(courseType: '选修', credit: 0, score: 100),
            ],
            totalCredit: 2,
            earnedCredit: 2,
            gpa: 0,
            weightedAverage: 0,
            requiredGpa: 0,
            requiredCredit: 0,
            failedCount: 0,
          ),
          (
            id: '2-4',
            grades: [
              _grade(courseType: '必修', credit: 2, score: 60),
              _grade(courseType: '必修', credit: 3, score: 100),
            ],
            totalCredit: 5,
            earnedCredit: 5,
            gpa: 3.4,
            weightedAverage: 84.0,
            requiredGpa: 3.4,
            requiredCredit: 5,
            failedCount: 0,
          ),
          (
            id: '2-5',
            grades: [
              _grade(courseType: '必修', credit: 3, score: 85, gradePoint: 0),
            ],
            totalCredit: 3,
            earnedCredit: 3,
            gpa: 0,
            weightedAverage: 85.0,
            requiredGpa: 0,
            requiredCredit: 0,
            failedCount: 0,
          ),
          (
            id: '2-6',
            grades: [
              _grade(semesterId: 's1', credit: 2, score: 90),
              _grade(semesterId: 's2', credit: 2, score: 70),
            ],
            totalCredit: 4,
            earnedCredit: 4,
            gpa: 3.0,
            weightedAverage: 80.0,
            requiredGpa: 0,
            requiredCredit: 0,
            failedCount: 0,
          ),
        ];

    for (final item in cases) {
      final stats = computeGradeStats(item.grades);
      expect(stats['gpa'] as double, closeTo(item.gpa, 1e-9), reason: item.id);
      expect(
        stats['weightedAverage'] as double,
        closeTo(item.weightedAverage, 1e-9),
        reason: '${item.id} 加权均分',
      );
      expect(
        stats['requiredGpa'] as double,
        closeTo(item.requiredGpa, 1e-9),
        reason: '${item.id} 必修绩点',
      );
      expect(
        stats['requiredCredit'] as double,
        closeTo(item.requiredCredit, 1e-9),
        reason: '${item.id} 必修学分',
      );
      expect(
        stats['totalCredit'] as double,
        closeTo(item.totalCredit, 1e-9),
        reason: '${item.id} 总学分',
      );
      expect(
        stats['earnedCredit'] as double,
        closeTo(item.earnedCredit, 1e-9),
        reason: '${item.id} 已修学分',
      );
      expect(stats['failedCount'], item.failedCount, reason: '${item.id} 门数');
    }
  });

  test('分布分桶按 4-1~4-4 向量', () {
    final cases = <(String, List<double?>, List<int>)>[
      ('4-1', [100, 90, 89.5, 60, 59.9, 0, -1, 101, null], [2, 1, 0, 1, 2, 3]),
      ('4-2', [59.99, 60, 89.99, 90, 100], [2, 1, 0, 1, 1, 0]),
      ('4-3', [-0.01, 100.01, null], [0, 0, 0, 0, 0, 3]),
      ('4-4', <double?>[], [0, 0, 0, 0, 0, 0]),
    ];
    for (final item in cases) {
      final counts = gradeDistributionCounts([
        for (final score in item.$2) _grade(credit: 1, score: score),
      ]);
      expect(
        [
          counts.bucket90,
          counts.bucket80,
          counts.bucket70,
          counts.bucket60,
          counts.bucketFail,
          counts.nonNumeric,
        ],
        item.$3,
        reason: item.$1,
      );
    }
  });

  test('学期趋势按 4-5~4-9 向量分组、过滤与升序', () {
    List<Map<String, Object?>> trendOf(List<Map<String, Object?>> grades) =>
        (computeGradeAnalysis(grades)['trend']! as List)
            .cast<Map<String, Object?>>();

    final skipZeroCredit = trendOf([
      _grade(semesterId: '2026-1', credit: 3, score: 90),
      _grade(semesterId: '2026-1', credit: 1, score: 60),
      _grade(semesterId: '2026-1', credit: 3, scoreText: '通过'),
      _grade(semesterId: '2026-1', credit: 0, score: 100),
      _grade(semesterId: '2026-2', credit: 0, score: 100),
    ]);
    expect(skipZeroCredit.length, 1, reason: '4-5 有效学分 0 的学期跳过');
    expect(skipZeroCredit.single['semesterId'], '2026-1');
    expect(skipZeroCredit.single['count'], 2);
    expect(skipZeroCredit.single['credit'] as double, closeTo(4, 1e-9));
    expect(skipZeroCredit.single['gpa'] as double, closeTo(3.25, 1e-9));
    expect(
      skipZeroCredit.single['weightedAverage'] as double,
      closeTo(82.5, 1e-9),
    );

    final withFailed = trendOf([
      _grade(semesterId: '2026-1', credit: 2, score: 50),
      _grade(semesterId: '2026-1', credit: 3, score: 90),
    ]);
    expect(withFailed.single['count'], 2, reason: '4-6 挂科计入分母与门数');
    expect(withFailed.single['gpa'] as double, closeTo(2.4, 1e-9));
    expect(withFailed.single['weightedAverage'] as double, closeTo(74.0, 1e-9));

    final pointOnly = trendOf([
      _grade(semesterId: '2026-1', credit: 3, gradePoint: 3.0),
      _grade(semesterId: '2026-1', credit: 1, score: 80),
    ]);
    expect(pointOnly.single['count'], 2, reason: '4-7 只有原始绩点也计入');
    expect(pointOnly.single['gpa'] as double, closeTo(3.0, 1e-9));
    expect(pointOnly.single['weightedAverage'] as double, closeTo(80.0, 1e-9));

    final rawPoint = trendOf([
      _grade(semesterId: '2026-1', credit: 2, score: 70, gradePoint: 4.5),
    ]);
    expect(rawPoint.single['gpa'] as double, closeTo(4.5, 1e-9), reason: '4-8');

    final ordered = trendOf([
      _grade(semesterId: '2026-2027-2', credit: 1, score: 80),
      _grade(semesterId: '2025-2026-1', credit: 1, score: 80),
    ]);
    expect(
      [for (final row in ordered) row['semesterId']],
      ['2025-2026-1', '2026-2027-2'],
      reason: '4-9 按 semesterId 升序',
    );
  });
}
