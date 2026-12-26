import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/legacy_vault_view.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_data_snapshot.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

LegacyVaultView _legacy(List<LegacyPlanCourseView> courses) => LegacyVaultView(
  plan: LegacyPlanView(
    courses: courses,
    sourceKey: 'degreeCourses',
    unparsed: 0,
    duplicates: 0,
    gradeMatchedCount: 0,
    gradeMatchedCredit: 0,
    adopted: true,
  ),
);

void main() {
  test('data.read 快照提供中性只读课表数据聚合与列表', () {
    final state = AppState();
    addTearDown(state.dispose);
    final snapshot = buildPluginDataSnapshot(state);
    expect(snapshot['gradeCount'], 0);
    expect(snapshot['examCount'], 0);
    expect(snapshot['courseCount'], 0);
    expect(snapshot['sessionCount'], 0);
    expect(snapshot['gpa'], isA<double>());
    expect(snapshot['weightedAverage'], isA<double>());
    expect(snapshot['grades'], isA<List<Object?>>());
    expect(snapshot['exams'], isA<List<Object?>>());
    expect(snapshot['courses'], isA<List<Object?>>());
    expect(snapshot['sessions'], isA<List<Object?>>());
    expect(snapshot['creditRate'], isA<double>());
    expect(snapshot['creditProgressText'], isA<String>());
    expect(snapshot['hasPlan'], isA<bool>());
    expect(snapshot['calendarEventCount'], 0);
    expect(snapshot['calendarEvents'], isA<List<Object?>>());
    expect(snapshot['planCourseCount'], 0);
    expect(snapshot['completedPlanCourseCount'], 0);
    expect(snapshot['planCourses'], isA<List<Object?>>());
    expect(snapshot['planDegreeCourseCount'], 0);
    expect(snapshot['planDegreeCourses'], isEmpty);
    expect(snapshot['planCourseRowCount'], 0);
    expect(snapshot['planCourseRows'], isEmpty);
    expect(snapshot['planMajorText'], '');
    expect(snapshot['planCollegeText'], '');
    expect(snapshot['planVersionText'], '');
    expect(snapshot['planIssueText'], '');
    expect(snapshot['planFetchedAtText'], '已缓存');
    expect(snapshot['planTotalCredits'], isNull);
    expect(snapshot['planTotalCreditsText'], '—');
    expect(snapshot['requiredGpa'], isA<double>());
    expect(snapshot['requiredGpaText'], isA<String>());
    expect(snapshot['numericGradeCount'], 0);
    expect(snapshot['analysisSummary'], isA<String>());
    expect(snapshot['bucket90Text'], contains('0'));
    expect(snapshot['semesterCount'], 0);
    expect(snapshot['semesters'], isA<List<Object?>>());
    expect(snapshot['planRequirementCount'], 0);
    expect(snapshot['planRequirements'], isA<List<Object?>>());
    expect(snapshot['planRequirementActiveCount'], 0);
    expect(snapshot['planRequirementsActive'], isEmpty);
  });

  test('空库与无方案的旧库返回空学位课数组', () {
    expect(planDegreeCoursesFrom(const LegacyVaultView()), isEmpty);
  });

  test('旧库学位课只输出课程号与课程名的脱敏最小字段', () {
    final rows = planDegreeCoursesFrom(
      _legacy(const [
        LegacyPlanCourseView(
          name: ' 高等数学A[1] ',
          code: ' CS101 ',
          credit: 5,
          hours: 80,
          semester: 1,
          isDegree: true,
        ),
        LegacyPlanCourseView(name: '体育（一）', code: 'PE101', isDegree: false),
        LegacyPlanCourseView(name: '线性代数', code: 'CS201', isDegree: true),
      ]),
    );
    expect(rows.length, 2);
    expect(rows[0], {'courseCode': 'CS101', 'courseName': '高等数学A[1]'});
    expect(rows[1], {'courseCode': 'CS201', 'courseName': '线性代数'});
    expect(rows[0].containsKey('credit'), isFalse);
    expect(rows[0].containsKey('hours'), isFalse);
  });

  test('无课程号、重复行与空课程名都不重复输出', () {
    final rows = planDegreeCoursesFrom(
      _legacy(const [
        LegacyPlanCourseView(name: '体育（二）', isDegree: true),
        LegacyPlanCourseView(name: '体育（二）', isDegree: true),
        LegacyPlanCourseView(name: '  ', code: 'CS999', isDegree: true),
        LegacyPlanCourseView(name: '未标注', code: 'CS888'),
      ]),
    );
    expect(rows.length, 1);
    expect(rows.single, {'courseCode': '', 'courseName': '体育（二）'});
  });

  test('学位课数量有上限，避免大方案撑爆快照', () {
    final rows = planDegreeCoursesFrom(
      _legacy([
        for (var i = 0; i < 2005; i++)
          LegacyPlanCourseView(name: '课程$i', code: 'C$i', isDegree: true),
      ]),
    );
    expect(rows.length, 2000);
  });

  test('方案课程最小投影保留 original 行与字段', () {
    final rows = planCourseRowsFrom(
      _legacy(const [
        LegacyPlanCourseView(
          name: ' 高等数学A[1] ',
          code: ' CS101 ',
          credit: 5,
          semester: 1,
          hours: 80,
          isDegree: true,
        ),
        LegacyPlanCourseView(
          name: '高等数学A[1]',
          code: 'CS101',
          credit: 5,
          semester: 1,
          hours: 80,
          isDegree: true,
        ),
        LegacyPlanCourseView(name: '  ', code: 'SKIP'),
      ]),
    );
    expect(rows.length, 2);
    expect(rows[0], {
      'courseCode': 'CS101',
      'courseName': '高等数学A[1]',
      'credit': 5,
      'semester': 1,
      'hours': 80,
      'isDegree': true,
    });
    expect(rows[1]['courseCode'], 'CS101');
  });

  test('方案课程投影有上限', () {
    final rows = planCourseRowsFrom(
      _legacy([
        for (var i = 0; i < 2005; i++)
          LegacyPlanCourseView(name: '课程$i', code: 'C$i', semester: 1),
      ]),
    );
    expect(rows.length, 2000);
  });
}
