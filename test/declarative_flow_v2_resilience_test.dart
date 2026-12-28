import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) =>
      throw StateError('unused');
}

class _VerifySessionBridge implements HostSessionBridge {
  int activateCalls = 0;
  int verifyCalls = 0;
  int logoutCalls = 0;

  Map<String, Object?> _fields() => {
    'authState': 'signedIn',
    'authPhoneMasked': '138****8000',
    'authLastAtText': '刚刚',
    'authLastAtIso': '2026-12-24T10:00:00.000',
    'needsReauth': false,
    'authenticated': '1',
  };

  @override
  Map<String, Object?> fieldsFor(String pluginId) => _fields();

  @override
  Future<Map<String, Object?>> activate(
    String pluginId,
    String identifier,
  ) async {
    activateCalls++;
    return _fields();
  }

  @override
  Future<Map<String, Object?>> verify(String pluginId) async {
    verifyCalls++;
    return _fields();
  }

  @override
  Future<Map<String, Object?>> logout(String pluginId) async {
    logoutCalls++;
    return {
      'authState': 'signedOut',
      'authPhoneMasked': '',
      'authLastAtText': '',
      'authLastAtIso': '',
      'needsReauth': false,
      'authenticated': '',
    };
  }
}

Future<Map<String, Object?>> _run(
  List<Map<String, Object?>> steps, {
  Map<String, Object?> initialVars = const {},
  List<Map<String, Object?>> permissions = const [],
  HostSessionBridge? session,
}) async {
  final plugin = ExternalPlugin.fromJson(
    manifestSource: jsonEncode({
      'schemaVersion': 1,
      'id': 'org.example.resilience',
      'name': 'Resilience',
      'version': '0.1.0',
      'hostRange': '>=1.0.0 <2.0.0',
      'license': 'MIT',
      'permissions': permissions,
      'dependencies': <Object?>[],
      'entry': {'flows': 'flows.json', 'views': 'views.json'},
      'contributes': [
        {'slot': 'ui.page', 'flow': 'main', 'view': 'home'},
      ],
    }),
    flowsSource: jsonEncode({
      'schemaVersion': 2,
      'flows': {
        'main': {'id': 'main', 'steps': steps},
      },
    }),
    viewsSource: jsonEncode({
      'schemaVersion': 1,
      'pages': {
        'home': {
          'title': '结果',
          'root': {'type': 'text', 'value': 'ok'},
        },
      },
    }),
  );
  return plugin.runFlow(
    'main',
    broker: HostBroker(
      transport: _NoTransport(),
      session: session,
      grants: {
        plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
      },
    ),
    prompts: (_) async => const {},
    initialVars: initialVars,
  );
}

void main() {
  test('map_records 对 canonical 重排后的 fields 求值顺序无关', () async {
    final out = await _run(
      [
        {'id': 'parse', 'op': 'parse_json', 'input': 'raw', 'saveAs': 'api'},
        {
          'id': 'rows',
          'op': 'map_records',
          'input': 'api',
          'items': 'items',
          'saveAs': 'rows',
          'fields': {
            'semesterId': {
              'value': '{{yearStart}}-{{yearEnd}}-{{termIndex}}',
              'type': 'string',
            },
            'termIndex': {
              'path': 'xqm',
              'type': 'string',
              'map': {'3': '1', '12': '2'},
              'default': '1',
            },
            'yearEnd': {
              'path': 'xnm',
              'type': 'int',
              'offset': 1,
              'default': 0,
            },
            'yearStart': {'path': 'xnm', 'type': 'int', 'default': 0},
          },
        },
        {'id': 'emit', 'op': 'emit', 'input': 'rows', 'saveAs': 'rows'},
      ],
      initialVars: {
        'raw': jsonEncode({
          'items': [
            {'xnm': '2026', 'xqm': '3'},
          ],
        }),
      },
    );
    expect(out['rows'], [
      {
        'semesterId': '2026-2027-1',
        'termIndex': '1',
        'yearEnd': 2027,
        'yearStart': 2026,
      },
    ]);
  });

  test('map_records 的 value 字段支持乱序依赖并在循环时安全失败', () async {
    final out = await _run(
      [
        {'id': 'parse', 'op': 'parse_json', 'input': 'raw', 'saveAs': 'api'},
        {
          'id': 'rows',
          'op': 'map_records',
          'input': 'api',
          'saveAs': 'rows',
          'fields': {
            'base': {'path': 'base', 'type': 'string'},
            'tail': {'path': 'tail', 'type': 'string'},
            'full': {'value': '{{prefix}}-{{suffix}}', 'type': 'string'},
            'suffix': {'value': '{{tail}}', 'type': 'string'},
            'prefix': {'value': '{{base}}', 'type': 'string'},
          },
        },
        {'id': 'emit', 'op': 'emit', 'input': 'rows', 'saveAs': 'rows'},
      ],
      initialVars: {
        'raw': jsonEncode([
          {'base': 'A', 'tail': 'B'},
        ]),
      },
    );
    expect(out['rows'], [
      {'base': 'A', 'tail': 'B', 'full': 'A-B', 'suffix': 'B', 'prefix': 'A'},
    ]);

    await expectLater(
      _run(
        [
          {'id': 'parse', 'op': 'parse_json', 'input': 'raw', 'saveAs': 'api'},
          {
            'id': 'rows',
            'op': 'map_records',
            'input': 'api',
            'saveAs': 'rows',
            'fields': {
              'first': {'value': '{{second}}', 'type': 'string'},
              'second': {'value': '{{first}}', 'type': 'string'},
            },
          },
        ],
        initialVars: {
          'raw': jsonEncode([
            {'x': 1},
          ]),
        },
      ),
      throwsA(
        isA<PluginFailure>().having(
          (error) => error.code,
          'code',
          'FLOW_VARIABLE_MISSING',
        ),
      ),
    );
  });

  test('可选模板与 default_var 对缺失、null、空白值提供稳定兜底', () async {
    final out = await _run(
      [
        {
          'id': 'optionalTemplate',
          'op': 'set',
          'value': {'name': '{{missingName?}}', 'week': '{{missingWeeks?}}'},
          'saveAs': 'metadata',
        },
        {
          'id': 'missingDefault',
          'op': 'default_var',
          'input': 'missingName',
          'default': '默认名称',
          'saveAs': 'safeName',
        },
        {
          'id': 'blankDefault',
          'op': 'default_var',
          'input': 'blank',
          'default': '',
          'saveAs': 'safeBlank',
        },
        {
          'id': 'present',
          'op': 'default_var',
          'input': 'present',
          'default': 'fallback',
          'saveAs': 'safePresent',
        },
        {'id': 'emitMeta', 'op': 'emit', 'input': 'metadata', 'saveAs': 'meta'},
        {'id': 'emitName', 'op': 'emit', 'input': 'safeName', 'saveAs': 'name'},
        {
          'id': 'emitBlank',
          'op': 'emit',
          'input': 'safeBlank',
          'saveAs': 'blank',
        },
        {
          'id': 'emitPresent',
          'op': 'emit',
          'input': 'safePresent',
          'saveAs': 'present',
        },
      ],
      initialVars: {'blank': '   ', 'present': '保留值'},
    );
    expect(out, {
      'meta': {'name': '', 'week': ''},
      'name': '默认名称',
      'blank': '',
      'present': '保留值',
    });

    await expectLater(
      _run([
        {
          'id': 'requiredTemplate',
          'op': 'set',
          'value': '{{requiredValue}}',
          'saveAs': 'value',
        },
      ]),
      throwsA(
        isA<PluginFailure>()
            .having((error) => error.code, 'code', 'FLOW_VARIABLE_MISSING')
            .having(
              (error) => error.message,
              'message',
              contains('requiredValue'),
            ),
      ),
    );
  });

  test('map_records 容错缺失 items、非对象行与 null 正则默认值', () async {
    final out = await _run(
      [
        {'id': 'parse', 'op': 'parse_json', 'input': 'raw', 'saveAs': 'api'},
        {
          'id': 'missingItems',
          'op': 'map_records',
          'input': 'api',
          'items': 'data.missing',
          'itemsMissingAsEmpty': true,
          'saveAs': 'missingRows',
          'fields': {
            'x': {'path': 'x', 'type': 'auto'},
          },
        },
        {
          'id': 'mixedRows',
          'op': 'map_records',
          'input': 'api',
          'items': 'rows',
          'skipNonMapItems': true,
          'saveAs': 'mixed',
          'fields': {
            'x': {
              'path': 'x',
              'type': 'int',
              'regex': r'^\d+$',
              'default': null,
            },
          },
        },
        {
          'id': 'missingInput',
          'op': 'map_records',
          'input': 'absent',
          'itemsMissingAsEmpty': true,
          'saveAs': 'empty',
          'fields': {
            'x': {'path': 'x', 'type': 'auto'},
          },
        },
        {
          'id': 'emitMissing',
          'op': 'emit',
          'input': 'missingRows',
          'saveAs': 'missingRows',
        },
        {'id': 'emitMixed', 'op': 'emit', 'input': 'mixed', 'saveAs': 'mixed'},
        {'id': 'emitEmpty', 'op': 'emit', 'input': 'empty', 'saveAs': 'empty'},
      ],
      initialVars: {
        'raw': jsonEncode({
          'rows': [
            {'x': 'bad'},
            'not-a-map',
            {'y': 1},
            {'x': 12},
          ],
        }),
      },
    );
    expect(out['missingRows'], isEmpty);
    expect(out['empty'], isEmpty);
    expect(out['mixed'], [
      {'x': null},
      {'x': null},
      {'x': 12},
    ]);
  });

  test('parse_json 区分有效 JSON 与格式错误', () async {
    final out = await _run(
      [
        {
          'id': 'parse',
          'op': 'parse_json',
          'input': 'text',
          'saveAs': 'parsed',
        },
        {'id': 'emit', 'op': 'emit', 'input': 'parsed', 'saveAs': 'data'},
      ],
      initialVars: {'text': '{"ok":true,"items":[1,2]}'},
    );
    expect(out['data'], {
      'ok': true,
      'items': [1, 2],
    });

    await expectLater(
      _run(
        [
          {
            'id': 'parse',
            'op': 'parse_json',
            'input': 'text',
            'saveAs': 'parsed',
          },
        ],
        initialVars: {'text': '<html>not json</html>'},
      ),
      throwsA(
        isA<PluginFailure>().having(
          (error) => error.code,
          'code',
          'FLOW_JSON_INVALID',
        ),
      ),
    );
  });

  test('session_activate.verifyExisting 复核待验证会话且无需输入变量', () async {
    final session = _VerifySessionBridge();
    final out = await _run(
      [
        {
          'id': 'verify',
          'op': 'session_activate',
          'verifyExisting': true,
          'saveAs': 'masked',
        },
        {
          'id': 'emitMasked',
          'op': 'emit',
          'input': 'masked',
          'saveAs': 'masked',
        },
        {
          'id': 'emitAuth',
          'op': 'emit',
          'input': 'authState',
          'saveAs': 'auth',
        },
      ],
      permissions: [
        {
          'capability': 'network.request',
          'origins': ['https://school.example'],
        },
      ],
      session: session,
    );
    expect(out['masked'], '138****8000');
    expect(out['auth'], 'signedIn');
    expect(session.verifyCalls, 1);
    expect(session.activateCalls, 0);

    await expectLater(
      _run([
        {'id': 'activate', 'op': 'session_activate'},
      ]),
      throwsA(
        isA<PluginFailure>().having(
          (error) => error.code,
          'code',
          'FLOW_INVALID',
        ),
      ),
    );
  });
}
