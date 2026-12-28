import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

Map<String, Object?> _doc() => {
  'schemaVersion': 2,
  'pages': {
    'sample': {
      'title': '文本倍率',
      'root': {
        'type': 'column',
        'gap': 8,
        'children': [
          {'type': 'styledText', 'value': '普通文本'},
          {
            'type': 'row',
            'disableTextScaling': true,
            'gap': 8,
            'children': [
              {'type': 'styledText', 'value': '行内文本'},
              {'type': 'metric', 'label': '行内指标', 'value': '11.0'},
            ],
          },
          {'type': 'styledText', 'value': '固定文本', 'disableTextScaling': true},
          {'type': 'metric', 'label': '普通指标', 'value': '22.0'},
          {
            'type': 'metric',
            'label': '固定指标',
            'value': '33.0',
            'disableTextScaling': true,
          },
          {
            'type': 'row',
            'disableTextScaling': true,
            'gap': 8,
            'children': [
              {
                'type': 'column',
                'gap': 4,
                'children': const [
                  {'type': 'styledText', 'value': '左列标签'},
                  {'type': 'styledText', 'value': '左列数值'},
                ],
              },
              {
                'type': 'divider',
                'orientation': 'vertical',
                'thickness': 1,
                'height': 28,
              },
              {
                'type': 'column',
                'gap': 4,
                'children': const [
                  {'type': 'styledText', 'value': '右列标签'},
                  {'type': 'styledText', 'value': '右列数值'},
                ],
              },
            ],
          },
        ],
      },
    },
  },
};

PageDefinition _page() => DeclarativeViews.parse(_doc()).page('sample')!;

Future<void> _pump(
  WidgetTester tester, {
  required double width,
  double textScale = 1.0,
}) async {
  final size = Size(width, 720);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: DeclarativePage(definition: _page(), data: const {}),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

double _effectiveTextScale(WidgetTester tester, String text) {
  final richText = tester.widget<RichText>(
    find.descendant(of: find.text(text), matching: find.byType(RichText)).first,
  );
  return richText.textScaler.scale(20) / 20;
}

void main() {
  test('disableTextScaling 可分别声明在 row、styledText 与 metric 上', () {
    final root = _page().root as V2ColumnSpec;
    final row = root.children[1] as V2RowSpec;
    expect(row.disableTextScaling, isTrue);
    expect((row.children[0] as V2TextSpec).disableTextScaling, isFalse);
    expect((row.children[1] as V2MetricSpec).disableTextScaling, isFalse);
    expect((root.children[0] as V2TextSpec).disableTextScaling, isFalse);
    expect((root.children[2] as V2TextSpec).disableTextScaling, isTrue);
    expect((root.children[3] as V2MetricSpec).disableTextScaling, isFalse);
    expect((root.children[4] as V2MetricSpec).disableTextScaling, isTrue);
  });

  test('disableTextScaling 只接受布尔值', () {
    for (final node in <Map<String, Object?>>[
      {'type': 'styledText', 'value': '文本', 'disableTextScaling': 'yes'},
      {
        'type': 'row',
        'children': [
          {'type': 'styledText', 'value': '文本'},
        ],
        'disableTextScaling': 1,
      },
      {'type': 'metric', 'label': '指标', 'value': '1', 'disableTextScaling': {}},
    ]) {
      final doc = {
        'schemaVersion': 2,
        'pages': {
          'sample': {'title': '文本倍率', 'root': node},
        },
      };
      expect(
        () => DeclarativeViews.parse(doc),
        throwsA(
          isA<PluginFailure>()
              .having((failure) => failure.code, 'code', 'VIEW_INVALID')
              .having(
                (failure) => failure.message,
                'message',
                contains('disableTextScaling'),
              ),
        ),
      );
    }
  });

  for (final width in [320.0, 360.0]) {
    testWidgets('${width.toInt()}dp、1.3 倍字号下仅显式节点固定字号', (tester) async {
      await _pump(tester, width: width, textScale: 1.3);

      expect(_effectiveTextScale(tester, '普通文本'), closeTo(1.3, 1e-9));
      expect(_effectiveTextScale(tester, '行内文本'), closeTo(1.0, 1e-9));
      expect(_effectiveTextScale(tester, '行内指标'), closeTo(1.0, 1e-9));
      expect(_effectiveTextScale(tester, '11.0'), closeTo(1.0, 1e-9));
      expect(_effectiveTextScale(tester, '固定文本'), closeTo(1.0, 1e-9));
      expect(_effectiveTextScale(tester, '普通指标'), closeTo(1.3, 1e-9));
      expect(_effectiveTextScale(tester, '22.0'), closeTo(1.3, 1e-9));
      expect(_effectiveTextScale(tester, '固定指标'), closeTo(1.0, 1e-9));
      expect(_effectiveTextScale(tester, '33.0'), closeTo(1.0, 1e-9));
      expect(_effectiveTextScale(tester, '左列标签'), closeTo(1.0, 1e-9));
      expect(_effectiveTextScale(tester, '左列数值'), closeTo(1.0, 1e-9));
      expect(_effectiveTextScale(tester, '右列标签'), closeTo(1.0, 1e-9));
      expect(_effectiveTextScale(tester, '右列数值'), closeTo(1.0, 1e-9));
      expect(tester.takeException(), isNull);
    });
  }
}
