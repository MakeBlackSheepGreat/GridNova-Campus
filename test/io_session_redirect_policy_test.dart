import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/io_session_network_transport.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

class _SeenRequest {
  _SeenRequest(this.method, this.path, this.headers, this.body);
  final String method;
  final String path;
  final Map<String, String> headers;
  final String body;
}

void main() {
  late HttpServer primary;
  late HttpServer secondary;
  late IoSessionNetworkTransport transport;
  late String baseUrl;
  final seen = <_SeenRequest>[];
  var loopHits = 0;

  Future<void> handlePrimary(HttpRequest request) async {
    final body = await utf8.decoder.bind(request).join();
    seen.add(
      _SeenRequest(request.method, request.uri.path, {
        for (final name in [
          'accept',
          'authorization',
          'cookie',
          'content-type',
        ])
          name: request.headers.value(name) ?? '',
      }, body),
    );
    final response = request.response;
    switch (request.uri.path) {
      case '/echo':
        response.write('echo-ok');
      case '/r303':
        response.statusCode = 303;
        response.headers.set('location', '/target303');
      case '/target303':
        response.write('after-303');
      case '/r307':
        response.statusCode = 307;
        response.headers.set('location', '/target307');
      case '/target307':
        response.write('after-307');
      case '/r302':
        response.statusCode = 302;
        response.headers.set('location', '/target302');
      case '/target302':
        response.write('after-302');
      case '/loop':
        loopHits++;
        response.statusCode = 302;
        response.headers.set('location', '/loop');
      case '/same':
        response.statusCode = 302;
        response.headers.set('location', '/echo-same');
      case '/echo-same':
        response.write('same-ok');
      case '/cross':
        response.statusCode = 302;
        response.headers.set(
          'location',
          'http://127.0.0.1:${secondary.port}/cross-target',
        );
      case '/setcookie':
        response.statusCode = 302;
        response.headers.set('location', '/need-cookie');
        response.headers.add('set-cookie', 'sid=hop1; Path=/; HttpOnly');
      case '/need-cookie':
        if ((request.headers.value('cookie') ?? '').contains('sid=hop1')) {
          response.write('cookie-ok');
        } else {
          response.statusCode = 403;
          response.write('cookie-missing');
        }
      default:
        response.statusCode = 404;
    }
    await response.close();
  }

  setUp(() async {
    seen.clear();
    loopHits = 0;
    primary = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    primary.listen(handlePrimary);
    secondary = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    secondary.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      seen.add(
        _SeenRequest(request.method, '/cross-target', {
          'authorization': request.headers.value('authorization') ?? '',
        }, body),
      );
      request.response.write('cross-ok');
      await request.response.close();
    });
    transport = IoSessionNetworkTransport(
      allowInsecureLoopback: true,
      timeout: const Duration(seconds: 4),
    );
    baseUrl = 'http://127.0.0.1:${primary.port}/';
  });

  tearDown(() async {
    transport.close();
    await primary.close(force: true);
    await secondary.close(force: true);
  });

  test('默认 8 跳上限与默认 Accept 头与 v5.1.1 一致', () async {
    expect(kHostHttpMaxRedirects, 8);
    expect(transport.maxRedirects, 8);
    final response = await transport.send(
      TransportRequest(
        method: 'GET',
        url: Uri.parse('${baseUrl}echo'),
        jsonBody: null,
        sessionKey: 'pluginA#session',
      ),
    );
    expect(response.status, 200);
    expect(seen.single.headers['accept'], kHostHttpDefaultAccept);
  });

  test('303 改 GET 并清空表单体，Accept 头逐跳保留', () async {
    final response = await transport.send(
      TransportRequest(
        method: 'POST',
        url: Uri.parse('${baseUrl}r303'),
        jsonBody: null,
        formBody: {'a': '1'},
        sessionKey: 'pluginA#session',
      ),
    );
    expect(response.body, 'after-303');
    final target = seen.last;
    expect(target.path, '/target303');
    expect(target.method, 'GET');
    expect(target.body, isEmpty);
    expect(target.headers['accept'], kHostHttpDefaultAccept);
  });

  test('307 保留方法与表单体', () async {
    final response = await transport.send(
      TransportRequest(
        method: 'POST',
        url: Uri.parse('${baseUrl}r307'),
        jsonBody: null,
        formBody: {'a': '1'},
        sessionKey: 'pluginA#session',
      ),
    );
    expect(response.body, 'after-307');
    final target = seen.last;
    expect(target.path, '/target307');
    expect(target.method, 'POST');
    expect(target.body, contains('a=1'));
  });

  test('strict 策略 301/302 保留方法与请求体，browser 与默认策略改 GET', () async {
    await transport.send(
      TransportRequest(
        method: 'POST',
        url: Uri.parse('${baseUrl}r302'),
        jsonBody: null,
        formBody: {'a': '1'},
        sessionKey: 'pluginA#session',
        redirectMethodPolicy: 'strict',
      ),
    );
    expect(seen.last.path, '/target302');
    expect(seen.last.method, 'POST');
    expect(seen.last.body, contains('a=1'));

    seen.clear();
    await transport.send(
      TransportRequest(
        method: 'POST',
        url: Uri.parse('${baseUrl}r302'),
        jsonBody: null,
        formBody: {'a': '1'},
        sessionKey: 'pluginA#session',
        redirectMethodPolicy: 'browser',
      ),
    );
    expect(seen.last.method, 'GET');
    expect(seen.last.body, isEmpty);

    seen.clear();
    await transport.send(
      TransportRequest(
        method: 'POST',
        url: Uri.parse('${baseUrl}r302'),
        jsonBody: null,
        formBody: {'a': '1'},
        sessionKey: 'pluginA#session',
      ),
    );
    expect(seen.last.method, 'GET');
  });

  test('超过 8 跳以稳定错误码失败', () async {
    await expectLater(
      transport.send(
        TransportRequest(
          method: 'GET',
          url: Uri.parse('${baseUrl}loop'),
          jsonBody: null,
          sessionKey: 'pluginA#session',
        ),
      ),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'SESSION_TRANSPORT_REDIRECT',
        ),
      ),
    );
    expect(loopHits, 9);
  });

  test('同源重定向保留 Authorization，跨源重定向清除', () async {
    await transport.send(
      TransportRequest(
        method: 'GET',
        url: Uri.parse('${baseUrl}same'),
        jsonBody: null,
        sessionKey: 'pluginA#session',
        headers: {'Authorization': 'Bearer same-origin'},
      ),
    );
    final same = seen.firstWhere((request) => request.path == '/echo-same');
    expect(same.headers['authorization'], 'Bearer same-origin');

    await transport.send(
      TransportRequest(
        method: 'GET',
        url: Uri.parse('${baseUrl}cross'),
        jsonBody: null,
        sessionKey: 'pluginA#session',
        headers: {'Authorization': 'Bearer cross-origin'},
      ),
    );
    final cross = seen.firstWhere((request) => request.path == '/cross-target');
    expect(cross.headers['authorization'], isEmpty);
  });

  test('每跳吸收 Set-Cookie 并在后续请求带上', () async {
    final response = await transport.send(
      TransportRequest(
        method: 'GET',
        url: Uri.parse('${baseUrl}setcookie'),
        jsonBody: null,
        sessionKey: 'pluginA#session',
      ),
    );
    expect(response.status, 200);
    expect(response.body, 'cookie-ok');
  });

  test('重定向每跳复核 grant：未批准落点不发请求，批准后才继续', () async {
    final primaryOrigin = 'http://127.0.0.1:${primary.port}';
    final secondaryOrigin = 'http://127.0.0.1:${secondary.port}';
    await expectLater(
      transport.send(
        TransportRequest(
          method: 'GET',
          url: Uri.parse('${baseUrl}cross'),
          jsonBody: null,
          sessionKey: 'pluginA#session',
          approvedOrigins: {primaryOrigin},
        ),
      ),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'PERMISSION_ORIGIN_DENIED',
        ),
      ),
    );
    expect(seen.where((request) => request.path == '/cross-target'), isEmpty);

    final response = await transport.send(
      TransportRequest(
        method: 'GET',
        url: Uri.parse('${baseUrl}cross'),
        jsonBody: null,
        sessionKey: 'pluginA#session',
        approvedOrigins: {primaryOrigin, secondaryOrigin},
      ),
    );
    expect(response.body, 'cross-ok');
    expect(
      seen.where((request) => request.path == '/cross-target'),
      hasLength(1),
    );
  });
}
