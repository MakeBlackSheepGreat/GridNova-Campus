import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/agent/agent_key_vault.dart';
import 'package:gridnova_campus/plugins/agent/agent_provider_settings.dart';
import 'package:gridnova_campus/plugins/agent/agent_providers.dart';
import 'package:gridnova_campus/plugins/agent/agent_types.dart';
import 'package:gridnova_campus/ui/agent_workbench_page.dart';

class _CaptureTransport implements AgentHttpTransport {
  AgentApiRequest? request;

  @override
  Future<AgentApiResponse> send(AgentApiRequest request) async {
    this.request = request;
    return const AgentApiResponse(
      statusCode: 200,
      body: {
        'content': [
          {'type': 'thinking', 'thinking': '先核对接口'},
          {'type': 'text', 'text': '兼容端点可用'},
        ],
        'usage': {'input_tokens': 12, 'output_tokens': 3},
        'stop_reason': 'end_turn',
      },
    );
  }
}

void main() {
  final tinyPng = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  );

  test('提供商设置默认值、文件持久化、损坏回退且不保存密钥', () async {
    final defaults = AgentProviderSettings.defaults();
    expect(
      defaults.profileFor(AgentProvider.openai).baseUrl,
      openAiChatEndpoint,
    );
    expect(defaults.profileFor(AgentProvider.deepseek).model, 'deepseek-flash');
    expect(
      defaults.profileFor(AgentProvider.anthropic).protocol,
      AgentProviderProtocol.anthropicMessages,
    );

    final dir = await Directory.systemTemp.createTemp('agent_provider_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final store = FileAgentProviderSettingsStore(dir);
    final next = defaults.withProfile(
      const AgentProviderProfile(
        provider: AgentProvider.deepseek,
        protocol: AgentProviderProtocol.anthropicMessages,
        model: 'deepseek-v4-pro',
        baseUrl: deepSeekAnthropicMessagesEndpoint,
        deepThinking: true,
      ),
    );
    await store.save(next);
    final reopened = await FileAgentProviderSettingsStore(dir).load();
    final deepseek = reopened.profileFor(AgentProvider.deepseek);
    expect(deepseek.protocol, AgentProviderProtocol.anthropicMessages);
    expect(deepseek.model, 'deepseek-v4-pro');
    expect(deepseek.baseUrl, deepSeekAnthropicMessagesEndpoint);
    expect(deepseek.deepThinking, isTrue);
    final raw = await File(
      '${dir.path}${Platform.pathSeparator}agent_chats'
      '${Platform.pathSeparator}providers.json',
    ).readAsString();
    expect(raw, contains(kAgentProviderSettingsFormat));
    expect(raw.toLowerCase(), isNot(contains('api_key')));
    expect(raw.toLowerCase(), isNot(contains('sk-')));

    await File(
      '${dir.path}${Platform.pathSeparator}agent_chats'
      '${Platform.pathSeparator}providers.json',
    ).writeAsString('{broken');
    final fallback = await FileAgentProviderSettingsStore(dir).load();
    expect(
      fallback.profileFor(AgentProvider.deepseek).baseUrl,
      deepSeekChatEndpoint,
    );
  });

  test('提供商配置只接受不含凭据与片段的 HTTPS 完整端点', () {
    AgentProviderProfile profile(
      String url, {
      String model = 'deepseek-flash',
    }) => AgentProviderProfile(
      provider: AgentProvider.deepseek,
      protocol: AgentProviderProtocol.openAiChat,
      model: model,
      baseUrl: url,
    );
    expect(
      validateAgentProviderProfile(profile(deepSeekAnthropicMessagesEndpoint)),
      isNull,
    );
    expect(
      validateAgentProviderProfile(profile('http://api.deepseek.com/chat')),
      isNotNull,
    );
    expect(
      validateAgentProviderProfile(
        profile('https://user:pass@api.deepseek.com/chat'),
      ),
      isNotNull,
    );
    expect(
      validateAgentProviderProfile(
        profile('https://api.deepseek.com/chat#fragment'),
      ),
      isNotNull,
    );
    expect(
      validateAgentProviderProfile(profile(deepSeekChatEndpoint, model: '  ')),
      isNotNull,
    );
  });

  test('DeepSeek Anthropic 兼容适配器使用 x-api-key、thinking 与图片块', () async {
    const adapter = AnthropicMessagesAdapter(
      baseUrl: deepSeekAnthropicMessagesEndpoint,
      provider: AgentProvider.deepseek,
      deepSeekThinking: true,
    );
    final attachment = AgentImageAttachment(
      name: 'synthetic.png',
      mimeType: 'image/png',
      bytes: tinyPng,
    );
    final transport = _CaptureTransport();
    final client = ProviderAgentClient(
      adapter: adapter,
      transport: transport,
      keys: MemoryAgentApiKeyProvider({
        AgentProvider.deepseek: 'sk-test-not-real',
      }),
    );
    final response = await client.complete(
      AgentModelRequest(
        config: const AgentConfig(
          provider: AgentProvider.deepseek,
          model: 'deepseek-flash',
          systemPrompt: '合成系统提示',
        ),
        messages: [
          AgentUserMessage('查看图片', images: [attachment]),
        ],
        tools: const [],
      ),
    );
    final request = transport.request!;
    expect(
      request.uri.toString(),
      'https://api.deepseek.com/anthropic/v1/messages',
    );
    expect(request.headers['x-api-key'], 'sk-test-not-real');
    expect(request.headers['anthropic-version'], '2023-06-01');
    expect(request.headers.containsKey('Authorization'), isFalse);
    expect(request.body['model'], 'deepseek-flash');
    expect(request.body['thinking'], {'type': 'enabled'});
    expect(request.body['system'], '合成系统提示');
    final messages = request.body['messages'] as List;
    final content = (messages.single as Map)['content'] as List;
    expect(content.first, {'type': 'text', 'text': '查看图片'});
    expect(content.last['type'], 'image');
    expect(content.last['source']['media_type'], 'image/png');
    expect(content.last['source']['type'], 'base64');
    expect(jsonEncode(request.body), isNot(contains('sk-test-not-real')));
    expect(response.text, '兼容端点可用');
    expect(response.reasoning, '先核对接口');
  });

  testWidgets('工作台编辑并持久化 DeepSeek Anthropic 端点、模型与深度思考', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = MemoryAgentProviderSettingsStore();
    final vault = MemoryAgentKeyVault();
    final client = _NoopModelClient();
    await tester.pumpWidget(
      MaterialApp(
        home: AgentWorkbenchPage(
          key: UniqueKey(),
          client: client,
          keyVault: vault,
          providerSettingsStore: store,
          toolsOverride: AgentToolRegistry.empty,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _expandApiConfig(tester);
    await tester.ensureVisible(find.text('OpenAI 兼容'));
    await tester.tap(find.text('OpenAI 兼容'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DeepSeek 官方 API').last);
    await tester.pumpAndSettle();
    expect(_fieldValue(tester, _modelField), 'deepseek-flash');
    expect(_fieldValue(tester, _baseUrlField), deepSeekChatEndpoint);

    await tester.ensureVisible(find.text('使用 DeepSeek Anthropic 兼容端点'));
    await tester.tap(find.text('使用 DeepSeek Anthropic 兼容端点'));
    await tester.pumpAndSettle();
    expect(
      _fieldValue(tester, _baseUrlField),
      deepSeekAnthropicMessagesEndpoint,
    );
    await tester.enterText(_textField(_modelField), 'deepseek-v4-pro');
    await tester.ensureVisible(find.text('DeepSeek 深度思考'));
    await tester.tap(find.text('DeepSeek 深度思考'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('保存配置'));
    await tester.tap(find.text('保存配置'));
    await tester.pumpAndSettle();

    var saved = (await store.load()).profileFor(AgentProvider.deepseek);
    expect(saved.protocol, AgentProviderProtocol.anthropicMessages);
    expect(saved.model, 'deepseek-v4-pro');
    expect(saved.baseUrl, deepSeekAnthropicMessagesEndpoint);
    expect(saved.deepThinking, isTrue);
    expect(find.text('模型与接口设置已保存'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: AgentWorkbenchPage(
          client: client,
          keyVault: vault,
          providerSettingsStore: store,
          toolsOverride: AgentToolRegistry.empty,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _expandApiConfig(tester);
    // 多配置改造后「当前选中项」会持久化，重开页面直接就是刚才保存的 DeepSeek
    // 那条，不必再从下拉里选一次；下面的断言因此同时验证了选中项的恢复。
    saved = (await store.load()).profileFor(AgentProvider.deepseek);
    expect(_fieldValue(tester, _modelField), saved.model);
    expect(_fieldValue(tester, _baseUrlField), saved.baseUrl);
  });
}

class _NoopModelClient implements AgentModelClient {
  @override
  Future<AgentModelResponse> complete(AgentModelRequest request) async =>
      const AgentModelResponse(text: 'ok');
}

/// 展开「API 配置」卡片：默认折叠，字段只有展开后才挂载。
Future<void> _expandApiConfig(WidgetTester tester) async {
  if (find.byKey(const ValueKey('agentFieldModel')).evaluate().isNotEmpty) {
    return;
  }
  await tester.ensureVisible(find.text('API 配置'));
  await tester.tap(find.text('API 配置'));
  await tester.pumpAndSettle();
}

// 现在输入框的标题是上方独立的 Text（浮动标签在着色卡片上会露出边框），
// 因此按稳定 key 定位，而不是按 decoration.labelText。
const _modelField = ValueKey('agentFieldModel');
const _baseUrlField = ValueKey('agentFieldBaseUrl');

Finder _textField(Key key) => find.byKey(key);

String _fieldValue(WidgetTester tester, Key key) =>
    tester.widget<TextField>(_textField(key)).controller?.text ?? '';
