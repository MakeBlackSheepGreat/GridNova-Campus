import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';

/// 成绩明细 8 门：必修 6、限选 1、任选 1；大学物理 56 分不及格。
List<Map<String, Object?>> _grades() => [
  {'courseName': '高等数学', 'courseType': '必修', 'score': 92},
  {'courseName': '线性代数', 'courseType': '必修', 'score': 55},
  {'courseName': '大学英语', 'courseType': '限选', 'score': 84},
  {'courseName': '大学物理', 'courseType': '必修', 'score': 56},
  {'courseName': '数据结构', 'courseType': '必修', 'score': 45},
  {'courseName': '体育（一）', 'courseType': '必修', 'score': 77},
  {'courseName': '概率论', 'courseType': '必修', 'score': 66},
  {'courseName': '程序设计', 'courseType': '任选', 'score': 58},
];

DeclarativePage _page({
  required Map<String, Object?> data,
  String countFrom = '',
}) {
  final views = DeclarativeViews.parse({
    'schemaVersion': 2,
    'pages': {
      'grades': {
        'title': '成绩',
        'root': {
          'type': 'collapsible',
          'title': '成绩明细',
          'subtitle': '共 {{count}} 门',
          'initiallyExpanded': true,
          if (countFrom.isNotEmpty) 'countFrom': countFrom,
          'children': [
            {
              'type': 'collection',
              'id': 'gradesList',
              'bind': 'gradeFilteredRows',
              'titleField': 'courseName',
              'searchHint': '搜索课程',
              'emptyText': '当前筛选条件下暂无成绩',
              'filters': [
                {'label': '必修', 'field': 'courseType', 'value': '必修'},
                {'label': '限选', 'field': 'courseType', 'value': '限选'},
              ],
              'item': {
                'type': 'styledText',
                'value': {'field': 'courseName'},
              },
            },
          ],
        },
      },
    },
  }).page('grades')!;
  return DeclarativePage(definition: views, data: data);
}

Future<void> _openFilter(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(ChoiceChip, label));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('成绩明细标题计数跟随关键词/类型筛选与空结果', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: _page(data: {'gradeFilteredRows': _grades()})),
    );
    await tester.pumpAndSettle();

    expect(find.text('共 8 门'), findsOneWidget);

    // 关键词：只剩大学物理时标题同步为 1 门。
    await tester.enterText(find.byType(TextField), '大学物理');
    await tester.pumpAndSettle();
    expect(find.text('共 1 门'), findsOneWidget);
    // 输入框与列表行各一份。
    expect(find.text('大学物理'), findsNWidgets(2));
    expect(find.text('高等数学'), findsNothing);

    // 清空关键词恢复全部。
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    expect(find.text('共 8 门'), findsOneWidget);

    // 类型筛选：必修 6 门。
    await _openFilter(tester, '必修');
    expect(find.text('共 6 门'), findsOneWidget);
    expect(find.text('大学英语'), findsNothing);
    expect(find.text('程序设计'), findsNothing);

    // 类型 + 关键词无交集：0 门并显示空态。
    await tester.enterText(find.byType(TextField), '不存在');
    await tester.pumpAndSettle();
    expect(find.text('共 0 门'), findsOneWidget);
    expect(find.text('当前筛选条件下暂无成绩'), findsOneWidget);

    // 清空关键词回到 6 门。
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    expect(find.text('共 6 门'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('countFrom 指定集合时标题计数取该集合的过滤后行数', (tester) async {
    final views = DeclarativeViews.parse({
      'schemaVersion': 2,
      'pages': {
        'grades': {
          'title': '成绩',
          'root': {
            'type': 'collapsible',
            'title': '成绩明细',
            'subtitle': '共 {{count}} 门',
            'countFrom': 'second',
            'initiallyExpanded': true,
            'children': [
              {
                'type': 'collection',
                'id': 'first',
                'bind': 'firstRows',
                'titleField': 'courseName',
                'emptyText': '空',
                'item': {
                  'type': 'styledText',
                  'value': {'field': 'courseName'},
                },
              },
              {
                'type': 'collection',
                'id': 'second',
                'bind': 'secondRows',
                'titleField': 'courseName',
                'emptyText': '空',
                'item': {
                  'type': 'styledText',
                  'value': {'field': 'courseName'},
                },
              },
            ],
          },
        },
      },
    }).page('grades')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: views,
          data: {
            'firstRows': [
              {'courseName': '甲'},
            ],
            'secondRows': [
              {'courseName': '乙'},
              {'courseName': '丙'},
              {'courseName': '丁'},
            ],
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('共 3 门'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
