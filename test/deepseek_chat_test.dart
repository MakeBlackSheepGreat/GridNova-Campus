import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/agent/agent_chat_history.dart';
import 'package:gridnova_campus/plugins/agent/agent_key_vault.dart';
import 'package:gridnova_campus/plugins/agent/agent_loop.dart';
import 'package:gridnova_campus/plugins/agent/agent_providers.dart';
import 'package:gridnova_campus/plugins/agent/agent_types.dart';
import 'package:gridnova_campus/ui/ai_chat_page.dart';

class _FakeModelClient implements AgentModelClient {
  _FakeModelClient(this.replies);

  final List<String> replies;
  final List<AgentModelRequest> requests = [];

  @override
  Future<AgentModelResponse> complete(AgentModelRequest request) async {
    requests.add(request);
    final index = requests.length - 1;
    final text = index < replies.length ? replies[index] : replies.last;
    return AgentModelResponse(text: text);
  }
}

bool _hasSelectableText(WidgetTester tester, String needle) {
  return find
      .byWidgetPredicate(
        (widget) =>
            widget is SelectableText && (widget.data ?? '').contains(needle),
      )
      .evaluate()
      .isNotEmpty;
}

void main() {
  test('DeepSeek 适配器使用官方地址并下发 thinking 参数', () {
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
      apiKey: 'sk-deepseek-test',
    );
    expect(adapter.provider, AgentProvider.deepseek);
    expect(request.uri.toString(), 'https://api.deepseek.com/chat/completions');
    expect(request.headers['Authorization'], 'Bearer sk-deepseek-test');
    expect(request.body['model'], 'deepseek-flash');
    expect(request.body['thinking'], {'type': 'enabled'});
    expect(request.body['reasoning_effort'], 'high');

    const plain = OpenAiChatAdapter(
      baseUrl: deepSeekChatEndpoint,
      provider: AgentProvider.deepseek,
    );
    final plainRequest = plain.buildRequest(
      config: const AgentConfig(
        provider: AgentProvider.deepseek,
        model: 'deepseek-v4-pro',
      ),
      messages: const [AgentUserMessage('你好')],
      tools: const [],
      apiKey: 'sk-deepseek-test',
    );
    expect(plainRequest.body.containsKey('thinking'), isFalse);
    expect(plainRequest.body.containsKey('reasoning_effort'), isFalse);
    expect(plainRequest.body['model'], 'deepseek-v4-pro');
  });

  test('AgentLoop 把历史消息放在本轮 user 输入之前', () async {
    final client = _FakeModelClient(const ['好的']);
    final loop = AgentLoop(client: client, tools: AgentToolRegistry.empty);
    final result = await loop.run(
      config: const AgentConfig(
        provider: AgentProvider.deepseek,
        model: 'deepseek-flash',
      ),
      userInput: '第二问',
      history: const [
        AgentUserMessage('第一问'),
        AgentAssistantMessage(text: '第一答'),
      ],
    );
    expect(result.finalText, '好的');
    final messages = client.requests.single.messages;
    expect(messages, hasLength(3));
    expect((messages[0] as AgentUserMessage).text, '第一问');
    expect((messages[1] as AgentAssistantMessage).text, '第一答');
    expect((messages[2] as AgentUserMessage).text, '第二问');
  });

  testWidgets('AI 对话页展示欢迎态并完成两轮对话', (tester) async {
    final client = _FakeModelClient(const ['第一次回复', '第二次回复']);
    final vault = MemoryAgentKeyVault();
    await vault.write(AgentProvider.deepseek, 'sk-test-deepseek');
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
    expect(find.text('Hi，我是 AI 助手'), findsOneWidget);
    expect(find.text('V4.1'), findsOneWidget);
    expect(find.byTooltip('选择模型：DeepSeek V4.1 Flash'), findsOneWidget);
    expect(find.text('帮我制定一份期末复习计划'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '你好');
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pumpAndSettle();
    expect(_hasSelectableText(tester, '你好'), isTrue);
    expect(_hasSelectableText(tester, '第一次回复'), isTrue);
    expect(client.requests, hasLength(1));
    final first = client.requests.first;
    expect(first.config.provider, AgentProvider.deepseek);
    expect(first.config.model, 'deepseek-flash');
    expect(first.config.systemPrompt, contains('通用 AI 助手'));
    expect(first.messages, hasLength(1));

    await tester.enterText(find.byType(TextField), '继续');
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pumpAndSettle();
    expect(_hasSelectableText(tester, '第二次回复'), isTrue);
    expect(client.requests, hasLength(2));
    final second = client.requests[1];
    expect(second.messages, hasLength(3));
    expect((second.messages[0] as AgentUserMessage).text, '你好');
    expect((second.messages[1] as AgentAssistantMessage).text, '第一次回复');
    expect((second.messages[2] as AgentUserMessage).text, '继续');

    await tester.tap(find.byIcon(Icons.edit_square));
    await tester.pumpAndSettle();
    expect(find.text('Hi，我是 AI 助手'), findsOneWidget);
    expect(_hasSelectableText(tester, '第二次回复'), isFalse);
  });

  testWidgets('未配置密钥时显示配置入口并可保存 DeepSeek API Key', (tester) async {
    final vault = MemoryAgentKeyVault();
    await tester.pumpWidget(
      MaterialApp(
        home: AiChatPage(
          keyVault: vault,
          historyStore: MemoryAgentChatHistoryStore(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('尚未配置 DeepSeek API Key · 点此配置'), findsOneWidget);

    await tester.tap(find.text('尚未配置 DeepSeek API Key · 点此配置'));
    await tester.pumpAndSettle();
    expect(find.text('配置 DeepSeek API Key'), findsOneWidget);
    expect(find.textContaining('未提供第三方应用的账号登录或 OAuth'), findsOneWidget);
    final keyField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.labelText == 'DeepSeek API Key',
    );
    expect(keyField, findsOneWidget);
    await tester.enterText(keyField, 'sk-saved-test-key');
    await tester.tap(find.text('保存并开始对话'));
    await tester.pumpAndSettle();
    expect(await vault.read(AgentProvider.deepseek), 'sk-saved-test-key');
    expect(find.text('尚未配置 DeepSeek API Key · 点此配置'), findsNothing);
  });
}
