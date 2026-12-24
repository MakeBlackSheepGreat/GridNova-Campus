import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_import.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_manifest.dart';
import 'package:gridnova_campus/ui/external_plugin_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

const String _pluginId = 'org.demo.sourcesync';

Map<String, Object?> _manifest() => {
  'schemaVersion': 2,
  'id': _pluginId,
  'name': '多源同步演示',
  'description': 'sourceSync 编排测试',
  'functionType': 'page',
  'category': 'tools',
  'version': '0.1.0',
  'hostRange': '>=1.0.0 <2.0.0',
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
    {'slot': 'ui.page', 'flow': 'refreshSources', 'view': 'auth'},
  ],
};

Map<String, Object?> _stepSet(Object? value, String saveAs) => {
  'id': saveAs,
  'op': 'set',
  'value': value,
  'saveAs': saveAs,
};

Map<String, Object?> _stepEmit(String input, [String? saveAs]) => {
  'id': 'emit${input[0].toUpperCase()}${input.substring(1)}',
  'op': 'emit',
  'input': input,
  'saveAs': saveAs ?? input,
};

Map<String, Object?> _sourceFlow({
  required String id,
  bool fail = false,
  String? sourceId,
  String summary = '已同步',
}) {
  final steps = <Map<String, Object?>>[
    if (fail) ...[
      _stepSet(false, 'sourceOk'),
      {
        'id': 'assertOk',
        'op': 'assert',
        'input': 'sourceOk',
        'equals': true,
        'message': '合成源失败',
      },
    ],
    _stepSet(true, 'writeback'),
    _stepSet(summary, 'syncSummary'),
    if (sourceId != null) _stepSet(sourceId, 'sourceId'),
    _stepEmit('writeback'),
    _stepEmit('syncSummary'),
    if (sourceId != null) _stepEmit('sourceId'),
  ];
  return {'id': id, 'steps': steps};
}

Map<String, Object?> _flows({
  bool matrixEnabled = true,
  bool aexpEnabled = true,
  bool includeLogin = false,
  bool includeLegacy = false,
}) => {
  'schemaVersion': 2,
  'flows': {
    'refreshSources': {
      'id': 'refreshSources',
      'steps': [
        _stepSet(true, 'jwglxtEnabled'),
        _stepSet(aexpEnabled, 'aexpEnabled'),
        _stepSet(matrixEnabled, 'matrixEnabled'),
        _stepSet(false, 'legacyRan'),
        _stepSet('未同步', 'jwglxtStatusLabel'),
        _stepSet('neutral', 'jwglxtStatusTone'),
        _stepEmit('jwglxtEnabled'),
        _stepEmit('aexpEnabled'),
        _stepEmit('matrixEnabled'),
      ],
    },
    'syncJwglxt': _sourceFlow(id: 'syncJwglxt', summary: '教务完成'),
    'syncAexp': _sourceFlow(id: 'syncAexp', fail: true),
    'syncMatrix': _sourceFlow(
      id: 'syncMatrix',
      sourceId: 'matrix',
      summary: '矩阵完成',
    ),
    if (includeLegacy)
      'legacyLight': {
        'id': 'legacyLight',
        'steps': [_stepSet(true, 'legacyRan'), _stepEmit('legacyRan')],
      },
    if (includeLogin)
      'login': {
        'id': 'login',
        'steps': [
          _stepSet('full', 'autoChosen'),
          _stepSet('fullSync', 'afterLoginAction'),
          _stepSet('fullSync', 'afterLoginFullAction'),
          _stepSet('fullSync', 'afterLoginWeeklyAction'),
          _stepEmit('autoChosen'),
          _stepEmit('afterLoginAction'),
          _stepEmit('afterLoginFullAction'),
          _stepEmit('afterLoginWeeklyAction'),
        ],
      },
  },
};

Map<String, Object?> _views({
  required Map<String, Object?> actions,
  required Map<String, Object?> sourceSync,
}) => {
  'schemaVersion': 2,
  'pages': {
    'auth': {
      'title': '数据源',
      'actions': actions,
      'onLoad': 'refreshSources',
      'sourceSync': sourceSync,
      'root': {
        'type': 'column',
        'children': [
          {'type': 'button', 'label': '轻量同步', 'action': 'lightSync'},
          {'type': 'button', 'label': '完整同步', 'action': 'fullSync'},
          {'type': 'button', 'label': '登录', 'action': 'login'},
          {
            'type': 'styledText',
            'value': {'field': 'jwglxtStatusLabel'},
          },
        ],
      },
    },
  },
};

ExternalPlugin _plugin({
  required Map<String, Object?> actions,
  required Map<String, Object?> sourceSync,
  bool matrixEnabled = true,
  bool includeLogin = false,
  bool includeLegacy = false,
}) => ExternalPlugin.fromJson(
  manifestSource: jsonEncode(_manifest()),
  flowsSource: jsonEncode(
    _flows(
      matrixEnabled: matrixEnabled,
      includeLogin: includeLogin,
      includeLegacy: includeLegacy,
    ),
  ),
  viewsSource: jsonEncode(_views(actions: actions, sourceSync: sourceSync)),
);

Map<String, Object?> _entry(
  String action,
  String sourceId,
  String enabledField,
) => {'action': action, 'sourceId': sourceId, 'enabledField': enabledField};

class _SyncState extends AppState {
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

Future<void> _pumpFrames(WidgetTester tester, [int frames = 8]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _waitUntil(
  WidgetTester tester,
  bool Function() predicate, {
  int frames = 80,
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

void main() {
  test('sourceSync 仅 v2 页面允许，校验对象数组、字段与每源最多 3 项', () {
    Map<String, Object?> doc({int version = 2, Object? sourceSync}) {
      final page = <String, Object?>{
        'title': '数据源',
        'root': {'type': 'text', 'value': 'ok'},
      };
      if (sourceSync != null) page['sourceSync'] = sourceSync;
      return {
        'schemaVersion': version,
        'pages': {'auth': page},
      };
    }

    final parsed = DeclarativeViews.parse(
      doc(
        sourceSync: {
          'fullSync': [
            _entry('syncJwglxt', 'jwglxt', 'jwglxtEnabled'),
            _entry('syncAexp', 'aexp', 'aexpEnabled'),
            _entry('syncMatrix', 'matrix', 'matrixEnabled'),
          ],
        },
      ),
    ).page('auth')!;
    expect(parsed.sourceSync['fullSync'], hasLength(3));
    expect(parsed.sourceSync['fullSync']!.first.action, 'syncJwglxt');

    expect(
      () => DeclarativeViews.parse(
        doc(
          version: 1,
          sourceSync: {
            'fullSync': [_entry('syncJwglxt', 'jwglxt', 'jwglxtEnabled')],
          },
        ),
      ),
      throwsA(
        isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'),
      ),
    );
    expect(
      () => DeclarativeViews.parse(
        doc(
          sourceSync: {
            'fullSync': [
              _entry('a', 'a', 'aEnabled'),
              _entry('b', 'b', 'bEnabled'),
              _entry('c', 'c', 'cEnabled'),
              _entry('d', 'd', 'dEnabled'),
            ],
          },
        ),
      ),
      throwsA(
        isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'),
      ),
    );
    expect(
      () => DeclarativeViews.parse(doc(sourceSync: {'fullSync': []})),
      throwsA(
        isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'),
      ),
    );
    expect(
      () => DeclarativeViews.parse(
        doc(
          sourceSync: {
            'fullSync': [_entry('', 'jwglxt', 'jwglxtEnabled')],
          },
        ),
      ),
      throwsA(
        isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'),
      ),
    );
    expect(
      () => DeclarativeViews.parse(
        doc(
          sourceSync: {
            'fullSync': [
              {
                'action': 'syncJwglxt',
                'sourceId': 'jwglxt',
                'enabledField': 'jwglxtEnabled',
                'extra': true,
              },
            ],
          },
        ),
      ),
      throwsA(
        isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'),
      ),
    );
  });

  testWidgets('全局动作按启用顺序串行执行各源，失败/取消继续，逐源确认写回并聚合结果', (tester) async {
    final plugin = _plugin(
      actions: {
        'refreshSources': 'refreshSources',
        'syncJwglxt': 'syncJwglxt',
        'syncAexp': 'syncAexp',
        'syncMatrix': 'syncMatrix',
        'lightSync': 'legacyLight',
      },
      sourceSync: {
        'fullSync': [
          _entry('syncJwglxt', 'jwglxt', 'jwglxtEnabled'),
          _entry('syncAexp', 'aexp', 'aexpEnabled'),
          _entry('syncMatrix', 'matrix', 'matrixEnabled'),
        ],
      },
      includeLegacy: true,
    );
    final state = _SyncState();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: ExternalPluginPage(
            pluginId: _pluginId,
            viewId: 'auth',
            pluginOverride: plugin,
            grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
          ),
        ),
      ),
    );
    await _waitUntil(
      tester,
      () => _pageWidget(tester).data['jwglxtEnabled'] == true,
    );
    await tester.tap(find.text('完整同步'));
    await _waitUntil(
      tester,
      () => find.text('确认写回同步结果？').evaluate().isNotEmpty,
    );
    expect(state.previewSourceIds, [_pluginId]);
    expect(find.textContaining('课程 +1 · 时段 +1'), findsOneWidget);
    await tester.tap(find.text('确认写回'));
    await _waitUntil(tester, () => state.committedSourceIds.length == 1);
    await _waitUntil(
      tester,
      () => find.text('确认写回同步结果？').evaluate().isNotEmpty,
    );
    expect(state.previewSourceIds, [_pluginId, '$_pluginId:matrix']);
    await tester.tap(find.text('取消'));
    await _waitUntil(
      tester,
      () =>
          _pageWidget(tester).data['syncBusy'] == false &&
          (_pageWidget(tester).data['sourceSyncResults'] as List?)?.length == 3,
    );
    final data = _pageWidget(tester).data;
    final results = (data['sourceSyncResults'] as List).cast<Map>();
    expect(results.map((item) => item['sourceId']), [
      'jwglxt',
      'aexp',
      'matrix',
    ]);
    expect(results.map((item) => item['action']), [
      'syncJwglxt',
      'syncAexp',
      'syncMatrix',
    ]);
    expect(results.map((item) => item['ok']), [true, false, false]);
    expect(results[0]['summary'], '教务完成');
    expect(results[1]['summary'], contains('合成源失败'));
    expect(results[2]['summary'], '已取消写回');
    expect(results[0]['needsLogin'], isFalse);
    expect(results[0]['offline'], isFalse);
    expect(data['jwglxtStatusLabel'], '教务完成');
    expect(data['jwglxtStatusTone'], 'success');
    expect(data['aexpStatusLabel'], contains('合成源失败'));
    expect(data['aexpStatusTone'], 'danger');
    expect(data['matrixStatusLabel'], '已取消写回');
    expect(data['matrixStatusTone'], 'warning');
    expect(state.committedSourceIds, [_pluginId]);
    expect(data['legacyRan'], isNot(true));
    expect(tester.takeException(), isNull);
  });

  testWidgets('sourceSync 在页面 actions 有临时同名映射时仍优先执行编排', (tester) async {
    final plugin = _plugin(
      actions: {
        'refreshSources': 'refreshSources',
        'syncJwglxt': 'syncJwglxt',
        'lightSync': 'legacyLight',
      },
      sourceSync: {
        'lightSync': [_entry('syncJwglxt', 'jwglxt', 'jwglxtEnabled')],
      },
      includeLegacy: true,
    );
    final state = _SyncState();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: ExternalPluginPage(
            pluginId: _pluginId,
            viewId: 'auth',
            pluginOverride: plugin,
            grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
          ),
        ),
      ),
    );
    await _waitUntil(
      tester,
      () => _pageWidget(tester).data['jwglxtEnabled'] == true,
    );
    await tester.tap(find.text('轻量同步'));
    await _waitUntil(
      tester,
      () => find.text('确认写回同步结果？').evaluate().isNotEmpty,
    );
    await tester.tap(find.text('确认写回'));
    await _waitUntil(
      tester,
      () =>
          _pageWidget(tester).data['syncBusy'] == false &&
          (_pageWidget(tester).data['sourceSyncResults'] as List?)?.length == 1,
    );
    final data = _pageWidget(tester).data;
    expect(data['legacyRan'], isNot(true));
    expect((data['sourceSyncResults'] as List).single['ok'], isTrue);
    expect(state.committedSourceIds, [_pluginId]);
  });

  testWidgets('全部数据源禁用时给出明确提示且不执行任何流程', (tester) async {
    final plugin = _plugin(
      actions: {'refreshSources': 'refreshSources', 'syncJwglxt': 'syncJwglxt'},
      sourceSync: {
        'fullSync': [_entry('syncJwglxt', 'jwglxt', 'jwglxtDisabled')],
      },
    );
    final state = _SyncState();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: ExternalPluginPage(
            pluginId: _pluginId,
            viewId: 'auth',
            pluginOverride: plugin,
            grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
          ),
        ),
      ),
    );
    await _waitUntil(
      tester,
      () => _pageWidget(tester).data['jwglxtEnabled'] == true,
    );
    await tester.tap(find.text('完整同步'));
    await _waitUntil(tester, () => find.text('没有启用的数据源').evaluate().isNotEmpty);
    await _pumpFrames(tester);
    final data = _pageWidget(tester).data;
    expect(state.previewSourceIds, isEmpty);
    expect(state.committedSourceIds, isEmpty);
    expect(data['syncBusy'], isFalse);
    expect(data['sourceSyncResults'], isEmpty);
    expect(find.text('确认写回同步结果？'), findsNothing);
  });

  testWidgets('sourceSync 拒绝递归动作并去重重复的数据源', (tester) async {
    final plugin = _plugin(
      actions: {'refreshSources': 'refreshSources', 'syncJwglxt': 'syncJwglxt'},
      sourceSync: {
        'fullSync': [
          _entry('fullSync', 'self', 'jwglxtEnabled'),
          _entry('syncJwglxt', 'jwglxt', 'jwglxtEnabled'),
          _entry('syncJwglxt', 'jwglxt', 'jwglxtEnabled'),
        ],
      },
    );
    final state = _SyncState();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: ExternalPluginPage(
            pluginId: _pluginId,
            viewId: 'auth',
            pluginOverride: plugin,
            grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
          ),
        ),
      ),
    );
    await _waitUntil(
      tester,
      () => _pageWidget(tester).data['jwglxtEnabled'] == true,
    );
    await tester.tap(find.text('完整同步'));
    await _waitUntil(
      tester,
      () => find.text('确认写回同步结果？').evaluate().isNotEmpty,
    );
    await tester.tap(find.text('确认写回'));
    await _waitUntil(
      tester,
      () =>
          _pageWidget(tester).data['syncBusy'] == false &&
          (_pageWidget(tester).data['sourceSyncResults'] as List?)?.length == 2,
    );
    final results = (_pageWidget(tester).data['sourceSyncResults'] as List)
        .cast<Map>();
    expect(results[0]['sourceId'], 'self');
    expect(results[0]['ok'], isFalse);
    expect(results[0]['summary'], '不支持递归的数据源动作');
    expect(results[1]['sourceId'], 'jwglxt');
    expect(results[1]['ok'], isTrue);
    expect(state.committedSourceIds, [_pluginId]);
    expect(find.text('确认写回同步结果？'), findsNothing);
  });

  testWidgets('登录后的自动动作仍进入 sourceSync 同一编排入口', (tester) async {
    final plugin = _plugin(
      actions: {
        'refreshSources': 'refreshSources',
        'syncJwglxt': 'syncJwglxt',
        'login': 'login',
      },
      sourceSync: {
        'fullSync': [_entry('syncJwglxt', 'jwglxt', 'jwglxtEnabled')],
      },
      includeLogin: true,
    );
    final state = _SyncState();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: ExternalPluginPage(
            pluginId: _pluginId,
            viewId: 'auth',
            pluginOverride: plugin,
            grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
          ),
        ),
      ),
    );
    await _waitUntil(
      tester,
      () => _pageWidget(tester).data['jwglxtEnabled'] == true,
    );
    await tester.tap(find.text('登录'));
    await _waitUntil(
      tester,
      () => find.text('确认写回同步结果？').evaluate().isNotEmpty,
    );
    await tester.tap(find.text('确认写回'));
    await _waitUntil(
      tester,
      () =>
          _pageWidget(tester).data['syncBusy'] == false &&
          (_pageWidget(tester).data['sourceSyncResults'] as List?)?.length == 1,
    );
    final data = _pageWidget(tester).data;
    expect(data['autoChosen'], 'full');
    expect((data['sourceSyncResults'] as List).single['ok'], isTrue);
    expect(state.committedSourceIds, [_pluginId]);
  });
}
