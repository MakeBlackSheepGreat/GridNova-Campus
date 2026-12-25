import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/http_charset.dart';
import 'package:gridnova_campus/plugins/runtime/io_session_network_transport.dart';

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));
Uint8List _raw(List<int> bytes) => Uint8List.fromList(bytes);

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

    test('头部声明 GBK 时按原始字节解码', () {
      final decoded = decodeHttpBody(
        _raw([0xD6, 0xD0, 0xCE, 0xC4]),
        contentType: 'text/html; charset=GBK',
      );
      expect(decoded.text, '中文');
      expect(decoded.charset, 'gbk');
      expect(decoded.lossy, isFalse);
    });

    test('GB2312/CP936/MS936 别名按 GBK 原始字节解码', () {
      for (final charset in ['GB2312', 'cp936', 'ms936']) {
        final decoded = decodeHttpBody(
          _raw([0xD6, 0xD0, 0xCE, 0xC4]),
          contentType: 'text/html; charset=$charset',
        );
        expect(decoded.text, '中文', reason: charset);
        expect(decoded.charset, charset.toLowerCase(), reason: charset);
        expect(decoded.lossy, isFalse, reason: charset);
      }
    });

    test('头部声明 GB18030 时解码四字节与补充平面', () {
      final decoded = decodeHttpBody(
        _raw([0x95, 0x32, 0x82, 0x36]),
        contentType: 'text/html; charset=gb18030',
      );
      expect(decoded.text, '\u{20000}');
      expect(decoded.charset, 'gb18030');
      expect(decoded.lossy, isFalse);
    });

    test('头部声明 Big5 时按 CP950 原始字节解码', () {
      final decoded = decodeHttpBody(
        _raw([0xA4, 0xA4, 0xA4, 0xE5]),
        contentType: 'text/html; charset=big5',
      );
      expect(decoded.text, '中文');
      expect(decoded.charset, 'big5');
      expect(decoded.lossy, isFalse);
    });

    test('Big5HK 与 Big5-HKSCS 标签按香港扩展字符集解码', () {
      for (final (charset, normalized) in [
        ('big5hk', 'big5hk'),
        ('big5-hkscs', 'big5hkscs'),
      ]) {
        final decoded = decodeHttpBody(
          _raw([0x9D, 0xB7]),
          contentType: 'text/html; charset=$charset',
        );
        expect(decoded.text, '\u{23CB7}', reason: charset);
        expect(decoded.charset, normalized, reason: charset);
        expect(decoded.lossy, isFalse, reason: charset);
      }
    });

    test('头部缺省但 meta 声明 GBK 时按原始字节解码', () {
      final decoded = decodeHttpBody(
        _raw([
          ...latin1.encode('<meta charset="gbk"><p>'),
          0xB3,
          0xC9,
          0xBC,
          0xA8,
          ...latin1.encode('</p>'),
        ]),
      );
      expect(decoded.text, '<meta charset="gbk"><p>成绩</p>');
      expect(decoded.charset, 'gbk');
      expect(decoded.lossy, isFalse);
    });

    test('GBK/GB18030/Big5 非法字节宽松解码并标记 lossy', () {
      final cases = <(String, List<int>, String)>[
        ('text/html; charset=gbk', [0x41, 0xFF, 0x42], 'A\uFFFDB'),
        ('text/html; charset=gb18030', [0x41, 0xFF, 0x42], 'A\uFFFDB'),
        ('text/html; charset=gb18030', [0x81, 0x30, 0x81], '\uFFFD0\uFFFD'),
        ('text/html; charset=big5', [0x41, 0xFF, 0x42], 'A\uFFFDB'),
      ];
      for (final (contentType, bytes, expected) in cases) {
        final decoded = decodeHttpBody(_raw(bytes), contentType: contentType);
        expect(decoded.text, expected, reason: contentType);
        expect(decoded.lossy, isTrue, reason: contentType);
      }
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
          response.add([
            ...latin1.encode('<meta charset="gbk"><p>'),
            0xB3,
            0xC9,
            0xBC,
            0xA8,
            ...latin1.encode('</p>'),
          ]);
        } else if (request.uri.path == '/gb18030-header') {
          response.headers.set('content-type', 'text/html; charset=gb18030');
          response.add([0x95, 0x32, 0x82, 0x36]);
        } else if (request.uri.path == '/big5-header') {
          response.headers.set('content-type', 'text/html; charset=big5');
          response.add([0xA4, 0xA4, 0xA4, 0xE5]);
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

    test('头部声明 GBK 时传输层返回解码文本', () async {
      final response = await get('/gbk-header');
      expect(response.body, '中文');
    });

    test('仅 meta 声明 GBK 时传输层返回解码文本', () async {
      final response = await get('/gbk-meta');
      expect(response.body, '<meta charset="gbk"><p>成绩</p>');
    });

    test('传输层解码 GB18030 四字节响应', () async {
      final response = await get('/gb18030-header');
      expect(response.body, '\u{20000}');
    });

    test('传输层解码 Big5 响应', () async {
      final response = await get('/big5-header');
      expect(response.body, '中文');
    });
  });
}
