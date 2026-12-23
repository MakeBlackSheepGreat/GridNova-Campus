import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_manifest.dart';
import 'package:gridnova_campus/ui/external_plugin_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

Map<String, Object?> _doc(Map<String, Object?> root) => {
  'schemaVersion': 2,
  'pages': {
    'home': {'title': '组件', 'root': root},
  },
};

void main() {
  testWidgets('v2 collection 分组、双字段搜索、动态统计与带参点击', (tester) async {
    final doc = _doc({
      'type': 'collection',
      'id': 'innovationList',
      'bind': 'classes',
      'titleField': 'name',
      'searchFields': ['name', 'body'],
      'searchHint': '搜索班级名称或内容',
      'emptyText': '没有匹配「{{query}}」的班级',
      'groupField': 'host',
      'groupCountTemplate': '{{count}} 个',
      'header': [
        {
          'type': 'styledText',
          'value': '{{count}} 个班 · {{groups}} 个依托单位',
          'style': 'meta',
        },
      ],
      'item': {
        'type': 'tap',
        'action': 'openDetail',
        'seed': {
          'className': 'name',
          'classParagraphs': 'paragraphs',
        },
        'children': [
          {
            'type': 'panel',
            'tone': 'card',
            'radius': 13,
            'children': [
              {
                'type': 'row',
                'alignment': 'start',
                'children': [
                  {
                    'type': 'column',
                    'gap': 4,
                    'children': [
                      {
                        'type': 'styledText',
                        'value': {'field': 'name'},
                        'style': 'cardTitle',
                      },
                      {
                        'type': 'styledText',
                        'value': {'field': 'summary'},
                        'style': 'tiny',
                        'color': 'muted',
                        'maxLines': 2,
                      },
                    ],
                  },
                  {
                    'type': 'icon',
                    'name': 'chevronRight',
                    'size': 18,
                    'tone': 'muted',
                  },
                ],
              },
            ],
          },
        ],
      },
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    String? action;
    Map<String, Object?>? seed;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {
            'classes': [
              {
                'name': '甲班',
                'host': 'B 学院',
                'body': '机器人方向',
                'summary': '甲班简介',
                'paragraphs': [
                  {'title': '一、负责人介绍', 'text': '甲班正文'},
                ],
              },
              {
                'name': '乙班',
                'host': 'A 学院',
                'body': '智能制造方向',
                'summary': '乙班简介',
                'paragraphs': [
                  {'title': '', 'text': '乙班正文'},
                ],
              },
              {
                'name': '丙班',
                'host': 'B 学院',
                'body': '交互设计方向',
                'summary': '丙班简介',
                'paragraphs': [],
              },
              {
                'name': '丁班',
                'host': 'A 学院',
                'body': '材料交叉方向',
                'summary': '丁班简介',
                'paragraphs': [],
              },
            ],
          },
          onSeededAction: (value, values) async {
            action = value;
            seed = values;
          },
        ),
      ),
    );
    expect(find.text('4 个班 · 2 个依托单位'), findsOneWidget);
    final aTop = tester.getTopLeft(find.text('A 学院')).dy;
    final bTop = tester.getTopLeft(find.text('B 学院')).dy;
    expect(aTop, lessThan(bTop));
    expect(
      tester.getTopLeft(find.text('乙班')).dy,
      lessThan(tester.getTopLeft(find.text('丁班')).dy),
    );
    expect(
      tester.getTopLeft(find.text('甲班')).dy,
      lessThan(tester.getTopLeft(find.text('丙班')).dy),
    );

    await tester.enterText(find.byType(TextField), '机器人');
    await tester.pump();
    expect(find.text('甲班'), findsOneWidget);
    expect(find.text('乙班'), findsNothing);
    expect(find.text('1 个班 · 1 个依托单位'), findsOneWidget);
    expect(find.text('B 学院'), findsOneWidget);

    await tester.tap(find.text('甲班'));
    await tester.pump();
    expect(action, 'openDetail');
    expect(seed!['className'], '甲班');
    expect((seed!['classParagraphs'] as List).single, {
      'title': '一、负责人介绍',
      'text': '甲班正文',
    });

    await tester.enterText(find.byType(TextField), '不存在的班');
    await tester.pump();
    expect(find.text('没有匹配「不存在的班」的班级'), findsOneWidget);
    expect(find.text('0 个班 · 0 个依托单位'), findsOneWidget);

    await tester.tap(find.byTooltip('清空搜索'));
    await tester.pump();
    expect(find.text('4 个班 · 2 个依托单位'), findsOneWidget);
    expect(find.text('乙班'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('v2 paragraphs 渲染小标题竖条正文层级与空态', (tester) async {
    final doc = _doc({
      'type': 'paragraphs',
      'bind': 'paragraphs',
      'emptyText': '暂无班级介绍',
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {
            'paragraphs': [
              {'title': '一、负责人介绍', 'text': '第一段正文'},
              {'title': '', 'text': '独立正文'},
            ],
          },
        ),
      ),
    );
    final heading = tester.widget<Text>(find.text('一、负责人介绍'));
    expect(heading.style?.fontSize, 14);
    expect(heading.style?.fontWeight, FontWeight.w700);
    final body = tester.widget<Text>(find.text('第一段正文'));
    expect(body.style?.fontSize, 13);
    expect(body.style?.height, 1.75);
    expect(find.text('独立正文'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(definition: page, data: const {'paragraphs': []}),
      ),
    );
    expect(find.text('暂无班级介绍'), findsOneWidget);
  });

  testWidgets('v2 页面标题支持模板且 AppBar 返回走内部路由', (tester) async {
    final doc = {
      'schemaVersion': 2,
      'pages': {
        'detail': {
          'title': '{{className}}',
          'titleSize': 16,
          'routes': {'back': 'list'},
          'root': {'type': 'styledText', 'value': '班级详情正文'},
        },
      },
    };
    final page = DeclarativeViews.parse(doc).page('detail')!;
    final actions = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {'className': '智能机器人创新实践班'},
          onAction: actions.add,
        ),
      ),
    );
    expect(find.text('智能机器人创新实践班'), findsOneWidget);
    final appBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(appBar.titleTextStyle?.fontSize, 16);
    await tester.tap(find.byType(BackButton));
    expect(actions, ['back']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ExternalPluginPage 点击列表项携带段落路由到详情并返回', (tester) async {
    final manifest = {
      'schemaVersion': 2,
      'id': 'org.demo.innovation',
      'name': '创新班演示',
      'description': '测试带参路由',
      'functionType': 'page',
      'category': 'campus',
      'version': '0.1.0',
      'hostRange': '>=1.0.0 <2.0.0',
      'license': 'MIT',
      'permissions': <Object?>[],
      'dependencies': <Object?>[],
      'entry': {'flows': 'flows.json', 'views': 'views.json'},
      'contributes': [
        {'slot': 'ui.page', 'flow': 'load', 'view': 'list'},
      ],
    };
    final flows = {
      'schemaVersion': 2,
      'flows': {
        'load': {
          'id': 'load',
          'steps': [
            {
              'id': 'seed',
              'op': 'set',
              'saveAs': 'classes',
              'value': [
                {
                  'name': '甲班',
                  'host': 'A 学院',
                  'summary': '甲班简介',
                  'paragraphs': [
                    {'title': '一、负责人介绍', 'text': '甲班正文'},
                  ],
                },
                {
                  'name': '乙班',
                  'host': 'B 学院',
                  'summary': '乙班简介',
                  'paragraphs': [
                    {'title': '', 'text': '乙班正文'},
                  ],
                },
              ],
            },
            {
              'id': 'emit',
              'op': 'emit',
              'input': 'classes',
              'saveAs': 'classes',
            },
          ],
        },
      },
    };
    final views = {
      'schemaVersion': 2,
      'pages': {
        'list': {
          'title': '创新实践班',
          'onLoad': 'load',
          'actions': {'load': 'load'},
          'routes': {'openDetail': 'detail'},
          'root': {
            'type': 'collection',
            'id': 'list',
            'bind': 'classes',
            'titleField': 'name',
            'searchHint': '搜索',
            'emptyText': '空',
            'groupField': 'host',
            'item': {
              'type': 'tap',
              'action': 'openDetail',
              'seed': {
                'className': 'name',
                'classParagraphs': 'paragraphs',
              },
              'children': [
                {
                  'type': 'styledText',
                  'value': {'field': 'name'},
                },
              ],
            },
          },
        },
        'detail': {
          'title': '{{className}}',
          'routes': {'back': 'list'},
          'root': {
            'type': 'paragraphs',
            'bind': 'classParagraphs',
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
            pluginId: 'org.demo.innovation',
            viewId: 'list',
            pluginOverride: plugin,
            grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('甲班'), findsOneWidget);
    expect(find.text('乙班'), findsOneWidget);
    await tester.tap(find.text('甲班'));
    await tester.pumpAndSettle();
    expect(find.text('一、负责人介绍'), findsOneWidget);
    expect(find.text('甲班正文'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('乙班'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('v2 link 支持静默失败且其他节点拒绝未知字段', () {
    final silent = _doc({
      'type': 'link',
      'label': '招生简章',
      'url': 'https://example.com/notice',
      'reportFailure': false,
      'variant': 'card',
      'icon': 'description',
      'subtitle': '历年招生简章',
    });
    final page = DeclarativeViews.parse(silent).page('home')!;
    final node = page.root as V2LinkSpec;
    expect(node.reportFailure, isFalse);
    expect(node.variant, 'card');
    expect(node.icon, 'description');
    expect(node.subtitle?.literal, '历年招生简章');

    final silentDefault = DeclarativeViews.parse(
      _doc({
        'type': 'link',
        'label': '默认提示',
        'url': 'https://example.com',
      }),
    ).page('home')!.root as V2LinkSpec;
    expect(silentDefault.reportFailure, isTrue);

    final bad = _doc({
      'type': 'link',
      'label': '坏字段',
      'url': 'https://example.com',
      'reportFailure': 'no',
    });
    expect(
      () => DeclarativeViews.parse(bad),
      throwsA(isA<PluginFailure>()),
    );
  });
}
