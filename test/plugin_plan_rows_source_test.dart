import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_data_snapshot.dart';

/// 培养方案页的开关变量 `planCourseRows` 原先只从旧保险库 pdfPlan 投影，
/// 声明式导入只写 `planCourses` 从不写 pdfPlan，导致新装/重装用户整页空态。
/// 这里锁住「当前仓库的 planCourses 能产出页面所需行」这条修复。
PlanCourse _course(String name, {String? code, double? credit, String? type,
    String? semester}) =>
    PlanCourse(
      courseName: name,
      courseCode: code,
      credit: credit,
      courseType: type,
      semesterName: semester,
    );

void main() {
  test('当前仓库的培养方案课程能产出页面行', () {
    final rows = planCourseRowsFromRepository([
      _course('高等数学', code: 'C001', credit: 4, type: '学科基础课', semester: '第 1 学期'),
      _course('数据结构', code: 'C002', credit: 3, type: '专业核心课', semester: '第 2 学期'),
    ]);
    expect(rows, hasLength(2));
    expect(rows.first['courseName'], '高等数学');
    expect(rows.first['courseCode'], 'C001');
    expect(rows.first['credit'], 4);
    expect(rows.first['semester'], '第 1 学期');
    expect(rows.first['isDegree'], isFalse);
  });

  test('课程性质含「学位」的课标为学位课', () {
    final courses = [
      _course('数字信号处理', code: 'D001', credit: 3, type: '学位课'),
      _course('体育', code: 'C900', credit: 1, type: '通识课'),
    ];
    final rows = planCourseRowsFromRepository(courses);
    expect(rows.first['isDegree'], isTrue);
    expect(rows.last['isDegree'], isFalse);
    final degree = planDegreeRowsFromRepository(courses);
    expect(degree, hasLength(1));
    expect(degree.single['courseName'], '数字信号处理');
  });

  test('空名与空列表不产生行', () {
    expect(planCourseRowsFromRepository(const []), isEmpty);
    expect(planCourseRowsFromRepository([_course('  ', code: 'X')]), isEmpty);
  });
}
