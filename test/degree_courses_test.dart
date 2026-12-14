/// 学位课认定。
///
/// 重点验证一件事：**没有官方名单时不能瞎标。**
/// 以前按「必修」推断，结果几乎所有必修课都带「学位」标签。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/school/degree_courses.dart';

GradeRecord g(String name, {String? code, String? type}) => GradeRecord(
  id: 'g-$name',
  semesterId: '2026-2027-1',
  courseName: name,
  courseCode: code,
  courseType: type ?? '必修',
);

void main() {
  group('没有名单时一律不标', () {
    test('空目录 → 必修课也不算学位课', () {
      final cat = DegreeCourseCatalog.fromPlans(const []);
      expect(cat.isEmpty, isTrue);
      expect(cat.isDegreeCourse(g('高等数学A[1]')), isFalse);
      expect(cat.isDegreeCourse(g('数据结构', type: '必修')), isFalse);
    });
  });

  group('有名单时按名单匹配', () {
    final cat = DegreeCourseCatalog.fromPlans(const [
      DegreeCoursePlan(
        major: '软件工程',
        college: '计算机科学与技术学院',
        version: '2024',
        courses: [
          DegreeCourse(code: 'CS1101', name: '高等数学A[1]', credit: 5),
          DegreeCourse(name: '数据结构', credit: 4),
        ],
      ),
    ]);

    test('按课程名命中', () {
      expect(cat.isDegreeCourse(g('数据结构')), isTrue);
    });

    test('按课程代码命中', () {
      expect(cat.isDegreeCourse(g('高等数学A[1]', code: 'CS9999')), isFalse);
      expect(cat.isDegreeCourse(g('高数（改名了）', code: 'CS1101')), isTrue);
    });

    test('名字里的空格不影响 —— PDF 里常写成「高等数学 A[1]」', () {
      expect(cat.isDegreeCourse(g('高等数学 A[1]')), isTrue);
      expect(cat.isDegreeCourse(g('高等数学A[1]')), isTrue);
    });

    test('全角空格也不影响', () {
      expect(cat.isDegreeCourse(g('数据\u3000结构')), isTrue);
    });

    test('不在名单里的必修课不标', () {
      expect(cat.isDegreeCourse(g('体育与健康')), isFalse);
      expect(cat.isDegreeCourse(g('大学生心理健康教育')), isFalse);
    });

    test('名单里的课即使教务标成选修也认', () {
      expect(cat.isDegreeCourse(g('数据结构', type: '选修')), isTrue);
    });
  });

  group('JSON 往返', () {
    test('解析产物能读回', () {
      final plan = DegreeCoursePlan.fromJson({
        'major': '计算机科学与技术',
        'college': '计算机科学与技术学院',
        'version': '2024',
        'degreeCourses': [
          {'code': 'CS1101', 'name': '高等数学A[1]', 'credit': 5.0},
          {'name': '数据结构'},
        ],
      });
      expect(plan.major, '计算机科学与技术');
      expect(plan.version, '2024');
      expect(plan.courses.length, 2);
      expect(plan.courses.first.code, 'CS1101');
      expect(plan.courses.first.credit, 5.0);
      expect(plan.courses[1].code, isNull);
    });
  });
}
