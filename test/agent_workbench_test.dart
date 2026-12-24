import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';
import 'package:gridnova_campus/plugins/agent/agent_key_vault.dart';
import 'package:gridnova_campus/plugins/agent/agent_provider_settings.dart';
import 'package:gridnova_campus/plugins/agent/agent_security.dart';
import 'package:gridnova_campus/plugins/agent/agent_types.dart';
import 'package:gridnova_campus/ui/agent_workbench_page.dart';

class _LocalFakeState extends AppState {
  _LocalFakeState()
    : super(
        vault: Vault(
          directory: Directory('unused'),
          keyStore: InMemoryKeyStore(),
          crypto: CryptoService(),
        ),
      );
  bool added = false;
  @override
  Future<bool> addCalendarEvent({
    String? existingId,
    required String title,
    required DateTime startAt,
    required DateTime endAt,
    String? location,
    int? remindBeforeMinutes,
    String? relatedExamId,
    DateTime? relatedExamAt,
    bool? completed,
  }) async {
    added = true;
    return true;
  }
}

class _FakeModel implements AgentModelClient {
  final List<AgentModelRequest> requests = [];
  @override
  Future<AgentModelResponse> complete(AgentModelRequest request) async {
    requests.add(request);
    return const AgentModelResponse(text: '已记录：明天下午三点交实验报告。');
  }
}

void main() {
  testWidgets('原生 Agent 工作台可 BYOK 注入模型并展示受控运行结果', (tester) async {
    final client = _FakeModel();
    final vault = MemoryAgentKeyVault();
    await vault.write(AgentProvider.openai, 'sk-local-test-key');
    await tester.pumpWidget(
      MaterialApp(
        home: AgentWorkbenchPage(
          client: client,
          keyVault: vault,
          providerSettingsStore: MemoryAgentProviderSettingsStore(),
          toolsOverride: AgentToolRegistry.empty,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('AI 助手'), findsOneWidget);
    expect(find.textContaining('当前模式：BYOK 联网模型'), findsOneWidget);
    expect(find.textContaining('没有任意文件、Shell、进程或系统命令能力'), findsOneWidget);
    final prompt = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.labelText == '告诉 Agent 要处理的事情',
    );
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.enterText(prompt, '明天下午三点添加一个交实验报告的日程');
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tap(find.text('交给 Agent 处理'));
    await tester.pumpAndSettle();
    expect(client.requests, hasLength(1));
    expect(
      client.requests.single.config.systemPrompt,
      startsWith(HostPromptPresets.basePolicy),
    );
    expect(
      client.requests.single.messages.whereType<AgentUserMessage>().single.text,
      contains('交实验报告'),
    );
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.textContaining('已记录：明天下午三点交实验报告'), findsOneWidget);
    expect(find.textContaining('工具调用 0 次'), findsOneWidget);
  });

  testWidgets('从课程详情进入时预填问题并显示选中课程上下文', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AgentWorkbenchPage(
          client: _FakeModel(),
          keyVault: MemoryAgentKeyVault(),
          providerSettingsStore: MemoryAgentProviderSettingsStore(),
          toolsOverride: AgentToolRegistry.empty,
          initialPrompt: '请分析高等数学',
          extraContext: '当前选中课程：高等数学\n时间：星期一 第1-2节',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('当前选中课程：高等数学'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    final prompt = tester.widget<TextField>(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == '告诉 Agent 要处理的事情',
      ),
    );
    expect(prompt.controller?.text, '请分析高等数学');
  });

  test('内存密钥存储按提供商隔离并支持清除，API Key 提供器只返回对应 key', () async {
    final vault = MemoryAgentKeyVault();
    await vault.write(AgentProvider.openai, ' sk-openai ');
    await vault.write(AgentProvider.anthropic, 'sk-anthropic');
    final provider = VaultAgentApiKeyProvider(vault);
    expect(await provider.keyFor(AgentProvider.openai), 'sk-openai');
    expect(await provider.keyFor(AgentProvider.anthropic), 'sk-anthropic');
    await vault.delete(AgentProvider.openai);
    expect(await provider.keyFor(AgentProvider.openai), isNull);
    expect(await provider.keyFor(AgentProvider.anthropic), 'sk-anthropic');
  });
  testWidgets('统一助手本地规则模式离线解析，写前确认后执行并可取消', (tester) async {
    final state = _LocalFakeState();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: AgentWorkbenchPage(
            client: _FakeModel(),
            keyVault: MemoryAgentKeyVault(),
            providerSettingsStore: MemoryAgentProviderSettingsStore(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('本地规则'));
    await tester.pumpAndSettle();
    expect(find.textContaining('当前模式：本地规则（离线）'), findsOneWidget);
    expect(find.text('今天有什么课'), findsOneWidget);
    expect(find.text('考试复习怎么安排'), findsOneWidget);
    final prompt = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.labelText == '告诉 Agent 要处理的事情',
    );
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.enterText(prompt, '明天下午三点开班会');
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('交给 Agent 处理'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('确认执行「添加日程」'), findsOneWidget);
    expect(state.added, isFalse);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(state.added, isFalse);
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.textContaining('已取消，未写入任何数据'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, 500));
    await tester.pumpAndSettle();
    await tester.tap(find.text('交给 Agent 处理'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('确认执行'));
    await tester.pumpAndSettle();
    expect(state.added, isTrue);
    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(find.textContaining('已加入日历：开班会'), findsOneWidget);
  });
}
