import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';

Map<String, Object?> _manageNode({String label = '管理板块'}) => {
  'type': 'manage',
  'label': label,
  'title': '调整板块顺序',
  'hint': '拖动调整顺序，点击图标固定或隐藏',
  'action': 'saveManage',
  'orderField': 'sectionOrder',
  'pinnedField': 'sectionPinned',
  'hiddenField': 'sectionHidden',
  'items': [
    {'id': 'alpha', 'label': '甲板块'},
    {'id': 'beta', 'label': '乙板块'},
  ],
};

PageDefinition _pageWithRoot(List<Object?> rootChildren) {
  final views = DeclarativeViews.parse({
    'schemaVersion': 2,
    'pages': {
      'sample': {
        'title': '示例页面',
        'root': {'type': 'column', 'gap': 10, 'children': rootChildren},
      },
    },
  });
  return views.page('sample')!;
}

Future<void> _pumpPage(
  WidgetTester tester,
  PageDefinition page, {
  Size size = const Size(360, 720),
  double textScale = 1.0,
  void Function(String, Map<String, Object?>)? onSeededAction,
}) async {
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
          definition: page,
          data: const {
            'sectionOrder': <String>['alpha', 'beta'],
            'sectionPinned': <String>[],
            'sectionHidden': <String>[],
          },
          onAction: (_) {},
          onSeededAction: onSeededAction == null
              ? null
              : (action, seed) async => onSeededAction(action, seed),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('根 column 首项 manage 移到 AppBar，正文无重复且窄屏用图标', (tester) async {
    final page = _pageWithRoot([
      _manageNode(label: '管理板块'),
      {'type': 'styledText', 'value': '正文内容'},
    ]);
    await _pumpPage(tester, page);

    final appBar = find.byType(AppBar);
    expect(appBar, findsOneWidget);
    expect(
      find.descendant(of: appBar, matching: find.byTooltip('管理板块')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(SingleChildScrollView),
        matching: find.byIcon(Icons.tune_rounded),
      ),
      findsNothing,
    );
    expect(find.text('正文内容'), findsOneWidget);

    final bodyColumn = tester.widget<Column>(
      find
          .descendant(
            of: find.byType(SingleChildScrollView),
            matching: find.byType(Column),
          )
          .first,
    );
    expect(bodyColumn.children.length, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('全零 padding 唯一包裹 manage 同样上移，非零 padding 保持原位', (tester) async {
    final wrapped = _pageWithRoot([
      {
        'type': 'padding',
        'left': 0,
        'top': 0,
        'right': 0,
        'bottom': 0,
        'children': [_manageNode(label: '自定义顺序')],
      },
      {'type': 'styledText', 'value': '后续内容'},
    ]);
    await _pumpPage(tester, wrapped);
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byTooltip('自定义顺序'),
      ),
      findsOneWidget,
    );
    expect(find.text('自定义顺序'), findsNothing);

    final padded = _pageWithRoot([
      {
        'type': 'padding',
        'left': 4,
        'top': 0,
        'right': 0,
        'bottom': 0,
        'children': [_manageNode(label: '正文管理')],
      },
    ]);
    await _pumpPage(tester, padded);
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byIcon(Icons.tune_rounded),
      ),
      findsNothing,
    );
    expect(find.text('正文管理'), findsOneWidget);
  });

  testWidgets('大字号与窄屏用图标保留 tooltip，宽屏常规字号显示短文案，对话框可保存', (tester) async {
    final page = _pageWithRoot([
      _manageNode(label: '管理首页板块'),
      {'type': 'styledText', 'value': '正文内容'},
    ]);
    String? savedAction;
    Map<String, Object?>? savedSeed;
    await _pumpPage(
      tester,
      page,
      size: const Size(900, 800),
      textScale: 1.35,
      onSeededAction: (action, seed) {
        savedAction = action;
        savedSeed = seed;
      },
    );

    final iconButton = find.descendant(
      of: find.byType(AppBar),
      matching: find.byType(IconButton),
    );
    expect(iconButton, findsOneWidget);
    expect(find.byTooltip('管理首页板块'), findsOneWidget);
    expect(find.text('管理首页板块'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(iconButton);
    await tester.pumpAndSettle();
    expect(find.text('调整板块顺序'), findsOneWidget);
    expect(find.text('甲板块'), findsOneWidget);
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(savedAction, 'saveManage');
    expect(savedSeed?['sectionOrder'], ['alpha', 'beta']);

    await _pumpPage(tester, page, size: const Size(900, 800), textScale: 1.0);
    expect(find.text('管理'), findsOneWidget);
    expect(find.text('管理首页板块'), findsNothing);
  });

  testWidgets('首项不是 manage 或 manage 不在首项时不自动移动', (tester) async {
    final secondManage = _pageWithRoot([
      {'type': 'styledText', 'value': '顶部说明'},
      _manageNode(label: '原位管理'),
    ]);
    await _pumpPage(tester, secondManage, size: const Size(900, 800));
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byIcon(Icons.tune_rounded),
      ),
      findsNothing,
    );
    expect(find.text('原位管理'), findsOneWidget);
  });
}
