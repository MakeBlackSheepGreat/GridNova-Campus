import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_manifest.dart';

Map<String, Object?> _doc({int version = 2}) => {
  'schemaVersion': version,
  'pages': {
    'grades': {
      'title': '成绩',
      'root': {
        'type': 'column',
        'gap': 12,
        'children': [
          {
            'type': 'segmented',
            'id': 'segment',
            'options': ['成绩', '考试'],
            'selected': 0,
          },
          {
            'type': 'panel',
            'tone': 'warm',
            'children': [
              {
                'type': 'styledText',
                'value': '全部修读记录',
                'style': 'title',
                'color': 'warm',
              },
              {
                'type': 'metric',
                'label': '平均学分绩点',
                'value': '3.50',
                'caption': '满分 5.0',
                'tone': 'warm',
              },
              {
                'type': 'progress',
                'value': 0.07,
                'label': '学分进度 7%',
                'trailing': '14.0 / 193.5',
                'tone': 'warm',
              },
              {'type': 'badge', 'label': '必修', 'tone': 'warm'},
            ],
          },
          {
            'type': 'collapsible',
            'title': '成绩分析',
            'subtitle': '分布、学期变化与计算口径',
            'children': [
              {'type': 'styledText', 'value': '成绩分布明细'},
            ],
          },
          {
            'type': 'button',
            'label': '预计成绩与目标绩点试算',
            'action': 'openCalculator',
            'tone': 'warm',
          },
        ],
      },
    },
  },
};

Matcher _fails(String code) =>
    throwsA(isA<PluginFailure>().having((e) => e.code, 'code', code));

void main() {
  test('v2 富视图可解析布局、指标、进度、徽标、分段、折叠与按钮', () {
    final views = DeclarativeViews.parse(_doc());
    final page = views.page('grades')!;
    expect(page.title, '成绩');
    final root = page.root as V2ColumnSpec;
    expect(root.children.length, 4);
    expect(root.children[0], isA<V2SegmentedSpec>());
    final panel = root.children[1] as V2PanelSpec;
    expect(panel.tone, 'warm');
    expect(
      panel.children.whereType<V2MetricSpec>().single.value.literal,
      '3.50',
    );
    expect(panel.children.whereType<V2ProgressSpec>().single.value, 0.07);
    expect((root.children[2] as V2CollapsibleSpec).initiallyExpanded, isFalse);
    expect((root.children[3] as V2ButtonSpec).action, 'openCalculator');
  });

  test('v1 保持严格，不接受 v2 节点或错误枚举', () {
    expect(
      () => DeclarativeViews.parse(_doc(version: 1)),
      _fails('VIEW_TYPE_UNSUPPORTED'),
    );
    final bad = _doc();
    (((bad['pages'] as Map)['grades'] as Map)['root'] as Map)['children'] = [
      {
        'type': 'panel',
        'tone': 'neon',
        'children': [
          {'type': 'divider'},
        ],
      },
    ];
    expect(() => DeclarativeViews.parse(bad), _fails('VIEW_INVALID'));
    final badProgress = _doc();
    (((badProgress['pages'] as Map)['grades'] as Map)['root']
        as Map)['children'] = [
      {'type': 'progress', 'value': 1.2},
    ];
    expect(() => DeclarativeViews.parse(badProgress), _fails('VIEW_INVALID'));
  });

  testWidgets('v2 页面可渲染并交互：折叠区、分段栏与动作回调', (tester) async {
    final page = DeclarativeViews.parse(_doc()).page('grades')!;
    String? action;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {},
          onAction: (value) => action = value,
        ),
      ),
    );
    expect(find.text('成绩'), findsWidgets);
    expect(find.text('3.50'), findsOneWidget);
    expect(find.text('14.0 / 193.5'), findsOneWidget);
    expect(find.text('成绩分布明细'), findsNothing);
    await tester.tap(find.text('成绩分析'));
    await tester.pumpAndSettle();
    expect(find.text('成绩分布明细'), findsOneWidget);
    await tester.tap(find.text('考试').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('预计成绩与目标绩点试算'));
    expect(action, 'openCalculator');
    expect(tester.takeException(), isNull);
  });
}
