import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

Map<String, Object?> _page(Map<String, Object?> root) => {
  'schemaVersion': 2,
  'pages': {
    'main': {'title': '成绩', 'root': root},
  },
};

Map<String, Object?> _select(Map<String, Object?> extra) => {
  'type': 'select',
  'options': ['全部修读记录', '2026-2027学年第一学期'],
  'valueField': 'value',
  'labelField': 'label',
  'selected': 'scope',
  'seedField': 'scope',
  ...extra,
};

Future<void> _pump(
  WidgetTester tester,
  Map<String, Object?> root, {
  double width = 360,
}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF4C8DFF)),
      ),
      home: DeclarativePage(
        definition: DeclarativeViews.parse(_page(root)).page('main')!,
        data: const {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('select.maxWidth 可选、接受整数与小数，非法值解析期拒绝', () {
    for (final good in <Object>[140, 140.5, 24, 1200]) {
      final page = DeclarativeViews.parse(
        _page(_select({'compact': true, 'maxWidth': good})),
      );
      expect(page.page('main'), isNotNull);
    }
    expect(
      DeclarativeViews.parse(_page(_select({'maxWidth': null}))).page('main'),
      isNotNull,
    );
    for (final bad in <Object>['140', true, 23.9, 1200.1, double.nan]) {
      expect(
        () => DeclarativeViews.parse(
          _page(_select({'compact': true, 'maxWidth': bad})),
        ),
        throwsA(
          isA<PluginFailure>().having(
            (failure) => failure.code,
            'code',
            'VIEW_INVALID',
          ),
        ),
      );
    }
  });

  testWidgets('紧凑 select 默认沿用 188/118，maxWidth 覆盖且不溢出', (tester) async {
    await _pump(tester, _select({'compact': true}));
    expect(
      tester
          .widget<DropdownButton<String>>(find.byType(DropdownButton<String>))
          .borderRadius,
      // 全站圆角收敛到 G20：下拉容器同样取 kCardRadius。
      BorderRadius.circular(20),
    );
    final defaultWidth = tester
        .getSize(find.byType(DropdownButton<String>))
        .width;
    expect(defaultWidth, lessThanOrEqualTo(118));

    await _pump(
      tester,
      _select({'compact': true, 'icon': 'event', 'maxWidth': 150}),
    );
    final iconWidth = tester.getSize(find.byType(DropdownButton<String>)).width;
    expect(iconWidth, lessThanOrEqualTo(150));
    expect(iconWidth, greaterThan(defaultWidth));
    expect(tester.takeException(), isNull);
  });

  testWidgets('非紧凑 select 仅在声明 maxWidth 时收窄，缺省保持原宽', (tester) async {
    await _pump(tester, _select(const {}));
    final fullWidth = tester.getSize(find.byType(InputDecorator)).width;
    expect(fullWidth, greaterThan(200));

    await _pump(tester, _select({'maxWidth': 200}));
    final narrowWidth = tester.getSize(find.byType(InputDecorator)).width;
    expect(narrowWidth, lessThanOrEqualTo(200));
    expect(narrowWidth, greaterThan(0));
    expect(tester.takeException(), isNull);
  });
}
