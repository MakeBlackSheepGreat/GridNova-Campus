import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/app_plugins.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_import.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_runner.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_manifest.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

class _RunnerTransport implements NetworkTransport {
  final List<String> calls = [];
  @override
  Future<TransportResponse> send(TransportRequest request) async {
    calls.add('${request.method} ${request.url.path}?${request.url.query}');
    if (request.url.path == '/captcha') {
      return TransportResponse(
        status: 200,
        body: '',
        bodyBytes: Uint8List.fromList([1, 2, 3, 4]),
      );
    }
    if (request.url.path == '/data') {
      expect(request.url.queryParameters['code'], 'Ab12');
      return TransportResponse(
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
    return const TransportResponse(status: 404, body: 'missing');
  }
}

ExternalPlugin _plugin() {
  final manifest = {
    'schemaVersion': 1,
    'id': 'org.example.runner',
    'name': 'Runner 合成插件',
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
              {
                'name': 'semesterName',
                'label': '学期名',
                'kind': 'text',
                'secret': false,
              },
              {
                'name': 'semesterStart',
                'label': '开学日',
                'kind': 'text',
                'secret': false,
              },
            ],
          },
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
            'hint': '验证码',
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
            'id': 'sem',
            'op': 'set',
            'value': [
              {
                'id': '{{semesterId}}',
                'name': '{{semesterName}}',
                'startDate': '{{semesterStart}}',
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

void main() {
  late Directory dir;
  late AppState state;
  setUp(() async {
    await appPlugins.detachStore();
    dir = await Directory.systemTemp.createTemp('declarative_runner_');
    state = AppState(
      vault: Vault(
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
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('run 只生成预览，显式确认后提交落库；拒绝确认、过期预览与未替换成功均被处理', () async {
    final plugin = _plugin();
    final transport = _RunnerTransport();
    FlowCaptchaChallenge? challenge;
    final runner = DeclarativePluginRunner(
      plugin: plugin,
      state: state,
      transport: transport,
      grant: PluginGrant.allRequestedForFixture(plugin.manifest),
      prompts: (fields) async {
        expect(fields.map((f) => f.name), [
          'semesterId',
          'semesterName',
          'semesterStart',
        ]);
        return {
          'semesterId': '2026-2027-1',
          'semesterName': '2026-2027 第一学期',
          'semesterStart': '2026-08-31',
        };
      },
      captcha: (c) async {
        challenge = c;
        return 'Ab12';
      },
    );
    final preview = await runner.run();
    expect(challenge?.imageBytes, [1, 2, 3, 4]);
    expect(preview.pageTitle, '同步预览');
    expect(preview.writeback.addedCourses, 1);
    expect(preview.writeback.addedSessions, 1);
    expect(preview.writeback.dryRun, isTrue);
    expect(transport.calls, hasLength(2));
    expect(
      state.repository!.document.courses.any((c) => c.id == 'C1'),
      isFalse,
    );
    expect(
      preview.outputs.keys,
      containsAll(['semesters', 'courses', 'sessions']),
    );
    expect(preview.outputs.keys, isNot(contains('captcha')));

    await expectLater(
      runner.commit(preview, confirmed: false),
      throwsA(
        isA<DeclarativeImportException>().having(
          (e) => e.code,
          'code',
          'WRITEBACK_CONFIRMATION_REQUIRED',
        ),
      ),
    );
    expect(
      state.repository!.document.courses.any((c) => c.id == 'C1'),
      isFalse,
    );

    final second = await runner.run();
    await expectLater(
      runner.commit(preview, confirmed: true),
      throwsA(
        isA<DeclarativeImportException>().having(
          (e) => e.code,
          'code',
          'WRITEBACK_PREVIEW_STALE',
        ),
      ),
    );
    final saved = await runner.commit(second, confirmed: true);
    expect(saved.saved, isTrue);
    expect(saved.addedCourses, 1);
    final doc = state.repository!.document;
    expect(doc.courses.single.id, 'C1');
    expect(doc.sessions.single.weeks, {2, 4});
    expect(doc.semesters.any((s) => s.id == '2026-2027-1'), isTrue);
    expect(runner.pending, isNull);
  });

  test('未获 data.write 授权时确认提交被拒绝且不写入数据', () async {
    final plugin = _plugin();
    final runner = DeclarativePluginRunner(
      plugin: plugin,
      state: state,
      transport: _RunnerTransport(),
      grant: PluginGrant.fromApproved(
        PluginCapability.networkRequest,
        ['https://school.example'],
      ),
      prompts: (fields) async => {
        'semesterId': '2026-2027-1',
        'semesterName': '2026-2027 第一学期',
        'semesterStart': '2026-08-31',
      },
      captcha: (_) async => 'Ab12',
    );
    final preview = await runner.run();
    await expectLater(
      runner.commit(preview, confirmed: true),
      throwsA(
        isA<DeclarativeImportException>().having(
          (error) => error.code,
          'code',
          'PERMISSION_DENIED',
        ),
      ),
    );
    expect(state.repository!.document.courses, isEmpty);
  });
}
