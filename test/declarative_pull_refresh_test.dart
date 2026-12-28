import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_import.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/ui/external_plugin_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

const String _pluginId = 'org.demo.pullrefresh';

Map<String, Object?> _manifest() => {
  'schemaVersion': 2,
  'id': _pluginId,
  'name': '下拉刷新演示',
  'description': 'pullRefreshAction 编排测试',
  'functionType': 'page',
  'category': 'tools',
  'version': '0.1.0',
  'hostRange': '>=1.10.0 <2.0.0',
  'license': 'MIT',
  'permissions': [
    {
      'capability': 'network.request',
      'origins': ['https://school.example'],
    },
    {'capability': 'data.write', 'origins': <Object?>[]},
  ],
  'dependencies': <Object?>[],
  'entry': {'flows': 'flows.json', 'views': 'views.json'},
  'contributes': [
    {'slot': 'ui.page', 'flow': 'syncA', 'view': 'main'},
  ],
};

Map<String, Object?> _flow(String id, {required String summary}) => {
  'id': id,
  'steps': [
    {'id': 'setWriteback', 'op': 'set', 'value': true, 'saveAs': 'writeback'},
    {
      'id': 'setSummary',
      'op': 'set',
      'value': summary,
      'saveAs': 'syncSummary',
    },
    {
      'id': 'emitWriteback',
      'op': 'emit',
      'input': 'writeback',
      'saveAs': 'writeback',
    },
    {
      'id': 'emitSummary',
      'op': 'emit',
      'input': 'syncSummary',
      'saveAs': 'syncSummary',
    },
  ],
};

Map<String, Object?> _failingFlow(String id) => {
  'id': id,
  'steps': [
    {'id': 'setSourceOk', 'op': 'set', 'value': false, 'saveAs': 'sourceOk'},
    {
      'id': 'assertOk',
      'op': 'assert',
      'input': 'sourceOk',
      'equals': true,
      'message': '合成源失败',
    },
  ],
};

Map<String, Object?> _flows() => {
  'schemaVersion': 2,
  'flows': {
    'initMain': {
      'id': 'initMain',
      'steps': [
        {'id': 'setA', 'op': 'set', 'value': true, 'saveAs': 'aEnabled'},
        {'id': 'setB', 'op': 'set', 'value': true, 'saveAs': 'bEnabled'},
        {
          'id': 'emitA',
          'op': 'emit',
          'input': 'aEnabled',
          'saveAs': 'aEnabled',
        },
        {
          'id': 'emitB',
          'op': 'emit',
          'input': 'bEnabled',
          'saveAs': 'bEnabled',
        },
      ],
    },
    'syncA': _flow('syncA', summary: 'A 完成'),
    'syncB': _flow('syncB', summary: 'B 完成'),
    'syncFail': _failingFlow('syncFail'),
  },
};

Map<String, Object?> _views({
  Map<String, Object?> actions = const {
    'syncA': 'syncA',
    'syncB': 'syncB',
    'syncFail': 'syncFail',
  },
  Map<String, Object?> sourceSync = const {},
  String? pullRefreshAction,
  String? onLoad,
}) {
  final page = <String, Object?>{
    'title': '下拉',
    'actions': actions,
    'root': {
      'type': 'column',
      'children': [
        {'type': 'button', 'label': '完整同步', 'action': 'syncA'},
        {'type': 'styledText', 'value': '合成页面'},
      ],
    },
  };
  if (sourceSync.isNotEmpty) page['sourceSync'] = sourceSync;
  if (pullRefreshAction != null) page['pullRefreshAction'] = pullRefreshAction;
  if (onLoad != null) page['onLoad'] = onLoad;
  return {
    'schemaVersion': 2,
    'pages': {'main': page},
  };
}

ExternalPlugin _plugin({
  Map<String, Object?> actions = const {
    'syncA': 'syncA',
    'syncB': 'syncB',
    'syncFail': 'syncFail',
  },
  Map<String, Object?> sourceSync = const {},
  String? pullRefreshAction,
  String? onLoad,
}) => ExternalPlugin.fromJson(
  manifestSource: jsonEncode(_manifest()),
  flowsSource: jsonEncode(_flows()),
  viewsSource: jsonEncode(
    _views(
      actions: actions,
      sourceSync: sourceSync,
      pullRefreshAction: pullRefreshAction,
      onLoad: onLoad,
    ),
  ),
);

Map<String, Object?> _entry(String action, String sourceId) => {
  'action': action,
  'sourceId': sourceId,
  'enabledField': '${sourceId}Enabled',
};

Map<String, Object?> _chainManifest() => {
  'schemaVersion': 2,
  'id': 'org.demo.grades.pullchain',
  'name': '成绩下拉链',
  'description': '下拉刷新跟随筛选动作的合成回归',
  'functionType': 'page',
  'category': 'tools',
  'version': '0.1.0',
  'hostRange': '>=1.10.0 <2.0.0',
  'license': 'MIT',
  'permissions': [
    {
      'capability': 'network.request',
      'origins': ['https://school.example'],
    },
    {'capability': 'data.write', 'origins': <Object?>[]},
  ],
  'dependencies': <Object?>[],
  'entry': {'flows': 'flows.json', 'views': 'views.json'},
  'contributes': [
    {'slot': 'ui.page', 'flow': 'refresh', 'view': 'main'},
  ],
};

Map<String, Object?> _chainFlows() {
  final rows = [
    for (var i = 0; i < 8; i++)
      {'courseName': '课程$i', 'score': 80 + i, 'passed': true},
  ];
  return {
    'schemaVersion': 2,
    'flows': {
      'refresh': {
        'id': 'refresh',
        'steps': [
          // 成绩同步只落原始行与「待筛选」中间态，筛选由跟随动作负责。
          {
            'id': 'rows',
            'op': 'set',
            'value': rows,
            'saveAs': 'gradeDegreeRows',
          },
          {
            'id': 'emitDegreeRows',
            'op': 'emit',
            'input': 'gradeDegreeRows',
            'saveAs': 'gradeDegreeRows',
          },
          {
            'id': 'clearRows',
            'op': 'set',
            'value': <Object?>[],
            'saveAs': 'gradeFilteredRows',
          },
          {
            'id': 'emitRows',
            'op': 'emit',
            'input': 'gradeFilteredRows',
            'saveAs': 'gradeFilteredRows',
          },
          {
            'id': 'clearCount',
            'op': 'set',
            'value': 0,
            'saveAs': 'gradeFilteredCount',
          },
          {
            'id': 'emitCount',
            'op': 'emit',
            'input': 'gradeFilteredCount',
            'saveAs': 'gradeFilteredCount',
          },
          {'id': 'pending', 'op': 'set', 'value': '待筛选', 'saveAs': 'filterRan'},
          {
            'id': 'emitPending',
            'op': 'emit',
            'input': 'filterRan',
            'saveAs': 'filterRan',
          },
        ],
      },
      'setGradeFilters': {
        'id': 'setGradeFilters',
        'steps': [
          {
            'id': 'copy',
            'op': 'append_list',
            'inputs': ['gradeDegreeRows'],
            'saveAs': 'shown',
          },
          {
            'id': 'emitShown',
            'op': 'emit',
            'input': 'shown',
            'saveAs': 'gradeFilteredRows',
          },
          {
            'id': 'count',
            'op': 'count_list',
            'input': 'shown',
            'saveAs': 'shownCount',
          },
          {
            'id': 'emitShownCount',
            'op': 'emit',
            'input': 'shownCount',
            'saveAs': 'gradeFilteredCount',
          },
          {'id': 'done', 'op': 'set', 'value': '筛选已执行', 'saveAs': 'filterRan'},
          {
            'id': 'emitDone',
            'op': 'emit',
            'input': 'filterRan',
            'saveAs': 'filterRan',
          },
        ],
      },
    },
  };
}

Map<String, Object?> _chainViews() => {
  'schemaVersion': 2,
  'pages': {
    'main': {
      'title': '成绩',
      'pullRefreshAction': 'refresh',
      'actions': {'refresh': 'refresh', 'setGradeFilters': 'setGradeFilters'},
      'actionFollowUps': {
        'refresh': ['setGradeFilters'],
      },
      'root': {
        'type': 'column',
        'children': [
          {'type': 'styledText', 'value': '{{filterRan}}'},
          {'type': 'styledText', 'value': '{{gradeFilteredCount}} 门'},
          {
            'type': 'collection',
            'id': 'list',
            'bind': 'gradeFilteredRows',
            'titleField': 'courseName',
            'emptyText': '暂无成绩',
            'item': {'type': 'styledText', 'value': '{{courseName}}'},
          },
        ],
      },
    },
  },
};

ExternalPlugin _chainPlugin() => ExternalPlugin.fromJson(
  manifestSource: jsonEncode(_chainManifest()),
  flowsSource: jsonEncode(_chainFlows()),
  viewsSource: jsonEncode(_chainViews()),
  hostVersion: '1.10.0',
);

class _PullState extends AppState {
  final List<String> previewSourceIds = [];
  final List<String> committedSourceIds = [];

  @override
  Future<DeclarativeWritebackResult> applyDeclarativeImport({
    required String sourceId,
    required Map<String, Object?> outputs,
    bool dryRun = true,
  }) async {
    if (dryRun) {
      previewSourceIds.add(sourceId);
      return const DeclarativeWritebackResult(
        addedCourses: 1,
        addedSessions: 1,
        addedGrades: 0,
        addedExams: 0,
        updated: 0,
        dryRun: true,
        saved: false,
      );
    }
    committedSourceIds.add(sourceId);
    return const DeclarativeWritebackResult(
      addedCourses: 1,
      addedSessions: 1,
      addedGrades: 0,
      addedExams: 0,
      updated: 0,
      dryRun: false,
      saved: true,
    );
  }
}

PageDefinition _parsePage({
  Map<String, Object?> actions = const {'sync': 'sync'},
  Map<String, Object?> sourceSync = const {},
  Object? pullRefreshAction,
  Map<String, Object?>? root,
}) {
  final page = <String, Object?>{
    'title': '下拉',
    'actions': actions,
    'root':
        root ??
        {
          'type': 'column',
          'children': [
            {'type': 'text', 'value': 'ok'},
          ],
        },
  };
  if (sourceSync.isNotEmpty) page['sourceSync'] = sourceSync;
  if (pullRefreshAction != null) page['pullRefreshAction'] = pullRefreshAction;
  return DeclarativeViews.parse({
    'schemaVersion': 2,
    'pages': {'main': page},
  }).page('main')!;
}

Matcher _viewInvalid() =>
    throwsA(isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'));

Future<void> _pumpDeclarativePage(
  WidgetTester tester,
  PageDefinition page, {
  Future<void> Function(String action)? onPullRefresh,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: DeclarativePage(
        definition: page,
        data: const {},
        onPullRefresh: onPullRefresh,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pullDown(WidgetTester tester, Finder target) async {
  await tester.fling(target, const Offset(0, 320), 1200);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _pumpFrames(WidgetTester tester, [int frames = 8]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _waitUntil(
  WidgetTester tester,
  bool Function() predicate, {
  int frames = 120,
}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    if (predicate()) {
      await tester.pump();
      return;
    }
  }
  fail('条件在限定帧内未满足');
}

DeclarativePage _pageWidget(WidgetTester tester) =>
    tester.widget<DeclarativePage>(find.byType(DeclarativePage));

Future<void> _mountPluginPage(
  WidgetTester tester,
  AppState state,
  ExternalPlugin plugin,
) async {
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: state,
      child: MaterialApp(
        home: ExternalPluginPage(
          key: UniqueKey(),
          pluginId: _pluginId,
          viewId: 'main',
          pluginOverride: plugin,
          grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
        ),
      ),
    ),
  );
  await _pumpFrames(tester, 4);
}

void main() {
  test('pullRefreshAction 缺省为 null，且仅接受已绑定动作与 column 根页面', () {
    expect(_parsePage().pullRefreshAction, isNull);
    expect(_parsePage(pullRefreshAction: 'sync').pullRefreshAction, 'sync');
    expect(
      _parsePage(
        sourceSync: {
          'full': [_entry('sync', 'a')],
        },
        pullRefreshAction: 'full',
      ).pullRefreshAction,
      'full',
    );

    expect(() => _parsePage(pullRefreshAction: 'unbound'), _viewInvalid());
    expect(
      () => _parsePage(
        pullRefreshAction: 'sync',
        root: {'type': 'text', 'value': 'ok'},
      ),
      _viewInvalid(),
    );
    expect(
      DeclarativeViews.parse({
        'schemaVersion': 1,
        'pages': {
          'main': {
            'title': '下拉',
            'root': {'type': 'text', 'value': 'ok'},
          },
        },
      }),
      isA<DeclarativeViews>(),
    );
    expect(
      () => DeclarativeViews.parse({
        'schemaVersion': 1,
        'pages': {
          'main': {
            'title': '下拉',
            'pullRefreshAction': 'sync',
            'root': {'type': 'text', 'value': 'ok'},
          },
        },
      }),
      _viewInvalid(),
    );
  });

  testWidgets('声明后短内容页面也能下拉，并且只执行该动作一次', (tester) async {
    final calls = <String>[];
    await _pumpDeclarativePage(
      tester,
      _parsePage(pullRefreshAction: 'sync'),
      onPullRefresh: (action) async => calls.add(action),
    );
    expect(find.byType(RefreshIndicator), findsOneWidget);
    await _pullDown(tester, find.byType(SingleChildScrollView));
    await tester.pumpAndSettle();
    expect(calls, ['sync']);
  });

  testWidgets('未声明 pullRefreshAction 时不安装下拉刷新且不触发动作', (tester) async {
    final calls = <String>[];
    await _pumpDeclarativePage(
      tester,
      _parsePage(),
      onPullRefresh: (action) async => calls.add(action),
    );
    expect(find.byType(RefreshIndicator), findsNothing);
    await _pullDown(tester, find.byType(SingleChildScrollView));
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
  });

  testWidgets('下拉期间保持加载指示，动作结束后收起', (tester) async {
    final pending = Completer<void>();
    await _pumpDeclarativePage(
      tester,
      _parsePage(pullRefreshAction: 'sync'),
      onPullRefresh: (_) => pending.future,
    );
    await _pullDown(tester, find.byType(SingleChildScrollView));
    expect(find.byType(RefreshProgressIndicator), findsOneWidget);
    pending.complete();
    await tester.pumpAndSettle();
    expect(find.byType(RefreshProgressIndicator), findsNothing);
  });

  testWidgets('插件页下拉执行数据源组一次，逐源各运行一次且不重复授权', (tester) async {
    final plugin = _plugin(
      actions: const {
        'initMain': 'initMain',
        'syncA': 'syncA',
        'syncB': 'syncB',
      },
      sourceSync: {
        'full': [_entry('syncA', 'a'), _entry('syncB', 'b')],
      },
      pullRefreshAction: 'full',
      onLoad: 'initMain',
    );
    final state = _PullState();
    addTearDown(state.dispose);
    await _mountPluginPage(tester, state, plugin);
    await _waitUntil(
      tester,
      () => _pageWidget(tester).data['aEnabled'] == true,
    );
    await _pullDown(tester, find.byType(SingleChildScrollView));
    await _pumpFrames(tester, 4);
    await _waitUntil(
      tester,
      () =>
          (_pageWidget(tester).data['sourceSyncResults'] as List?)?.length == 2,
    );
    expect(state.committedSourceIds, [_pluginId, _pluginId]);
    expect(state.previewSourceIds, [_pluginId, _pluginId]);
    expect(find.byType(RefreshIndicator), findsOneWidget);
  });

  testWidgets('插件页下拉失败时给出错误提示', (tester) async {
    final plugin = _plugin(
      actions: const {'syncA': 'syncFail'},
      pullRefreshAction: 'syncA',
    );
    final state = _PullState();
    addTearDown(state.dispose);
    await _mountPluginPage(tester, state, plugin);
    await _pumpFrames(tester);
    await _pullDown(tester, find.byType(SingleChildScrollView));
    await _waitUntil(tester, () => find.text('合成源失败').evaluate().isNotEmpty);
    expect(state.committedSourceIds, isEmpty);
  });

  testWidgets('成绩页形态下拉执行 refresh 并跟随 setGradeFilters，且不弹同步确认', (tester) async {
    final plugin = _chainPlugin();
    final state = _PullState();
    addTearDown(state.dispose);
    await _mountPluginPage(tester, state, plugin);

    expect(find.byType(RefreshIndicator), findsOneWidget);
    expect(find.text('待筛选'), findsNothing);
    expect(find.text('暂无成绩'), findsOneWidget);

    await _pullDown(tester, find.byType(SingleChildScrollView));
    await _waitUntil(tester, () => find.text('筛选已执行').evaluate().isNotEmpty);
    await _pumpFrames(tester, 4);

    expect(find.text('筛选已执行'), findsOneWidget);
    expect(find.text('待筛选'), findsNothing);

    final data = _pageWidget(tester).data;
    expect(data['filterRan'], '筛选已执行');
    expect(data['gradeFilteredCount'], 8);
    expect((data['gradeFilteredRows'] as List?)?.length, 8);

    // 下拉刷新直接执行声明动作：既不插授权/同步确认弹窗，也不停留加载指示。
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(RefreshProgressIndicator), findsNothing);
    expect(find.text('该插件尚未获得本机运行授权，请前往插件管理页启用后使用。'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
