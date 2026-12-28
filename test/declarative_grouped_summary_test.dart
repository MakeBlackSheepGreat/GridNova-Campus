import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

Map<String, Object?> _doc(Map<String, Object?> root) => {
  'schemaVersion': 2,
  'pages': {
    'home': {'title': '培养方案', 'root': root},
  },
};

Map<String, Object?> _node({Map<String, Object?> extra = const {}}) => {
  'type': 'groupedCollection',
  'id': 'planSemesterGroups',
  'bind': 'planSemesterGroups',
  'dimensions': [
    {
      'label': '按学期',
      'field': 'semester',
      'order': ['第1学期', '第2学期'],
    },
  ],
  'initialExpanded': const ['第1学期', '第2学期'],
  'countTemplate': '{{count}} 条',
  'sumField': 'creditSum',
  'sumTemplate': '{{sum}} 学分',
  'showControls': false,
  'item': {
    'type': 'styledText',
    'value': {'field': 'courseName'},
  },
  ...extra,
};

const _data = {
  'planSemesterGroups': [
    {'courseName': '高等数学', 'semester': '第1学期', 'creditSum': 5, 'rawCount': 3},
    {'courseName': '大学物理', 'semester': '第1学期', 'creditSum': 5, 'rawCount': 1},
    {
      'courseName': '程序设计',
      'semester': '第2学期',
      'creditSum': 12.5,
      'rawCount': 2,
    },
  ],
};

const _longData = {
  'planSemesterGroups': [
    {
      'courseName': '高等数学 A（含习题课与实践环节）',
      'semester': '2026-2027 学年第一学期（1-16 周）',
      'creditSum': 6.5,
      'rawCount': 4,
    },
    {
      'courseName': '大学物理 B',
      'semester': '2026-2027 学年第一学期（1-16 周）',
      'creditSum': 3.5,
      'rawCount': 3,
    },
  ],
};

const _nonFiniteData = {
  'planSemesterGroups': [
    {
      'courseName': '高等数学',
      'semester': '第1学期',
      'creditSum': 'NaN',
      'rawCount': 1,
    },
    {
      'courseName': '大学物理',
      'semester': '第1学期',
      'creditSum': 'Infinity',
      'rawCount': 2,
    },
  ],
};

Future<void> _pump(
  WidgetTester tester,
  Map<String, Object?> root, {
  Map<String, Object?> data = _data,
  double width = 360,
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
        child: DeclarativePage(
          definition: DeclarativeViews.parse(_doc(root)).page('home')!,
          data: data,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('解析与缺省', () {
    test('未声明新字段时沿用 1.14.0 缺省（1 位小数、不合并组头文本）', () {
      final node =
          DeclarativeViews.parse(_doc(_node())).page('home')!.root
              as V2GroupedCollectionSpec;
      expect(node.sumDecimals, 1);
      expect(node.sumTrimZeros, isFalse);
      expect(node.summaryTemplate, isNull);
    });

    test('显式声明 sumDecimals/sumTrimZeros/summaryTemplate', () {
      final node =
          DeclarativeViews.parse(
                _doc(
                  _node(
                    extra: const {
                      'sumDecimals': 2,
                      'sumTrimZeros': true,
                      'summaryTemplate': '{{sumOf.rawCount}} 条 · {{sum}} 学分',
                    },
                  ),
                ),
              ).page('home')!.root
              as V2GroupedCollectionSpec;
      expect(node.sumDecimals, 2);
      expect(node.sumTrimZeros, isTrue);
      expect(node.summaryTemplate, '{{sumOf.rawCount}} 条 · {{sum}} 学分');
    });

    test('拒绝非法 sumDecimals、sumTrimZeros 与 summaryTemplate', () {
      PluginFailure parseFailure(Map<String, Object?> extra) {
        try {
          DeclarativeViews.parse(_doc(_node(extra: extra)));
        } on PluginFailure catch (failure) {
          return failure;
        }
        fail('预期解析期 PluginFailure');
      }

      for (final value in <Object?>['2', 5, -1, 2.5, true]) {
        expect(
          parseFailure({'sumDecimals': value}).code,
          'VIEW_INVALID',
          reason: 'sumDecimals=$value 应被拒绝',
        );
      }
      for (final value in <Object?>['true', 1, 0]) {
        expect(
          parseFailure({'sumTrimZeros': value}).code,
          'VIEW_INVALID',
          reason: 'sumTrimZeros=$value 应被拒绝',
        );
      }
      for (final value in <Object?>[
        '',
        7,
        <String, Object?>{'a': 1},
      ]) {
        expect(
          parseFailure({'summaryTemplate': value}).code,
          'VIEW_INVALID',
          reason: 'summaryTemplate=$value 应被拒绝',
        );
      }
      expect(parseFailure({'summaryTemplate': 'x' * 121}).code, 'VIEW_INVALID');
      for (final template in [
        '{{total}} 学分',
        '{{sumOf.}} 条',
        '{{sumOf.raw count}} 条',
        '{{}}',
      ]) {
        expect(
          parseFailure({'summaryTemplate': template}).code,
          'VIEW_INVALID',
          reason: 'summaryTemplate=$template 应被拒绝',
        );
      }
      expect(
        parseFailure({
          'summaryTemplate':
              '{{sumOf.a}}{{sumOf.b}}{{sumOf.c}}{{sumOf.d}}{{sumOf.e}}',
        }).code,
        'VIEW_INVALID',
      );
      expect(parseFailure({'sumFormat': 'compact'}).code, 'VIEW_INVALID');
    });
  });

  group('渲染', () {
    testWidgets('缺省组头逐项不变：分段文本与 1 位小数合计', (tester) async {
      await _pump(tester, _node());

      expect(find.text('第1学期'), findsOneWidget);
      expect(find.text('2 条'), findsOneWidget);
      expect(find.text('10.0 学分'), findsOneWidget);
      expect(find.text('第2学期'), findsOneWidget);
      expect(find.text('12.5 学分'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sumDecimals:2 + sumTrimZeros 让整数合计去尾零', (tester) async {
      await _pump(
        tester,
        _node(extra: const {'sumDecimals': 2, 'sumTrimZeros': true}),
      );

      expect(find.text('第1学期'), findsOneWidget);
      expect(find.text('2 条'), findsOneWidget);
      expect(find.text('10 学分'), findsOneWidget);
      expect(find.text('12.5 学分'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('summaryTemplate 合并为单条「N 条 · X 学分」文本', (tester) async {
      await _pump(
        tester,
        _node(
          extra: const {
            'sumDecimals': 2,
            'sumTrimZeros': true,
            'summaryTemplate': '{{sumOf.rawCount}} 条 · {{sum}} 学分',
          },
        ),
      );

      expect(find.text('4 条 · 10 学分'), findsOneWidget);
      expect(find.text('2 条 · 12.5 学分'), findsOneWidget);
      expect(find.text('2 条'), findsNothing);
      expect(find.text('10 学分'), findsNothing);
      expect(find.text('高等数学'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('summaryTemplate 支持 {{group}} 与缺失字段按 0 计', (tester) async {
      await _pump(
        tester,
        _node(
          extra: const {
            'sumDecimals': 1,
            'sumTrimZeros': true,
            'summaryTemplate': '{{group}} · {{sumOf.missing}} · {{sum}}',
          },
        ),
        data: const {
          'planSemesterGroups': [
            {'courseName': '高等数学', 'semester': '第1学期', 'creditSum': 3},
          ],
        },
      );

      expect(find.text('第1学期 · 0 · 3'), findsNWidgets(1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('非有限数值合计按 0 渲染，不把 NaN/Infinity 透到组头', (tester) async {
      await _pump(
        tester,
        _node(
          extra: {
            'sumDecimals': 1,
            'summaryTemplate':
                '{{count}} 条 · {{sum}} 学分 · {{sumOf.rawCount}} 原始',
          },
        ),
        data: _nonFiniteData,
      );
      expect(find.text('2 条 · 0.0 学分 · 3.0 原始'), findsOneWidget);
      expect(find.textContaining('NaN'), findsNothing);
      expect(find.textContaining('Infinity'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('320dp + 1.3 倍字号下超长组名与 summary 均省略而不溢出', (tester) async {
      await _pump(
        tester,
        _node(
          extra: const {
            'sumDecimals': 2,
            'sumTrimZeros': true,
            'summaryTemplate': '{{sumOf.rawCount}} 条 · {{sum}} 学分',
          },
        ),
        data: _longData,
        width: 320,
        textScale: 1.3,
      );

      expect(find.text('7 条 · 10 学分'), findsOneWidget);
      expect(find.text('2026-2027 学年第一学期（1-16 周）'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
