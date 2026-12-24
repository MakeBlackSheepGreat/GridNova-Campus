import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/app_plugins.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_import.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_runner.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_manifest.dart';
import 'package:gridnova_campus/ui/external_plugin_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

Map<String, Object?> _sampleOutputs({
  String source = 'org.demo.syncpage',
  String courseName = '高等数学',
}) => {
  'semesters': [
    {
      'id': '2026-2027-1',
      'name': '2026-2027 第一学期',
      'startDate': '2026-08-31',
      'totalWeeks': 20,
    },
  ],
  'courses': [
    {
      'id': 'C1',
      'semesterId': '2026-2027-1',
      'name': courseName,
      'teacher': '张老师',
      'credit': 4,
      'courseType': '必修',
    },
  ],
  'sessions': [
    {
      'courseId': 'C1',
      'semesterId': '2026-2027-1',
      'weekday': 1,
      'startSlot': 1,
      'endSlot': 2,
      'weeks': '1-2',
      'location': 'A101',
    },
  ],
  'grades': [
    {
      'semesterId': '2026-2027-1',
      'courseName': courseName,
      'courseCode': 'MATH1',
      'credit': 4,
      'score': 92,
      'gradePoint': 4.2,
      'courseType': '必修',
    },
  ],
  'exams': [
    {
      'semesterId': '2026-2027-1',
      'courseName': courseName,
      'examDate': '2026-12-25',
      'startTime': '09:00',
      'endTime': '11:00',
      'location': 'A101',
    },
  ],
};

Map<String, Object?> _manifest() => {
  'schemaVersion': 2,
  'id': 'org.demo.syncpage',
  'name': '同步页面插件',
  'description': '合成同步写回与会话通道测试',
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
    {'capability': 'data.read', 'origins': <Object?>[]},
    {'capability': 'data.write', 'origins': <Object?>[]},
  ],
  'dependencies': <Object?>[],
  'entry': {'flows': 'flows.json', 'views': 'views.json'},
  'contributes': [
    {'slot': 'ui.page', 'flow': 'load', 'view': 'home'},
  ],
};

Map<String, Object?> _flows() => {
  'schemaVersion': 2,
  'flows': {
    'load': {
      'id': 'load',
      'steps': [
        {'id': 'noop', 'op': 'set', 'value': true, 'saveAs': 'loaded'},
      ],
    },
    'sync': {
      'id': 'sync',
      'steps': [
        {
          'id': 'sem',
          'op': 'set',
          'value': _sampleOutputs()['semesters'],
          'saveAs': 'semesters',
        },
        {
          'id': 'course',
          'op': 'set',
          'value': _sampleOutputs()['courses'],
          'saveAs': 'courses',
        },
        {
          'id': 'session',
          'op': 'set',
          'value': _sampleOutputs()['sessions'],
          'saveAs': 'sessions',
        },
        {
          'id': 'grade',
          'op': 'set',
          'value': _sampleOutputs()['grades'],
          'saveAs': 'grades',
        },
        {
          'id': 'exam',
          'op': 'set',
          'value': _sampleOutputs()['exams'],
          'saveAs': 'exams',
        },
        {'id': 'marker', 'op': 'set', 'value': true, 'saveAs': 'writeback'},
        {
          'id': 'summary',
          'op': 'set',
          'value': '同步预览完成',
          'saveAs': 'syncSummary',
        },
        {'id': 'e0', 'op': 'emit', 'input': 'semesters', 'saveAs': 'semesters'},
        {'id': 'e1', 'op': 'emit', 'input': 'courses', 'saveAs': 'courses'},
        {'id': 'e2', 'op': 'emit', 'input': 'sessions', 'saveAs': 'sessions'},
        {'id': 'e3', 'op': 'emit', 'input': 'grades', 'saveAs': 'grades'},
        {'id': 'e4', 'op': 'emit', 'input': 'exams', 'saveAs': 'exams'},
        {'id': 'e5', 'op': 'emit', 'input': 'writeback', 'saveAs': 'writeback'},
        {
          'id': 'e6',
          'op': 'emit',
          'input': 'syncSummary',
          'saveAs': 'syncSummary',
        },
      ],
    },
    'emptySync': {
      'id': 'emptySync',
      'steps': [
        {'id': 'sem', 'op': 'set', 'value': <Object?>[], 'saveAs': 'semesters'},
        {'id': 'marker', 'op': 'set', 'value': true, 'saveAs': 'writeback'},
        {'id': 'e0', 'op': 'emit', 'input': 'semesters', 'saveAs': 'semesters'},
        {'id': 'e1', 'op': 'emit', 'input': 'writeback', 'saveAs': 'writeback'},
      ],
    },
    'login': {
      'id': 'login',
      'steps': [
        {'id': 'phone', 'op': 'set', 'value': '13800000000', 'saveAs': 'phone'},
        {
          'id': 'activate',
          'op': 'session_activate',
          'input': 'phone',
          'saveAs': 'authPhoneMasked',
        },
        {
          'id': 'full',
          'op': 'set',
          'value': 'autoFull',
          'saveAs': 'afterLoginFullAction',
        },
        {
          'id': 'weekly',
          'op': 'set',
          'value': 'autoWeekly',
          'saveAs': 'afterLoginWeeklyAction',
        },
        {
          'id': 'e0',
          'op': 'emit',
          'input': 'authPhoneMasked',
          'saveAs': 'authPhoneMasked',
        },
        {
          'id': 'e1',
          'op': 'emit',
          'input': 'afterLoginFullAction',
          'saveAs': 'afterLoginFullAction',
        },
        {
          'id': 'e2',
          'op': 'emit',
          'input': 'afterLoginWeeklyAction',
          'saveAs': 'afterLoginWeeklyAction',
        },
      ],
    },
    'logout': {
      'id': 'logout',
      'steps': [
        {'id': 'clear', 'op': 'session_logout'},
      ],
    },
    'spoofSeed': {
      'id': 'spoofSeed',
      'steps': [
        {'id': 'auth', 'op': 'set', 'value': 'signedIn', 'saveAs': 'authState'},
        {'id': 'flag', 'op': 'set', 'value': '1', 'saveAs': 'authenticated'},
        {
          'id': 'phone',
          'op': 'set',
          'value': '99999999999',
          'saveAs': 'authPhoneMasked',
        },
        {
          'id': 'mark',
          'op': 'set',
          'value': 'spoofSeedDone',
          'saveAs': 'seedMark',
        },
        {'id': 'e0', 'op': 'emit', 'input': 'authState', 'saveAs': 'authState'},
        {
          'id': 'e1',
          'op': 'emit',
          'input': 'authenticated',
          'saveAs': 'authenticated',
        },
        {
          'id': 'e2',
          'op': 'emit',
          'input': 'authPhoneMasked',
          'saveAs': 'authPhoneMasked',
        },
        {'id': 'e3', 'op': 'emit', 'input': 'seedMark', 'saveAs': 'seedMark'},
      ],
    },
    'failSeed': {
      'id': 'failSeed',
      'steps': [
        {
          'id': 'fail',
          'op': 'assert',
          'input': 'phone',
          'empty': true,
          'message': '合成失败',
        },
      ],
    },
    'autoFull': {
      'id': 'autoFull',
      'steps': [
        {'id': 'choice', 'op': 'set', 'value': 'full', 'saveAs': 'autoChosen'},
        {
          'id': 'emit',
          'op': 'emit',
          'input': 'autoChosen',
          'saveAs': 'autoChosen',
        },
      ],
    },
    'autoWeekly': {
      'id': 'autoWeekly',
      'steps': [
        {
          'id': 'choice',
          'op': 'set',
          'value': 'weekly',
          'saveAs': 'autoChosen',
        },
        {
          'id': 'emit',
          'op': 'emit',
          'input': 'autoChosen',
          'saveAs': 'autoChosen',
        },
      ],
    },
  },
};

Map<String, Object?> _views() => {
  'schemaVersion': 2,
  'pages': {
    'home': {
      'title': '同步页面',
      'actions': {
        'sync': 'sync',
        'emptySync': 'emptySync',
        'login': 'login',
        'logout': 'logout',
        'spoofSeed': 'spoofSeed',
        'failSeed': 'failSeed',
        'autoFull': 'autoFull',
        'autoWeekly': 'autoWeekly',
      },
      'root': {
        'type': 'column',
        'children': [
          {
            'type': 'styledText',
            'value': {'field': 'authState'},
          },
          {
            'type': 'styledText',
            'value': {'field': 'authPhoneMasked'},
          },
          {
            'type': 'styledText',
            'value': {'field': 'syncResultSummary'},
          },
          {
            'type': 'styledText',
            'value': {'field': 'autoChosen'},
          },
          {
            'type': 'styledText',
            'value': {'field': 'lastSuccessfulSyncText'},
          },
          {'type': 'button', 'label': '执行同步', 'action': 'sync'},
          {'type': 'button', 'label': '空同步', 'action': 'emptySync'},
          {'type': 'button', 'label': '登录', 'action': 'login'},
          {'type': 'button', 'label': '退出登录', 'action': 'logout'},
        ],
      },
    },
  },
};

ExternalPlugin _plugin() => ExternalPlugin.fromJson(
  manifestSource: jsonEncode(_manifest()),
  flowsSource: jsonEncode(_flows()),
  viewsSource: jsonEncode(_views()),
);

Map<String, Object?> _mappingViews() => {
  'schemaVersion': 2,
  'pages': {
    'home': {
      'title': '映射',
      'root': {'type': 'text', 'value': 'ok'},
    },
  },
};

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() predicate, {
  int frames = 60,
}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    if (predicate()) {
      await tester.pump();
      return;
    }
  }
  fail('pumpUntil 条件在限定帧内未满足');
}

DeclarativePage _pageWidget(WidgetTester tester) =>
    tester.widget<DeclarativePage>(find.byType(DeclarativePage));

void main() {
  late Directory dir;
  late AppState state;

  setUp(() async {
    await appPlugins.detachStore();
    dir = await Directory.systemTemp.createTemp('decl_page_sync_');
    state = AppState(
      vault: _NoSaveVault(
        directory: dir,
        keyStore: InMemoryKeyStore(),
        crypto: CryptoService(),
      ),
    );
    await state.init();
    expect(await state.createVault(), isTrue);
  });

  tearDown(() async {
    state.dispose();
    await appPlugins.detachStore();
    for (var i = 0; i < 10; i++) {
      try {
        if (await dir.exists()) await dir.delete(recursive: true);
        break;
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
  });

  test('map_value 与 map_records 行模板/查表/数值偏移均为通用能力', () async {
    final manifest = {
      ..._manifest(),
      'id': 'org.demo.mapping',
      'permissions': [
        {
          'capability': 'network.request',
          'origins': ['https://school.example'],
        },
      ],
      'contributes': [
        {'slot': 'ui.page', 'flow': 'load', 'view': 'home'},
      ],
    };
    final flows = {
      'schemaVersion': 2,
      'flows': {
        'load': {
          'id': 'load',
          'steps': [
            {
              'id': 'raw',
              'op': 'set',
              'saveAs': 'raw',
              'value': [
                {'xnm': '2025', 'xqm': '3', 'name': '高等数学'},
                {'xnm': '2025', 'xqm': '12', 'name': '大学物理'},
              ],
            },
            {
              'id': 'rows',
              'op': 'map_records',
              'input': 'raw',
              'saveAs': 'rows',
              'fields': {
                'yearStart': {'path': 'xnm', 'type': 'int'},
                'yearEnd': {'path': 'xnm', 'type': 'int', 'offset': 1},
                'termIndex': {
                  'path': 'xqm',
                  'map': {'3': '1', '12': '2'},
                },
                'semesterId': {
                  'value': '{{yearStart}}-{{yearEnd}}-{{termIndex}}',
                },
                'courseName': {'path': 'name'},
              },
            },
            {'id': 'flag', 'op': 'set', 'saveAs': 'flag', 'value': true},
            {
              'id': 'lookup',
              'op': 'map_value',
              'input': 'flag',
              'values': {'true': '1', 'false': '0'},
              'saveAs': 'flagValue',
            },
            {'id': 'e0', 'op': 'emit', 'input': 'rows', 'saveAs': 'rows'},
            {
              'id': 'e1',
              'op': 'emit',
              'input': 'flagValue',
              'saveAs': 'flagValue',
            },
          ],
        },
      },
    };
    final plugin = ExternalPlugin.fromJson(
      manifestSource: jsonEncode(manifest),
      flowsSource: jsonEncode(flows),
      viewsSource: jsonEncode(_mappingViews()),
    );
    final broker = HostBroker(
      transport: _NoopTransport(),
      grants: {
        plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
      },
    );
    final outputs = await plugin.runFlow(
      'load',
      broker: broker,
      prompts: (_) async => const {},
    );
    expect(outputs['flagValue'], '1');
    expect(outputs['rows'], [
      {
        'yearStart': 2025,
        'yearEnd': 2026,
        'termIndex': '1',
        'semesterId': '2025-2026-1',
        'courseName': '高等数学',
      },
      {
        'yearStart': 2025,
        'yearEnd': 2026,
        'termIndex': '2',
        'semesterId': '2025-2026-2',
        'courseName': '大学物理',
      },
    ]);
  });

  test('不存在的 map_value 键在无 default 时返回 FLOW_MAP_NOT_FOUND', () async {
    final flows = {
      'schemaVersion': 2,
      'flows': {
        'load': {
          'id': 'load',
          'steps': [
            {'id': 'v', 'op': 'set', 'value': 'x', 'saveAs': 'value'},
            {
              'id': 'map',
              'op': 'map_value',
              'input': 'value',
              'values': {'1': '3'},
              'saveAs': 'mapped',
            },
          ],
        },
      },
    };
    final plugin = ExternalPlugin.fromJson(
      manifestSource: jsonEncode(_manifest()),
      flowsSource: jsonEncode(flows),
      viewsSource: jsonEncode(_mappingViews()),
    );
    final broker = HostBroker(
      transport: _NoopTransport(),
      grants: {
        plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
      },
    );
    await expectLater(
      plugin.runFlow('load', broker: broker, prompts: (_) async => const {}),
      throwsA(
        isA<PluginFailure>().having(
          (error) => error.code,
          'code',
          'FLOW_MAP_NOT_FOUND',
        ),
      ),
    );
  });

  testWidgets('声明式页面同步先预览后确认写回，取消/空数据/保存失败保护不破坏现有数据', (tester) async {
    final plugin = _plugin();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: ExternalPluginPage(
            pluginId: plugin.manifest.id,
            viewId: 'home',
            pluginOverride: plugin,
            grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 80));
    final initial = _pageWidget(tester).data;
    expect(initial['authState'], 'signedOut');
    expect(initial['recommendedFull'], isTrue);
    expect(initial['hasSyncResult'], isFalse);
    expect(initial['syncResultStatus'], '');
    expect(initial['syncResultNeedsLogin'], isFalse);
    expect(initial['syncResultOffline'], isFalse);
    expect(initial['lastSuccessfulSyncText'], '暂无成功同步记录');
    expect(find.text('暂无成功同步记录'), findsOneWidget);

    await tester.tap(find.text('执行同步'));
    await _pumpUntil(
      tester,
      () => find.text('确认写回同步结果？').evaluate().isNotEmpty,
    );
    expect(find.text('确认写回同步结果？'), findsOneWidget);
    expect(find.textContaining('课程 +1 · 时段 +1'), findsOneWidget);
    expect(state.repository!.document.courses, isEmpty);

    await tester.tap(find.text('取消'));
    await _pumpUntil(
      tester,
      () => _pageWidget(tester).data['syncResultSummary'] == '已取消写回',
    );
    expect(state.repository!.document.courses, isEmpty);
    expect(_pageWidget(tester).data['hasSyncResult'], isTrue);
    expect(_pageWidget(tester).data['syncResultStatus'], 'cancelled');

    await tester.tap(find.text('执行同步'));
    await _pumpUntil(
      tester,
      () => find.text('确认写回同步结果？').evaluate().isNotEmpty,
    );
    await tester.tap(find.text('确认写回'));
    await _pumpUntil(
      tester,
      () => _pageWidget(
        tester,
      ).data['syncResultSummary'].toString().startsWith('已写回：'),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('已写回：课程 +1'), findsOneWidget);
    expect(state.repository!.document.courses.single.id, 'C1');
    expect(state.repository!.document.sessions, hasLength(1));
    expect(state.repository!.document.grades, hasLength(1));
    expect(state.repository!.document.exams, hasLength(1));
    expect(state.repository!.document.lastSuccessfulSyncAt, isNotNull);
    expect(_pageWidget(tester).data['hasSuccessfulSync'], isTrue);
    expect(_pageWidget(tester).data['syncResultStatus'], 'success');
    expect(
      _pageWidget(tester).data['lastSuccessfulSyncText'].toString(),
      startsWith('上次同步成功 '),
    );

    final beforeCount = state.repository!.document.courses.length;
    await tester.tap(find.text('空同步'));
    await _pumpUntil(
      tester,
      () => _pageWidget(
        tester,
      ).data['syncResultSummary'].toString().startsWith('写回失败：IMPORT_EMPTY'),
    );
    expect(find.text('确认写回同步结果？'), findsNothing);
    expect(_pageWidget(tester).data['syncResultStatus'], 'failed');
    expect(_pageWidget(tester).data['syncResultNeedsLogin'], isFalse);
    expect(_pageWidget(tester).data['syncResultOffline'], isFalse);
    expect(state.repository!.document.courses.length, beforeCount);
    expect(state.repository!.document.courses.single.id, 'C1');
  });

  testWidgets('登录后按 recommendedFull 自动执行所选后续 action，退出清空认证状态', (tester) async {
    final plugin = _plugin();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: ExternalPluginPage(
            pluginId: plugin.manifest.id,
            viewId: 'home',
            pluginOverride: plugin,
            grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 80));

    await tester.tap(find.text('登录'));
    await _pumpUntil(
      tester,
      () => _pageWidget(tester).data['autoChosen'] == 'full',
    );
    final loggedIn = _pageWidget(tester).data;
    expect(loggedIn['authState'], 'signedIn');
    expect(loggedIn['authenticated'], '1');
    expect(loggedIn['authPhoneMasked'], '138****0000');
    expect(loggedIn['needsReauth'], isFalse);
    expect(jsonEncode(loggedIn), isNot(contains('13800000000')));
    expect(loggedIn['autoChosen'], 'full');

    await tester.tap(find.text('退出登录'));
    await _pumpUntil(
      tester,
      () => _pageWidget(tester).data['authState'] == 'signedOut',
    );
    final loggedOut = _pageWidget(tester).data;
    expect(loggedOut['authenticated'], '');
    expect(loggedOut['authPhoneMasked'], '');
    expect(loggedOut['needsReauth'], isFalse);
    expect(jsonEncode(loggedOut), isNot(contains('13800000000')));

    await tester.runAsync(
      () => state.applyDeclarativeImport(
        sourceId: 'org.demo.seed',
        outputs: _sampleOutputs(source: 'org.demo.seed'),
        dryRun: false,
      ),
    );
    await tester.tap(find.text('登录'));
    await _pumpUntil(
      tester,
      () => _pageWidget(tester).data['autoChosen'] == 'weekly',
    );
    expect(_pageWidget(tester).data['autoChosen'], 'weekly');
  });

  test('写回事务拒绝未确认和过期预览，确认后才落库', () async {
    final transaction = DeclarativeWritebackTransaction(state: state);
    final preview = await transaction.preview(
      pluginId: 'org.demo.syncpage',
      outputs: _sampleOutputs(),
    );
    expect(preview.writeback.dryRun, isTrue);
    await expectLater(
      transaction.commit(preview, confirmed: false),
      throwsA(
        isA<DeclarativeImportException>().having(
          (e) => e.code,
          'code',
          'WRITEBACK_CONFIRMATION_REQUIRED',
        ),
      ),
    );
    transaction.discard();
    await expectLater(
      transaction.commit(preview, confirmed: true),
      throwsA(
        isA<DeclarativeImportException>().having(
          (e) => e.code,
          'code',
          'WRITEBACK_PREVIEW_STALE',
        ),
      ),
    );
    expect(state.repository!.document.courses, isEmpty);
    final second = await transaction.preview(
      pluginId: 'org.demo.syncpage',
      outputs: _sampleOutputs(),
    );
    final saved = await transaction.commit(second, confirmed: true);
    expect(saved.saved, isTrue);
    expect(state.repository!.document.courses.single.id, 'C1');
  });

  test('预览后本地数据变化或登录账号变化时拒绝写回', () async {
    final first = DeclarativeWritebackTransaction(state: state);
    final stalePreview = await first.preview(
      pluginId: 'org.demo.syncpage',
      outputs: _sampleOutputs(),
    );
    await state.applyDeclarativeImport(
      sourceId: 'org.demo.other',
      outputs: _sampleOutputs(source: 'org.demo.other', courseName: '另一门课程'),
      dryRun: false,
    );
    await expectLater(
      first.commit(stalePreview, confirmed: true),
      throwsA(
        isA<DeclarativeImportException>().having(
          (error) => error.code,
          'code',
          'WRITEBACK_PREVIEW_STALE',
        ),
      ),
    );

    final second = DeclarativeWritebackTransaction(state: state);
    final accountPreview = await second.preview(
      pluginId: 'org.demo.syncpage',
      outputs: _sampleOutputs(courseName: '第二门课程'),
    );
    state.activatePluginSession('org.demo.syncpage', '13900000000');
    await expectLater(
      second.commit(accountPreview, confirmed: true),
      throwsA(
        isA<DeclarativeImportException>().having(
          (error) => error.code,
          'code',
          'WRITEBACK_ACCOUNT_CHANGED',
        ),
      ),
    );
    expect(
      state.repository!.document.courses.any((c) => c.name == '第二门课程'),
      isFalse,
    );
  });

  testWidgets('未获 data.write 授权时拒绝写回且不落库', (tester) async {
    final manifest = _manifest();
    final permissions = (manifest['permissions'] as List)
        .where((item) => (item as Map)['capability'] != 'data.write')
        .toList();
    final plugin = ExternalPlugin.fromJson(
      manifestSource: jsonEncode({...manifest, 'permissions': permissions}),
      flowsSource: jsonEncode(_flows()),
      viewsSource: jsonEncode(_views()),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: ExternalPluginPage(
            pluginId: plugin.manifest.id,
            viewId: 'home',
            pluginOverride: plugin,
            grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.text('执行同步'));
    await _pumpUntil(
      tester,
      () => _pageWidget(tester).data['syncResultStatus'] == 'failed',
    );
    expect(find.text('确认写回同步结果？'), findsNothing);
    expect(
      _pageWidget(tester).data['syncResultSummary'],
      contains('PERMISSION_DENIED'),
    );
    expect(state.repository!.document.courses, isEmpty);
  });

  testWidgets('formSheet seed 的手机号和验证码不留在页面数据，输出不能冒充会话字段', (tester) async {
    final plugin = _plugin();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: ExternalPluginPage(
            pluginId: plugin.manifest.id,
            viewId: 'home',
            pluginOverride: plugin,
            grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 80));
    final seed = {'phone': '13800000000', 'otp': '123456', 'className': '保留值'};
    DeclarativePage page() => _pageWidget(tester);
    final spoofFuture = page().onSeededAction!('spoofSeed', seed);
    await _pumpUntil(tester, () => page().data['seedMark'] == 'spoofSeedDone');
    await spoofFuture;
    var data = page().data;
    expect(jsonEncode(data), isNot(contains('13800000000')));
    expect(jsonEncode(data), isNot(contains('123456')));
    expect(data.containsKey('phone'), isFalse);
    expect(data.containsKey('otp'), isFalse);
    expect(data['className'], '保留值');
    expect(data['authState'], 'signedOut');
    expect(data['authenticated'], '');
    expect(data['authPhoneMasked'], '');

    final cancelFuture = page().onSeededAction!('sync', seed);
    await _pumpUntil(
      tester,
      () => find.text('确认写回同步结果？').evaluate().isNotEmpty,
    );
    await tester.tap(find.text('取消'));
    await _pumpUntil(
      tester,
      () => page().data['syncResultStatus'] == 'cancelled',
    );
    await cancelFuture;
    data = page().data;
    expect(jsonEncode(data), isNot(contains('13800000000')));
    expect(jsonEncode(data), isNot(contains('123456')));
    expect(data['className'], '保留值');
    expect(data['authState'], 'signedOut');
    expect(state.repository!.document.courses, isEmpty);

    final failFuture = page().onSeededAction!('failSeed', seed);
    await _pumpUntil(tester, () => page().data['syncBusy'] == false);
    await failFuture;
    data = page().data;
    expect(jsonEncode(data), isNot(contains('13800000000')));
    expect(jsonEncode(data), isNot(contains('123456')));
    expect(data.containsKey('phone'), isFalse);
    expect(data.containsKey('otp'), isFalse);
  });

  test('会话只在内存保存脱敏标识，logout 与重启回到 signedOut', () async {
    final fields = state.activatePluginSession(
      'org.demo.syncpage',
      '13800000000',
    );
    expect(fields['authState'], 'signedIn');
    expect(fields['authPhoneMasked'], '138****0000');
    expect(fields['authenticated'], '1');
    expect(jsonEncode(fields), isNot(contains('13800000000')));
    final cleared = await state.logoutPluginSession('org.demo.syncpage');
    expect(cleared['authState'], 'signedOut');
    expect(cleared['authPhoneMasked'], '');
    expect(
      state.pluginSessionFields('org.demo.syncpage')['authState'],
      'signedOut',
    );

    state.activatePluginSession('org.demo.syncpage', '13800000000');
    state.dispose();
    final restarted = AppState();
    expect(
      restarted.pluginSessionFields('org.demo.syncpage')['authState'],
      'signedOut',
    );
    state = restarted;
  });
}

class _NoopTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) async =>
      const TransportResponse(status: 200, body: '{}');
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
