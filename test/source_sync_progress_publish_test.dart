import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_import.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/ui/external_plugin_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

const String _pluginId = 'org.demo.syncprogress';
const String _origin = 'https://offline.example';

/// 组同步不发网络请求时用的占位传输层。
class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) =>
      throw StateError('unused');
}

/// 全部数据源都连不上：传输层固定抛网络不可达。
class _OfflineTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) async =>
      throw const PluginFailure('SESSION_TRANSPORT_NETWORK', '会话网络连接失败');
}

Map<String, Object?> _manifest() => {
  'schemaVersion': 2,
  'id': _pluginId,
  'name': '同步进度演示',
  'description': '数据源组同步进度发布回归',
  'functionType': 'page',
  'category': 'tools',
  'version': '0.1.0',
  'hostRange': '>=1.0.0 <2.0.0',
  'license': 'MIT',
  'permissions': [
    {
      'capability': 'network.request',
      'origins': <String>[_origin],
    },
    {'capability': 'data.write', 'origins': <Object?>[]},
  ],
  'dependencies': <Object?>[],
  'entry': {'flows': 'flows.json', 'views': 'views.json'},
  'contributes': [
    {'slot': 'ui.page', 'flow': 'refresh', 'view': 'home'},
  ],
};

Map<String, Object?> _views() => {
  'schemaVersion': 2,
  'pages': {
    'home': {
      'title': '同步进度',
      'onLoad': 'refresh',
      // 组同步动作不登记在 actions 里：它由 sourceSync 编排解析（登记成同名
      // 流程会被当成 FLOW_NOT_FOUND）。
      'actions': {'refresh': 'refresh'},
      'sourceSync': {
        'fullSync': [
          {
            'action': 'syncAlpha',
            'sourceId': 'alpha',
            'enabledField': 'alphaEnabled',
            'label': '甲源',
          },
          {
            'action': 'syncBeta',
            'sourceId': 'beta',
            'enabledField': 'betaEnabled',
            'label': '乙源',
          },
          {
            'action': 'syncGamma',
            'sourceId': 'gamma',
            'enabledField': 'gammaEnabled',
            'label': '丙源',
          },
        ],
      },
      'root': {
        'type': 'column',
        'children': [
          {'type': 'button', 'label': '完整同步', 'action': 'fullSync'},
          {'type': 'text', 'value': '3 源组'},
        ],
      },
    },
  },
};

Map<String, Object?> _stepSet(Object? value, String saveAs) => {
  'id': saveAs,
  'op': 'set',
  'value': value,
  'saveAs': saveAs,
};

Map<String, Object?> _stepEmit(String input) => {
  'id': 'emit$input',
  'op': 'emit',
  'input': input,
  'saveAs': input,
};

/// 在线源：声明写回 + 一句摘要，写回本身由 AppState 替身执行。
Map<String, Object?> _onlineFlow(String id, String summary) => {
  'id': id,
  'steps': [
    _stepSet(true, 'writeback'),
    _stepSet(summary, 'syncSummary'),
    _stepEmit('writeback'),
    _stepEmit('syncSummary'),
  ],
};

/// 连不上的源：请求在传输层直接抛网络不可达，宿主据此判 offline。
Map<String, Object?> _offlineFlow(String id) => {
  'id': id,
  'steps': [
    {
      'id': 'probe',
      'op': 'request',
      'method': 'GET',
      'url': '$_origin/portal',
      'responseType': 'json',
      'saveAs': 'portal',
    },
    _stepSet('连不上', 'syncSummary'),
    _stepEmit('syncSummary'),
  ],
};

/// 断言失败的源：走普通失败分支，用来看 N/M 汇总文案。
Map<String, Object?> _failingFlow(String id) => {
  'id': id,
  'steps': [
    _stepSet(false, 'sourceOk'),
    {
      'id': 'assertOk',
      'op': 'assert',
      'input': 'sourceOk',
      'equals': true,
      'message': '合成源失败',
    },
  ],
};

Map<String, Object?> _flows(String mode) {
  Map<String, Object?> source(String id, String summary) =>
      mode == 'offline' ? _offlineFlow(id) : _onlineFlow(id, summary);
  return {
    'schemaVersion': 2,
    'flows': {
      'refresh': {
        'id': 'refresh',
        'steps': [
          _stepSet(true, 'alphaEnabled'),
          _stepEmit('alphaEnabled'),
          _stepSet(true, 'betaEnabled'),
          _stepEmit('betaEnabled'),
          _stepSet(true, 'gammaEnabled'),
          _stepEmit('gammaEnabled'),
        ],
      },
      'syncAlpha': source('syncAlpha', '甲源完成'),
      'syncBeta': source('syncBeta', '乙源完成'),
      'syncGamma': mode == 'partial'
          ? _failingFlow('syncGamma')
          : source('syncGamma', '丙源完成'),
    },
  };
}

ExternalPlugin _plugin(String mode) => ExternalPlugin.fromJson(
  manifestSource: jsonEncode(_manifest()),
  flowsSource: jsonEncode(_flows(mode)),
  viewsSource: jsonEncode(_views()),
);

/// 写回替身：每次写回算 2 条记录（1 课 + 1 节），并让出一帧让组循环能被观察到。
class _SyncState extends AppState {
  @override
  Future<DeclarativeWritebackResult> applyDeclarativeImport({
    required String sourceId,
    required Map<String, Object?> outputs,
    bool dryRun = true,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return DeclarativeWritebackResult(
      addedCourses: 1,
      addedSessions: 1,
      addedGrades: 0,
      addedExams: 0,
      updated: 0,
      dryRun: dryRun,
      saved: !dryRun,
    );
  }
}

Map<String, Object?> _pageData(WidgetTester tester) =>
    tester.widget<DeclarativePage>(find.byType(DeclarativePage)).data;

Future<void> _pumpFrames(WidgetTester tester, [int frames = 6]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

Future<void> _mountPage(
  WidgetTester tester,
  AppState state,
  ExternalPlugin plugin, {
  required NetworkTransport transport,
}) async {
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: state,
      child: MaterialApp(
        home: ExternalPluginPage(
          key: UniqueKey(),
          pluginId: _pluginId,
          viewId: 'home',
          pluginOverride: plugin,
          transportOverride: transport,
          grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
        ),
      ),
    ),
  );
  await _pumpFrames(tester);
}

/// 点一次完整同步并逐帧记录 `syncOverall`，返回观察到的进度序列。
Future<List<double?>> _runFullSync(WidgetTester tester) async {
  await tester.tap(find.text('完整同步'));
  final seen = <double?>[];
  for (var i = 0; i < 400; i++) {
    await tester.pump(const Duration(milliseconds: 10));
    final data = _pageData(tester);
    seen.add(data['syncOverall'] as double?);
    if (data['syncBusy'] != true && data['syncOverall'] == 1) break;
  }
  return seen;
}

void main() {
  test('进度总线按已完成源数推进，整批结束固定为 1', () {
    final progress = SourceSyncProgressController();
    addTearDown(progress.dispose);
    progress.begin(3);
    expect(progress.overall.value, 0);
    expect(progress.currentSource.value, isNull);
    progress.enter(0, 'alpha');
    expect(progress.currentSource.value, 'alpha');
    expect(progress.overall.value, 0);
    progress.advance(1);
    expect(progress.overall.value, closeTo(1 / 3, 0.001));
    expect(progress.pageFields.value['syncOverall'], closeTo(1 / 3, 0.001));
    progress.enter(1, 'beta');
    expect(progress.currentSource.value, 'beta');
    progress.advance(2);
    expect(progress.overall.value, closeTo(2 / 3, 0.001));
    progress.finish();
    expect(progress.overall.value, 1);
    expect(progress.currentSource.value, isNull);
    expect(progress.pageFields.value['syncOverall'], 1.0);
  });

  testWidgets('3 源组同步：第 1 源完成后 syncOverall≈0.33，全部完成后 ==1 且 syncBusy==false', (
    tester,
  ) async {
    final plugin = _plugin('online');
    final state = _SyncState();
    addTearDown(state.dispose);
    await _mountPage(tester, state, plugin, transport: _NoTransport());
    expect(_pageData(tester)['alphaEnabled'], isTrue);

    final seen = await _runFullSync(tester);
    expect(
      seen.whereType<double>().any((v) => (v - 1 / 3).abs() < 0.01),
      isTrue,
      reason: '第 1 个源完成后应发布 1/3，实际序列=$seen',
    );
    // 单调不减：整批进度不允许回退。
    final values = seen.whereType<double>().toList();
    for (var i = 1; i < values.length; i++) {
      expect(values[i], greaterThanOrEqualTo(values[i - 1]));
    }

    final done = _pageData(tester);
    expect(done['syncOverall'], 1.0);
    expect(done['syncBusy'], isFalse);
    expect(done['syncCurrentSource'], isNull);
    expect(done['syncResultSummary'], '同步完成：3 个数据源已保存');
    expect(done['sourceSyncResults'], hasLength(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('全部连不上时 summary 为基准原文，进度仍收尾到 1 且不 busy', (tester) async {
    final plugin = _plugin('offline');
    final state = _SyncState();
    addTearDown(state.dispose);
    await _mountPage(tester, state, plugin, transport: _OfflineTransport());
    expect(_pageData(tester)['alphaEnabled'], isTrue);

    await _runFullSync(tester);
    final done = _pageData(tester);
    expect(done['syncResultSummary'], '连不上学校服务器，请确认已连校园网或开启 atrust');
    expect(done['syncSummary'], '连不上学校服务器，请确认已连校园网或开启 atrust');
    expect(done['syncResultOffline'], isTrue);
    expect(done['syncOverall'], 1.0);
    expect(done['syncBusy'], isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('部分成功时 summary 为基准原文「N/M 个数据源同步成功，共 K 条记录」', (tester) async {
    final plugin = _plugin('partial');
    final state = _SyncState();
    addTearDown(state.dispose);
    await _mountPage(tester, state, plugin, transport: _NoTransport());
    expect(_pageData(tester)['alphaEnabled'], isTrue);

    await _runFullSync(tester);
    final done = _pageData(tester);
    // 甲、乙各写回 2 条记录，丙源断言失败：2/3 成功、共 4 条记录。
    expect(done['syncResultSummary'], '2/3 个数据源同步成功，共 4 条记录');
    expect(done['syncResultStatus'], 'partial');
    expect(done['syncBusy'], isFalse);
    expect(done['syncOverall'], 1.0);
    expect(tester.takeException(), isNull);
  });
}
