import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/io_session_network_transport.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

class _RecordingHttpClient implements HttpClient {
  @override
  Duration? connectionTimeout;

  @override
  Duration idleTimeout = const Duration(seconds: 15);

  @override
  bool autoUncompress = true;

  String Function(Uri url)? proxyResolver;
  bool proxyAssigned = false;
  bool Function(X509Certificate cert, String host, int port)?
  badCertificateHandler;
  bool badCertificateAssigned = false;
  int closeCalls = 0;

  @override
  void close({bool force = false}) {
    closeCalls++;
  }

  @override
  set findProxy(String Function(Uri url)? resolver) {
    proxyAssigned = true;
    proxyResolver = resolver;
  }

  @override
  set badCertificateCallback(
    bool Function(X509Certificate cert, String host, int port)? callback,
  ) {
    badCertificateAssigned = true;
    badCertificateHandler = callback;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 合成证书：TLS 分支判定只看策略与在途目标，证书内容不参与决策。
class _FakeCertificate implements X509Certificate {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  test('默认直连、25s 请求超时、30s 空闲超时与自动解压', () {
    final client = _RecordingHttpClient();
    final transport = IoSessionNetworkTransport(client: client);
    addTearDown(transport.close);

    expect(client.connectionTimeout, const Duration(seconds: 25));
    expect(client.connectionTimeout, kHostHttpRequestTimeout);
    expect(client.idleTimeout, const Duration(seconds: 30));
    expect(client.idleTimeout, kHostHttpIdleTimeout);
    expect(client.autoUncompress, isTrue);
    expect(client.proxyAssigned, isTrue);
    expect(
      client.proxyResolver!(Uri.parse('https://synthetic.example/a')),
      'DIRECT',
    );
    expect(client.badCertificateAssigned, isTrue);
    expect(client.badCertificateHandler, isNull);
    expect(transport.tlsExceptionPolicy.isStrict, isTrue);
  });

  test('bypassSystemProxy=false 时保留外部注入的代理设置', () {
    final client = _RecordingHttpClient();
    final transport = IoSessionNetworkTransport(
      client: client,
      bypassSystemProxy: false,
    );
    addTearDown(transport.close);

    expect(client.proxyAssigned, isFalse);
  });

  test('默认桌面 UA、请求级覆盖、脱敏响应摘要且钩子异常不影响请求', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final seenUserAgents = <String>[];
    server.listen((request) async {
      seenUserAgents.add(request.headers.value('user-agent') ?? '');
      if (request.uri.path == '/redirect') {
        request.response.statusCode = 302;
        request.response.headers.set('location', '/ok');
      } else {
        request.response.write('payload-42');
      }
      await request.response.close();
    });
    final base = 'http://127.0.0.1:${server.port}';
    final traces = <HostHttpResponseTrace>[];
    final transport = IoSessionNetworkTransport(
      allowInsecureLoopback: true,
      onResponse: traces.add,
    );
    addTearDown(transport.close);

    final plain = await transport.send(
      TransportRequest(
        method: 'GET',
        url: Uri.parse('$base/ok'),
        jsonBody: null,
        sessionKey: 'org.demo.ua#session',
      ),
    );
    expect(plain.status, 200);
    expect(plain.body, 'payload-42');
    expect(seenUserAgents.last, kHostHttpDefaultUserAgent);
    expect(kHostHttpDefaultUserAgent, contains('Windows NT 10.0'));
    expect(kHostHttpDefaultUserAgent, contains('GridNova-Campus'));
    expect(traces, hasLength(1));
    expect(traces.single.method, 'GET');
    expect(traces.single.status, 200);
    expect(traces.single.finalUri.toString(), '$base/ok');
    expect(traces.single.redirects, 0);
    expect(traces.single.bodyBytes, 'payload-42'.length);
    expect(traces.single.elapsed.isNegative, isFalse);
    expect(traces.single.toString(), isNot(contains('payload-42')));
    expect(traces.single.toString(), contains('GET'));

    await transport.send(
      TransportRequest(
        method: 'GET',
        url: Uri.parse('$base/ok'),
        jsonBody: null,
        sessionKey: 'org.demo.ua#session',
        headers: const {'User-Agent': 'SyntheticMobileUA'},
      ),
    );
    expect(seenUserAgents.last, 'SyntheticMobileUA');

    await transport.send(
      TransportRequest(
        method: 'GET',
        url: Uri.parse('$base/redirect'),
        jsonBody: null,
        sessionKey: 'org.demo.ua#session',
      ),
    );
    expect(traces.last.redirects, 1);
    expect(traces.last.finalUri.toString(), '$base/ok');

    const secretMarker = 'SECRET_TRACE_TOKEN_9f3c';
    await transport.send(
      TransportRequest(
        method: 'GET',
        url: Uri.parse(
          '$base/ok?token=$secretMarker&next=%2Fhome#$secretMarker',
        ),
        jsonBody: null,
        sessionKey: 'org.demo.ua#session',
      ),
    );
    expect(traces.last.finalUri.hasQuery, isFalse);
    expect(traces.last.finalUri.hasFragment, isFalse);
    expect(traces.last.finalUri.toString(), '$base/ok');
    expect(traces.last.toString(), isNot(contains(secretMarker)));

    final customUa = IoSessionNetworkTransport(
      allowInsecureLoopback: true,
      defaultUserAgent: 'SyntheticDesktopUA',
    );
    addTearDown(customUa.close);
    await customUa.send(
      TransportRequest(
        method: 'GET',
        url: Uri.parse('$base/ok'),
        jsonBody: null,
        sessionKey: 'org.demo.ua#session',
      ),
    );
    expect(seenUserAgents.last, 'SyntheticDesktopUA');

    final noisy = IoSessionNetworkTransport(
      allowInsecureLoopback: true,
      onResponse: (_) => throw StateError('diagnostic hook must not leak'),
    );
    addTearDown(noisy.close);
    final survived = await noisy.send(
      TransportRequest(
        method: 'GET',
        url: Uri.parse('$base/ok'),
        jsonBody: null,
        sessionKey: 'org.demo.ua#session',
      ),
    );
    expect(survived.status, 200);
    expect(survived.body, 'payload-42');
  });

  test('默认策略是严格校验：不安装证书回调，守卫拒绝一切放行', () {
    final client = _RecordingHttpClient();
    final transport = IoSessionNetworkTransport(client: client);
    addTearDown(transport.close);

    expect(transport.tlsExceptionPolicy.isStrict, isTrue);
    expect(transport.tlsExceptionPolicy.auditView, isEmpty);
    expect(client.badCertificateHandler, isNull);

    final strictGuard = HostTlsHandshakeGuard(HostTlsExceptionPolicy.strict);
    expect(
      strictGuard.accept(_FakeCertificate(), 'synthetic.example', 443),
      isFalse,
    );
  });

  test('守卫只放行声明的会话 + 精确源，其它 host/端口/会话与无在途请求一律拒绝', () async {
    const allowedOrigin = 'https://synthetic.example';
    const sessionKey = 'org.demo.session#session';
    final accepted = <String>[];
    final guard = HostTlsHandshakeGuard(
      HostTlsExceptionPolicy.forSessions(
        approvedOrigins: const [
          allowedOrigin,
          'https://other.synthetic.example',
        ],
        exceptionsBySession: {
          sessionKey: const [allowedOrigin],
        },
      ),
      onAccepted: (session, origin) => accepted.add('$session@$origin'),
    );
    final cert = _FakeCertificate();

    bool? allowedInside;
    await guard.track(
      const HostTlsTarget(
        sessionKey: sessionKey,
        host: 'synthetic.example',
        port: 443,
      ),
      () async {
        expect(guard.inFlight, hasLength(1));
        allowedInside = guard.accept(cert, 'SYNTHETIC.example', 443);
      },
    );
    expect(allowedInside, isTrue);
    expect(accepted, ['$sessionKey@$allowedOrigin']);
    expect(guard.inFlight, isEmpty);

    bool? foreignHost;
    await guard.track(
      const HostTlsTarget(
        sessionKey: sessionKey,
        host: 'evil.synthetic.example',
        port: 443,
      ),
      () async {
        foreignHost = guard.accept(cert, 'evil.synthetic.example', 443);
      },
    );
    expect(foreignHost, isFalse);

    bool? wrongPort;
    await guard.track(
      const HostTlsTarget(
        sessionKey: sessionKey,
        host: 'synthetic.example',
        port: 8443,
      ),
      () async {
        wrongPort = guard.accept(cert, 'synthetic.example', 8443);
      },
    );
    expect(wrongPort, isFalse);

    bool? otherSession;
    await guard.track(
      const HostTlsTarget(
        sessionKey: 'org.demo.other#session',
        host: 'synthetic.example',
        port: 443,
      ),
      () async {
        otherSession = guard.accept(cert, 'synthetic.example', 443);
      },
    );
    expect(otherSession, isFalse);

    expect(guard.accept(cert, 'synthetic.example', 443), isFalse);
    expect(accepted, hasLength(1));
  });

  test('同 host:port 并行目标里混入未授权会话时整体拒绝（fail-closed）', () async {
    const allowedOrigin = 'https://synthetic.example';
    const allowedSession = 'org.demo.session#session';
    const deniedSession = 'org.demo.other#session';
    final accepted = <String>[];
    final guard = HostTlsHandshakeGuard(
      HostTlsExceptionPolicy.forSessions(
        approvedOrigins: const [allowedOrigin],
        exceptionsBySession: {
          allowedSession: const [allowedOrigin],
        },
      ),
      onAccepted: (session, origin) => accepted.add('$session@$origin'),
    );
    final cert = _FakeCertificate();
    const allowedTarget = HostTlsTarget(
      sessionKey: allowedSession,
      host: 'synthetic.example',
      port: 443,
    );
    const deniedTarget = HostTlsTarget(
      sessionKey: deniedSession,
      host: 'synthetic.example',
      port: 443,
    );

    bool? mixedDecision;
    await guard.track(allowedTarget, () async {
      await guard.track(deniedTarget, () async {
        expect(guard.inFlight, hasLength(2));
        mixedDecision = guard.accept(cert, 'synthetic.example', 443);
      });
    });
    expect(mixedDecision, isFalse);
    expect(accepted, isEmpty);

    bool? allowedOnly;
    await guard.track(allowedTarget, () async {
      allowedOnly = guard.accept(cert, 'synthetic.example', 443);
    });
    expect(allowedOnly, isTrue);
    expect(accepted, ['$allowedSession@$allowedOrigin']);
  });

  test('严格策略不安装证书回调；例外只在会话专用客户端上落地', () {
    final primary = _RecordingHttpClient();
    final created = <HttpClient>[];
    final transport = IoSessionNetworkTransport(
      client: primary,
      clientFactory: () {
        final client = HttpClient();
        created.add(client);
        return client;
      },
    );
    addTearDown(transport.close);
    expect(primary.badCertificateHandler, isNull);
    expect(transport.inFlightTlsTargets, isEmpty);
    expect(transport.sessionScopedClientCount, 0);

    const sessionKey = 'org.demo.session#session';
    const allowedOrigin = 'https://synthetic.example';
    transport.updateTlsExceptionPolicy(
      HostTlsExceptionPolicy.forSessions(
        approvedOrigins: const [allowedOrigin],
        exceptionsBySession: {
          sessionKey: const [allowedOrigin],
        },
      ),
    );
    expect(primary.badCertificateHandler, isNull);
    expect(transport.tlsExceptionPolicy.auditView, {
      sessionKey: {allowedOrigin},
    });
    // 例外客户端懒创建：没有请求就不建，主客户端始终不放行任何证书。
    expect(transport.sessionScopedClientCount, 0);
    expect(created, isEmpty);

    transport.updateTlsExceptionPolicy(HostTlsExceptionPolicy.strict);
    expect(transport.tlsExceptionPolicy.isStrict, isTrue);
    expect(transport.sessionScopedClientCount, 0);
  });

  test('按会话批准源防止跨插件扩张，旧调用方式保持兼容', () {
    expect(
      () => HostTlsExceptionPolicy.forSessions(
        approvedOrigins: const ['https://shared.synthetic.example'],
        exceptionsBySession: {
          'org.alpha#session': const ['https://shared.synthetic.example'],
        },
        approvedOriginsBySession: {
          'org.alpha#session': const ['https://alpha.synthetic.example'],
          'org.beta#session': const ['https://shared.synthetic.example'],
        },
      ),
      throwsA(
        isA<PluginFailure>().having(
          (error) => error.code,
          'code',
          'TLS_EXCEPTION_ORIGIN_NOT_APPROVED',
        ),
      ),
      reason: '别的插件的批准源不能充当本插件例外依据',
    );

    final legacy = HostTlsExceptionPolicy.forSessions(
      approvedOrigins: const ['https://shared.synthetic.example'],
      exceptionsBySession: {
        'org.alpha#session': const ['https://shared.synthetic.example'],
      },
    );
    expect(
      legacy.permits('org.alpha#session', 'shared.synthetic.example', 443),
      isTrue,
    );
    expect(
      legacy.permits('org.beta#session', 'shared.synthetic.example', 443),
      isFalse,
    );

    final scoped = HostTlsExceptionPolicy.forSessions(
      exceptionsBySession: {
        'org.beta#session': const ['https://beta.synthetic.example'],
      },
      approvedOriginsBySession: {
        'org.beta#session': const ['https://beta.synthetic.example'],
      },
    );
    expect(
      scoped.permits('org.beta#session', 'beta.synthetic.example', 443),
      isTrue,
    );
    expect(
      scoped.permits('org.beta#session', 'shared.synthetic.example', 443),
      isFalse,
    );
    expect(
      scoped.permits('org.alpha#session', 'beta.synthetic.example', 443),
      isFalse,
    );

    expect(
      () => HostTlsExceptionPolicy.forSessions(
        exceptionsBySession: {
          'org.beta#session': const ['https://beta.synthetic.example'],
        },
        approvedOriginsBySession: {'org.beta#session': const []},
      ),
      throwsA(
        isA<PluginFailure>().having(
          (error) => error.code,
          'code',
          'TLS_EXCEPTION_ORIGIN_NOT_APPROVED',
        ),
      ),
      reason: '按会话给出空集合即该会话没有任何批准源',
    );
    expect(
      () => HostTlsExceptionPolicy.forSessions(
        approvedOriginsBySession: {' ': const []},
      ),
      throwsA(
        isA<PluginFailure>().having(
          (error) => error.code,
          'code',
          'TLS_EXCEPTION_SESSION_INVALID',
        ),
      ),
    );
  });

  test('会话级守卫只结算自己的在途目标，跨插件源不被放行', () async {
    const alpha = 'org.alpha#session';
    const beta = 'org.beta#session';
    const alphaOrigin = 'https://alpha.synthetic.example';
    const betaOrigin = 'https://beta.synthetic.example';
    final accepted = <String>[];
    final guard = HostTlsHandshakeGuard(
      HostTlsExceptionPolicy.forSessions(
        exceptionsBySession: {
          alpha: const [alphaOrigin],
          beta: const [betaOrigin],
        },
        approvedOriginsBySession: {
          alpha: const [alphaOrigin],
          beta: const [betaOrigin],
        },
      ),
      onAccepted: (session, origin) => accepted.add('$session@$origin'),
    );
    final cert = _FakeCertificate();

    bool? alphaOnBetaHost;
    await guard.track(
      const HostTlsTarget(
        sessionKey: alpha,
        host: 'beta.synthetic.example',
        port: 443,
      ),
      () async {
        alphaOnBetaHost = guard.acceptForSession(
          alpha,
          cert,
          'beta.synthetic.example',
          443,
        );
      },
    );
    expect(alphaOnBetaHost, isFalse);
    expect(accepted, isEmpty);

    bool? alphaOwn;
    await guard.track(
      const HostTlsTarget(
        sessionKey: alpha,
        host: 'alpha.synthetic.example',
        port: 443,
      ),
      () async {
        await guard.track(
          const HostTlsTarget(
            sessionKey: beta,
            host: 'alpha.synthetic.example',
            port: 443,
          ),
          () async {
            alphaOwn = guard.acceptForSession(
              alpha,
              cert,
              'alpha.synthetic.example',
              443,
            );
          },
        );
      },
    );
    expect(alphaOwn, isTrue, reason: '别的会话在途不能让本会话被整体拒绝');
    expect(accepted, ['$alpha@$alphaOrigin']);
    expect(guard.inFlight, isEmpty);
  });

  test('例外源必须精确且落在清单已批准源内，通配符/路径/私有域被拒绝', () {
    const approved = ['https://synthetic.example'];
    for (final invalid in const [
      'https://*.synthetic.example',
      'https://synthetic.example/login',
      'http://synthetic.example',
      'https://user:pw@synthetic.example',
    ]) {
      expect(
        () => HostTlsExceptionPolicy.forSessions(
          approvedOrigins: approved,
          exceptionsBySession: {
            'org.demo.session#session': [invalid],
          },
        ),
        throwsA(
          isA<PluginFailure>().having(
            (error) => error.code,
            'code',
            'PERMISSION_ORIGIN_INVALID',
          ),
        ),
        reason: invalid,
      );
    }
    expect(
      () => HostTlsExceptionPolicy.forSessions(
        approvedOrigins: approved,
        exceptionsBySession: {
          'org.demo.session#session': const ['https://other.example'],
        },
      ),
      throwsA(
        isA<PluginFailure>().having(
          (error) => error.code,
          'code',
          'TLS_EXCEPTION_ORIGIN_NOT_APPROVED',
        ),
      ),
    );

    final policy = HostTlsExceptionPolicy.forSessions(
      approvedOrigins: const ['https://School.Example'],
      exceptionsBySession: {
        'org.demo.session#session': const ['https://School.Example'],
      },
    );
    const session = 'org.demo.session#session';
    expect(policy.permits(session, 'school.example', 443), isTrue);
    expect(policy.permits(session, 'school.example', 8443), isFalse);
    expect(policy.permits(session, 'evil.school.example', 443), isFalse);
    expect(policy.permits(session, 'school.example.evil', 443), isFalse);
    expect(
      policy.permits('org.demo.other#session', 'school.example', 443),
      isFalse,
    );
  });

  test('例外会话使用独立客户端，严格会话共用主客户端，撤销后回收', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      request.response.write('ok');
      await request.response.close();
    });
    final url = Uri.parse('http://127.0.0.1:${server.port}/ok');
    final created = <HttpClient>[];
    const alpha = 'org.alpha#session';
    const alphaOrigin = 'https://alpha.synthetic.example';
    final transport = IoSessionNetworkTransport(
      allowInsecureLoopback: true,
      clientFactory: () {
        final client = HttpClient();
        created.add(client);
        return client;
      },
      tlsExceptionPolicy: HostTlsExceptionPolicy.forSessions(
        approvedOrigins: const [alphaOrigin],
        exceptionsBySession: {
          alpha: const [alphaOrigin],
        },
      ),
    );
    addTearDown(transport.close);
    expect(created, hasLength(1), reason: '主客户端经由构造器建立');

    Future<void> get(String sessionKey) async {
      final response = await transport.send(
        TransportRequest(
          method: 'GET',
          url: url,
          jsonBody: null,
          sessionKey: sessionKey,
        ),
      );
      expect(response.status, 200);
      expect(response.body, 'ok');
    }

    await get(alpha);
    expect(transport.sessionScopedClientCount, 1);
    expect(created, hasLength(2));
    final afterFirst = server.connectionsInfo().total;

    await get(alpha);
    expect(created, hasLength(2), reason: '同一会话内复用同一客户端');
    expect(server.connectionsInfo().total, afterFirst, reason: '同一会话内连接可复用');

    await get('org.beta#session');
    expect(transport.sessionScopedClientCount, 1, reason: '严格会话不建专用客户端');
    expect(created, hasLength(2));
    expect(
      server.connectionsInfo().total,
      greaterThan(afterFirst),
      reason: '严格会话使用主客户端，连接池与例外会话隔离',
    );

    final beforeRevoke = server.connectionsInfo().total;
    transport.updateTlsExceptionPolicy(HostTlsExceptionPolicy.strict);
    expect(transport.tlsExceptionPolicy.isStrict, isTrue);
    expect(transport.sessionScopedClientCount, 0, reason: '撤销即回收专用客户端');

    // 例外客户端的连接随客户端一起关闭，服务端当前连接数应回落。
    var dropped = false;
    for (var attempt = 0; attempt < 40 && !dropped; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 25));
      dropped = server.connectionsInfo().total < beforeRevoke;
    }
    expect(dropped, isTrue, reason: '撤销关闭了按例外建立的连接');

    await get(alpha);
    expect(transport.sessionScopedClientCount, 0);
    expect(created, hasLength(2), reason: '撤销后不再建例外客户端');
    expect(
      server.connectionsInfo().total,
      lessThanOrEqualTo(beforeRevoke - 1),
      reason: '撤销后走严格主客户端，不复用例外客户端的连接',
    );
  });

  test('重定向每跳重新登记在途目标，未列入例外的源不放行', () async {
    const alpha = 'org.alpha#session';
    const alphaOrigin = 'https://alpha.synthetic.example';
    final guard = HostTlsHandshakeGuard(
      HostTlsExceptionPolicy.forSessions(
        approvedOrigins: const [alphaOrigin],
        exceptionsBySession: {
          alpha: const [alphaOrigin],
        },
      ),
    );
    final cert = _FakeCertificate();

    bool? firstHop;
    await guard.track(
      const HostTlsTarget(
        sessionKey: alpha,
        host: 'alpha.synthetic.example',
        port: 443,
      ),
      () async {
        firstHop = guard.acceptForSession(
          alpha,
          cert,
          'alpha.synthetic.example',
          443,
        );
      },
    );
    expect(firstHop, isTrue);

    bool? redirectHop;
    await guard.track(
      const HostTlsTarget(
        sessionKey: alpha,
        host: 'redirect.synthetic.example',
        port: 443,
      ),
      () async {
        redirectHop = guard.acceptForSession(
          alpha,
          cert,
          'redirect.synthetic.example',
          443,
        );
      },
    );
    expect(redirectHop, isFalse, reason: '重定向落点必须自己有例外授权');
    expect(guard.inFlight, isEmpty);

    final originServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final targetServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => originServer.close(force: true));
    addTearDown(() => targetServer.close(force: true));
    originServer.listen((request) async {
      request.response.statusCode = 302;
      request.response.headers.set(
        'location',
        'http://127.0.0.1:${targetServer.port}/landed',
      );
      await request.response.close();
    });
    targetServer.listen((request) async {
      request.response.write('landed');
      await request.response.close();
    });
    final created = <HttpClient>[];
    final transport = IoSessionNetworkTransport(
      allowInsecureLoopback: true,
      clientFactory: () {
        final client = HttpClient();
        created.add(client);
        return client;
      },
      tlsExceptionPolicy: HostTlsExceptionPolicy.forSessions(
        approvedOrigins: const [alphaOrigin],
        exceptionsBySession: {
          alpha: const [alphaOrigin],
        },
      ),
    );
    addTearDown(transport.close);

    final response = await transport.send(
      TransportRequest(
        method: 'GET',
        url: Uri.parse('http://127.0.0.1:${originServer.port}/start'),
        jsonBody: null,
        sessionKey: alpha,
      ),
    );
    expect(response.status, 200);
    expect(response.body, 'landed');
    expect(transport.sessionScopedClientCount, 1);
    expect(created, hasLength(2), reason: '各跳都在同一会话专用客户端上');
    expect(transport.inFlightTlsTargets, isEmpty, reason: '跳转结束后不留在途目标');
  });
}
