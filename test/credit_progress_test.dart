/// 学分进度计算的测试。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/school/degree_courses.dart';

GradeRecord grade(String name, {String? code, double? credit}) => GradeRecord(
  id: name,
  semesterId: '2024-2025-1',
  courseName: name,
  courseCode: code,
  credit: credit,
);

DegreeCoursePlan plan({
  String major = '计算机科学与技术',
  double? total = 10,
  List<DegreeCourse>? courses,
}) => DegreeCoursePlan(
  major: major,
  version: '2024',
  totalCredits: total,
  allCourses:
      courses ??
      const [
        DegreeCourse(code: 'MY220010', name: '思想道德与法治', credit: 3),
        DegreeCourse(code: 'LX240032', name: '高等数学B2', credit: 3),
        DegreeCourse(code: 'JK240140', name: '编译原理', credit: 3),
        DegreeCourse(code: 'JK240280', name: '毕业设计', credit: 1),
      ],
);

void main() {
  group('planFor', () {
    test('专业名完全一致能命中', () {
      final cat = DegreeCourseCatalog.fromPlans([plan()]);
      expect(cat.planFor('计算机科学与技术')?.major, '计算机科学与技术');
    });

    test('双向包含也能命中，取名字最长的那个', () {
      final cat = DegreeCourseCatalog.fromPlans([
        plan(major: '计算机'),
        plan(major: '计算机科学与技术'),
      ]);
      expect(cat.planFor('计算机科学与技术')?.major, '计算机科学与技术');
    });

    test('空白差异不影响匹配', () {
      final cat = DegreeCourseCatalog.fromPlans([plan(major: '计算机 科学 与技术')]);
      expect(cat.planFor('计算机科学与技术'), isNotNull);
    });

    test('对不上返回 null', () {
      final cat = DegreeCourseCatalog.fromPlans([plan()]);
      expect(cat.planFor('汉语言文学'), isNull);
      expect(cat.planFor(null), isNull);
    });
  });

  group('computeProgress', () {
    test('按代码匹配，算出已修和剩余', () {
      final p = plan();
      final got = computeProgress(p, [
        grade('思想道德与法治', code: 'MY220010', credit: 3),
        grade('编译原理', code: 'JK240140', credit: 3),
      ]);
      expect(got.earnedCredits, 6);
      expect(got.completed.length, 2);
      expect(got.remaining.length, 2);
      expect(got.missingCredits, 4);
      expect(got.ratio, closeTo(0.6, 1e-9));
    });

    test('没有课程代码时按名字匹配', () {
      final got = computeProgress(plan(), [grade('高等数学B2')]);
      expect(got.earnedCredits, 3);
    });

    test('名字里的空格和全角空格不影响匹配', () {
      final got = computeProgress(plan(), [grade('高等数学 B2')]);
      expect(got.earnedCredits, 3);
    });

    test('对不上方案的课记到 unknown，不算已修', () {
      final got = computeProgress(plan(), [
        grade('高等数学B2', code: 'LX240032'),
        grade('某门选修课'),
      ]);
      expect(got.earnedCredits, 3);
      expect(got.unknown, ['某门选修课']);
    });

    test('全部修完时缺额为 0，比例封顶 1', () {
      final got = computeProgress(plan(), [
        grade('思想道德与法治', code: 'MY220010'),
        grade('高等数学B2', code: 'LX240032'),
        grade('编译原理', code: 'JK240140'),
        grade('毕业设计', code: 'JK240280'),
      ]);
      expect(got.missingCredits, 0);
      expect(got.ratio, 1.0);
    });

    test('没有总学分时比例和缺额为 null', () {
      final got = computeProgress(plan(total: null), [
        grade('编译原理', code: 'JK240140'),
      ]);
      expect(got.requiredCredits, isNull);
      expect(got.ratio, isNull);
      expect(got.missingCredits, isNull);
      expect(got.earnedCredits, 3);
    });
  });

  group('bySemester', () {
    test('按学期分组，没学期的课不进组', () {
      final p = DegreeCoursePlan(
        major: 'x',
        allCourses: const [
          DegreeCourse(name: 'a', semester: 1),
          DegreeCourse(name: 'b', semester: 1),
          DegreeCourse(name: 'c', semester: 2),
          DegreeCourse(name: 'd'),
        ],
      );
      final m = p.bySemester;
      expect(m[1]?.length, 2);
      expect(m[2]?.length, 1);
      expect(m.values.expand((e) => e).length, 3);
    });
  });
}
