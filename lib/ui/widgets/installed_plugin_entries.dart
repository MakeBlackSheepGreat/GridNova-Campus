/// 设置页动态展示已安装且启用的外部插件入口：安装/启用后立即出现，停用/卸载后消失。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../plugins/marketplace/plugin_marketplace.dart';
import '../../plugins/marketplace/plugin_store_service.dart';
import '../../plugins/runtime/external_plugin.dart';
import '../external_plugin_page.dart';
import '../state/app_state.dart';
import '../declarative_plugin_run_page.dart';
import 'empty_state.dart';
import 'settings_kit.dart';

class _InstalledEntry {
  const _InstalledEntry(this.installed, this.plugin);
  final InstalledPlugin installed;
  final ExternalPlugin plugin;
}

class InstalledPluginEntries extends StatefulWidget {
  const InstalledPluginEntries({super.key, this.store});
  final PluginStoreService? store;
  @override
  State<InstalledPluginEntries> createState() => _InstalledPluginEntriesState();
}

class _InstalledPluginEntriesState extends State<InstalledPluginEntries> {
  PluginStoreService? _store;
  Future<List<_InstalledEntry>>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = widget.store ?? context.read<AppState>().pluginStore;
    if (!identical(next, _store)) {
      _store = next;
      _future = _load(next);
    }
  }

  Future<List<_InstalledEntry>> _load(PluginStoreService? store) async {
    if (store == null) return const [];
    List<InstalledPlugin> installed;
    try {
      installed = await store.listInstalled();
    } catch (_) {
      return const [];
    }
    final out = <_InstalledEntry>[];
    for (final item in installed.where((item) => item.enabled)) {
      try {
        final plugin = await store.describeInstalled(item.pluginId);
        out.add(_InstalledEntry(item, plugin));
      } catch (_) {
        // 单个插件损坏不阻塞其他插件的入口展示。
      }
    }
    out.sort(
      (a, b) => a.plugin.manifest.name.compareTo(b.plugin.manifest.name),
    );
    return out;
  }

  Future<void> _open(_InstalledEntry entry) async {
    final allowsRun = entry.plugin.manifest.contributes.any(
      (c) => c.slot == 'source.adapter',
    );
    final allowsPage = entry.plugin.manifest.contributes.any(
      (c) => c.slot == 'ui.page',
    );
    if (!allowsRun && !allowsPage) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => allowsRun
            ? DeclarativePluginRunPage(pluginId: entry.installed.pluginId)
            : ExternalPluginPage(pluginId: entry.installed.pluginId),
      ),
    );
    if (!mounted) return;
    setState(() => _future = _load(_store));
  }

  Future<void> _openView(_InstalledEntry entry, String viewId) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ExternalPluginPage(
          pluginId: entry.installed.pluginId,
          viewId: viewId,
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _future = _load(_store));
  }

  IconData _icon(String? token) => switch (token) {
    'school' => Icons.school_outlined,
    'grid' || 'apps' => Icons.widgets_outlined,
    'chart' || 'insights' => Icons.insights_rounded,
    'calendar' => Icons.calendar_month_outlined,
    'sync' => Icons.sync_rounded,
    'star' => Icons.star_outline_rounded,
    'home' => Icons.home_outlined,
    'cloud' => Icons.cloud_outlined,
    _ => Icons.extension_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final store = widget.store ?? context.read<AppState>().pluginStore;
    if (store == null) return const SizedBox.shrink();
    return FutureBuilder<List<_InstalledEntry>>(
      future: _future,
      builder: (context, snapshot) {
        final entries = snapshot.data ?? const <_InstalledEntry>[];
        if (entries.isEmpty) return const SizedBox.shrink();
        final rows = _buildRows(entries);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionLabel('已安装插件'),
            SettingsCard(
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) const SettingsDivider(),
                  rows[i],
                ],
              ],
            ),
          ],
        );
      },
    );
  }

  List<Widget> _buildRows(List<_InstalledEntry> entries) {
    final rows = <Widget>[];
    for (final entry in entries) {
      final contributions =
          entry.plugin.manifest.contributes
              .where((c) => c.slot == 'settings.entry' && c.label != null)
              .toList()
            ..sort((a, b) => (a.order ?? 0).compareTo(b.order ?? 0));
      if (contributions.isEmpty) {
        rows.add(_tile(entry));
        continue;
      }
      for (final c in contributions) {
        rows.add(
          SettingsTile(
            icon: _icon(c.icon),
            title: c.label!,
            subtitle:
                'v${entry.installed.activeVersion} · ${entry.plugin.manifest.name}',
            onTap: () => _openView(entry, c.view),
          ),
        );
      }
    }
    return rows;
  }

  Widget _tile(_InstalledEntry entry) {
    final manifest = entry.plugin.manifest;
    final canRun = manifest.contributes.any((c) => c.slot == 'source.adapter');
    final canPage = manifest.contributes.any((c) => c.slot == 'ui.page');
    final features = manifest.features.join(' · ');
    final subtitle = <String>[
      'v${entry.installed.activeVersion}',
      if (features.isNotEmpty) features,
      if (canRun) '点按运行同步' else if (canPage) '点按打开插件页面',
    ].join(' · ');
    return SettingsTile(
      icon: canRun ? Icons.sync_rounded : Icons.extension_outlined,
      title: manifest.name,
      subtitle: subtitle,
      onTap: (canRun || canPage) ? () => _open(entry) : null,
    );
  }
}
