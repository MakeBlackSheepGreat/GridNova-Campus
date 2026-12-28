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
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_storage.dart';
import 'package:gridnova_campus/ui/external_plugin_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

const String _pluginId = 'org.demo.sourcesync';

/// 固定返回指定状态码的传输层，用于验证源本地短路（401 → 需要重新登录）。
class _StatusTransport implements NetworkTransport {
  _StatusTransport(this.status);

  final int status;

  @override
  Future<TransportResponse> send(TransportRequest request) async =>
      TransportResponse(status: status, body: '');
}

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

/// 带真实课表记录的写回流程：多个数据集动作共享同一 `sourceId` 时需要能落库。
Map<String, Object?> _sourceDataFlow(String id) => {
  'id': id,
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
    _stepSet('$id 完成', 'syncSummary'),
    _stepSet('jwglxt', 'sourceId'),
    _stepEmit('semesters'),
    _stepEmit('courses'),
    _stepEmit('sessions'),
    _stepEmit('writeback'),
    _stepEmit('syncSummary'),
    _stepEmit('sourceId'),
  ],
};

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
    _stepSet('{{refreshTrace?}}r', 'refreshTrace'),
    _stepSet('{{refreshTrace?}}', 'statsGpaText'),
    _stepEmit('jwglxtEnabled'),
    _stepEmit('aexpEnabled'),
    _stepEmit('matrixEnabled'),
    _stepEmit('refreshTrace'),
    _stepEmit('statsGpaText'),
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
    'syncGrades': _sourceFlow(
      id: 'syncGrades',
      sourceId: 'jwglxt',
      summary: '成绩同步完成',
    ),
    'syncPlan': _sourceFlow(
      id: 'syncPlan',
      sourceId: 'jwglxt',
      summary: '培养方案同步完成',
    ),
    'syncGradesFail': _sourceFlow(
      id: 'syncGradesFail',
      sourceId: 'jwglxt',
      fail: true,
      summary: '成绩同步失败',
    ),
    'syncPlanFail': _sourceFlow(
      id: 'syncPlanFail',
      sourceId: 'jwglxt',
      fail: true,
      summary: '培养方案同步失败',
    ),
    'syncGradesData': _sourceDataFlow('syncGradesData'),
    'syncPlanData': _sourceDataFlow('syncPlanData'),
    'syncPlanFailData': _sourceFlow(
      id: 'syncPlanFailData',
      sourceId: 'jwglxt',
      fail: true,
      summary: '培养方案同步失败',
    ),
    // 跟随动作：用 `filterTrace` 追加字符统计实际执行次数，避免只验证字段被写。
    'setGradeFilters': {
      'id': 'setGradeFilters',
      'steps': [
        _stepSet('{{filterTrace?}}x', 'filterTrace'),
        _stepEmit('filterTrace'),
        _stepSet(8, 'gradeFilteredCount'),
        _stepEmit('gradeFilteredCount'),
      ],
    },
    // 组内单源的 followUp 标记：正常编排下不应被执行。
    'markSourceFollow': {
      'id': 'markSourceFollow',
      'steps': [
        _stepSet('{{sourceFollowTrace?}}y', 'sourceFollowTrace'),
        _stepEmit('sourceFollowTrace'),
      ],
    },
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
  Map<String, Object?> actionFollowUps = const {},
  List<String> actionReloadOnLoad = const [],
  String? pullRefreshAction,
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
  if (actionFollowUps.isNotEmpty) page['actionFollowUps'] = actionFollowUps;
  if (actionReloadOnLoad.isNotEmpty) {
    page['actionReloadOnLoad'] = actionReloadOnLoad;
  }
  if (pullRefreshAction != null) page['pullRefreshAction'] = pullRefreshAction;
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
  Map<String, Object?> actionFollowUps = const {},
  List<String> actionReloadOnLoad = const [],
  String? pullRefreshAction,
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
      actionFollowUps: actionFollowUps,
      actionReloadOnLoad: actionReloadOnLoad,
      pullRefreshAction: pullRefreshAction,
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

Future<void> _pullDown(WidgetTester tester, Finder target) async {
  await tester.fling(target, const Offset(0, 320), 1200);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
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
  ExternalPlugin plugin, {
  PluginStorage? storage,
  NetworkTransport? transport,
}) async {
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: state,
      child: MaterialApp(
        home: ExternalPluginPage(
          key: UniqueKey(),
          pluginId: _pluginId,
          viewId: 'auth',
          pluginOverride: plugin,
          storageOverride: storage,
          transportOverride: transport,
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
  test('sourceSync 仅 v2 页面允许，校验对象数组、字段、label 与每组最多 16 项', () {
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
              _entry('a', 'jwglxt', 'aEnabled', label: '课表'),
              _entry('b', 'jwglxt', 'bEnabled', label: '成绩'),
              _entry('c', 'jwglxt', 'cEnabled', label: '培养方案'),
              _entry('d', 'jwglxt', 'dEnabled', label: '学籍'),
            ],
          },
        ),
      ),
      returnsNormally,
    );
    expect(
      () => DeclarativeViews.parse(
        doc(
          sourceSync: {
            'fullSync': [
              for (var i = 0; i < 17; i++)
                _entry('sync$i', 'jwglxt', 'enabled$i', label: '数据集 $i'),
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
    expect(data['syncResultStatus'], 'partial');
    expect(data['syncResultSummary'], '2/3 个数据源同步成功，共 4 条记录');
    expect(data['syncSummary'], '2/3 个数据源同步成功，共 4 条记录');
    expect(data['syncResultChanges'], contains('新教务：同步成功'));
    expect(data['syncResultChanges'], contains('实验教务：同步失败'));
    expect(data['syncResultChanges'], contains('老教务：同步成功'));
    expect(data['syncResultChanges'], isNot(contains('jwglxt')));
    expect(jsonEncode(data), isNot(contains('等待确认写回')));
    expect(jsonEncode(data), isNot(contains('确认写回')));
    expect(find.text('2/3 个数据源同步成功，共 4 条记录'), findsOneWidget);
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

  testWidgets('sourceSync 拒绝递归动作并去重完全重复的声明', (tester) async {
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

  testWidgets('下拉执行 sourceSync 组成功后 followUp 只执行一次且不弹确认', (tester) async {
    final plugin = _plugin(
      actions: {
        'refreshSources': 'refreshSources',
        'syncGrades': 'syncGrades',
        'setGradeFilters': 'setGradeFilters',
      },
      sourceSync: {
        'gradesSync': [
          _entry('syncGrades', 'jwglxt', 'jwglxtEnabled', label: '新教务'),
        ],
      },
      actionFollowUps: const {
        'gradesSync': ['setGradeFilters'],
      },
      pullRefreshAction: 'gradesSync',
    );
    final state = _SyncState();
    addTearDown(state.dispose);
    await _mountSyncPage(tester, state, plugin);
    await _waitReady(tester);

    expect(_pageWidget(tester).data['filterTrace'], isNull);
    expect(find.byType(RefreshIndicator), findsOneWidget);

    await _pullDown(tester, find.byType(SingleChildScrollView));
    await _waitUntil(
      tester,
      () =>
          _pageWidget(tester).data['filterTrace'] == 'x' &&
          (_pageWidget(tester).data['sourceSyncResults'] as List?)?.length == 1,
    );
    await _pumpFrames(tester, 8);

    final data = _pageWidget(tester).data;
    expect(data['filterTrace'], 'x');
    expect(data['gradeFilteredCount'], 8);
    // 只有数据源那一次写回事务；跟随的筛选动作没有 writeback，也未新增预览/提交。
    expect(state.previewSourceIds, ['$_pluginId:jwglxt']);
    expect(state.committedSourceIds, ['$_pluginId:jwglxt']);
    expect(find.text('确认写回同步结果？'), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(RefreshProgressIndicator), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('源同步组只跑组级 followUp 链，组内单源不再派生 followUp 或 onLoad', (tester) async {
    final plugin = _plugin(
      actions: {
        'refreshSources': 'refreshSources',
        // 与组同名时组优先；这里只为让 actionReloadOnLoad 通过绑定校验。
        'fullSync': 'refreshSources',
        'syncGrades': 'syncGrades',
        'setGradeFilters': 'setGradeFilters',
        'markSourceFollow': 'markSourceFollow',
      },
      sourceSync: {
        'fullSync': [
          _entry('syncGrades', 'jwglxt', 'jwglxtEnabled', label: '新教务'),
        ],
      },
      actionFollowUps: const {
        'fullSync': ['setGradeFilters'],
        'syncGrades': ['markSourceFollow'],
      },
      actionReloadOnLoad: const ['fullSync'],
    );
    final state = _SyncState();
    addTearDown(state.dispose);
    await _mountSyncPage(tester, state, plugin);
    await _waitReady(tester);
    expect(_pageWidget(tester).data['refreshTrace'], 'r');

    await tester.tap(find.text('完整同步'));
    await _waitUntil(
      tester,
      () =>
          _pageWidget(tester).data['filterTrace'] == 'x' &&
          (_pageWidget(tester).data['sourceSyncResults'] as List?)?.length == 1,
    );
    await _pumpFrames(tester, 6);

    final data = _pageWidget(tester).data;
    // 组级声明的链只执行一次。
    expect(data['filterTrace'], 'x');
    // 组内单源不派生自己的 followUp 链。
    expect(data['sourceFollowTrace'], isNull);
    // 组结束后统一追加一次 onLoad，状态保持本次写回结果。
    expect(data['jwglxtStatusLabel'], '同步成功');
    // onLoad 在页面加载与整批结束各跑一次；组内单源不再各自追加。
    expect(data['refreshTrace'], 'rr');
    // 一批同步只有一次预览与一次提交。
    expect(state.previewSourceIds, ['$_pluginId:jwglxt']);
    expect(state.committedSourceIds, ['$_pluginId:jwglxt']);
    expect(find.text('确认写回同步结果？'), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);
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
          (_pageWidget(tester).data['sourceSyncDatasetResults'] as List?)
                  ?.length ==
              2,
    );
    expect(state.repository!.document.lastSuccessfulSyncAt, isNull);
    expect(_pageWidget(tester).data['hasSuccessfulSync'], isFalse);
    expect(_pageWidget(tester).data['syncResultStatus'], 'partial');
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

  testWidgets('同一数据源多个数据集动作逐项执行，源状态合并为整体成功', (tester) async {
    final plugin = _plugin(
      actions: {'refreshSources': 'refreshSources'},
      sourceSync: {
        'fullSync': [
          _entry('syncGrades', 'jwglxt', 'jwglxtEnabled', label: '成绩'),
          _entry('syncPlan', 'jwglxt', 'jwglxtEnabled', label: '培养方案'),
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
          (_pageWidget(tester).data['sourceSyncDatasetResults'] as List?)
                  ?.length ==
              2,
    );
    final data = _pageWidget(tester).data;
    final dataset = (data['sourceSyncDatasetResults'] as List).cast<Map>();
    expect(dataset.map((item) => item['label']), ['成绩', '培养方案']);
    expect(dataset.map((item) => item['sourceId']), ['jwglxt', 'jwglxt']);
    expect(dataset.map((item) => item['ok']), [true, true]);
    final source = (data['sourceSyncResults'] as List).cast<Map>().single;
    expect(source['sourceId'], 'jwglxt');
    expect(source['ok'], isTrue);
    expect(source['partial'], isFalse);
    expect(state.committedSourceIds, [
      '$_pluginId:jwglxt',
      '$_pluginId:jwglxt',
    ]);
    expect(data['jwglxtStatusLabel'], '同步成功');
    expect(data['jwglxtStatusTone'], 'success');
    expect(data['syncResultStatus'], 'success');
    expect(data['syncResultSummary'], '同步完成：1 个数据源已保存');
    expect(data['syncResultChanges'], contains('成绩：同步成功'));
    expect(data['syncResultChanges'], contains('培养方案：同步成功'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('同一数据源前一项成功、后一项失败时保留已写入数据并标记部分成功', (tester) async {
    final plugin = _plugin(
      actions: {'refreshSources': 'refreshSources'},
      sourceSync: {
        'fullSync': [
          _entry('syncGrades', 'jwglxt', 'jwglxtEnabled', label: '成绩'),
          _entry('syncPlanFail', 'jwglxt', 'jwglxtEnabled', label: '培养方案'),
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
          (_pageWidget(tester).data['sourceSyncDatasetResults'] as List?)
                  ?.length ==
              2,
    );
    final data = _pageWidget(tester).data;
    final dataset = (data['sourceSyncDatasetResults'] as List).cast<Map>();
    expect(dataset.map((item) => item['ok']), [true, false]);
    expect(dataset.last['summary'], contains('合成源失败'));
    final source = (data['sourceSyncResults'] as List).cast<Map>().single;
    expect(source['ok'], isFalse);
    expect(source['partial'], isTrue);
    expect(source['summary'], contains('合成源失败'));
    expect(state.committedSourceIds, ['$_pluginId:jwglxt']);
    expect(data['jwglxtStatusLabel'], '部分成功');
    expect(data['jwglxtStatusTone'], 'warning');
    expect(data['syncResultStatus'], 'partial');
    expect(data['syncResultSummary'], '同步部分完成：1 个数据源部分保存（未保存：培养方案）');
    expect(data['syncResultChanges'], contains('成绩：同步成功'));
    expect(data['syncResultChanges'], contains('培养方案：同步失败'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('同一数据源前一项失败不阻塞后一项写回', (tester) async {
    final plugin = _plugin(
      actions: {'refreshSources': 'refreshSources'},
      sourceSync: {
        'fullSync': [
          _entry('syncGradesFail', 'jwglxt', 'jwglxtEnabled', label: '成绩'),
          _entry('syncPlan', 'jwglxt', 'jwglxtEnabled', label: '培养方案'),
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
          (_pageWidget(tester).data['sourceSyncDatasetResults'] as List?)
                  ?.length ==
              2,
    );
    final data = _pageWidget(tester).data;
    final dataset = (data['sourceSyncDatasetResults'] as List).cast<Map>();
    expect(dataset.map((item) => item['ok']), [false, true]);
    final source = (data['sourceSyncResults'] as List).cast<Map>().single;
    expect(source['ok'], isFalse);
    expect(source['partial'], isTrue);
    expect(state.committedSourceIds, ['$_pluginId:jwglxt']);
    expect(data['jwglxtStatusLabel'], '部分成功');
    expect(data['syncResultSummary'], '同步部分完成：1 个数据源部分保存（未保存：成绩）');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('多数据集源全部成功才更新全局同步时间，部分失败保持未更新', (tester) async {
    final plugin = _plugin(
      actions: {'refreshSources': 'refreshSources'},
      sourceSync: {
        'fullSync': [
          _entry('syncGradesData', 'jwglxt', 'jwglxtEnabled', label: '成绩'),
          _entry('syncPlanFailData', 'jwglxt', 'jwglxtEnabled', label: '培养方案'),
        ],
        'lightSync': [
          _entry('syncGradesData', 'jwglxt', 'jwglxtEnabled', label: '成绩'),
          _entry('syncPlanData', 'jwglxt', 'jwglxtEnabled', label: '培养方案'),
        ],
      },
    );
    final dir = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('source_sync_partial_'),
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
    await tester.tap(find.text('完整同步'));
    await _waitUntil(
      tester,
      () =>
          _pageWidget(tester).data['syncBusy'] == false &&
          (_pageWidget(tester).data['sourceSyncDatasetResults'] as List?)
                  ?.length ==
              2,
    );
    expect(state.repository!.document.lastSuccessfulSyncAt, isNull);
    expect(_pageWidget(tester).data['hasSuccessfulSync'], isFalse);
    expect(_pageWidget(tester).data['jwglxtStatusLabel'], '部分成功');
    await tester.pump(const Duration(seconds: 5));

    await tester.tap(find.text('轻量同步'));
    await _waitUntil(
      tester,
      () =>
          _pageWidget(tester).data['syncBusy'] == false &&
          (_pageWidget(tester).data['sourceSyncDatasetResults'] as List?)
                  ?.length ==
              2 &&
          _pageWidget(tester).data['syncResultStatus'] == 'success',
    );
    expect(state.repository!.document.lastSuccessfulSyncAt, isNotNull);
    expect(_pageWidget(tester).data['hasSuccessfulSync'], isTrue);
    expect(_pageWidget(tester).data['jwglxtStatusLabel'], '同步成功');
    expect(_pageWidget(tester).data['syncResultSummary'], '同步完成：1 个数据源已保存');
  });

  testWidgets('整批同步结束后立即重跑一次 onLoad，派生字段刷新且不重复写回', (tester) async {
    final plugin = _plugin(
      actions: {'refreshSources': 'refreshSources'},
      sourceSync: {
        'fullSync': [
          _entry('syncGrades', 'jwglxt', 'jwglxtEnabled', label: '成绩'),
          _entry('syncPlan', 'jwglxt', 'jwglxtEnabled', label: '培养方案'),
        ],
      },
    );
    final state = _SyncState();
    addTearDown(state.dispose);
    await _mountSyncPage(tester, state, plugin);
    await _waitReady(tester);
    expect(_pageWidget(tester).data['statsGpaText'], 'r');

    await tester.tap(find.text('完整同步'));
    await _waitUntil(
      tester,
      () =>
          _pageWidget(tester).data['syncBusy'] == false &&
          (_pageWidget(tester).data['sourceSyncDatasetResults'] as List?)
                  ?.length ==
              2 &&
          _pageWidget(tester).data['statsGpaText'] == 'rr',
    );
    final data = _pageWidget(tester).data;
    expect(data['refreshTrace'], 'rr');
    expect(data['statsGpaText'], 'rr');
    // 一次整批两数据集：各一次预览与一次提交，onLoad 刷新不产生额外写回。
    expect(state.previewSourceIds, ['$_pluginId:jwglxt', '$_pluginId:jwglxt']);
    expect(state.committedSourceIds, [
      '$_pluginId:jwglxt',
      '$_pluginId:jwglxt',
    ]);
    await _pumpFrames(tester, 8);
    expect(state.previewSourceIds, hasLength(2));
    expect(state.committedSourceIds, hasLength(2));
    expect(_pageWidget(tester).data['refreshTrace'], 'rr');
    expect(_pageWidget(tester).data['syncResultStatus'], 'success');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('部分成功也刷新 onLoad，且源卡片按失败优先持久化', (tester) async {
    final plugin = _plugin(
      actions: {'refreshSources': 'refreshSources'},
      sourceSync: {
        'fullSync': [
          _entry('syncGrades', 'jwglxt', 'jwglxtEnabled', label: '成绩'),
          _entry('syncPlanFail', 'jwglxt', 'jwglxtEnabled', label: '培养方案'),
        ],
      },
    );
    final storage = MemoryPluginStorage();
    final state = _SyncState();
    addTearDown(state.dispose);
    await _mountSyncPage(tester, state, plugin, storage: storage);
    await _waitReady(tester);
    await tester.tap(find.text('完整同步'));
    await _waitUntil(
      tester,
      () =>
          _pageWidget(tester).data['syncBusy'] == false &&
          (_pageWidget(tester).data['sourceSyncDatasetResults'] as List?)
                  ?.length ==
              2 &&
          _pageWidget(tester).data['statsGpaText'] == 'rr',
    );
    expect(_pageWidget(tester).data['jwglxtStatusLabel'], '部分成功');
    await _pumpFrames(tester, 2);
    final stored = await storage.read(_pluginId, 'host.sourceSync.last');
    final sources = (stored as Map)['sources'] as List;
    final row = sources.single as Map;
    expect(row['sourceId'], 'jwglxt');
    expect(row['ok'], isFalse);
    expect(row['partial'], isTrue);

    await tester.pumpWidget(const SizedBox());
    await _mountSyncPage(tester, state, plugin, storage: storage);
    await _waitReady(tester);
    final restored = (_pageWidget(tester).data['sourceSyncResults'] as List)
        .cast<Map>()
        .single;
    expect(restored['ok'], isFalse);
    expect(restored['partial'], isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('同一数据源登录失效后仅跳过该源后续数据集，其他数据源继续', (tester) async {
    final flows = {
      'schemaVersion': 2,
      'flows': {
        'refreshSources': _refreshFlow(),
        'syncCasProbe': {
          'id': 'syncCasProbe',
          'steps': [
            {
              'id': 'probe',
              'op': 'request',
              'method': 'GET',
              'url': 'https://school.example/probe',
              'responseType': 'text',
              'saveAs': 'probeText',
            },
            _stepSet(true, 'writeback'),
            _stepEmit('writeback'),
          ],
        },
        'syncPlanSkip': _sourceFlow(
          id: 'syncPlanSkip',
          sourceId: 'jwglxt',
          summary: '培养方案完成',
        ),
        'syncOtherOk': _sourceFlow(
          id: 'syncOtherOk',
          sourceId: 'aexp',
          summary: '实验教务完成',
        ),
      },
    };
    final plugin = ExternalPlugin.fromJson(
      manifestSource: jsonEncode(_manifest()),
      flowsSource: jsonEncode(flows),
      viewsSource: jsonEncode(
        _views(
          actions: {'refreshSources': 'refreshSources'},
          sourceSync: {
            'fullSync': [
              _entry('syncCasProbe', 'jwglxt', 'jwglxtEnabled', label: '登录校验'),
              _entry('syncPlanSkip', 'jwglxt', 'jwglxtEnabled', label: '培养方案'),
              _entry('syncOtherOk', 'aexp', 'aexpEnabled', label: '实验教务'),
            ],
          },
        ),
      ),
    );
    final state = _SyncState();
    addTearDown(state.dispose);
    await _mountSyncPage(
      tester,
      state,
      plugin,
      transport: _StatusTransport(401),
    );
    await _waitReady(tester);
    await tester.tap(find.text('完整同步'));
    await _waitUntil(
      tester,
      () =>
          _pageWidget(tester).data['syncBusy'] == false &&
          (_pageWidget(tester).data['sourceSyncDatasetResults'] as List?)
                  ?.length ==
              3,
    );
    final data = _pageWidget(tester).data;
    final dataset = (data['sourceSyncDatasetResults'] as List).cast<Map>();
    expect(dataset.map((row) => row['label']), ['登录校验', '培养方案', '实验教务']);
    expect(dataset.map((row) => row['ok']), [false, false, true]);
    expect(dataset.map((row) => row['skipped']), [false, true, false]);
    expect(dataset[0]['summary'], contains('401'));
    expect(dataset[1]['statusLabel'], '已跳过');
    expect(dataset[1]['summary'], contains('登录状态已失效'));
    // 登录失效的源不再发起后续动作，只写回了另一个数据源。
    expect(state.committedSourceIds, ['$_pluginId:aexp']);
    expect(data['jwglxtStatusLabel'], '需要重新登录');
    expect(data['jwglxtStatusTone'], 'warning');
    expect(data['aexpStatusLabel'], '同步成功');
    expect(data['syncResultStatus'], 'partial');
    expect(data['syncResultSummary'], '1/2 个数据源同步成功，共 2 条记录');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('部分成功仍执行一次组级 followUp，状态标记为 partial', (tester) async {
    final plugin = _plugin(
      actions: {
        'refreshSources': 'refreshSources',
        'syncGrades': 'syncGrades',
        'syncPlanFail': 'syncPlanFail',
        'setGradeFilters': 'setGradeFilters',
      },
      sourceSync: {
        'fullSync': [
          _entry('syncGrades', 'jwglxt', 'jwglxtEnabled', label: '成绩'),
          _entry('syncPlanFail', 'jwglxt', 'jwglxtEnabled', label: '培养方案'),
        ],
      },
      actionFollowUps: const {
        'fullSync': ['setGradeFilters'],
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
          (_pageWidget(tester).data['sourceSyncDatasetResults'] as List?)
                  ?.length ==
              2 &&
          _pageWidget(tester).data['filterTrace'] == 'x',
    );
    await _pumpFrames(tester, 8);
    final data = _pageWidget(tester).data;
    expect(data['filterTrace'], 'x');
    expect(data['sourceFollowTrace'], isNull);
    expect(data['syncResultStatus'], 'partial');
    expect(data['syncBusy'], isFalse);
    expect(state.committedSourceIds, ['$_pluginId:jwglxt']);
    await tester.pumpWidget(const SizedBox());
  });
}
