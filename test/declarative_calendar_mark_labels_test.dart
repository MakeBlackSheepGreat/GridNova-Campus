import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

Map<String, Object?> _page(Map<String, Object?> root) => {
  'schemaVersion': 2,
  'pages': {
    'main': {'title': '校历', 'root': root},
  },
};

Map<String, Object?> _calendarNode({bool? markLabels}) => {
  'type': 'calendar',
  'id': 'testCal',
  'month': '{{month}}',
  'marks': 'marks',
  'markLabels': ?markLabels,
};

const List<Map<String, Object?>> _marks = [
  {'date': '2027-01-01', 'tone': 'danger', 'label': '休'},
  {'date': '2027-01-02', 'tone': 'danger'},
  {'date': '2027-01-05', 'tone': 'accent', 'label': ''},
];

Future<void> _pump(
  WidgetTester tester, {
  bool? markLabels,
  Brightness brightness = Brightness.light,
  List<Map<String, Object?>> marks = _marks,
}) async {
  tester.view.physicalSize = const Size(360, 600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4C8DFF),
          brightness: brightness,
        ),
      ),
      home: DeclarativePage(
        definition: DeclarativeViews.parse(
          _page(_calendarNode(markLabels: markLabels)),
        ).page('main')!,
        data: {'month': '2027-01', 'marks': marks},
      ),
    ),
  );
  await tester.pump();
}

ExternalPlugin _pluginWithMarkLabels(String hostVersion) {
  return ExternalPlugin.fromJson(
    hostVersion: hostVersion,
    manifestSource: jsonEncode({
      'schemaVersion': 2,
      'id': 'org.example.cal',
      'name': '日历标签',
      'version': '0.1.0',
      'hostRange': '>=1.22.0 <2.0.0',
      'license': 'MIT',
      'permissions': <Object?>[],
      'dependencies': <Object?>[],
      'entry': {'flows': 'flows.json', 'views': 'views.json'},
      'contributes': [
        {'slot': 'ui.page', 'flow': 'main', 'view': 'main'},
      ],
    }),
    flowsSource: jsonEncode({
      'schemaVersion': 2,
      'flows': {
        'main': {
          'id': 'main',
          'steps': [
            {'id': 's1', 'op': 'set', 'value': '2027-01', 'saveAs': 'month'},
          ],
        },
      },
    }),
    viewsSource: jsonEncode(_page(_calendarNode(markLabels: true))),
  );
}

void main() {
  test('calendar.markLabels 解析：可选布尔，非布尔抛 VIEW_INVALID', () {
    expect(
      DeclarativeViews.parse(_page(_calendarNode())).page('main'),
      isNotNull,
    );
    expect(
      DeclarativeViews.parse(
        _page(_calendarNode(markLabels: true)),
      ).page('main'),
      isNotNull,
    );
    for (final bad in <Object?>['true', 1, <Object?>[]]) {
      expect(
        () => DeclarativeViews.parse(
          _page({
            'type': 'calendar',
            'month': '2027-01',
            'marks': 'marks',
            'markLabels': bad,
          }),
        ),
        throwsA(
          isA<PluginFailure>().having((f) => f.code, 'code', 'VIEW_INVALID'),
        ),
      );
    }
  });

  test('协议 1.22.0 hostRange 门禁：1.21.0 拒绝，1.22.0 放行', () {
    expect(
      () => _pluginWithMarkLabels('1.21.0'),
      throwsA(
        isA<PluginFailure>().having(
          (f) => f.code,
          'code',
          'MANIFEST_HOST_INCOMPATIBLE',
        ),
      ),
    );
    final plugin = _pluginWithMarkLabels('1.22.0');
    expect(plugin.hostVersion, '1.22.0');
  });

  testWidgets(
    'markLabels=true：节假日显示 8px 休角标，普通 tone 日仍保留 5px 圆点，非标签日留 10px 占位',
    (tester) async {
      await _pump(tester, markLabels: true);
      expect(tester.takeException(), isNull);

      final holidayText = find.text('休');
      expect(holidayText, findsOneWidget);
      final holidayStyle = tester.widget<Text>(holidayText).style!;
      final scheme = Theme.of(tester.element(holidayText)).colorScheme;
      expect(holidayStyle.fontSize, 8);
      expect(holidayStyle.fontWeight, FontWeight.w600);
      expect(holidayStyle.height, closeTo(1.2, 1e-6));
      expect(holidayStyle.color, scheme.error);

      final day1 = find.text('1');
      final day2 = find.text('2');
      final day3 = find.text('3');
      expect(tester.widget<Text>(day1).style!.fontSize, 11.5);
      expect(tester.widget<Text>(day1).style!.fontWeight, FontWeight.w700);
      expect(tester.widget<Text>(day1).style!.color, scheme.error);
      expect(tester.widget<Text>(day3).style!.fontWeight, FontWeight.w400);

      final grid = find.byType(GridView);
      final containers = find.descendant(
        of: grid,
        matching: find.byWidgetPredicate(
          (w) => w is SizedBox && w.height == 10,
        ),
      );
      expect(
        containers,
        findsNWidgets(31),
        reason: '开启 markLabels 的每个日格底部槽位均为固定 10px',
      );

      final day1Ink = find
          .ancestor(of: day1, matching: find.byType(InkWell))
          .first;
      final day3Ink = find
          .ancestor(of: day3, matching: find.byType(InkWell))
          .first;
      final holidayCellHeight = tester.getSize(day1Ink).height;
      final plainCellHeight = tester.getSize(day3Ink).height;
      final dotCellHeight = tester
          .getSize(
            find.ancestor(of: day2, matching: find.byType(InkWell)).first,
          )
          .height;
      expect(holidayCellHeight, plainCellHeight);
      expect(holidayCellHeight, dotCellHeight);
      expect(holidayCellHeight, 40);

      final day2Dot = find.descendant(
        of: find.ancestor(of: day2, matching: find.byType(InkWell)).first,
        matching: find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration! as BoxDecoration).shape == BoxShape.circle &&
              w.constraints?.maxWidth == 5 &&
              w.constraints?.maxHeight == 5,
        ),
      );
      expect(day2Dot, findsOneWidget);
    },
  );

  testWidgets('markLabels=true 且 marks 全空：所有日期均无标签且 10px 占位一致', (tester) async {
    await _pump(tester, markLabels: true, marks: const []);
    expect(find.text('休'), findsNothing);
    expect(tester.takeException(), isNull);
    final day5 = find.text('5');
    final day6 = find.text('6');
    expect(
      tester
          .getSize(
            find.ancestor(of: day5, matching: find.byType(InkWell)).first,
          )
          .height,
      tester
          .getSize(
            find.ancestor(of: day6, matching: find.byType(InkWell)).first,
          )
          .height,
    );
  });

  testWidgets('markLabels 缺省/false：保持原 13px 日期 + 5px 圆点样式，不渲染休标签', (
    tester,
  ) async {
    await _pump(tester, markLabels: false);
    expect(find.text('休'), findsNothing);
    expect(tester.widget<Text>(find.text('1')).style!.fontSize, 13);

    await _pump(tester);
    expect(find.text('休'), findsNothing);
    expect(tester.widget<Text>(find.text('1')).style!.fontSize, 13);
    expect(tester.takeException(), isNull);
  });
}
