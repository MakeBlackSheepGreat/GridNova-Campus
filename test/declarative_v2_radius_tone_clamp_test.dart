import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/ui/widgets/theme_page_kit.dart';

PageDefinition _parseRoot(Map<String, Object?> root) {
  return DeclarativeViews.parse({
    'schemaVersion': 2,
    'pages': {
      'main': {'title': '圆角', 'root': root},
    },
  }).page('main')!;
}

Future<void> _pumpPage(
  WidgetTester tester,
  Map<String, Object?> root,
  ColorScheme scheme, {
  Map<String, Object?> data = const {},
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(colorScheme: scheme),
      home: DeclarativePage(definition: _parseRoot(root), data: data),
    ),
  );
  await tester.pumpAndSettle();
}

Map<String, Object?> _panelNode({double? radius, String label = '面板内容'}) {
  return {
    'type': 'column',
    'children': [
      {
        'type': 'panel',
        'radius': ?radius,
        'children': [
          {'type': 'styledText', 'value': label},
        ],
      },
    ],
  };
}

Map<String, Object?> _collectionNode({double? searchRadius}) {
  return {
    'type': 'column',
    'children': [
      {
        'type': 'collection',
        'id': 'items',
        'bind': 'rows',
        'titleField': 'title',
        'searchHint': '搜索',
        'searchRadius': ?searchRadius,
        'emptyText': '暂无数据',
        'item': {
          'type': 'styledText',
          'value': {'field': 'title'},
        },
      },
    ],
  };
}

BoxDecoration _panelDecoration(WidgetTester tester, String label) {
  final container = tester.widget<Container>(
    find.ancestor(of: find.text(label), matching: find.byType(Container)).first,
  );
  return container.decoration! as BoxDecoration;
}

BorderRadiusGeometry _searchRadius(WidgetTester tester) {
  final decoration = tester
      .widget<TextField>(find.byType(TextField))
      .decoration!;
  return (decoration.enabledBorder as OutlineInputBorder).borderRadius;
}

void main() {
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF2F5DA8));

  test('panel 声明 22 与 30 都在解析期被接受，只保留声明值本身', () {
    for (final declared in [13.0, 22.0, 30.0]) {
      final page = _parseRoot(_panelNode(radius: declared));
      final panel = (page.root as V2ColumnSpec).children.single as V2PanelSpec;
      expect(panel.radius, declared);
    }
    final undeclared = _parseRoot(_panelNode());
    expect(
      ((undeclared.root as V2ColumnSpec).children.single as V2PanelSpec).radius,
      isNull,
    );
    expect(
      () => _parseRoot(_panelNode(radius: 33)),
      throwsA(
        isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'),
      ),
    );
  });

  testWidgets('panel 渲染按声明圆角生效，上限钳制到 G20', (tester) async {
    await _pumpPage(tester, _panelNode(radius: 13), scheme);
    expect(
      _panelDecoration(tester, '面板内容').borderRadius,
      BorderRadius.circular(13),
    );

    await _pumpPage(tester, _panelNode(radius: 30), scheme);
    expect(
      _panelDecoration(tester, '面板内容').borderRadius,
      BorderRadius.circular(kCardRadius),
    );

    await _pumpPage(tester, _panelNode(), scheme);
    expect(
      _panelDecoration(tester, '面板内容').borderRadius,
      BorderRadius.circular(kCardRadius),
    );
  });

  testWidgets('searchRadius 渲染按声明值生效，上限钳制到 G20', (tester) async {
    const data = {
      'rows': [
        {'title': '高等数学'},
      ],
    };
    await _pumpPage(
      tester,
      _collectionNode(searchRadius: 13),
      scheme,
      data: data,
    );
    expect(_searchRadius(tester), BorderRadius.circular(13));

    await _pumpPage(
      tester,
      _collectionNode(searchRadius: 30),
      scheme,
      data: data,
    );
    expect(_searchRadius(tester), BorderRadius.circular(kCardRadius));

    await _pumpPage(tester, _collectionNode(), scheme, data: data);
    expect(_searchRadius(tester), BorderRadius.circular(kCardRadius));
  });

  testWidgets('tone: surface 填充为不透明的 surfaceContainer', (tester) async {
    await _pumpPage(tester, _panelNode(label: 'surface 面板'), scheme);
    final box = _panelDecoration(tester, 'surface 面板');
    expect(box.color, scheme.surfaceContainer);
    expect(box.color!.a, 1.0);
    expect(box.color, isNot(scheme.surfaceContainerLowest));
  });

  testWidgets('tone: card 仍保持 onSurface 8% 混合，不受 surface 口径影响', (tester) async {
    await _pumpPage(tester, {
      'type': 'column',
      'children': [
        {
          'type': 'panel',
          'tone': 'card',
          'children': const [
            {'type': 'styledText', 'value': 'card 面板'},
          ],
        },
      ],
    }, scheme);
    expect(
      _panelDecoration(tester, 'card 面板').color,
      Color.alphaBlend(
        scheme.onSurface.withValues(alpha: 0.08),
        scheme.surface,
      ),
    );
  });

  testWidgets('微型徽标圆角为 kBadgeRadius(4)', (tester) async {
    await _pumpPage(tester, {
      'type': 'column',
      'children': [
        {'type': 'actionRow', 'label': '成绩查询', 'badge': '新', 'action': 'noop'},
      ],
    }, scheme);
    final box = _panelDecoration(tester, '新');
    expect(box.borderRadius, BorderRadius.circular(kBadgeRadius));
    expect(kBadgeRadius, 4);
    expect(kBadgeRadius, isNot(kCardRadius));
  });

  testWidgets('800dp 宽屏下声明式页内容宽度不超过 760，窄屏不受影响', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await _pumpPage(tester, _panelNode(), scheme);
    final wide = tester.getSize(
      find
          .ancestor(of: find.text('面板内容'), matching: find.byType(Container))
          .first,
    );
    expect(wide.width, lessThanOrEqualTo(kDeclarativeContentMaxWidth));
    expect(kDeclarativeContentMaxWidth, 760);
    expect(wide.width, greaterThan(700));
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(400, 900);
    await tester.pumpAndSettle();
    final narrow = tester.getSize(
      find
          .ancestor(of: find.text('面板内容'), matching: find.byType(Container))
          .first,
    );
    // 手机宽度 400 − 左右各 16：限宽不生效，仍按原有内边距铺满。
    expect(narrow.width, 400 - kPagePadding * 2);
  });
}
