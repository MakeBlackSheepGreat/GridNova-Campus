import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/agent/agent_http_transport.dart';
import 'package:gridnova_campus/plugins/agent/agent_providers.dart';
import 'package:gridnova_campus/plugins/agent/agent_types.dart';

Matcher _transportFails(String code) =>
    throwsA(isA<AgentException>().having((e) => e.code, 'code', code));

void main() {
  late HttpServer server;
  late IoAgentHttpTransport transport;

  Future<void> start(Future<void> Function(HttpRequest request) handler) async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      try {
        await handler(request);
      } catch (_) {
        // 客户端超时/关闭后的临时连接异常不影响服务端收尾。
      }
    });
    transport = IoAgentHttpTransport(
      timeout: const Duration(seconds: 2),
      allowInsecureLoopback: true,
    );
  }

  Uri local(String path) => Uri.parse('http://127.0.0.1:${server.port}$path');

  tearDown(() async {
    transport.close();
    await server.close(force: true);
  });

  test(
    '真实本地 HTTP 回环经 ProviderAgentClient 完成 OpenAI 响应解析，认证头正确且正文不含 key',
    () async {
      String? authorization;
      Map<String, Object?>? receivedBody;
      await start((request) async {
        authorization = request.headers.value('authorization');
        receivedBody =
            (jsonDecode(await utf8.decoder.bind(request).join()) as Map)
                .cast<String, Object?>();
        request.response.statusCode = 200;
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'pong'},
                'finish_reason': 'stop',
              },
            ],
            'usage': {'prompt_tokens': 3, 'completion_tokens': 2},
          }),
        );
        await request.response.close();
      });
      const key = 'sk-synthetic-local-transport-12345';
      final client = ProviderAgentClient(
        adapter: OpenAiChatAdapter(
          baseUrl: local('/v1/chat/completions').toString(),
        ),
        transport: transport,
        keys: MemoryAgentApiKeyProvider(const {AgentProvider.openai: key}),
      );
      final response = await client.complete(
        const AgentModelRequest(
          config: AgentConfig(
            provider: AgentProvider.openai,
            model: 'synthetic',
          ),
          messages: [AgentUserMessage('hello')],
          tools: [],
        ),
      );
      expect(response.text, 'pong');
      expect(response.usage.inputTokens, 3);
      expect(response.usage.outputTokens, 2);
      expect(authorization, 'Bearer $key');
      expect(receivedBody!['model'], 'synthetic');
      expect(jsonEncode(receivedBody), isNot(contains(key)));
      transport.close();
      await expectLater(
        transport.send(
          AgentApiRequest(uri: local('/'), headers: const {}, body: const {}),
        ),
        throwsA(isA<AgentException>()),
      );
    },
  );

  test('仅 HTTPS；明文仅显式允许的回环测试；拦截凭据、片段、头注入和逐跳头', () async {
    await start((request) async {
      request.response.write('{}');
      await request.response.close();
    });
    for (final uri in [
      Uri.parse('http://example.com/v1'),
      Uri.parse('https://user:pass@api.example.com/v1'),
      Uri.parse('https://api.example.com/v1#frag'),
    ]) {
      await expectLater(
        transport.send(
          AgentApiRequest(uri: uri, headers: const {}, body: const {}),
        ),
        _transportFails('AGENT_TRANSPORT_ENDPOINT_REJECTED'),
      );
    }
    final strict = IoAgentHttpTransport(timeout: const Duration(seconds: 1));
    addTearDown(strict.close);
    await expectLater(
      strict.send(
        AgentApiRequest(uri: local('/'), headers: const {}, body: const {}),
      ),
      _transportFails('AGENT_TRANSPORT_ENDPOINT_REJECTED'),
    );
    for (final headers in [
      {'X-Bad': 'ok\r\nInjected: 1'},
      {'Host': 'evil.example'},
      {'Connection': 'upgrade'},
      {'authorization': 'ok\nbad'},
    ]) {
      await expectLater(
        transport.send(
          AgentApiRequest(uri: local('/'), headers: headers, body: const {}),
        ),
        _transportFails('AGENT_TRANSPORT_HEADER_INVALID'),
      );
    }
  });

  test('不跟随 3xx 重定向，目标路径没有第二次请求', () async {
    var targetHits = 0;
    await start((request) async {
      if (request.uri.path == '/redirect') {
        request.response.statusCode = 302;
        request.response.headers.set('location', '/target');
        request.response.write('{"redirect":true}');
      } else {
        targetHits++;
        request.response.write('{"secret":"must-not-fetch"}');
      }
      await request.response.close();
    });
    final response = await transport.send(
      AgentApiRequest(
        uri: local('/redirect'),
        headers: const {'Authorization': 'Bearer synthetic'},
        body: const {'x': 1},
      ),
    );
    expect(response.statusCode, 302);
    expect(response.body['redirect'], isTrue);
    expect(targetHits, 0);
  });

  test('慢响应超时；响应超限与畸形 JSON 返回固定错误且不包含响应正文', () async {
    await start((request) async {
      if (request.uri.path == '/slow') {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        request.response.write('{}');
      } else if (request.uri.path == '/large') {
        request.response.write(jsonEncode({'blob': 'X' * 2000}));
      } else if (request.uri.path == '/notjson') {
        request.response.write('secret-raw-not-json');
      } else {
        request.response.write('[]');
      }
      await request.response.close();
    });
    final fast = IoAgentHttpTransport(
      timeout: const Duration(milliseconds: 40),
      maxResponseBytes: 128,
      allowInsecureLoopback: true,
    );
    addTearDown(fast.close);
    await expectLater(
      fast.send(
        AgentApiRequest(uri: local('/slow'), headers: const {}, body: const {}),
      ),
      _transportFails('AGENT_TRANSPORT_TIMEOUT'),
    );
    await expectLater(
      fast.send(
        AgentApiRequest(
          uri: local('/large'),
          headers: const {},
          body: const {},
        ),
      ),
      _transportFails('AGENT_TRANSPORT_RESPONSE_TOO_LARGE'),
    );
    await expectLater(
      fast.send(
        AgentApiRequest(
          uri: local('/notjson'),
          headers: const {},
          body: const {},
        ),
      ),
      _transportFails('AGENT_TRANSPORT_RESPONSE_INVALID'),
    );
    await expectLater(
      fast.send(
        AgentApiRequest(uri: local('/list'), headers: const {}, body: const {}),
      ),
      _transportFails('AGENT_TRANSPORT_RESPONSE_INVALID'),
    );
  });

  test('Anthropic Messages 经同一传输完成回环请求，x-api-key 仅入请求头且响应/用量正确解析', () async {
    String? apiKeyHeader;
    String? versionHeader;
    String? authorization;
    Map<String, Object?>? receivedBody;
    await start((request) async {
      apiKeyHeader = request.headers.value('x-api-key');
      versionHeader = request.headers.value('anthropic-version');
      authorization = request.headers.value('authorization');
      receivedBody =
          (jsonDecode(await utf8.decoder.bind(request).join()) as Map)
              .cast<String, Object?>();
      request.response.statusCode = 200;
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'content': [
            {'type': 'text', 'text': 'claude-pong'},
          ],
          'usage': {'input_tokens': 4, 'output_tokens': 2},
          'stop_reason': 'end_turn',
        }),
      );
      await request.response.close();
    });
    const key = 'sk-ant-synthetic-loopback-key-12345';
    final client = ProviderAgentClient(
      adapter: AnthropicMessagesAdapter(
        baseUrl: local('/v1/messages').toString(),
      ),
      transport: transport,
      keys: MemoryAgentApiKeyProvider(const {AgentProvider.anthropic: key}),
    );
    final response = await client.complete(
      const AgentModelRequest(
        config: AgentConfig(
          provider: AgentProvider.anthropic,
          model: 'claude-synthetic',
          systemPrompt: '宿主固定规则',
        ),
        messages: [AgentUserMessage('hello')],
        tools: [],
      ),
    );
    expect(response.text, 'claude-pong');
    expect(response.stopReason, 'end_turn');
    expect(response.usage.inputTokens, 4);
    expect(response.usage.outputTokens, 2);
    expect(apiKeyHeader, key);
    expect(versionHeader, '2023-06-01');
    expect(authorization, isNull);
    expect(receivedBody!['model'], 'claude-synthetic');
    expect(receivedBody!['system'], '宿主固定规则');
    expect(receivedBody!['max_tokens'], greaterThan(0));
    expect(jsonEncode(receivedBody), isNot(contains(key)));
  });
}
