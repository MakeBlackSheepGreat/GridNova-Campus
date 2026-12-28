import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/ui/external_plugin_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('首开 onLoad refresh 会执行 actionFollowUps 并渲染 8 行', (tester) async {
    final manifest = {
      'schemaVersion': 2,
      'id': 'org.demo.onload.chain',
      'name': '首开动作链',
      'description': 'onLoad followUps 回归',
      'functionType': 'page',
      'category': 'tools',
      'version': '0.1.0',
      'hostRange': '>=1.6.0 <2.0.0',
      'license': 'MIT',
      'permissions': <Object?>[],
      'dependencies': <Object?>[],
      'entry': {'flows': 'flows.json', 'views': 'views.json'},
      'contributes': [
        {'slot': 'ui.page', 'flow': 'refresh', 'view': 'grades'},
      ],
    };
    final rows = [
      for (var i = 0; i < 8; i++)
        {'courseName': '课程$i', 'score': i == 0 ? 56 : 80, 'passed': i != 0},
    ];
    final flows = {
      'schemaVersion': 2,
      'flows': {
        'refresh': {
          'id': 'refresh',
          'steps': [
            {'id': 'rows', 'op': 'set', 'value': rows, 'saveAs': 'allRows'},
            {
              'id': 'er',
              'op': 'emit',
              'input': 'allRows',
              'saveAs': 'gradeDegreeRows',
            },
            {
              'id': 'stats',
              'op': 'set',
              'value': '3.65',
              'saveAs': 'statsGpaText',
            },
            {
              'id': 'es',
              'op': 'emit',
              'input': 'statsGpaText',
              'saveAs': 'statsGpaText',
            },
            // refresh 自身先给空结果，模拟设备上「统计已出、明细未过滤」的中间态。
            {
              'id': 'empty',
              'op': 'set',
              'value': <Object?>[],
              'saveAs': 'gradeFilteredRows',
            },
            {
              'id': 'ee',
              'op': 'emit',
              'input': 'gradeFilteredRows',
              'saveAs': 'gradeFilteredRows',
            },
            {
              'id': 'zero',
              'op': 'set',
              'value': 0,
              'saveAs': 'gradeFilteredCount',
            },
            {
              'id': 'ez',
              'op': 'emit',
              'input': 'gradeFilteredCount',
              'saveAs': 'gradeFilteredCount',
            },
            {'id': 'flag', 'op': 'set', 'value': '未筛选', 'saveAs': 'filterRan'},
            {
              'id': 'ef',
              'op': 'emit',
              'input': 'filterRan',
              'saveAs': 'filterRan',
            },
          ],
        },
        'filter': {
          'id': 'filter',
          'steps': [
            {
              'id': 'copy',
              'op': 'append_list',
              'inputs': ['gradeDegreeRows'],
              'saveAs': 'shown',
            },
            {
              'id': 'ec',
              'op': 'emit',
              'input': 'shown',
              'saveAs': 'gradeFilteredRows',
            },
            {
              'id': 'count',
              'op': 'count_list',
              'input': 'shown',
              'saveAs': 'shownCount',
            },
            {
              'id': 'ecn',
              'op': 'emit',
              'input': 'shownCount',
              'saveAs': 'gradeFilteredCount',
            },
            {'id': 'ran', 'op': 'set', 'value': '筛选已执行', 'saveAs': 'filterRan'},
            {
              'id': 'eran',
              'op': 'emit',
              'input': 'filterRan',
              'saveAs': 'filterRan',
            },
          ],
        },
      },
    };
    final views = {
      'schemaVersion': 2,
      'pages': {
        'grades': {
          'title': '成绩',
          'onLoad': 'refresh',
          'actions': {'refresh': 'refresh', 'filter': 'filter'},
          'actionFollowUps': {
            'refresh': ['filter'],
          },
          'root': {
            'type': 'column',
            'children': [
              {'type': 'styledText', 'value': '绩点 {{statsGpaText}}'},
              {'type': 'styledText', 'value': '{{filterRan}}'},
              {
                'type': 'collapsible',
                'title': '成绩明细',
                'subtitle': '共 {{count}} 门',
                'countFrom': 'list',
                'initiallyExpanded': true,
                'children': [
                  {
                    'type': 'collection',
                    'id': 'list',
                    'bind': 'gradeFilteredRows',
                    'titleField': 'courseName',
                    'emptyText': '暂无成绩',
                    'item': {'type': 'styledText', 'value': '{{courseName}}'},
                  },
                ],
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
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();

    expect(find.text('绩点 3.65'), findsOneWidget);
    expect(find.text('筛选已执行'), findsOneWidget);
    expect(find.text('共 8 门'), findsOneWidget);
    expect(find.text('课程0'), findsOneWidget);
    expect(find.text('课程7'), findsOneWidget);
    expect(find.text('暂无成绩'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
