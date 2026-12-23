/// 宿主渲染插件设置贡献的槽位组件。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../plugins/app_plugins.dart';
import '../../plugins/marketplace/plugin_store_service.dart';
import '../../plugins/ui_contracts.dart';
import '../../plugins/plugin_kernel.dart';
import '../state/app_state.dart';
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
class PluginSettingsSections extends StatefulWidget {
  const PluginSettingsSections({super.key});
  @override
  State<PluginSettingsSections> createState() => _PluginSettingsSectionsState();
}

class _PluginSettingsSectionsState extends State<PluginSettingsSections> {
  PluginStoreService? _store;
  Future<bool>? _externalSettings;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = context.read<AppState>();
    final next = state.pluginStore;
    if (!identical(next, _store)) {
      _store?.revision.removeListener(_reload);
      _store = next;
      _store?.revision.addListener(_reload);
      _reload();
    }
  }

  @override
  void dispose() {
    _store?.revision.removeListener(_reload);
    super.dispose();
  }

  void _reload() {
    final store = _store;
    if (store == null) {
      if (mounted) setState(() => _externalSettings = null);
      return;
    }
    final future = _checkExternal(store);
    if (mounted) {
      setState(() {
        _externalSettings = future;
      });
    }
  }

  Future<bool> _checkExternal(PluginStoreService store) async {
    try {
      final installed = await store.listInstalled();
      for (final item in installed.where((p) => p.enabled)) {
        try {
          final plugin = await store.describeInstalled(item.pluginId);
          if (plugin.manifest.contributes.any(
            (c) => c.slot == 'settings.entry',
          )) {
            return true;
          }
        } catch (_) {}
      }
    } catch (_) {}
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _externalSettings,
      builder: (context, snapshot) => ListenableBuilder(
        listenable: appPlugins,
        builder: (context, _) {
          final hideLegacy = snapshot.data == true;
          final sections =
              appPlugins
                  .slot<SettingsSectionContribution>(Slots.settingsSection)
                  .where(
                    (section) => !(hideLegacy && section.id == 'swustLegacy'),
                  )
                  .toList()
                ..sort((a, b) {
                  final byOrder = a.order.compareTo(b.order);
                  return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
                });
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final section in sections) section.builder(context),
            ],
          );
        },
      ),
    );
  }
}
