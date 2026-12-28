import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';

/// `request` 请求级容错的宿主侧验收：候选链（严格候选链 S-18）与
/// `onHttpError: continue`（同步内弹码 A-13）。
const String _pluginId = 'org.example.requestfallback';

ExternalPluginManifest _manifest() => ExternalPluginManifest.parse({
  'schemaVersion': 2,
  'id': _pluginId,
  'name': '请求容错夹具',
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
    {'slot': 'ui.page', 'flow': 'main', 'view': 'home'},
  ],
});

DeclarativeFlow _flow(List<Map<String, Object?>> steps) =>
    DeclarativeFlow.fromDocument({
      'schemaVersion': 2,
      'flows': {
        'main': {'id': 'main', 'steps': steps},
      },
    }, 'main');

class _QueueTransport implements NetworkTransport {
  _QueueTransport(this.responses);

  final List<TransportResponse> responses;
  final List<TransportRequest> requests = [];

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    requests.add(request);
    if (requests.length > responses.length) {
      throw StateError('夹具响应已用尽');
    }
    return responses[requests.length - 1];
  }
}

Future<FlowResult> _run(DeclarativeFlow flow, _QueueTransport transport) {
  final manifest = _manifest();
  return flow.run(
    broker: HostBroker(
      transport: transport,
      grants: {manifest.id: PluginGrant.allRequestedForFixture(manifest)},
    ),
    pluginId: manifest.id,
    prompts: (_) async => const {},
  );
}

Map<String, Object?> _emit(String input) => {
  'id': 'emit${input[0].toUpperCase()}${input.substring(1)}',
  'op': 'emit',
  'input': input,
  'saveAs': input,
};

void main() {
  group('候选链', () {
    test('按顺序尝试，命中第二个候选即停并记下命中下标', () async {
      final transport = _QueueTransport(const [
        TransportResponse(status: 500, body: 'busy'),
        TransportResponse(status: 200, body: 'ok'),
      ]);
      final result = await _run(
        _flow([
          {
            'id': 'plan',
            'op': 'request',
            'method': 'GET',
            'responseType': 'text',
            'saveAs': 'page',
            'saveStatusAs': 'status',
            'saveIndexAs': 'hit',
            'saveUrlAs': 'finalUrl',
            'candidates': [
              {'url': 'https://school.example/strict'},
              {'url': 'https://school.example/loose'},
              {'url': 'https://school.example/fallback'},
            ],
          },
          _emit('page'),
          _emit('status'),
          _emit('hit'),
          _emit('finalUrl'),
        ]),
        transport,
      );

      expect(transport.requests.length, 2);
      expect(transport.requests[0].url.path, '/strict');
      expect(transport.requests[1].url.path, '/loose');
      expect(result.outputs['page'], 'ok');
      expect(result.outputs['status'], 200);
      expect(result.outputs['hit'], 1);
      expect(result.outputs['finalUrl'], 'https://school.example/loose');
    });

    test('2xx 但响应体为空不算命中，继续尝试下一个候选', () async {
      final transport = _QueueTransport(const [
        TransportResponse(status: 200, body: '   '),
        TransportResponse(status: 200, body: 'real'),
      ]);
      final result = await _run(
        _flow([
          {
            'id': 'probe',
            'op': 'request',
            'method': 'GET',
            'responseType': 'text',
            'saveAs': 'page',
            'saveIndexAs': 'hit',
            'candidates': [
              {'url': 'https://school.example/empty'},
              {'url': 'https://school.example/real'},
            ],
          },
          _emit('page'),
          _emit('hit'),
        ]),
        transport,
      );
      expect(transport.requests.length, 2);
      expect(result.outputs['page'], 'real');
      expect(result.outputs['hit'], 1);
    });

    test('候选只覆盖声明的字段，其余沿用父级声明', () async {
      final transport = _QueueTransport(const [
        TransportResponse(status: 200, body: 'ok'),
      ]);
      await _run(
        _flow([
          {
            'id': 'headers',
            'op': 'request',
            'method': 'GET',
            'responseType': 'text',
            'saveAs': 'page',
            'headers': {'X-Base': 'base'},
            'candidates': [
              {
                'url': 'https://school.example/v2',
                'headers': {'X-Extra': 'extra'},
              },
            ],
          },
        ]),
        transport,
      );
      expect(transport.requests.single.headers['X-Base'], 'base');
      expect(transport.requests.single.headers['X-Extra'], 'extra');
    });

    test('全部未命中且缺省 onHttpError 时仍是 FLOW_HTTP_STATUS', () async {
      final transport = _QueueTransport(const [
        TransportResponse(status: 500, body: 'bad-1'),
        TransportResponse(status: 503, body: 'bad-2'),
      ]);
      await expectLater(
        _run(
          _flow([
            {
              'id': 'allBad',
              'op': 'request',
              'method': 'GET',
              'responseType': 'text',
              'saveAs': 'page',
              'candidates': [
                {'url': 'https://school.example/a'},
                {'url': 'https://school.example/b'},
              ],
            },
          ]),
          transport,
        ),
        throwsA(
          isA<PluginFailure>().having(
            (e) => e.code,
            'code',
            'FLOW_HTTP_STATUS',
          ),
        ),
      );
      expect(transport.requests.length, 2);
    });

    test('全部未命中且 onHttpError=continue 时不中断，写 -1 与末次状态', () async {
      final transport = _QueueTransport(const [
        TransportResponse(status: 500, body: 'bad-1'),
        TransportResponse(status: 404, body: 'bad-2'),
      ]);
      final result = await _run(
        _flow([
          {
            'id': 'tolerant',
            'op': 'request',
            'method': 'GET',
            'responseType': 'text',
            'saveAs': 'page',
            'saveBodyAs': 'rawBody',
            'saveStatusAs': 'status',
            'saveIndexAs': 'hit',
            'onHttpError': 'continue',
            'candidates': [
              {'url': 'https://school.example/a'},
              {'url': 'https://school.example/b'},
            ],
          },
          _emit('page'),
          _emit('rawBody'),
          _emit('status'),
          _emit('hit'),
        ]),
        transport,
      );
      expect(result.outputs['page'], 'bad-2');
      expect(result.outputs['rawBody'], 'bad-2');
      expect(result.outputs['status'], 404);
      expect(result.outputs['hit'], -1);
    });
  });

  group('onHttpError: continue（同步内弹码）', () {
    test('非 2xx 时保存响应体与状态且不中断本轮', () async {
      final transport = _QueueTransport(const [
        TransportResponse(status: 403, body: '<html>验证码</html>'),
      ]);
      final result = await _run(
        _flow([
          {
            'id': 'probePage',
            'op': 'request',
            'method': 'GET',
            'url': 'https://school.example/grades',
            'responseType': 'html',
            'saveAs': 'page',
            'saveBodyAs': 'rawBody',
            'saveStatusAs': 'status',
            'onHttpError': 'continue',
          },
          {
            'id': 'markCaptcha',
            'op': 'assert',
            'input': 'status',
            'equals': 403,
            'onFail': 'continue',
          },
          _emit('page'),
          _emit('status'),
          _emit('markCaptchaOk'),
        ]),
        transport,
      );
      expect(transport.requests.length, 1);
      expect(result.outputs['page'], '<html>验证码</html>');
      expect(result.outputs['status'], 403);
      expect(result.outputs['markCaptchaOk'], true);
    });

    test('JSON 响应类型遇到错误页时保存原文而不报解码错误', () async {
      final transport = _QueueTransport(const [
        TransportResponse(status: 500, body: '<html>login</html>'),
      ]);
      final result = await _run(
        _flow([
          {
            'id': 'jsonProbe',
            'op': 'request',
            'method': 'GET',
            'url': 'https://school.example/api',
            'responseType': 'json',
            'saveAs': 'payload',
            'saveBodyAs': 'rawBody',
            'saveStatusAs': 'status',
            'onHttpError': 'continue',
          },
          _emit('payload'),
          _emit('rawBody'),
        ]),
        transport,
      );
      expect(result.outputs['payload'], '<html>login</html>');
      expect(result.outputs['rawBody'], '<html>login</html>');
    });

    test('缺省 onHttpError 的 2xx 语义不受影响：非 2xx 仍中断', () async {
      final transport = _QueueTransport(const [
        TransportResponse(status: 500, body: 'boom'),
      ]);
      await expectLater(
        _run(
          _flow([
            {
              'id': 'strictOne',
              'op': 'request',
              'method': 'GET',
              'url': 'https://school.example/x',
              'responseType': 'text',
              'saveAs': 'page',
            },
          ]),
          transport,
        ),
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

  group('解析期校验', () {
    Map<String, Object?> request(Map<String, Object?> overrides) => {
      'id': 'r',
      'op': 'request',
      'method': 'GET',
      'responseType': 'text',
      'saveAs': 'page',
      ...overrides,
    };

    void expectInvalid(Map<String, Object?> step, String reason) {
      expect(
        () => _flow([step]),
        throwsA(
          isA<PluginFailure>().having((e) => e.code, 'code', 'FLOW_INVALID'),
        ),
        reason: reason,
      );
    }

    test('candidates 上限 8 项且不得为空数组', () {
      expectInvalid(
        request({
          'candidates': [
            for (var i = 0; i < 9; i++) {'url': 'https://school.example/v$i'},
          ],
        }),
        '9 个候选应拒绝',
      );
      expectInvalid(request({'candidates': const []}), '空候选数组应拒绝');
    });

    test('候选链不能再声明父级 url/urlVar', () {
      expectInvalid(
        request({
          'url': 'https://school.example/parent',
          'candidates': [
            {'url': 'https://school.example/a'},
          ],
        }),
        'candidates 与 url 同时给出应拒绝',
      );
    });

    test('候选必须自带唯一目标', () {
      expectInvalid(
        request({
          'candidates': [
            {
              'headers': {'X-A': '1'},
            },
          ],
        }),
        '候选缺少 url/urlVar 应拒绝',
      );
      expectInvalid(
        request({
          'candidates': [
            {'url': 'https://school.example/a', 'urlVar': 'targetUrl'},
          ],
        }),
        '候选同时给出 url 与 urlVar 应拒绝',
      );
    });

    test('候选的请求体沿用 GET/POST 规则', () {
      expectInvalid(
        request({
          'candidates': [
            {
              'url': 'https://school.example/a',
              'json': {'a': 1},
            },
          ],
        }),
        'GET 候选带 json 应拒绝',
      );
    });

    test('onHttpError 仅支持 fail/continue', () {
      expectInvalid(
        request({'url': 'https://school.example/a', 'onHttpError': 'skip'}),
        'onHttpError=skip 应拒绝',
      );
    });

    test('saveIndexAs 必须与 candidates 一起声明', () {
      expectInvalid(
        request({'url': 'https://school.example/a', 'saveIndexAs': 'hit'}),
        '无候选链却声明 saveIndexAs 应拒绝',
      );
    });

    test('候选的未知字段被拒绝', () {
      expectInvalid(
        request({
          'candidates': [
            {'url': 'https://school.example/a', 'timeout': 3},
          ],
        }),
        '候选含未知字段应拒绝',
      );
    });
  });
}
