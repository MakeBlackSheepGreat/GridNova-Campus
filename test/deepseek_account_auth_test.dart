import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/agent/agent_providers.dart';
import 'package:gridnova_campus/plugins/agent/agent_types.dart';
import 'package:gridnova_campus/plugins/agent/deepseek_account_auth.dart';

class _CaptureTransport implements AgentStreamingHttpTransport {
  AgentApiRequest? request;

  @override
  Future<AgentApiResponse> send(AgentApiRequest request) async {
    this.request = request;
    if (request.uri.toString().contains('chat/completions')) {
      return const AgentApiResponse(
        statusCode: 200,
        body: {
          'choices': [
            {
              'message': {'content': '第三方可用'},
              'finish_reason': 'stop',
            },
          ],
          'usage': {'prompt_tokens': 1, 'completion_tokens': 1},
        },
      );
    }
    return const AgentApiResponse(
      statusCode: 200,
      body: {
        'content': [
          {'type': 'text', 'text': '账号可用'},
        ],
        'usage': {'input_tokens': 1, 'output_tokens': 1},
      },
    );
  }

  @override
  Stream<String> stream(
    AgentApiRequest request, {
    AgentCancellation? cancellation,
  }) async* {}
}

/// 本地假平台：按真实信封 {code, data:{biz_code, biz_data}} 回包，不访问外网。
class _FakePlatform {
  late HttpServer server;
  final List<String> paths = [];
  final List<Map<String, String>> initHeadersList = [];
  final List<Map<String, Object?>> initBodyList = [];
  final Map<String, String> exchangeHeaders = {};
  final Map<String, Object?> exchangeBody = {};
  final Map<String, String> profileHeaders = {};
  final Map<String, String> balanceHeaders = {};
  final Map<String, String> logoutHeaders = {};
  final Completer<void> initReceived = Completer<void>();

  int rateLimitTimes = 0;
  int code40003Times = 0;
  int profileBizCode = 0;
  int profileStatus = 200;
  int modelsStatus = 200;
  int balanceStatus = 200;
  int logoutStatus = 200;
  bool balanceUseEnvelope = true;
  String exchangeToken = 'dsh_test_token';
  Object? balancePayload = const {
    'balance_infos': [
      {
        'currency': 'CNY',
        'total_balance': '110.00',
        'granted_balance': '10.00',
        'topped_up_balance': '100.00',
      },
    ],
  };
  final Map<String, Object?> profileBizData = const {
    'id': 'user-1',
    'email': 'test@example.com',
    'id_profile': {'name': '测试账号', 'picture': null},
  };

  String get origin => 'http://127.0.0.1:${server.port}';
  Map<String, String> get initHeaders =>
      initHeadersList.isEmpty ? const {} : initHeadersList.first;
  Map<String, Object?> get initBody =>
      initBodyList.isEmpty ? const {} : initBodyList.first;
  String? get redirectUri => initBody['redirect_uri'] as String?;
  String? get state => initBody['state'] as String?;
  String? get challenge => initBody['code_challenge'] as String?;

  Future<void> start() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      paths.add('${request.method} ${request.uri.path}');
      final rawBody = request.method == 'POST'
          ? await utf8.decoder.bind(request).join()
          : '';
      final json = rawBody.isEmpty
          ? <String, Object?>{}
          : (jsonDecode(rawBody) as Map).cast<String, Object?>();
      switch (request.uri.path) {
        case '/auth-api/v0/dsh/auth_init':
          initHeadersList.add(_headers(request.headers));
          initBodyList.add(json);
          if (!initReceived.isCompleted) initReceived.complete();
          if (rateLimitTimes > 0) {
            rateLimitTimes -= 1;
            await _send(request.response, 429, const {'code': 429});
            return;
          }
          await _send(
            request.response,
            200,
            _envelope({
              'authorize_url': '$origin/dsh/authorize?authorize_id=test-id',
              'authorize_id': 'test-id',
              'expires_in': 600,
            }),
          );
        case '/auth-api/v0/dsh/auth_exchange':
          exchangeHeaders
            ..clear()
            ..addAll(_headers(request.headers));
          exchangeBody
            ..clear()
            ..addAll(json);
          final verifier = json['code_verifier'] as String? ?? '';
          final expected = base64Url
              .encode(crypto.sha256.convert(utf8.encode(verifier)).bytes)
              .replaceAll('=', '');
          if (expected != challenge) {
            await _send(request.response, 200, _envelope(null, bizCode: 2));
            return;
          }
          await _send(
            request.response,
            200,
            _envelope({
              'token': exchangeToken,
              'authorized_url': '$origin/dsh/authorized?done=1',
              'user': profileBizData,
            }),
          );
        case '/auth-api/v0/users/current':
          profileHeaders.addAll(_headers(request.headers));
          if (code40003Times > 0) {
            code40003Times -= 1;
            await _send(request.response, 200, const {
              'code': 40003,
              'msg': 'Authorization Failed',
            });
            return;
          }
          if (profileBizCode != 0) {
            await _send(
              request.response,
              200,
              _envelope(null, bizCode: profileBizCode),
            );
            return;
          }
          if (profileStatus != 200) {
            await _send(request.response, profileStatus, const {'code': 1});
            return;
          }
          await _send(request.response, 200, _envelope(profileBizData));
        case '/api/v0/users/get_user_summary':
          balanceHeaders.addAll(_headers(request.headers));
          if (balanceStatus != 200) {
            await _send(request.response, balanceStatus, const {'code': 1});
            return;
          }
          await _send(
            request.response,
            200,
            balanceUseEnvelope ? _envelope(balancePayload) : balancePayload,
          );
        case '/auth-api/v0/users/logout':
          logoutHeaders.addAll(_headers(request.headers));
          await _send(
            request.response,
            logoutStatus,
            logoutStatus == 200
                ? _envelope(<String, Object?>{})
                : const {'code': 1},
          );
        case '/models':
          await _send(request.response, modelsStatus, const {
            'data': [
              {'id': 'deepseek-flash'},
              {'id': 'deepseek-v4-pro'},
            ],
          });
        default:
          request.response.statusCode = HttpStatus.notFound;
          await request.response.close();
      }
    });
  }

  Map<String, Object?> _envelope(Object? bizData, {int bizCode = 0}) => {
    'code': 0,
    'msg': '',
    'data': {
      'biz_code': bizCode,
      'biz_msg': '',
      'biz_data': bizData,
      'biz_toast': null,
    },
    'toast': null,
  };

  Map<String, String> _headers(HttpHeaders headers) {
    final captured = <String, String>{};
    headers.forEach((name, values) {
      captured[name.toLowerCase()] = values.join(',');
    });
    return captured;
  }

  Future<void> _send(HttpResponse response, int status, Object? body) async {
    response.statusCode = status;
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(body));
    await response.close();
  }
}

Future<(int, String?)> _getCallback(
  String url, {
  String code = 'test-code',
  String? state,
}) async {
  final uri = Uri.parse(
    url,
  ).replace(queryParameters: {'code': code, 'state': ?state});
  final client = HttpClient();
  try {
    final request = await client.getUrl(uri);
    request.followRedirects = false;
    final response = await request.close();
    final status = response.statusCode;
    final location = response.headers.value(HttpHeaders.locationHeader);
    await response.drain<void>();
    return (status, location);
  } finally {
    client.close(force: true);
  }
}

Future<bool> _isPortClosed(int port) async {
  try {
    final socket = await Socket.connect(
      InternetAddress.loopbackIPv4,
      port,
      timeout: const Duration(seconds: 2),
    );
    socket.destroy();
    return false;
  } catch (_) {
    return true;
  }
}

Future<_FakePlatform> _startPlatform() async {
  final platform = _FakePlatform();
  await platform.start();
  addTearDown(() => platform.server.close(force: true));
  return platform;
}

DeepSeekAccountClient _clientFor(
  _FakePlatform platform,
  DeepSeekAccountStore store, {
  String clientPlatform = 'desktop-win',
  Duration rateLimitRetryDelay = const Duration(seconds: 1),
}) => DeepSeekAccountClient(
  store: store,
  platformOrigin: Uri.parse(platform.origin),
  inferenceOrigin: Uri.parse(platform.origin),
  allowLoopbackHttp: true,
  clientPlatform: clientPlatform,
  rateLimitRetryDelay: rateLimitRetryDelay,
);

Matcher _throwsAccountCode(String code) =>
    throwsA(isA<AgentException>().having((e) => e.code, 'code', code));

void main() {
  test('auth_init 请求头与请求体符合 DSH 0.4.0-rc.1 协议，回调 302 后写入 token', () async {
    final platform = await _startPlatform();
    final store = MemoryDeepSeekAccountStore();
    final client = _clientFor(platform, store);
    final attempt = await client.startSignIn();
    await platform.initReceived.future;

    final headers = platform.initHeaders;
    expect(headers['content-type'], contains('application/json'));
    expect(headers['x-client-bundle-id'], isEmpty);
    expect(headers['x-client-platform'], 'desktop-win');
    expect(headers['x-client-version'], '0.4.0-rc.1');
    expect(headers['x-client-version'], deepSeekHarnessVersion);
    expect(headers['x-client-locale'], anyOf('zh_CN', 'en_US'));
    expect(int.tryParse(headers['x-client-timezone-offset'] ?? ''), isNotNull);
    expect(headers['user-agent'] ?? '', isNot(contains('DeepSeekGridNova')));

    final body = platform.initBody;
    expect(body['code_challenge_method'], 'S256');
    expect(body['code_challenge'], matches(RegExp(r'^[A-Za-z0-9_-]{43}$')));
    expect(body['state'], matches(RegExp(r'^[A-Za-z0-9_-]{43}$')));
    expect(body['login_source'], 'desktop');
    expect(body['locale'], anyOf('zh_CN', 'en_US'));
    final redirect = Uri.parse(body['redirect_uri'] as String);
    expect(redirect.scheme, 'http');
    expect(redirect.host, '127.0.0.1');
    expect(redirect.hasPort, isTrue);
    expect(redirect.port, greaterThan(0));
    expect(redirect.path, '/oauth/callback');
    expect(
      attempt.authorizeUrl.toString(),
      startsWith('${platform.origin}/dsh/authorize'),
    );
    expect(attempt.authorizeUrl.queryParameters['authorize_id'], 'test-id');

    final callback = await _getCallback(
      platform.redirectUri!,
      state: platform.state,
    );
    expect(callback.$1, HttpStatus.found);
    expect(
      callback.$2,
      '${platform.origin}/dsh/authorized?done=1&login_source=desktop',
    );

    final session = await attempt.future;
    expect(session.token, 'dsh_test_token');
    expect(session.issuer, platform.origin);
    expect(session.name, '测试账号');
    expect((await store.read())?.token, 'dsh_test_token');

    final exchange = platform.exchangeBody;
    expect(exchange['code'], 'test-code');
    expect(exchange['redirect_uri'], body['redirect_uri']);
    final verifier = exchange['code_verifier'] as String;
    final computed = base64Url
        .encode(crypto.sha256.convert(utf8.encode(verifier)).bytes)
        .replaceAll('=', '');
    expect(computed, platform.challenge);
    expect(
      exchange['device_id'],
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      ),
    );
    expect(exchange['device_model'], isNotEmpty);
    expect(exchange['os_version'], isNotEmpty);
    expect(platform.exchangeHeaders['x-client-bundle-id'], isEmpty);
    expect(platform.exchangeHeaders['x-client-platform'], 'desktop-win');
    expect(platform.exchangeHeaders['x-client-version'], '0.4.0-rc.1');
    expect(
      platform.exchangeHeaders['content-type'],
      contains('application/json'),
    );
    expect(platform.initBodyList, hasLength(1));
    expect(
      platform.paths.where((path) => path.contains('auth_cancel')),
      isEmpty,
    );
  });

  test('回调 state 不匹配返回 400，重复回调返回 410', () async {
    final platform = await _startPlatform();
    final store = MemoryDeepSeekAccountStore();
    final client = _clientFor(platform, store);
    final attempt = await client.startSignIn();
    await platform.initReceived.future;

    final bad = await _getCallback(platform.redirectUri!, state: 'wrong-state');
    expect(bad.$1, HttpStatus.badRequest);

    final first = _getCallback(platform.redirectUri!, state: platform.state);
    final second = _getCallback(platform.redirectUri!, state: platform.state);
    final statuses = (await Future.wait([
      first,
      second,
    ])).map((result) => result.$1).toList()..sort();
    expect(statuses, [HttpStatus.found, HttpStatus.gone]);
    expect((await attempt.future).token, 'dsh_test_token');
  });

  test('取消登录是纯本地行为：返回 CANCELLED、不调用 auth_cancel、回环端口关闭', () async {
    final platform = await _startPlatform();
    final store = MemoryDeepSeekAccountStore();
    final client = _clientFor(platform, store);
    final attempt = await client.startSignIn();
    await platform.initReceived.future;
    final callbackPort = Uri.parse(platform.redirectUri!).port;

    await attempt.cancel();
    await expectLater(
      attempt.future,
      _throwsAccountCode('DEEPSEEK_ACCOUNT_CANCELLED'),
    );
    expect(await _isPortClosed(callbackPort), isTrue);
    expect(
      platform.paths.where((path) => path.contains('auth_cancel')),
      isEmpty,
    );
    expect(await store.read(), isNull);
  });

  test('dsh_mock_ 假 token 被拒绝为 PROTOCOL 且不写入存储', () async {
    final platform = await _startPlatform();
    platform.exchangeToken = 'dsh_mock_1234';
    final store = MemoryDeepSeekAccountStore();
    final client = _clientFor(platform, store);
    final attempt = await client.startSignIn();
    await platform.initReceived.future;

    final callback = await _getCallback(
      platform.redirectUri!,
      state: platform.state,
    );
    expect(callback.$1, HttpStatus.ok);
    await expectLater(
      attempt.future,
      _throwsAccountCode('DEEPSEEK_ACCOUNT_PROTOCOL'),
    );
    expect(await store.read(), isNull);
  });

  test('auth_init 被 429 限流后退避重试一次，连续限流不再重试', () async {
    final platform = await _startPlatform();
    platform.rateLimitTimes = 1;
    final client = _clientFor(
      platform,
      MemoryDeepSeekAccountStore(),
      rateLimitRetryDelay: const Duration(milliseconds: 10),
    );
    final attempt = await client.startSignIn();
    await platform.initReceived.future;
    expect(platform.initHeadersList, hasLength(2));
    await attempt.cancel();
    await expectLater(
      attempt.future,
      _throwsAccountCode('DEEPSEEK_ACCOUNT_CANCELLED'),
    );

    final limited = await _startPlatform();
    limited.rateLimitTimes = 5;
    final limitedClient = _clientFor(
      limited,
      MemoryDeepSeekAccountStore(),
      rateLimitRetryDelay: const Duration(milliseconds: 10),
    );
    await expectLater(
      limitedClient.startSignIn(),
      _throwsAccountCode('DEEPSEEK_ACCOUNT_RATE_LIMITED'),
    );
    expect(limited.initHeadersList, hasLength(2));
  });

  test('HTTP 401 与业务码 40003 都映射为 DEEPSEEK_ACCOUNT_EXPIRED', () async {
    final platform = await _startPlatform();
    final store = MemoryDeepSeekAccountStore();
    final client = _clientFor(platform, store);

    platform.profileStatus = 401;
    await expectLater(
      client.fetchProfile('expired-token'),
      _throwsAccountCode('DEEPSEEK_ACCOUNT_EXPIRED'),
    );

    platform.profileStatus = 200;
    platform.code40003Times = 1;
    await expectLater(
      client.fetchProfile('expired-token'),
      throwsA(
        isA<AgentException>().having(
          (e) => isDeepSeekAccountAuthError(e),
          'auth error',
          isTrue,
        ),
      ),
    );

    platform.profileBizCode = 40003;
    await expectLater(
      client.fetchProfile('expired-token'),
      _throwsAccountCode('DEEPSEEK_ACCOUNT_EXPIRED'),
    );
  });

  test('signOut 先删本地凭据再尽力退出，远端失败不阻断登出', () async {
    final platform = await _startPlatform();
    platform.logoutStatus = 500;
    final store = MemoryDeepSeekAccountStore();
    await store.write(
      DeepSeekAccountSession(token: 'dsh_test_token', issuer: platform.origin),
    );
    final client = _clientFor(platform, store);

    await client.signOut();

    expect(await store.read(), isNull);
    expect(platform.paths.contains('POST /auth-api/v0/users/logout'), isTrue);
    expect(
      platform.logoutHeaders[deepSeekAccountTokenHeader],
      'dsh_test_token',
    );
    expect(platform.logoutHeaders['x-client-version'], '0.4.0-rc.1');
  });

  test('fetchProfile 解析资料，非鉴权失败时返回 null', () async {
    final platform = await _startPlatform();
    final client = _clientFor(platform, MemoryDeepSeekAccountStore());

    final profile = await client.fetchProfile('dsh_test_token');
    expect(profile?.id, 'user-1');
    expect(profile?.name, '测试账号');
    expect(profile?.contact, 'test@example.com');
    expect(
      platform.profileHeaders[deepSeekAccountTokenHeader],
      'dsh_test_token',
    );
    expect(platform.profileHeaders['x-client-platform'], 'desktop-win');
    expect(platform.paths.contains('GET /auth-api/v0/users/current'), isTrue);

    platform.profileStatus = 500;
    expect(await client.fetchProfile('dsh_test_token'), isNull);

    platform.profileStatus = 200;
    platform.profileBizCode = 1;
    expect(await client.fetchProfile('dsh_test_token'), isNull);
  });

  test('fetchBalance 解析余额字段，字段缺失或非 2xx 返回 null，401 抛 EXPIRED', () async {
    final platform = await _startPlatform();
    final client = _clientFor(platform, MemoryDeepSeekAccountStore());

    final balance = await client.fetchBalance('dsh_test_token');
    expect(balance?.currency, 'CNY');
    expect(balance?.total, '110.00');
    expect(balance?.granted, '10.00');
    expect(balance?.toppedUp, '100.00');
    expect(
      platform.balanceHeaders[deepSeekAccountTokenHeader],
      'dsh_test_token',
    );
    expect(
      platform.paths.contains('GET /api/v0/users/get_user_summary'),
      isTrue,
    );

    platform.balanceUseEnvelope = false;
    platform.balancePayload = const {
      'currency': 'USD',
      'total_balance': '9.90',
    };
    final flat = await client.fetchBalance('dsh_test_token');
    expect(flat?.currency, 'USD');
    expect(flat?.total, '9.90');
    expect(flat?.granted, isNull);

    platform.balancePayload = const {'unexpected': 'field'};
    expect(await client.fetchBalance('dsh_test_token'), isNull);

    platform.balancePayload = const {'total_balance': '1.00'};
    platform.balanceStatus = 500;
    expect(await client.fetchBalance('dsh_test_token'), isNull);

    platform.balanceStatus = 401;
    await expectLater(
      client.fetchBalance('dsh_test_token'),
      _throwsAccountCode('DEEPSEEK_ACCOUNT_EXPIRED'),
    );
  });

  test('非 2xx 映射为 NETWORK，连接失败映射为 NO_RESPONSE', () async {
    final platform = await _startPlatform();
    platform.modelsStatus = 503;
    final client = _clientFor(platform, MemoryDeepSeekAccountStore());
    await expectLater(
      client.listModels('dsh_test_token'),
      _throwsAccountCode('DEEPSEEK_ACCOUNT_NETWORK'),
    );

    final probe = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final deadPort = probe.port;
    await probe.close(force: true);
    final deadClient = DeepSeekAccountClient(
      store: MemoryDeepSeekAccountStore(),
      platformOrigin: Uri.parse('http://127.0.0.1:$deadPort'),
      inferenceOrigin: Uri.parse('http://127.0.0.1:$deadPort'),
      allowLoopbackHttp: true,
    );
    await expectLater(
      deadClient.listModels('dsh_test_token'),
      _throwsAccountCode('DEEPSEEK_ACCOUNT_NO_RESPONSE'),
    );
  });

  test('账号 token 只发往官方推理来源，模型请求带 x-dsh-auth-token', () async {
    final platform = await _startPlatform();
    final store = MemoryDeepSeekAccountStore();
    await store.write(
      DeepSeekAccountSession(token: 'dsh_test_token', issuer: platform.origin),
    );
    final client = _clientFor(platform, store);
    final headers = await client.headersFor(
      AgentProvider.deepseek,
      Uri.parse('${platform.origin}/anthropic/v1/messages'),
    );
    expect(headers?[deepSeekAccountTokenHeader], 'dsh_test_token');
    expect(headers?.containsKey('Authorization'), isFalse);

    final models = await client.listModels('dsh_test_token');
    expect(models, ['deepseek-flash', 'deepseek-v4-pro']);

    final officialStore = MemoryDeepSeekAccountStore();
    await officialStore.write(
      const DeepSeekAccountSession(
        token: 'dsh_test_token',
        issuer: deepSeekPlatformOrigin,
      ),
    );
    final officialClient = DeepSeekAccountClient(store: officialStore);
    final transport = _CaptureTransport();
    const adapter = AnthropicMessagesAdapter(
      baseUrl: 'https://api.deepseek.com/anthropic/v1/messages',
      provider: AgentProvider.deepseek,
      deepSeekThinking: true,
      deepSeekReasoningEffort: 'high',
    );
    final outgoing = ProviderAgentClient(
      adapter: adapter,
      transport: transport,
      keys: const _EmptyKeys(),
      authHeaders: DeepSeekAccountAuthHeaders(
        client: officialClient,
        endpoint: Uri.parse('https://api.deepseek.com/anthropic/v1/messages'),
      ),
    );
    final response = await outgoing.complete(
      AgentModelRequest(
        config: const AgentConfig(
          provider: AgentProvider.deepseek,
          model: 'deepseek-flash',
        ),
        messages: const [AgentUserMessage('你好')],
        tools: const [],
      ),
    );
    expect(response.text, '账号可用');
    expect(transport.request!.headers['x-dsh-auth-token'], 'dsh_test_token');
    expect(transport.request!.headers.containsKey('x-api-key'), isFalse);
    expect(transport.request!.headers.containsKey('Authorization'), isFalse);
    expect(transport.request!.body['thinking'], {'type': 'enabled'});
    expect(transport.request!.body['output_config'], {'effort': 'high'});
    expect(
      redactProviderError(
        'HTTP 401: x-dsh-auth-token: dsh_test_token',
        'dsh_test_token',
      ),
      isNot(contains('dsh_test_token')),
    );

    final scoped = DeepSeekAccountAuthHeaders(
      client: officialClient,
      endpoint: Uri.parse('https://api.deepseek.com/anthropic/v1/messages'),
    );
    expect(
      await scoped.headersFor(
        AgentProvider.deepseek,
        Uri.parse('https://example.invalid/v1/messages'),
      ),
      isNull,
    );
    final thirdParty = _CaptureTransport();
    final thirdPartyClient = ProviderAgentClient(
      adapter: const OpenAiChatAdapter(
        baseUrl: 'https://example.invalid/v1/chat/completions',
        provider: AgentProvider.deepseek,
      ),
      transport: thirdParty,
      keys: MemoryAgentApiKeyProvider(const {
        AgentProvider.deepseek: 'sk-third-party',
      }),
      authHeaders: scoped,
    );
    await thirdPartyClient.complete(
      AgentModelRequest(
        config: const AgentConfig(
          provider: AgentProvider.deepseek,
          model: 'deepseek-flash',
        ),
        messages: const [AgentUserMessage('你好')],
        tools: const [],
      ),
    );
    expect(
      thirdParty.request!.headers['Authorization'],
      'Bearer sk-third-party',
    );
    expect(
      thirdParty.request!.headers.containsKey('x-dsh-auth-token'),
      isFalse,
    );
  });
}

class _EmptyKeys implements AgentApiKeyProvider {
  const _EmptyKeys();
  @override
  Future<String?> keyFor(AgentProvider provider) async => null;
}
