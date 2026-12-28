import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

PageDefinition _parseRoot(Map<String, Object?> root) {
  return DeclarativeViews.parse({
    'schemaVersion': 2,
    'pages': {
      'main': {'title': '主题', 'root': root},
    },
  }).page('main')!;
}

Color _heroOn(ColorScheme scheme, double alpha) {
  return Color.alphaBlend(
    scheme.onPrimaryContainer.withValues(alpha: alpha),
    scheme.primaryContainer,
  );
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

  testWidgets('warm 面板跟随主题容器色，不再固定暖米色', (tester) async {
    final seedA = ColorScheme.fromSeed(seedColor: const Color(0xFF2F5DA8));
    final seedB = ColorScheme.fromSeed(seedColor: const Color(0xFFB17B43));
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
    BoxDecoration warmBox() =>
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

    await _pumpPage(tester, root, seedA);
    final blueWarm = warmBox().color!;
    expect(
      blueWarm,
      Color.alphaBlend(
        seedA.primaryContainer.withValues(alpha: 0.85),
        seedA.surface,
      ),
    );
    expect(
      tester.widget<Text>(find.text('暖色提示')).style?.color,
      seedA.onPrimaryContainer,
    );

    await _pumpPage(tester, root, seedB);
    final amberWarm = warmBox().color!;
    expect(
      amberWarm,
      Color.alphaBlend(
        seedB.primaryContainer.withValues(alpha: 0.85),
        seedB.surface,
      ),
    );
    expect(blueWarm, isNot(amberWarm));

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
    // 基准口径：默认 tone(surface) 是不透明的 surfaceContainer，不再叠 alpha。
    // 此处主题已切到 seedB，取当前主题的容器色。
    expect(defaultBox.color, seedB.surfaceContainer);
    expect(defaultBox.color!.a, 1.0);
    expect(tester.widget<Text>(find.text('普通卡片')).style?.color, isNull);
  });

  test('heroSecondary 与 heroTertiary 可解析为文本色与 tag 色调', () {
    final page = _parseRoot({
      'type': 'column',
      'children': [
        {'type': 'styledText', 'value': '次级', 'color': 'heroSecondary'},
        {'type': 'styledText', 'value': '三级', 'color': 'heroTertiary'},
        {'type': 'tag', 'label': '次级标签', 'tone': 'heroSecondary'},
        {
          'type': 'tag',
          'label': '三级标签',
          'tone': {'field': 'toneValue'},
        },
      ],
    });
    final children = (page.root as V2ColumnSpec).children;
    expect((children[0] as V2TextSpec).color, 'heroSecondary');
    expect((children[1] as V2TextSpec).color, 'heroTertiary');
    expect((children[2] as V2TagSpec).tone, 'heroSecondary');
    expect((children[3] as V2TagSpec).toneField, 'toneValue');
  });

  testWidgets('heroSecondary/heroTertiary 文本色按 onPrimaryContainer 叠加推导', (
    tester,
  ) async {
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF2F5DA8));
    await _pumpPage(tester, {
      'type': 'panel',
      'tone': 'hero',
      'children': const [
        {'type': 'styledText', 'value': '次级文字', 'color': 'heroSecondary'},
        {'type': 'styledText', 'value': '三级文字', 'color': 'heroTertiary'},
      ],
    }, scheme);
    final secondary = tester.widget<Text>(find.text('次级文字')).style?.color;
    final tertiary = tester.widget<Text>(find.text('三级文字')).style?.color;
    expect(secondary, _heroOn(scheme, 0.72));
    expect(tertiary, _heroOn(scheme, 0.55));
    expect(secondary, isNot(tertiary));
    expect(secondary, isNot(scheme.onPrimaryContainer));
  });

  testWidgets('tag 底色与文字色分开推导，hero 系列旧视觉不变', (tester) async {
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF7B4BA6));
    await _pumpPage(tester, {
      'type': 'column',
      'children': [
        {'type': 'tag', 'label': '主色标签', 'tone': 'hero'},
        {'type': 'tag', 'label': '次级标签', 'tone': 'heroSecondary'},
        {'type': 'tag', 'label': '三级标签', 'tone': 'heroTertiary'},
        {'type': 'tag', 'label': '强调标签', 'tone': 'accent'},
      ],
    }, scheme);
    Color boxColor(String label) {
      final box =
          tester
                  .widget<Container>(
                    find
                        .ancestor(
                          of: find.text(label),
                          matching: find.byType(Container),
                        )
                        .first,
                  )
                  .decoration!
              as BoxDecoration;
      return box.color!;
    }

    Color textColor(String label) =>
        tester.widget<Text>(find.text(label)).style!.color!;

    expect(boxColor('主色标签'), scheme.onPrimaryContainer.withValues(alpha: 0.13));
    expect(textColor('主色标签'), scheme.onPrimaryContainer);
    expect(boxColor('次级标签'), boxColor('主色标签'));
    expect(textColor('次级标签'), _heroOn(scheme, 0.72));
    expect(boxColor('三级标签'), boxColor('主色标签'));
    expect(textColor('三级标签'), _heroOn(scheme, 0.55));
    expect(boxColor('强调标签'), scheme.primary.withValues(alpha: 0.13));
    expect(textColor('强调标签'), scheme.primary);
  });

  testWidgets('动态色调取未知值时回落到默认色，不抛错', (tester) async {
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF2E8B57));
    await _pumpPage(
      tester,
      {
        'type': 'column',
        'children': const [
          {
            'type': 'styledText',
            'value': '未知色调',
            'color': {'field': 't'},
          },
          {'type': 'tag', 'label': '未知标签色调', 'toneField': 't'},
        ],
      },
      scheme,
      data: const {'t': 'heroQuaternary'},
    );
    expect(tester.widget<Text>(find.text('未知色调')).style?.color, isNull);
    expect(
      tester.widget<Text>(find.text('未知标签色调')).style!.color,
      scheme.onSurface,
    );
    expect(tester.takeException(), isNull);
  });

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('${brightness.name} 高对比下语义标签与竖线仍按主题推导', (tester) async {
      final scheme = ColorScheme.fromSeed(
        seedColor: const Color(0xFF4A6D8C),
        brightness: brightness,
        contrastLevel: 1.0,
      );
      await _pumpPage(tester, {
        'type': 'column',
        'children': [
          {
            'type': 'panel',
            'tone': 'hero',
            'children': [
              {
                'type': 'row',
                'alignment': 'center',
                'children': [
                  {
                    'type': 'column',
                    'children': const [
                      {
                        'type': 'styledText',
                        'value': '必修绩点',
                        'color': 'heroTertiary',
                      },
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
                    'children': [
                      {'type': 'tag', 'label': '次级标签', 'tone': 'heroSecondary'},
                    ],
                  },
                ],
              },
            ],
          },
        ],
      }, scheme);
      expect(
        tester.widget<Text>(find.text('必修绩点')).style?.color,
        _heroOn(scheme, 0.55),
      );
      expect(
        tester.widget<Text>(find.text('次级标签')).style?.color,
        _heroOn(scheme, 0.72),
      );
      final tagBox =
          tester
                  .widget<Container>(
                    find
                        .ancestor(
                          of: find.text('次级标签'),
                          matching: find.byType(Container),
                        )
                        .first,
                  )
                  .decoration!
              as BoxDecoration;
      expect(tagBox.color, scheme.onPrimaryContainer.withValues(alpha: 0.13));
      expect(
        tester
            .widget<ColoredBox>(
              find.descendant(
                of: find.byWidgetPredicate(
                  (widget) => widget is SizedBox && widget.width == 1,
                ),
                matching: find.byType(ColoredBox),
              ),
            )
            .color,
        scheme.onPrimaryContainer.withValues(alpha: 0.14),
      );
      expect(
        tester.getSize(
          find.byWidgetPredicate(
            (widget) => widget is SizedBox && widget.width == 1,
          ),
        ),
        const Size(1, 32),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
