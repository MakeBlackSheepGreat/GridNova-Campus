import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_package.dart';

void main() {
  const base = 'third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2';

  test('0.1.39 制品按宿主协议 1.1.0 通过、1.0.0 拒绝且 0.1.38 不变', () async {
    final pkg = await PluginPackage.fromDirectory(Directory('$base/0.1.39'));
    expect(pkg.version, '0.1.39');
    expect(pkg.hostRange, '>=1.1.0 <2.0.0');
    expect(pkg.toExternalPlugin().manifest.hostRange, '>=1.1.0 <2.0.0');

    await expectLater(
      PluginPackage.fromDirectory(
        Directory('$base/0.1.39'),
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

    final manifest38 =
        jsonDecode(File('$base/0.1.38/manifest.json').readAsStringSync())
            as Map<String, Object?>;
    expect(manifest38['version'], '0.1.38');
  });

  testWidgets('0.1.39 隐藏成绩联动隐藏成绩分析与试算入口并支持空态原文 G-24', (tester) async {
    final newViews =
        jsonDecode(File('$base/0.1.39/views.json').readAsStringSync())
            as Map<String, Object?>;
    final parsed = DeclarativeViews.parse(newViews);
    final academics = parsed.page('academics')!;
    tester.view.physicalSize = const Size(1080, 7200);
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
      'gradeCount': 0,
      'anTrend': const <Object?>[],
      'anBucket90': 0,
      'anBucket80': 0,
      'anBucket70': 0,
      'anBucket60': 0,
      'anBucketFail': 0,
      'anNonNumeric': 0,
      'failedGrades': const <Object?>[],
    };
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(definition: academics, data: data),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('成绩分析'), findsOneWidget);
    expect(find.text('预计成绩与目标绩点试算'), findsOneWidget);

    await tester.ensureVisible(find.text('成绩分析'));
    await tester.tap(find.text('成绩分析'));
    await tester.pumpAndSettle();
    expect(find.text('暂无可计算的数值成绩'), findsOneWidget);
    expect(find.text('暂无学期趋势'), findsNothing);

    await tester.ensureVisible(find.text('隐藏成绩'));
    await tester.tap(find.text('隐藏成绩'));
    await tester.pumpAndSettle();
    expect(find.text('成绩分析'), findsNothing);
    expect(find.text('预计成绩与目标绩点试算'), findsNothing);
    expect(find.text('绩点、均分和成绩已隐藏'), findsOneWidget);

    await tester.ensureVisible(find.text('显示成绩'));
    await tester.tap(find.text('显示成绩'));
    await tester.pumpAndSettle();
    expect(find.text('成绩分析'), findsOneWidget);
    expect(find.text('预计成绩与目标绩点试算'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
