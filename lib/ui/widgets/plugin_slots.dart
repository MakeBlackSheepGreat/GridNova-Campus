/// 宿主渲染插件设置贡献的槽位组件。
library;

import 'package:flutter/material.dart';

import '../../plugins/app_plugins.dart';
import '../../plugins/ui_contracts.dart';
import '../../plugins/plugin_kernel.dart';
import 'settings_kit.dart';

/// 读取某个分区的设置条目，监听插件启停并放入当前设置卡片。
class PluginSettingsEntries extends StatelessWidget {
  const PluginSettingsEntries({
    super.key,
    required this.section,
    this.trailingDivider = false,
  });

  final String section;
  final bool trailingDivider;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appPlugins,
      builder: (context, _) {
        final entries =
            appPlugins
                .slot<SettingsEntryContribution>(Slots.settingsEntry)
                .where((entry) => entry.section == section)
                .toList()
              ..sort((a, b) {
                final byOrder = a.order.compareTo(b.order);
                return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
              });
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < entries.length; i++) ...[
              if (i > 0) const SettingsDivider(),
              entries[i].builder(context),
            ],
            if (trailingDivider && entries.isNotEmpty) const SettingsDivider(),
          ],
        );
      },
    );
  }
}

/// 渲染完整设置分组贡献，按宿主约定的顺序插入设置页。
class PluginSettingsSections extends StatelessWidget {
  const PluginSettingsSections({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appPlugins,
      builder: (context, _) {
        final sections =
            appPlugins
                .slot<SettingsSectionContribution>(Slots.settingsSection)
                .whereType<SettingsSectionContribution>()
                .toList()
              ..sort((a, b) {
                final byOrder = a.order.compareTo(b.order);
                return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
              });
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [for (final section in sections) section.builder(context)],
        );
      },
    );
  }
}
