import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_package_bridge.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_package.dart';

/// 0.1.40 关键声明的最小内联复刻。
///
/// 主仓 CI 不假设被忽略的 `third_party` 插件子仓存在；制品级校验
/// （0.1.39↔0.1.40 差异、目录摘要）在插件仓工具里完成。
Map<String, Object?> _views040() => {
  'schemaVersion': 2,
  'pages': {
    'academics': {
      'title': '成绩',
      'root': {
        'type': 'column',
        'gap': 8,
        'children': [
          {
            'type': 'toggle',
            'id': 'hideGrades',
            'label': '隐藏成绩',
            'altLabel': '显示成绩',
          },
          {
            'type': 'when',
            'toggle': 'hideGrades',
            'equals': false,
            'children': [
              {
                'type': 'toggle',
                'id': 'onlyFailed',
                'label': '只看不及格',
                'altLabel': '显示全部',
              },
              {
                'type': 'when',
                'toggle': 'onlyFailed',
                'equals': true,
                'children': [
                  {
                    'type': 'collapsible',
                    'title': '成绩明细',
                    'subtitle': '共 {{statsCourseCount}} 门',
                    'initiallyExpanded': true,
                    'children': [
                      {
                        'type': 'collection',
                        'bind': 'failedGrades',
                        'emptyText': '没有不及格记录',
                        'titleField': 'courseName',
                        'item': {
                          'type': 'styledText',
                          'value': '{{courseName}}',
                        },
                      },
                    ],
                  },
                ],
              },
              {
                'type': 'when',
                'toggle': 'onlyFailed',
                'equals': false,
                'children': [
                  {
                    'type': 'collapsible',
                    'title': '成绩明细',
                    'subtitle': '共 {{statsCourseCount}} 门',
                    'initiallyExpanded': true,
                    'children': [
                      {
                        'type': 'collection',
                        'bind': 'grades',
                        'emptyText': '暂无成绩',
                        'titleField': 'courseName',
                        'item': {
                          'type': 'styledText',
                          'value': '{{courseName}}',
                        },
                      },
                    ],
                  },
                ],
              },
              {
                'type': 'dialog',
                'label': '预计成绩与目标绩点试算',
                'title': '绩点试算',
                'action': 'openGpaTrial',
                'fields': [
                  {'name': 'targetGpa', 'label': '目标绩点（0–5）'},
                  {'name': 'projectedCredits', 'label': '预计课程学分'},
                  {'name': 'projectedScore', 'label': '预计分数（0–100）'},
                ],
                'children': [
                  {'type': 'styledText', 'value': '试算结果'},
                ],
              },
            ],
          },
          {
            'type': 'when',
            'toggle': 'hideGrades',
            'equals': true,
            'children': [
              {
                'type': 'collapsible',
                'title': '成绩明细',
                'subtitle': '已隐藏',
                'children': [
                  {'type': 'styledText', 'value': '成绩明细已隐藏'},
                ],
              },
            ],
          },
        ],
      },
    },
  },
};

Map<String, Object?> _manifest(String version, String hostRange) => {
  'schemaVersion': 1,
  'id': 'cn.swust.campus-v2',
  'name': '校本助手 v2',
  'version': version,
  'hostRange': hostRange,
  'license': 'MIT',
  'permissions': <Object?>[],
  'dependencies': <Object?>[],
  'entry': {'flows': 'flows.json', 'views': 'views.json'},
  'contributes': [
    {
      'slot': 'ui.navTab',
      'flow': 'preview',
      'view': 'academics',
      'id': 'v2-academics',
      'label': '成绩',
      'icon': 'school',
      'order': 20,
    },
  ],
};

const _flows = {
  'schemaVersion': 2,
  'flows': {
    'preview': {
      'id': 'preview',
      'steps': [
        {'id': 'seed', 'op': 'set', 'value': 'ready', 'saveAs': 'status'},
      ],
    },
  },
};

void main() {
  test('0.1.40 制品形态、hostRange 与宿主兼容门禁，0.1.39 仍兼容', () {
    final pkg = PluginPackage.fromSources(
      manifest: _manifest('0.1.40', '>=1.1.0 <2.0.0'),
      flows: _flows,
      views: _views040(),
    );
    expect(pkg.version, '0.1.40');
    expect(pkg.hostRange, '>=1.1.0 <2.0.0');
    expect(pkg.toExternalPlugin().manifest.hostRange, '>=1.1.0 <2.0.0');

    expect(
      () => PluginPackage.fromSources(
        manifest: _manifest('0.1.40', '>=1.1.0 <2.0.0'),
        flows: _flows,
        views: _views040(),
        hostVersion: '1.0.0',
      ),
      throwsA(
        isA<PluginSdkException>().having(
          (e) => e.code,
          'code',
          'MANIFEST_HOST_INCOMPATIBLE',
        ),
      ),
    );

    final previous = PluginPackage.fromSources(
      manifest: _manifest('0.1.39', '>=1.1.0 <2.0.0'),
      flows: _flows,
      views: _views040(),
    );
    expect(previous.version, '0.1.39');
    expect(previous.toExternalPlugin().manifest.version, '0.1.39');
  });

  testWidgets('0.1.40 成绩明细折叠标题、隐藏副标题与不及格空态对齐 G-35/G-47/G-48/G-49', (
    tester,
  ) async {
    final parsed = DeclarativeViews.parse(_views040());
    final academics = parsed.page('academics')!;
    tester.view.physicalSize = const Size(1080, 9600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final data = <String, Object?>{
      'statsCourseCount': 5,
      'failedGrades': const <Object?>[],
      'grades': [
        {'courseName': '高等数学'},
      ],
    };
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(definition: academics, data: data),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('成绩明细'), findsOneWidget);
    expect(find.text('共 5 门'), findsOneWidget);
    expect(find.text('高等数学'), findsOneWidget);

    await tester.ensureVisible(find.text('只看不及格'));
    await tester.tap(find.text('只看不及格'));
    await tester.pumpAndSettle();
    expect(find.text('没有不及格记录'), findsOneWidget);
    expect(find.text('没有不及格的课程'), findsNothing);

    await tester.ensureVisible(find.text('显示全部'));
    await tester.tap(find.text('显示全部'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('成绩明细'));
    await tester.tap(find.text('成绩明细'));
    await tester.pumpAndSettle();
    expect(find.text('高等数学'), findsNothing);

    await tester.ensureVisible(find.text('隐藏成绩'));
    await tester.tap(find.text('隐藏成绩'));
    await tester.pumpAndSettle();
    expect(find.text('成绩明细'), findsOneWidget);
    expect(find.text('已隐藏'), findsOneWidget);
    await tester.tap(find.text('成绩明细'));
    await tester.pumpAndSettle();
    expect(find.text('成绩明细已隐藏'), findsOneWidget);

    await tester.ensureVisible(find.text('显示成绩'));
    await tester.tap(find.text('显示成绩'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('预计成绩与目标绩点试算'));
    await tester.tap(find.text('预计成绩与目标绩点试算'));
    await tester.pumpAndSettle();
    expect(find.text('预计课程学分'), findsOneWidget);
    expect(find.text('预计学分'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
