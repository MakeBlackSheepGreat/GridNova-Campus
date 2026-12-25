import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_package.dart';

void main() {
  const base = 'third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2';

  test('0.1.40 制品版本、hostRange 与宿主兼容门禁', () async {
    final pkg = await PluginPackage.fromDirectory(Directory('$base/0.1.40'));
    expect(pkg.version, '0.1.40');
    expect(pkg.hostRange, '>=1.1.0 <2.0.0');
    expect(pkg.toExternalPlugin().manifest.hostRange, '>=1.1.0 <2.0.0');

    await expectLater(
      PluginPackage.fromDirectory(
        Directory('$base/0.1.40'),
        hostVersion: '1.0.0',
      ),
      throwsA(
        isA<PluginSdkException>().having(
          (e) => e.code,
          'code',
          'MANIFEST_HOST_INCOMPATIBLE',
        ),
      ),
    );

    final manifest39 =
        jsonDecode(File('$base/0.1.39/manifest.json').readAsStringSync())
            as Map<String, Object?>;
    expect(manifest39['version'], '0.1.39');
  });

  testWidgets('0.1.40 成绩明细折叠标题、隐藏副标题与不及格空态对齐 G-35/G-47/G-48/G-49', (
    tester,
  ) async {
    final newViews =
        jsonDecode(File('$base/0.1.40/views.json').readAsStringSync())
            as Map<String, Object?>;
    final parsed = DeclarativeViews.parse(newViews);
    final academics = parsed.page('academics')!;
    tester.view.physicalSize = const Size(1080, 9600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final data = <String, Object?>{
      'hasAnyExam': false,
      'statsGpaText': '3.40',
      'statsWeightedText': '80.5',
      'statsRequiredGpaText': '3.20',
      'creditRatio': 0.6,
      'creditPlanEarnedText': '30.0',
      'creditRequiredTotalText': '50.0',
      'gradeCount': 2,
      'statsCourseCount': 5,
      'anTrend': const <Object?>[],
      'anBucket90': 1,
      'anBucket80': 1,
      'anBucket70': 0,
      'anBucket60': 0,
      'anBucketFail': 0,
      'anNonNumeric': 0,
      'failedGrades': const <Object?>[],
      'grades': [
        {
          'courseName': '高等数学',
          'courseType': '必修',
          'metaLine': '4 学分 · 绩点 3.5',
          'scoreDisplay': '85',
          'scoreTone': 'success',
          'score': 85,
          'credit': 4,
        },
      ],
    };
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(definition: academics, data: data),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('成绩明细'), findsOneWidget);
    expect(find.text('共 5 门'), findsOneWidget);
    expect(find.text('高等数学'), findsOneWidget);

    // 只看不及格：failedGrades 为空，显示「没有不及格记录」
    await tester.ensureVisible(find.text('只看不及格'));
    await tester.tap(find.text('只看不及格'));
    await tester.pumpAndSettle();
    expect(find.text('没有不及格记录'), findsOneWidget);
    expect(find.text('没有不及格的课程'), findsNothing);

    await tester.ensureVisible(find.text('显示全部'));
    await tester.tap(find.text('显示全部'));
    await tester.pumpAndSettle();

    // 点击折叠卡标题收起明细列表
    await tester.ensureVisible(find.text('成绩明细'));
    await tester.tap(find.text('成绩明细'));
    await tester.pumpAndSettle();
    expect(find.text('高等数学'), findsNothing);

    // 隐藏成绩：标题仍为成绩明细，副标题变为已隐藏，展开显示占位文案
    await tester.ensureVisible(find.text('隐藏成绩'));
    await tester.tap(find.text('隐藏成绩'));
    await tester.pumpAndSettle();
    expect(find.text('成绩明细'), findsOneWidget);
    expect(find.text('已隐藏'), findsOneWidget);
    await tester.tap(find.text('成绩明细'));
    await tester.pumpAndSettle();
    expect(find.text('成绩明细已隐藏'), findsOneWidget);

    // 恢复显示并展开，打开试算弹窗核对 G-35 标签
    await tester.ensureVisible(find.text('显示成绩'));
    await tester.tap(find.text('显示成绩'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('预计成绩与目标绩点试算'));
    await tester.tap(find.text('预计成绩与目标绩点试算'));
    await tester.pumpAndSettle();
    expect(find.text('预计课程学分'), findsOneWidget);
    expect(find.text('预计学分'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
