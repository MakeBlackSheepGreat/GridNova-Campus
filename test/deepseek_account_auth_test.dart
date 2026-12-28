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

class _FakePlatform {
  late HttpServer server;
  String? redirectUri;
  String? state;
  String? challenge;
  int? initStatusCode;
  final List<String> paths = [];
  final Map<String, Object?> exchangeBody = {};
  final Map<String, String> initHeaders = {};
  final Map<String, String> exchangeHeaders = {};
  final Map<String, Object?> initBody = {};
  bool exchangeRejects = false;
  final Completer<void> initReceived = Completer<void>();

  static void _captureHeaders(HttpHeaders headers, Map<String, String> target) {
    headers.forEach((name, values) {
      target[name.toLowerCase()] = values.join(',');
    });
  }

  String get origin => 'http://127.0.0.1:${server.port}';

  Future<void> start() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      paths.add('${request.method} ${request.uri.path}');
      final body = request.method == 'POST'
          ? await utf8.decoder.bind(request).join()
          : '';
      final json = body.isEmpty
          ? <String, Object?>{}
          : (jsonDecode(body) as Map).cast<String, Object?>();
      switch (request.uri.path) {
        case '/auth-api/v0/dsh/auth_init':
          _captureHeaders(request.headers, initHeaders);
          initBody.addAll(json);
          state = json['state'] as String?;
          redirectUri = json['redirect_uri'] as String?;
          challenge = json['code_challenge'] as String?;
          if (!initReceived.isCompleted) initReceived.complete();
          _json(request.response, {
            'code': 0,
            'data': {
              'biz_code': 0,
              'biz_data': {
                'authorize_url': '$origin/dsh/authorize?authorize_id=test-id',
                'authorize_id': 'test-id',
                'expires_in': 60,
              },
            },
          });
        case '/auth-api/v0/dsh/auth_exchange':
          _captureHeaders(request.headers, exchangeHeaders);
          exchangeBody
            ..clear()
            ..addAll(json);
          if (exchangeRejects) {
            _json(request.response, {
              'code': 0,
              'data': {'biz_code': 1, 'biz_data': null},
            });
            return;
          }
          final verifier = json['code_verifier'] as String? ?? '';
          final expected = base64Url
              .encode(crypto.sha256.convert(utf8.encode(verifier)).bytes)
              .replaceAll('=', '');
          if (expected != challenge) {
            _json(request.response, {
              'code': 0,
              'data': {'biz_code': 2, 'biz_data': null},
            });
            return;
          }
          _json(request.response, {
            'code': 0,
            'data': {
              'biz_code': 0,
              'biz_data': {
                'token': 'dsh_test_token',
                'authorized_url': '$origin/dsh/authorized?done=1',
                'user': {
                  'id': 'user-1',
                  'email': 'test@example.com',
                  'id_profile': {'name': '测试账号', 'picture': null},
                },
              },
            },
          });
        case '/auth-api/v0/dsh/auth_cancel':
          _json(request.response, {
            'code': 0,
            'data': {'biz_code': 0, 'biz_data': <String, Object?>{}},
          });
        case '/auth-api/v0/users/current':
          _json(request.response, {
            'code': 0,
            'data': {
              'biz_code': 0,
              'biz_data': {
                'id': 'user-1',
                'email': 'test@example.com',
                'id_profile': {'name': '测试账号', 'picture': null},
              },
            },
          });
        case '/auth-api/v0/users/logout':
          _json(request.response, {
            'code': 0,
            'data': {'biz_code': 0, 'biz_data': <String, Object?>{}},
          });
        case '/models':
          _json(request.response, {
            'data': [
              {'id': 'deepseek-flash'},
              {'id': 'deepseek-v4-pro'},
            ],
          });
        default:
          request.response.statusCode = 404;
          await request.response.close();
      }
    });
  }

  void _json(HttpResponse response, Object body) {
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(body));
    response.close();
  }
}

Future<(int, String?)> _getCallback(String redirectUri, String state) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(
      Uri.parse('$redirectUri?code=test-code&state=$state'),
    );
    request.followRedirects = false;
    final response = await request.close();
    final location = response.headers.value(HttpHeaders.locationHeader);
    await response.drain<void>();
    return (response.statusCode, location);
  } finally {
    client.close(force: true);
  }
}

void main() {
  test('账号登录完成 PKCE 授权、回调跳转与加密存储，模型请求携带 x-dsh-auth-token', () async {
    final platform = _FakePlatform();
    await platform.start();
    addTearDown(() => platform.server.close(force: true));
    final store = MemoryDeepSeekAccountStore();
    final client = DeepSeekAccountClient(
      store: store,
      platformOrigin: Uri.parse(platform.origin),
      inferenceOrigin: Uri.parse(platform.origin),
      allowLoopbackHttp: true,
      clientPlatform: 'desktop-win',
    );
    final attempt = await client.startSignIn();
    expect(
      attempt.authorizeUrl.toString(),
      startsWith('${platform.origin}/dsh/authorize'),
    );
    expect(attempt.authorizeUrl.queryParameters['authorize_id'], 'test-id');
    await platform.initReceived.future;
    final callback = await _getCallback(platform.redirectUri!, platform.state!);
    expect(callback.$1, HttpStatus.found);
    expect(
      callback.$2,
      '${platform.origin}/dsh/authorized?done=1&login_source=desktop',
    );
    final session = await attempt.future;
    expect(session.token, 'dsh_test_token');
    expect(session.issuer, platform.origin);
    expect(session.name, '测试账号');
    expect(platform.exchangeBody['code'], 'test-code');
    expect(platform.exchangeBody['redirect_uri'], platform.redirectUri);
    expect(platform.exchangeBody['device_id'], isNotEmpty);
    expect(platform.initBody['code_challenge_method'], 'S256');
    expect(platform.initBody['locale'], isNotEmpty);
    expect(platform.initBody['login_source'], 'desktop');
    expect(platform.initHeaders['x-client-platform'], 'desktop-win');
    expect(platform.initHeaders['x-client-version'], isNotEmpty);
    expect(platform.initHeaders['x-client-locale'], isNotEmpty);
    expect(platform.initHeaders['x-client-timezone-offset'], isNotNull);
    expect(platform.exchangeBody['device_model'], isNotEmpty);
    expect(platform.exchangeBody['os_version'], isNotEmpty);
    expect(platform.exchangeHeaders['x-client-platform'], 'desktop-win');

    final stored = await store.read();
    expect(stored?.token, 'dsh_test_token');
    final headers = await client.headersFor(
      AgentProvider.deepseek,
      Uri.parse('${platform.origin}/anthropic/v1/messages'),
    );
    expect(headers?[deepSeekAccountTokenHeader], 'dsh_test_token');
    expect(headers?.containsKey('Authorization'), isFalse);

    final transport = _CaptureTransport();
    final officialStore = MemoryDeepSeekAccountStore();
    await officialStore.write(
      const DeepSeekAccountSession(
        token: 'dsh_test_token',
        issuer: deepSeekPlatformOrigin,
      ),
    );
    final officialClient = DeepSeekAccountClient(store: officialStore);
    const adapter = AnthropicMessagesAdapter(
      baseUrl: 'https://api.deepseek.com/anthropic/v1/messages',
      provider: AgentProvider.deepseek,
      deepSeekThinking: true,
      deepSeekReasoningEffort: 'high',
    );
    final modelRequest = AgentModelRequest(
      config: const AgentConfig(
        provider: AgentProvider.deepseek,
        model: 'deepseek-flash',
      ),
      messages: const [AgentUserMessage('你好')],
      tools: const [],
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
    final response = await outgoing.complete(modelRequest);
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
    final chatHeaders =
        await DeepSeekAccountAuthHeaders(
          client: officialClient,
          endpoint: Uri.parse('https://api.deepseek.com/chat/completions'),
        ).headersFor(
          AgentProvider.deepseek,
          Uri.parse('https://api.deepseek.com/chat/completions'),
        );
    expect(chatHeaders?[deepSeekAccountTokenHeader], 'dsh_test_token');

    final models = await client.listModels('dsh_test_token');
    expect(models, ['deepseek-flash', 'deepseek-v4-pro']);
    final profile = await client.fetchProfile('dsh_test_token');
    expect(profile?.name, '测试账号');
    await client.signOut();
    expect(await store.read(), isNull);
    expect(platform.paths.contains('POST /auth-api/v0/users/logout'), isTrue);
  });

  test('拒绝的 state 不会兑换授权，账号登录取消会终止等待并清理本地回调端口', () async {
    final platform = _FakePlatform();
    await platform.start();
    addTearDown(() => platform.server.close(force: true));
    final store = MemoryDeepSeekAccountStore();
    final client = DeepSeekAccountClient(
      store: store,
      platformOrigin: Uri.parse(platform.origin),
      inferenceOrigin: Uri.parse(platform.origin),
      allowLoopbackHttp: true,
      clientPlatform: 'desktop-win',
    );
    final attempt = await client.startSignIn();
    await platform.initReceived.future;
    final bad = await _getCallback(platform.redirectUri!, 'wrong-state');
    expect(bad.$1, HttpStatus.badRequest);
    await attempt.cancel();
    await expectLater(
      attempt.future,
      throwsA(
        isA<AgentException>().having(
          (e) => e.code,
          'code',
          'DEEPSEEK_ACCOUNT_CANCELLED',
        ),
      ),
    );
    expect(await store.read(), isNull);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(
      platform.paths.contains('POST /auth-api/v0/dsh/auth_cancel'),
      isTrue,
    );
  });

  test('平台业务码 40003 被识别为账号 token 失效', () async {
    final fake = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => fake.close(force: true));
    fake.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({'code': 40003, 'msg': 'Authorization Failed'}),
      );
      await request.response.close();
    });
    final client = DeepSeekAccountClient(
      store: MemoryDeepSeekAccountStore(),
      platformOrigin: Uri.parse('http://127.0.0.1:${fake.port}'),
      inferenceOrigin: Uri.parse('http://127.0.0.1:${fake.port}'),
      allowLoopbackHttp: true,
    );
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
  });

  test('外部主机不回退账号 token，仍使用 API Key 鉴权头', () async {
    final store = MemoryDeepSeekAccountStore();
    await store.write(
      const DeepSeekAccountSession(
        token: 'dsh_test_token',
        issuer: deepSeekPlatformOrigin,
      ),
    );
    final account = DeepSeekAccountClient(store: store);
    final scoped = DeepSeekAccountAuthHeaders(
      client: account,
      endpoint: Uri.parse(deepSeekAccountMessagesEndpoint),
    );
    expect(
      await scoped.headersFor(
        AgentProvider.deepseek,
        Uri.parse(deepSeekAccountMessagesEndpoint),
      ),
      containsPair(deepSeekAccountTokenHeader, 'dsh_test_token'),
    );
    expect(
      await scoped.headersFor(
        AgentProvider.deepseek,
        Uri.parse('https://example.invalid/v1/messages'),
      ),
      isNull,
    );
    final transport = _CaptureTransport();
    final client = ProviderAgentClient(
      adapter: const OpenAiChatAdapter(
        baseUrl: 'https://example.invalid/v1/chat/completions',
        provider: AgentProvider.deepseek,
      ),
      transport: transport,
      keys: MemoryAgentApiKeyProvider(const {
        AgentProvider.deepseek: 'sk-third-party',
      }),
      authHeaders: scoped,
    );
    await client.complete(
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
      transport.request!.headers['Authorization'],
      'Bearer sk-third-party',
    );
    expect(transport.request!.headers.containsKey('x-dsh-auth-token'), isFalse);
  });
}

class _EmptyKeys implements AgentApiKeyProvider {
  const _EmptyKeys();
  @override
  Future<String?> keyFor(AgentProvider provider) async => null;
}
