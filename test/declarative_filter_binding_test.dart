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

void main() {
  test('声明式视图解析 toggle valueVar/action、静态 select options 与动作链约束', () {
    final views = DeclarativeViews.parse({
      'schemaVersion': 2,
      'pages': {
        'grades': {
          'title': '成绩',
          'actions': {'filter': 'setFilter', 'scope': 'setScope'},
          'actionFollowUps': {
            'scope': ['filter'],
          },
          'actionReloadOnLoad': ['scope'],
          'root': {
            'type': 'column',
            'children': [
              {
                'type': 'toggle',
                'id': 'onlyFailed',
                'label': '只看不及格',
                'altLabel': '显示全部',
                'valueVar': 'gradeOnlyFailed',
                'action': 'filter',
              },
              {
                'type': 'select',
                'label': '类型',
                'options': ['全部', '必修'],
                'valueField': 'value',
                'labelField': 'label',
                'selected': 'gradeType',
                'action': 'filter',
                'seedField': 'gradeType',
              },
            ],
          },
        },
      },
    });
    final page = views.page('grades')!;
    expect(page.actions['filter'], 'setFilter');
    expect(page.actionFollowUps['scope'], ['filter']);
    expect(page.actionReloadOnLoad, ['scope']);

    // 未声明 actionReloadOnLoad 的旧页面保持默认行为（空列表）。
    final legacy = DeclarativeViews.parse({
      'schemaVersion': 2,
      'pages': {
        'home': {
          'title': '旧页',
          'actions': {'run': 'runFlow'},
          'root': {'type': 'styledText', 'value': 'ok'},
        },
      },
    }).page('home')!;
    expect(legacy.actionReloadOnLoad, isEmpty);
    expect(legacy.actionFollowUps, isEmpty);
  });

  testWidgets('toggle/select/collection 控件写页面变量、debounce 并调用种子动作', (
    tester,
  ) async {
    final calls = <({String action, Map<String, Object?> seed})>[];
    final page = DeclarativeViews.parse({
      'schemaVersion': 2,
      'pages': {
        'grades': {
          'title': '成绩',
          'actions': {'filter': 'setGradeFilters'},
          'root': {
            'type': 'column',
            'children': [
              {
                'type': 'toggle',
                'id': 'onlyFailed',
                'label': '只看不及格',
                'altLabel': '显示全部',
                'valueVar': 'gradeOnlyFailed',
                'action': 'filter',
              },
              {
                'type': 'when',
                'var': 'gradeOnlyFailed',
                'varEquals': true,
                'children': [
                  {'type': 'styledText', 'value': '不及格模式'},
                ],
              },
              {
                'type': 'select',
                'label': '课程类型',
                'options': ['全部', '必修', '体育'],
                'valueField': 'value',
                'labelField': 'label',
                'selected': 'gradeType',
                'action': 'filter',
                'seedField': 'gradeType',
              },
              {
                'type': 'collection',
                'id': 'gradesList',
                'bind': 'gradeFilteredRows',
                'titleField': 'courseName',
                'searchHint': '搜索课程',
                'emptyText': '无结果',
                'localFilterSort': false,
                'searchAction': 'filter',
                'searchVar': 'gradeQuery',
                'debounceMs': 250,
                'sortAction': 'filter',
                'sortVar': 'gradeSort',
                'sortDefaultValue': '',
                'sorts': [
                  {
                    'label': '按成绩',
                    'field': 'score',
                    'numeric': true,
                    'descending': true,
                    'value': 'score',
                  },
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

    var data = <String, Object?>{
      'gradeOnlyFailed': false,
      'gradeType': '全部',
      'gradeQuery': '',
      'gradeSort': '',
      'gradeFilteredRows': [
        {'courseName': '高等数学', 'score': 92},
        {'courseName': '线性代数', 'score': 55},
      ],
    };

    late StateSetter hostSetState;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            hostSetState = setState;
            return DeclarativePage(
              definition: page,
              data: data,
              onSeededAction: (action, seed) async {
                calls.add((action: action, seed: seed));
              },
            );
          },
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('只看不及格'));
    await tester.pump();
    expect(calls.last.action, 'filter');
    expect(calls.last.seed, {'gradeOnlyFailed': true});
    expect(find.text('不及格模式'), findsOneWidget);

    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('体育').last);
    await tester.pump();
    expect(calls.last.seed, {'gradeType': '体育'});

    final beforeSearchCalls = calls.length;
    await tester.enterText(find.byType(TextField), '线性');
    await tester.pump(const Duration(milliseconds: 120));
    expect(calls.length, beforeSearchCalls, reason: 'debounce 窗口内不应立即触发流程');
    await tester.pump(const Duration(milliseconds: 150));
    expect(calls.length, beforeSearchCalls + 1);
    expect(calls.last.seed, {'gradeQuery': '线性'});

    // localFilterSort=false 时输入关键词不裁剪 gradeFilteredRows 的渲染行。
    expect(find.text('高等数学'), findsOneWidget);
    expect(find.text('线性代数'), findsOneWidget);

    await tester.tap(find.byType(PopupMenuButton<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('按成绩').last);
    await tester.pumpAndSettle();
    expect(calls.last.seed, {'gradeSort': 'score'});

    // 外部数据更新后同步覆盖控件状态。
    hostSetState(() {
      data = {
        ...data,
        'gradeOnlyFailed': false,
        'gradeFilteredRows': const [
          {'courseName': '大学英语', 'score': 84},
        ],
      };
    });
    await tester.pump();
    expect(find.text('不及格模式'), findsNothing);
    expect(find.text('大学英语'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ExternalPluginPage 按 actionFollowUps 顺序执行并在学期切换后过滤新范围', (
    tester,
  ) async {
    final manifest = {
      'schemaVersion': 2,
      'id': 'org.demo.gradechain',
      'name': '成绩链演示',
      'description': '合成动作链测试',
      'functionType': 'page',
      'category': 'tools',
      'version': '0.1.0',
      'hostRange': '>=1.6.0 <2.0.0',
      'license': 'MIT',
      'permissions': <Object?>[],
      'dependencies': <Object?>[],
      'entry': {'flows': 'flows.json', 'views': 'views.json'},
      'contributes': [
        {'slot': 'ui.page', 'flow': 'init', 'view': 'grades'},
      ],
    };
    final flows = {
      'schemaVersion': 2,
      'flows': {
        'init': {
          'id': 'init',
          'steps': [
            {
              'id': 'all',
              'op': 'set',
              'value': [
                {'courseName': 'S1及格', 'sem': 's1', 'passed': true},
                {'courseName': 'S1不及格', 'sem': 's1', 'passed': false},
                {'courseName': 'S2及格', 'sem': 's2', 'passed': true},
              ],
              'saveAs': 'allRows',
            },
            {'id': 'ea', 'op': 'emit', 'input': 'allRows', 'saveAs': 'allRows'},
            {
              'id': 'scoped',
              'op': 'filter_list',
              'input': 'allRows',
              'field': 'sem',
              'equals': 's1',
              'saveAs': 'scopedRows',
            },
            {
              'id': 'es',
              'op': 'emit',
              'input': 'scopedRows',
              'saveAs': 'scopedRows',
            },
            {
              'id': 'f',
              'op': 'filter_list',
              'input': 'scopedRows',
              'field': 'passed',
              'equals': true,
              'saveAs': 'shown',
            },
            {'id': 'ef', 'op': 'emit', 'input': 'shown', 'saveAs': 'shown'},
            {
              'id': 's',
              'op': 'set',
              'value': [
                {'value': 's1', 'label': '学期一'},
                {'value': 's2', 'label': '学期二'},
              ],
              'saveAs': 'semOptions',
            },
            {
              'id': 'e1',
              'op': 'emit',
              'input': 'semOptions',
              'saveAs': 'semOptions',
            },
          ],
        },
        'sem': {
          'id': 'sem',
          'steps': [
            {
              'id': 'r1',
              'op': 'emit',
              'input': 'semesterId',
              'saveAs': 'semesterId',
            },
            {
              'id': 'rows',
              'op': 'filter_list',
              'input': 'allRows',
              'field': 'sem',
              'equalsVar': 'semesterId',
              'saveAs': 'scopedRows',
            },
            {
              'id': 'r2',
              'op': 'emit',
              'input': 'scopedRows',
              'saveAs': 'scopedRows',
            },
          ],
        },
        'filter': {
          'id': 'filter',
          'steps': [
            {
              'id': 'f',
              'op': 'filter_list',
              'input': 'scopedRows',
              'field': 'passed',
              'equals': true,
              'saveAs': 'shown',
            },
            {'id': 'e', 'op': 'emit', 'input': 'shown', 'saveAs': 'shown'},
          ],
        },
        'reload': {
          'id': 'reload',
          'steps': [
            {
              'id': 'r',
              'op': 'set',
              'value': [
                {'courseName': '覆盖项'},
              ],
              'saveAs': 'shown',
            },
            {'id': 'e', 'op': 'emit', 'input': 'shown', 'saveAs': 'shown'},
          ],
        },
      },
    };
    final views = {
      'schemaVersion': 2,
      'pages': {
        'grades': {
          'title': '成绩',
          'onLoad': 'init',
          'actions': {'init': 'init', 'scope': 'sem', 'filter': 'filter'},
          'actionFollowUps': {
            'scope': ['filter'],
          },
          'actionReloadOnLoad': <String>[],
          'root': {
            'type': 'column',
            'children': [
              {
                'type': 'select',
                'label': '学期',
                'bind': 'semOptions',
                'valueField': 'value',
                'labelField': 'label',
                'selected': 'semesterId',
                'action': 'scope',
                'seedField': 'semesterId',
              },
              {
                'type': 'collection',
                'id': 'list',
                'bind': 'shown',
                'titleField': 'courseName',
                'emptyText': '空',
                'item': {'type': 'styledText', 'value': '{{courseName}}'},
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
      hostVersion: '1.6.0',
    );
    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: ExternalPluginPage(
            pluginId: plugin.manifest.id,
            viewId: 'grades',
            pluginOverride: plugin,
            grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('S1及格'), findsOneWidget);
    expect(find.text('S1不及格'), findsNothing);
    expect(find.text('覆盖项'), findsNothing);

    // 选中下拉第二项触发 scope -> followUp filter；断言不会触发 reload 覆盖结果。
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('学期二').last);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(find.text('S2及格'), findsOneWidget);
    expect(find.text('S1及格'), findsNothing);
    expect(find.text('S1不及格'), findsNothing);
    expect(find.text('覆盖项'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
