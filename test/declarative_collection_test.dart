import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';

void main() {
  testWidgets('v2 collection 可搜索、按字段筛选并逐行渲染模板', (tester) async {
    final doc = {
      'schemaVersion': 2,
      'pages': {
        'grades': {
          'title': '成绩',
          'root': {
            'type': 'collection',
            'id': 'gradesList',
            'bind': 'grades',
            'titleField': 'courseName',
            'searchHint': '搜索课程',
            'emptyText': '还没有成绩数据',
            'filters': [
              {'label': '必修', 'field': 'courseType', 'value': '必修'},
            ],
            'sorts': [
              {
                'label': '分数从高到低',
                'field': 'score',
                'numeric': true,
                'descending': true,
              },
            ],
            'item': {
              'type': 'panel',
              'children': [
                {
                  'type': 'styledText',
                  'value': {'field': 'courseName'},
                  'style': 'subtitle',
                },
                {
                  'type': 'badge',
                  'label': {'field': 'scoreText'},
                  'tone': 'warm',
                },
              ],
            },
          },
        },
      },
    };
    final page = DeclarativeViews.parse(doc).page('grades')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {
            'grades': [
              {
                'courseName': '高等数学',
                'courseType': '必修',
                'score': 88,
                'scoreText': '88',
              },
              {
                'courseName': '大学体育',
                'courseType': '体育',
                'score': 92,
                'scoreText': '92',
              },
            ],
          },
        ),
      ),
    );
    expect(find.text('高等数学'), findsOneWidget);
    expect(find.text('大学体育'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '体育');
    await tester.pump();
    expect(find.text('大学体育'), findsOneWidget);
    expect(find.text('高等数学'), findsNothing);
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pump();
    await tester.tap(find.widgetWithText(ChoiceChip, '必修'));
    await tester.pump();
    expect(find.text('高等数学'), findsOneWidget);
    expect(find.text('大学体育'), findsNothing);
    await tester.tap(find.byType(PopupMenuButton<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('分数从高到低').last);
    await tester.pumpAndSettle();
    expect(find.text('高等数学'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
