import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/io_session_network_transport.dart';

const String _pluginId = 'org.example.requestlimits';
const int _mib = 1024 * 1024;

ExternalPluginManifest _manifest() => ExternalPluginManifest.parse({
  'schemaVersion': 2,
  'id': _pluginId,
  'name': '请求上限夹具',
  'version': '0.1.0',
  'hostRange': '>=1.0.0 <2.0.0',
  'license': 'MIT',
  'permissions': [
    {
      'capability': 'network.request',
      'origins': ['https://school.example'],
    },
  ],
  'dependencies': <Object?>[],
  'entry': {'flows': 'flows.json', 'views': 'views.json'},
  'contributes': [
    {'slot': 'ui.page', 'flow': 'fetch', 'view': 'home'},
  ],
});

DeclarativeFlow _flow(Map<String, Object?> step) =>
    DeclarativeFlow.fromDocument({
      'schemaVersion': 2,
      'flows': {
        'fetch': {
          'id': 'fetch',
          'steps': [step],
        },
      },
    }, 'fetch');

Map<String, Object?> _request({Object? maxBytes, Object? followRedirects}) => {
  'id': 'fetch',
  'op': 'request',
  'method': 'GET',
  'url': 'https://school.example/x',
  'responseType': 'text',
  'saveAs': 'page',
  'maxBytes': ?maxBytes,
  'followRedirects': ?followRedirects,
};

class _RecordingTransport implements NetworkTransport {
  _RecordingTransport(this.response);

  final TransportResponse response;
  final List<TransportRequest> requests = [];

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    requests.add(request);
    return response;
  }
}

Future<FlowResult> _run(
  _RecordingTransport transport,
  Map<String, Object?> step,
) {
  final manifest = _manifest();
  return _flow(step).run(
    broker: HostBroker(
      transport: transport,
      grants: {manifest.id: PluginGrant.allRequestedForFixture(manifest)},
    ),
    pluginId: manifest.id,
    prompts: (_) async => const {},
  );
}

void main() {
  group('request.maxBytes / followRedirects 解析期', () {
    test('缺省不改变既有语义：不设上限且跟随重定向', () async {
      final transport = _RecordingTransport(
        const TransportResponse(status: 200, body: 'ok'),
      );
      await _run(transport, _request());
      expect(transport.requests.single.maxBytes, isNull);
      expect(transport.requests.single.followRedirects, isTrue);
    });

    test('声明值原样透传到传输层请求', () async {
      final transport = _RecordingTransport(
        const TransportResponse(status: 200, body: 'pdf'),
      );
      await _run(
        transport,
        _request(maxBytes: 4 * _mib, followRedirects: false),
      );
      expect(transport.requests.single.maxBytes, 4 * _mib);
      expect(transport.requests.single.followRedirects, isFalse);
    });

    test('maxBytes 越界、非整数与非数字一律拒绝', () {
      for (final bad in <Object>[
        0,
        -1,
        24 * _mib + 1,
        1.5,
        1024.0,
        '1024',
        true,
      ]) {
        expect(
          () => _flow(_request(maxBytes: bad)),
          throwsA(
            isA<PluginFailure>().having((e) => e.code, 'code', 'FLOW_INVALID'),
          ),
          reason: 'maxBytes=$bad 应被拒绝',
        );
      }
      for (final good in <int>[1, 1024, 24 * _mib]) {
        expect(_flow(_request(maxBytes: good)), isNotNull);
      }
    });

    test('followRedirects 非布尔值被拒绝', () {
      for (final bad in <Object>['false', 0, 1, 'yes']) {
        expect(
          () => _flow(_request(followRedirects: bad)),
          throwsA(
            isA<PluginFailure>().having((e) => e.code, 'code', 'FLOW_INVALID'),
          ),
          reason: 'followRedirects=$bad 应被拒绝',
        );
      }
    });

    test('302 在 flow 侧按状态码失败，不会被当成正文', () async {
      final transport = _RecordingTransport(
        const TransportResponse(status: 302, body: '<html>SSO</html>'),
      );
      await expectLater(
        _run(transport, _request(followRedirects: false)),
        throwsA(
          isA<PluginFailure>().having(
            (e) => e.code,
            'code',
            'FLOW_HTTP_STATUS',
          ),
        ),
      );
    });
  });

  group('传输层按请求生效（本地夹具）', () {
    late HttpServer server;
    late IoSessionNetworkTransport transport;
    late String baseUrl;
    final padded = 'A' * 4096;
    var targetHits = 0;

    setUp(() async {
      targetHits = 0;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        final response = request.response;
        switch (request.uri.path) {
          case '/big':
            response.write(padded);
          case '/r302':
            response.statusCode = 302;
            response.headers.set('location', '/target');
          case '/target':
            targetHits++;
            response.write('after-redirect');
          default:
            response.statusCode = 404;
        }
        await response.close();
      });
      transport = IoSessionNetworkTransport(
        allowInsecureLoopback: true,
        timeout: const Duration(seconds: 4),
      );
      baseUrl = 'http://127.0.0.1:${server.port}/';
    });

    tearDown(() async {
      transport.close();
      await server.close(force: true);
    });

    Future<TransportResponse> send(String path, {int? maxBytes, bool? follow}) {
      return transport.send(
        TransportRequest(
          method: 'GET',
          url: Uri.parse('$baseUrl$path'),
          jsonBody: null,
          sessionKey: '$_pluginId#session',
          maxBytes: maxBytes,
          followRedirects: follow ?? true,
        ),
      );
    }

    test('maxBytes 越限报 SESSION_RESPONSE_TOO_LARGE', () async {
      await expectLater(
        send('big', maxBytes: 1024),
        throwsA(
          isA<PluginFailure>().having(
            (e) => e.code,
            'code',
            'SESSION_RESPONSE_TOO_LARGE',
          ),
        ),
      );
      // 放宽到 8 KiB 后同一响应通过：上限是按请求生效的，不是全局写死。
      final loose = await send('big', maxBytes: 8 * 1024);
      expect(loose.status, 200);
      expect(loose.body.length, 4096);
    });

    test('followRedirects=false 不跟随 302，目标路径零命中', () async {
      final response = await send('r302', follow: false);
      expect(response.status, 302);
      expect(response.finalUri?.path, '/r302');
      expect(targetHits, 0);

      final followed = await send('r302');
      expect(followed.status, 200);
      expect(followed.body, 'after-redirect');
      expect(followed.finalUri?.path, '/target');
      expect(targetHits, 1);
    });

    test('请求自带越界上限直接拒绝，不静默回落实例默认值', () async {
      await expectLater(
        send('big', maxBytes: 0),
        throwsA(
          isA<PluginFailure>().having(
            (e) => e.code,
            'code',
            'SESSION_RESPONSE_LIMIT_INVALID',
          ),
        ),
      );
    });
  });
}
