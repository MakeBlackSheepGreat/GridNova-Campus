import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/ui/widgets/theme_page_kit.dart';

Map<String, Object?> _pageDoc(
  Map<String, Object?> root, {
  Map<String, Object?> extraPage = const {},
}) {
  return {
    'schemaVersion': 2,
    'pages': {
      'grades': {'title': '成绩', 'root': root, ...extraPage},
    },
  };
}

PageDefinition _parsePage(
  Map<String, Object?> root, {
  Map<String, Object?> extraPage = const {},
}) {
  return DeclarativeViews.parse(
    _pageDoc(root, extraPage: extraPage),
  ).page('grades')!;
}

Matcher _viewInvalid() =>
    throwsA(isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'));

void main() {
  test('1.7.0 新增字段均可选解析，默认值保持旧宿主固定值', () {
    final page = _parsePage({
      'type': 'collection',
      'bind': 'rows',
      'emptyText': '空',
      'sorts': [
        {'label': '按学分', 'field': 'credit'},
      ],
      'item': {
        'type': 'column',
        'children': [
          {'type': 'tag', 'label': '必修'},
          {'type': 'styledText', 'value': '92', 'style': 'title'},
        ],
      },
    });
    expect(page.listPadding, isNull);
    final col = page.root as V2CollectionSpec;
    expect(col.itemBottomPadding, 10);
    expect(col.listPaddingLeft, 0);
    expect(col.listPaddingTop, 0);
    expect(col.listPaddingRight, 0);
    expect(col.listPaddingBottom, 0);
    expect(col.sortDefaultLabel, '默认顺序');
    expect(col.sortInactiveText, isNull);
    expect(col.sortActivePrefix, '排序：');
    expect(col.sortTooltip, isNull);
    expect(col.sortShowCheck, isFalse);
    expect(col.sortAccentActive, isFalse);
    expect(col.sortMenuIcon, 'sort');
    expect(col.sortItemHeight, isNull);
    final item = (col.item as V2ColumnSpec).children;
    final tag = item[0] as V2TagSpec;
    expect(tag.radius, 3);
    expect(tag.fontSize, 8.5);
    expect(tag.fontWeight, 'w600');
    expect(tag.backgroundAlpha, 0.13);
    expect(tag.paddingHorizontal, 4);
    expect(tag.paddingVertical, 1);
    expect((item[1] as V2TextSpec).fontSize, isNull);

    final seg =
        _parsePage({
              'type': 'segmented',
              'options': ['成绩', '考试'],
            }).root
            as V2SegmentedSpec;
    expect(seg.topInset, 0);
  });

  test('非法视觉参数在解析期拒绝', () {
    Map<String, Object?> colWith(Map<String, Object?> extra) => {
      'type': 'collection',
      'bind': 'rows',
      'emptyText': '空',
      'item': {'type': 'styledText', 'value': 'x'},
      ...extra,
    };
    for (final extra in [
      {'itemBottomPadding': -1},
      {'itemBottomPadding': 65},
      {'listPaddingLeft': -0.5},
      {'sortMenuIcon': 'unknown'},
      {'sortShowCheck': 'true'},
      {'sortItemHeight': 20},
    ]) {
      expect(() => _parsePage(colWith(extra)), _viewInvalid());
    }
    expect(
      () => _parsePage({'type': 'tag', 'label': 'x', 'fontWeight': 'bold'}),
      _viewInvalid(),
    );
    expect(
      () => _parsePage({'type': 'tag', 'label': 'x', 'backgroundAlpha': 1.2}),
      _viewInvalid(),
    );
    expect(
      // 半径上限统一为解析期 0..32 + 渲染期钳到 G20；33 才是越界。
      () => _parsePage({'type': 'tag', 'label': 'x', 'radius': 33}),
      _viewInvalid(),
    );
    expect(
      () => _parsePage({'type': 'styledText', 'value': 'x', 'fontSize': 50}),
      _viewInvalid(),
    );
    expect(
      () => _parsePage({
        'type': 'segmented',
        'options': ['a', 'b'],
        'topInset': -1,
      }),
      _viewInvalid(),
    );
    expect(
      () => _parsePage(
        {'type': 'styledText', 'value': 'x'},
        extraPage: {
          'listPadding': {'bottomNav': 'yes'},
        },
      ),
      _viewInvalid(),
    );
  });

  testWidgets('未声明新参数时走宿主统一默认（top 10，2026-12-28 全站 UI 对齐批次有意变更）', (
    tester,
  ) async {
    final page = _parsePage({
      'type': 'column',
      'children': [
        {
          'type': 'segmented',
          'options': ['成绩', '考试'],
        },
        {
          'type': 'collection',
          'bind': 'rows',
          'emptyText': '空',
          'sorts': [
            {'label': '按学分', 'field': 'credit'},
          ],
          'item': {
            'type': 'column',
            'children': [
              {'type': 'tag', 'label': '必修'},
              {'type': 'styledText', 'value': '92', 'style': 'title'},
            ],
          },
        },
      ],
    });
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {
            'rows': [
              {'credit': 4},
              {'credit': 3},
            ],
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scrollView = tester.widget<SingleChildScrollView>(
      find.byType(SingleChildScrollView),
    );
    // 宿主默认内距随主题页对齐：top 8 → 10；bottom 仍按悬浮底栏避让。
    expect(scrollView.padding, const EdgeInsets.fromLTRB(16, 10, 16, 94));

    final score = tester.widget<Text>(find.text('92').first);
    expect(score.style?.fontSize, 20);

    final tagText = tester.widget<Text>(find.text('必修').first);
    expect(tagText.style?.fontSize, 8.5);
    expect(tagText.style?.fontWeight, FontWeight.w600);
    final tagContainer = tester.widget<Container>(
      find
          .ancestor(of: find.text('必修').first, matching: find.byType(Container))
          .first,
    );
    expect(
      tagContainer.padding,
      const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
    );
    final tagDecoration = tagContainer.decoration! as BoxDecoration;
    // 徽标未声明 radius 时用 tag 缺省圆角 3（不再是全站 G20）：
    // 小字号徽标套 20 会被压成药丸，声明值生效后缺省也要跟协议一致。
    expect(tagDecoration.borderRadius, BorderRadius.circular(3));
    expect(BorderRadius.circular(3), isNot(BorderRadius.circular(kCardRadius)));

    expect(find.text('排序：默认顺序'), findsOneWidget);
    final popupButton = tester.widget<PopupMenuButton<int>>(
      find.byType(PopupMenuButton<int>),
    );
    expect(popupButton.tooltip, isNull);
  });

  testWidgets('页面根 listPadding、collection itemBottomPadding 与分段 topInset 生效', (
    tester,
  ) async {
    final page = _parsePage(
      {
        'type': 'column',
        'children': [
          {
            'type': 'segmented',
            'options': ['成绩', '考试'],
            'topInset': 4,
          },
          {
            'type': 'collection',
            'bind': 'rows',
            'emptyText': '空',
            'itemBottomPadding': 8,
            'listPaddingLeft': 2,
            'listPaddingTop': 3,
            'listPaddingRight': 4,
            'listPaddingBottom': 5,
            'item': {'type': 'styledText', 'value': '{{name}}'},
          },
        ],
      },
      extraPage: {
        'listPadding': {
          'left': 16,
          'top': 8,
          'right': 16,
          'bottom': 32,
          'bottomNav': false,
        },
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {
            'rows': [
              {'name': '甲课'},
              {'name': '乙课'},
            ],
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scrollView = tester.widget<SingleChildScrollView>(
      find.byType(SingleChildScrollView),
    );
    // bottomNav=false 时底部统一按主题页滚动余量兜底到 40，插件声明的 32 不再生效。
    expect(scrollView.padding, const EdgeInsets.fromLTRB(16, 8, 16, 40));

    expect(
      find.ancestor(
        of: find.text('成绩'),
        matching: find.byWidgetPredicate(
          (w) => w is Padding && w.padding == const EdgeInsets.only(top: 4),
        ),
      ),
      findsOneWidget,
    );

    final paddings = tester
        .widgetList<Padding>(
          find.ancestor(of: find.text('甲课'), matching: find.byType(Padding)),
        )
        .map((w) => w.padding)
        .toList();
    expect(paddings, contains(const EdgeInsets.only(bottom: 8)));
    final outerPaddings = tester
        .widgetList<Padding>(
          find.ancestor(of: find.text('乙课'), matching: find.byType(Padding)),
        )
        .map((w) => w.padding)
        .toList();
    expect(outerPaddings, contains(const EdgeInsets.fromLTRB(2, 3, 4, 5)));
  });

  testWidgets('tag、19px 分数与 G-50 排序菜单视觉和交互对齐', (tester) async {
    final seededCalls = <Map<String, Object?>>[];
    final parsedPage = _parsePage({
      'type': 'collection',
      'id': 'gradesList',
      'bind': 'rows',
      'emptyText': '空',
      'localFilterSort': false,
      'sortAction': 'setGradeFilters',
      'sortVar': 'gradeSort',
      'sortDefaultValue': '',
      'itemBottomPadding': 8,
      'sorts': [
        {'label': '按学分', 'field': 'credit', 'value': 'credit'},
        {'label': '按成绩', 'field': 'score', 'value': 'score'},
        {'label': '按绩点', 'field': 'gradePoint', 'value': 'gpa'},
      ],
      'sortDefaultLabel': '默认顺序',
      'sortInactiveText': '排序',
      'sortTooltip': '排序方式',
      'sortShowCheck': true,
      'sortAccentActive': true,
      'sortMenuIcon': 'swapVert',
      'sortItemHeight': 40,
      'item': {
        'type': 'row',
        'children': [
          {
            'type': 'tag',
            'label': '必修',
            'tone': 'accent',
            'radius': 4,
            'fontSize': 9,
            'backgroundAlpha': 0.12,
          },
          {
            'type': 'styledText',
            'value': '92',
            'style': 'title',
            'fontSize': 19,
          },
        ],
      },
    });
    final withActions = PageDefinition(
      id: parsedPage.id,
      title: parsedPage.title,
      root: parsedPage.root,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: withActions,
          data: const {
            'rows': [
              {'credit': 4},
            ],
          },
          onSeededAction: (action, seed) async {
            expect(action, 'setGradeFilters');
            seededCalls.add(seed);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final tagText = tester.widget<Text>(find.text('必修'));
    expect(tagText.style?.fontSize, 9);
    final tagContainer = tester.widget<Container>(
      find
          .ancestor(of: find.text('必修'), matching: find.byType(Container))
          .first,
    );
    final tagBox = tagContainer.decoration! as BoxDecoration;
    // 声明 radius: 4 的徽标按声明值渲染（曾一律被顶到 kCardRadius）。
    expect(tagBox.borderRadius, BorderRadius.circular(4));
    expect(tagBox.color?.a, closeTo(0.12, 0.001));
    expect(
      tagContainer.padding,
      const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
    );

    final scoreText = tester.widget<Text>(find.text('92'));
    expect(scoreText.style?.fontSize, 19);
    expect(scoreText.style?.fontWeight, FontWeight.w700);

    expect(find.text('排序'), findsOneWidget);
    expect(find.byTooltip('排序方式'), findsOneWidget);
    await tester.tap(find.text('排序'));
    await tester.pumpAndSettle();
    expect(find.text('默认顺序'), findsOneWidget);
    expect(find.text('按学分'), findsOneWidget);
    // 默认顺序这一档现在也带勾选，用户能看出当前排序。
expect(find.byIcon(Icons.check_rounded), findsOneWidget);

    await tester.tap(find.text('按学分').last);
    await tester.pumpAndSettle();
    expect(seededCalls, [
      {'gradeSort': 'credit'},
    ]);
    expect(find.text('按学分'), findsOneWidget);
    expect(find.byTooltip('排序方式'), findsOneWidget);
    final activeSortText = tester.widget<Text>(
      find.descendant(
        of: find.byType(PopupMenuButton<int>),
        matching: find.text('按学分'),
      ),
    );
    expect(activeSortText.style?.fontSize, 11.5);
    expect(activeSortText.style?.fontWeight, FontWeight.w600);
    expect(activeSortText.style?.color, isNotNull);

    await tester.tap(find.text('按学分'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    await tester.tap(find.text('默认顺序'));
    await tester.pumpAndSettle();
    expect(seededCalls.last, {'gradeSort': ''});
    expect(find.text('排序'), findsOneWidget);
  });
}
