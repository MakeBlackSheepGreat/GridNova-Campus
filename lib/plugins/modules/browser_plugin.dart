/// 浏览器核心原生插件：提供内置 WebView 与默认链接打开策略。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../ui/state/app_state.dart';
import '../../ui/widgets/empty_state.dart';
import '../../ui/widgets/settings_kit.dart';
import '../plugin_kernel.dart';
import '../ui_contracts.dart';
import '../browser/browser_settings_page.dart';

const String browserPluginId = 'browser';

void installBrowserPlugin(PluginInstaller i) {
  if (i.pluginId != browserPluginId) return;
  i.contribute(
    Slots.settingsSection,
    SettingsSectionContribution(
      id: 'browser.settings.section',
      order: 30,
      builder: (context) {
        final state = context.watch<AppState>();
        final builtIn = state.browserOpenMode != 'external';
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SectionLabel('浏览器'),
            SettingsCard(
              children: [
                SettingsTile(
                  icon: Icons.public_rounded,
                  title: '默认打开链接',
                  subtitle: builtIn
                      ? '内置浏览器 · 右上角可切换外部浏览器'
                      : '外部浏览器 · 仍可按链接优先内置',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const BrowserSettingsPage(),
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    ),
  );
}
