import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

class _RecordingTransport implements NetworkTransport {
  final List<TransportRequest> requests = [];

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    requests.add(request);
    return TransportResponse(
      status: 200,
      body: 'ok',
      finalUri: request.url,
      headers: const {'content-type': 'text/html'},
    );
  }
}

ExternalPlugin _plugin(Map<String, Object?> extra) => ExternalPlugin.fromJson(
  manifestSource: jsonEncode({
    'schemaVersion': 1,
    'id': 'org.example.redirect',
    'name': 'Redirect',
    'version': '0.1.0',
    'hostRange': '>=1.0.0 <2.0.0',
    'license': 'MIT',
    'permissions': [
      {
        'capability': 'network.request',
        'origins': ['https://portal.example'],
      },
    ],
    'dependencies': <Object?>[],
    'entry': {'flows': 'flows.json', 'views': 'views.json'},
    'contributes': [
      {'slot': 'ui.page', 'flow': 'main', 'view': 'home'},
    ],
  }),
  flowsSource: jsonEncode({
    'schemaVersion': 2,
    'flows': {
      'main': {
        'id': 'main',
        'steps': [
          {
            'id': 'post',
            'op': 'request',
            'method': 'POST',
            'url': 'https://portal.example/login',
            'form': {'a': '1'},
            'responseType': 'html',
            'saveAs': 'page',
            ...extra,
          },
          {'id': 'emit', 'op': 'emit', 'input': 'page', 'saveAs': 'page'},
        ],
      },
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

Future<({Map<String, Object?> out, _RecordingTransport transport})> _run(
  Map<String, Object?> extra,
) async {
  final plugin = _plugin(extra);
  final transport = _RecordingTransport();
  final out = await plugin.runFlow(
    'main',
    broker: HostBroker(
      transport: transport,
      grants: {
        plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
      },
    ),
    prompts: (_) async => const {},
  );
  return (out: out, transport: transport);
}

void main() {
  test('flow request 默认把 browser 重定向策略传给宿主传输', () async {
    final result = await _run(const {});
    expect(result.out['page'], 'ok');
    expect(result.transport.requests.single.redirectMethodPolicy, 'browser');
  });

  test('flow request 声明 strict 时透传 strict 策略', () async {
    final result = await _run(const {'redirectMethodPolicy': 'strict'});
    expect(result.out['page'], 'ok');
    expect(result.transport.requests.single.redirectMethodPolicy, 'strict');
  });

  test('非法 redirectMethodPolicy 在解析期拒绝', () {
    expect(
      () => _plugin(const {'redirectMethodPolicy': 'browser2'}),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'FLOW_INVALID',
        ),
      ),
    );
  });
}
