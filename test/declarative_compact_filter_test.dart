import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/contracts/host_version.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

Map<String, Object?> _page(Map<String, Object?> root) => {
  'schemaVersion': 2,
  'pages': {
    'main': {'title': '成绩', 'root': root},
  },
};

Future<void> _pump(
  WidgetTester tester,
  Map<String, Object?> root, {
  Map<String, Object?> data = const {},
  void Function(String, Map<String, Object?>)? onSeeded,
  double width = 360,
}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF4C8DFF)),
      ),
      home: DeclarativePage(
        definition: DeclarativeViews.parse(_page(root)).page('main')!,
        data: data,
        onSeededAction: (action, seed) async {
          onSeeded?.call(action, seed);
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('协议 1.19.0 紧凑控件字段可选且非法值被拒绝', () {
    final page = DeclarativeViews.parse(
      _page({
        'type': 'column',
        'children': [
          {
            'type': 'select',
            'compact': true,
            'icon': 'event',
            'options': ['全部修读记录', '第一学期'],
            'valueField': 'value',
            'labelField': 'label',
            'selected': 'scope',
            'seedField': 'scope',
          },
          {
            'type': 'toggle',
            'id': 'failed',
            'label': '只看不及格',
            'valueVar': 'onlyFailed',
            'icon': 'errorOutline',
          },
          {
            'type': 'collapsible',
            'title': '成绩明细',
            'flat': true,
            'collectionSortFor': 'gradesList',
            'children': [
              {
                'type': 'collection',
                'id': 'gradesList',
                'bind': 'rows',
                'emptyText': '无',
                'item': {'type': 'styledText', 'value': '{{courseName}}'},
              },
            ],
          },
        ],
      }),
    );
    expect(page.page('main'), isNotNull);
    expect(kHostProtocolVersion, isNotEmpty);

    for (final bad in [
      {
        'type': 'select',
        'compact': 'yes',
        'options': ['a'],
      },
      {
        'type': 'select',
        'compact': true,
        'icon': 'notAnIcon',
        'options': ['a'],
      },
      {'type': 'toggle', 'id': 't', 'label': 'l', 'icon': 'badIcon'},
      {'type': 'collapsible', 'title': 't', 'flat': 'yes'},
      {'type': 'collapsible', 'title': 't', 'collectionSortFor': '1bad'},
    ]) {
      final fixed = <String, Object?>{
        'valueField': 'value',
        'labelField': 'label',
        'selected': 's',
        'seedField': 's',
        'children': <Object?>[],
        ...bad,
      };
      expect(
        () => DeclarativeViews.parse(_page(fixed)),
        throwsA(isA<PluginFailure>()),
      );
    }
  });

  testWidgets('未设置新参数时 select 保留浮动标签、toggle 保留原眼睛图标', (tester) async {
    await _pump(tester, {
      'type': 'column',
      'children': [
        {
          'type': 'select',
          'label': '课程类型',
          'options': ['全部', '必修'],
          'valueField': 'value',
          'labelField': 'label',
          'selected': 'gradeType',
          'seedField': 'gradeType',
        },
        {'type': 'toggle', 'id': 'hide', 'label': '隐藏成绩'},
      ],
    });

    expect(find.text('课程类型'), findsOneWidget);
    expect(find.byType(InputDecorator), findsOneWidget);
    expect(find.byType(TextButton), findsOneWidget);
  });

  testWidgets('compact select 无浮动标签且长学期名在 320dp 不换行溢出', (tester) async {
    final calls = <Map<String, Object?>>[];
    await _pump(
      tester,
      {
        'type': 'row',
        'flex': [1, 0],
        'children': [
          {
            'type': 'select',
            'compact': true,
            'icon': 'event',
            'options': ['全部修读记录', '2026-2027学年第一学期'],
            'valueField': 'value',
            'labelField': 'label',
            'selected': 'gradeSemesterScope',
            'seedField': 'gradeSemesterScope',
            'action': 'setGradeSemester',
          },
          {'type': 'toggle', 'id': 'hide', 'label': '隐藏成绩', 'iconOnly': true},
        ],
      },
      data: {'gradeSemesterScope': '2026-2027学年第一学期'},
      onSeeded: (_, seed) => calls.add(seed),
      width: 320,
    );

    expect(find.byType(InputDecorator), findsNothing);
    expect(find.byIcon(Icons.event_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('全部修读记录').last);
    await tester.pumpAndSettle();
    expect(calls, [
      {'gradeSemesterScope': '全部修读记录'},
    ]);
  });

  testWidgets('toggle.icon 方块开关可切换并通过 valueVar 派发动作', (tester) async {
    final seeds = <Map<String, Object?>>[];
    await _pump(
      tester,
      {
        'type': 'toggle',
        'id': 'gradeOnlyFailed',
        'label': '只看不及格',
        'altLabel': '显示全部',
        'valueVar': 'gradeOnlyFailed',
        'action': 'setGradeFilters',
        'icon': 'errorOutline',
      },
      data: {'gradeOnlyFailed': false},
      onSeeded: (action, seed) {
        if (action == 'setGradeFilters') seeds.add(seed);
      },
    );

    expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
    await tester.tap(find.byType(InkWell));
    await tester.pump();
    expect(seeds.single['gradeOnlyFailed'], isTrue);
  });

  testWidgets('searchTrailing 与搜索框同一行，flat 折叠区在标题行渲染排序并共享状态', (tester) async {
    final seeds = <Map<String, Object?>>[];
    await _pump(
      tester,
      {
        'type': 'column',
        'children': [
          {
            'type': 'collapsible',
            'title': '成绩明细',
            'subtitle': '{{count}}',
            'initiallyExpanded': true,
            'flat': true,
            'countFrom': 'gradesList',
            'collectionSortFor': 'gradesList',
            'children': [
              {
                'type': 'collection',
                'id': 'gradesList',
                'bind': 'gradeFilteredRows',
                'titleField': 'courseName',
                'emptyText': '空',
                'searchHint': '搜索课程',
                'localFilterSort': false,
                'searchAction': 'setGradeFilters',
                'searchVar': 'gradeQuery',
                'sortAction': 'setGradeFilters',
                'hideSortMenu': true,
                'sortVar': 'gradeSort',
                'sortAccentActive': true,
                'sortInactiveText': '排序',
                'sortMenuIcon': 'swapVert',
                'sorts': [
                  {'label': '按学分', 'field': 'credit', 'value': 'credit'},
                ],
                'searchTrailing': [
                  {
                    'type': 'select',
                    'label': '课程类型',
                    'compact': true,
                    'options': ['全部', '必修'],
                    'valueField': 'value',
                    'labelField': 'label',
                    'selected': 'gradeType',
                    'action': 'setGradeFilters',
                    'seedField': 'gradeType',
                  },
                  {
                    'type': 'toggle',
                    'id': 'gradeOnlyFailed',
                    'label': '只看不及格',
                    'valueVar': 'gradeOnlyFailed',
                    'icon': 'errorOutline',
                  },
                ],
                'item': {
                  'type': 'styledText',
                  'value': {'field': 'courseName'},
                },
              },
            ],
          },
        ],
      },
      data: {
        'gradeFilteredRows': [
          {'courseName': '高数', 'credit': 4},
        ],
        'gradeType': '全部',
        'gradeOnlyFailed': false,
      },
      onSeeded: (_, seed) => seeds.add(seed),
      width: 360,
    );

    final searchTop = tester.getTopLeft(find.byType(TextField)).dy;
    final toggleRect = tester.getRect(
      find.ancestor(
        of: find.byIcon(Icons.error_outline_rounded),
        matching: find.byType(InkWell),
      ),
    );
    expect((toggleRect.center.dy - searchTop - 17).abs(), lessThan(16));

    await tester.tap(find.text('排序'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('按学分').last);
    await tester.pumpAndSettle();
    expect(seeds.last['gradeSort'], 'credit');
    expect(find.text('按学分'), findsOneWidget);
  });
}
