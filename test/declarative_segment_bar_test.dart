import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

PageDefinition _parseRoot(Map<String, Object?> root) {
  return DeclarativeViews.parse({
    'schemaVersion': 2,
    'pages': {
      'main': {'title': '学分', 'root': root},
    },
  }).page('main')!;
}

Future<void> _pumpPage(
  WidgetTester tester,
  Map<String, Object?> root, {
  Map<String, Object?> data = const {},
  ColorScheme? scheme,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: scheme == null ? null : ThemeData(colorScheme: scheme),
      home: DeclarativePage(definition: _parseRoot(root), data: data),
    ),
  );
  await tester.pumpAndSettle();
}

List<Map<String, Object?>> _segmentItem(
  List<String> fields, {
  List<String>? tones,
}) {
  return [
    for (var i = 0; i < fields.length; i++)
      {
        'value': {'field': fields[i]},
        if (tones != null) 'tone': tones[i],
      },
  ];
}

int? _segmentFlex(WidgetTester tester, int index) {
  final segment = find.byKey(ValueKey('segmentBar-$index'));
  if (segment.evaluate().isEmpty) return null;
  return tester
      .widget<Expanded>(
        find.ancestor(of: segment, matching: find.byType(Expanded)).first,
      )
      .flex;
}

void main() {
  test('segmentBar 缺省高度与段色，非法声明被拒绝', () {
    final root = {
      'type': 'segmentBar',
      'items': _segmentItem(['requiredEarnedRate', 'requiredPendingRate']),
    };
    expect(_parseRoot(root).root, isNotNull);

    final cases = <Map<String, Object?>>[
      {'type': 'segmentBar', 'items': const []},
      {
        'type': 'segmentBar',
        'items': [
          for (var i = 0; i < 9; i++) {'value': 0.1},
        ],
      },
      {
        'type': 'segmentBar',
        'items': [
          {'value': 0.4, 'label': '必修'},
        ],
      },
      {
        'type': 'segmentBar',
        'items': [
          {'value': 0.4, 'tone': 'brandOrange'},
        ],
      },
      {
        'type': 'segmentBar',
        'height': 40,
        'items': [
          {'value': 0.4},
        ],
      },
      {
        'type': 'segmentBar',
        'items': [
          {
            'value': {'field': 5},
          },
        ],
      },
      {
        'type': 'segmentBar',
        'items': [
          {'value': const <String>[]},
        ],
      },
    ];
    for (final bad in cases) {
      expect(
        () => _parseRoot(bad),
        throwsA(
          isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'),
        ),
        reason: '$bad 应被拒绝',
      );
    }
  });

  testWidgets('segmentBar 四段按 value*1000 取整分配 flex 并保持段序', (tester) async {
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF2F5DA8));
    await _pumpPage(
      tester,
      {
        'type': 'segmentBar',
        'items': _segmentItem(
          [
            'requiredEarned',
            'requiredPending',
            'electiveEarned',
            'electivePending',
          ],
          tones: ['primary', 'neutral', 'hero', 'danger'],
        ),
      },
      data: const {
        'requiredEarned': 0.32,
        'requiredPending': 0.18,
        'electiveEarned': 0.24,
        'electivePending': 0.26,
      },
      scheme: scheme,
    );

    expect(
      [for (var i = 0; i < 4; i++) _segmentFlex(tester, i)],
      [320, 180, 240, 260],
    );
    expect(find.byKey(const ValueKey('segmentBar-empty')), findsNothing);
    for (var i = 0; i < 4; i++) {
      final container = tester.widget<Container>(
        find.byKey(ValueKey('segmentBar-$i')),
      );
      expect(container.color, isNotNull);
      expect(tester.getSize(find.byKey(ValueKey('segmentBar-$i'))).height, 10);
    }
    expect(
      tester
          .widget<Container>(find.byKey(const ValueKey('segmentBar-0')))
          .color,
      scheme.primary,
    );
    expect(
      tester
          .widget<Container>(find.byKey(const ValueKey('segmentBar-1')))
          .color,
      scheme.onSurfaceVariant,
    );
    expect(
      tester
          .widget<Container>(find.byKey(const ValueKey('segmentBar-2')))
          .color,
      scheme.onPrimaryContainer,
    );
    expect(
      tester
          .widget<Container>(find.byKey(const ValueKey('segmentBar-3')))
          .color,
      scheme.error,
    );
  });

  testWidgets('segmentBar 段色随 Theme.colorScheme 变化且可覆盖高度', (tester) async {
    final root = {
      'type': 'segmentBar',
      'height': 16,
      'items': _segmentItem(['a', 'b'], tones: ['success', 'warning']),
    };
    final seedA = ColorScheme.fromSeed(seedColor: const Color(0xFF2F5DA8));
    final seedB = ColorScheme.fromSeed(
      seedColor: const Color(0xFF2E8B57),
      brightness: Brightness.dark,
    );

    await _pumpPage(
      tester,
      root,
      data: const {'a': 0.5, 'b': 0.5},
      scheme: seedA,
    );
    final lightColors = [
      tester
          .widget<Container>(find.byKey(const ValueKey('segmentBar-0')))
          .color,
      tester
          .widget<Container>(find.byKey(const ValueKey('segmentBar-1')))
          .color,
    ];
    expect(
      tester.getSize(find.byKey(const ValueKey('segmentBar-0'))).height,
      16,
    );

    await _pumpPage(
      tester,
      root,
      data: const {'a': 0.5, 'b': 0.5},
      scheme: seedB,
    );
    final darkColors = [
      tester
          .widget<Container>(find.byKey(const ValueKey('segmentBar-0')))
          .color,
      tester
          .widget<Container>(find.byKey(const ValueKey('segmentBar-1')))
          .color,
    ];

    expect(lightColors[0], const Color(0xFF237A52));
    expect(lightColors[1], const Color(0xFF9A6400));
    expect(darkColors[0], const Color(0xFF7ADFA8));
    expect(darkColors[1], const Color(0xFFFFC46B));
  });

  testWidgets('segmentBar 全零或空字段时渲染中性空轨道', (tester) async {
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF2F5DA8));
    await _pumpPage(
      tester,
      {
        'type': 'segmentBar',
        'items': _segmentItem(['a', 'b', 'c', 'd']),
      },
      data: const {'a': 0, 'b': 0.0, 'c': '0', 'd': ''},
      scheme: scheme,
    );

    expect(find.byKey(const ValueKey('segmentBar-empty')), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      expect(find.byKey(ValueKey('segmentBar-$i')), findsNothing);
    }
    final empty = tester.widget<Container>(
      find.byKey(const ValueKey('segmentBar-empty')),
    );
    expect(
      (empty.decoration! as BoxDecoration).color,
      scheme.onSurface.withValues(alpha: 0.10),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('segmentBar-empty'))).height,
      10,
    );

    await _pumpPage(tester, {
      'type': 'segmentBar',
      'items': _segmentItem(['missingA', 'missingB']),
    }, scheme: scheme);
    expect(find.byKey(const ValueKey('segmentBar-empty')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('segmentBar 负值与非数字按 0 处理、超过 1 截断', (tester) async {
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF2F5DA8));
    await _pumpPage(
      tester,
      {
        'type': 'segmentBar',
        'items': _segmentItem(['a', 'b', 'c', 'd']),
      },
      data: const {'a': 'abc', 'b': -0.4, 'c': 1.8, 'd': 0.5},
      scheme: scheme,
    );

    expect(_segmentFlex(tester, 0), isNull);
    expect(_segmentFlex(tester, 1), isNull);
    expect(_segmentFlex(tester, 2), 1000);
    expect(_segmentFlex(tester, 3), 500);
    expect(
      tester.getSize(find.byKey(const ValueKey('segmentBar-2'))).height,
      10,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('segmentBar 窄屏 320dp 与说明行不溢出', (tester) async {
    tester.view.physicalSize = const Size(960, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await _pumpPage(
      tester,
      {
        'type': 'segmentBar',
        'label': '培养方案学分',
        'trailing': '已得 {{planEarnedText}} / {{requiredTotalText}}',
        'items': _segmentItem(
          [
            'requiredEarned',
            'requiredPending',
            'electiveEarned',
            'electivePending',
          ],
          tones: ['primary', 'neutral', 'success', 'warning'],
        ),
      },
      data: const {
        'requiredEarned': 0.32,
        'requiredPending': 0.18,
        'electiveEarned': 0.24,
        'electivePending': 0.26,
        'planEarnedText': '12.5',
        'requiredTotalText': '20.0',
      },
      scheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2F5DA8)),
    );

    expect(find.text('培养方案学分'), findsOneWidget);
    expect(find.text('已得 12.5 / 20.0'), findsOneWidget);
    expect(
      [for (var i = 0; i < 4; i++) _segmentFlex(tester, i)],
      [320, 180, 240, 260],
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('segmentBar 接受字面量数字段值且不影响其它节点', (tester) async {
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF2F5DA8));
    await _pumpPage(tester, {
      'type': 'column',
      'children': [
        {'type': 'styledText', 'value': '学分总览'},
        {
          'type': 'segmentBar',
          'items': const [
            {'value': 0.5},
            {'value': 0.5},
          ],
        },
      ],
    }, scheme: scheme);

    expect(find.text('学分总览'), findsOneWidget);
    expect(_segmentFlex(tester, 0), 500);
    expect(_segmentFlex(tester, 1), 500);
  });

  test('segmentBar 段 alpha 超出 0..1 或非数字被拒绝', () {
    for (final alpha in <Object>[1.5, -0.1, 'x', true]) {
      expect(
        () => _parseRoot({
          'type': 'segmentBar',
          'items': [
            {'value': 0.5, 'alpha': alpha},
          ],
        }),
        throwsA(
          isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'),
        ),
        reason: 'alpha=$alpha 应被拒绝',
      );
    }
    // 合法声明可被解析。
    final page = _parseRoot({
      'type': 'segmentBar',
      'items': [
        {'value': 0.5, 'tone': 'accent', 'alpha': 0.2},
      ],
    });
    expect(page.root, isNotNull);
  });

  testWidgets('segmentBar 四段按基准顺序取 accent/accent@20%/success/success@20%', (
    tester,
  ) async {
    // 期望配色来自 v5.1.1 `git show v5.1.1:lib/ui/credit_page.dart:574-594, 644-647`：
    // 必修已得 accent → 必修未得 accent@20% → 选修已得 success → 选修未得 success@20%。
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF2F5DA8));
    await _pumpPage(tester, {
      'type': 'segmentBar',
      'items': [
        {'value': 0.3, 'tone': 'accent'},
        {'value': 0.2, 'tone': 'accent', 'alpha': 0.2},
        {'value': 0.3, 'tone': 'success'},
        {'value': 0.2, 'tone': 'success', 'alpha': 0.2},
      ],
    }, scheme: scheme);

    Color colorAt(int index) => tester
        .widget<Container>(find.byKey(ValueKey('segmentBar-$index')))
        .color!;

    expect(
      [for (var i = 0; i < 4; i++) _segmentFlex(tester, i)],
      [300, 200, 300, 200],
    );
    expect(colorAt(0), scheme.primary);
    expect(colorAt(1), scheme.primary.withValues(alpha: 0.2));
    expect(colorAt(1).a, closeTo(0.2, 1e-6));
    expect(colorAt(2), const Color(0xFF237A52));
    expect(colorAt(3), const Color(0xFF237A52).withValues(alpha: 0.2));
    expect(colorAt(3).a, closeTo(0.2, 1e-6));
    // 未声明 alpha 的段仍是完全不透明，避免把默认路径也乘上 1.0。
    expect(colorAt(0).a, 1.0);
    expect(colorAt(2).a, 1.0);
  });
}
