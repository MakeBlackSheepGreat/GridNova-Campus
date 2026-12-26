import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';

Map<String, Object?> _trialViews() => {
  'schemaVersion': 2,
  'pages': {
    'academics': {
      'title': '成绩',
      'actionReloadOnLoad': <Object?>['refresh'],
      'actions': <String, Object?>{
        'trialGpa': 'gradeInsights',
        'refresh': 'refreshAcademics',
      },
      'root': {
        'type': 'column',
        'children': [
          {
            'type': 'collapsible',
            'title': '成绩明细',
            'subtitle': '共 {{count}} 门',
            'countFrom': 'gradeFilteredRows',
            'initiallyExpanded': true,
            'children': [
              {
                'type': 'collection',
                'id': 'gradesList',
                'bind': 'gradeFilteredRows',
                'titleField': 'courseName',
                'emptyText': '当前筛选条件下暂无成绩',
                'item': {
                  'type': 'styledText',
                  'value': {'field': 'courseName'},
                },
              },
            ],
          },
          {
            'type': 'dialog',
            'label': '预计成绩与目标绩点试算',
            'title': '绩点试算',
            'action': 'trialGpa',
            'confirmLabel': '计算',
            'cancelLabel': '关闭',
            'seed': {'grades': 'gradesInScope'},
            'fields': [
              {
                'name': 'targetGpa',
                'label': '目标绩点（0–5）',
                'default': '3.50',
                'keyboard': 'decimal',
                'min': '0',
                'max': '5',
                'errorText': '请输入有效数字',
                'rangeErrorText': '请检查目标绩点、课程学分和预计分数范围',
              },
              {
                'name': 'projectedCredits',
                'label': '预计课程学分',
                'default': '3',
                'keyboard': 'decimal',
                'min': '0',
                'exclusiveMin': true,
                'errorText': '请输入有效数字',
                'rangeErrorText': '请检查目标绩点、课程学分和预计分数范围',
              },
              {
                'name': 'projectedScore',
                'label': '预计分数（0–100）',
                'default': '85',
                'keyboard': 'decimal',
                'min': '0',
                'max': '100',
                'errorText': '请输入有效数字',
                'rangeErrorText': '请检查目标绩点、课程学分和预计分数范围',
              },
            ],
            'children': [
              {
                'type': 'when',
                'var': 'insightsProjectedLine',
                'varNotEquals': '',
                'children': [
                  {'type': 'styledText', 'value': '{{insightsProjectedLine}}'},
                  {
                    'type': 'when',
                    'var': 'insightsReachableText',
                    'varEquals': '可达',
                    'children': [
                      {'type': 'styledText', 'value': '{{insightsReachLine}}'},
                    ],
                  },
                  {
                    'type': 'when',
                    'var': 'insightsReachableText',
                    'varEquals': '不可达',
                    'children': [
                      {
                        'type': 'styledText',
                        'value': '{{insightsUnreachableLine}}',
                      },
                    ],
                  },
                ],
              },
            ],
          },
        ],
      },
    },
  },
};

PageDefinition _page() =>
    DeclarativeViews.parse(_trialViews()).page('academics')!;

Map<String, Object?> _initialData() {
  final rows = [
    {'courseName': '高数', 'credit': 3, 'score': 80},
    {'courseName': '物理', 'credit': 3, 'score': 55},
    {'courseName': '体育', 'credit': 1, 'gradePoint': 2.5},
    {'courseName': '军训', 'credit': 0, 'score': 95},
    {'courseName': '通识', 'credit': 2, 'scoreText': '通过'},
  ];
  return {
    'grades': rows,
    'gradesInScope': rows,
    'gradeFilteredRows': [
      for (final row in rows.take(3)) {'courseName': row['courseName']},
    ],
    'statsCourseCount': 5,
  };
}

void main() {
  test('试算声明契约：trialGpa→gradeInsights、countFrom 与 actionReloadOnLoad', () {
    final page = _page();
    expect(page.actions['trialGpa'], 'gradeInsights');
    expect(page.actionReloadOnLoad, isNot(contains('trialGpa')));
    final collapsibles = <V2CollapsibleSpec>[];
    void walk(ViewNode node) {
      if (node is V2CollapsibleSpec) collapsibles.add(node);
      if (node is V2ColumnSpec) node.children.forEach(walk);
    }

    walk(page.root);
    expect(collapsibles.single.countFrom, 'gradeFilteredRows');
    expect(collapsibles.single.subtitle?.template, '共 {{count}} 门');
    expect(collapsibles.single.subtitle?.resolve({'count': 3}), '共 3 门');
  });

  testWidgets('G-39/G-40/G-41 试算结果、N 门样本与首开/改输入/失败清空', (tester) async {
    var data = _initialData();
    var calls = 0;
    final seeds = <Map<String, Object?>>[];
    var forceFailure = false;

    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => DeclarativePage(
            definition: _page(),
            data: data,
            onSeededActionChecked: (action, seed) async {
              calls++;
              seeds.add(Map<String, Object?>.from(seed));
              expect(action, 'trialGpa');
              if (forceFailure) return false;
              final grades = (seed['grades'] as List).cast<Map>();
              var creditSum = 0.0;
              var points = 0.0;
              var sample = 0;
              for (final row in grades) {
                final c = (row['credit'] as num?)?.toDouble() ?? 0;
                final s = row['score'] as num?;
                final gp = row['gradePoint'] as num?;
                if (c > 0 && (s != null || gp != null)) {
                  sample++;
                  creditSum += c;
                  final eff = gp ?? (s! < 60 ? 0.0 : s / 10 - 5);
                  points += eff * c;
                }
              }
              final currentGpa = creditSum > 0 ? points / creditSum : 0.0;
              final target = double.parse(seed['targetGpa'] as String);
              final pc = double.parse(seed['projectedCredits'] as String);
              final ps = double.parse(seed['projectedScore'] as String);
              final expectedGp = ps < 60 ? 0.0 : (ps / 10 - 5).clamp(0.0, 5.0);
              final proj =
                  (currentGpa * creditSum + expectedGp * pc) / (creditSum + pc);
              final req =
                  (target * (creditSum + pc) - currentGpa * creditSum) / pc;
              final reachable = req <= 5;
              final reqScore = !reachable
                  ? '不可达'
                  : req <= 0
                  ? '0.0'
                  : req < 1
                  ? '60.0'
                  : (((req + 5) * 10).clamp(0.0, 100.0)).toStringAsFixed(1);
              setState(() {
                data = {
                  ...data,
                  'insightsProjectedLine': '试算后绩点 ${proj.toStringAsFixed(2)}',
                  'insightsReachableText': reachable ? '可达' : '不可达',
                  'insightsReachLine': '达到目标约需 $reqScore 分（按当前$sample门有效成绩计算）',
                  'insightsUnreachableLine': '按输入学分计算，目标超过五分制上限',
                };
              });
              return true;
            },
          ),
        ),
      ),
    );

    expect(find.text('共 3 门'), findsOneWidget);
    expect(find.text('共 5 门'), findsNothing);

    await tester.ensureVisible(find.text('预计成绩与目标绩点试算'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('预计成绩与目标绩点试算'));
    await tester.pumpAndSettle();
    expect(find.textContaining('试算后绩点'), findsNothing);

    await tester.enterText(find.byType(TextField).at(0), '2.0');
    await tester.enterText(find.byType(TextField).at(2), '80');
    await tester.tap(find.text('计算'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(seeds.single['grades'], data['gradesInScope']);
    expect(find.text('试算后绩点 2.05'), findsOneWidget);
    expect(find.text('达到目标约需 78.3 分（按当前3门有效成绩计算）'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '5.0');
    await tester.pumpAndSettle();
    expect(find.text('试算后绩点 2.05'), findsNothing);
    await tester.enterText(find.byType(TextField).at(2), '90');
    await tester.tap(find.text('计算'));
    await tester.pumpAndSettle();
    expect(find.text('试算后绩点 2.35'), findsOneWidget);
    expect(find.text('按输入学分计算，目标超过五分制上限'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'abc');
    await tester.tap(find.text('计算'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('请输入有效数字'), findsOneWidget);
    expect(find.text('试算后绩点 2.35'), findsNothing);

    await tester.enterText(find.byType(TextField).last, '85');
    await tester.enterText(find.byType(TextField).at(1), '0');
    await tester.tap(find.text('计算'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('请检查目标绩点、课程学分和预计分数范围'), findsOneWidget);
    expect(find.textContaining('试算后绩点'), findsNothing);

    await tester.enterText(find.byType(TextField).at(1), '3');
    forceFailure = true;
    await tester.tap(find.text('计算'));
    await tester.pumpAndSettle();
    expect(calls, 3);
    expect(find.textContaining('试算后绩点'), findsNothing);

    await tester.tap(find.widgetWithText(TextButton, '关闭'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('预计成绩与目标绩点试算'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('预计成绩与目标绩点试算'));
    await tester.pumpAndSettle();
    expect(find.text('3.50'), findsOneWidget);
    expect(find.text('85'), findsOneWidget);
    expect(find.textContaining('试算后绩点'), findsNothing);
  });
}
