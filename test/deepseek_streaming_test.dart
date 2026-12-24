import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/agent/agent_chat_history.dart';
import 'package:gridnova_campus/plugins/agent/agent_key_vault.dart';
import 'package:gridnova_campus/plugins/agent/agent_loop.dart';
import 'package:gridnova_campus/plugins/agent/agent_providers.dart';
import 'package:gridnova_campus/plugins/agent/agent_security.dart';
import 'package:gridnova_campus/plugins/agent/agent_types.dart';
import 'package:gridnova_campus/ui/ai_chat_page.dart';

class _FakeStreamingClient implements AgentStreamingModelClient {
  _FakeStreamingClient(this.chunks);

  final List<AgentModelStreamChunk> chunks;
  int completeCalls = 0;
  int streamCalls = 0;

  @override
  Future<AgentModelResponse> complete(AgentModelRequest request) async {
    completeCalls++;
    return const AgentModelResponse(text: 'unused');
  }

  @override
  Stream<AgentModelStreamChunk> stream(
    AgentModelRequest request, {
    AgentCancellation? cancellation,
  }) async* {
    streamCalls++;
    for (final chunk in chunks) {
      if (cancellation?.isCancelled == true) return;
      await Future<void>.delayed(const Duration(milliseconds: 10));
      yield chunk;
    }
  }
}

void main() {
  test('OpenAiChatAdapter SSE 解析 text 与 reasoning_content 增量', () async {
    final adapter = OpenAiChatAdapter(
      baseUrl: deepSeekChatEndpoint,
      provider: AgentProvider.deepseek,
      thinking: true,
      reasoningEffort: 'high',
    );
    final request = adapter.buildRequest(
      config: const AgentConfig(
        provider: AgentProvider.deepseek,
        model: 'deepseek-flash',
      ),
      messages: const [AgentUserMessage('你好')],
      tools: const [],
      apiKey: 'sk-test',
      stream: true,
    );
    expect(request.body['stream'], true);
    final chunks = await adapter
        .parseStream(
          Stream.fromIterable(const [
            ': keep-alive',
            'event: message',
            'data: {"choices":[{"delta":{"reasoning_content":"先想一下"}}]}',
            'data: {"choices":[{"delta":{"content":"你好"}}]}',
            'data: {"choices":[{"delta":{"content":"！"},"finish_reason":"stop"}]}',
            'data: {"choices":[],"usage":{"prompt_tokens":12,"completion_tokens":5}}',
            'data: [DONE]',
          ]),
        )
        .toList();
    expect(chunks.map((c) => c.reasoningDelta).join(), '先想一下');
    expect(chunks.map((c) => c.textDelta).join(), '你好！');
    expect(chunks.any((c) => c.usage?.outputTokens == 5), isTrue);
    expect(chunks.last.done, isTrue);
  });

  test('SSE 非 JSON 数据与 HTTP 错误分类', () async {
    final adapter = OpenAiChatAdapter(
      baseUrl: deepSeekChatEndpoint,
      provider: AgentProvider.deepseek,
    );
    await expectLater(
      adapter
          .parseStream(Stream.fromIterable(const ['data: not-json']))
          .toList(),
      throwsA(
        isA<AgentException>().having(
          (e) => e.code,
          'code',
          'MODEL_RESPONSE_INVALID',
        ),
      ),
    );
    final response = adapter.parseResponse(
      AgentApiResponse(
        statusCode: 200,
        body: const {
          'choices': [
            {
              'message': {'content': '正文', 'reasoning_content': '思考'},
            },
          ],
        },
      ),
    );
    expect(response.text, '正文');
    expect(response.reasoning, '思考');
  });

  test('ProviderAgentClient 流式 HTTP 错误映射并脱敏 API Key', () async {
    final client = ProviderAgentClient(
      adapter: OpenAiChatAdapter(
        baseUrl: deepSeekChatEndpoint,
        provider: AgentProvider.deepseek,
      ),
      transport: _ErrorStreamTransport(
        const AgentException(
          'AGENT_STREAM_HTTP_429',
          'HTTP 429: rate limited sk-secret-key',
        ),
      ),
      keys: MemoryAgentApiKeyProvider({
        AgentProvider.deepseek: 'sk-secret-key',
      }),
    );
    await expectLater(
      client
          .stream(
            const AgentModelRequest(
              config: AgentConfig(
                provider: AgentProvider.deepseek,
                model: 'deepseek-flash',
              ),
              messages: [AgentUserMessage('你好')],
              tools: [],
            ),
          )
          .toList(),
      throwsA(
        isA<AgentException>()
            .having((e) => e.code, 'code', 'PROVIDER_HTTP_429')
            .having(
              (e) => e.message,
              'message',
              isNot(contains('sk-secret-key')),
            ),
      ),
    );
  });

  test('AgentLoop 流式：onDelta 增量、最终消息保留 reasoning 与 usage', () async {
    final client = _FakeStreamingClient(const [
      AgentModelStreamChunk(reasoningDelta: '推理'),
      AgentModelStreamChunk(textDelta: '答'),
      AgentModelStreamChunk(textDelta: '案'),
      AgentModelStreamChunk(
        usage: AgentUsage(inputTokens: 10, outputTokens: 3),
        stopReason: 'stop',
      ),
    ]);
    final deltas = <String>[];
    final loop = AgentLoop(
      client: client,
      tools: AgentToolRegistry.empty,
      security: HostSecurityPipeline(
        classifier: LexicalSafetyClassifier(),
        taskPreset: 'general_chat',
      ),
    );
    final result = await loop.run(
      config: const AgentConfig(
        provider: AgentProvider.deepseek,
        model: 'deepseek-flash',
      ),
      userInput: '你好',
      onDelta: (text, reasoning) => deltas.add('$text|$reasoning'),
    );
    expect(client.streamCalls, 1);
    expect(client.completeCalls, 0);
    expect(result.status, AgentRunStatus.completed);
    expect(result.finalText, '答案');
    expect(result.finalReasoning, '推理');
    expect(result.usage.outputTokens, 3);
    expect(deltas, ['|推理', '答|', '案|']);
  });

  test('AgentLoop 流式取消返回 cancelled 且保留已生成内容', () async {
    final controller = StreamController<AgentModelStreamChunk>();
    final client = _ControllerClient(controller);
    final cancellation = AgentCancellation();
    final loop = AgentLoop(client: client, tools: AgentToolRegistry.empty);
    final deltas = <String>[];
    final future = loop.run(
      config: const AgentConfig(
        provider: AgentProvider.deepseek,
        model: 'deepseek-flash',
      ),
      userInput: '讲个长故事',
      cancellation: cancellation,
      onDelta: (text, reasoning) {
        deltas.add(text);
        if (text.isNotEmpty) cancellation.cancel();
      },
    );
    controller.add(const AgentModelStreamChunk(textDelta: '第一段'));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await controller.close();
    final result = await future;
    expect(result.status, AgentRunStatus.cancelled);
    expect(result.finalText, isNull);
    expect(deltas.join(), '第一段');
  });

  testWidgets('AI 对话页流式渲染正文、深度思考折叠与停止恢复', (tester) async {
    final controller = StreamController<AgentModelStreamChunk>();
    final client = _ControllerClient(controller);
    final vault = MemoryAgentKeyVault();
    await vault.write(AgentProvider.deepseek, 'sk-test');
    await tester.pumpWidget(
      MaterialApp(
        home: AiChatPage(
          client: client,
          keyVault: vault,
          historyStore: MemoryAgentChatHistoryStore(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '思考题');
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pump();
    controller.add(const AgentModelStreamChunk(reasoningDelta: '先分析条件'));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('正在深度思考…'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is SelectableText && (w.data ?? '').contains('先分析条件'),
      ),
      findsOneWidget,
    );
    controller.add(const AgentModelStreamChunk(textDelta: '结论'));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('已深度思考'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is SelectableText && (w.data ?? '').contains('先分析条件'),
      ),
      findsNothing,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is SelectableText && (w.data ?? '').contains('结论'),
      ),
      findsOneWidget,
    );
    expect(find.byTooltip('停止生成'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.stop_rounded));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(client.cancelObserved, isTrue);
    expect(client.closedObserved, isTrue);
    expect(find.byTooltip('发送'), findsOneWidget);
    final reply = tester
        .widgetList<SelectableText>(find.byType(SelectableText))
        .map((w) => w.data)
        .whereType<String>()
        .toList();
    expect(reply.any((text) => text.contains('结论')), isTrue);
    await tester.tap(find.text('已深度思考'));
    await tester.pump();
    expect(
      find.byWidgetPredicate(
        (w) => w is SelectableText && (w.data ?? '').contains('先分析条件'),
      ),
      findsOneWidget,
    );
  });
}

class _ControllerClient implements AgentStreamingModelClient {
  _ControllerClient(this.controller);
  final StreamController<AgentModelStreamChunk> controller;
  bool cancelObserved = false;
  bool closedObserved = false;
  @override
  Future<AgentModelResponse> complete(AgentModelRequest request) async =>
      const AgentModelResponse();
  @override
  Stream<AgentModelStreamChunk> stream(
    AgentModelRequest request, {
    AgentCancellation? cancellation,
  }) {
    final out = StreamController<AgentModelStreamChunk>();
    final subscription = controller.stream.listen(
      out.add,
      onError: out.addError,
      onDone: out.close,
    );
    cancellation?.whenCancelled.then((_) {
      cancelObserved = true;
      subscription.cancel();
      if (!out.isClosed) out.close();
      closedObserved = true;
    });
    out.onCancel = () => subscription.cancel();
    return out.stream;
  }
}

class _ErrorStreamTransport implements AgentStreamingHttpTransport {
  _ErrorStreamTransport(this.error);
  final AgentException error;

  @override
  Future<AgentApiResponse> send(AgentApiRequest request) async => throw error;

  @override
  Stream<String> stream(
    AgentApiRequest request, {
    AgentCancellation? cancellation,
  }) async* {
    throw error;
  }
}
