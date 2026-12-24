import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/agent/agent_campus_tools.dart';
import 'package:gridnova_campus/plugins/agent/agent_chat_history.dart';
import 'package:gridnova_campus/plugins/agent/agent_chat_images.dart';
import 'package:gridnova_campus/plugins/agent/agent_chat_preferences.dart';
import 'package:gridnova_campus/plugins/agent/agent_key_vault.dart';
import 'package:gridnova_campus/plugins/agent/agent_loop.dart';
import 'package:gridnova_campus/plugins/agent/agent_providers.dart';
import 'package:gridnova_campus/plugins/agent/agent_security.dart';
import 'package:gridnova_campus/plugins/agent/agent_types.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_store_service.dart';
import 'package:gridnova_campus/ui/ai_chat_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:gridnova_campus/ui/widgets/home_intent.dart';

class _CatalogState extends AppState {
  _CatalogState()
    : super(
        vault: Vault(
          directory: Directory('unused'),
          keyStore: InMemoryKeyStore(),
          crypto: CryptoService(),
        ),
      );

  @override
  PluginStoreService? get pluginStore => null;
}

class _EchoTool implements ReadOnlyAgentTool {
  final List<Map<String, Object?>> calls = [];

  @override
  late final AgentToolDefinition definition = const AgentToolDefinition(
    name: 'demo.echo',
    description: '回显输入文本；只读测试工具。',
    inputSchema: {
      'type': 'object',
      'additionalProperties': false,
      'required': ['text'],
      'properties': {
        'text': {'type': 'string', 'minLength': 1, 'maxLength': 100},
      },
    },
  );

  @override
  Future<Object?> call(Map<String, Object?> arguments) async {
    calls.add(Map.of(arguments));
    return {'echo': arguments['text']};
  }
}

class _ScriptedStreamingClient implements AgentStreamingModelClient {
  _ScriptedStreamingClient(this.scripts);
  final List<List<AgentModelStreamChunk>> scripts;
  final List<AgentModelRequest> requests = [];

  @override
  Future<AgentModelResponse> complete(AgentModelRequest request) async {
    requests.add(request);
    throw const AgentException('TEST_NON_STREAM_CALLED', '测试期望走流式路径');
  }

  @override
  Stream<AgentModelStreamChunk> stream(
    AgentModelRequest request, {
    AgentCancellation? cancellation,
  }) async* {
    requests.add(request);
    final index = requests.length - 1;
    final chunks = scripts[index < scripts.length ? index : scripts.length - 1];
    for (final chunk in chunks) {
      if (cancellation?.isCancelled == true) return;
      yield chunk;
    }
  }
}

void main() {
  final tinyPng = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  );

  test('工具偏好文件保存、跨实例读取、损坏回默认且不含凭据', () async {
    final dir = await Directory.systemTemp.createTemp('agent_chat_prefs_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final store = FileAgentChatPreferencesStore(dir);
    expect((await store.load()).webSearch, isFalse);
    expect((await store.load()).campusTools, isFalse);
    await store.save(
      const AgentChatPreferences(webSearch: true, campusTools: true),
    );
    final reopened = await FileAgentChatPreferencesStore(dir).load();
    expect(reopened.webSearch, isTrue);
    expect(reopened.campusTools, isTrue);
    final file = File(
      '${dir.path}${Platform.pathSeparator}agent_chats'
      '${Platform.pathSeparator}preferences.json',
    );
    final raw = await file.readAsString();
    expect(raw, contains(kAgentChatPreferencesFormat));
    expect(raw.toLowerCase(), isNot(contains('api_key')));
    expect(raw.toLowerCase(), isNot(contains('sk-')));
    await file.writeAsString('{broken');
    final fallback = await FileAgentChatPreferencesStore(dir).load();
    expect(fallback.webSearch, isFalse);
    expect(fallback.campusTools, isFalse);
  });

  test('DeepSeek 请求声明官方服务端工具并回传工具轮 reasoning_content 与引用', () {
    const adapter = OpenAiChatAdapter(
      baseUrl: deepSeekChatEndpoint,
      provider: AgentProvider.deepseek,
    );
    final request = adapter.buildRequest(
      config: const AgentConfig(
        provider: AgentProvider.deepseek,
        model: 'deepseek-flash',
        serverTools: deepSeekServerTools,
      ),
      messages: const [
        AgentUserMessage('查一下 DeepSeek 文档'),
        AgentAssistantMessage(
          text: '已查询',
          reasoning: '先搜索再回答',
          annotations: [
            {
              'type': 'url_citation',
              'url_citation': {
                'url': 'https://api-docs.deepseek.com/',
                'title': 'DeepSeek 文档',
                'start_index': 0,
                'end_index': 3,
              },
            },
          ],
          serverToolCalls: [
            {
              'index': 0,
              'calls': [
                {'id': 's1', 'type': 'deepseek_web_search', 'kind': 'search'},
              ],
            },
          ],
        ),
      ],
      tools: const [],
      apiKey: 'sk-test-not-real',
      stream: true,
    );
    expect(request.body['stream'], true);
    expect(request.body['tools'], [
      {'type': 'deepseek_web_search'},
      {'type': 'deepseek_read_url'},
    ]);
    final messages = (request.body['messages'] as List).cast<Map>();
    expect(messages[1]['reasoning_content'], '先搜索再回答');
    expect((messages[1]['annotations'] as List), hasLength(1));
    expect((messages[1]['server_tool_calls'] as List), hasLength(1));
    expect(jsonEncode(request.body), isNot(contains('sk-test-not-real')));
  });

  test('图片附件按内容识别格式并编码为 OpenAI 兼容 image_url 块', () {
    final attachment = AgentImageAttachment.tryCreate(
      bytes: tinyPng,
      name: '课表截图.png',
    );
    expect(attachment, isNotNull);
    expect(attachment!.mimeType, 'image/png');
    expect(attachment.dataUrl, startsWith('data:image/png;base64,'));
    expect(
      AgentImageAttachment.tryCreate(
        bytes: base64Decode('R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw=='),
        name: 'one.gif',
      )?.mimeType,
      'image/gif',
    );
    expect(
      AgentImageAttachment.tryCreate(
        bytes: base64Decode('AAECAw=='),
        name: 'bad.bin',
      ),
      isNull,
    );

    const adapter = OpenAiChatAdapter(
      baseUrl: deepSeekChatEndpoint,
      provider: AgentProvider.deepseek,
    );
    final request = adapter.buildRequest(
      config: const AgentConfig(
        provider: AgentProvider.deepseek,
        model: 'deepseek-flash',
      ),
      messages: [
        AgentUserMessage('看图回答', images: [attachment]),
      ],
      tools: const [],
      apiKey: 'sk-test-not-real',
    );
    final message = (request.body['messages'] as List).single as Map;
    final blocks = message['content'] as List;
    expect(blocks, hasLength(2));
    expect(blocks.first, {'type': 'text', 'text': '看图回答'});
    expect(blocks.last['type'], 'image_url');
    expect(
      (blocks.last['image_url'] as Map)['url'],
      startsWith('data:image/png;base64,'),
    );
  });

  test('图片存储按私有文件保存原字节，历史元数据跨实例恢复', () async {
    final dir = await Directory.systemTemp.createTemp('agent_chat_images_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final store = FileAgentChatImageStore(dir);
    final id = await store.save(tinyPng, mimeType: 'image/png');
    expect(id, startsWith('img-'));
    expect(await FileAgentChatImageStore(dir).load(id), tinyPng);
    expect(await store.load('../escape'), isNull);
    final now = DateTime.utc(2026, 12, 24, 11);
    final history = FileAgentChatHistoryStore(dir);
    await history.saveSessions([
      AgentChatSessionRecord(
        id: 's-image',
        title: '图片对话',
        createdAt: now,
        updatedAt: now,
        messages: [
          AgentChatMessageRecord(
            role: 'user',
            text: '',
            images: [
              AgentChatImageRecord(
                id: id,
                name: '课表截图.png',
                mimeType: 'image/png',
              ),
            ],
          ),
        ],
      ),
    ]);
    final reopened = await FileAgentChatHistoryStore(dir).loadSessions();
    expect(reopened.single.messages.single.images.single.id, id);
    expect(reopened.single.messages.single.images.single.name, '课表截图.png');
  });

  test('OpenAI SSE 解析服务端工具引用与聚合工具调用参数分片', () async {
    const adapter = OpenAiChatAdapter(
      baseUrl: deepSeekChatEndpoint,
      provider: AgentProvider.deepseek,
    );
    final serverChunks = await adapter
        .parseStream(
          Stream.fromIterable([
            'data: ${jsonEncode({
              'choices': [
                {
                  'delta': {
                    'content': '引用回答',
                    'annotations': [
                      {
                        'type': 'url_citation',
                        'url_citation': {'url': 'https://example.com/a', 'title': '示例来源', 'start_index': 0, 'end_index': 2},
                      },
                    ],
                  },
                },
              ],
            })}',
            'data: ${jsonEncode({
              'choices': [
                {
                  'delta': {
                    'server_tool_calls': [
                      {
                        'index': 0,
                        'calls': [
                          {'id': 's1', 'type': 'deepseek_web_search', 'status': 'completed'},
                        ],
                      },
                    ],
                  },
                  'finish_reason': 'stop',
                },
              ],
            })}',
            'data: [DONE]',
          ]),
        )
        .toList();
    expect(serverChunks.map((c) => c.textDelta).join(), '引用回答');
    expect(serverChunks.expand((c) => c.annotations), hasLength(1));
    expect(serverChunks.expand((c) => c.serverToolCalls), hasLength(1));

    final callChunks = await adapter
        .parseStream(
          Stream.fromIterable([
            'data: {"choices":[{"delta":{"tool_calls":[{"index":0,"id":"call_1","type":"function","function":{"name":"demo.echo","arguments":""}}]}}]}',
            'data: {"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"arguments":"{\\"text\\":"}}]}}]}',
            'data: {"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"arguments":"\\"你好\\"}"}}]},"finish_reason":"tool_calls"}]}',
            'data: [DONE]',
          ]),
        )
        .toList();
    final calls = callChunks.expand((c) => c.toolCalls).toList();
    expect(calls, hasLength(1));
    expect(calls.single.id, 'call_1');
    expect(calls.single.name, 'demo.echo');
    expect(calls.single.arguments, {'text': '你好'});
  });

  test('AgentLoop 在流式工具调用后执行受控工具并继续流式生成最终回答', () async {
    final tool = _EchoTool();
    final client = _ScriptedStreamingClient([
      [
        const AgentModelStreamChunk(reasoningDelta: '需要回显输入'),
        const AgentModelStreamChunk(
          toolCalls: [
            AgentToolCall(
              id: 'call_1',
              name: 'demo.echo',
              arguments: {'text': '你好'},
            ),
          ],
          stopReason: 'tool_calls',
        ),
      ],
      [
        const AgentModelStreamChunk(textDelta: '工具返回：你好'),
        const AgentModelStreamChunk(stopReason: 'stop', done: true),
      ],
    ]);
    final deltas = <String>[];
    final result =
        await AgentLoop(
          client: client,
          tools: AgentToolRegistry.fromTools([tool]),
          security: HostSecurityPipeline(
            classifier: LexicalSafetyClassifier(),
            taskPreset: 'general_chat',
          ),
        ).run(
          config: const AgentConfig(
            provider: AgentProvider.deepseek,
            model: 'deepseek-flash',
          ),
          userInput: '回显你好',
          onDelta: (text, reasoning) => deltas.add(text),
        );
    expect(result.status, AgentRunStatus.completed);
    expect(result.finalText, '工具返回：你好');
    expect(result.toolCalls, 1);
    expect(tool.calls.single, {'text': '你好'});
    expect(client.requests, hasLength(2));
    expect(client.requests.first.tools.single.name, 'demo.echo');
    final messages = client.requests[1].messages;
    final assistant = messages.whereType<AgentAssistantMessage>().single;
    expect(assistant.toolCalls, hasLength(1));
    expect(assistant.reasoning, '需要回显输入');
    expect(messages.whereType<AgentToolResultMessage>(), hasLength(1));
    expect(deltas.join(), '工具返回：你好');
  });

  test('校园工具目录复用受控动作桥并列出当前启用插件动作', () async {
    final state = _CatalogState();
    addTearDown(state.dispose);
    final catalog = await loadAgentCampusToolCatalog(
      state: state,
      confirmMutation: (_, _, _) async => false,
    );
    final names = catalog.tools.map((tool) => tool.name).toSet();
    expect(names, contains('timetable.list_sessions'));
    expect(names, contains('calendar.list_events'));
    expect(names, contains('studyOrganizer.list_upcoming_exams'));
    expect(catalog.registry.contains('calendar.add_event'), isTrue);
    expect(
      catalog.tools
          .firstWhere((tool) => tool.name == 'calendar.add_event')
          .mutatesState,
      isTrue,
    );
  });

  testWidgets('对话页校园工具默认关闭，打开后流式调用工具并持久化', (tester) async {
    final vault = MemoryAgentKeyVault();
    await vault.write(AgentProvider.deepseek, 'sk-test');
    final preferences = MemoryAgentChatPreferencesStore();
    final tool = _EchoTool();
    final client = _ScriptedStreamingClient([
      [
        const AgentModelStreamChunk(
          toolCalls: [
            AgentToolCall(
              id: 'call_1',
              name: 'demo.echo',
              arguments: {'text': '校园'},
            ),
          ],
          stopReason: 'tool_calls',
        ),
      ],
      [
        const AgentModelStreamChunk(textDelta: '已查询：校园'),
        const AgentModelStreamChunk(stopReason: 'stop'),
      ],
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: AiChatPage(
          client: client,
          keyVault: vault,
          historyStore: MemoryAgentChatHistoryStore(),
          preferencesStore: preferences,
          toolsOverride: AgentToolRegistry.fromTools([tool]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('校园工具 · 1'), findsOneWidget);
    expect(find.text('联网搜索'), findsOneWidget);
    await tester.tap(find.text('校园工具 · 1'));
    await tester.pumpAndSettle();
    expect((await preferences.load()).campusTools, isTrue);
    await tester.enterText(find.byType(TextField).first, '请回显校园');
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pumpAndSettle();
    expect(client.requests, hasLength(2));
    expect(client.requests.first.tools.single.name, 'demo.echo');
    expect(tool.calls.single, {'text': '校园'});
    expect(find.textContaining('已查询：校园'), findsOneWidget);
    expect(find.textContaining('已调用校园工具：demo.echo'), findsOneWidget);
  });

  testWidgets('联网搜索开关持久化，DeepSeek 流式引用在对话页展示来源', (tester) async {
    final vault = MemoryAgentKeyVault();
    await vault.write(AgentProvider.deepseek, 'sk-test');
    final preferences = MemoryAgentChatPreferencesStore();
    final client = _ScriptedStreamingClient([
      [
        const AgentModelStreamChunk(
          textDelta: '这是带引用的回答。',
          annotations: [
            {
              'type': 'url_citation',
              'url_citation': {
                'url': 'https://api-docs.deepseek.com/zh-cn/guides/',
                'title': 'DeepSeek 官方文档',
                'start_index': 0,
                'end_index': 2,
              },
            },
          ],
          stopReason: 'stop',
        ),
      ],
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: AiChatPage(
          client: client,
          keyVault: vault,
          historyStore: MemoryAgentChatHistoryStore(),
          preferencesStore: preferences,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('联网搜索'));
    await tester.pumpAndSettle();
    expect((await preferences.load()).webSearch, isTrue);
    await tester.enterText(find.byType(TextField).first, '查官方文档');
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pumpAndSettle();
    expect(
      client.requests.single.config.serverTools,
      orderedEquals(deepSeekServerTools),
    );
    expect(find.textContaining('这是带引用的回答'), findsOneWidget);
    expect(find.text('参考来源'), findsOneWidget);
    expect(find.text('DeepSeek 官方文档'), findsOneWidget);
  });

  testWidgets('DeepSeek V4 Pro 下不声明仅 Flash 支持的联网工具', (tester) async {
    final vault = MemoryAgentKeyVault();
    await vault.write(AgentProvider.deepseek, 'sk-test');
    final client = _ScriptedStreamingClient([
      [const AgentModelStreamChunk(textDelta: '回答', stopReason: 'stop')],
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: AiChatPage(
          client: client,
          keyVault: vault,
          initialModel: 'deepseek-v4-pro',
          historyStore: MemoryAgentChatHistoryStore(),
          preferencesStore: MemoryAgentChatPreferencesStore(
            const AgentChatPreferences(webSearch: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '你好');
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pumpAndSettle();
    expect(client.requests.single.config.serverTools, isEmpty);
  });

  testWidgets('对话页添加图片、随消息发送到 DeepSeek 请求并在重启后恢复缩略图', (tester) async {
    final vault = MemoryAgentKeyVault();
    await vault.write(AgentProvider.deepseek, 'sk-test');
    final history = MemoryAgentChatHistoryStore();
    final imageStore = MemoryAgentChatImageStore();
    final client = _ScriptedStreamingClient([
      [const AgentModelStreamChunk(textDelta: '这是一张测试图片。', stopReason: 'stop')],
    ]);
    final attachment = AgentImageAttachment.tryCreate(
      bytes: tinyPng,
      name: 'synthetic.png',
    )!;
    await tester.pumpWidget(
      MaterialApp(
        home: AiChatPage(
          client: client,
          keyVault: vault,
          historyStore: history,
          preferencesStore: MemoryAgentChatPreferencesStore(),
          imageStore: imageStore,
          pickImageOverride: () async => attachment,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('添加图片'), findsOneWidget);
    await tester.tap(find.byTooltip('添加图片'));
    await tester.pumpAndSettle();
    expect(find.text('synthetic.png'), findsOneWidget);
    expect(find.text('图片附件 · 发送到 DeepSeek 官方 API'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '这张图是什么');
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pumpAndSettle();
    final sentUser = client.requests.single.messages
        .whereType<AgentUserMessage>()
        .last;
    expect(sentUser.text, '这张图是什么');
    expect(sentUser.images, hasLength(1));
    expect(sentUser.images.single.mimeType, 'image/png');
    final saved = await history.loadSessions();
    expect(saved.single.messages.first.images, hasLength(1));
    expect(saved.single.messages.first.images.single.name, 'synthetic.png');
    expect(find.bySemanticsLabel('用户发送的图片：synthetic.png'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: AiChatPage(
          client: _ScriptedStreamingClient(const []),
          keyVault: vault,
          historyStore: history,
          preferencesStore: MemoryAgentChatPreferencesStore(),
          imageStore: imageStore,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('用户发送的图片：synthetic.png'), findsOneWidget);
    expect(find.textContaining('这是一张测试图片'), findsOneWidget);
  });

  testWidgets('嵌入主壳时输入栏避开悬浮底栏与系统手势区', (tester) async {
    final client = _ScriptedStreamingClient(const []);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(411, 914),
            padding: EdgeInsets.only(bottom: 24),
            viewPadding: EdgeInsets.only(bottom: 24),
          ),
          child: HomePageIntent(
            goToTab: (_) {},
            goToTabId: (_) {},
            child: AiChatPage(
              client: client,
              keyVault: MemoryAgentKeyVault(),
              historyStore: MemoryAgentChatHistoryStore(),
              preferencesStore: MemoryAgentChatPreferencesStore(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final inputBottom = tester.getBottomRight(find.byType(TextField).first).dy;
    expect(inputBottom, lessThan(914 - 100));
  });
}
