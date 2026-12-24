import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/agent/agent_chat_history.dart';
import 'package:gridnova_campus/plugins/agent/agent_key_vault.dart';
import 'package:gridnova_campus/plugins/agent/agent_types.dart';
import 'package:gridnova_campus/ui/ai_chat_page.dart';

class _ReplyClient implements AgentModelClient {
  _ReplyClient(this.reply);
  final String reply;
  final List<AgentModelRequest> requests = [];

  @override
  Future<AgentModelResponse> complete(AgentModelRequest request) async {
    requests.add(request);
    return AgentModelResponse(text: '回复$reply');
  }
}

class _DelayedClient implements AgentModelClient {
  final Completer<AgentModelResponse> completer =
      Completer<AgentModelResponse>();

  @override
  Future<AgentModelResponse> complete(AgentModelRequest request) =>
      completer.future;
}

bool _hasSelectable(WidgetTester tester, String needle) => tester
    .widgetList<SelectableText>(find.byType(SelectableText))
    .any((widget) => (widget.data ?? '').contains(needle));

void main() {
  test('文件历史：保存后重新读取保留会话、消息与 reasoning，且不含 Key 字段', () async {
    final dir = await Directory.systemTemp.createTemp('agent_chat_history_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final now = DateTime.utc(2026, 12, 24, 8);
    final store = FileAgentChatHistoryStore(dir);
    await store.saveSessions([
      AgentChatSessionRecord(
        id: 's1',
        title: '怎么复习',
        createdAt: now,
        updatedAt: now,
        messages: const [
          AgentChatMessageRecord(role: 'user', text: '怎么复习'),
          AgentChatMessageRecord(
            role: 'assistant',
            text: '先看目录',
            reasoning: '整理知识点',
          ),
        ],
      ),
    ]);
    final reopened = FileAgentChatHistoryStore(dir);
    final loaded = await reopened.loadSessions();
    expect(loaded, hasLength(1));
    expect(loaded.single.id, 's1');
    expect(loaded.single.title, '怎么复习');
    expect(loaded.single.messages, hasLength(2));
    expect(loaded.single.messages[1].reasoning, '整理知识点');
    expect(loaded.single.messages[1].text, '先看目录');
    final raw = await File(
      '${dir.path}${Platform.pathSeparator}agent_chats'
      '${Platform.pathSeparator}chats.json',
    ).readAsString();
    expect(raw, contains('gridnova.agent-chat-history'));
    expect(raw.toLowerCase(), isNot(contains('api_key')));
    expect(raw.toLowerCase(), isNot(contains('sk-')));
  });

  test('文件历史：损坏或非本格式文件返回空列表', () async {
    final dir = await Directory.systemTemp.createTemp('agent_chat_corrupt_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final folder = Directory('${dir.path}${Platform.pathSeparator}agent_chats');
    await folder.create(recursive: true);
    final file = File('${folder.path}${Platform.pathSeparator}chats.json');
    await file.writeAsString('{bad json');
    expect(await FileAgentChatHistoryStore(dir).loadSessions(), isEmpty);
    await file.writeAsString(jsonEncode({'format': 'other', 'sessions': []}));
    expect(await FileAgentChatHistoryStore(dir).loadSessions(), isEmpty);
  });

  test('文件历史：限制会话数与消息数并保留最近记录', () async {
    final dir = await Directory.systemTemp.createTemp('agent_chat_limit_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final now = DateTime.utc(2026, 12, 24);
    final store = FileAgentChatHistoryStore(dir);
    await store.saveSessions([
      for (var i = 0; i < kAgentChatHistoryMaxSessions + 5; i++)
        AgentChatSessionRecord(
          id: 's$i',
          title: '会话 $i',
          createdAt: now,
          updatedAt: now,
          messages: const [],
        ),
    ]);
    final loaded = await FileAgentChatHistoryStore(dir).loadSessions();
    expect(loaded.length, kAgentChatHistoryMaxSessions);
  });

  testWidgets('对话页保存会话、列出历史、切换、重命名与删除', (tester) async {
    final vault = MemoryAgentKeyVault();
    await vault.write(AgentProvider.deepseek, 'sk-test');
    final store = MemoryAgentChatHistoryStore();
    final client = _ReplyClient('A');
    await tester.pumpWidget(
      MaterialApp(
        home: AiChatPage(client: client, keyVault: vault, historyStore: store),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '第一问');
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pumpAndSettle();
    var sessions = await store.loadSessions();
    expect(sessions, hasLength(1));
    expect(sessions.single.title, '第一问');
    expect(sessions.single.messages.first.text, '第一问');
    expect(sessions.single.messages.last.text, '回复A');

    await tester.tap(find.byIcon(Icons.edit_square));
    await tester.pumpAndSettle();
    expect(_hasSelectable(tester, '第一问'), isFalse);
    final secondClient = _ReplyClient('B');
    await tester.pumpWidget(
      MaterialApp(
        home: AiChatPage(
          client: secondClient,
          keyVault: vault,
          historyStore: store,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '第二问');
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pumpAndSettle();
    sessions = await store.loadSessions();
    expect(sessions, hasLength(2));

    await tester.tap(find.byTooltip('历史对话'));
    await tester.pumpAndSettle();
    expect(find.text('历史对话'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(Drawer), matching: find.text('第二问')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(Drawer), matching: find.text('第一问')),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(of: find.byType(Drawer), matching: find.text('第一问')),
    );
    await tester.pumpAndSettle();
    expect(_hasSelectable(tester, '回复A'), isTrue);

    await tester.tap(find.byTooltip('历史对话'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('对话操作').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '期末复习');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    sessions = await store.loadSessions();
    expect(sessions.any((s) => s.title == '期末复习'), isTrue);
    await tester.tap(find.byTooltip('历史对话'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(Drawer), matching: find.text('期末复习')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '继续追问');
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pumpAndSettle();
    sessions = await store.loadSessions();
    expect(
      sessions.firstWhere((s) => s.title == '期末复习').messages,
      hasLength(4),
    );

    await tester.tap(find.byTooltip('历史对话'));
    await tester.pumpAndSettle();
    final target = find.ancestor(
      of: find.text('期末复习'),
      matching: find.byType(ListTile),
    );
    await tester.tap(
      find.descendant(
        of: target,
        matching: find.byIcon(Icons.more_horiz_rounded),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    sessions = await store.loadSessions();
    expect(sessions.any((s) => s.title == '期末复习'), isFalse);
    expect(sessions, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('重启后历史自动恢复最近会话并保留多轮上下文', (tester) async {
    final vault = MemoryAgentKeyVault();
    await vault.write(AgentProvider.deepseek, 'sk-test');
    final store = MemoryAgentChatHistoryStore();
    final now = DateTime.utc(2026, 12, 24, 9);
    await store.saveSessions([
      AgentChatSessionRecord(
        id: 'old',
        title: '旧会话',
        createdAt: now.subtract(const Duration(hours: 2)),
        updatedAt: now.subtract(const Duration(hours: 2)),
        messages: const [
          AgentChatMessageRecord(role: 'user', text: '旧的提问'),
          AgentChatMessageRecord(role: 'assistant', text: '旧的回答'),
        ],
      ),
      AgentChatSessionRecord(
        id: 'new',
        title: '最近会话',
        createdAt: now,
        updatedAt: now,
        messages: const [
          AgentChatMessageRecord(role: 'user', text: '最近的提问'),
          AgentChatMessageRecord(role: 'assistant', text: '最近的回答'),
        ],
      ),
    ]);
    final client = _ReplyClient('C');
    await tester.pumpWidget(
      MaterialApp(
        home: AiChatPage(client: client, keyVault: vault, historyStore: store),
      ),
    );
    await tester.pumpAndSettle();
    expect(_hasSelectable(tester, '最近的回答'), isTrue);
    expect(_hasSelectable(tester, '旧的回答'), isFalse);
    await tester.enterText(find.byType(TextField).first, '继续问');
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pumpAndSettle();
    expect(client.requests.single.messages, hasLength(3));
    expect(
      (client.requests.single.messages[1] as AgentAssistantMessage).text,
      '最近的回答',
    );
    final sessions = await store.loadSessions();
    final latest = sessions.firstWhere((s) => s.id == 'new');
    expect(latest.messages, hasLength(4));
    expect(latest.messages.last.text, '回复C');
  });

  testWidgets('生成期间切换会话不会把旧会话消息写入当前会话', (tester) async {
    final vault = MemoryAgentKeyVault();
    await vault.write(AgentProvider.deepseek, 'sk-test');
    final store = MemoryAgentChatHistoryStore();
    final now = DateTime.utc(2026, 12, 24, 10);
    await store.saveSessions([
      AgentChatSessionRecord(
        id: 'old',
        title: '旧会话',
        createdAt: now,
        updatedAt: now,
        messages: const [
          AgentChatMessageRecord(role: 'user', text: '旧问题'),
          AgentChatMessageRecord(role: 'assistant', text: '旧回答'),
        ],
      ),
      AgentChatSessionRecord(
        id: 'other',
        title: '其他会话',
        createdAt: now.subtract(const Duration(minutes: 1)),
        updatedAt: now.subtract(const Duration(minutes: 1)),
        messages: const [
          AgentChatMessageRecord(role: 'user', text: '其他问题'),
          AgentChatMessageRecord(role: 'assistant', text: '其他回答'),
        ],
      ),
    ]);
    final client = _DelayedClient();
    await tester.pumpWidget(
      MaterialApp(
        home: AiChatPage(client: client, keyVault: vault, historyStore: store),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '发给旧会话');
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pump();
    await tester.tap(find.byTooltip('历史对话'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(Drawer), matching: find.text('其他会话')),
    );
    await tester.pumpAndSettle();
    client.completer.complete(const AgentModelResponse(text: '迟到回复'));
    await tester.pumpAndSettle();
    final sessions = await store.loadSessions();
    final other = sessions.firstWhere((s) => s.id == 'other');
    expect(other.messages, hasLength(2));
    expect(other.messages.any((m) => m.text.contains('发给旧会话')), isFalse);
    expect(other.messages.any((m) => m.text.contains('迟到回复')), isFalse);
    final old = sessions.firstWhere((s) => s.id == 'old');
    expect(old.messages.any((m) => m.text == '发给旧会话'), isTrue);
    expect(_hasSelectable(tester, '其他回答'), isTrue);
    expect(_hasSelectable(tester, '发给旧会话'), isFalse);
  });
}
