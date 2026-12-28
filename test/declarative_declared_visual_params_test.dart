import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/ui/widgets/theme_page_kit.dart';

/// 「声明了但没生效」的视觉参数回归：插件写进视图的 radius 必须在渲染期生效，
/// 未声明时回落各自的缺省值，超上限时钳到全站 G20（kCardRadius = 20）。
///
/// 覆盖 tag（缺省 3）、tap（缺省 0）、collapsible（缺省 G20）三处圆角。
PageDefinition _parseRoot(Map<String, Object?> root) {
  return DeclarativeViews.parse({
    'schemaVersion': 2,
    'pages': {
      'main': {'title': '声明圆角', 'root': root},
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

Map<String, Object?> _tagNode({double? radius, String label = '必修'}) {
  return {
    'type': 'column',
    'children': [
      {'type': 'tag', 'label': label, 'radius': ?radius},
    ],
  };
}

Map<String, Object?> _tapNode({double? radius, String label = '展开明细'}) {
  return {
    'type': 'column',
    'children': [
      {
        'type': 'tap',
        'action': 'noop',
        'radius': ?radius,
        'children': [
          {'type': 'styledText', 'value': label},
        ],
      },
    ],
  };
}

Map<String, Object?> _collapsibleNode({double? radius}) {
  return {
    'type': 'column',
    'children': [
      {
        'type': 'collapsible',
        'title': '本学期成绩',
        'radius': ?radius,
        'children': [
          {'type': 'styledText', 'value': '高等数学 92'},
        ],
      },
    ],
  };
}

Map<String, Object?> _chipsNode() {
  return {
    'type': 'column',
    'children': [
      {
        'type': 'chips',
        'items': ['7:20', '8:00'],
      },
    ],
  };
}

BorderRadiusGeometry _nearestContainerRadius(
  WidgetTester tester,
  String label,
) {
  final container = tester.widget<Container>(
    find.ancestor(of: find.text(label), matching: find.byType(Container)).first,
  );
  return (container.decoration! as BoxDecoration).borderRadius!;
}

BorderRadiusGeometry _inkWellRadius(WidgetTester tester, String label) {
  final inkWell = tester.widget<InkWell>(
    find.ancestor(of: find.text(label), matching: find.byType(InkWell)).first,
  );
  return inkWell.borderRadius!;
}

Matcher _viewInvalid() {
  return throwsA(
    isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'),
  );
}

void main() {
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF2F5DA8));

  test('解析期保留声明值，未声明时各自回落缺省（tag 3 / tap 0 / collapsible null）', () {
    final tagPage = _parseRoot(_tagNode(radius: 4));
    expect(
      ((tagPage.root as V2ColumnSpec).children.single as V2TagSpec).radius,
      4,
    );
    final tagDefault = _parseRoot(_tagNode());
    expect(
      ((tagDefault.root as V2ColumnSpec).children.single as V2TagSpec).radius,
      3,
    );

    final tapPage = _parseRoot(_tapNode(radius: 12));
    expect(
      ((tapPage.root as V2ColumnSpec).children.single as V2TapSpec).radius,
      12,
    );
    final tapDefault = _parseRoot(_tapNode());
    expect(
      ((tapDefault.root as V2ColumnSpec).children.single as V2TapSpec).radius,
      0,
    );

    final collapsiblePage = _parseRoot(_collapsibleNode(radius: 11));
    expect(
      ((collapsiblePage.root as V2ColumnSpec).children.single
              as V2CollapsibleSpec)
          .radius,
      11,
    );
    final collapsibleDefault = _parseRoot(_collapsibleNode());
    expect(
      ((collapsibleDefault.root as V2ColumnSpec).children.single
              as V2CollapsibleSpec)
          .radius,
      isNull,
    );

    // 四个圆角字段同一口径：解析期 0..32，越界拒绝；上限钳制在渲染期。
    for (final root in [
      _tagNode(radius: 33),
      _tapNode(radius: 33),
      _collapsibleNode(radius: 33),
    ]) {
      expect(() => _parseRoot(root), _viewInvalid());
    }
  });

  testWidgets('tag.radius 声明 4 渲染 4、声明 30 钳到 20、未声明用缺省 3', (tester) async {
    await _pumpPage(tester, _tagNode(radius: 4), scheme);
    expect(_nearestContainerRadius(tester, '必修'), BorderRadius.circular(4));

    await _pumpPage(tester, _tagNode(radius: 30), scheme);
    expect(
      _nearestContainerRadius(tester, '必修'),
      BorderRadius.circular(kCardRadius),
    );

    await _pumpPage(tester, _tagNode(), scheme);
    expect(_nearestContainerRadius(tester, '必修'), BorderRadius.circular(3));
    expect(BorderRadius.circular(3), isNot(BorderRadius.circular(kCardRadius)));
  });

  testWidgets('tap.radius 声明 12 渲染 12、声明 30 钳到 20、未声明用缺省 0', (tester) async {
    await _pumpPage(tester, _tapNode(radius: 12), scheme);
    expect(_inkWellRadius(tester, '展开明细'), BorderRadius.circular(12));

    await _pumpPage(tester, _tapNode(radius: 30), scheme);
    expect(_inkWellRadius(tester, '展开明细'), BorderRadius.circular(kCardRadius));

    await _pumpPage(tester, _tapNode(), scheme);
    expect(_inkWellRadius(tester, '展开明细'), BorderRadius.zero);
  });

  testWidgets('collapsible.radius 声明 11 渲染 11、声明 30 钳到 20、未声明回落 G20', (
    tester,
  ) async {
    await _pumpPage(tester, _collapsibleNode(radius: 11), scheme);
    expect(_nearestContainerRadius(tester, '本学期成绩'), BorderRadius.circular(11));
    // 标题热区与卡片同一圆角，避免水波纹溢出到卡片外。
    expect(_inkWellRadius(tester, '本学期成绩'), BorderRadius.circular(11));

    await _pumpPage(tester, _collapsibleNode(radius: 30), scheme);
    expect(
      _nearestContainerRadius(tester, '本学期成绩'),
      BorderRadius.circular(kCardRadius),
    );

    await _pumpPage(tester, _collapsibleNode(), scheme);
    expect(
      _nearestContainerRadius(tester, '本学期成绩'),
      BorderRadius.circular(kCardRadius),
    );
  });

  testWidgets('同一节点改声明值后渲染值随之改变（不需要重新解析页面结构）', (tester) async {
    await _pumpPage(tester, _tagNode(radius: 4), scheme);
    expect(_nearestContainerRadius(tester, '必修'), BorderRadius.circular(4));
    await _pumpPage(tester, _tagNode(radius: 9), scheme);
    expect(_nearestContainerRadius(tester, '必修'), BorderRadius.circular(9));

    await _pumpPage(tester, _tapNode(radius: 6), scheme);
    expect(_inkWellRadius(tester, '展开明细'), BorderRadius.circular(6));
    await _pumpPage(tester, _tapNode(radius: 18), scheme);
    expect(_inkWellRadius(tester, '展开明细'), BorderRadius.circular(18));

    await _pumpPage(tester, _collapsibleNode(radius: 6), scheme);
    expect(_nearestContainerRadius(tester, '本学期成绩'), BorderRadius.circular(6));
    await _pumpPage(tester, _collapsibleNode(radius: 15), scheme);
    expect(_nearestContainerRadius(tester, '本学期成绩'), BorderRadius.circular(15));
  });

  testWidgets('chips 底板恒为 kDecorRadius（协议未提供 radius，刻意不接声明值）', (tester) async {
    await _pumpPage(tester, _chipsNode(), scheme);
    expect(
      _nearestContainerRadius(tester, '7:20'),
      BorderRadius.circular(kDecorRadius),
    );
    expect(kDecorRadius, isNot(kCardRadius));
    expect(
      () => _parseRoot({
        'type': 'chips',
        'items': ['7:20'],
        'radius': 4,
      }),
      _viewInvalid(),
    );
  });
}
