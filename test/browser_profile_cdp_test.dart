import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/browser/browser_profile.dart';
import 'package:gridnova_campus/plugins/browser/cdp_client.dart';

Matcher _cdpFails(String code) =>
    throwsA(isA<CdpException>().having((e) => e.code, 'code', code));

void main() {
  group('P8 浏览器兼容配置', () {
    test('手机、平板、桌面模板标识一致且输出稳定请求头', () {
      for (final profile in BrowserProfileCatalog.all) {
        expect(profile.consistencyIssues(), isEmpty, reason: profile.id);
        expect(() => profile.validate(), returnsNormally);
        final decoded = profile.toJson();
        expect(decoded['id'], profile.id);
        expect(decoded['deviceClass'], profile.deviceClass.name);
      }
      final phone = BrowserProfileCatalog.phone.headers;
      expect(phone['User-Agent'], contains('Mobile'));
      expect(phone['Sec-CH-UA-Mobile'], '?1');
      expect(phone['Accept-Language'], 'zh-CN');
      expect(phone['Sec-CH-UA-Platform'], '"Android"');
      expect(
        BrowserProfileCatalog.tablet.headers['User-Agent'],
        isNot(contains('Mobile')),
      );
      expect(BrowserProfileCatalog.desktop.headers['Sec-CH-UA-Mobile'], '?0');
    });

    test('跨字段矛盾与非法值被一致性校验拦截', () {
      const phoneNoMobile = BrowserProfile(
        id: 'bad',
        deviceClass: BrowserDeviceClass.phone,
        userAgent: 'Mozilla/5.0 Desktop',
        platform: 'Android',
        platformVersion: '15',
        language: 'zh-CN',
        timezone: 'Asia/Shanghai',
        viewportWidth: 412,
        viewportHeight: 915,
        devicePixelRatio: 2,
        maxTouchPoints: 5,
      );
      expect(
        phoneNoMobile.consistencyIssues(),
        contains('PHONE_UA_NOT_MOBILE'),
      );
      const tabletMobileUa = BrowserProfile(
        id: 'bad',
        deviceClass: BrowserDeviceClass.tablet,
        userAgent: 'Mozilla/5.0 Mobile',
        platform: 'Android',
        platformVersion: '15',
        language: 'zh-CN',
        timezone: 'Asia/Shanghai',
        viewportWidth: 1062,
        viewportHeight: 677,
        devicePixelRatio: 1,
        maxTouchPoints: 5,
      );
      expect(
        tabletMobileUa.consistencyIssues(),
        contains('LARGE_SCREEN_UA_CLAIMS_MOBILE'),
      );
      const desktopTouch = BrowserProfile(
        id: 'bad',
        deviceClass: BrowserDeviceClass.desktop,
        userAgent: 'Mozilla/5.0 Desktop',
        platform: 'Windows',
        platformVersion: '10',
        language: 'zh-CN',
        timezone: 'Asia/Shanghai',
        viewportWidth: 1366,
        viewportHeight: 768,
        devicePixelRatio: 1,
        maxTouchPoints: 5,
      );
      expect(
        desktopTouch.consistencyIssues(),
        contains('DESKTOP_TOUCH_INCONSISTENT'),
      );
      const invalidFields = BrowserProfile(
        id: '',
        deviceClass: BrowserDeviceClass.phone,
        userAgent: 'Mozilla/5.0 Mobile',
        platform: '',
        platformVersion: '15',
        language: '??',
        timezone: 'nowhere',
        viewportWidth: 10,
        viewportHeight: 10,
        devicePixelRatio: 100,
        maxTouchPoints: 50,
      );
      final issues = invalidFields.consistencyIssues();
      for (final code in [
        'PROFILE_ID_EMPTY',
        'PLATFORM_EMPTY',
        'LANGUAGE_INVALID',
        'TIMEZONE_INVALID',
        'VIEWPORT_INVALID',
        'DPR_INVALID',
        'TOUCH_POINTS_INVALID',
      ]) {
        expect(issues, contains(code));
      }
      expect(
        () => invalidFields.validate(),
        throwsA(isA<BrowserProfileException>()),
      );
    });
  });

  group('P8 受控回环 CDP 客户端', () {
    late HttpServer server;
    late Uri endpoint;
    late Set<WebSocket> sockets;
    late Completer<WebSocket> firstConnection;

    setUp(() async {
      sockets = <WebSocket>{};
      firstConnection = Completer<WebSocket>();
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      endpoint = Uri.parse('ws://127.0.0.1:${server.port}/devtools/page/probe');
      server.listen((request) async {
        if (!WebSocketTransformer.isUpgradeRequest(request)) {
          request.response.statusCode = HttpStatus.notFound;
          await request.response.close();
          return;
        }
        final socket = await WebSocketTransformer.upgrade(request);
        sockets.add(socket);
        if (!firstConnection.isCompleted) firstConnection.complete(socket);
        socket.listen((dynamic raw) async {
          final msg = jsonDecode(raw as String) as Map<String, dynamic>;
          final id = msg['id'];
          final method = msg['method'];
          Future<void> reply(Map<String, Object?> body) async =>
              socket.add(jsonEncode({'id': id, ...body}));
          if (method == 'Runtime.evaluate') {
            await reply({
              'result': {
                'result': {'type': 'number', 'value': 42},
              },
            });
            socket.add(
              jsonEncode({
                'method': 'Runtime.consoleAPICalled',
                'params': {'type': 'log', 'text': 'synthetic'},
              }),
            );
          } else if (method == 'Test.error') {
            await reply({
              'error': {'code': -32601, 'message': 'method not found'},
            });
          } else if (method == 'Test.oversize') {
            await reply({
              'result': {'blob': 'x' * 4000},
            });
          } else if (method == 'Test.hang') {
            // 故意不回复。
          } else if (method == 'Test.close') {
            await Future<void>.delayed(const Duration(milliseconds: 20));
            await socket.close();
          } else {
            await reply({'result': <String, Object?>{}});
          }
        });
      });
    });
    tearDown(() async {
      for (final socket in sockets) {
        await socket.close();
      }
      await server.close(force: true);
    });

    test('请求响应、事件订阅、协议错误映射与关闭后拦截发送', () async {
      final client = await CdpClient.connect(endpoint);
      await firstConnection.future;
      final events = <CdpEvent>[];
      final subscription = client.events.listen(events.add);
      final result = await client.send('Runtime.evaluate', {
        'expression': '1+1',
        'returnByValue': true,
      });
      expect(result, {
        'result': {'type': 'number', 'value': 42},
      });
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(events.single.method, 'Runtime.consoleAPICalled');
      expect(events.single.params['type'], 'log');
      await expectLater(
        client.send('Test.error'),
        _cdpFails('CDP_PROTOCOL_-32601'),
      );
      await expectLater(
        client.send('bad method'),
        _cdpFails('CDP_METHOD_INVALID'),
      );
      expect(await client.send('Page.getLayoutMetrics'), isEmpty);
      await client.close();
      expect(client.isClosed, isTrue);
      await expectLater(
        client.send('Runtime.evaluate'),
        _cdpFails('CDP_CLOSED'),
      );
      await subscription.cancel();
    });

    test('请求超时、服务端关闭与事件流结束可观察', () async {
      final client = await CdpClient.connect(
        endpoint,
        requestTimeout: const Duration(seconds: 2),
      );
      await firstConnection.future;
      await expectLater(
        client.send('Test.hang', const {}, const Duration(milliseconds: 40)),
        _cdpFails('CDP_TIMEOUT'),
      );
      final closedEvent = Completer<void>();
      client.events.listen((_) {}, onDone: closedEvent.complete);
      final pending = client.send(
        'Test.close',
        const {},
        const Duration(seconds: 2),
      );
      await expectLater(pending, _cdpFails('CDP_CLOSED'));
      await closedEvent.future.timeout(const Duration(seconds: 1));
      expect(client.isClosed, isTrue);
    });

    test('超过响应上限的帧使请求失败并关闭连接', () async {
      final client = await CdpClient.connect(endpoint, maxMessageBytes: 1024);
      await firstConnection.future;
      await expectLater(
        client.send('Test.oversize', const {}, const Duration(seconds: 2)),
        _cdpFails('CDP_RESPONSE_TOO_LARGE'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(client.isClosed, isTrue);
    });

    test('仅允许无凭据、查询、片段的 ws 回环端点；连接失败为确定错误', () async {
      for (final value in [
        'ws://example.com/devtools/page/a',
        'ws://user@127.0.0.1:1234/a',
        'ws://127.0.0.1:1234/a?token=x',
        'ws://127.0.0.1:1234/a#x',
        'http://127.0.0.1:1234/a',
      ]) {
        await expectLater(
          CdpClient.connect(
            Uri.parse(value),
            connectTimeout: const Duration(milliseconds: 200),
          ),
          throwsA(isA<CdpException>()),
          reason: value,
        );
      }
      final unused = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = unused.port;
      await unused.close();
      await expectLater(
        CdpClient.connect(
          Uri.parse('ws://127.0.0.1:$port/devtools/page/none'),
          connectTimeout: const Duration(milliseconds: 500),
        ),
        throwsA(
          isA<CdpException>().having(
            (e) => e.code,
            'code',
            anyOf('CDP_CONNECT_FAILED', 'CDP_CONNECT_TIMEOUT'),
          ),
        ),
      );
    });
  });
}
