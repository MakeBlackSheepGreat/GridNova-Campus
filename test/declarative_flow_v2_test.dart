import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

class _V2Transport implements NetworkTransport {
  final List<TransportRequest> requests = [];
  @override
  Future<TransportResponse> send(TransportRequest request) async {
    requests.add(request);
    if (request.url.path == '/login') {
      expect(request.method, 'POST');
      expect(request.formBody, {'username': 'demo', 'password': 'p@ss'});
      expect(request.headers['Referer'], 'https://school.example/login');
      expect(request.headers['X-Trace'], 'demo');
      return const TransportResponse(
        status: 200,
        body:
            '<table id="ok"><thead><tr><th>结果</th></tr></thead><tbody><tr><td>成功</td></tr></tbody></table>',
        headers: {'content-type': 'text/html', 'etag': 'v1'},
      );
    }
    if (request.url.path == '/api/me') {
      expect(request.method, 'GET');
      expect(request.url.queryParameters['user'], 'demo');
      return const TransportResponse(
        status: 200,
        body: '{"user":"demo","count":2}',
      );
    }
    return const TransportResponse(status: 404, body: 'missing');
  }
}

Map<String, Object?> _manifest() => {
  'schemaVersion': 1,
  'id': 'org.example.flowv2',
  'name': 'Flow v2 合成插件',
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
  'entry': {'flows': 'flows.json', 'views': 'views.json'},
  'contributes': [
    {'slot': 'ui.page', 'flow': 'login', 'view': 'home'},
  ],
};

Map<String, Object?> _views() => {
  'schemaVersion': 1,
  'pages': {
    'home': {
      'title': '结果',
      'root': {'type': 'text', 'value': 'ok'},
    },
  },
};

void main() {
  test('flow v2 表单登录模板、请求头、URL 变量与 JSON 响应均可经宿主 broker 执行', () async {
    final flowDoc = {
      'schemaVersion': 2,
      'flows': {
        'login': {
          'id': 'login',
          'steps': [
            {
              'id': 'ask',
              'op': 'prompt',
              'fields': [
                {
                  'name': 'username',
                  'label': '账号',
                  'kind': 'text',
                  'secret': false,
                },
                {
                  'name': 'password',
                  'label': '密码',
                  'kind': 'text',
                  'secret': true,
                },
              ],
            },
            {
              'id': 'doLogin',
              'op': 'request',
              'method': 'POST',
              'url': 'https://school.example/login',
              'headers': {
                'Referer': 'https://school.example/login',
                'X-Trace': '{{username}}',
              },
              'form': {'username': '{{username}}', 'password': '{{password}}'},
              'responseType': 'text',
              'saveAs': 'loginPage',
              'saveStatusAs': 'loginStatus',
              'saveHeadersAs': 'loginHeaders',
              'saveUrlAs': 'loginUrl',
            },
            {
              'id': 'me',
              'op': 'request',
              'method': 'GET',
              'url': 'https://school.example/api/me?user={{username}}',
              'responseType': 'json',
              'saveAs': 'profile',
            },
            {
              'id': 'rows',
              'op': 'parse_table',
              'input': 'loginPage',
              'tableSelector': '#ok',
              'columns': {'result': '结果'},
              'saveAs': 'result',
            },
          ],
        },
      },
    };
    final plugin = ExternalPlugin.fromJson(
      manifestSource: jsonEncode(_manifest()),
      flowsSource: jsonEncode(flowDoc),
      viewsSource: jsonEncode(_views()),
    );
    final transport = _V2Transport();
    final broker = HostBroker(
      transport: transport,
      grants: {
        plugin.manifest.id: PluginGrant.allRequestedForFixture(plugin.manifest),
      },
    );
    final result = await plugin.runContribution(
      slot: 'ui.page',
      broker: broker,
      prompts: (fields) async => {'username': 'demo', 'password': 'p@ss'},
    );
    expect(result.data['result'], [
      {'result': '成功'},
    ]);
    expect(transport.requests, hasLength(2));
    expect(
      transport.requests.every(
        (r) => r.sessionKey == 'org.example.flowv2#session',
      ),
      isTrue,
    );
    final trace = broker.trace.toString();
    expect(trace, isNot(contains('p@ss')));
    expect(trace, isNot(contains('成功')));
  });

  test('flow v2 拒绝非法模板、请求头与冲突请求体', () {
    DeclarativeFlow parse(Object? step) => DeclarativeFlow.fromDocument({
      'schemaVersion': 2,
      'flows': {
        'f': {
          'id': 'f',
          'steps': [step],
        },
      },
    }, 'f');
    expect(
      () => parse({
        'id': 'r',
        'op': 'request',
        'method': 'POST',
        'url': 'https://school.example/x',
        'json': {'a': 1},
        'form': {'a': '1'},
        'responseType': 'json',
        'saveAs': 'r',
      }),
      throwsA(isA<PluginFailure>()),
    );
    expect(
      () => parse({
        'id': 'r',
        'op': 'request',
        'method': 'GET',
        'url': 'https://school.example/{{bad',
        'responseType': 'text',
        'saveAs': 'r',
      }),
      throwsA(isA<PluginFailure>()),
    );
    expect(
      () => parse({
        'id': 'r',
        'op': 'request',
        'method': 'POST',
        'url': 'https://school.example/x',
        'form': {'a': '{{bad'},
        'responseType': 'text',
        'saveAs': 'r',
      }),
      throwsA(isA<PluginFailure>()),
    );
    expect(
      () => parse({
        'id': 'r',
        'op': 'request',
        'method': 'POST',
        'url': 'https://school.example/x',
        'form': {'a': '1'},
        'headers': {'bad header': 'x'},
        'responseType': 'text',
        'saveAs': 'r',
      }),
      throwsA(isA<PluginFailure>()),
    );
  });
}
