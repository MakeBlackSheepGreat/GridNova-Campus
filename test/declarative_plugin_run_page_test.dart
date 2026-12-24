import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/app_plugins.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_import.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_consent.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_manifest.dart';
import 'package:gridnova_campus/ui/declarative_plugin_run_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

class _PageTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) async =>
      TransportResponse(
        status: 200,
        body: jsonEncode({
          'list': [
            {
              'code': 'C1',
              'name': '高等数学',
              'weekday': '1',
              'slot': '1-2',
              'weeks': '1-4周(双)',
            },
          ],
        }),
      );
}

ExternalPlugin _plugin() {
  final manifest = {
    'schemaVersion': 1,
    'id': 'org.example.runnerui',
    'name': '运行页面合成插件',
    'description': 'Widget 测试用声明式数据源',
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
    'dependencies': [],
    'entry': {'flows': 'f.json', 'views': 'v.json'},
    'contributes': [
      {'slot': 'source.adapter', 'flow': 'sync', 'view': 'report'},
    ],
  };
  final flow = {
    'schemaVersion': 2,
    'flows': {
      'sync': {
        'id': 'sync',
        'steps': [
          {
            'id': 'ask',
            'op': 'prompt',
            'fields': [
              {
                'name': 'semesterId',
                'label': '学期 ID',
                'kind': 'text',
                'secret': false,
              },
            ],
          },
          {
            'id': 'get',
            'op': 'request',
            'method': 'GET',
            'url': 'https://school.example/data',
            'responseType': 'json',
            'saveAs': 'payload',
          },
          {
            'id': 'sem',
            'op': 'set',
            'value': [
              {
                'id': '{{semesterId}}',
                'name': '测试学期',
                'startDate': '2026-08-31',
                'totalWeeks': 20,
              },
            ],
            'saveAs': 'semesters',
          },
          {
            'id': 'courses',
            'op': 'map_records',
            'input': 'payload',
            'items': 'list',
            'saveAs': 'courses',
            'fields': {
              'id': {'path': 'code'},
              'semesterId': {'value': '{{semesterId}}'},
              'name': {'path': 'name'},
            },
          },
          {
            'id': 'sessions',
            'op': 'map_records',
            'input': 'payload',
            'items': 'list',
            'saveAs': 'sessions',
            'fields': {
              'courseId': {'path': 'code'},
              'semesterId': {'value': '{{semesterId}}'},
              'weekday': {'path': 'weekday', 'type': 'int'},
              'startSlot': {
                'path': 'slot',
                'regex': '^(\\d+)',
                'group': 1,
                'type': 'int',
              },
              'endSlot': {
                'path': 'slot',
                'regex': '-(\\d+)',
                'group': 1,
                'type': 'int',
              },
              'weeks': {'path': 'weeks', 'type': 'weeks'},
            },
          },
          {
            'id': 'e1',
            'op': 'emit',
            'input': 'semesters',
            'saveAs': 'semesters',
          },
          {'id': 'e2', 'op': 'emit', 'input': 'courses', 'saveAs': 'courses'},
          {'id': 'e3', 'op': 'emit', 'input': 'sessions', 'saveAs': 'sessions'},
        ],
      },
    },
  };
  final views = {
    'schemaVersion': 1,
    'pages': {
      'report': {
        'title': '同步预览',
        'root': {'type': 'text', 'value': 'ok'},
      },
    },
  };
  return ExternalPlugin.fromJson(
    manifestSource: jsonEncode(manifest),
    flowsSource: jsonEncode(flow),
    viewsSource: jsonEncode(views),
  );
}

class _FakeRunnerState extends AppState {
  _FakeRunnerState()
    : super(
        vault: Vault(
          directory: Directory('unused'),
          keyStore: InMemoryKeyStore(),
          crypto: CryptoService(),
        ),
      );
  bool committed = false;
  @override
  Future<DeclarativeWritebackResult> applyDeclarativeImport({
    required String sourceId,
    required Map<String, Object?> outputs,
    bool dryRun = true,
  }) async {
    if (dryRun) {
      return const DeclarativeWritebackResult(
        addedCourses: 1,
        addedSessions: 1,
        addedGrades: 0,
        addedExams: 0,
        addedPlanCourses: 1,
        addedPlanRequirements: 2,
        profileUpdated: true,
        updated: 0,
        dryRun: true,
        saved: false,
      );
    }
    committed = true;
    return const DeclarativeWritebackResult(
      addedCourses: 1,
      addedSessions: 1,
      addedGrades: 0,
      addedExams: 0,
      addedPlanCourses: 1,
      addedPlanRequirements: 2,
      profileUpdated: true,
      updated: 0,
      dryRun: false,
      saved: true,
    );
  }
}

void main() {
  late _FakeRunnerState state;
  setUp(() async {
    await appPlugins.detachStore();
    state = _FakeRunnerState();
  });
  tearDown(() async {
    state.dispose();
    await appPlugins.detachStore();
  });

  testWidgets('应用内运行页：用户主动开始同步后直接提交，不再二次确认写回', (tester) async {
    final plugin = _plugin();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: DeclarativePluginRunPage(
            pluginId: 'org.example.runnerui',
            pluginOverride: plugin,
            grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
            transportOverride: _PageTransport(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('运行页面合成插件'), findsOneWidget);
    expect(find.textContaining('network.request'), findsOneWidget);
    await tester.tap(find.text('开始同步'));
    // 运行中背景含持续进度动画；等待用户输入期间用有界 pump，不能 pumpAndSettle。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('填写插件所需信息'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '2026-2027-1');
    await tester.tap(find.text('继续'));
    await tester.pumpAndSettle();
    expect(find.textContaining('已写回：课程 +1，时段 +1'), findsOneWidget);
    expect(find.textContaining('培养方案课程 1'), findsOneWidget);
    expect(find.textContaining('学分要求 2'), findsOneWidget);
    expect(find.textContaining('学籍信息已更新'), findsOneWidget);
    expect(find.text('确认写回'), findsNothing);
    expect(state.committed, isTrue);
  });

  testWidgets('无运行授权时只显示非阻塞提示，不弹权限询问、不执行同步', (tester) async {
    final dir = Directory.systemTemp.createTempSync('run_unauthorized_');
    addTearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });
    final plugin = _plugin();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: DeclarativePluginRunPage(
            pluginId: 'org.example.runnerui',
            pluginOverride: plugin,
            transportOverride: _PageTransport(),
            consentStoreOverride: PluginConsentStore(dir),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('尚未获得本机运行授权'), findsOneWidget);
    expect(find.text('去插件管理启用'), findsOneWidget);
    await tester.tap(find.text('开始同步'));
    await tester.pump();
    expect(find.textContaining('允许运行「运行页面合成插件」'), findsNothing);
    expect(find.text('填写插件所需信息'), findsNothing);
    expect(state.committed, isFalse);
    expect(find.textContaining('尚未获得本机运行授权'), findsOneWidget);
  });
}
