import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_manifest.dart';

void main() {
  testWidgets('v2 bars 渲染分布条形与计数并接受显式 max', (tester) async {
    final doc = {
      'schemaVersion': 2,
      'pages': {
        'dist': {
          'title': '成绩分析',
          'root': {
            'type': 'bars',
            'items': [
              {
                'label': '90–100',
                'value': {'field': 'bucket90'},
                'max': {'field': 'total'},
              },
              {
                'label': '0–59',
                'value': {'field': 'bucketFail'},
                'max': {'field': 'total'},
              },
            ],
          },
        },
      },
    };
    final page = DeclarativeViews.parse(doc).page('dist')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {'bucket90': 2, 'bucketFail': 1, 'total': 4},
        ),
      ),
    );
    expect(find.text('90–100'), findsOneWidget);
    expect(find.text('0–59'), findsOneWidget);
    expect(find.text('2'), findsWidgets);
    expect(find.text('1'), findsWidgets);
    final fractions = tester
        .widgetList<FractionallySizedBox>(find.byType(FractionallySizedBox))
        .toList();
    expect(fractions, hasLength(2));
    expect(fractions[0].widthFactor, closeTo(0.5, 1e-9));
    expect(fractions[1].widthFactor, closeTo(0.25, 1e-9));
  });

  testWidgets('v2 bars 缺省 max 时按最大值归一', (tester) async {
    final doc = {
      'schemaVersion': 2,
      'pages': {
        'dist': {
          'title': '成绩分析',
          'root': {
            'type': 'bars',
            'items': [
              {
                'label': 'A',
                'value': {'field': 'a'},
              },
              {
                'label': 'B',
                'value': {'field': 'b'},
              },
            ],
          },
        },
      },
    };
    final page = DeclarativeViews.parse(doc).page('dist')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {'a': 4, 'b': 1},
        ),
      ),
    );
    final fractions = tester
        .widgetList<FractionallySizedBox>(find.byType(FractionallySizedBox))
        .toList();
    expect(fractions[0].widthFactor, closeTo(1.0, 1e-9));
    expect(fractions[1].widthFactor, closeTo(0.25, 1e-9));
  });

  testWidgets('v2 ValueRef 模板插值从 page data 渲染组合文案', (tester) async {
    final doc = {
      'schemaVersion': 2,
      'pages': {
        'dist': {
          'title': '模板',
          'root': {
            'type': 'styledText',
            'value': '还剩 {{remaining}} 学分 · {{percent}}',
          },
        },
      },
    };
    final page = DeclarativeViews.parse(doc).page('dist')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {'remaining': '17.0', 'percent': '68.5%'},
        ),
      ),
    );
    expect(find.text('还剩 17.0 学分 · 68.5%'), findsOneWidget);
  });

  test('v2 ValueRef 非法模板变量被拒绝', () {
    final doc = {
      'schemaVersion': 2,
      'pages': {
        'bad': {
          'title': '模板',
          'root': {'type': 'styledText', 'value': '还剩 {{bad-name}} 学分'},
        },
      },
    };
    expect(
      () => DeclarativeViews.parse(doc),
      throwsA(isA<PluginFailure>()),
    );
  });
}
