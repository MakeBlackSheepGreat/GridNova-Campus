import 'dart:async';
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
import 'package:gridnova_campus/plugins/agent/deepseek_account_auth.dart';
import 'package:gridnova_campus/ui/agent_workbench_page.dart';

class _FakeAccountStore implements DeepSeekAccountStore {
  _FakeAccountStore([this.session]);

  DeepSeekAccountSession? session;
  int deleted = 0;

  @override
  Future<DeepSeekAccountSession?> read() async => session;

  @override
  Future<void> write(DeepSeekAccountSession session) async {
    this.session = session;
  }

  @override
  Future<void> delete() async {
    deleted++;
    session = null;
  }

  @override
  Future<String> deviceId() async => 'device-test-0001';
}

/// 三态共用一套假客户端：pendingSignIn 时 startSignIn 挂起，直到本地取消。
class _FakeDeepSeekAccountClient extends DeepSeekAccountClient {
  _FakeDeepSeekAccountClient(
    this.fakeStore, {
    this.profile = const DeepSeekAccountProfile(
      id: 'user-1',
      name: '测试账号',
      contact: '13800000000',
    ),
    this.pendingSignIn = false,
    this.balance,
  }) : super(store: fakeStore);

  final _FakeAccountStore fakeStore;
  final DeepSeekAccountProfile? profile;
  final DeepSeekAccountBalance? balance;
  final bool pendingSignIn;
  bool localCancelled = false;

  @override
  Future<DeepSeekAccountSignInAttempt> startSignIn() async {
    final authorizeUrl = Uri.parse(
      '$deepSeekPlatformOrigin/dsh/authorize?authorize_id=test-id',
    );
    if (!pendingSignIn) {
      return DeepSeekAccountSignInAttempt(
        authorizeUrl: authorizeUrl,
        future: Future.value(
          const DeepSeekAccountSession(
            token: 'dsh_test_token',
            issuer: deepSeekPlatformOrigin,
            name: '测试账号',
            contact: '13800000000',
          ),
        ),
        cancel: () async {},
      );
    }
    final completer = Completer<DeepSeekAccountSession>();
    completer.future.ignore();
    return DeepSeekAccountSignInAttempt(
      authorizeUrl: authorizeUrl,
      future: completer.future,
      cancel: () async {
        localCancelled = true;
        if (!completer.isCompleted) {
          completer.completeError(
            const AgentException(
              'DEEPSEEK_ACCOUNT_CANCELLED',
              '已取消 DeepSeek 账号登录',
            ),
          );
        }
      },
    );
  }

  @override
  Future<DeepSeekAccountProfile?> fetchProfile(String token) async => profile;

  @override
  Future<DeepSeekAccountBalance?> fetchBalance(String token) async => balance;

  @override
  Future<void> signOut() async {
    await fakeStore.delete();
  }
}

Widget _workbench({
  required DeepSeekAccountClient accountClient,
  required DeepSeekAccountStore accountStore,
  DeepSeekBrowserLauncher? openBrowser,
}) {
  // 主题页卡片（GlassCard）需要 AppState 才能取玻璃开关，工作台页面本身不读它。
  final state = _LocalFakeState();
  addTearDown(state.dispose);
  return ChangeNotifierProvider<AppState>.value(
    value: state,
    child: MaterialApp(
      home: AgentWorkbenchPage(
        keyVault: MemoryAgentKeyVault(),
        accountClient: accountClient,
        accountStore: accountStore,
        openBrowser: openBrowser ?? (uri) async => true,
        providerSettingsStore: MemoryAgentProviderSettingsStore(),
        toolsOverride: AgentToolRegistry.empty,
      ),
    ),
  );
}

Future<void> _selectDeepSeekProvider(WidgetTester tester) async {
  await tester.ensureVisible(find.text('OpenAI 兼容'));
  await tester.tap(find.text('OpenAI 兼容'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('DeepSeek 官方 API').last);
  await tester.pumpAndSettle();
}

String? _fieldValue(WidgetTester tester, String label) {
  final finder = find.byWidgetPredicate(
    (widget) => widget is TextField && widget.decoration?.labelText == label,
  );
  return tester.widget<TextField>(finder).controller?.text;
}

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

Future<void> _reveal(
  WidgetTester tester,
  Finder finder, {
  double delta = 240,
}) async {
  await tester.scrollUntilVisible(
    finder,
    delta,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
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
    await _reveal(tester, prompt);
    await tester.enterText(prompt, '明天下午三点添加一个交实验报告的日程');
    await _reveal(tester, find.text('交给 Agent 处理'));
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
    await _reveal(tester, find.textContaining('已记录：明天下午三点交实验报告'));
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
    await _reveal(
      tester,
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == '告诉 Agent 要处理的事情',
      ),
    );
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
    await _reveal(tester, prompt);
    await tester.enterText(prompt, '明天下午三点开班会');
    await _reveal(tester, find.text('交给 Agent 处理'));
    await tester.tap(find.text('交给 Agent 处理'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('确认执行「添加日程」'), findsOneWidget);
    expect(state.added, isFalse);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(state.added, isFalse);
    await _reveal(tester, find.textContaining('已取消，未写入任何数据'));
    expect(find.textContaining('已取消，未写入任何数据'), findsOneWidget);
    await _reveal(tester, find.text('交给 Agent 处理'), delta: -240);
    await tester.tap(find.text('交给 Agent 处理'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('确认执行'));
    await tester.pumpAndSettle();
    expect(state.added, isTrue);
    await _reveal(tester, find.textContaining('已加入日历：开班会'));
    expect(find.textContaining('已加入日历：开班会'), findsOneWidget);
  });

  testWidgets('DeepSeek 官方账号未登录态提供登录与改用 API Key 两个入口', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = _FakeAccountStore();
    await tester.pumpWidget(
      _workbench(
        accountClient: _FakeDeepSeekAccountClient(store),
        accountStore: store,
      ),
    );
    await tester.pumpAndSettle();
    await _selectDeepSeekProvider(tester);
    await _reveal(tester, find.text('登录 DeepSeek 官方账号'));
    expect(find.textContaining('不必填 API Key'), findsOneWidget);
    expect(find.text('改用 API Key'), findsOneWidget);
    expect(find.text('刷新资料'), findsNothing);
    expect(find.text('退出登录'), findsNothing);
  });

  testWidgets('等待浏览器授权时显示倒计时与取消，取消后回到未登录态', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = _FakeAccountStore();
    final client = _FakeDeepSeekAccountClient(store, pendingSignIn: true);
    var launches = 0;
    await tester.pumpWidget(
      _workbench(
        accountClient: client,
        accountStore: store,
        openBrowser: (uri) async {
          launches++;
          return true;
        },
      ),
    );
    await tester.pumpAndSettle();
    await _selectDeepSeekProvider(tester);
    await _reveal(tester, find.text('登录 DeepSeek 官方账号'));
    await tester.tap(find.text('登录 DeepSeek 官方账号'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(launches, 1);
    expect(find.textContaining('已在浏览器打开授权页'), findsOneWidget);
    expect(find.textContaining('剩余'), findsOneWidget);
    expect(find.text('重新打开浏览器'), findsOneWidget);

    await tester.tap(find.text('重新打开浏览器'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(launches, 2);
    // 等「已重新打开」的 SnackBar 自己消失，避免它盖住下面的取消按钮。
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(client.localCancelled, isTrue);
    expect(await store.read(), isNull);
    expect(find.textContaining('已取消 DeepSeek 账号登录'), findsOneWidget);
    expect(find.text('登录 DeepSeek 官方账号'), findsOneWidget);
  });

  testWidgets('登录成功后 provider 自动切到 DeepSeek 账号模式', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = _FakeAccountStore();
    await tester.pumpWidget(
      _workbench(
        accountClient: _FakeDeepSeekAccountClient(store),
        accountStore: store,
      ),
    );
    await tester.pumpAndSettle();
    await _selectDeepSeekProvider(tester);
    await _reveal(tester, find.text('登录 DeepSeek 官方账号'));
    await tester.tap(find.text('登录 DeepSeek 官方账号'));
    await tester.pumpAndSettle();

    expect((await store.read())?.token, 'dsh_test_token');
    expect(
      _fieldValue(tester, '完整接口地址（HTTPS）'),
      deepSeekAccountMessagesEndpoint,
    );
    await _reveal(tester, find.text('刷新资料'));
    expect(find.text('测试账号'), findsOneWidget);
    expect(find.text('platform.deepseek.com'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    expect(find.text('模型请求使用账号凭据'), findsOneWidget);
    expect(find.textContaining('切换到 DeepSeek 账号模式'), findsWidgets);
  });

  testWidgets('已登录态显示头像首字、issuer 域与余额，退出登录前需要确认', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = _FakeAccountStore(
      const DeepSeekAccountSession(
        token: 'dsh_saved_token',
        issuer: deepSeekPlatformOrigin,
        name: '王小明',
        contact: 'w***@example.com',
      ),
    );
    final client = _FakeDeepSeekAccountClient(
      store,
      profile: const DeepSeekAccountProfile(
        id: 'user-9',
        name: '王小明',
        contact: 'w***@example.com',
      ),
      balance: const DeepSeekAccountBalance(currency: '¥', total: '12.34'),
    );
    await tester.pumpWidget(
      _workbench(accountClient: client, accountStore: store),
    );
    await tester.pumpAndSettle();
    await _selectDeepSeekProvider(tester);
    await _reveal(tester, find.text('刷新资料'));
    expect(find.text('王小明'), findsOneWidget);
    expect(find.text('王'), findsOneWidget);
    expect(find.text('platform.deepseek.com'), findsOneWidget);
    expect(find.text('¥ 12.34'), findsOneWidget);

    await _reveal(tester, find.widgetWithText(TextButton, '退出登录'));
    await tester.tap(find.widgetWithText(TextButton, '退出登录'));
    await tester.pumpAndSettle();
    expect(find.text('退出 DeepSeek 官方账号？'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '退出登录'));
    await tester.pumpAndSettle();

    expect(store.deleted, 1);
    expect(await store.read(), isNull);
    await _reveal(tester, find.text('登录 DeepSeek 官方账号'));
    expect(find.text('登录 DeepSeek 官方账号'), findsOneWidget);
  });
}
