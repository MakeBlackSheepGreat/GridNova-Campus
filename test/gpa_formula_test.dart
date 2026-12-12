/// 绩点换算必须与学校官方公式一致。
///
/// 《西南科技大学学分绩点计算办法》：
///
///     课程绩点 = (课程成绩 - 60) / 10 + 1   课程成绩 ≥ 60
///               0                          课程成绩 < 60
///
///     学分绩点 = Σ(课程绩点 × 课程学分) / Σ课程学分
///
/// 代码里的写法是 `(成绩 / 10) - 5`，代数上和官方等价：
///   (s - 60)/10 + 1 = (s - 50)/10 = s/10 - 5
/// 但「等价」只是推理，不是证据。这组测试按官方公式逐点验算，
/// 以后改换算逻辑时会立刻红。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';

/// 按官方公式手算，作为测试里的独立参照。
double officialGpa(double score) {
  if (score < 60) return 0;
  return (score - 60) / 10 + 1;
}

GradeRecord rec({double? score, double? gradePoint}) => GradeRecord(
  id: 'g',
  semesterId: 's',
  courseName: '测试课',
  credit: 3,
  score: score,
  gradePoint: gradePoint,
);

void main() {
  group('课程绩点换算对照官方公式', () {
    test('关键点位', () {
      // 满分 → 5.0；及格线 → 1.0；59 → 0。
      const cases = <(double, double)>[
        (100, 5.0),
        (95, 4.5),
        (90, 4.0),
        (85, 3.5),
        (80, 3.0),
        (75, 2.5),
        (70, 2.0),
        (65, 1.5),
        (60, 1.0),
        (59, 0.0),
        (50, 0.0),
        (0, 0.0),
      ];
      for (final (score, want) in cases) {
        final got = rec(score: score.toDouble()).effectiveGradePoint;
        expect(got, closeTo(want, 1e-9), reason: '$score 分应得 $want 绩点，实际 $got');
      }
    });

    test('全区间逐点比对：0~100 每 0.5 分一个字', () {
      var checked = 0;
      for (var s = 0.0; s <= 100.0; s += 0.5) {
        final got = rec(score: s).effectiveGradePoint;
        final want = officialGpa(s);
        expect(got, closeTo(want, 1e-9), reason: '$s 分：代码给 $got，官方公式给 $want');
        checked++;
      }
      expect(checked, greaterThan(150), reason: '覆盖点太少，说明循环写错了');
    });

    test('有教务给的原生绩点时直接用它，不自己算', () {
      // 教务系统可能给 4.8 这种值（五分制），换算是算不出 4.8 的整数分。
      final r = rec(score: 98, gradePoint: 4.8);
      expect(r.effectiveGradePoint, 4.8);
    });

    test('成绩缺失时返回 0，不当成满分也不当成及格', () {
      expect(rec().effectiveGradePoint, 0);
    });
  });

  group('学分绩点 = 按学分加权平均', () {
    test('两门课手算', () {
      // 3 学分 90 分（4.0）+ 2 学分 80 分（3.0）
      // = (4.0×3 + 3.0×2) / 5 = 18/5 = 3.6
      final grades = [
        GradeRecord(
          id: 'a',
          semesterId: 's',
          courseName: 'A',
          credit: 3,
          score: 90,
        ),
        GradeRecord(
          id: 'b',
          semesterId: 's',
          courseName: 'B',
          credit: 2,
          score: 80,
        ),
      ];

      var points = 0.0;
      var credit = 0.0;
      for (final g in grades) {
        points += g.effectiveGradePoint * g.credit!;
        credit += g.credit!;
      }
      expect(points / credit, closeTo(3.6, 1e-9));
    });
  });
}
