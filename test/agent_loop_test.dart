import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/agent/agent_loop.dart';
import 'package:gridnova_campus/plugins/agent/agent_providers.dart';
import 'package:gridnova_campus/plugins/agent/agent_types.dart';

class _FakeTransport implements AgentHttpTransport {
  _FakeTransport(this.responses);
  final List<AgentApiResponse> responses;
  final List<AgentApiRequest> requests = [];
  bool throwError = false;
  Object? error;

  @override
  Future<AgentApiResponse> send(AgentApiRequest request) async {
    requests.add(request);
    if (throwError) throw error ?? StateError('transport failed');
    return responses.removeAt(0);
  }
}

class _DemoTool implements ReadOnlyAgentTool {
  _DemoTool(this.name, this.callback);
  final String name;
  final Future<Object?> Function(Map<String, Object?> arguments) callback;
  final List<Map<String, Object?>> calls = [];

  @override
  AgentToolDefinition get definition => AgentToolDefinition(
    name: name,
    description: 'synthetic read-only demo tool',
    inputSchema: const {
      'type': 'object',
      'properties': {
        'city': {'type': 'string'},
      },
    },
  );

  @override
  Future<Object?> call(Map<String, Object?> arguments) async {
    calls.add(arguments);
    return callback(arguments);
  }
}

class _ScriptedModel implements AgentModelClient {
  _ScriptedModel(this.handler);
  final Future<AgentModelResponse> Function(AgentModelRequest request) handler;
  int calls = 0;
  int cancelled = 0;

  @override
  Future<AgentModelResponse> complete(AgentModelRequest request) {
    calls++;
    return handler(request);
  }
}

AgentConfig _config(
  AgentProvider provider, {
  AgentBudget budget = const AgentBudget(),
  String systemPrompt = '你是只读插件设计助手。',
}) => AgentConfig(
  provider: provider,
  model: provider == AgentProvider.openai ? 'gpt-test' : 'claude-test',
  systemPrompt: systemPrompt,
  budget: budget,
  maxOutputTokens: 256,
);

void main() {
  group('P6 提供商协议与密钥边界', () {
    test('OpenAI 工具调用往返：规范化工具消息、用量与事件，API Key 只进入请求头', () async {
      const key = 'sk-test-openai-secret';
      final transport = _FakeTransport([
        const AgentApiResponse(
          statusCode: 200,
          body: {
            'choices': [
              {
                'message': {
                  'role': 'assistant',
                  'content': null,
                  'tool_calls': [
                    {
                      'id': 'call_1',
                      'type': 'function',
                      'function': {
                        'name': 'demo.weather',
                        'arguments': '{"city":"绵阳"}',
                      },
                    },
                  ],
                },
                'finish_reason': 'tool_calls',
              },
            ],
            'usage': {'prompt_tokens': 10, 'completion_tokens': 5},
          },
        ),
        const AgentApiResponse(
          statusCode: 200,
          body: {
            'choices': [
              {
                'message': {'role': 'assistant', 'content': '查询完成：晴'},
                'finish_reason': 'stop',
              },
            ],
            'usage': {'prompt_tokens': 20, 'completion_tokens': 3},
          },
        ),
      ]);
      final client = ProviderAgentClient(
        adapter: const OpenAiChatAdapter(),
        transport: transport,
        keys: MemoryAgentApiKeyProvider(const {AgentProvider.openai: key}),
      );
      final tool = _DemoTool(
        'demo.weather',
        (args) async => {'forecast': '晴', 'city': args['city']},
      );
      final loop = AgentLoop(
        client: client,
        tools: AgentToolRegistry.fromTools([tool]),
      );
      final events = <AgentEvent>[];
      final result = await loop.run(
        config: _config(AgentProvider.openai),
        userInput: '查询绵阳天气',
        onEvent: events.add,
      );

      expect(result.status, AgentRunStatus.completed);
      expect(result.finalText, '查询完成：晴');
      expect(result.steps, 2);
      expect(result.toolCalls, 1);
      expect(result.usage.inputTokens, 30);
      expect(result.usage.outputTokens, 8);
      expect(tool.calls.single['city'], '绵阳');
      expect(events.map((e) => e.type), [
        AgentEventType.modelRequest,
        AgentEventType.modelResponse,
        AgentEventType.toolResult,
        AgentEventType.modelRequest,
        AgentEventType.modelResponse,
      ]);

      expect(transport.requests, hasLength(2));
      final first = transport.requests.first;
      expect(
        first.uri.toString(),
        'https://api.openai.com/v1/chat/completions',
      );
      expect(first.headers['Authorization'], 'Bearer $key');
      expect(first.headers['Content-Type'], 'application/json');
      expect(first.body['model'], 'gpt-test');
      expect((first.body['messages'] as List).first, {
        'role': 'system',
        'content': '你是只读插件设计助手。',
      });
      expect(
        (first.body['tools'] as List).first['function']['name'],
        'demo.weather',
      );
      expect(
        transport.requests.every(
          (request) => !jsonEncode(request.body).contains(key),
        ),
        isTrue,
      );
      expect(
        jsonEncode(result.messages.map((m) => m.toString()).toList()),
        isNot(contains(key)),
      );
      final secondMessages = transport.requests[1].body['messages'] as List;
      final toolMessage = secondMessages.last as Map;
      expect(toolMessage['role'], 'tool');
      expect(toolMessage['tool_call_id'], 'call_1');
      expect(jsonDecode(toolMessage['content'] as String), {
        'forecast': '晴',
        'city': '绵阳',
      });
    });

    test(
      'Anthropic Messages 工具调用往返：system 独立、tool_use/tool_result 块与用量规范化',
      () async {
        const key = 'sk-ant-test-secret';
        final transport = _FakeTransport([
          const AgentApiResponse(
            statusCode: 200,
            body: {
              'content': [
                {'type': 'text', 'text': '先查询'},
                {
                  'type': 'tool_use',
                  'id': 'toolu_1',
                  'name': 'demo.lookup',
                  'input': {'city': '成都'},
                },
              ],
              'stop_reason': 'tool_use',
              'usage': {'input_tokens': 8, 'output_tokens': 4},
            },
          ),
          const AgentApiResponse(
            statusCode: 200,
            body: {
              'content': [
                {'type': 'text', 'text': '查询完成'},
              ],
              'stop_reason': 'end_turn',
              'usage': {'input_tokens': 12, 'output_tokens': 6},
            },
          ),
        ]);
        final client = ProviderAgentClient(
          adapter: const AnthropicMessagesAdapter(),
          transport: transport,
          keys: MemoryAgentApiKeyProvider(const {AgentProvider.anthropic: key}),
        );
        final tool = _DemoTool(
          'demo.lookup',
          (args) async => {'value': 42, 'city': args['city']},
        );
        final result = await AgentLoop(
          client: client,
          tools: AgentToolRegistry.fromTools([tool]),
        ).run(config: _config(AgentProvider.anthropic), userInput: '查询成都');

        expect(result.status, AgentRunStatus.completed);
        expect(result.finalText, '查询完成');
        expect(result.steps, 2);
        expect(result.toolCalls, 1);
        expect(result.usage.total, 30);
        final first = transport.requests.first;
        expect(first.uri.toString(), 'https://api.anthropic.com/v1/messages');
        expect(first.headers['x-api-key'], key);
        expect(first.headers['anthropic-version'], '2023-06-01');
        expect(first.headers.containsKey('Authorization'), isFalse);
        expect(first.body['system'], '你是只读插件设计助手。');
        expect(first.body['max_tokens'], 256);
        expect((first.body['tools'] as List).first['input_schema'], isA<Map>());
        expect(jsonEncode(first.body), isNot(contains(key)));

        final secondMessages = transport.requests[1].body['messages'] as List;
        expect((secondMessages[1] as Map)['role'], 'assistant');
        expect((secondMessages[1] as Map)['content'], isA<List>());
        final blocks = (secondMessages[1] as Map)['content'] as List;
        expect(blocks.first, {'type': 'text', 'text': '先查询'});
        expect((blocks[1] as Map)['type'], 'tool_use');
        final toolResultMessage = secondMessages.last as Map;
        expect(toolResultMessage['role'], 'user');
        final resultBlock =
            (toolResultMessage['content'] as List).single as Map;
        expect(resultBlock['type'], 'tool_result');
        expect(resultBlock['tool_use_id'], 'toolu_1');
        expect(jsonDecode(resultBlock['content'] as String), {
          'value': 42,
          'city': '成都',
        });
        expect(resultBlock['is_error'], isFalse);
      },
    );

    test('缺少 Key、HTTP 错误与传输异常均脱敏，密钥不回显到错误或请求体', () async {
      final transport = _FakeTransport([
        const AgentApiResponse(statusCode: 200, body: {}),
      ]);
      final missing = ProviderAgentClient(
        adapter: const OpenAiChatAdapter(),
        transport: transport,
        keys: MemoryAgentApiKeyProvider(const {}),
      );
      final request = AgentModelRequest(
        config: _config(AgentProvider.openai),
        messages: const [],
        tools: const [],
      );
      await expectLater(
        missing.complete(request),
        throwsA(
          isA<AgentException>().having(
            (e) => e.code,
            'code',
            'API_KEY_MISSING',
          ),
        ),
      );
      expect(transport.requests, isEmpty);

      const secret = 'sk-secret-that-must-not-leak';
      final rejecting = _FakeTransport([
        const AgentApiResponse(
          statusCode: 401,
          body: {'error': 'invalid token Bearer sk-secret-that-must-not-leak'},
        ),
      ]);
      final client = ProviderAgentClient(
        adapter: const OpenAiChatAdapter(),
        transport: rejecting,
        keys: MemoryAgentApiKeyProvider(const {AgentProvider.openai: secret}),
      );
      await expectLater(
        client.complete(request),
        throwsA(
          isA<AgentException>()
              .having((e) => e.code, 'code', 'PROVIDER_HTTP_401')
              .having(
                (e) => e.message,
                'message',
                allOf(contains('[REDACTED]'), isNot(contains(secret))),
              ),
        ),
      );
      expect(
        jsonEncode(rejecting.requests.single.body),
        isNot(contains(secret)),
      );

      rejecting
        ..throwError = true
        ..error = Exception('socket failure header Bearer $secret');
      rejecting.responses.add(
        const AgentApiResponse(statusCode: 200, body: {}),
      );
      await expectLater(
        client.complete(request),
        throwsA(
          isA<AgentException>()
              .having((e) => e.code, 'code', 'PROVIDER_TRANSPORT_ERROR')
              .having(
                (e) => e.message,
                'message',
                allOf(contains('[REDACTED]'), isNot(contains(secret))),
              ),
        ),
      );

      final wrongProvider = ProviderAgentClient(
        adapter: const AnthropicMessagesAdapter(),
        transport: transport,
        keys: MemoryAgentApiKeyProvider(const {AgentProvider.openai: secret}),
      );
      await expectLater(
        wrongProvider.complete(request),
        throwsA(
          isA<AgentException>().having(
            (e) => e.code,
            'code',
            'PROVIDER_CONFIG_MISMATCH',
          ),
        ),
      );
    });

    test('畸形工具参数与响应结构报确定错误码', () {
      const openai = OpenAiChatAdapter();
      expect(
        () => openai.parseResponse(
          const AgentApiResponse(
            statusCode: 200,
            body: {
              'choices': [
                {
                  'message': {
                    'content': null,
                    'tool_calls': [
                      {
                        'id': 'x',
                        'function': {'name': 'bad', 'arguments': 'not-json'},
                      },
                    ],
                  },
                },
              ],
            },
          ),
        ),
        throwsA(
          isA<AgentException>().having(
            (e) => e.code,
            'code',
            'MODEL_INVALID_TOOL_CALL',
          ),
        ),
      );
      expect(
        () => const AnthropicMessagesAdapter().parseResponse(
          const AgentApiResponse(
            statusCode: 200,
            body: {
              'content': [
                {
                  'type': 'tool_use',
                  'id': 'x',
                  'name': 'bad',
                  'input': 'wrong',
                },
              ],
            },
          ),
        ),
        throwsA(
          isA<AgentException>().having(
            (e) => e.code,
            'code',
            'MODEL_INVALID_TOOL_CALL',
          ),
        ),
      );
      expect(
        () => openai.parseResponse(
          const AgentApiResponse(statusCode: 200, body: {'choices': []}),
        ),
        throwsA(
          isA<AgentException>().having(
            (e) => e.code,
            'code',
            'MODEL_RESPONSE_INVALID',
          ),
        ),
      );
    });
  });

  group('P6 循环预算、只读工具与取消', () {
    test('只读注册表按名字执行；未知/文件类工具名只返回错误结果供模型收尾', () async {
      final lookup = _DemoTool('demo.lookup', (_) async => 'value');
      final model = _ScriptedModel((request) async {
        if (request.messages.whereType<AgentToolResultMessage>().isEmpty) {
          return const AgentModelResponse(
            toolCalls: [
              AgentToolCall(id: 'a', name: 'demo.lookup', arguments: {}),
              AgentToolCall(
                id: 'b',
                name: 'fs.writeFile',
                arguments: {'path': 'x'},
              ),
            ],
          );
        }
        return const AgentModelResponse(text: '已处理可用工具');
      });
      final tools = AgentToolRegistry.fromTools([lookup]);
      final result = await AgentLoop(
        client: model,
        tools: tools,
      ).run(config: _config(AgentProvider.openai), userInput: '测试');
      expect(tools.contains('fs.writeFile'), isFalse);
      expect(tools.contains('demo.notify'), isFalse);
      expect(tools.length, 1);
      expect(result.status, AgentRunStatus.completed);
      expect(result.toolCalls, 2);
      expect(
        result.messages.whereType<AgentToolResultMessage>().last.isError,
        isTrue,
      );
      expect(
        result.messages.whereType<AgentToolResultMessage>().last.content,
        contains('Tool not available'),
      );
      expect(lookup.calls, hasLength(1));
    });

    test('maxSteps 与 maxToolCalls 限制不会越界执行工具', () async {
      var executed = 0;
      final tool = _DemoTool('demo.tool', (_) async {
        executed++;
        return 'ok';
      });
      final model = _ScriptedModel(
        (_) async => const AgentModelResponse(
          toolCalls: [
            AgentToolCall(id: 'a', name: 'demo.tool', arguments: {}),
            AgentToolCall(id: 'b', name: 'demo.tool', arguments: {}),
          ],
        ),
      );
      final stepLimited =
          await AgentLoop(
            client: model,
            tools: AgentToolRegistry.fromTools([tool]),
          ).run(
            config: _config(
              AgentProvider.openai,
              budget: const AgentBudget(maxSteps: 1),
            ),
            userInput: '循环',
          );
      expect(stepLimited.status, AgentRunStatus.stepLimit);
      expect(stepLimited.steps, 1);
      expect(stepLimited.toolCalls, 0);
      expect(executed, 0);

      final toolLimited =
          await AgentLoop(
            client: _ScriptedModel(
              (_) async => const AgentModelResponse(
                toolCalls: [
                  AgentToolCall(id: 'a', name: 'demo.tool', arguments: {}),
                  AgentToolCall(id: 'b', name: 'demo.tool', arguments: {}),
                ],
              ),
            ),
            tools: AgentToolRegistry.fromTools([tool]),
          ).run(
            config: _config(
              AgentProvider.openai,
              budget: const AgentBudget(maxToolCalls: 1),
            ),
            userInput: '循环',
          );
      expect(toolLimited.status, AgentRunStatus.toolLimit);
      expect(toolLimited.toolCalls, 1);
      expect(executed, 1);
      expect(
        toolLimited.messages.whereType<AgentToolResultMessage>(),
        hasLength(1),
      );
    });

    test('token 预算、超时与取消均返回明确状态；工具异常只给通用结果', () async {
      final tokenLimited =
          await AgentLoop(
            client: _ScriptedModel(
              (_) async => const AgentModelResponse(
                text: '很长',
                usage: AgentUsage(inputTokens: 20, outputTokens: 5),
              ),
            ),
            tools: AgentToolRegistry.empty,
          ).run(
            config: _config(
              AgentProvider.openai,
              budget: const AgentBudget(maxTokens: 20),
            ),
            userInput: '预算',
          );
      expect(tokenLimited.status, AgentRunStatus.tokenLimit);
      expect(tokenLimited.usage.total, 25);
      expect(tokenLimited.finalText, '很长');

      final never = Completer<AgentModelResponse>();
      final timedOut =
          await AgentLoop(
            client: _ScriptedModel((_) => never.future),
            tools: AgentToolRegistry.empty,
          ).run(
            config: _config(
              AgentProvider.openai,
              budget: const AgentBudget(timeout: Duration(milliseconds: 30)),
            ),
            userInput: '超时',
          );
      expect(timedOut.status, AgentRunStatus.timeout);
      expect(timedOut.steps, 0);

      final pending = Completer<AgentModelResponse>();
      final cancellation = AgentCancellation();
      final running =
          AgentLoop(
            client: _ScriptedModel((_) => pending.future),
            tools: AgentToolRegistry.empty,
          ).run(
            config: _config(AgentProvider.openai),
            userInput: '取消',
            cancellation: cancellation,
          );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      cancellation.cancel();
      final cancelled = await running;
      expect(cancelled.status, AgentRunStatus.cancelled);
      expect(cancelled.steps, 0);

      var round = 0;
      final toolFailure = await AgentLoop(
        client: _ScriptedModel((_) async {
          round++;
          if (round == 1) {
            return const AgentModelResponse(
              toolCalls: [
                AgentToolCall(id: 'a', name: 'demo.fail', arguments: {}),
              ],
            );
          }
          return const AgentModelResponse(text: '工具失败后收尾');
        }),
        tools: AgentToolRegistry.fromTools([
          _DemoTool(
            'demo.fail',
            (_) async => throw StateError('secret stack detail'),
          ),
        ]),
      ).run(config: _config(AgentProvider.openai), userInput: '工具异常');
      expect(toolFailure.status, AgentRunStatus.completed);
      final failedResult = toolFailure.messages
          .whereType<AgentToolResultMessage>()
          .single;
      expect(failedResult.isError, isTrue);
      expect(failedResult.content, 'Tool execution failed');
    });

    test('核心库不导入文件/进程 API，注册表只接受只读工具接口', () {
      for (final path in [
        'lib/plugins/agent/agent_types.dart',
        'lib/plugins/agent/agent_providers.dart',
        'lib/plugins/agent/agent_loop.dart',
      ]) {
        final source = File(path).readAsStringSync();
        expect(
          RegExp(r"import\s+'dart:io'").hasMatch(source),
          isFalse,
          reason: path,
        );
        expect(source.contains('Process.run'), isFalse, reason: path);
        expect(source.contains('writeAsString'), isFalse, reason: path);
        expect(source.contains('apply_patch'), isFalse, reason: path);
      }
      expect(AgentToolRegistry.empty.length, 0);
    });
  });
}
