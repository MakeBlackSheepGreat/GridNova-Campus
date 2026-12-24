import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_import.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_manifest.dart';
import 'package:gridnova_campus/ui/external_plugin_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

const String _pluginId = 'org.demo.sourcesync';

Map<String, Object?> _manifest({
  List<String> networkOrigins = const ['https://school.example'],
  bool includeDataWrite = true,
}) => {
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
    {'capability': 'network.request', 'origins': networkOrigins},
    if (includeDataWrite) {'capability': 'data.write', 'origins': <Object?>[]},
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
  bool emptyResult = false,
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
    if (emptyResult) _stepSet(true, 'emptyResult'),
    _stepSet(summary, 'syncSummary'),
    if (sourceId != null) _stepSet(sourceId, 'sourceId'),
    _stepEmit('writeback'),
    if (emptyResult) _stepEmit('emptyResult'),
    _stepEmit('syncSummary'),
    if (sourceId != null) _stepEmit('sourceId'),
  ];
  return {'id': id, 'steps': steps};
}

Map<String, Object?> _refreshFlow({
  bool matrixEnabled = true,
  bool aexpEnabled = true,
}) => {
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
};

Map<String, Object?> _flows({
  bool matrixEnabled = true,
  bool aexpEnabled = true,
  bool includeLogin = false,
  bool includeLegacy = false,
  bool includeDirectSync = false,
  String afterLoginAction = 'fullSync',
}) => {
  'schemaVersion': 2,
  'flows': {
    'refreshSources': _refreshFlow(
      matrixEnabled: matrixEnabled,
      aexpEnabled: aexpEnabled,
    ),
    'syncJwglxt': _sourceFlow(id: 'syncJwglxt', summary: '教务完成'),
    'syncAexp': _sourceFlow(id: 'syncAexp', fail: true),
    'syncMatrix': _sourceFlow(
      id: 'syncMatrix',
      sourceId: 'matrix',
      summary: '矩阵完成',
    ),
    'syncEmpty': _sourceFlow(
      id: 'syncEmpty',
      summary: '空结果查询完成，等待确认写回。',
      emptyResult: true,
    ),
    if (includeDirectSync)
      'syncDirect': _sourceFlow(id: 'syncDirect', summary: '直接同步查询完成，等待确认写回。'),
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
          _stepSet(afterLoginAction, 'afterLoginAction'),
          _stepSet(afterLoginAction, 'afterLoginFullAction'),
          _stepSet(afterLoginAction, 'afterLoginWeeklyAction'),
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
  bool includeDirectSync = false,
  String onLoad = 'refreshSources',
  String? onTick,
  int? tickSeconds,
}) {
  final page = <String, Object?>{
    'title': '数据源',
    'actions': actions,
    'onLoad': onLoad,
    'sourceSync': sourceSync,
    'root': {
      'type': 'column',
      'children': [
        {'type': 'button', 'label': '轻量同步', 'action': 'lightSync'},
        {'type': 'button', 'label': '完整同步', 'action': 'fullSync'},
        {'type': 'button', 'label': '登录', 'action': 'login'},
        if (includeDirectSync)
          {'type': 'button', 'label': '直接同步', 'action': 'directSync'},
        {
          'type': 'styledText',
          'value': {'field': 'jwglxtStatusLabel'},
        },
      ],
    },
  };
  if (onTick != null) page['onTick'] = onTick;
  if (tickSeconds != null) page['tickSeconds'] = tickSeconds;
  return {
    'schemaVersion': 2,
    'pages': {'auth': page},
  };
}

ExternalPlugin _plugin({
  required Map<String, Object?> actions,
  required Map<String, Object?> sourceSync,
  bool matrixEnabled = true,
  bool aexpEnabled = true,
  bool includeLogin = false,
  bool includeLegacy = false,
  bool includeDirectSync = false,
  bool includeDataWrite = true,
  String onLoad = 'refreshSources',
  String afterLoginAction = 'fullSync',
  String? onTick,
  int? tickSeconds,
}) => ExternalPlugin.fromJson(
  manifestSource: jsonEncode(_manifest(includeDataWrite: includeDataWrite)),
  flowsSource: jsonEncode(
    _flows(
      matrixEnabled: matrixEnabled,
      aexpEnabled: aexpEnabled,
      includeLogin: includeLogin,
      includeLegacy: includeLegacy,
      includeDirectSync: includeDirectSync,
      afterLoginAction: afterLoginAction,
    ),
  ),
  viewsSource: jsonEncode(
    _views(
      actions: actions,
      sourceSync: sourceSync,
      includeDirectSync: includeDirectSync,
      onLoad: onLoad,
      onTick: onTick,
      tickSeconds: tickSeconds,
    ),
  ),
);

Map<String, Object?> _entry(
  String action,
  String sourceId,
  String enabledField, {
  String? label,
}) {
  final entry = <String, Object?>{
    'action': action,
    'sourceId': sourceId,
    'enabledField': enabledField,
  };
  if (label != null) entry['label'] = label;
  return entry;
}

class _SyncState extends AppState {
  final List<String> previewSourceIds = [];
  final List<String> committedSourceIds = [];
  bool failEmpty = false;

  @override
  Future<DeclarativeWritebackResult> applyDeclarativeImport({
    required String sourceId,
    required Map<String, Object?> outputs,
    bool dryRun = true,
  }) async {
    if (dryRun) {
      previewSourceIds.add(sourceId);
      if (failEmpty && outputs['emptyResult'] == true) {
        throw const DeclarativeImportException(
          'IMPORT_EMPTY',
          '抓取结果没有可写回的标准化记录',
        );
      }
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

class _NoSaveVault extends Vault {
  _NoSaveVault({
    required super.directory,
    required super.keyStore,
    required super.crypto,
  });

  @override
  Future<void> save() async {}
}

Future<void> _pumpFrames(WidgetTester tester, [int frames = 8]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _waitUntil(
  WidgetTester tester,
  bool Function() predicate, {
  int frames = 100,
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

Future<void> _mountSyncPage(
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
          viewId: 'auth',
          pluginOverride: plugin,
          grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
        ),
      ),
    ),
  );
  await _pumpFrames(tester, 4);
}

Future<void> _waitReady(WidgetTester tester) =>
    _waitUntil(tester, () => _pageWidget(tester).data['jwglxtEnabled'] == true);

void main() {
  test('sourceSync 仅 v2 页面允许，校验对象数组、字段、label 与每源最多 3 项', () {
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
            _entry('syncJwglxt', 'jwglxt', 'jwglxtEnabled', label: '新教务'),
            _entry('syncAexp', 'aexp', 'aexpEnabled', label: '实验教务'),
            _entry('syncMatrix', 'matrix', 'matrixEnabled'),
          ],
        },
      ),
    ).page('auth')!;
    expect(parsed.sourceSync['fullSync'], hasLength(3));
    expect(parsed.sourceSync['fullSync']!.first.action, 'syncJwglxt');
    expect(parsed.sourceSync['fullSync']!.first.label, '新教务');
    expect(parsed.sourceSync['fullSync']!.last.label, isNull);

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
              _entry('syncJwglxt', 'jwglxt', 'jwglxtEnabled', label: ''),
            ],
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

  testWidgets('用户主动同步逐源自动保存，无逐源弹窗；单次反馈短状态与详情分离', (tester) async {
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
          _entry('syncJwglxt', 'jwglxt', 'jwglxtEnabled', label: '新教务'),
          _entry('syncAexp', 'aexp', 'aexpEnabled', label: '实验教务'),
          _entry('syncMatrix', 'matrix', 'matrixEnabled', label: '老教务'),
        ],
      },
      includeLegacy: true,
    );
    final state = _SyncState();
    addTearDown(state.dispose);
    await _mountSyncPage(tester, state, plugin);
    await _waitReady(tester);
    await tester.tap(find.text('完整同步'));
    await _waitUntil(
      tester,
      () =>
          _pageWidget(tester).data['syncBusy'] == false &&
          (_pageWidget(tester).data['sourceSyncResults'] as List?)?.length == 3,
    );
    await _pumpFrames(tester, 4);
    expect(find.text('确认写回同步结果？'), findsNothing);
    expect(find.textContaining('允许运行「多源同步演示」'), findsNothing);
    expect(find.textContaining('同步到本机'), findsNothing);
    expect(state.previewSourceIds, [_pluginId, '$_pluginId:matrix']);
    expect(state.committedSourceIds, [_pluginId, '$_pluginId:matrix']);
    final data = _pageWidget(tester).data;
    final results = (data['sourceSyncResults'] as List).cast<Map>();
    expect(results.map((item) => item['sourceId']), [
      'jwglxt',
      'aexp',
      'matrix',
    ]);
    expect(results.map((item) => item['ok']), [true, false, true]);
    expect(results[0]['summary'], startsWith('已写回：'));
    expect(results[0]['summary'], isNot(contains('等待确认写回')));
    expect(results[1]['summary'], contains('合成源失败'));
    expect(results[2]['summary'], startsWith('已写回：'));
    expect(data['jwglxtStatusLabel'], '同步成功');
    expect(data['jwglxtStatusTone'], 'success');
    expect(data['aexpStatusLabel'], '同步失败');
    expect(data['aexpStatusTone'], 'danger');
    expect(data['matrixStatusLabel'], '同步成功');
    expect(data['matrixStatusTone'], 'success');
    expect(data['syncResultStatus'], 'failed');
    expect(data['syncResultSummary'], '2/3 个数据源同步成功，其余未保存');
    expect(data['syncSummary'], '2/3 个数据源同步成功，其余未保存');
    expect(data['syncResultChanges'], contains('新教务：同步成功'));
    expect(data['syncResultChanges'], contains('实验教务：同步失败'));
    expect(data['syncResultChanges'], contains('老教务：同步成功'));
    expect(data['syncResultChanges'], isNot(contains('jwglxt')));
    expect(jsonEncode(data), isNot(contains('等待确认写回')));
    expect(jsonEncode(data), isNot(contains('确认写回')));
    expect(find.text('2/3 个数据源同步成功，其余未保存'), findsOneWidget);
    expect(find.text('详情'), findsOneWidget);
    await tester.tap(find.text('详情'));
    await tester.pumpAndSettle();
    expect(find.text('同步详情'), findsOneWidget);
    expect(find.text('新教务'), findsOneWidget);
    expect(find.text('实验教务'), findsOneWidget);
    expect(find.text('老教务'), findsOneWidget);
    expect(find.textContaining('jwglxt'), findsNothing);
    Navigator.of(tester.element(find.text('同步详情'))).pop();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));

    final committedBefore = state.committedSourceIds.length;
    await tester.tap(find.text('完整同步'));
    await tester.pump();
    expect(find.text('确认写回同步结果？'), findsNothing);
    await _waitUntil(
      tester,
      () =>
          _pageWidget(tester).data['syncBusy'] == false &&
          state.committedSourceIds.length == committedBefore + 2,
    );
    expect(state.committedSourceIds.length, committedBefore + 2);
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
        'lightSync': [
          _entry('syncJwglxt', 'jwglxt', 'jwglxtEnabled', label: '新教务'),
        ],
      },
      includeLegacy: true,
    );
    final state = _SyncState();
    addTearDown(state.dispose);
    await _mountSyncPage(tester, state, plugin);
    await _waitReady(tester);
    await tester.tap(find.text('轻量同步'));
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
    expect(find.text('确认写回同步结果？'), findsNothing);
  });

  testWidgets('全部数据源禁用时给出明确提示且不执行任何流程', (tester) async {
    final plugin = _plugin(
      actions: {'refreshSources': 'refreshSources', 'syncJwglxt': 'syncJwglxt'},
      sourceSync: {
        'fullSync': [
          _entry('syncJwglxt', 'jwglxt', 'jwglxtDisabled', label: '新教务'),
        ],
      },
    );
    final state = _SyncState();
    addTearDown(state.dispose);
    await _mountSyncPage(tester, state, plugin);
    await _waitReady(tester);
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
          _entry('fullSync', 'self', 'jwglxtEnabled', label: '自循环'),
          _entry('syncJwglxt', 'jwglxt', 'jwglxtEnabled', label: '新教务'),
          _entry('syncJwglxt', 'jwglxt', 'jwglxtEnabled', label: '新教务'),
        ],
      },
    );
    final state = _SyncState();
    addTearDown(state.dispose);
    await _mountSyncPage(tester, state, plugin);
    await _waitReady(tester);
    await tester.tap(find.text('完整同步'));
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
        'fullSync': [
          _entry('syncJwglxt', 'jwglxt', 'jwglxtEnabled', label: '新教务'),
        ],
      },
      includeLogin: true,
    );
    final state = _SyncState();
    addTearDown(state.dispose);
    await _mountSyncPage(tester, state, plugin);
    await _waitReady(tester);
    await tester.tap(find.text('登录'));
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
    expect(find.text('确认写回同步结果？'), findsNothing);
  });

  testWidgets('非 sourceSync 明确点击写回自动保存，不再重复确认', (tester) async {
    final plugin = _plugin(
      actions: {
        'refreshSources': 'refreshSources',
        'syncJwglxt': 'syncJwglxt',
        'directSync': 'syncDirect',
      },
      sourceSync: {
        'lightSync': [
          _entry('syncJwglxt', 'jwglxt', 'jwglxtEnabled', label: '新教务'),
        ],
      },
      includeDirectSync: true,
    );
    final state = _SyncState();
    addTearDown(state.dispose);
    await _mountSyncPage(tester, state, plugin);
    await _waitReady(tester);
    await tester.tap(find.text('直接同步'));
    await _waitUntil(tester, () => state.committedSourceIds.length == 1);
    expect(find.text('确认写回同步结果？'), findsNothing);
    expect(state.committedSourceIds, [_pluginId]);
    expect(_pageWidget(tester).data['syncResultStatus'], 'success');
  });

  testWidgets('非 sourceSync onLoad 自动写回被拒绝，同名按钮点击可保存', (tester) async {
    final plugin = _plugin(
      actions: {'refreshSources': 'refreshSources', 'directSync': 'syncDirect'},
      sourceSync: const {},
      includeDirectSync: true,
      onLoad: 'directSync',
    );
    final state = _SyncState();
    addTearDown(state.dispose);
    await _mountSyncPage(tester, state, plugin);
    await _waitUntil(
      tester,
      () => _pageWidget(tester).data['syncResultStatus'] == 'failed',
    );
    final data = _pageWidget(tester).data;
    expect(data['syncResultSummary'], contains('WRITEBACK_AUTOMATIC_DENIED'));
    expect(state.previewSourceIds, isEmpty);
    expect(state.committedSourceIds, isEmpty);
    expect(find.text('确认写回同步结果？'), findsNothing);

    await tester.tap(find.text('直接同步'));
    await _waitUntil(tester, () => state.committedSourceIds.length == 1);
    expect(state.committedSourceIds, [_pluginId]);
    expect(_pageWidget(tester).data['syncResultStatus'], 'success');
    expect(find.text('确认写回同步结果？'), findsNothing);
  });

  testWidgets('非 sourceSync onTick 自动写回被拒绝，同名按钮点击可保存', (tester) async {
    final plugin = _plugin(
      actions: {'refreshSources': 'refreshSources', 'directSync': 'syncDirect'},
      sourceSync: const {},
      includeDirectSync: true,
      onTick: 'directSync',
      tickSeconds: 5,
    );
    final state = _SyncState();
    addTearDown(state.dispose);
    await _mountSyncPage(tester, state, plugin);
    await _waitReady(tester);
    await tester.pump(const Duration(seconds: 5));
    await _waitUntil(
      tester,
      () => _pageWidget(tester).data['syncResultStatus'] == 'failed',
    );
    final data = _pageWidget(tester).data;
    expect(data['syncResultSummary'], contains('WRITEBACK_AUTOMATIC_DENIED'));
    expect(state.previewSourceIds, isEmpty);
    expect(state.committedSourceIds, isEmpty);
    expect(find.text('确认写回同步结果？'), findsNothing);

    await tester.tap(find.text('直接同步'));
    await _waitUntil(tester, () => state.committedSourceIds.length == 1);
    expect(state.committedSourceIds, [_pluginId]);
    expect(_pageWidget(tester).data['syncResultStatus'], 'success');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('sourceSync 绑定 onLoad 被拦截，同名显式点击仍可执行', (tester) async {
    final plugin = _plugin(
      actions: {'refreshSources': 'refreshSources', 'syncJwglxt': 'syncJwglxt'},
      sourceSync: {
        'fullSync': [
          _entry('syncJwglxt', 'jwglxt', 'recommendedFull', label: '新教务'),
        ],
      },
      onLoad: 'fullSync',
    );
    final state = _SyncState();
    addTearDown(state.dispose);
    await _mountSyncPage(tester, state, plugin);
    await _waitUntil(
      tester,
      () => find.text('自动动作不允许写回').evaluate().isNotEmpty,
    );
    expect(state.previewSourceIds, isEmpty);
    expect(state.committedSourceIds, isEmpty);
    expect(_pageWidget(tester).data['sourceSyncResults'], isNull);

    await tester.tap(find.text('完整同步'));
    await _waitUntil(
      tester,
      () =>
          state.committedSourceIds.length == 1 &&
          (_pageWidget(tester).data['sourceSyncResults'] as List?)?.length == 1,
    );
    final data = _pageWidget(tester).data;
    expect((data['sourceSyncResults'] as List).single['ok'], isTrue);
    expect(state.committedSourceIds, [_pluginId]);
    expect(find.text('确认写回同步结果？'), findsNothing);
  });

  testWidgets('其他成功动作后的 onLoad 刷新不会进入 sourceSync 写回组', (tester) async {
    final plugin = _plugin(
      actions: {
        'refreshSources': 'refreshSources',
        'directSync': 'syncDirect',
        'syncJwglxt': 'syncJwglxt',
      },
      sourceSync: {
        'fullSync': [
          _entry('syncJwglxt', 'jwglxt', 'recommendedFull', label: '新教务'),
        ],
      },
      includeDirectSync: true,
      onLoad: 'fullSync',
    );
    final state = _SyncState();
    addTearDown(state.dispose);
    await _mountSyncPage(tester, state, plugin);
    await _waitUntil(
      tester,
      () => find.text('自动动作不允许写回').evaluate().isNotEmpty,
    );

    await tester.tap(find.text('直接同步'));
    await _waitUntil(tester, () => state.committedSourceIds.length == 1);
    await _pumpFrames(tester, 10);
    final data = _pageWidget(tester).data;
    expect(data['syncResultStatus'], 'success');
    expect(data['syncResultSummary'], startsWith('已写回：'));
    expect(data['sourceSyncResults'], isNull);
    expect(state.previewSourceIds, [_pluginId]);
    expect(state.committedSourceIds, [_pluginId]);
  });

  testWidgets('其他成功动作后的 onLoad 普通写回不覆盖用户成功状态', (tester) async {
    final plugin = _plugin(
      actions: {
        'refreshSources': 'refreshSources',
        'directSync': 'syncDirect',
        'autoWrite': 'syncDirect',
      },
      sourceSync: const {},
      includeDirectSync: true,
      onLoad: 'autoWrite',
    );
    final state = _SyncState();
    addTearDown(state.dispose);
    await _mountSyncPage(tester, state, plugin);
    await _waitUntil(
      tester,
      () => _pageWidget(tester).data['syncResultStatus'] == 'failed',
    );

    await tester.tap(find.text('直接同步'));
    await _waitUntil(
      tester,
      () =>
          state.committedSourceIds.length == 1 &&
          _pageWidget(tester).data['syncResultStatus'] == 'success',
    );
    await _pumpFrames(tester, 10);
    final data = _pageWidget(tester).data;
    expect(data['syncResultStatus'], 'success');
    expect(data['syncResultSummary'], startsWith('已写回：'));
    expect(
      data['syncResultSummary'],
      isNot(contains('WRITEBACK_AUTOMATIC_DENIED')),
    );
    expect(state.previewSourceIds, [_pluginId]);
    expect(state.committedSourceIds, [_pluginId]);
  });

  testWidgets('非 sourceSync 自动后续动作写回被拒绝，不发生提交', (tester) async {
    final plugin = _plugin(
      actions: {
        'refreshSources': 'refreshSources',
        'directSync': 'syncDirect',
        'login': 'login',
      },
      sourceSync: const {},
      includeDirectSync: true,
      includeLogin: true,
      afterLoginAction: 'directSync',
    );
    final state = _SyncState();
    addTearDown(state.dispose);
    await _mountSyncPage(tester, state, plugin);
    await _waitReady(tester);
    await tester.tap(find.text('登录'));
    await _waitUntil(
      tester,
      () => _pageWidget(tester).data['syncResultStatus'] == 'failed',
    );
    final data = _pageWidget(tester).data;
    expect(data['autoChosen'], 'full');
    expect(data['syncResultSummary'], contains('WRITEBACK_AUTOMATIC_DENIED'));
    expect(state.committedSourceIds, isEmpty);
    expect(find.text('确认写回同步结果？'), findsNothing);
  });

  testWidgets('缺少 data.write 授权时不自动提交且不标为成功', (tester) async {
    final plugin = _plugin(
      actions: {'refreshSources': 'refreshSources', 'syncJwglxt': 'syncJwglxt'},
      sourceSync: {
        'fullSync': [
          _entry('syncJwglxt', 'jwglxt', 'jwglxtEnabled', label: '新教务'),
        ],
      },
      includeDataWrite: false,
    );
    final state = _SyncState();
    addTearDown(state.dispose);
    await _mountSyncPage(tester, state, plugin);
    await _waitReady(tester);
    await tester.tap(find.text('完整同步'));
    await _waitUntil(
      tester,
      () =>
          _pageWidget(tester).data['syncBusy'] == false &&
          (_pageWidget(tester).data['sourceSyncResults'] as List?)?.length == 1,
    );
    final data = _pageWidget(tester).data;
    final result = (data['sourceSyncResults'] as List).single as Map;
    expect(result['ok'], isFalse);
    expect(result['summary'], contains('PERMISSION_DENIED'));
    expect(state.committedSourceIds, isEmpty);
    expect(data['jwglxtStatusLabel'], '同步失败');
    expect(data['syncResultStatus'], 'failed');
    expect(jsonEncode(data), isNot(contains('同步成功')));
  });

  testWidgets('空结果或预览失败不提交且不标为成功', (tester) async {
    final plugin = _plugin(
      actions: {'refreshSources': 'refreshSources', 'syncEmpty': 'syncEmpty'},
      sourceSync: {
        'fullSync': [
          _entry('syncEmpty', 'jwglxt', 'jwglxtEnabled', label: '新教务'),
        ],
      },
    );
    final state = _SyncState()..failEmpty = true;
    addTearDown(state.dispose);
    await _mountSyncPage(tester, state, plugin);
    await _waitReady(tester);
    await tester.tap(find.text('完整同步'));
    await _waitUntil(
      tester,
      () =>
          _pageWidget(tester).data['syncBusy'] == false &&
          (_pageWidget(tester).data['sourceSyncResults'] as List?)?.length == 1,
    );
    final data = _pageWidget(tester).data;
    final result = (data['sourceSyncResults'] as List).single as Map;
    expect(state.previewSourceIds, [_pluginId]);
    expect(state.committedSourceIds, isEmpty);
    expect(result['ok'], isFalse);
    expect(result['summary'], contains('IMPORT_EMPTY'));
    expect(data['jwglxtStatusLabel'], '同步失败');
    expect(data['jwglxtStatusTone'], 'danger');
    expect(data['syncResultStatus'], 'failed');
    expect(data['syncResultSummary'], '同步失败：1 个数据源未保存');
    expect(jsonEncode(data), isNot(contains('同步成功')));
  });

  testWidgets('单源成功不提前标记全局同步时间，整批全部成功才更新', (tester) async {
    final sourceSync = {
      'fullSync': [
        _entry('syncGood', 'jwglxt', 'jwglxtEnabled', label: '新教务'),
        _entry('syncFail', 'aexp', 'aexpEnabled', label: '实验教务'),
      ],
      'lightSync': [
        _entry('syncGood', 'jwglxt', 'jwglxtEnabled', label: '新教务'),
      ],
    };
    final realFlows = {
      'schemaVersion': 2,
      'flows': {
        'refreshSources': _refreshFlow(),
        'syncGood': {
          'id': 'syncGood',
          'steps': [
            _stepSet([
              {
                'id': '2026-2027-1',
                'name': '测试学期',
                'startDate': '2026-08-31',
                'totalWeeks': 20,
              },
            ], 'semesters'),
            _stepSet([
              {'id': 'C1', 'semesterId': '2026-2027-1', 'name': '高等数学'},
            ], 'courses'),
            _stepSet([
              {
                'courseId': 'C1',
                'semesterId': '2026-2027-1',
                'weekday': 1,
                'startSlot': 1,
                'endSlot': 2,
                'weeks': '1-2',
              },
            ], 'sessions'),
            _stepSet(true, 'writeback'),
            _stepSet('查询完成等待确认写回。', 'syncSummary'),
            _stepEmit('semesters'),
            _stepEmit('courses'),
            _stepEmit('sessions'),
            _stepEmit('writeback'),
            _stepEmit('syncSummary'),
          ],
        },
        'syncFail': {
          'id': 'syncFail',
          'steps': [
            _stepSet(false, 'okFlag'),
            {
              'id': 'assertFail',
              'op': 'assert',
              'input': 'okFlag',
              'equals': true,
              'message': '合成源失败',
            },
          ],
        },
      },
    };
    final plugin = ExternalPlugin.fromJson(
      manifestSource: jsonEncode(_manifest()),
      flowsSource: jsonEncode(realFlows),
      viewsSource: jsonEncode(
        _views(
          actions: {
            'refreshSources': 'refreshSources',
            'syncGood': 'syncGood',
            'syncFail': 'syncFail',
          },
          sourceSync: sourceSync,
        ),
      ),
    );
    final dir = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('source_sync_time_'),
    ))!;
    final state = AppState(
      vault: _NoSaveVault(
        directory: dir,
        keyStore: InMemoryKeyStore(),
        crypto: CryptoService(),
      ),
    );
    addTearDown(() {
      state.dispose();
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });
    await tester.runAsync(() async {
      await state.init();
      expect(await state.createVault(), isTrue);
    });
    await _mountSyncPage(tester, state, plugin);
    await _waitReady(tester);
    expect(state.repository!.document.lastSuccessfulSyncAt, isNull);
    await tester.tap(find.text('完整同步'));
    await _waitUntil(
      tester,
      () =>
          _pageWidget(tester).data['syncBusy'] == false &&
          (_pageWidget(tester).data['sourceSyncResults'] as List?)?.length == 2,
    );
    expect(state.repository!.document.lastSuccessfulSyncAt, isNull);
    expect(_pageWidget(tester).data['hasSuccessfulSync'], isFalse);
    expect(_pageWidget(tester).data['syncResultStatus'], 'failed');
    await tester.pump(const Duration(seconds: 5));

    await tester.tap(find.text('轻量同步'));
    await _waitUntil(
      tester,
      () =>
          _pageWidget(tester).data['syncBusy'] == false &&
          (_pageWidget(tester).data['sourceSyncResults'] as List?)?.length == 1,
    );
    expect(state.repository!.document.lastSuccessfulSyncAt, isNotNull);
    expect(_pageWidget(tester).data['hasSuccessfulSync'], isTrue);
    expect(_pageWidget(tester).data['syncResultStatus'], 'success');
    expect(_pageWidget(tester).data['syncResultSummary'], '同步完成：1 个数据源已保存');
  });
}
