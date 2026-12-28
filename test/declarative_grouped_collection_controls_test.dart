import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

const Object _absent = Object();

Map<String, Object?> _doc(Map<String, Object?> root) => {
  'schemaVersion': 2,
  'pages': {
    'home': {'title': '培养方案', 'root': root},
  },
};

Map<String, Object?> _node({
  Object? showControls = _absent,
  String id = 'planCourseGroups',
  String countTemplate = '{{count}} 门课程',
  String sumTemplate = '{{sum}} 学分',
  List<String> initialExpanded = const ['2026-2027-1'],
  int defaultDimension = 0,
}) {
  final node = <String, Object?>{
    'type': 'groupedCollection',
    'id': id,
    'bind': 'planCourseGroups',
    'defaultDimension': defaultDimension,
    'dimensions': [
      {
        'label': '按学期',
        'field': 'semester',
        'order': ['2026-2027-1'],
      },
      {'label': '按状态', 'field': 'status'},
    ],
    'initialExpanded': initialExpanded,
    'countTemplate': countTemplate,
    'sumField': 'credit',
    'sumTemplate': sumTemplate,
    'item': {
      'type': 'styledText',
      'value': {'field': 'courseName'},
    },
  };
  if (!identical(showControls, _absent)) node['showControls'] = showControls;
  return node;
}

const _data = {
  'planCourseGroups': [
    {
      'courseName': '高等数学 A',
      'semester': '2026-2027-1',
      'status': '未修',
      'credit': 3,
    },
    {
      'courseName': '大学物理 B',
      'semester': '2026-2027-1',
      'status': '已修',
      'credit': 2,
    },
    {
      'courseName': '程序设计基础',
      'semester': '2026-2027-2',
      'status': '未修',
      'credit': 1.5,
    },
  ],
};

const _longData = {
  'planCourseGroups': [
    {
      'courseName': '高等数学 A（含习题课与实践环节）',
      'semester': '2026-2027 学年第一学期（1-16 周）',
      'status': '未修',
      'credit': 6,
    },
    {
      'courseName': '大学物理 B',
      'semester': '2026-2027 学年第一学期（1-16 周）',
      'status': '已修',
      'credit': 3.5,
    },
    {
      'courseName': '程序设计基础',
      'semester': '2026-2027 学年第二学期',
      'status': '未修',
      'credit': 3.5,
    },
  ],
};

Future<void> _pump(
  WidgetTester tester,
  Map<String, Object?> root, {
  Map<String, Object?> data = _data,
  double width = 360,
  double height = 720,
  double textScale = 1.0,
}) async {
  final size = Size(width, height);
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
  test('showControls 缺省为 true 且不改动既有维度声明', () {
    final node =
        DeclarativeViews.parse(_doc(_node())).page('home')!.root
            as V2GroupedCollectionSpec;
    expect(node.showControls, isTrue);
    expect(node.dimensions.length, 2);
    expect(node.defaultDimension, 0);
    expect(node.initialExpanded, ['2026-2027-1']);
    expect(node.countTemplate, '{{count}} 门课程');
    expect(node.sumTemplate, '{{sum}} 学分');
    expect(node.filterAllLabel, '全部');

    final explicit =
        DeclarativeViews.parse(
              _doc(_node(showControls: true)),
            ).page('home')!.root
            as V2GroupedCollectionSpec;
    expect(explicit.showControls, isTrue);

    final hidden =
        DeclarativeViews.parse(
              _doc(_node(showControls: false)),
            ).page('home')!.root
            as V2GroupedCollectionSpec;
    expect(hidden.showControls, isFalse);
  });

  test('showControls 只接受布尔值', () {
    for (final value in <Object?>['false', 0, 1, const <String, Object?>{}]) {
      expect(
        () => DeclarativeViews.parse(_doc(_node(showControls: value))),
        throwsA(
          isA<PluginFailure>()
              .having((failure) => failure.code, 'code', 'VIEW_INVALID')
              .having(
                (failure) => failure.message,
                'message',
                contains('showControls'),
              ),
        ),
        reason: 'showControls=$value 应被拒绝',
      );
    }
  });

  testWidgets('默认 true 时维度分段与二级 chips 逐项不变', (tester) async {
    await _pump(tester, _node());

    expect(find.text('按学期'), findsOneWidget);
    expect(find.text('按状态'), findsOneWidget);
    expect(find.text('全部'), findsOneWidget);
    expect(find.text('2026-2027-1 · 2'), findsOneWidget);
    expect(find.text('2026-2027-2 · 1'), findsOneWidget);
    expect(find.text('2026-2027-1'), findsOneWidget);
    expect(find.text('2 门课程'), findsOneWidget);
    expect(find.text('5.0 学分'), findsOneWidget);
    expect(find.text('高等数学 A'), findsOneWidget);
    expect(find.text('程序设计基础'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('showControls:false 隐藏两层过滤、保留组头合计与初始展开', (tester) async {
    await _pump(tester, _node(showControls: false));

    expect(find.text('按学期'), findsNothing);
    expect(find.text('按状态'), findsNothing);
    expect(find.text('全部'), findsNothing);
    expect(find.text('2026-2027-1 · 2'), findsNothing);
    expect(find.text('2026-2027-2 · 1'), findsNothing);

    expect(find.text('2026-2027-1'), findsOneWidget);
    expect(find.text('2 门课程'), findsOneWidget);
    expect(find.text('5.0 学分'), findsOneWidget);
    expect(find.text('高等数学 A'), findsOneWidget);
    expect(find.text('大学物理 B'), findsOneWidget);

    expect(find.text('2026-2027-2'), findsOneWidget);
    expect(find.text('1 门课程'), findsOneWidget);
    expect(find.text('1.5 学分'), findsOneWidget);
    expect(find.text('程序设计基础'), findsNothing);

    await tester.tap(find.text('2026-2027-2'));
    await tester.pumpAndSettle();
    expect(find.text('程序设计基础'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('showControls:false 且无任何分组时保留空态文案', (tester) async {
    await _pump(
      tester,
      {..._node(showControls: false), 'emptyText': '本学期还没有课程'},
      data: const {'planCourseGroups': <Object?>[]},
    );
    expect(find.text('按学期'), findsNothing);
    expect(find.text('全部'), findsNothing);
    expect(find.text('本学期还没有课程'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('320dp 窄屏下超长组名省略而不溢出', (tester) async {
    await _pump(
      tester,
      _node(
        showControls: false,
        id: 'longSemester',
        countTemplate: '{{count}} 门',
        sumTemplate: '{{sum}} 学分',
        initialExpanded: const ['2026-2027 学年第一学期（1-16 周）'],
      ),
      data: _longData,
      width: 320,
      textScale: 1.3,
    );
    expect(find.text('按学期'), findsNothing);
    expect(find.text('全部'), findsNothing);
    expect(find.text('2026-2027 学年第一学期（1-16 周）'), findsOneWidget);
    expect(find.text('2 门'), findsOneWidget);
    expect(find.text('9.5 学分'), findsOneWidget);
    expect(find.text('高等数学 A（含习题课与实践环节）'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('showControls:false 一律按 defaultDimension 分组，忽略残留维度切换与筛选', (
    tester,
  ) async {
    await _pump(tester, _node());
    expect(find.text('2026-2027-1'), findsOneWidget);

    await tester.ensureVisible(find.text('2026-2027-2 · 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2026-2027-2 · 1'));
    await tester.pumpAndSettle();
    expect(find.text('2026-2027-1'), findsNothing);

    await _pump(tester, _node(showControls: false));
    expect(find.text('2026-2027-1'), findsOneWidget);
    expect(find.text('2026-2027-2'), findsOneWidget);
    expect(find.text('全部'), findsNothing);

    await _pump(tester, _node());
    await tester.tap(find.text('按状态'));
    await tester.pumpAndSettle();
    expect(find.text('未修'), findsOneWidget);
    expect(find.text('已修'), findsOneWidget);
    expect(find.text('2026-2027-1'), findsNothing);

    await _pump(tester, _node(showControls: false));
    expect(find.text('按学期'), findsNothing);
    expect(find.text('按状态'), findsNothing);
    expect(find.text('2026-2027-1'), findsOneWidget);
    expect(find.text('2026-2027-2'), findsOneWidget);
    expect(find.text('未修'), findsNothing);
    expect(find.text('已修'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('维度分段、筛选 chips 与组头暴露可访问语义状态', (tester) async {
    await _pump(tester, _node());

    Semantics semanticsWhere(
      String label,
      bool Function(SemanticsProperties properties) test,
    ) => tester
        .widgetList<Semantics>(
          find.ancestor(of: find.text(label), matching: find.byType(Semantics)),
        )
        .firstWhere((semantics) => test(semantics.properties));

    Semantics selectable(String label) =>
        semanticsWhere(label, (properties) => properties.selected != null);
    Semantics expandable(String label) =>
        semanticsWhere(label, (properties) => properties.expanded != null);

    expect(selectable('按学期').properties.selected, isTrue);
    expect(selectable('按状态').properties.selected, isFalse);
    expect(selectable('按学期').properties.button, isTrue);
    expect(selectable('按学期').properties.inMutuallyExclusiveGroup, isTrue);

    expect(selectable('全部').properties.selected, isTrue);
    expect(selectable('2026-2027-1 · 2').properties.selected, isFalse);

    expect(expandable('2026-2027-1').properties.expanded, isTrue);
    expect(expandable('2026-2027-1').properties.button, isTrue);

    await tester.tap(find.text('2026-2027-1'));
    await tester.pumpAndSettle();
    expect(expandable('2026-2027-1').properties.expanded, isFalse);
    expect(tester.takeException(), isNull);
  });
}
