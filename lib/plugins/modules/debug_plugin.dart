/// 调试大插件：仅调试构建 + 抓取开关同时满足时贡献设置分组。
library;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';

import '../../debug/debug_page.dart';
import '../../debug/debug_recorder.dart';
import '../../ui/widgets/empty_state.dart';
import '../../ui/widgets/settings_kit.dart';
import '../plugin_kernel.dart';
import '../ui_contracts.dart';

void installDebugPlugin(PluginInstaller i) {
  i.contribute(
    Slots.settingsSection,
    SettingsSectionContribution(
      id: 'debug.fetchCapture.section',
      order: 80,
      builder: (context) {
        if (!kDebugMode) return const SizedBox.shrink();
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SectionLabel('调试工具'),
            SettingsCard(
              children: [
                SettingsTile(
                  icon: Icons.bug_report_outlined,
                  title: '调试面板',
                  subtitle: '导出抓取快照与会话，供 adb 拉取分析',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const DebugPage()),
                  ),
                ),
                const SettingsDivider(),
                SettingsTile(
                  icon: Icons.folder_open_rounded,
                  title: '调试目录',
                  subtitle: DebugRecorder.directory?.path ?? '未初始化',
                  onTap: null,
                ),
              ],
            ),
          ],
        );
      },
    ),
  );
}
