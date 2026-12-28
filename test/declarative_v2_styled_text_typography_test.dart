import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';

Map<String, Object?> _page(Map<String, Object?> root) => {
  'schemaVersion': 2,
  'pages': {
    'main': {'title': '排版', 'root': root},
  },
};

Map<String, Object?> _text(Map<String, Object?> extra) => {
  'type': 'column',
  'children': [
    {'type': 'styledText', 'value': '3.84', 'style': 'display', ...extra},
  ],
};

V2TextSpec _spec(Map<String, Object?> extra) {
  final page = DeclarativeViews.parse(_page(_text(extra))).page('main')!;
  return (page.root as V2ColumnSpec).children.single as V2TextSpec;
}

Future<void> _pump(WidgetTester tester, Map<String, Object?> extra) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2F5DA8)),
      ),
      home: DeclarativePage(
        definition: DeclarativeViews.parse(_page(_text(extra))).page('main')!,
        data: const {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

TextStyle _style(WidgetTester tester) =>
    tester.widget<Text>(find.text('3.84')).style!;

void main() {
  test('styledText 的排版参数可选，默认不改变既有渲染', () {
    final spec = _spec(const {});
    expect(spec.letterSpacing, isNull);
    expect(spec.lineHeight, isNull);
    expect(spec.tabularFigures, isFalse);

    final declared = _spec(const {
      'fontSize': 36,
      'letterSpacing': -1.2,
      'lineHeight': 1,
      'tabularFigures': true,
    });
    expect(declared.fontSize, 36);
    expect(declared.letterSpacing, -1.2);
    expect(declared.lineHeight, 1);
    expect(declared.tabularFigures, isTrue);
  });

  test('排版参数越界在解析期被拒绝', () {
    void rejects(Map<String, Object?> extra, String reason) {
      expect(
        () => DeclarativeViews.parse(_page(_text(extra))),
        throwsA(
          isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'),
        ),
        reason: reason,
      );
    }

    rejects(const {'letterSpacing': -4.1}, 'letterSpacing 下限 -4');
    rejects(const {'letterSpacing': 8.1}, 'letterSpacing 上限 8');
    rejects(const {'lineHeight': 0.79}, 'lineHeight 下限 0.8');
    rejects(const {'lineHeight': 2.01}, 'lineHeight 上限 2');
    rejects(const {'tabularFigures': 'true'}, 'tabularFigures 须为布尔值');
  });

  testWidgets('基准 36px 主绩点：行高 1、字距 -1.2、等宽数字全部透传到 Text', (tester) async {
    await _pump(tester, const {
      'fontSize': 36,
      'letterSpacing': -1.2,
      'lineHeight': 1,
      'tabularFigures': true,
      'disableTextScaling': true,
    });
    final style = _style(tester);
    expect(style.fontSize, 36);
    expect(style.height, 1);
    expect(style.letterSpacing, -1.2);
    expect(style.fontFeatures, isNotNull);
    expect(
      style.fontFeatures!.any((feature) => feature.feature == 'tnum'),
      isTrue,
    );
  });

  testWidgets('未声明排版参数时沿用原样式行高、无字距、无非等宽特性', (tester) async {
    await _pump(tester, const {});
    final style = _style(tester);
    expect(style.height, 1.35);
    expect(style.letterSpacing, isNull);
    expect(style.fontFeatures, isNull);
  });

  testWidgets('行高与字距可以单独声明，互不牵连', (tester) async {
    await _pump(tester, const {'lineHeight': 1.6});
    expect(_style(tester).height, 1.6);
    expect(_style(tester).letterSpacing, isNull);
    expect(_style(tester).fontFeatures, isNull);

    await _pump(tester, const {'letterSpacing': 0.4});
    expect(_style(tester).letterSpacing, 0.4);
    // 未声明 lineHeight 时仍是该样式原有的 1.35。
    expect(_style(tester).height, 1.35);
  });
}
