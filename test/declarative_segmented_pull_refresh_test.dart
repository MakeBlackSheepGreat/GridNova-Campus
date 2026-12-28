import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';

/// 分段级下拉刷新 + 静默跳过（宿主 1.37.0 / 解 E-08）：成绩与考试是同一页的
/// 两个分段，各自绑不同同步范围；下拉开关关闭时下拉什么都不做且不弹错误。
Map<String, Object?> _segmented({
  Object? pullRefreshActions,
  Object? selected,
}) => {
  'type': 'segmented',
  'id': 'seg',
  'options': ['成绩', '考试'],
  'selected': selected ?? 0,
  'pullRefreshActions': ?pullRefreshActions,
};

Map<String, Object?> _root(Map<String, Object?> segmented) => {
  'type': 'column',
  'children': [
    segmented,
    {'type': 'text', 'value': '合成分段页'},
  ],
};

PageDefinition _parsePage({
  Map<String, Object?>? segmented,
  Object? pullRefreshAction,
  Object? root,
  Map<String, Object?> actions = const {
    'syncGrades': 'syncGrades',
    'syncExams': 'syncExams',
  },
}) {
  final page = <String, Object?>{
    'title': '成绩',
    'actions': actions,
    'root': root ?? _root(segmented ?? _segmented()),
  };
  if (pullRefreshAction != null) page['pullRefreshAction'] = pullRefreshAction;
  return DeclarativeViews.parse({
    'schemaVersion': 2,
    'pages': {'main': page},
  }).page('main')!;
}

Matcher _viewInvalid() =>
    throwsA(isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'));

Future<void> _pumpPage(
  WidgetTester tester,
  PageDefinition page, {
  Map<String, Object?> data = const {},
  Future<void> Function(String action)? onPullRefresh,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: DeclarativePage(
        definition: page,
        data: data,
        onPullRefresh: onPullRefresh,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pullDown(WidgetTester tester) async {
  await tester.fling(
    find.byType(SingleChildScrollView),
    const Offset(0, 320),
    1200,
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pumpAndSettle();
}

void main() {
  test('分段下拉动作：键须为分段文案，值须引用已绑定动作', () {
    final page = _parsePage(
      segmented: _segmented(
        pullRefreshActions: {
          '成绩': 'syncGrades',
          '考试': {'action': 'syncExams', 'skipField': 'examsPullEnabled'},
        },
      ),
    );
    final root = page.root as V2ColumnSpec;
    final segmented = root.children.first as V2SegmentedSpec;
    expect(segmented.pullRefreshActions.keys, ['成绩', '考试']);
    expect(segmented.pullRefreshActions['成绩']!.action, 'syncGrades');
    expect(segmented.pullRefreshActions['考试']!.action, 'syncExams');
    expect(segmented.pullRefreshActions['考试']!.skipField, 'examsPullEnabled');

    // 键必须是已声明的分段文案。
    expect(
      () => _parsePage(
        segmented: _segmented(pullRefreshActions: {'学位': 'syncGrades'}),
      ),
      _viewInvalid(),
    );
    // 值必须已绑定。
    expect(
      () => _parsePage(
        segmented: _segmented(pullRefreshActions: {'成绩': 'unbound'}),
      ),
      _viewInvalid(),
    );
    // 分段下拉只在 column 根页面可用：panel 根里的分段声明同样被拒。
    expect(
      () => _parsePage(
        root: {
          'type': 'panel',
          'children': [
            _segmented(pullRefreshActions: {'成绩': 'syncGrades'}),
          ],
        },
      ),
      _viewInvalid(),
    );
  });

  test('页面级下拉接受 {action, skipField} 对象写法并保留跳过变量', () {
    final page = _parsePage(
      pullRefreshAction: {'action': 'syncGrades', 'skipField': 'pullEnabled'},
    );
    expect(page.pullRefreshAction, 'syncGrades');
    expect(page.pullRefreshSkipField, 'pullEnabled');

    final legacy = _parsePage(pullRefreshAction: 'syncGrades');
    expect(legacy.pullRefreshAction, 'syncGrades');
    expect(legacy.pullRefreshSkipField, isNull);

    expect(
      () => _parsePage(pullRefreshAction: {'skipField': 'pullEnabled'}),
      _viewInvalid(),
    );
    expect(
      () => _parsePage(
        pullRefreshAction: {'action': 'syncGrades', 'unknown': true},
      ),
      _viewInvalid(),
    );
  });

  testWidgets('下拉按当前分段取动作：成绩段走成绩同步，考试段走考试同步', (tester) async {
    final calls = <String>[];
    await _pumpPage(
      tester,
      _parsePage(
        segmented: _segmented(
          pullRefreshActions: const {'成绩': 'syncGrades', '考试': 'syncExams'},
        ),
      ),
      onPullRefresh: (action) async => calls.add(action),
    );
    expect(find.byType(RefreshIndicator), findsOneWidget);
    await _pullDown(tester);
    expect(calls, ['syncGrades']);

    await tester.tap(find.text('考试'));
    await tester.pumpAndSettle();
    await _pullDown(tester);
    expect(calls, ['syncGrades', 'syncExams']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('分段跳过的下拉开关关闭时不装下拉刷新且不执行动作', (tester) async {
    final calls = <String>[];
    await _pumpPage(
      tester,
      _parsePage(
        segmented: _segmented(
          selected: 1,
          pullRefreshActions: const {
            '成绩': 'syncGrades',
            '考试': {'action': 'syncExams', 'skipField': 'examsPullEnabled'},
          },
        ),
      ),
      data: const {'examsPullEnabled': false},
      onPullRefresh: (action) async => calls.add(action),
    );
    expect(find.byType(RefreshIndicator), findsNothing);
    await _pullDown(tester);
    expect(calls, isEmpty);
    expect(find.byType(SnackBar), findsNothing);
    expect(tester.takeException(), isNull);

    // 开关打开后同一分段恢复下拉。
    await _pumpPage(
      tester,
      _parsePage(
        segmented: _segmented(
          selected: 1,
          pullRefreshActions: const {
            '成绩': 'syncGrades',
            '考试': {'action': 'syncExams', 'skipField': 'examsPullEnabled'},
          },
        ),
      ),
      data: const {'examsPullEnabled': true},
      onPullRefresh: (action) async => calls.add(action),
    );
    expect(find.byType(RefreshIndicator), findsOneWidget);
    await _pullDown(tester);
    expect(calls, ['syncExams']);
  });

  testWidgets('页面级跳过变量为 false 时下拉静默无动作', (tester) async {
    final calls = <String>[];
    await _pumpPage(
      tester,
      _parsePage(
        pullRefreshAction: const {
          'action': 'syncGrades',
          'skipField': 'pullEnabled',
        },
      ),
      data: const {'pullEnabled': false},
      onPullRefresh: (action) async => calls.add(action),
    );
    expect(find.byType(RefreshIndicator), findsNothing);
    await _pullDown(tester);
    expect(calls, isEmpty);
    // 变量缺省时不跳过：老制品没有这个字段也不会被误伤。
    await _pumpPage(
      tester,
      _parsePage(
        pullRefreshAction: const {
          'action': 'syncGrades',
          'skipField': 'pullEnabled',
        },
      ),
      onPullRefresh: (action) async => calls.add(action),
    );
    expect(find.byType(RefreshIndicator), findsOneWidget);
    await _pullDown(tester);
    expect(calls, ['syncGrades']);
  });
}
