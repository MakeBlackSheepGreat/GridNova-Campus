import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/io_session_network_transport.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_session_store.dart';

void main() {
  late HttpServer server;
  late IoSessionNetworkTransport transport;
  final sawCookie = <String>[];
  String? loginBody;
  String? loginContentType;
  String? loginUserAgent;

  setUp(() async {
    sawCookie.clear();
    loginBody = null;
    loginContentType = null;
    loginUserAgent = null;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final path = request.uri.path;
      final cookie = request.headers.value('cookie') ?? '';
      if (path == '/login' && request.method == 'POST') {
        loginBody = await utf8.decoder.bind(request).join();
        loginContentType = request.headers.value('content-type');
        loginUserAgent = request.headers.value('user-agent');
        request.response.statusCode = 302;
        request.response.headers.set('location', '/home');
        request.response.headers.add(
          'set-cookie',
          'sid=abc123; Path=/; HttpOnly; SameSite=Lax',
        );
      } else if (path == '/home') {
        sawCookie.add(cookie);
        if (cookie.contains('sid=abc123')) {
          request.response.headers.contentType = ContentType.html;
          request.response.headers.set('etag', 'v1');
          request.response.write('hello-home');
        } else {
          request.response.statusCode = 403;
          request.response.write('login required');
        }
      } else if (path == '/api/me') {
        sawCookie.add(cookie);
        if (cookie.contains('sid=abc123')) {
          request.response.headers.contentType = ContentType.json;
          request.response.write('{"user":"demo","count":2}');
        } else {
          request.response.statusCode = 403;
          request.response.write('login required');
        }
      } else if (path == '/cookies') {
        request.response.statusCode = 200;
        request.response.headers.add(
          'set-cookie',
          'sid=session-only; Path=/; HttpOnly',
        );
        request.response.headers.add(
          'set-cookie',
          'keep=persist-value; Path=/; Max-Age=3600; HttpOnly',
        );
        request.response.write('ok');
      } else if (path == '/bad-redirect') {
        request.response.statusCode = 302;
        request.response.headers.set('location', 'ftp://example.invalid/x');
      } else if (path == '/loop') {
        request.response.statusCode = 302;
        request.response.headers.set('location', '/loop');
      } else {
        request.response.statusCode = 404;
      }
      await request.response.close();
    });
    transport = IoSessionNetworkTransport(
      allowInsecureLoopback: true,
      timeout: const Duration(seconds: 4),
      maxResponseBytes: 1024 * 1024,
      maxRedirects: 2,
    );
  });

  tearDown(() async {
    transport.close();
    await server.close(force: true);
  });

  test('真实回环会话：表单登录、Set-Cookie 留宿主、重定向跟随且按插件会话隔离', () async {
    final base = 'http://127.0.0.1:${server.port}/';
    final login = await transport.send(
      TransportRequest(
        method: 'POST',
        url: Uri.parse('${base}login'),
        jsonBody: null,
        sessionKey: 'pluginA#session',
        formBody: {'username': 'demo', 'password': 'p@ss'},
        headers: {'X-Custom': 'yes', 'User-Agent': 'SyntheticDesktopUA'},
      ),
    );
    expect(login.status, 200);
    expect(login.body, 'hello-home');
    expect(login.finalUri.toString(), '${base}home');
    expect(login.headers['etag'], 'v1');
    expect(login.headers.containsKey('set-cookie'), isFalse);
    expect(login.headers.containsKey('location'), isFalse);
    expect(login.body, isNot(contains('abc123')));
    expect(loginContentType, contains('application/x-www-form-urlencoded'));
    expect(loginUserAgent, 'SyntheticDesktopUA');
    expect(loginBody, contains('username=demo'));
    expect(loginBody, contains('password=p%40ss'));
    expect(sawCookie.single, contains('sid=abc123'));

    final me = await transport.send(
      TransportRequest(
        method: 'GET',
        url: Uri.parse('${base}api/me'),
        jsonBody: null,
        sessionKey: 'pluginA#session',
      ),
    );
    expect(me.status, 200);
    expect(me.body, contains('demo'));
    expect(sawCookie.last, contains('sid=abc123'));

    final other = await transport.send(
      TransportRequest(
        method: 'GET',
        url: Uri.parse('${base}api/me'),
        jsonBody: null,
        sessionKey: 'pluginB#session',
      ),
    );
    expect(other.status, 403);
    expect(sawCookie.last, isEmpty);

    transport.clearSession('pluginA#session');
    final cleared = await transport.send(
      TransportRequest(
        method: 'GET',
        url: Uri.parse('${base}api/me'),
        jsonBody: null,
        sessionKey: 'pluginA#session',
      ),
    );
    expect(cleared.status, 403);
    expect(sawCookie.last, isEmpty);
  });

  test('不安全重定向与超过上限的重定向被宿主会话拒绝', () async {
    final base = 'http://127.0.0.1:${server.port}/';
    await expectLater(
      transport.send(
        TransportRequest(
          method: 'GET',
          url: Uri.parse('${base}bad-redirect'),
          jsonBody: null,
          sessionKey: 's#session',
        ),
      ),
      throwsA(
        isA<PluginFailure>().having(
          (e) => e.code,
          'code',
          'SESSION_TRANSPORT_UNSAFE_URL',
        ),
      ),
    );
    await expectLater(
      transport.send(
        TransportRequest(
          method: 'GET',
          url: Uri.parse('${base}loop'),
          jsonBody: null,
          sessionKey: 's#session',
        ),
      ),
      throwsA(
        isA<PluginFailure>().having(
          (e) => e.code,
          'code',
          'SESSION_TRANSPORT_REDIRECT',
        ),
      ),
    );
  });

  test('持久 Cookie 只导出明确过期项、按源/过期过滤并触发宿主变更回调', () async {
    final sessionKey = 'org.demo.session#session';
    final base = 'http://127.0.0.1:${server.port}/';
    final changes = <String>[];
    final callbackTransport = IoSessionNetworkTransport(
      allowInsecureLoopback: true,
      timeout: const Duration(seconds: 4),
      onSessionChanged: (key) async => changes.add(key),
    );
    try {
      final response = await callbackTransport.send(
        TransportRequest(
          method: 'GET',
          url: Uri.parse('${base}cookies'),
          jsonBody: null,
          sessionKey: sessionKey,
        ),
      );
      expect(response.status, 200);
      expect(changes, [sessionKey]);
      final now = DateTime.now();
      final exported = callbackTransport.exportPersistentCookies(
        sessionKey,
        allowedOrigins: const ['https://127.0.0.1'],
        now: now,
      );
      expect(exported.map((cookie) => cookie.name), ['keep']);
      expect(exported.single.value, 'persist-value');
      expect(exported.single.expiresAt.isAfter(now), isTrue);
      expect(
        callbackTransport.exportPersistentCookies(
          sessionKey,
          allowedOrigins: const ['https://other.example'],
          now: now,
        ),
        isEmpty,
      );

      callbackTransport.clearSession(sessionKey);
      expect(
        callbackTransport.hasUnexpiredCookies(sessionKey, now: now),
        isFalse,
      );
      expect(
        callbackTransport.restorePersistentCookies(
          sessionKey,
          exported,
          allowedOrigins: const ['https://other.example'],
          now: now,
        ),
        0,
      );
      expect(
        callbackTransport.restorePersistentCookies(
          sessionKey,
          exported,
          allowedOrigins: const ['https://127.0.0.1'],
          now: now,
        ),
        1,
      );
      expect(
        callbackTransport.hasUnexpiredCookies(sessionKey, now: now),
        isTrue,
      );

      final expired = PersistedSessionCookie(
        name: exported.single.name,
        value: exported.single.value,
        domain: exported.single.domain,
        path: exported.single.path,
        hostOnly: exported.single.hostOnly,
        secure: exported.single.secure,
        expiresAt: now.subtract(const Duration(seconds: 1)),
      );
      callbackTransport.clearSession(sessionKey);
      expect(
        callbackTransport.restorePersistentCookies(
          sessionKey,
          [expired],
          allowedOrigins: const ['https://127.0.0.1'],
          now: now,
        ),
        0,
      );
    } finally {
      callbackTransport.close();
    }
  });

  test('持久 Cookie 判定统一使用指定时钟，临界过期按失效处理', () async {
    const sessionKey = 'org.demo.clock#session';
    final now = DateTime.utc(2020, 1, 1, 12);
    final clocked = IoSessionNetworkTransport(
      allowInsecureLoopback: true,
      clock: () => now,
    );
    addTearDown(clocked.close);

    PersistedSessionCookie cookie(DateTime expiresAt) => PersistedSessionCookie(
      name: 'sid',
      value: 'synthetic',
      domain: 'school.example',
      path: '/',
      hostOnly: true,
      secure: true,
      expiresAt: expiresAt,
    );

    const origins = ['https://school.example'];
    expect(
      clocked.restorePersistentCookies(
        sessionKey,
        [cookie(now)],
        allowedOrigins: origins,
        now: now,
      ),
      0,
    );
    expect(
      clocked.restorePersistentCookies(
        sessionKey,
        [cookie(now.add(const Duration(seconds: 1)))],
        allowedOrigins: origins,
        now: now,
      ),
      1,
    );
    expect(clocked.hasUnexpiredCookies(sessionKey), isTrue);
    final exported = clocked.exportPersistentCookies(
      sessionKey,
      allowedOrigins: origins,
    );
    expect(exported, hasLength(1));
    expect(exported.single.expiresAt, now.add(const Duration(seconds: 1)));
    expect(
      clocked.exportPersistentCookies(
        sessionKey,
        allowedOrigins: origins,
        now: now.add(const Duration(seconds: 1)),
      ),
      isEmpty,
    );
    expect(
      clocked.hasUnexpiredCookies(
        sessionKey,
        now: now.add(const Duration(seconds: 1)),
      ),
      isFalse,
    );
  });

  test('includeSessionOnly 导出登录页签发的会话级 Cookie，并按 TTL 截断', () async {
    final sessionKey = 'org.demo.session#session';
    final base = 'http://127.0.0.1:${server.port}/';
    final loopback = IoSessionNetworkTransport(allowInsecureLoopback: true);
    addTearDown(loopback.close);
    final response = await loopback.send(
      TransportRequest(
        method: 'GET',
        url: Uri.parse('${base}cookies'),
        jsonBody: null,
        sessionKey: sessionKey,
      ),
    );
    expect(response.status, 200);
    final now = DateTime.now();
    const origins = ['https://127.0.0.1'];
    // 默认口径：只导出服务端明确过期的项。
    expect(
      loopback.exportPersistentCookies(
        sessionKey,
        allowedOrigins: origins,
        now: now,
      ).map((cookie) => cookie.name),
      ['keep'],
    );
    // 登录页发的多是会话级 Cookie：显式要求时一并导出，并按保留期截断。
    final withSession = loopback.exportPersistentCookies(
      sessionKey,
      allowedOrigins: origins,
      now: now,
      includeSessionOnly: true,
      sessionOnlyRetention: const Duration(days: 7),
    );
    expect(
      withSession.map((cookie) => cookie.name).toList()..sort(),
      ['keep', 'sid'],
    );
    final sid = withSession.firstWhere((cookie) => cookie.name == 'sid');
    expect(sid.sessionOnly, isTrue);
    expect(
      sid.expiresAt.difference(now).inDays,
      inInclusiveRange(6, 7),
      reason: '会话级 Cookie 的到期按宿主保留期截断',
    );
    expect(
      withSession.firstWhere((cookie) => cookie.name == 'keep').sessionOnly,
      isFalse,
    );
  });
}
