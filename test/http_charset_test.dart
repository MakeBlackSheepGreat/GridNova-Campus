import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/http_charset.dart';
import 'package:gridnova_campus/plugins/runtime/io_session_network_transport.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_manifest.dart';

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

void main() {
  group('字符集识别', () {
    test('Content-Type 支持带引号与大小写混合的 charset', () {
      expect(charsetFromContentType('text/html; charset=GBK'), 'gbk');
      expect(charsetFromContentType('text/html; charset="UTF-8"'), 'utf-8');
      expect(charsetFromContentType('application/json'), isNull);
      expect(charsetFromContentType(null), isNull);
    });

    test('meta 支持 charset= 与 http-equiv 两种声明', () {
      expect(
        charsetFromHtmlMeta(
          _bytes('<html><head><meta charset="gb2312"></head>'),
        ),
        'gb2312',
      );
      expect(
        charsetFromHtmlMeta(
          _bytes(
            '<meta http-equiv="Content-Type" '
            'content="text/html; charset=Big5">',
          ),
        ),
        'big5',
      );
      expect(charsetFromHtmlMeta(_bytes('<html><body>没有声明</body>')), isNull);
    });

    test('meta 只在响应前 4 KiB 内嗅探', () {
      final padded = '<!--${'x' * (kCharsetSniffBytes + 16)}-->';
      final html = '$padded<meta charset="gbk">';
      expect(charsetFromHtmlMeta(_bytes(html)), isNull);
    });
  });

  group('响应体解码', () {
    test('未声明时按 UTF-8 严格解码', () {
      final decoded = decodeHttpBody(_bytes('课程成绩 ok'));
      expect(decoded.text, '课程成绩 ok');
      expect(decoded.charset, 'utf-8');
      expect(decoded.lossy, isFalse);
    });

    test('非法 UTF-8 字节宽松解码并标记 lossy', () {
      final decoded = decodeHttpBody(
        Uint8List.fromList([0x41, 0xFF, 0x42]),
        contentType: 'text/html; charset=utf-8',
      );
      expect(decoded.lossy, isTrue);
      expect(decoded.text, contains('A'));
      expect(decoded.text, contains('\uFFFD'));
    });

    test('头部声明 GBK/Big5 时明确报 GBK_ENGINE_UNAVAILABLE', () {
      for (final contentType in [
        'text/html; charset=gbk',
        'text/html; charset=GB2312',
        'text/html; charset=big5',
        'text/html; charset=gb18030',
      ]) {
        expect(
          () => decodeHttpBody(
            _bytes('<html>成绩</html>'),
            contentType: contentType,
          ),
          throwsA(
            isA<PluginFailure>().having(
              (failure) => failure.code,
              'code',
              'GBK_ENGINE_UNAVAILABLE',
            ),
          ),
          reason: contentType,
        );
      }
    });

    test('头部缺省但 meta 声明 GBK 时同样明确失败', () {
      expect(
        () => decodeHttpBody(
          _bytes('<html><head><meta charset="gbk"></head><body>成绩</body>'),
        ),
        throwsA(
          isA<PluginFailure>().having(
            (failure) => failure.code,
            'code',
            'GBK_ENGINE_UNAVAILABLE',
          ),
        ),
      );
    });

    test('未知字符集按 UTF-8 尝试解码', () {
      final decoded = decodeHttpBody(
        _bytes('plain'),
        contentType: 'text/plain; charset=x-user-defined',
      );
      expect(decoded.text, 'plain');
      expect(decoded.charset, 'xuserdefined');
    });
  });

  group('传输层接线', () {
    late HttpServer server;
    late IoSessionNetworkTransport transport;

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        final response = request.response;
        if (request.uri.path == '/gbk-header') {
          response.headers.set('content-type', 'text/html; charset=gbk');
          response.add([0xD6, 0xD0, 0xCE, 0xC4]);
        } else if (request.uri.path == '/gbk-meta') {
          response.headers.set('content-type', 'text/html');
          response.add(utf8.encode('<meta charset="gbk"><p>成绩</p>'));
        } else if (request.uri.path == '/utf8') {
          response.headers.set('content-type', 'text/html; charset=utf-8');
          response.write('成绩正常');
        } else {
          response.statusCode = 404;
        }
        await response.close();
      });
      transport = IoSessionNetworkTransport(
        allowInsecureLoopback: true,
        timeout: const Duration(seconds: 4),
      );
    });

    tearDown(() async {
      transport.close();
      await server.close(force: true);
    });

    Future<TransportResponse> get(String path) => transport.send(
      TransportRequest(
        method: 'GET',
        url: Uri.parse('http://127.0.0.1:${server.port}$path'),
        jsonBody: null,
        sessionKey: 'pluginA#session',
      ),
    );

    test('UTF-8 响应正常解码', () async {
      final response = await get('/utf8');
      expect(response.body, '成绩正常');
    });

    test('头部声明 GBK 时传输层抛稳定错误码，不返回乱码', () async {
      await expectLater(
        get('/gbk-header'),
        throwsA(
          isA<PluginFailure>().having(
            (failure) => failure.code,
            'code',
            'GBK_ENGINE_UNAVAILABLE',
          ),
        ),
      );
    });

    test('仅 meta 声明 GBK 时同样失败', () async {
      await expectLater(
        get('/gbk-meta'),
        throwsA(
          isA<PluginFailure>().having(
            (failure) => failure.code,
            'code',
            'GBK_ENGINE_UNAVAILABLE',
          ),
        ),
      );
    });
  });
}
