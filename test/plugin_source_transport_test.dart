import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_package.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_source.dart';

Matcher _sourceFails(String code) =>
    throwsA(isA<PluginSdkException>().having((e) => e.code, 'code', code));

void main() {
  late HttpServer server;
  late HttpPluginSourceTransport transport;

  Future<void> start(Future<void> Function(HttpRequest request) handler) async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      try {
        await handler(request);
      } catch (_) {
        // 超时或超限后客户端关闭连接的收尾异常。
      }
    });
    transport = HttpPluginSourceTransport(
      timeout: const Duration(seconds: 2),
      allowInsecureLoopback: true,
    );
  }

  Uri local(String path) => Uri.parse('http://127.0.0.1:${server.port}$path');
  tearDown(() async {
    transport.close();
    await server.close(force: true);
  });

  test('流式读取成功返回原始字节与最终 URI', () async {
    await start((request) async {
      request.response.statusCode = 200;
      request.response.add(utf8.encode('{"schemaVersion":1}'));
      await request.response.close();
    });
    final doc = await transport.get(local('/release.json'), maxBytes: 1024);
    expect(doc.text, '{"schemaVersion":1}');
    expect(doc.finalUri, local('/release.json'));
  });

  test('不跟随重定向；默认拒绝明文回环与带凭据/片段 URL', () async {
    var targetHits = 0;
    await start((request) async {
      if (request.uri.path == '/redirect') {
        request.response.statusCode = 302;
        request.response.headers.set('location', '/target');
      } else {
        targetHits++;
        request.response.write('secret-target');
      }
      await request.response.close();
    });
    await expectLater(
      transport.get(local('/redirect'), maxBytes: 1024),
      _sourceFails('SOURCE_HTTP_302'),
    );
    expect(targetHits, 0);
    final strict = HttpPluginSourceTransport();
    addTearDown(strict.close);
    await expectLater(
      strict.get(local('/release.json'), maxBytes: 1024),
      _sourceFails('SOURCE_TRANSPORT_UNSAFE'),
    );
    await expectLater(
      transport.get(
        Uri.parse('https://user:pass@raw.example/release.json'),
        maxBytes: 1024,
      ),
      _sourceFails('SOURCE_TRANSPORT_UNSAFE'),
    );
    await expectLater(
      transport.get(
        Uri.parse('https://raw.example/release.json#frag'),
        maxBytes: 1024,
      ),
      _sourceFails('SOURCE_TRANSPORT_UNSAFE'),
    );
  });

  test('超过响应上限立即失败；慢源超时返回固定网络错误', () async {
    await start((request) async {
      if (request.uri.path == '/large') {
        for (var i = 0; i < 8; i++) {
          request.response.add(List<int>.filled(128, 65));
          await request.response.flush();
        }
      } else {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      await request.response.close();
    });
    await expectLater(
      transport.get(local('/large'), maxBytes: 64),
      _sourceFails('SOURCE_RESPONSE_TOO_LARGE'),
    );
    final fast = HttpPluginSourceTransport(
      timeout: const Duration(milliseconds: 40),
      allowInsecureLoopback: true,
    );
    addTearDown(fast.close);
    await expectLater(
      fast.get(local('/slow'), maxBytes: 1024),
      _sourceFails('SOURCE_NETWORK_ERROR'),
    );
  });
}
