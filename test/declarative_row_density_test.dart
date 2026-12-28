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

Future<void> _pump(
  WidgetTester tester,
  Map<String, Object?> root, {
  double width = 360,
}) async {
  tester.view.physicalSize = Size(width, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF5D78D6)),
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
  test('row.flex 允许 0 表示按内容取自然宽度', () {
    final page = DeclarativeViews.parse(
      _page({
        'type': 'row',
        'flex': [1, 0, 0],
        'children': const [
          {'type': 'styledText', 'value': '学期'},
          {'type': 'tag', 'label': '累计'},
          {'type': 'toggle', 'id': 'hide', 'label': '隐藏成绩'},
        ],
      }),
    ).page('main')!;
    final row = page.root as V2RowSpec;
    expect(row.flex, [1, 0, 0]);
    expect(
      () => DeclarativeViews.parse(
        _page({
          'type': 'row',
          'flex': [-1],
          'children': const [
            {'type': 'styledText', 'value': 'x'},
          ],
        }),
      ),
      throwsA(
        isA<PluginFailure>().having(
          (e) => e.message,
          'message',
          contains('0..8'),
        ),
      ),
    );
  });

  testWidgets('320dp 下列表行把宽度让给主字段，操作控件保持单行', (tester) async {
    await _pump(tester, {
      'type': 'panel',
      'tone': 'hero',
      'children': [
        {
          'type': 'row',
          'alignment': 'center',
          'flex': [1, 0, 0],
          'children': const [
            {'type': 'styledText', 'value': '2026-2027学年第一学期'},
            {'type': 'tag', 'label': '累计'},
            {'type': 'toggle', 'id': 'hide', 'label': '隐藏成绩'},
          ],
        },
      ],
    }, width: 320);

    final toggle = find.ancestor(
      of: find.text('隐藏成绩'),
      matching: find.byWidgetPredicate((widget) => widget is TextButton),
    );
    expect(toggle, findsOneWidget);
    final naturalWidth = tester.getSize(toggle).width;
    expect(naturalWidth, greaterThan(100));
    final label = tester.widget<Text>(find.text('隐藏成绩'));
    expect(label.maxLines, 1);
    expect(label.softWrap, false);
    expect(tester.getSize(find.text('隐藏成绩')).height, lessThan(24));

    await _pump(tester, {
      'type': 'panel',
      'tone': 'hero',
      'children': [
        {
          'type': 'row',
          'alignment': 'center',
          'flex': [1, 1, 1],
          'children': const [
            {'type': 'styledText', 'value': '第一学期'},
            {'type': 'tag', 'label': '累计'},
            {'type': 'toggle', 'id': 'hide', 'label': '隐藏成绩'},
          ],
        },
      ],
    }, width: 320);
    expect(
      tester.getSize(toggle).width,
      lessThan(naturalWidth),
      reason: '按比例分宽时开关会被压缩，自然宽度应当更宽',
    );
  });

  testWidgets('iconOnly 开关只渲染眼睛图标，点击后图标状态切换', (tester) async {
    await _pump(tester, {
      'type': 'row',
      'alignment': 'center',
      'flex': [1, 0],
      'children': const [
        {'type': 'styledText', 'value': '2026-2027学年第一学期'},
        {
          'type': 'toggle',
          'id': 'hide',
          'label': '隐藏成绩',
          'altLabel': '显示成绩',
          'iconOnly': true,
        },
      ],
    });

    expect(find.byType(IconButton), findsOneWidget);
    expect(find.text('隐藏成绩'), findsNothing);
    expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);
    await tester.tap(find.byType(IconButton));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);
    expect(
      tester.getSize(find.byType(IconButton)).width,
      lessThanOrEqualTo(48),
    );
  });

  testWidgets('iconOnly 参数类型非法时拒绝', (tester) async {
    expect(
      () => DeclarativeViews.parse(
        _page({
          'type': 'toggle',
          'id': 'hide',
          'label': '隐藏成绩',
          'iconOnly': 'yes',
        }),
      ),
      throwsA(isA<PluginFailure>()),
    );
  });
}
