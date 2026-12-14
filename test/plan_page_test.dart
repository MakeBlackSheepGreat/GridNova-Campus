/// 培养方案页的渲染测试。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:gridnova_campus/school/degree_courses.dart';
import 'package:gridnova_campus/ui/plan_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

void main() {
  testWidgets('有方案时按学期铺开课程', (tester) async {
    final plan = DegreeCoursePlan(
      major: '计算机科学与技术',
      college: '计算机科学与技术学院',
      version: '2024',
      totalCredits: 9,
      allCourses: const [
        DegreeCourse(name: '高等数学B2', credit: 3, semester: 1),
        DegreeCourse(name: '线性代数', credit: 2, semester: 1),
        DegreeCourse(name: '编译原理', credit: 4, semester: 5),
      ],
    );
    DegreeCourseCatalog.replaceForTest([plan]);
    addTearDown(DegreeCourseCatalog.resetForTest);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppState(),
        child: const MaterialApp(home: PlanPage(overrideMajor: '计算机科学与技术')),
      ),
    );
    await tester.pump();

    expect(find.text('计算机科学与技术'), findsOneWidget);
    expect(find.text('第 1 学期'), findsOneWidget);
    expect(find.text('第 5 学期'), findsOneWidget);
    expect(find.text('高等数学B2'), findsOneWidget);
    expect(find.text('编译原理'), findsOneWidget);
  });

  testWidgets('没有方案时给空状态并说明已内置多少份', (tester) async {
    DegreeCourseCatalog.replaceForTest([]);
    addTearDown(DegreeCourseCatalog.resetForTest);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppState(),
        child: const MaterialApp(home: PlanPage(overrideMajor: '不存在的专业')),
      ),
    );
    await tester.pump();

    expect(find.textContaining('没有找到'), findsOneWidget);
  });

  testWidgets('同学期同号近似名称展示原表明细，不合并不同代码或改算学分', (tester) async {
    DegreeCourseCatalog.replaceForTest([
      const DegreeCoursePlan(
        major: '测试',
        allCourses: [
          DegreeCourse(code: 'A', name: '体育—基础', credit: 1, semester: 1),
          DegreeCourse(code: 'A', name: '体育-基础', credit: 0.25, semester: 1),
          DegreeCourse(code: 'B', name: '体育—基础', credit: 1, semester: 1),
        ],
      ),
    ]);
    addTearDown(DegreeCourseCatalog.resetForTest);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppState(),
        child: const MaterialApp(home: PlanPage(overrideMajor: '测试')),
      ),
    );
    expect(find.text('体育—基础'), findsNWidgets(2));
    expect(find.textContaining('原表 2 条'), findsOneWidget);
    expect(find.text('3 条 · 2.25 学分'), findsOneWidget);
  });
}
