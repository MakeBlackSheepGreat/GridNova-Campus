import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/ui/external_plugin_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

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

  testWidgets('v2 页面按钮动作执行插件只读 flow，并把输出合并回页面数据', (tester) async {
    final manifest = {
      'schemaVersion': 2,
      'id': 'org.demo.actions',
      'name': '动作演示插件',
      'description': '测试页面动作',
      'functionType': 'page',
      'category': 'tools',
      'version': '0.1.0',
      'hostRange': '>=1.0.0 <2.0.0',
      'license': 'MIT',
      'permissions': <Object?>[],
      'dependencies': <Object?>[],
      'entry': {'flows': 'flows.json', 'views': 'views.json'},
      'contributes': [
        {'slot': 'ui.page', 'flow': 'preview', 'view': 'actpage'},
      ],
    };
    final flows = {
      'schemaVersion': 2,
      'flows': {
        'preview': {
          'id': 'preview',
          'steps': [
            {'id': 'seed', 'op': 'set', 'value': 'ready', 'saveAs': 'status'},
          ],
        },
        'calc': {
          'id': 'calc',
          'steps': [
            {'id': 'compute', 'op': 'set', 'value': '42', 'saveAs': 'sum'},
            {'id': 'publish', 'op': 'emit', 'input': 'sum', 'saveAs': 'sum'},
          ],
        },
      },
    };
    final views = {
      'schemaVersion': 2,
      'pages': {
        'actpage': {
          'title': '动作页',
          'actions': {'calc': 'calc'},
          'root': {
            'type': 'column',
            'children': [
              {
                'type': 'styledText',
                'value': {'field': 'sum'},
                'style': 'headline',
              },
              {
                'type': 'button',
                'label': '开始计算',
                'action': 'calc',
                'tone': 'warm',
              },
            ],
          },
        },
      },
    };
    final plugin = ExternalPlugin.fromJson(
      manifestSource: jsonEncode(manifest),
      flowsSource: jsonEncode(flows),
      viewsSource: jsonEncode(views),
    );
    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: ExternalPluginPage(
            pluginId: 'org.demo.actions',
            viewId: 'actpage',
            pluginOverride: plugin,
            grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('开始计算'), findsOneWidget);
    expect(find.text('42'), findsNothing);
    await tester.tap(find.text('开始计算'));
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('42'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('v2 页面动作支持动态 prompt 输入并回填 emit 输出', (tester) async {
    final manifest = {
      'schemaVersion': 2,
      'id': 'org.demo.prompt',
      'name': '输入演示插件',
      'description': '测试页面输入动作',
      'functionType': 'page',
      'category': 'tools',
      'version': '0.1.0',
      'hostRange': '>=1.0.0 <2.0.0',
      'license': 'MIT',
      'permissions': <Object?>[],
      'dependencies': <Object?>[],
      'entry': {'flows': 'flows.json', 'views': 'views.json'},
      'contributes': [
        {'slot': 'ui.page', 'flow': 'preview', 'view': 'askpage'},
      ],
    };
    final flows = {
      'schemaVersion': 2,
      'flows': {
        'preview': {
          'id': 'preview',
          'steps': [
            {'id': 'seed', 'op': 'set', 'value': 'ready', 'saveAs': 'status'},
          ],
        },
        'echo': {
          'id': 'echo',
          'steps': [
            {
              'id': 'ask',
              'op': 'prompt',
              'fields': [
                {
                  'name': 'username',
                  'label': '姓名',
                  'kind': 'text',
                  'secret': false,
                },
              ],
            },
            {
              'id': 'publish',
              'op': 'emit',
              'input': 'username',
              'saveAs': 'greeting',
            },
          ],
        },
      },
    };
    final views = {
      'schemaVersion': 2,
      'pages': {
        'askpage': {
          'title': '输入页',
          'actions': {'echo': 'echo'},
          'root': {
            'type': 'column',
            'children': [
              {
                'type': 'styledText',
                'value': {'field': 'greeting'},
                'style': 'headline',
              },
              {'type': 'button', 'label': '输入姓名', 'action': 'echo'},
            ],
          },
        },
      },
    };
    final plugin = ExternalPlugin.fromJson(
      manifestSource: jsonEncode(manifest),
      flowsSource: jsonEncode(flows),
      viewsSource: jsonEncode(views),
    );
    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: ExternalPluginPage(
            pluginId: 'org.demo.prompt',
            viewId: 'askpage',
            pluginOverride: plugin,
            grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('输入姓名'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('填写插件所需信息'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '测试同学');
    await tester.tap(find.widgetWithText(FilledButton, '继续'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('测试同学'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('v2 progress 支持绑定顶层数值字段并限制在 0..1', (tester) async {
    final doc = {
      'schemaVersion': 2,
      'pages': {
        'p': {
          'title': '进度',
          'root': {
            'type': 'progress',
            'value': {'field': 'creditRate'},
            'label': {'field': 'creditText'},
          },
        },
      },
    };
    final page = DeclarativeViews.parse(doc).page('p')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {'creditRate': 0.35, 'creditText': '进度 35%'},
        ),
      ),
    );
    expect(find.text('进度 35%'), findsOneWidget);
    final indicator = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(indicator.value, 0.35);
  });
}
