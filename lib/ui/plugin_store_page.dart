/// 插件商店：从多个 GitHub / AtomGit 发现仓库获取签名索引并展示功能、大小、权限与隐私声明。
library;

import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/app_version.dart';
import '../plugins/marketplace/marketplace_discovery.dart';
import '../plugins/marketplace/plugin_marketplace.dart';
import '../plugins/marketplace/plugin_store_service.dart';
import '../plugins/contracts/plugin_manifest.dart';
import '../plugins/runtime/plugin_package_bridge.dart';
import '../plugins/sdk/plugin_package.dart';
import '../plugins/sdk/plugin_source.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/plugin_surface_card.dart';
import 'widgets/settings_kit.dart';
import 'widgets/theme_page_kit.dart';

class PluginStorePage extends StatefulWidget {
  const PluginStorePage({super.key, this.loader, this.store});
  final Future<String> Function()? loader;

  /// 测试注入；生产为空时使用 AppState 持有的真实安装服务。
  final PluginStoreService? store;
  @override
  State<PluginStorePage> createState() => _PluginStorePageState();
}

class _PluginStorePageState extends State<PluginStorePage> {
  final Map<String, Map<String, Object?>> _plugins = {};
  PluginMarketplaceConfig _config = PluginMarketplaceConfig.defaults;
  String? _error;
  bool _loading = true;
  bool _started = false;
  AppState? _state;
  PluginStoreService? _service;
  final Map<String, InstalledPlugin> _installed = {};
  String? _busyKey;
  String? _importError;
  String? _importFileName;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _state = context.read<AppState>();
    _service = widget.store ?? _state?.pluginStore;
    if (!_started) {
      _started = true;
      _config = PluginMarketplaceConfig.decode(
        _state!.settings.pluginMarketConfig,
      );
      _load(auto: _config.isDue(DateTime.now()));
    }
  }

  Future<void> _save(PluginMarketplaceConfig next) async {
    setState(() => _config = next);
    await _state?.updatePluginMarketConfig(next.encode());
  }

  Future<void> _load({bool auto = false}) async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    final found = <String, Map<String, Object?>>{};
    var any = false;
    var nextConfig = _config;
    final hasEnabledRepository = _config.repositories.any((r) => r.enabled);
    if (widget.loader != null) {
      try {
        _merge(found, await widget.loader!(), '自定义索引', null);
        any = true;
      } catch (_) {}
    } else {
      final transport = RetryingPluginSourceTransport(
        HttpPluginSourceTransport(timeout: const Duration(seconds: 15)),
      );
      try {
        for (final repo in _config.repositories.where((r) => r.enabled)) {
          try {
            final text = await _fetch(transport, repo.catalogUrl);
            final catalogName = _catalogName(text);
            _merge(
              found,
              text,
              catalogName ?? repo.name,
              Uri.parse(repo.catalogUrl),
            );
            if (catalogName != null && catalogName != repo.name) {
              nextConfig = nextConfig.rename(repo.id, catalogName);
            }
            any = true;
          } on PluginSdkException {
            continue;
          } catch (_) {
            continue;
          }
        }
      } finally {
        transport.close();
      }
    }
    if (!mounted) return;
    setState(() {
      _plugins
        ..clear()
        ..addAll(found);
      _loading = false;
      _error = any
          ? null
          : (widget.loader != null || hasEnabledRepository
                ? '启用的发现仓库均无法获取索引，请检查网络或仓库地址'
                : null);
    });
    if (any && widget.loader == null) {
      await _save(nextConfig.copyWith(lastCheckedAt: DateTime.now()));
    }
    await _refreshInstalled();
  }

  Future<String> _fetch(PluginSourceTransport transport, String source) async {
    for (var i = 0; i < 2; i++) {
      try {
        final doc = await transport.get(
          Uri.parse(source),
          maxBytes: 512 * 1024,
        );
        return doc.text;
      } on PluginSdkException catch (e) {
        if (i == 1 || e.code != 'SOURCE_NETWORK_ERROR') rethrow;
      }
    }
    throw const PluginSdkException('MARKET_UNAVAILABLE', '来源不可用');
  }

  void _merge(
    Map<String, Map<String, Object?>> out,
    String text,
    String sourceName,
    Uri? catalogUri,
  ) {
    final root = jsonDecode(text) as Map<String, dynamic>;
    if (root['schemaVersion'] != 1 || root['plugins'] is! List) {
      throw const FormatException();
    }
    var origins = parseCatalogOrigins(root.cast<String, Object?>());
    if (origins.isEmpty && catalogUri != null) {
      origins = _fallbackGithubOrigins(catalogUri);
    }
    for (final item in root['plugins'] as List) {
      final plugin = (item as Map).cast<String, Object?>();
      final key = '${plugin['id'] ?? ''}@${plugin['version'] ?? ''}';
      if (plugin['id'] is String && !out.containsKey(key)) {
        out[key] = {...plugin, '_sourceName': sourceName, '_origins': origins};
      }
    }
  }

  String? _catalogName(String text) {
    try {
      final root = jsonDecode(text);
      if (root is! Map) return null;
      final value = root['name'];
      if (value is! String) return null;
      final name = value.trim();
      if (name.isEmpty || name.length > 40) return null;
      return name;
    } catch (_) {
      return null;
    }
  }

  /// 对缺少 repositories 的基础测试目录，仅从 GitHub raw 目录地址推导来源。
  List<CatalogOrigin> _fallbackGithubOrigins(Uri catalogUri) {
    final segments = catalogUri.pathSegments;
    if (catalogUri.host != 'raw.githubusercontent.com' ||
        segments.length < 4 ||
        segments.last != 'catalog.json') {
      return const [];
    }
    final owner = segments[0];
    final repo = segments[1];
    final ref = segments[2];
    return [
      CatalogOrigin(
        source: PluginSourceRef(
          provider: PluginSourceProvider.github,
          owner: owner,
          repo: repo,
          ref: ref,
        ),
        rawBase: 'https://raw.githubusercontent.com/$owner/$repo/$ref/',
        refQuery: '',
      ),
    ];
  }

  Future<void> _refreshInstalled() async {
    final service = _service;
    if (service == null) return;
    try {
      final items = await service.listInstalled();
      if (!mounted) return;
      setState(() {
        _installed
          ..clear()
          ..addEntries(items.map((p) => MapEntry(p.pluginId, p)));
      });
    } catch (_) {
      // 列表刷新失败不覆盖目录；安装按钮仍可重试并暴露具体错误。
    }
  }

  /// 失败原因保留错误码：界面要能直接看到 `VERSION_CONFLICT` 这类可诊断的码，
  /// 而不是只有一句含糊的"操作未完成"。
  String _friendlyError(Object error) {
    if (error is MarketException) return '${error.code}：${error.message}';
    if (error is PluginSdkException) return '${error.code}：${error.message}';
    return '${error.runtimeType}：操作未完成，请稍后重试';
  }

  Future<void> _installOrUpdate(PluginCatalogEntry entry) async {
    final service = _service;
    if (service == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('插件安装服务尚未就绪')));
      return;
    }
    final key = '${entry.id}@${entry.version}';
    if (_busyKey != null) return;
    setState(() => _busyKey = key);
    try {
      // 版本门禁需要当前基础软件版本；读不到时传空串，门禁放行（不阻塞安装）。
      final prepared = await service.downloadAndVerify(
        entry,
        appVersion: AppVersion.version == '—' ? '' : AppVersion.version,
      );
      await _installPrepared(
        service: service,
        prepared: prepared,
        displayName: entry.name,
        sourceLabel: entry.sourceName.isEmpty ? '发现仓库' : entry.sourceName,
        supportedAppVersions: entry.supportedAppVersions,
        tags: entry.tags,
        sha256: entry.sha256,
      );
    } catch (error) {
      if (mounted) {
        setState(
          () => _importError = '安装 ${entry.id} 失败 · ${_friendlyError(error)}',
        );
      }
    } finally {
      if (mounted) setState(() => _busyKey = null);
    }
  }

  /// 从本地签名 zip 包导入：只读取用户选择的压缩包，不访问网络；仍需确认发布者与权限。
  Future<void> _importLocalBundle() async {
    final service = _service;
    if (service == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('插件安装服务尚未就绪')));
      return;
    }
    if (_busyKey != null) return;
    setState(() {
      _importError = null;
      _importFileName = null;
    });
    try {
      final selected = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['zip'],
        dialogTitle: '选择签名插件压缩包（.gnplugin.zip）',
      );
      if (selected.isEmpty) {
        debugPrint('[plugin-import] picker returned empty (no file selected)');
        return;
      }
      if (!mounted) return;
      final file = selected.single;
      setState(() {
        _busyKey = 'local-import';
        _importFileName = file.name;
      });
      final bytes = await file.readAsBytes();
      final prepared = await service.prepareLocalBundle(
        bytes,
        fileName: file.name,
      );
      // 安装写入前先做一次完整深解析（清单 + 流程 + 视图）。
      // 解析不过就抛出，安装记录一个字节都不会写，避免留下"装了但加载不出来"的幽灵记录。
      final plugin = prepared.package.toExternalPlugin(
        hostVersion: service.hostVersion,
      );
      await _installPrepared(
        service: service,
        prepared: prepared,
        displayName: plugin.manifest.name,
        sourceLabel: '本地压缩包 ${file.name}',
        supportedAppVersions: '',
        tags: const [],
        sha256: sha256Hex(prepared.package.bytes),
      );
    } catch (error) {
      debugPrint('[plugin-import] failed: $error');
      if (mounted) {
        setState(
          () => _importError =
              '导入 ${_importFileName ?? '本地压缩包'} 失败 · ${_friendlyError(error)}',
        );
      }
    } finally {
      if (mounted && _busyKey == 'local-import') {
        setState(() => _busyKey = null);
      }
    }
  }

  Future<void> _installPrepared({
    required PluginStoreService service,
    required ResolvedPluginCandidate prepared,
    required String displayName,
    required String sourceLabel,
    required String supportedAppVersions,
    required List<String> tags,
    required String sha256,
  }) async {
    final plugin = prepared.package.toExternalPlugin(
      hostVersion: service.hostVersion,
    );
    final existing = await service.installed(prepared.package.pluginId);
    if (!mounted) return;
    final trusted = await service.isTrustedPublisher(prepared.publisher.keyId);
    if (!mounted) return;
    final permissions = plugin.manifest.permissions;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          existing == null ? '确认安装 $displayName' : '确认更新 $displayName',
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('版本 ${prepared.package.version} · 来自 $sourceLabel'),
              if (supportedAppVersions.isNotEmpty)
                Text('支持基础软件 $supportedAppVersions'),
              if (tags.isNotEmpty) Text('标签：${tags.join(' · ')}'),
              const SizedBox(height: 8),
              Text('发布者 ${prepared.publisher.keyId}'),
              Text(trusted ? '该发布者已被你信任' : '首次信任该发布者：请核对指纹后再确认'),
              const SizedBox(height: 8),
              Text(
                '权限：${permissions.isEmpty ? '无' : permissions.map((p) => p.origins.isEmpty ? p.capability.wireName : '${p.capability.wireName} (${p.origins.join(', ')})').join('、')}',
              ),
              const SizedBox(height: 8),
              Text('制品 SHA-256：$sha256'),
              const SizedBox(height: 8),
              const Text('只有经摘要与 Ed25519 验签通过的制品才会写入应用私有目录；安装后可在插件管理中停用或卸载。'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(existing == null ? '信任并安装' : '信任并更新'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await service.installOrUpdate(
      prepared,
      userApproved: true,
      permissionsConfirmed: true,
    );
    await _refreshInstalled();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          existing == null ? '已安装 $displayName' : '已更新 $displayName',
        ),
      ),
    );
  }

  Future<void> _addRepository() async {
    final url = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('添加发现仓库'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: url,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'GitHub / AtomGit 仓库链接',
                helperText: '例如 https://github.com/owner/repo',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('添加'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _save(_config.add('', url.text));
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e is FormatException ? e.message : '添加失败')),
        );
      }
    }
  }

  String _intervalLabel(int m) => m < 1440 ? '${m ~/ 60} 小时' : '${m ~/ 1440} 天';
  @override
  Widget build(BuildContext context) {
    final last = _config.lastCheckedAt;
    return ThemePageScaffold(
      title: '插件商店',
      body: RefreshIndicator(
        onRefresh: _load,
        child: ThemePageListView(
          children: [
            const ThemePageSectionLabel('插件发现与自动检查'),
            PluginSurfaceCard(
              children: [
                SettingsTile(
                  icon: Icons.update_rounded,
                  title: '自动检查插件更新',
                  subtitle: last == null
                      ? '尚未完成检查'
                      : '上次检查 ${last.toLocal().toString().substring(0, 16)}',
                  trailing: Switch(
                    value: _config.autoCheckEnabled,
                    onChanged: (v) =>
                        _save(_config.copyWith(autoCheckEnabled: v)),
                  ),
                ),
                const SettingsDivider(),
                SettingsTile(
                  icon: Icons.schedule_rounded,
                  title: '检查间隔',
                  // 当前值由右侧下拉承载，副标题放说明，避免同一行重复两次「1 天」。
                  subtitle: '多久自动检查一次发现仓库',
                  // DropdownButton 自带一条默认下划线，直接放进行尾会在
                  // 卡片上画出一道孤零零的横线；这里连同 isDense 一起去掉。
                  trailing: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      value: _config.intervalMinutes,
                      isDense: true,
                      items: [
                        for (final m
                            in PluginMarketplaceConfig.allowedIntervals)
                          DropdownMenuItem(
                            value: m,
                            child: Text(_intervalLabel(m)),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          _save(_config.copyWith(intervalMinutes: v));
                        }
                      },
                    ),
                  ),
                ),
                for (final r in _config.repositories) ...[
                  const SettingsDivider(),
                  SettingsTile(
                    icon: Icons.folder_outlined,
                    title: r.name,
                    subtitle: r.catalogUrl,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Checkbox(
                          value: r.enabled,
                          onChanged: (v) =>
                              _save(_config.setEnabled(r.id, v ?? false)),
                        ),
                        IconButton(
                          tooltip: '移除发现仓库',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _save(_config.remove(r.id)),
                        ),
                      ],
                    ),
                  ),
                ],
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: TextButton.icon(
                      onPressed: _addRepository,
                      icon: const Icon(Icons.add),
                      label: const Text('添加发现仓库'),
                    ),
                  ),
                ),
              ],
            ),
            ThemePageSectionLabel(
              '可用插件 · ${_plugins.length}',
              trailing: OutlinedButton.icon(
                onPressed: _busyKey == null ? _importLocalBundle : null,
                icon: const Icon(Icons.archive_outlined, size: 18),
                label: const Text('导入压缩包'),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 0),
              child: Text(
                '支持带签名的 .gnplugin.zip 离线包，导入时仍会校验摘要与 Ed25519 签名。',
                style: AppTheme.caption.copyWith(
                  fontSize: 12.5,
                  height: 1.45,
                  color: AppTheme.textSecondary.withValues(alpha: 0.78),
                ),
              ),
            ),
            const SizedBox(height: 8),
            if (_importError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _StateRow(
                  icon: Icons.report_gmailerrorred_rounded,
                  title: _importError!,
                  subtitle: '该插件未写入安装记录。修正插件或改用新版本号后重试。',
                  actionLabel: '知道了',
                  onAction: () async => setState(() => _importError = null),
                ),
              ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _StateRow(
                  icon: Icons.error_outline_rounded,
                  title: _error!,
                  subtitle: '插件索引读取失败，可重试或检查发现仓库地址',
                  actionLabel: '重试',
                  onAction: _load,
                ),
              ),
            if (!_loading && _error == null && _plugins.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _StateRow(
                  icon: Icons.storefront_outlined,
                  title: _config.repositories.isEmpty
                      ? '尚未添加发现仓库'
                      : (_config.repositories.any((r) => r.enabled)
                            ? '已启用的仓库暂无插件'
                            : '尚未启用发现仓库'),
                  subtitle: _config.repositories.isEmpty
                      ? '可添加发现仓库，或使用上方「导入压缩包」离线安装已签名插件'
                      : (_config.repositories.any((r) => r.enabled)
                            ? '稍后重试，或添加新的发现仓库'
                            : '勾选启用已有仓库，或添加新的发现仓库'),
                  actionLabel: _config.repositories.isEmpty
                      ? '添加第一个仓库'
                      : '刷新索引',
                  onAction: _config.repositories.isEmpty
                      ? _addRepository
                      : _load,
                ),
              ),
            for (final p in _plugins.values) _pluginCard(p),
          ],
        ),
      ),
    );
  }

  Widget _pluginCard(Map<String, Object?> p) {
    final features = (p['features'] is List)
        ? (p['features'] as List).join(' · ')
        : '';
    final tags = (p['tags'] is List)
        ? (p['tags'] as List).whereType<String>().toList()
        : const <String>[];
    final hostRange = p['hostRange']?.toString() ?? '';
    final supportedAppVersions = p['supportedAppVersions']?.toString() ?? '';
    final channel = p['channel']?.toString() ?? 'stable';
    final privacy = p['privacy'] is Map ? p['privacy'] as Map : const {};
    final size = p['sizeBytes'] is int
        ? '${((p['sizeBytes'] as int) / 1024).toStringAsFixed(1)} KiB'
        : '未声明';
    final entry = PluginCatalogEntry.tryParse(p);
    final installed = _installed[p['id']];
    final sameVersion =
        entry != null && installed?.activeVersion == entry.version;
    final key = entry == null ? '' : '${entry.id}@${entry.version}';
    final busy = _busyKey == key && entry != null;
    final canAct = entry != null && !sameVersion && _busyKey == null;
    final installedVersion = installed == null
        ? null
        : SemVer.tryParse(installed.activeVersion);
    final catalogVersion = entry == null
        ? null
        : SemVer.tryParse(entry.version);
    final newer =
        installedVersion != null &&
        catalogVersion != null &&
        catalogVersion > installedVersion;
    final label = entry == null
        ? '来源未声明'
        : sameVersion
        ? '已安装'
        : installed == null
        ? '安装'
        : newer
        ? '更新'
        : '已安装';
    final actionable = canAct && label != '已安装';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PluginSurfaceCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              (p['name'] ?? p['id'] ?? '').toString(),
              style: AppTheme.title,
            ),
            const SizedBox(height: 6),
            Text(
              (p['summary'] ?? p['description'] ?? '').toString(),
              style: AppTheme.caption.copyWith(
                fontSize: 12.5,
                height: 1.45,
                color: AppTheme.textSecondary.withValues(alpha: 0.78),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '插件版本 ${p['version'] ?? '-'} · $channel · ${p['functionType'] ?? ''} / ${p['category'] ?? ''}',
              style: AppTheme.caption.copyWith(
                fontSize: 12.5,
                height: 1.45,
                color: AppTheme.textSecondary.withValues(alpha: 0.78),
              ),
            ),
            Text(
              '支持基础软件 ${supportedAppVersions.isEmpty ? '未声明' : supportedAppVersions} · 插件协议 ${hostRange.isEmpty ? '未声明' : hostRange}',
              style: AppTheme.caption.copyWith(
                fontSize: 12.5,
                height: 1.45,
                color: AppTheme.textSecondary.withValues(alpha: 0.78),
              ),
            ),
            if (tags.isNotEmpty)
              Text(
                '标签：${tags.join(' · ')}',
                style: AppTheme.caption.copyWith(
                  fontSize: 12.5,
                  height: 1.45,
                  color: AppTheme.textSecondary.withValues(alpha: 0.78),
                ),
              ),
            Text(
              '安装包 $size · 权限 ${(p['permissions'] is List && (p['permissions'] as List).isEmpty) ? '无' : '需宿主确认'}',
              style: AppTheme.caption.copyWith(
                fontSize: 12.5,
                height: 1.45,
                color: AppTheme.textSecondary.withValues(alpha: 0.78),
              ),
            ),
            if (features.isNotEmpty)
              Text(
                '功能：$features',
                style: AppTheme.caption.copyWith(
                  fontSize: 12.5,
                  height: 1.45,
                  color: AppTheme.textSecondary.withValues(alpha: 0.78),
                ),
              ),
            Text(
              '隐私：采集账号=${privacy['collectsAccount']}，Cookie=${privacy['collectsCookies']}，学业数据=${privacy['readsAcademicData']}',
              style: AppTheme.caption.copyWith(
                fontSize: 12.5,
                height: 1.45,
                color: AppTheme.textSecondary.withValues(alpha: 0.78),
              ),
            ),
            const SizedBox(height: 10),
            if (installed != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '已安装 ${installed.activeVersion} · ${installed.enabled ? '已启用' : '已停用'}${installed.previousVersion == null ? '' : ' · 可回滚到 ${installed.previousVersion}'}',
                  style: AppTheme.caption,
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '发布者 ${p['publisherKeyId'] ?? '未声明'}',
                    style: AppTheme.caption,
                  ),
                ),
                FilledButton(
                  onPressed: actionable ? () => _installOrUpdate(entry) : null,
                  child: busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(label),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 插件商店的加载失败 / 空态行：标题 + 说明 + 一个可执行的操作。
class _StateRow extends StatelessWidget {
  const _StateRow({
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
        SettingsTile(icon: icon, title: title, subtitle: subtitle),
        // 操作按钮放到文字下方右对齐：360dp 窄屏下与两行说明并排会互相挤压。
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: FilledButton(
              onPressed: () => onAction(),
              child: Text(actionLabel),
            ),
          ),
        ),
      ],
    );
  }
}
