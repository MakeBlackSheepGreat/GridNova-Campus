import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';

Map<String, Object?> _doc({Map<String, Object?>? segmentActions}) => {
  'schemaVersion': 2,
  'pages': {
    'academics': {
      'title': '学业',
      'actions': {
        'refresh': 'refresh',
        'loadEvaluations': 'loadEvaluations',
        'loadSelection': 'loadSelectionStatus',
      },
      'root': {
        'type': 'column',
        'children': [
          {
            'type': 'segmented',
            'id': 'academicsSegment',
            'options': ['成绩', '考试', '评价', '选课'],
            if (segmentActions != null) ...{'segmentActions': segmentActions},
          },
          {'type': 'text', 'value': {'field': 'hint'}},
        ],
      },
    },
  },
};

PageDefinition _page([Map<String, Object?>? doc]) =>
    DeclarativeViews.parse(doc ?? _doc()).page('academics')!;

void main() {
  test('segmentActions 解析为分段文案到动作的映射', () {
    final page = _page(
      _doc(
        segmentActions: const {
          '评价': 'loadEvaluations',
          '选课': 'loadSelection',
        },
      ),
    );
    final node = viewNodesOf(page.root).whereType<V2SegmentedSpec>().single;
    expect(node.segmentActions['评价'], 'loadEvaluations');
    expect(node.segmentActions['选课'], 'loadSelection');
  });

  test('segmentActions 的分段文案与动作都必须合法', () {
    void expectInvalid(Map<String, Object?> doc) => expect(
      () => DeclarativeViews.parse(doc),
      throwsA(isA<PluginFailure>()),
    );
    // 未声明的分段文案。
    expectInvalid(_doc(segmentActions: const {'不存在': 'loadEvaluations'}));
    // 未绑定的动作。
    expectInvalid(_doc(segmentActions: const {'评价': 'ghost'}));
  });

  testWidgets('切换分段时派发一次，来源是 segment；切回不重复派发', (tester) async {
    final calls = <({String action, DeclarativeActionSource source})>[];
    final page = _page(
      _doc(
        segmentActions: const {
          '评价': 'loadEvaluations',
          '选课': 'loadSelection',
        },
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {'hint': 'x'},
          onActionWithSource: (action, source) =>
              calls.add((action: action, source: source)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls, isEmpty, reason: '默认分段不触发切换动作');

    await tester.tap(find.text('评价'));
    await tester.pumpAndSettle();
    expect(calls, hasLength(1));
    expect(calls.single.action, 'loadEvaluations');
    expect(calls.single.source, DeclarativeActionSource.segment);

    await tester.tap(find.text('成绩'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('评价'));
    await tester.pumpAndSettle();
    expect(calls, hasLength(1), reason: '同一分段在同一页实例只加载一次');

    await tester.tap(find.text('选课'));
    await tester.pumpAndSettle();
    expect(calls, hasLength(2));
    expect(calls.last.action, 'loadSelection');
  });
}
