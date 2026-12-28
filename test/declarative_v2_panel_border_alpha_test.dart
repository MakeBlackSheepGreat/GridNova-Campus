import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';

// E-28：基准「成绩行卡」的边框是深浅色一致的 0.4，宿主此前只按主题插值
// （深色 0.45 / 浅色 0.26），插件声明不了 0.4。本文件锁定 panel.borderAlpha
// 的解析口径与渲染接线。

Map<String, Object?> _page(Map<String, Object?> panel) => {
  'schemaVersion': 2,
  'pages': {
    'main': {
      'title': '边框透明度',
      'root': {
        'type': 'column',
        'children': [panel],
      },
    },
  },
};

/// 非基础色调边框才走 borderAlpha 分支：这里用 borderToneField + warning 命中。
Map<String, Object?> _panel({Object? borderAlpha}) => {
  'type': 'panel',
  'tone': 'surface',
  'borderToneField': 'bTone',
  'borderAlpha': ?borderAlpha,
  'children': [
    {'type': 'styledText', 'value': '行卡'},
  ],
};

Future<void> _pump(
  WidgetTester tester,
  Map<String, Object?> panel, {
  Brightness brightness = Brightness.light,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2F5DA8),
          brightness: brightness,
        ),
      ),
      home: DeclarativePage(
        definition: DeclarativeViews.parse(_page(panel)).page('main')!,
        data: const {'bTone': 'warning'},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

V2PanelSpec _spec(Map<String, Object?> panel) {
  final page = DeclarativeViews.parse(_page(panel)).page('main')!;
  return (page.root as V2ColumnSpec).children.single as V2PanelSpec;
}

double _borderAlpha(WidgetTester tester) {
  final container = tester.widget<Container>(
    find.ancestor(of: find.text('行卡'), matching: find.byType(Container)).first,
  );
  final decoration = container.decoration! as BoxDecoration;
  return decoration.border!.top.color.a;
}

void main() {
  test('panel.borderAlpha 可选，缺省 null，越界与非数字在解析期拒绝', () {
    expect(_spec(_panel(borderAlpha: 0.4)).borderAlpha, 0.4);
    expect(_spec(_panel()).borderAlpha, isNull);

    for (final good in <num>[0, 0.4, 1]) {
      expect(_spec(_panel(borderAlpha: good)).borderAlpha, good);
    }
    for (final bad in <Object>[-0.1, 1.1, '0.4', true, double.nan]) {
      expect(
        () => DeclarativeViews.parse(_page(_panel(borderAlpha: bad))),
        throwsA(
          isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'),
        ),
        reason: 'borderAlpha=$bad 应被拒绝',
      );
    }
  });

  testWidgets('声明 borderAlpha 时浅色与深色都按声明值画边框', (tester) async {
    await _pump(tester, _panel(borderAlpha: 0.4));
    expect(_borderAlpha(tester), closeTo(0.4, 1e-6));

    await _pump(tester, _panel(borderAlpha: 0.4), brightness: Brightness.dark);
    expect(_borderAlpha(tester), closeTo(0.4, 1e-6));
  });

  testWidgets('未声明 borderAlpha 时沿用宿主写死的深浅色两级', (tester) async {
    await _pump(tester, _panel());
    expect(_borderAlpha(tester), closeTo(0.26, 1e-6));

    await _pump(tester, _panel(), brightness: Brightness.dark);
    expect(_borderAlpha(tester), closeTo(0.45, 1e-6));
  });
}
