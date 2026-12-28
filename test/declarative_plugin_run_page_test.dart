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
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/ui/declarative_plugin_run_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:gridnova_campus/ui/widgets/plugin_interaction_dialogs.dart';
import 'package:provider/provider.dart';

final _captchaPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAAXNSR0IArs4c6QAAAARnQU1B'
  'AACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAANSURBVBhXY4iqOPEfAAVkApqVM3uN'
  'AAAAAElFTkSuQmCC',
);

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

class _CaptchaPageTransport implements NetworkTransport {
  final calls = <String>[];

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    calls.add(request.url.toString());
    if (request.url.path == '/captcha') {
      return TransportResponse(status: 200, body: '', bodyBytes: _captchaPng);
    }
    return TransportResponse(status: 200, body: jsonEncode({'ok': true}));
  }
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

ExternalPlugin _captchaPlugin() {
  final manifest = {
    'schemaVersion': 1,
    'id': 'org.example.runnercaptcha',
    'name': '验证码运行页合成插件',
    'description': 'Widget 测试用验证码声明式数据源',
    'version': '0.1.0',
    'hostRange': '>=1.0.0 <2.0.0',
    'license': 'MIT',
    'permissions': [
      {
        'capability': 'network.request',
        'origins': ['https://school.example'],
      },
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
            'id': 'img',
            'op': 'request',
            'method': 'GET',
            'url': 'https://school.example/captcha',
            'responseType': 'base64',
            'saveAs': 'image',
          },
          {
            'id': 'askCaptcha',
            'op': 'captcha',
            'image': 'image',
            'hint': '请输入统一身份认证的图形验证码',
            'saveAs': 'captcha',
          },
          {
            'id': 'get',
            'op': 'request',
            'method': 'GET',
            'url': 'https://school.example/data?code={{captcha}}',
            'responseType': 'json',
            'saveAs': 'payload',
          },
          {
            'id': 'emitPayload',
            'op': 'emit',
            'input': 'payload',
            'saveAs': 'payload',
          },
        ],
      },
    },
  };
  final views = {
    'schemaVersion': 1,
    'pages': {
      'report': {
        'title': '验证码预览',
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

  testWidgets('验证码复用通用弹窗：320dp 可取消，取消后不继续执行流', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final plugin = _captchaPlugin();
    final transport = _CaptchaPageTransport();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: DeclarativePluginRunPage(
            pluginId: 'org.example.runnercaptcha',
            pluginOverride: plugin,
            grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
            transportOverride: transport,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('开始同步'));
    await tester.tap(find.text('开始同步'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
    expect(find.byType(PluginCaptchaDialog), findsOneWidget);
    expect(find.text('需要验证码'), findsOneWidget);
    expect(find.text('请输入验证码'), findsNothing);
    expect(find.text('请输入统一身份认证的图形验证码'), findsOneWidget);
    expect(find.byKey(const ValueKey('plugin-captcha-image')), findsOneWidget);
    expect(find.text('输入图中字符'), findsOneWidget);
    expect(find.text('确定'), findsOneWidget);
    expect(find.text('确认'), findsNothing);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(find.text('FLOW_CAPTCHA_CANCELLED：用户取消了验证码输入'), findsOneWidget);
    expect(transport.calls, ['https://school.example/captcha']);
    expect(state.committed, isFalse);
  });
}
