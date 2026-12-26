import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_manifest.dart';

PageDefinition _parseRoot(Map<String, Object?> root) {
  return DeclarativeViews.parse({
    'schemaVersion': 2,
    'pages': {
      'main': {'title': '主题', 'root': root},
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

void main() {
  test('hero 通过 tone 与动态字段解析，非法色调仍拒绝', () {
    final page = _parseRoot({
      'type': 'column',
      'children': [
        {
          'type': 'panel',
          'tone': 'hero',
          'toneField': 'cardTone',
          'borderToneField': 'borderTone',
          'gradient': true,
          'children': [
            {'type': 'styledText', 'value': 'GPA', 'color': 'hero'},
          ],
        },
      ],
    });
    expect(page.root, isA<Object>());
    expect(
      () => _parseRoot({
        'type': 'panel',
        'tone': 'brandOrange',
        'children': const [],
      }),
      throwsA(
        isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'),
      ),
    );
  });

  testWidgets('hero panel 填充、渐变与边框随不同 colorScheme seed 变化', (tester) async {
    final seedA = ColorScheme.fromSeed(seedColor: const Color(0xFF2F5DA8));
    final seedB = ColorScheme.fromSeed(seedColor: const Color(0xFF2E8B57));
    final flatRoot = {
      'type': 'panel',
      'tone': 'hero',
      'children': const [
        {'type': 'styledText', 'value': '加权平均分', 'color': 'hero'},
      ],
    };

    await _pumpPage(tester, flatRoot, seedA);
    final containerA = tester.widget<Container>(
      find
          .ancestor(of: find.text('加权平均分'), matching: find.byType(Container))
          .first,
    );
    final boxA = containerA.decoration! as BoxDecoration;
    expect(boxA.color, seedA.primaryContainer);
    expect(boxA.gradient, isNull);
    expect(
      (boxA.border as Border).top.color,
      Color.alphaBlend(
        seedA.primary.withValues(alpha: 0.35),
        seedA.primaryContainer,
      ),
    );
    expect(
      tester.widget<Text>(find.text('加权平均分')).style?.color,
      seedA.onPrimaryContainer,
    );

    await _pumpPage(tester, flatRoot, seedB);
    final containerB = tester.widget<Container>(
      find
          .ancestor(of: find.text('加权平均分'), matching: find.byType(Container))
          .first,
    );
    final boxB = containerB.decoration! as BoxDecoration;
    expect(boxB.color, seedB.primaryContainer);
    expect(boxB.color, isNot(boxA.color));
    expect(
      tester.widget<Text>(find.text('加权平均分')).style?.color,
      seedB.onPrimaryContainer,
    );
    expect(
      tester.widget<Text>(find.text('加权平均分')).style?.color,
      isNot(seedA.onPrimaryContainer),
    );

    final gradientRoot = {...flatRoot, 'gradient': true};
    await _pumpPage(tester, gradientRoot, seedA);
    final gradBoxA =
        tester
                .widget<Container>(
                  find
                      .ancestor(
                        of: find.text('加权平均分'),
                        matching: find.byType(Container),
                      )
                      .first,
                )
                .decoration!
            as BoxDecoration;
    expect(gradBoxA.color, isNull);
    expect(gradBoxA.gradient, isA<LinearGradient>());
    expect((gradBoxA.gradient as LinearGradient).colors, [
      seedA.primaryContainer,
      Color.alphaBlend(
        seedA.primaryContainer.withValues(alpha: 0.65),
        seedA.surface,
      ),
    ]);

    final darkScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF2E8B57),
      brightness: Brightness.dark,
    );
    await _pumpPage(tester, gradientRoot, darkScheme);
    final gradBoxDark =
        tester
                .widget<Container>(
                  find
                      .ancestor(
                        of: find.text('加权平均分'),
                        matching: find.byType(Container),
                      )
                      .first,
                )
                .decoration!
            as BoxDecoration;
    expect((gradBoxDark.gradient as LinearGradient).colors, [
      Color.alphaBlend(
        darkScheme.primaryContainer.withValues(alpha: 0.55),
        darkScheme.surface,
      ),
      darkScheme.surfaceContainer,
    ]);
  });

  testWidgets('toneField/colorField 动态 hero 生效', (tester) async {
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF7B4BA6));
    await _pumpPage(
      tester,
      {
        'type': 'panel',
        'tone': 'warm',
        'toneField': 'cardTone',
        'children': const [
          {
            'type': 'styledText',
            'value': '学分',
            'color': {'field': 'textTone'},
          },
        ],
      },
      scheme,
      data: const {'cardTone': 'hero', 'textTone': 'hero'},
    );
    final box =
        tester
                .widget<Container>(
                  find
                      .ancestor(
                        of: find.text('学分'),
                        matching: find.byType(Container),
                      )
                      .first,
                )
                .decoration!
            as BoxDecoration;
    expect(box.color, scheme.primaryContainer);
    expect(
      tester.widget<Text>(find.text('学分')).style?.color,
      scheme.onPrimaryContainer,
    );
  });

  testWidgets('未声明 hero 的 warm 与默认 panel 保持原有颜色', (tester) async {
    final seedA = ColorScheme.fromSeed(seedColor: const Color(0xFF2F5DA8));
    final root = {
      'type': 'column',
      'children': [
        {
          'type': 'panel',
          'tone': 'warm',
          'children': const [
            {'type': 'styledText', 'value': '暖色提示', 'color': 'warm'},
          ],
        },
        {
          'type': 'panel',
          'children': const [
            {'type': 'styledText', 'value': '普通卡片'},
          ],
        },
      ],
    };
    await _pumpPage(tester, root, seedA);
    final warmBox =
        tester
                .widget<Container>(
                  find
                      .ancestor(
                        of: find.text('暖色提示'),
                        matching: find.byType(Container),
                      )
                      .first,
                )
                .decoration!
            as BoxDecoration;
    expect(warmBox.color, const Color(0xFFFFF5E6));
    expect(
      tester.widget<Text>(find.text('暖色提示')).style?.color,
      const Color(0xFF9A6413),
    );

    final defaultBox =
        tester
                .widget<Container>(
                  find
                      .ancestor(
                        of: find.text('普通卡片'),
                        matching: find.byType(Container),
                      )
                      .first,
                )
                .decoration!
            as BoxDecoration;
    expect(
      defaultBox.color,
      seedA.surfaceContainerLowest.withValues(alpha: 0.92),
    );
    expect(tester.widget<Text>(find.text('普通卡片')).style?.color, isNull);
  });
}
