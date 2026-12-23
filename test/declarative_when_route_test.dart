import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';

void main() {
  testWidgets('v2 segmented + when 联动切换成绩与考试视图', (tester) async {
    final doc = {
      'schemaVersion': 2,
      'pages': {
        'p': {
          'title': '成绩',
          'root': {
            'type': 'column',
            'children': [
              {
                'type': 'segmented',
                'id': 'gradesSegment',
                'options': ['成绩', '考试'],
                'selected': 0,
              },
              {
                'type': 'when',
                'segment': 'gradesSegment',
                'equals': 0,
                'children': [
                  {'type': 'styledText', 'value': '成绩视图'},
                ],
              },
              {
                'type': 'when',
                'segment': 'gradesSegment',
                'equals': 1,
                'children': [
                  {'type': 'styledText', 'value': '考试视图'},
                ],
              },
            ],
          },
        },
      },
    };
    final page = DeclarativeViews.parse(doc).page('p')!;
    expect(page.routes, isEmpty);
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(definition: page, data: const {}),
      ),
    );
    expect(find.text('成绩视图'), findsOneWidget);
    expect(find.text('考试视图'), findsNothing);
    await tester.tap(find.text('考试'));
    await tester.pump();
    expect(find.text('成绩视图'), findsNothing);
    expect(find.text('考试视图'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('v2 routes 可解析动作到目标页面映射且不执行 flow', () {
    final doc = {
      'schemaVersion': 2,
      'pages': {
        'hub': {
          'title': '综合',
          'routes': {'openCredit': 'credit'},
          'root': {'type': 'button', 'label': '学分进度', 'action': 'openCredit'},
        },
        'credit': {
          'title': '学分进度',
          'root': {'type': 'styledText', 'value': '学分'},
        },
      },
    };
    final views = DeclarativeViews.parse(doc);
    expect(views.page('hub')!.routes['openCredit'], 'credit');
    expect(views.page('hub')!.actions, isEmpty);
    expect(views.page('credit')!.title, '学分进度');
  });
}
