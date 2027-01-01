/// 内置插件管理：仅展示已经通过插件树贡献入口或页面的模块，避免给出无效开关。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../plugins/app_plugins.dart';
import '../plugins/marketplace/plugin_marketplace.dart';
import '../plugins/marketplace/plugin_store_service.dart';
import '../plugins/plugin_kernel.dart';
import '../plugins/runtime/external_plugin.dart';
import '../plugins/contracts/plugin_manifest.dart';
import 'declarative_plugin_run_page.dart';
import 'external_plugin_page.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/plugin_surface_card.dart';
import 'widgets/settings_kit.dart';
import 'widgets/theme_page_kit.dart';

class PluginManagerPage extends StatefulWidget {
  const PluginManagerPage({super.key, this.store});

  /// 测试注入；生产为空时使用 AppState 持有的真实安装服务。
  final PluginStoreService? store;
  @override
  State<PluginManagerPage> createState() => _PluginManagerPageState();
}

class _PluginManagerPageState extends State<PluginManagerPage> {
  final Set<String> _busy = {};
  final Set<String> _thirdBusy = {};
  PluginStoreService? _store;
  List<InstalledPlugin> _thirdParty = const [];
  final Map<String, ExternalPluginManifest> _thirdManifests = {};
  final Map<String, ExternalPlugin> _thirdPlugins = {};
  final Map<String, Set<String>> _tlsExceptionOrigins = {};
  final Set<String> _authorizedIds = {};
  bool _thirdLoaded = false;
  String? _thirdError;

  /// 已安装但加载不出来的插件：pluginId → 失败原因。
  /// 以前这种情况被 catch 静默吞掉，界面上看起来"没装"，用户只能靠 logcat 猜。
  final Map<String, String> _thirdBroken = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_store == null) {
      PluginStoreService? resolved = widget.store;
      if (resolved == null) {
        try {
          resolved = context.read<AppState>().pluginStore;
        } catch (_) {
          resolved = null;
        }
      }
      _store = resolved;
      if (resolved != null) _loadThirdParty();
    }
  }

  Future<void> _loadThirdParty() async {
    final store = _store;
    if (store == null) return;
    try {
      final items = await store.listInstalled();
      final manifests = <String, ExternalPluginManifest>{};
      final plugins = <String, ExternalPlugin>{};
      final tlsOrigins = <String, Set<String>>{};
      final authorized = <String>{};
      final broken = <String, String>{};
      for (final item in items) {
        try {
          final plugin = await store.describeInstalled(item.pluginId);
          manifests[item.pluginId] = plugin.manifest;
          plugins[item.pluginId] = plugin;
          final permissions = plugin.manifest.permissions;
          try {
            final origins = await store.consentStore.tlsExceptionOriginsFor(
              pluginId: item.pluginId,
              publisherKeyId: plugin.publisherKeyId,
              source: plugin.source,
              permissions: permissions,
            );
            if (origins.isNotEmpty) tlsOrigins[item.pluginId] = origins;
          } catch (_) {}
          if (permissions.isEmpty) {
            authorized.add(item.pluginId);
          } else {
            try {
              if (await store.consentStore.hasRuntimeAuthorization(
                pluginId: item.pluginId,
                publisherKeyId: plugin.publisherKeyId,
                source: plugin.source,
                permissions: permissions,
              )) {
                authorized.add(item.pluginId);
              }
            } catch (_) {}
          }
        } catch (error) {
          // 旧版插件或损坏包缺少可读清单时仍保留安装与管理能力，但必须把失败原因留下来。
          broken[item.pluginId] = error is MarketException
              ? '${error.code}：${error.message}'
              : error.toString();
        }
      }
      if (!mounted) return;
      setState(() {
        _thirdParty = items;
        _thirdManifests
          ..clear()
          ..addAll(manifests);
        _thirdPlugins
          ..clear()
          ..addAll(plugins);
        _tlsExceptionOrigins
          ..clear()
          ..addAll(tlsOrigins);
        _authorizedIds
          ..clear()
          ..addAll(authorized);
        _thirdBroken
          ..clear()
          ..addAll(broken);
        _thirdLoaded = true;
        _thirdError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _thirdLoaded = true;
        _thirdError = error is MarketException ? error.message : '第三方插件列表读取失败';
      });
    }
  }

  String _errorText(Object error) =>
      error is MarketException ? error.message : '操作未完成，请稍后重试';

  Future<void> _runThird(String id, Future<void> Function() action) async {
    if (_thirdBusy.contains(id)) return;
    setState(() => _thirdBusy.add(id));
    try {
      await action();
      await _loadThirdParty();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('操作失败：${_errorText(error)}')));
      }
    } finally {
      if (mounted) setState(() => _thirdBusy.remove(id));
    }
  }

  Future<void> _uninstallThird(InstalledPlugin plugin) async {
    final purge = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('卸载 ${plugin.pluginId}？'),
        content: const Text('默认保留该插件的私有数据，重新安装后可继续使用。选择“清除数据并卸载”会同时删除其私有数据。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(null),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('保留数据卸载'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('清除数据并卸载'),
          ),
        ],
      ),
    );
    if (purge == null || !mounted) return;
    await _runThird(plugin.pluginId, () async {
      await _store!.uninstall(plugin.pluginId, purgeData: purge);
    });
  }

  Future<void> _revokeThirdConsent(InstalledPlugin plugin) async {
    final store = _store;
    if (store == null) return;
    await _runThird(plugin.pluginId, () async {
      await store.revokeConsent(plugin.pluginId);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已撤回运行授权，下次运行将重新确认')));
    });
  }

  Future<void> _grantThirdConsent(InstalledPlugin plugin) async {
    final store = _store;
    if (store == null) return;
    final external = _thirdPlugins[plugin.pluginId];
    final permissions =
        external?.manifest.permissions ??
        _thirdManifests[plugin.pluginId]?.permissions ??
        const <PermissionRequest>[];
    if (permissions.isEmpty) return;
    await _runThird(plugin.pluginId, () async {
      await store.consentStore.remember(
        pluginId: plugin.pluginId,
        publisherKeyId: external?.publisherKeyId,
        source: external?.source,
        permissions: permissions,
        kind: 'manager',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已启用运行授权')));
    });
  }

  Future<void> _revokeTlsException(
    InstalledPlugin plugin,
    String origin,
  ) async {
    final store = _store;
    if (store == null) return;
    await _runThird(plugin.pluginId, () async {
      final external = _thirdPlugins[plugin.pluginId];
      final permissions =
          external?.manifest.permissions ??
          _thirdManifests[plugin.pluginId]?.permissions ??
          const <PermissionRequest>[];
      AppState? appState;
      try {
        appState = context.read<AppState>();
      } catch (_) {}
      if (appState != null && identical(appState.pluginStore, store)) {
        await appState.revokePluginTlsException(plugin.pluginId, origin);
      } else {
        await store.consentStore.revokeTlsExceptionConsent(
          pluginId: plugin.pluginId,
          publisherKeyId: external?.publisherKeyId,
          source: external?.source ?? plugin.source,
          permissions: permissions,
          origin: origin,
        );
        await appState?.refreshPluginTransportPolicy();
      }
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已撤回自签证书例外，立即恢复严格校验')));
    });
  }

  Future<void> _toggle(GridPlugin plugin, bool value) async {
    if (_busy.contains(plugin.id)) return;
    setState(() => _busy.add(plugin.id));
    try {
      await appPlugins.setEnabled(plugin.id, value);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('插件状态保存失败，已保留原状态')));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(plugin.id));
    }
  }

  Future<void> _resetDefaults() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('恢复插件默认状态？'),
        content: const Text('只清除所有插件的启停/选项覆盖与设置入口排序，不删除课程、成绩、插件业务数据或其他设置。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('恢复默认'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await appPlugins.resetOverrides();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('恢复默认失败，已保留原插件状态')));
      }
    }
  }

  bool _requirementsMet(GridPlugin plugin) =>
      plugin.requires.every(appPlugins.isEnabled);
  @override
  Widget build(BuildContext context) {
    return ThemePageScaffold(
      title: '插件管理',
      actions: [
        ListenableBuilder(
          listenable: appPlugins,
          builder: (context, _) {
            final hasOverrides = appPlugins.flagOverrides.isNotEmpty;
            // 禁用时给出原因，否则用户只看到一个灰按钮。
            return Tooltip(
              message: hasOverrides
                  ? '清除所有插件的启停/选项覆盖'
                  : '当前没有需要恢复的覆盖项',
              child: TextButton(
                onPressed: _busy.isEmpty && hasOverrides
                    ? _resetDefaults
                    : null,
                child: const Text('恢复默认'),
              ),
            );
          },
        ),
      ],
      body: ListenableBuilder(
        listenable: appPlugins,
        builder: (context, _) {
          final roots =
              appPlugins.roots
                  .where((root) => implementedPluginIds.contains(root.id))
                  .toList()
                ..sort((a, b) {
                  final byCategory = a.category.index.compareTo(
                    b.category.index,
                  );
                  return byCategory != 0
                      ? byCategory
                      : a.title.compareTo(b.title);
                });
          final categories = <PluginCategory, List<GridPlugin>>{};
          for (final root in roots) {
            categories.putIfAbsent(root.category, () => []).add(root);
          }
          return ThemePageListView(
            children: [
              if (_store != null) ...[
                ThemePageSectionLabel('第三方插件 · ${_thirdParty.length}'),
                if (!_thirdLoaded)
                  const PluginSurfaceCard(
                    children: [
                      Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    ],
                  ),
                if (_thirdError != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _StatusCard(
                      icon: Icons.error_outline_rounded,
                      title: _thirdError!,
                      subtitle: '第三方插件列表读取失败',
                      actionLabel: '重试',
                      onAction: _loadThirdParty,
                    ),
                  ),
                if (_thirdLoaded && _thirdError == null && _thirdParty.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _StatusCard(
                      icon: Icons.extension_outlined,
                      title: '尚未安装第三方插件',
                      subtitle: '在插件商店中选择插件，核对发布者与权限后安装。',
                      actionLabel: '刷新列表',
                      onAction: _loadThirdParty,
                    ),
                  ),
                for (final plugin in _thirdParty) _buildThirdParty(plugin),
                const SizedBox(height: 4),
              ],
              const ThemePageSectionLabel('内置模块'),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 10,
                ),
                child: Text(
                  '当前启停管理已经迁入插件外壳的内置模块与入口。分组与类型来自插件自身声明；停用只撤对应入口或页面。',
                  style: AppTheme.caption.copyWith(
                    fontSize: 12.5,
                    height: 1.45,
                    color: AppTheme.textSecondary.withValues(alpha: 0.78),
                  ),
                ),
              ),
              for (final group in categories.entries) ...[
                ThemePageSectionLabel(
                  '${group.key.label} · ${group.value.length}',
                ),
                for (final root in group.value) _buildModule(root),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildThirdParty(InstalledPlugin plugin) {
    final busy = _thirdBusy.contains(plugin.pluginId);
    final manifest = _thirdManifests[plugin.pluginId];
    final brokenReason = _thirdBroken[plugin.pluginId];
    final features = manifest?.features ?? const <String>[];
    final subtitleParts = <String>[
      'v${plugin.activeVersion} · ${plugin.enabled ? '已启用' : '已停用'}'
          '${plugin.previousVersion == null ? '' : ' · 可回滚到 ${plugin.previousVersion}'}',
      if (plugin.source != null) '来源 ${plugin.source}',
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PluginSurfaceCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            SettingsTile(
              icon: Icons.extension_outlined,
              title: manifest?.name ?? plugin.pluginId,
              subtitle: subtitleParts.join('\n'),
              trailing: Switch(
                value: plugin.enabled,
                onChanged: busy
                    ? null
                    : (value) => _runThird(plugin.pluginId, () async {
                        await _store!.setEnabled(plugin.pluginId, value);
                      }),
              ),
            ),
            if (brokenReason != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(70, 6, 16, 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 18,
                      color: AppTheme.danger,
                    ),
                    const SizedBox(width: kIconTextGapTight),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '损坏，建议重装：加载失败，该插件不会在应用里生效。',
                            style: AppTheme.caption.copyWith(
                              fontSize: 12.5,
                              height: 1.45,
                              color: AppTheme.danger,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            brokenReason,
                            style: AppTheme.caption.copyWith(
                              fontSize: 11.5,
                              height: 1.4,
                              color: AppTheme.textTertiary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            if (manifest != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(70, 6, 16, 6),
                child: Text(
                  plugin.pluginId,
                  style: AppTheme.caption.copyWith(
                    fontSize: 12.5,
                    height: 1.45,
                    color: AppTheme.textTertiary,
                  ),
                ),
              ),
            if (manifest != null) ...[
              const SettingsDivider(),
              SettingsTile(
                icon: Icons.list_alt_rounded,
                title: '功能与权限',
                subtitle: features.isEmpty
                    ? '发布者、权限与来源'
                    : '${features.length} 项功能 · 发布者、权限与来源',
                trailing: const Icon(Icons.chevron_right_rounded, size: 20),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => _ThirdPartyDetailPage(
                      plugin: plugin,
                      manifest: manifest,
                      features: features,
                      tlsOrigins:
                          _tlsExceptionOrigins[plugin.pluginId] ?? const <String>{},
                      brokenReason: brokenReason,
                    ),
                  ),
                ),
              ),
            ],
            if (_tlsExceptionOrigins[plugin.pluginId]?.isNotEmpty == true) ...[
              const SettingsDivider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(70, 8, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '自签证书例外（仅限以下精确源）',
                      style: AppTheme.caption.copyWith(
                        fontSize: 12.5,
                        height: 1.45,
                        color: AppTheme.textSecondary.withValues(alpha: 0.78),
                      ),
                    ),
                    const SizedBox(height: 4),
                    for (final origin
                        in _tlsExceptionOrigins[plugin.pluginId]!.toList()
                          ..sort())
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              origin,
                              key: Key('tls-origin-$origin'),
                              style: AppTheme.caption.copyWith(
                                fontSize: 12.5,
                                height: 1.45,
                              ),
                            ),
                          ),
                          TextButton(
                            key: Key('revoke-tls-$origin'),
                            onPressed: busy
                                ? null
                                : () => _revokeTlsException(plugin, origin),
                            child: const Text('撤回证书例外'),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 4,
                runSpacing: 4,
                children: [
                  if (plugin.enabled &&
                      (manifest?.contributes.any((c) => c.slot == 'ui.page') ??
                          false))
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => ExternalPluginPage(
                                  pluginId: plugin.pluginId,
                                  store: _store,
                                ),
                              ),
                            ),
                      child: const Text('打开'),
                    ),
                  if (plugin.enabled &&
                      (manifest?.contributes.any(
                            (c) => c.slot == 'source.adapter',
                          ) ??
                          false))
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => DeclarativePluginRunPage(
                                  pluginId: plugin.pluginId,
                                ),
                              ),
                            ),
                      child: const Text('运行同步'),
                    ),
                  if (plugin.previousVersion != null)
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => _runThird(plugin.pluginId, () async {
                              await _store!.rollback(plugin.pluginId);
                            }),
                      child: Text('回滚到 ${plugin.previousVersion}'),
                    ),
                  if (manifest == null)
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => _revokeThirdConsent(plugin),
                      // 危险操作与「回滚」用颜色区分开。
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.danger,
                      ),
                      child: const Text('撤回授权'),
                    ),
                  if (manifest != null && manifest.permissions.isNotEmpty)
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => _authorizedIds.contains(plugin.pluginId)
                                ? _revokeThirdConsent(plugin)
                                : _grantThirdConsent(plugin),
                      style: _authorizedIds.contains(plugin.pluginId)
                          ? TextButton.styleFrom(
                              foregroundColor: AppTheme.danger,
                            )
                          : null,
                      child: Text(
                        _authorizedIds.contains(plugin.pluginId)
                            ? '撤回授权'
                            : '启用运行授权',
                      ),
                    ),
                  TextButton(
                    onPressed: busy ? null : () => _uninstallThird(plugin),
                    style: TextButton.styleFrom(
                      foregroundColor: AppTheme.danger,
                    ),
                    child: const Text('卸载'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModule(GridPlugin root) {
    final rootEnabled = appPlugins.isEnabled(root.id);
    final children = root.children
        .where((child) => implementedPluginIds.contains(child.id))
        .toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PluginSurfaceCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            SettingsTile(
              icon: Icons.widgets_outlined,
              title: root.title,
              subtitle:
                  '${root.functionType.label} · ${root.description.isEmpty ? root.category.label : root.description}',
              trailing: Switch(
                value: rootEnabled,
                onChanged: _busy.contains(root.id)
                    ? null
                    : (value) => _toggle(root, value),
              ),
            ),
            for (final child in children) ...[
              const SettingsDivider(),
              SettingsTile(
                icon: Icons.subdirectory_arrow_right_rounded,
                title: child.title,
                subtitle: rootEnabled
                    ? '${child.functionType.label} · ${child.description.isEmpty ? '迁移中，停用只撤当前入口' : child.description}'
                    : '所属模块已停用；重新启用模块后生效',
                trailing: Switch(
                  value: appPlugins.isEnabled(child.id),
                  onChanged:
                      _busy.contains(child.id) ||
                          !rootEnabled ||
                          !_requirementsMet(child)
                      ? null
                      : (value) => _toggle(child, value),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 插件列表的加载失败 / 空态卡片：标题 + 说明 + 一个可重试的操作。
class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String actionLabel;
  final Future<void> Function() onAction;

  @override
  Widget build(BuildContext context) {
    return PluginSurfaceCard(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SettingsIconBadge(icon: icon),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTheme.body.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: AppTheme.caption.copyWith(
                        fontSize: 12.5,
                        height: 1.45,
                        color: AppTheme.textSecondary.withValues(alpha: 0.78),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              FilledButton(
                onPressed: () => onAction(),
                child: Text(actionLabel),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 已安装第三方插件的二级详情页：功能、权限、发布者与自签证书例外。
class _ThirdPartyDetailPage extends StatelessWidget {
  const _ThirdPartyDetailPage({
    required this.plugin,
    required this.manifest,
    required this.features,
    required this.tlsOrigins,
    this.brokenReason,
  });

  final InstalledPlugin plugin;
  final ExternalPluginManifest manifest;
  final List<String> features;
  final Set<String> tlsOrigins;
  final String? brokenReason;

  @override
  Widget build(BuildContext context) {
    final permissions = manifest.permissions;
    return Scaffold(
      appBar: AppBar(title: Text(manifest.name)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          if (brokenReason != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: PluginSurfaceCard(
                children: [
                  SettingsTile(
                    icon: Icons.warning_amber_rounded,
                    title: '损坏，建议重装',
                    subtitle: brokenReason!,
                  ),
                ],
              ),
            ),
          PluginSurfaceCard(
            padding: EdgeInsets.zero,
            children: [
              SettingsTile(
                icon: Icons.extension_outlined,
                title: plugin.pluginId,
                subtitle: 'v${plugin.activeVersion}',
              ),
              if (plugin.source != null)
                SettingsTile(
                  icon: Icons.link_rounded,
                  title: '来源',
                  subtitle: plugin.source!,
                ),
              // 顶部标题已经是插件名，此处再列一次插件 ID 只是重复；
              // 真正需要 ID 时在「来源」下的路径里已经有了。
            ],
          ),
          const SizedBox(height: 14),
          const ThemePageSectionLabel('功能'),
          PluginSurfaceCard(
            padding: EdgeInsets.zero,
            children: [
              if (features.isEmpty)
                const SettingsTile(
                  icon: Icons.remove_circle_outline,
                  title: '未声明功能',
                  subtitle: '该插件没有声明可展示的功能条目',
                )
              else
                for (final feature in features)
                  SettingsTile(
                    // 原图标是「子目录箭头」，看起来像可展开；功能项只是条目，
                    // 换成对勾圆点更贴近语义。
                    icon: Icons.check_circle_outline_rounded,
                    title: feature,
                    subtitle: '',
                    alignTop: true,
                  ),
            ],
          ),
          const SizedBox(height: 14),
          const ThemePageSectionLabel('权限'),
          PluginSurfaceCard(
            padding: EdgeInsets.zero,
            children: [
              if (permissions.isEmpty)
                const SettingsTile(
                  icon: Icons.lock_open_rounded,
                  title: '无额外权限',
                  subtitle: '该插件只使用本地数据与插件自有存储',
                )
              else
                for (final permission in permissions)
                  SettingsTile(
                    icon: Icons.key_rounded,
                    title: permission.capability.wireName,
                    subtitle: permission.origins.isEmpty
                        ? '无指定源'
                        : permission.origins.join('\n'),
                  ),
            ],
          ),
          if (tlsOrigins.isNotEmpty) ...[
            const SizedBox(height: 14),
            const ThemePageSectionLabel('自签证书例外'),
            PluginSurfaceCard(
              padding: EdgeInsets.zero,
              children: [
                for (final origin in tlsOrigins)
                  SettingsTile(
                    icon: Icons.shield_outlined,
                    title: origin,
                    subtitle: '仅该精确源接受自签证书',
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
