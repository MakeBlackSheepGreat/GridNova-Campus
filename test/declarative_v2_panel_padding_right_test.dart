import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';

Map<String, Object?> _page(Map<String, Object?> root) => {
  'schemaVersion': 2,
  'pages': {
    'main': {'title': '内边距', 'root': root},
  },
};

Map<String, Object?> _panel({
  double padding = 12,
  Object? paddingLeft,
  Object? paddingRight,
}) => {
  'type': 'column',
  'children': [
    {
      'type': 'panel',
      'padding': padding,
      'paddingLeft': ?paddingLeft,
      'paddingRight': ?paddingRight,
      'children': [
        {'type': 'styledText', 'value': '行卡'},
      ],
    },
  ],
};

Future<void> _pump(WidgetTester tester, Map<String, Object?> root) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2F5DA8)),
      ),
      home: DeclarativePage(
        definition: DeclarativeViews.parse(_page(root)).page('main')!,
        data: const {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

EdgeInsets _panelPadding(WidgetTester tester) {
  final container = tester.widget<Container>(
    find.ancestor(of: find.text('行卡'), matching: find.byType(Container)).first,
  );
  return container.padding! as EdgeInsets;
}

void main() {
  test('panel.paddingRight 可选，越界与非数字在解析期拒绝', () {
    final declared = DeclarativeViews.parse(
      _page(_panel(padding: 12, paddingLeft: 14, paddingRight: 12)),
    ).page('main')!;
    final spec =
        ((declared.root as V2ColumnSpec).children.single) as V2PanelSpec;
    expect(spec.paddingLeft, 14);
    expect(spec.paddingRight, 12);

    final undeclared = DeclarativeViews.parse(_page(_panel())).page('main')!;
    final plain =
        ((undeclared.root as V2ColumnSpec).children.single) as V2PanelSpec;
    expect(plain.paddingRight, isNull);

    for (final good in <double>[0, 14, 32]) {
      expect(
        DeclarativeViews.parse(_page(_panel(paddingRight: good))).page('main'),
        isNotNull,
      );
    }
    for (final bad in <Object>[-0.1, 32.1, '14', true, double.nan]) {
      expect(
        () => DeclarativeViews.parse(_page(_panel(paddingRight: bad))),
        throwsA(
          isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'),
        ),
        reason: 'paddingRight=$bad 应被拒绝',
      );
    }
  });

  testWidgets('panel 渲染 fromLTRB(左, 上, 右, 下)，右侧未声明回落 padding', (tester) async {
    await _pump(tester, _panel(padding: 12, paddingLeft: 14, paddingRight: 12));
    expect(_panelPadding(tester), const EdgeInsets.fromLTRB(14, 12, 12, 12));

    // G-52 成绩行卡：左 14 / 右 12 / 上下 12。
    await _pump(tester, _panel(padding: 12, paddingLeft: 14));
    expect(_panelPadding(tester), const EdgeInsets.fromLTRB(14, 12, 12, 12));

    // 未声明左右时保持原有四边等值。
    await _pump(tester, _panel(padding: 16));
    expect(_panelPadding(tester), const EdgeInsets.fromLTRB(16, 16, 16, 16));
  });

  testWidgets('左右不对称时右内距不再被 padding 顶掉（E-24 日期块）', (tester) async {
    await _pump(tester, _panel(padding: 12, paddingLeft: 14, paddingRight: 10));
    final padding = _panelPadding(tester);
    expect(padding.left, 14);
    expect(padding.right, 10);
    expect(padding.right, isNot(padding.left));
  });
}
