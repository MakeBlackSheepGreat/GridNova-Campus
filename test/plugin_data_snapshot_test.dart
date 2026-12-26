import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/legacy_vault_view.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/vault.dart';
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

/// 建一个已解锁的隔离保险库，并写入合成成绩。
Future<AppState> _stateWithGrades(List<GradeRecord> grades) async {
  final temp = Directory.systemTemp.createTempSync('snapshot-grades-');
  final state = AppState(
    vault: Vault(directory: temp, keyStore: InMemoryKeyStore()),
  );
  addTearDown(() async {
    state.dispose();
    await temp.delete(recursive: true);
  });
  await state.init();
  await state.createVault();
  state.repository!.document.grades.addAll(grades);
  return state;
}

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

  test('requiredGpa 按 v5.1.1 口径：回退有效绩点、合并 nature、排除零绩点学分', () async {
    final state = await _stateWithGrades(const [
      // 必修、无原始绩点，按公式 3.5 计。
      GradeRecord(
        id: 'g1',
        semesterId: 's1',
        courseName: '高等数学',
        credit: 3,
        score: 85,
        courseType: '必修',
      ),
      // 只有 nature 含「必修」，按公式 4.0 计。
      GradeRecord(
        id: 'g2',
        semesterId: 's1',
        courseName: '大学物理',
        credit: 2,
        score: 90,
        nature: '必修',
      ),
      // 原始绩点 0 的必修挂科：学分不进必修绩点分母。
      GradeRecord(
        id: 'g3',
        semesterId: 's1',
        courseName: '线性代数',
        credit: 4,
        score: 50,
        gradePoint: 0,
        courseType: '必修',
      ),
      // 非必修不参与。
      GradeRecord(
        id: 'g4',
        semesterId: 's1',
        courseName: '体育（一）',
        credit: 1,
        score: 90,
        courseType: '限选',
      ),
    ]);

    final snapshot = buildPluginDataSnapshot(state);
    // (3.5×3 + 4.0×2) / (3+2) = 3.7；旧实现只有显式绩点，会给 0.00。
    expect(snapshot['requiredGpa'] as double, closeTo(3.7, 1e-9));
    expect(snapshot['requiredGpaText'], '3.70');
    // 主统计仍取自 Repository 累计口径：必修与限选一起算，(10.5+8+4)/6。
    expect(snapshot['gpa'] as double, closeTo(3.75, 1e-9));
  });

  test('分布桶把越界分数与文字成绩算作非数值，不计入 90+/<60', () async {
    final state = await _stateWithGrades(const [
      GradeRecord(
        id: 'a',
        semesterId: 's1',
        courseName: 'A',
        credit: 1,
        score: 95,
      ),
      GradeRecord(
        id: 'b',
        semesterId: 's1',
        courseName: 'B',
        credit: 1,
        score: 100,
      ),
      GradeRecord(
        id: 'c',
        semesterId: 's1',
        courseName: 'C',
        credit: 1,
        score: 55,
      ),
      GradeRecord(
        id: 'd',
        semesterId: 's1',
        courseName: 'D',
        credit: 1,
        score: 101,
      ),
      GradeRecord(
        id: 'e',
        semesterId: 's1',
        courseName: 'E',
        credit: 1,
        score: -1,
      ),
      GradeRecord(
        id: 'f',
        semesterId: 's1',
        courseName: 'F',
        credit: 1,
        scoreText: '优秀',
      ),
    ]);

    final snapshot = buildPluginDataSnapshot(state);
    expect(snapshot['bucket90Text'], '90–100 · 2 门');
    expect(snapshot['bucketFailText'], '<60 · 1 门');
    // 101、-1、文字成绩都落在「非数值成绩」，与 v5.1.1 gradeDistribution 同口径。
    expect(snapshot['bucketNonNumericText'], '非数值成绩 · 3 门');
    expect(snapshot['numericGradeCount'], 3);
    expect(snapshot['analysisSummary'], '共 6 门课程 · 3 门有数值成绩');
  });

  test('hasNumericScoreText 仅在分数与原始文字同时存在时为真', () async {
    final state = await _stateWithGrades(const [
      // 纯数值成绩：scoreDisplay 由 score 兜底，基准不追加小字「分」。
      GradeRecord(
        id: 'n',
        semesterId: 's1',
        courseName: '纯数值',
        credit: 2,
        score: 92,
      ),
      // 数值 + 原始文字：基准追加小字「分」。
      GradeRecord(
        id: 't',
        semesterId: 's1',
        courseName: '数值带原文',
        credit: 3,
        score: 78,
        scoreText: '78',
      ),
      // 纯文字成绩：没有百分制分数。
      GradeRecord(
        id: 'w',
        semesterId: 's1',
        courseName: '纯文字',
        credit: 1,
        scoreText: '优秀',
      ),
      // 空成绩：分数与原始文字都缺。
      GradeRecord(id: 'e', semesterId: 's1', courseName: '空成绩', credit: 1),
    ]);

    final snapshot = buildPluginDataSnapshot(state);
    final rows = (snapshot['grades']! as List<Object?>)
        .cast<Map<String, Object?>>();
    final flags = {
      for (final row in rows)
        row['courseName'] as String: row['hasNumericScoreText'],
    };

    expect(flags, {'纯数值': false, '数值带原文': true, '纯文字': false, '空成绩': false});
    expect(flags.values.every((value) => value is bool), isTrue);
  });

  test('creditRatioPercent 按 已修/需修 四舍五入，需修为 0 时给 0', () async {
    Future<int> percentFor(List<PlanCourse> plan) async {
      final state = await _stateWithGrades(const []);
      state.repository!.document.planCourses.addAll(plan);
      final snapshot = buildPluginDataSnapshot(state);
      final value = snapshot['creditRatioPercent'];
      expect(value, isA<int>());
      return value! as int;
    }

    // 37 / 54 = 68.5…%，四舍五入为 69。
    expect(
      await percentFor(const [
        PlanCourse(
          courseName: '计划内已修',
          credit: 37,
          planCredit: 54,
          status: '4',
        ),
      ]),
      69,
    );
    // 40 / 40 刚好 100%。
    expect(
      await percentFor(const [
        PlanCourse(
          courseName: '计划内已修满',
          credit: 40,
          planCredit: 40,
          status: '4',
        ),
      ]),
      100,
    );
    // 已修 20 学分、计划只需 10 学分：原始比例 200%，按 clamp 后的 100% 输出。
    expect(
      await percentFor(const [
        PlanCourse(
          courseName: '超计划已修',
          credit: 20,
          planCredit: 10,
          status: '4',
        ),
      ]),
      100,
    );
    // 计划外课程已修，但计划内总学分为 0：不除零，给 0。
    expect(
      await percentFor(const [
        PlanCourse(courseName: '计划外已修', credit: 10, status: '4', inPlan: false),
      ]),
      0,
    );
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
