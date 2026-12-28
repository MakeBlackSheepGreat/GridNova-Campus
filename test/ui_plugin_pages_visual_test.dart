import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/agent/agent_chat_history.dart';
import 'package:gridnova_campus/plugins/agent/agent_chat_images.dart';
import 'package:gridnova_campus/plugins/agent/agent_chat_preferences.dart';
import 'package:gridnova_campus/plugins/agent/agent_key_vault.dart';
import 'package:gridnova_campus/plugins/agent/agent_provider_settings.dart';
import 'package:gridnova_campus/plugins/agent/agent_types.dart';
import 'package:gridnova_campus/plugins/agent/deepseek_account_auth.dart';
import 'package:gridnova_campus/plugins/app_plugins.dart';
import 'package:gridnova_campus/plugins/browser/browser_settings_page.dart';
import 'package:gridnova_campus/ui/agent_workbench_page.dart';
import 'package:gridnova_campus/ui/ai_chat_page.dart';
import 'package:gridnova_campus/ui/plugin_manager_page.dart';
import 'package:gridnova_campus/ui/plugin_store_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:gridnova_campus/ui/theme.dart';
import 'package:gridnova_campus/ui/widgets/plugin_surface_card.dart';
import 'package:gridnova_campus/ui/widgets/theme_page_kit.dart';
import 'package:provider/provider.dart';

Widget _narrowApp(Widget home) {
  return MaterialApp(
    theme: AppTheme.light(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: const TextScaler.linear(1.3)),
      child: child!,
    ),
    home: home,
  );
}

void _expectThemeShell(WidgetTester tester, String title) {
  expect(find.byType(ThemePageBackdrop), findsWidgets);
  final appBar = tester.widget<AppBar>(find.byType(AppBar));
  expect(appBar.centerTitle, isTrue);
  expect(appBar.backgroundColor, Colors.transparent);
  expect(appBar.elevation, 0);
  expect(appBar.titleTextStyle?.fontSize, 20);
  expect(appBar.titleTextStyle?.fontWeight, FontWeight.w700);
  expect(find.text(title), findsOneWidget);
}

Future<void> _scrollToEnd(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.drag(find.byType(ListView).first, const Offset(0, -420));
    await tester.pumpAndSettle();
  }
  expect(tester.takeException(), isNull);
}

void main() {
  setUp(() async {
    await appPlugins.detachStore();
    AppTheme.apply(Brightness.light);
  });
  tearDown(() async {
    await appPlugins.detachStore();
  });

  testWidgets('插件管理和商店页在 360dp 与文本放大下保持主题页骨架', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_narrowApp(const PluginManagerPage()));
    await tester.pumpAndSettle();
    _expectThemeShell(tester, '插件管理');
    expect(find.text('内置模块'), findsOneWidget);
    expect(find.byType(PluginSurfaceCard), findsWidgets);
    await _scrollToEnd(tester);

    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      _narrowApp(
        ChangeNotifierProvider<AppState>.value(
          value: state,
          child: PluginStorePage(
            loader: () async => '{"schemaVersion":1,"plugins":[]}',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    _expectThemeShell(tester, '插件商店');
    expect(find.byType(PluginSurfaceCard), findsWidgets);
    await _scrollToEnd(tester);
  });

  testWidgets('浏览器设置页使用主题页渐变、顶栏和 24 圆角卡片', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      _narrowApp(
        ChangeNotifierProvider<AppState>.value(
          value: state,
          child: const BrowserSettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    _expectThemeShell(tester, '浏览器');
    // 浏览器设置的行项卡片已并入主题页卡片体系（ThemePageCard 24 圆角）。
    expect(find.byType(ThemePageCard), findsNWidgets(2));
    expect(find.textContaining('当前默认：'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AI 工作台 360dp 大字号可滚动且不溢出', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _narrowApp(
        AgentWorkbenchPage(
          keyVault: MemoryAgentKeyVault(),
          providerSettingsStore: MemoryAgentProviderSettingsStore(),
          toolsOverride: AgentToolRegistry.empty,
        ),
      ),
    );
    await tester.pumpAndSettle();
    _expectThemeShell(tester, 'AI 助手');
    expect(find.text('对话模式'), findsOneWidget);
    expect(find.text('模型与接口'), findsOneWidget);
    expect(find.byType(PluginSurfaceCard), findsWidgets);
    await _scrollToEnd(tester);

    // 滚到底之后「对话模式」分段条已滚出视口，先回到顶部再切换模式。
    await tester.drag(find.byType(ListView).first, const Offset(0, 2400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('本地规则'));
    await tester.pumpAndSettle();
    expect(find.text('输入任务'), findsOneWidget);
    await _scrollToEnd(tester);
  });

  testWidgets('AI 对话页外层壳对齐主题页且保留历史与操作入口', (tester) async {
    final original = AppTheme.isDark ? Brightness.dark : Brightness.light;
    addTearDown(() => AppTheme.apply(original));
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _narrowApp(
        AiChatPage(
          keyVault: MemoryAgentKeyVault(),
          historyStore: MemoryAgentChatHistoryStore(),
          preferencesStore: MemoryAgentChatPreferencesStore(),
          imageStore: MemoryAgentChatImageStore(),
          accountStore: MemoryDeepSeekAccountStore(),
          toolsOverride: AgentToolRegistry.empty,
        ),
      ),
    );
    await tester.pumpAndSettle();
    _expectThemeShell(tester, 'AI 助手');
    expect(find.byTooltip('历史对话'), findsOneWidget);
    expect(find.byTooltip('新对话'), findsOneWidget);
    expect(find.byTooltip('模型与工具设置'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
