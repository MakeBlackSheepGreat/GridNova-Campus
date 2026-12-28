import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_package_bridge.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_package.dart';

/// 0.1.39 关键声明的最小内联复刻。
///
/// 主仓 CI 不假设被忽略的 `third_party` 插件子仓存在；制品级校验
/// （0.1.38↔0.1.39 差异、目录摘要）在插件仓工具里完成。
Map<String, Object?> _views039() => {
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
            'equals': true,
            'children': [
              {'type': 'styledText', 'value': '绩点、均分和成绩已隐藏'},
            ],
          },
          {
            'type': 'when',
            'toggle': 'hideGrades',
            'equals': false,
            'children': [
              {
                'type': 'collapsible',
                'title': '成绩分析',
                'subtitle': '分布、学期变化与计算口径',
                'children': [
                  {
                    'type': 'when',
                    'var': 'gradeCount',
                    'varEquals': 0,
                    'children': [
                      {'type': 'styledText', 'value': '暂无可计算的数值成绩'},
                    ],
                  },
                ],
              },
              {
                'type': 'button',
                'label': '预计成绩与目标绩点试算',
                'action': 'openGpaTrial',
                'tone': 'warm',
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
  test('0.1.39 制品形态按宿主协议 1.1.0 通过、1.0.0 拒绝，0.1.38 仍兼容', () {
    final pkg = PluginPackage.fromSources(
      manifest: _manifest('0.1.39', '>=1.1.0 <2.0.0'),
      flows: _flows,
      views: _views039(),
    );
    expect(pkg.version, '0.1.39');
    expect(pkg.hostRange, '>=1.1.0 <2.0.0');
    expect(pkg.toExternalPlugin().manifest.hostRange, '>=1.1.0 <2.0.0');

    expect(
      () => PluginPackage.fromSources(
        manifest: _manifest('0.1.39', '>=1.1.0 <2.0.0'),
        flows: _flows,
        views: _views039(),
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
      manifest: _manifest('0.1.38', '>=1.0.0 <2.0.0'),
      flows: _flows,
      views: _views039(),
    );
    expect(previous.version, '0.1.38');
    expect(previous.toExternalPlugin().manifest.version, '0.1.38');
  });

  testWidgets('0.1.39 隐藏成绩联动隐藏成绩分析与试算入口并支持空态原文 G-24', (tester) async {
    final parsed = DeclarativeViews.parse(_views039());
    final academics = parsed.page('academics')!;
    tester.view.physicalSize = const Size(1080, 7200);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final data = <String, Object?>{'gradeCount': 0};
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(definition: academics, data: data),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('成绩分析'), findsOneWidget);
    expect(find.text('预计成绩与目标绩点试算'), findsOneWidget);

    await tester.ensureVisible(find.text('成绩分析'));
    await tester.tap(find.text('成绩分析'));
    await tester.pumpAndSettle();
    expect(find.text('暂无可计算的数值成绩'), findsOneWidget);
    expect(find.text('暂无学期趋势'), findsNothing);

    await tester.ensureVisible(find.text('隐藏成绩'));
    await tester.tap(find.text('隐藏成绩'));
    await tester.pumpAndSettle();
    expect(find.text('成绩分析'), findsNothing);
    expect(find.text('预计成绩与目标绩点试算'), findsNothing);
    expect(find.text('绩点、均分和成绩已隐藏'), findsOneWidget);

    await tester.ensureVisible(find.text('显示成绩'));
    await tester.tap(find.text('显示成绩'));
    await tester.pumpAndSettle();
    expect(find.text('成绩分析'), findsOneWidget);
    expect(find.text('预计成绩与目标绩点试算'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
