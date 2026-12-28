import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

Map<String, Object?> _doc(Map<String, Object?> root) => {
  'schemaVersion': 2,
  'pages': {
    'grades': {'title': '成绩', 'root': root},
  },
};

V2RowSpec _parseRow(Map<String, Object?> extra) {
  final page = DeclarativeViews.parse(
    _doc({
      'type': 'row',
      'children': const [
        {'type': 'styledText', 'value': '左'},
        {'type': 'styledText', 'value': '右'},
      ],
      ...extra,
    }),
  ).page('grades')!;
  return page.root as V2RowSpec;
}

Map<String, Object?> _text(
  String value, {
  double fontSize = 11,
  String style = 'tiny',
  bool disableTextScaling = true,
}) => {
  'type': 'styledText',
  'value': value,
  'style': style,
  'fontSize': fontSize,
  'maxLines': 1,
  'disableTextScaling': disableTextScaling,
};

Map<String, Object?> _creditStrip({String? mainAxisAlignment}) => {
  'type': 'panel',
  'tone': 'hero',
  'radius': 11,
  'padding': 9,
  'paddingLeft': 12,
  'gap': 7,
  'children': [
    {
      'type': 'row',
      'alignment': 'center',
      'gap': 6,
      'disableTextScaling': true,
      'flex': [0, 1],
      'children': [
        {
          'type': 'row',
          'gap': 6,
          'flex': [0, 0, 0],
          'children': [
            {'type': 'icon', 'name': 'menuBook', 'size': 13},
            _text('学分进度'),
            _text('69%', fontSize: 10.5, style: 'headline'),
          ],
        },
        {
          'type': 'column',
          'align': 'end',
          'gap': 0,
          'children': [
            {
              'type': 'row',
              'gap': 4,
              'flex': [0, 0, 0],
              'mainAxisAlignment': ?mainAxisAlignment,
              'children': [
                _text('37.0 / 54.0', fontSize: 11.5, style: 'headline'),
                _text('查看', fontSize: 10.5, style: 'cardTitle'),
                {'type': 'icon', 'name': 'chevronRight', 'size': 15},
              ],
            },
          ],
        },
      ],
    },
    {'type': 'progress', 'value': 0.69, 'height': 5, 'tone': 'hero'},
  ],
};

Future<void> _pump(
  WidgetTester tester,
  Map<String, Object?> root, {
  double width = 360,
  Brightness brightness = Brightness.light,
  double textScale = 1.0,
}) async {
  final size = Size(width, 720);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF5D78D6),
    brightness: brightness,
  );
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(colorScheme: scheme, brightness: brightness),
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: DeclarativePage(
          definition: DeclarativeViews.parse(_doc(root)).page('grades')!,
          data: const {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

List<Widget> _rowAncestorsOfTrailing(WidgetTester tester) {
  final widgets = [
    for (final element
        in find
            .ancestor(of: find.text('查看'), matching: find.byType(Row))
            .evaluate())
      element.widget,
  ];
  widgets.sort(
    (a, b) => tester
        .getSize(find.byWidget(a))
        .width
        .compareTo(tester.getSize(find.byWidget(b)).width),
  );
  return widgets;
}

void main() {
  test('row.mainAxisAlignment 缺省为 start，支持 start/center/end', () {
    expect(_parseRow(const {}).mainAxisAlignment, 'start');
    expect(
      _parseRow(const {'mainAxisAlignment': 'start'}).mainAxisAlignment,
      'start',
    );
    expect(
      _parseRow(const {'mainAxisAlignment': 'center'}).mainAxisAlignment,
      'center',
    );
    expect(
      _parseRow(const {'mainAxisAlignment': 'end'}).mainAxisAlignment,
      'end',
    );
  });

  test('row.mainAxisAlignment 非法取值在解析期以 VIEW_INVALID 拒绝', () {
    for (final invalid in <Object?>[
      'between',
      'spaceBetween',
      'left',
      'right',
      '',
      1,
      true,
      <String, Object?>{},
    ]) {
      expect(
        () => _parseRow({'mainAxisAlignment': invalid}),
        throwsA(
          isA<PluginFailure>().having(
            (error) => error.code,
            'code',
            'VIEW_INVALID',
          ),
        ),
      );
    }
  });

  testWidgets('未声明 mainAxisAlignment 保持原左起紧凑堆叠行为', (tester) async {
    await _pump(tester, _creditStrip());

    final rowWidgets = _rowAncestorsOfTrailing(tester);
    final innerRowWidget = rowWidgets.first as Row;
    final outerRowWidget = rowWidgets.last as Row;
    expect(innerRowWidget.mainAxisAlignment, MainAxisAlignment.start);
    expect(outerRowWidget.mainAxisAlignment, MainAxisAlignment.start);

    final innerRow = tester.getRect(find.byWidget(innerRowWidget));
    final outerRow = tester.getRect(find.byWidget(outerRowWidget));
    final chevron = tester.getRect(find.byType(Icon).last);
    final label = tester.getRect(find.text('学分进度'));
    final value = tester.getRect(find.text('37.0 / 54.0'));
    expect(chevron.right, lessThan(innerRow.right - 40));
    expect(chevron.right, lessThan(outerRow.right - 40));
    expect(label.right, lessThan(value.left));
  });

  testWidgets('mainAxisAlignment: end 使学分进度 trailing 贴右且左侧保持紧凑', (
    tester,
  ) async {
    await _pump(tester, _creditStrip(mainAxisAlignment: 'end'), width: 360);

    final rowWidgets = _rowAncestorsOfTrailing(tester);
    final innerRowWidget = rowWidgets.first as Row;
    final outerRowWidget = rowWidgets.last as Row;
    expect(innerRowWidget.mainAxisAlignment, MainAxisAlignment.end);
    expect(outerRowWidget.mainAxisAlignment, MainAxisAlignment.start);

    final innerRow = tester.getRect(find.byWidget(innerRowWidget));
    final outerRow = tester.getRect(find.byWidget(outerRowWidget));
    final leftIcon = tester.getRect(find.byType(Icon).first);
    final chevron = tester.getRect(find.byType(Icon).last);
    final label = tester.getRect(find.text('学分进度'));
    final value = tester.getRect(find.text('37.0 / 54.0'));
    expect(chevron.right, closeTo(innerRow.right, 0.5));
    expect(chevron.right, closeTo(outerRow.right, 0.5));
    expect(value.left - label.right, greaterThan(20));
    expect(label.left - leftIcon.right, closeTo(6, 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('mainAxisAlignment: center 把自然宽子项组居中到行内', (tester) async {
    await _pump(tester, {
      'type': 'panel',
      'padding': 0,
      'children': [
        {
          'type': 'row',
          'mainAxisAlignment': 'center',
          'gap': 8,
          'flex': [0, 0],
          'children': [_text('第一项'), _text('第二项')],
        },
      ],
    });

    final rowFinder = find
        .ancestor(of: find.text('第一项'), matching: find.byType(Row))
        .first;
    final rowRect = tester.getRect(rowFinder);
    final firstRect = tester.getRect(find.text('第一项'));
    final secondRect = tester.getRect(find.text('第二项'));
    final groupCenter = (firstRect.left + secondRect.right) / 2;
    expect(groupCenter, closeTo(rowRect.center.dx, 1.0));
  });

  for (final width in <double>[320, 360, 411]) {
    for (final brightness in <Brightness>[Brightness.light, Brightness.dark]) {
      testWidgets('${width.toInt()}dp ${brightness.name} 高字重学分进度行贴右且无溢出', (
        tester,
      ) async {
        await _pump(
          tester,
          _creditStrip(mainAxisAlignment: 'end'),
          width: width,
          brightness: brightness,
          textScale: 1.3,
        );

        final valueText = tester.widget<Text>(find.text('37.0 / 54.0'));
        expect(valueText.style?.fontWeight, FontWeight.w700);
        final labelText = tester.widget<Text>(find.text('查看'));
        expect(labelText.style?.fontWeight, FontWeight.w600);

        final richText = tester.widget<RichText>(
          find
              .descendant(
                of: find.text('37.0 / 54.0'),
                matching: find.byType(RichText),
              )
              .first,
        );
        expect(richText.textScaler.scale(20) / 20, 1.0);

        final rowWidgets = _rowAncestorsOfTrailing(tester);
        final innerRow = tester.getRect(find.byWidget(rowWidgets.first));
        final outerRow = tester.getRect(find.byWidget(rowWidgets.last));
        final chevron = tester.getRect(find.byType(Icon).last);
        final label = tester.getRect(find.text('学分进度'));
        final value = tester.getRect(find.text('37.0 / 54.0'));
        expect(chevron.right, closeTo(outerRow.right, 0.5));
        expect(chevron.right, closeTo(innerRow.right, 0.5));
        expect(chevron.right, lessThanOrEqualTo(width));
        expect(value.left, greaterThan(label.right));
        expect(label.height, lessThan(24));
        expect(value.height, lessThan(26));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
