import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/io_session_network_transport.dart';

/// 安全响应头白名单的独立回归：只放行内容协商、缓存校验与站点识别所需的头。
///
/// `Server` 是校本插件识别站点产品（例如 ZFSOFT 教务）的最小信号，本次加入白名单；
/// 其余会话/凭据头仍必须被过滤，且诊断轨迹不得出现响应头内容。
void main() {
  late HttpServer server;
  late IoSessionNetworkTransport transport;
  final traces = <HostHttpResponseTrace>[];

  setUp(() async {
    traces.clear();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final response = request.response;
      if (request.uri.path == '/multi') {
        response.headers.add('server', 'zfsoft/5.1');
        response.headers.add('server', 'vulcan');
      } else {
        // 故意用混合大小写声明：宿主要归一成小写键。
        response.headers.set('SeRvEr', 'ZFSOFT/5.1 (Vulcan)');
        response.headers.set('ETag', '"v1"');
        response.headers.set('Last-Modified', 'Wed, 21 Oct 2015 07:28:00 GMT');
        response.headers.set('content-disposition', 'inline');
        response.headers.set('content-type', 'text/html; charset=utf-8');
        response.headers.add(
          'set-cookie',
          'sid=allowlist-secret; Path=/; HttpOnly',
        );
        response.headers.add('set-cookie', 'sid2=allowlist-secret-2; Path=/');
        response.headers.set('authorization', 'Bearer synthetic-allowlist');
        response.headers.set('www-authenticate', 'Basic realm="synthetic"');
        response.headers.set('x-powered-by', 'synthetic-stack/9');
        response.headers.set('x-trace-token', 'synthetic-trace-token-7f1');
      }
      response.write('body-allowlist');
      await response.close();
    });
    transport = IoSessionNetworkTransport(
      allowInsecureLoopback: true,
      timeout: const Duration(seconds: 4),
      onResponse: traces.add,
    );
  });

  tearDown(() async {
    transport.close();
    await server.close(force: true);
  });

  Future<TransportResponse> send(String path) => transport.send(
    TransportRequest(
      method: 'GET',
      url: Uri.parse('http://127.0.0.1:${server.port}$path'),
      jsonBody: null,
      sessionKey: 'org.demo.allowlist#session',
    ),
  );

  test('Server 头归一为小写键，未许可头（Set-Cookie/Authorization 等）仍被过滤', () async {
    final response = await send('/single');

    expect(response.status, 200);
    expect(response.body, 'body-allowlist');
    expect(response.headers, {
      'server': 'ZFSOFT/5.1 (Vulcan)',
      'etag': '"v1"',
      'last-modified': 'Wed, 21 Oct 2015 07:28:00 GMT',
      'content-disposition': 'inline',
      'content-type': 'text/html; charset=utf-8',
    });
    expect(response.headers.containsKey('Server'), isFalse);
    expect(response.headers.containsKey('SeRvEr'), isFalse);
    for (final blocked in const [
      'set-cookie',
      'authorization',
      'www-authenticate',
      'x-powered-by',
      'x-trace-token',
    ]) {
      expect(
        response.headers.containsKey(blocked),
        isFalse,
        reason: '$blocked 不得进入插件可见响应头',
      );
    }
    expect(
      response.headers.values.join('\n'),
      isNot(contains('allowlist-secret')),
    );
  });

  test('多值 Server 头按逗号合并为单一条目', () async {
    final response = await send('/multi');

    expect(response.status, 200);
    expect(response.headers['server'], 'zfsoft/5.1, vulcan');
    expect(response.headers.keys.where((k) => k == 'server'), hasLength(1));
  });

  test('诊断轨迹只留脱敏摘要，不含 Server 值', () async {
    await send('/single');

    expect(traces, hasLength(1));
    final trace = traces.single;
    expect(trace.status, 200);
    expect(trace.method, 'GET');
    expect(trace.toString(), isNot(contains('ZFSOFT')));
    expect(trace.toString(), isNot(contains('Vulcan')));
    expect(trace.toString(), isNot(contains('allowlist-secret')));
  });
}
