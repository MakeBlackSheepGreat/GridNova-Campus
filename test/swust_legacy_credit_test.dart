import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/plugins/modules/swust_legacy/credit_model.dart';
import 'package:gridnova_campus/plugins/modules/swust_legacy/swust_general_requirements.dart';

PlanCourse _c(
  String name,
  double credit,
  String type,
  String status, {
  bool inPlan = true,
  String? category,
}) => PlanCourse(
  courseName: name,
  credit: credit,
  courseType: type,
  status: status,
  inPlan: inPlan,
  category: category,
  semesterName: status == '3' ? null : '2026-2027-1',
);

void main() {
  test('归档学分进度模型恢复后总览、通识要求与学期分组计算正确', () {
    final courses = [
      _c('高等数学', 4, '必修', '4'),
      _c('人工智能导论', 2, '选修', '4'),
      _c('大学物理', 3, '必修', '1'),
      _c('程序设计', 2, '必修', '3'),
      _c('艺术鉴赏', 2, '任选', '4', inPlan: false, category: '通识选修'),
      _c('国家安全教育', 1, '必修', '4', inPlan: false, category: '通识必修'),
      _c('校园通识导论', 2, '任选', '4', inPlan: false, category: '通识选修'),
    ];
    final s = CreditSummary.from(courses);
    expect(s.earned, 11);
    expect(s.ongoing, 3);
    expect(s.pending, 2);
    expect(s.requiredTotal, 11);
    expect(s.requiredEarned, 4);
    expect(s.electiveEarned, 2);
    expect(s.electiveTotal, 2);
    expect(s.planEarned, 6);
    expect(s.remaining, 5);
    expect(s.ratio, closeTo(6 / 11, 0.0001));
    final general = evaluateGeneralRequirements(
      swustGeneralRequirements,
      courses,
    );
    expect(general.map((g) => g.name), ['国家安全教育', '美育通识课', '其他任选通识课']);
    expect(general.every((g) => g.satisfied), isTrue);
    expect(general[0].earned, 1);
    expect(general[1].earned, 2);
    final groups = groupBySemester(courses);
    expect(groups.map((g) => g.semester), contains('未安排学期'));
    expect(groups.last.semester, '未安排学期');
    expect(StudyStatus.of(courses[2]), StudyStatus.ongoing);
  });
}
