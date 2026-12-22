/// 原生 AI 助手入口：以普通导航页提供统一 BYOK Agent 工作台。
/// 旧的 AI 悬浮球与规则弹层已退役；AI 不再占据底栏中间的特殊球位。
library;

import 'package:flutter/material.dart';

import '../../ui/agent_workbench_page.dart';
import '../plugin_kernel.dart';
import '../ui_contracts.dart';

const String aiAssistantPluginId = 'aiAssistant';

void installAiAssistantPlugin(PluginInstaller i) {
  if (i.pluginId != aiAssistantPluginId) return;
  i.contribute(
    Slots.navTab,
    NavTabContribution(
      id: 'ai',
      label: 'AI',
      icon: Icons.auto_awesome_outlined,
      activeIcon: Icons.auto_awesome_rounded,
      order: 30,
      showAppBar: false,
      useTopSafeArea: true,
      builder: (_) => const AgentWorkbenchPage(),
    ),
  );
}
