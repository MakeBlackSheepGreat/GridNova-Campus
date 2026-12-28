import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

PageDefinition _parseRoot(Map<String, Object?> root) {
  return DeclarativeViews.parse({
    'schemaVersion': 2,
    'pages': {
      'main': {'title': '分隔线', 'root': root},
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

Matcher _viewInvalid(String messagePart) => throwsA(
  isA<PluginFailure>()
      .having((failure) => failure.code, 'code', 'VIEW_INVALID')
      .having((failure) => failure.message, 'message', contains(messagePart)),
);

void main() {
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF4A6D8C));

  test('divider 缺省仍为 1px 横线，方向与颜色字段可解析', () {
    final legacy = (_parseRoot({'type': 'divider'}).root as V2DividerSpec);
    expect(legacy.orientation, 'horizontal');
    expect(legacy.thickness, 1);
    expect(legacy.height, isNull);
    expect(legacy.tone, isNull);
    expect(legacy.toneField, isNull);
    expect(legacy.alpha, isNull);

    final vertical =
        _parseRoot({
              'type': 'divider',
              'orientation': 'vertical',
              'thickness': 1,
              'height': 32,
              'tone': 'hero',
              'alpha': 0.14,
            }).root
            as V2DividerSpec;
    expect(vertical.orientation, 'vertical');
    expect(vertical.height, 32);
    expect(vertical.tone, 'hero');
    expect(vertical.alpha, 0.14);

    final alias =
        _parseRoot({
              'type': 'divider',
              'direction': 'vertical',
              'height': 20,
            }).root
            as V2DividerSpec;
    expect(alias.orientation, 'vertical');
  });

  test('divider 非法方向、缺高度、超范围与未知色调在解析期拒绝', () {
    expect(
      () => _parseRoot({'type': 'divider', 'orientation': 'diagonal'}),
      _viewInvalid('orientation'),
    );
    expect(
      () => _parseRoot({'type': 'divider', 'orientation': 'vertical'}),
      _viewInvalid('height'),
    );
    expect(
      () => _parseRoot({
        'type': 'divider',
        'orientation': 'horizontal',
        'direction': 'vertical',
        'height': 20,
      }),
      _viewInvalid('冲突'),
    );
    expect(
      () => _parseRoot({'type': 'divider', 'height': 400}),
      throwsA(isA<PluginFailure>()),
    );
    expect(
      () => _parseRoot({'type': 'divider', 'alpha': 1.5}),
      throwsA(isA<PluginFailure>()),
    );
    expect(
      () => _parseRoot({'type': 'divider', 'tone': 'heroQuaternary'}),
      _viewInvalid('tone'),
    );
    expect(
      () => _parseRoot({'type': 'divider', 'unknownKey': 1}),
      throwsA(isA<PluginFailure>()),
    );
  });

  test('divider 粗细与高度边界为 0.1..8 与 1..240', () {
    for (final thickness in [0.1, 0.5, 8.0]) {
      final spec =
          _parseRoot({'type': 'divider', 'thickness': thickness}).root
              as V2DividerSpec;
      expect(spec.thickness, thickness);
    }
    for (final height in [1.0, 32.0, 240.0]) {
      final spec =
          _parseRoot({
                'type': 'divider',
                'orientation': 'vertical',
                'height': height,
              }).root
              as V2DividerSpec;
      expect(spec.height, height);
    }
    expect(
      () => _parseRoot({'type': 'divider', 'thickness': 0.09}),
      throwsA(isA<PluginFailure>()),
    );
    expect(
      () => _parseRoot({'type': 'divider', 'thickness': 8.1}),
      throwsA(isA<PluginFailure>()),
    );
    expect(
      () => _parseRoot({
        'type': 'divider',
        'orientation': 'vertical',
        'height': 0.9,
      }),
      throwsA(isA<PluginFailure>()),
    );
    expect(
      () => _parseRoot({
        'type': 'divider',
        'orientation': 'vertical',
        'height': 240.1,
      }),
      throwsA(isA<PluginFailure>()),
    );
  });

  testWidgets('横线缺省颜色与高度保持 1.12 行为', (tester) async {
    await _pumpPage(tester, {'type': 'divider'}, scheme);
    final divider = tester.widget<Divider>(find.byType(Divider));
    expect(divider.thickness, 1);
    expect(divider.height, 1);
    expect(divider.color, scheme.outline.withValues(alpha: 0.35));
  });

  testWidgets('横线可配置高度、语义色与透明度', (tester) async {
    await _pumpPage(tester, {
      'type': 'divider',
      'height': 12,
      'thickness': 1,
      'tone': 'hero',
      'alpha': 0.2,
    }, scheme);
    final divider = tester.widget<Divider>(find.byType(Divider));
    expect(divider.height, 12);
    expect(divider.thickness, 1);
    expect(divider.color, scheme.onPrimaryContainer.withValues(alpha: 0.2));
  });

  testWidgets('竖线按 1px 宽、显式高度与色调渲染，行内不被拉伸', (tester) async {
    await _pumpPage(tester, {
      'type': 'row',
      'alignment': 'center',
      'flex': [3, 1, 2],
      'children': [
        {
          'type': 'column',
          'children': const [
            {'type': 'styledText', 'value': '必修绩点'},
          ],
        },
        {
          'type': 'divider',
          'orientation': 'vertical',
          'thickness': 1,
          'height': 32,
          'tone': 'hero',
          'alpha': 0.14,
        },
        {
          'type': 'column',
          'children': const [
            {'type': 'styledText', 'value': '加权平均分'},
          ],
        },
      ],
    }, scheme);
    final dividerFinder = find.byWidgetPredicate(
      (widget) => widget is SizedBox && widget.width == 1,
    );
    expect(tester.getSize(dividerFinder), const Size(1, 32));
    final box = tester.widget<ColoredBox>(
      find.descendant(of: dividerFinder, matching: find.byType(ColoredBox)),
    );
    expect(box.color, scheme.onPrimaryContainer.withValues(alpha: 0.14));
    expect(tester.takeException(), isNull);
  });

  testWidgets('divider 色调可由 toneField 动态解析，未知值回落 outline', (tester) async {
    await _pumpPage(
      tester,
      {
        'type': 'column',
        'children': [
          {'type': 'divider', 'tone': 'accent', 'toneField': 't'},
          {'type': 'divider', 'tone': 'accent', 'toneField': 'missing'},
        ],
      },
      scheme,
      data: const {'t': 'heroTertiary'},
    );
    final dividers = tester.widgetList<Divider>(find.byType(Divider)).toList();
    expect(dividers[0].color, scheme.onPrimaryContainer);
    expect(dividers[1].color, scheme.primary);
  });
}
