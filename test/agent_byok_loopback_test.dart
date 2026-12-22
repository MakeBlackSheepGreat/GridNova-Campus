import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/agent/agent_http_transport.dart';
import 'package:gridnova_campus/plugins/agent/agent_key_vault.dart';
import 'package:gridnova_campus/plugins/agent/agent_loop.dart';
import 'package:gridnova_campus/plugins/agent/agent_providers.dart';
import 'package:gridnova_campus/plugins/agent/agent_security.dart';
import 'package:gridnova_campus/plugins/agent/agent_types.dart';
import 'package:gridnova_campus/plugins/agent/campus_agent_actions.dart';
import 'package:gridnova_campus/plugins/app_plugins.dart';
import 'package:gridnova_campus/plugins/modules/swust_legacy/swust_agent_actions.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

void main() {
  late HttpServer server;
  late IoAgentHttpTransport transport;
  late Directory directory;
  late AppState state;

  setUp(() async {
    await appPlugins.detachStore();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    transport = IoAgentHttpTransport(
      timeout: const Duration(seconds: 5),
      allowInsecureLoopback: true,
    );
    directory = await Directory.systemTemp.createTemp('agent_byok_loopback_');
    state = AppState(
      vault: Vault(
        directory: directory,
        keyStore: InMemoryKeyStore(),
        crypto: CryptoService(),
      ),
    );
    await state.init();
    expect(await state.createVault(), isTrue);
  });

  tearDown(() async {
    transport.close();
    await server.close(force: true);
    state.dispose();
    await appPlugins.detachStore();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('真实回环 BYOK 模型经 OpenAI 适配器调用已启用插件动作并返回最终答复', () async {
    final bodies = <Map<String, Object?>>[];
    final authHeaders = <String?>[];
    server.listen((request) async {
      final raw = await utf8.decoder.bind(request).join();
      final body = (jsonDecode(raw) as Map).cast<String, Object?>();
      bodies.add(body);
      authHeaders.add(request.headers.value('authorization'));
      final messages = body['messages'] as List;
      final hasToolResult = messages.any(
        (m) => m is Map && m['role'] == 'tool',
      );
      final message = hasToolResult
          ? {'role': 'assistant', 'content': '2026-10-01 是国庆节。'}
          : {
              'role': 'assistant',
              'content': null,
              'tool_calls': [
                {
                  'id': 'call_1',
                  'type': 'function',
                  'function': {
                    'name': 'swust.calendar_lookup',
                    'arguments': '{"date":"2026-10-01"}',
                  },
                },
              ],
            };
      request.response.statusCode = 200;
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'choices': [
            {
              'message': message,
              'finish_reason': hasToolResult ? 'stop' : 'tool_calls',
            },
          ],
          'usage': {'prompt_tokens': 10, 'completion_tokens': 5},
        }),
      );
      await request.response.close();
    });

    final vault = MemoryAgentKeyVault();
    await vault.write(AgentProvider.openai, 'sk-local-loopback-test');
    final client = ProviderAgentClient(
      adapter: OpenAiChatAdapter(
        baseUrl: 'http://127.0.0.1:${server.port}/v1/chat/completions',
      ),
      transport: transport,
      keys: VaultAgentApiKeyProvider(vault),
    );
    final registry = CampusAgentActionBridge(
      state: state,
      extraExecutors: swustLegacyAgentActionExecutors(state),
    ).buildRegistry();
    final loop = AgentLoop(
      client: client,
      tools: registry,
      security: HostSecurityPipeline(
        classifier: const LexicalSafetyClassifier(),
        taskPreset: 'campus_actions',
      ),
    );
    final result = await loop.run(
      config: const AgentConfig(
        provider: AgentProvider.openai,
        model: 'gpt-loopback',
        budget: AgentBudget(
          maxSteps: 4,
          maxToolCalls: 4,
          maxTokens: 4000,
          timeout: Duration(seconds: 15),
        ),
      ),
      userInput: '帮我查一下 2026 年 10 月 1 日是不是节假日',
    );
    expect(result.status, AgentRunStatus.completed);
    expect(result.toolCalls, 1);
    expect(result.finalText, contains('国庆节'));
    expect(bodies, hasLength(2));
    expect(authHeaders, everyElement('Bearer sk-local-loopback-test'));
    expect(bodies.first['tools'].toString(), contains('swust.calendar_lookup'));
    expect(bodies.first['messages'].toString(), contains('内置校园 Agent'));
    final secondMessages = bodies.last['messages'] as List;
    final toolMessage = secondMessages.whereType<Map>().lastWhere(
      (m) => m['role'] == 'tool',
    );
    expect(toolMessage['content'].toString(), contains('国庆节'));
  });
}
