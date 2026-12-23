import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_manifest.dart';

Map<String, Object?> _doc(Map<String, Object?> root) => {
  'schemaVersion': 2,
  'pages': {
    'home': {'title': '学分', 'root': root},
  },
};

void main() {
  testWidgets('v2 groupedCollection 切换维度、清空筛选、折叠分组与计数', (tester) async {
    final doc = _doc({
      'type': 'groupedCollection',
      'id': 'creditGroups',
      'bind': 'planCourses',
      'dimensions': [
        {
          'label': '按性质',
          'field': 'natureGroup',
          'order': ['必修', '限选', '任选', '其他'],
          'tones': {'必修': 'accent', '限选': 'success', '任选': 'warning'},
        },
        {
          'label': '按状态',
          'field': 'studyStatus',
          'order': ['已修', '在修', '未修'],
          'tones': {'已修': 'accent', '在修': 'success', '未修': 'warning'},
        },
        {
          'label': '按学期',
          'field': 'semesterGroup',
        },
      ],
      'initialExpanded': ['未修'],
      'sumField': 'credit',
      'emptyText': '这个筛选下没有课程',
      'item': {
        'type': 'column',
        'gap': 2,
        'children': [
          {
            'type': 'wrap',
            'spacing': 5,
            'children': [
              {
                'type': 'styledText',
                'value': {'field': 'courseName'},
                'style': 'tileTitle',
              },
              {
                'type': 'tag',
                'label': {'field': 'courseType'},
                'tone': {'field': 'courseTypeTone'},
              },
              {
                'type': 'tag',
                'label': {'field': 'statusTag'},
                'tone': 'warning',
              },
            ],
          },
          {
            'type': 'styledText',
            'value': '{{planMetaLine}}',
            'style': 'micro',
          },
        ],
      },
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {
            'planCourses': [
              {
                'courseName': 'A 课程',
                'courseType': '必修',
                'courseTypeTone': 'accent',
                'statusTag': '',
                'natureGroup': '必修',
                'studyStatus': '已修',
                'semesterGroup': '2026-2027-1',
                'credit': 3,
                'planMetaLine': '建议 2026-2027-1 · 专业课',
              },
              {
                'courseName': 'B 课程',
                'courseType': '必修',
                'courseTypeTone': 'accent',
                'statusTag': '未修',
                'natureGroup': '必修',
                'studyStatus': '未修',
                'semesterGroup': '2027-2028-1',
                'credit': 2,
                'planMetaLine': '建议 2027-2028-1 · 专业课',
              },
              {
                'courseName': 'C 课程',
                'courseType': '限选',
                'courseTypeTone': 'success',
                'statusTag': '在修',
                'natureGroup': '限选',
                'studyStatus': '在修',
                'semesterGroup': '2026-2027-2',
                'credit': 1.5,
                'planMetaLine': '建议 2026-2027-2 · 专业课',
              },
              {
                'courseName': 'D 课程',
                'courseType': '任选',
                'courseTypeTone': 'success',
                'statusTag': '未修',
                'natureGroup': '任选',
                'studyStatus': '未修',
                'semesterGroup': '未安排',
                'credit': 1,
                'planMetaLine': '专业课',
              },
              {
                'courseName': 'E 课程',
                'courseType': '必修',
                'courseTypeTone': 'accent',
                'statusTag': '未修',
                'natureGroup': '必修',
                'studyStatus': '未修',
                'semesterGroup': '2026-2027-1',
                'credit': 4,
                'planMetaLine': '建议 2026-2027-1 · 专业课',
              },
            ],
          },
        ),
      ),
    );
    expect(find.text('按性质'), findsOneWidget);
    expect(find.text('按状态'), findsOneWidget);
    expect(find.text('按学期'), findsOneWidget);
    expect(find.text('必修'), findsOneWidget);
    expect(find.text('必修 · 3'), findsOneWidget);
    expect(find.text('限选 · 1'), findsOneWidget);
    expect(find.text('任选 · 1'), findsOneWidget);
    expect(find.text('3 门'), findsOneWidget);
    expect(find.text('9.0 分'), findsOneWidget);
    expect(find.text('A 课程'), findsNothing);

    await tester.tap(find.text('必修'));
    await tester.pump();
    expect(find.text('A 课程'), findsOneWidget);
    expect(find.text('B 课程'), findsOneWidget);
    expect(find.text('E 课程'), findsOneWidget);

    await tester.tap(find.text('按状态'));
    await tester.pump();
    expect(find.text('已修 · 1'), findsOneWidget);
    expect(find.text('在修 · 1'), findsOneWidget);
    expect(find.text('未修 · 3'), findsOneWidget);
    expect(find.text('B 课程'), findsOneWidget);
    expect(find.text('C 课程'), findsNothing);

    await tester.tap(find.text('在修 · 1'));
    await tester.pump();
    expect(find.text('在修'), findsOneWidget);
    expect(find.text('未修'), findsNothing);
    expect(find.text('C 课程'), findsNothing);

    await tester.tap(find.text('按学期'));
    await tester.pump();
    expect(find.text('2026-2027-1 · 2'), findsOneWidget);
    expect(find.text('未安排 · 1'), findsOneWidget);
    expect(find.text('B 课程'), findsNothing);
    await tester.tap(find.text('2027-2028-1'));
    await tester.pump();
    expect(find.text('B 课程'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('v2 groupedCollection 空筛选态与解析校验', (tester) async {
    final doc = _doc({
      'type': 'groupedCollection',
      'id': 'emptyGroups',
      'bind': 'planCourses',
      'dimensions': [
        {'label': '按性质', 'field': 'natureGroup'},
      ],
      'sumField': 'credit',
      'emptyText': '这个筛选下没有课程',
      'item': {'type': 'styledText', 'value': {'field': 'courseName'}},
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {'planCourses': <Object?>[]},
        ),
      ),
    );
    expect(find.text('按性质'), findsOneWidget);
    expect(find.text('这个筛选下没有课程'), findsOneWidget);

    final bad = _doc({
      'type': 'groupedCollection',
      'id': 'bad',
      'bind': 'planCourses',
      'dimensions': <Object?>[],
      'sumField': 'credit',
      'item': {'type': 'styledText', 'value': 'x'},
    });
    expect(
      () => DeclarativeViews.parse(bad),
      throwsA(isA<PluginFailure>()),
    );
  });
}
