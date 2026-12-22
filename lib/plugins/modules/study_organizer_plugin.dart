/// 学习组织插件：仅保留通用提醒设置入口；培养方案由第三方校本插件提供。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../ui/notification_page.dart';
import '../../ui/state/app_state.dart';
import '../../ui/widgets/settings_kit.dart';
import '../plugin_kernel.dart';
import '../ui_contracts.dart';

const String studyReminderPluginId = 'studyOrganizer.reminder';
void installStudyOrganizerPlugin(PluginInstaller i) {
  switch (i.pluginId) {
    case studyReminderPluginId:
      i.contribute(
        Slots.settingsEntry,
        SettingsEntryContribution(
          id: studyReminderPluginId,
          section: 'studyOrganizer',
          order: 20,
          builder: (context) {
            final state = context.read<AppState>();
            return SettingsTile(
              icon: Icons.notifications_none_rounded,
              title: '提醒',
              subtitle: state.notificationsEnabled
                  ? '上课提醒 · 提前 ${state.notifyBeforeMinutes} 分钟'
                  : '未开启',
              onTap: () => showNotificationPage(context),
            );
          },
        ),
      );
  }
}
