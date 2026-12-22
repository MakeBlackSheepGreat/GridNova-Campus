/// 插件市场发现仓库与自动检查策略；旧保险库缺字段时回退到官方 AtomGit 源与每日检查。
///
/// 插件发布以 GitHub 为主仓库、AtomGit 自动同步；用户端只默认展示 AtomGit 单源。
/// 旧版本保存的双官方源配置会在解码时自动收敛为 AtomGit 单源。
///
/// 2026-12-22 临时测试策略：默认展示一个内置的「西南科技大学插件市场」AtomGit 源，
/// 方便当前测试；后续移除此默认预置即可恢复通用空市场/用户自配置。
library;

import 'dart:convert';

class PluginDiscoveryRepository {
  const PluginDiscoveryRepository({
    required this.id,
    required this.name,
    required this.catalogUrl,
    this.enabled = true,
  });
  final String id;
  final String name;
  final String catalogUrl;
  final bool enabled;
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'catalogUrl': catalogUrl,
    'enabled': enabled,
  };
}

class PluginMarketplaceConfig {
  const PluginMarketplaceConfig({
    required this.repositories,
    this.autoCheckEnabled = true,
    this.intervalMinutes = 1440,
    this.lastCheckedAt,
  });
  final List<PluginDiscoveryRepository> repositories;
  final bool autoCheckEnabled;
  final int intervalMinutes;
  final DateTime? lastCheckedAt;
  static const officialAtomgit = PluginDiscoveryRepository(
    id: 'official-atomgit',
    name: '西南科技大学插件市场',
    catalogUrl:
        'https://api.atomgit.com/api/v5/repos/MakeBlackSheepGreat/GridNova-Campus-SWUST-Plugins/raw/catalog.json?ref=main',
  );
  static const defaults = PluginMarketplaceConfig(
    repositories: [officialAtomgit],
  );

  static const String _legacyOfficialGithubUrl =
      'https://raw.githubusercontent.com/MakeBlackSheepGreat/GridNova-Campus-SWUST-Plugins/main/catalog.json';
  static const allowedIntervals = [360, 720, 1440, 4320, 10080];
  static String validateCatalogUrl(String raw) {
    final uri = Uri.tryParse(raw.trim());
    final ok =
        uri != null &&
        uri.scheme == 'https' &&
        uri.userInfo.isEmpty &&
        uri.hasAuthority &&
        (uri.host == 'raw.githubusercontent.com' ||
            uri.host == 'api.atomgit.com') &&
        !uri.hasFragment;
    if (!ok) {
      throw const FormatException(
        '仅支持无凭据、无片段的 GitHub raw 或 AtomGit raw HTTPS 清单地址',
      );
    }
    return uri.toString();
  }

  static String validateName(String raw) {
    final v = raw.trim();
    if (v.isEmpty || v.length > 40) {
      throw const FormatException('仓库名称须为1到40个字符');
    }
    return v;
  }

  PluginMarketplaceConfig add(String name, String url) {
    final catalog = validateCatalogUrl(url);
    final title = validateName(name);
    if (repositories.any((r) => r.catalogUrl == catalog)) {
      throw const FormatException('该发现仓库已在列表中');
    }
    if (repositories.length >= 20) throw const FormatException('最多添加20个发现仓库');
    return copyWith(
      repositories: [
        ...repositories,
        PluginDiscoveryRepository(
          id: 'custom-${DateTime.now().microsecondsSinceEpoch}',
          name: title,
          catalogUrl: catalog,
        ),
      ],
    );
  }

  PluginMarketplaceConfig remove(String id) => copyWith(
    repositories: [
      for (final r in repositories)
        if (r.id != id) r,
    ],
  );
  PluginMarketplaceConfig setEnabled(String id, bool enabled) => copyWith(
    repositories: [
      for (final r in repositories)
        r.id == id
            ? PluginDiscoveryRepository(
                id: r.id,
                name: r.name,
                catalogUrl: r.catalogUrl,
                enabled: enabled,
              )
            : r,
    ],
  );
  PluginMarketplaceConfig copyWith({
    List<PluginDiscoveryRepository>? repositories,
    bool? autoCheckEnabled,
    int? intervalMinutes,
    DateTime? lastCheckedAt,
    bool clearLastChecked = false,
  }) => PluginMarketplaceConfig(
    repositories: repositories ?? this.repositories,
    autoCheckEnabled: autoCheckEnabled ?? this.autoCheckEnabled,
    intervalMinutes: intervalMinutes ?? this.intervalMinutes,
    lastCheckedAt: clearLastChecked
        ? null
        : (lastCheckedAt ?? this.lastCheckedAt),
  );
  bool isDue(DateTime now) =>
      autoCheckEnabled &&
      repositories.any((r) => r.enabled) &&
      (lastCheckedAt == null ||
          now.difference(lastCheckedAt!) >= Duration(minutes: intervalMinutes));
  String encode() => jsonEncode({
    'repositories': [for (final r in repositories) r.toJson()],
    'autoCheckEnabled': autoCheckEnabled,
    'intervalMinutes': intervalMinutes,
    'lastCheckedAt': lastCheckedAt?.toUtc().toIso8601String(),
  });
  static PluginMarketplaceConfig decode(String raw) {
    try {
      final j = jsonDecode(raw);
      if (j is! Map) return defaults;
      final list = j['repositories'];
      final repos = <PluginDiscoveryRepository>[];
      var hasOfficialAtomgit = false;
      if (list is List) {
        for (final item in list) {
          if (item is! Map) continue;
          try {
            final r = PluginDiscoveryRepository(
              id: item['id'] is String
                  ? item['id'] as String
                  : 'custom-${repos.length}',
              name: validateName(item['name']?.toString() ?? ''),
              catalogUrl: validateCatalogUrl(
                item['catalogUrl']?.toString() ?? '',
              ),
              enabled: item['enabled'] != false,
            );
            // 旧版本默认同时写入 GitHub 与 AtomGit 两个官方源；统一迁移为 AtomGit 单源。
            if (r.id == 'official-github' ||
                r.catalogUrl == _legacyOfficialGithubUrl) {
              continue;
            }
            if (r.id == 'official-atomgit' ||
                r.catalogUrl == officialAtomgit.catalogUrl) {
              if (!hasOfficialAtomgit) {
                repos.add(
                  PluginDiscoveryRepository(
                    id: officialAtomgit.id,
                    name: officialAtomgit.name,
                    catalogUrl: officialAtomgit.catalogUrl,
                    enabled: r.enabled,
                  ),
                );
                hasOfficialAtomgit = true;
              }
              continue;
            }
            repos.add(r);
          } catch (_) {}
        }
      }
      if (!hasOfficialAtomgit) {
        repos.insert(0, officialAtomgit);
      }
      final interval = j['intervalMinutes'];
      final okInterval = interval is int && allowedIntervals.contains(interval);
      return PluginMarketplaceConfig(
        repositories: repos,
        autoCheckEnabled: j['autoCheckEnabled'] is bool
            ? j['autoCheckEnabled'] as bool
            : true,
        intervalMinutes: okInterval ? interval : 1440,
        lastCheckedAt: DateTime.tryParse(
          j['lastCheckedAt']?.toString() ?? '',
        )?.toLocal(),
      );
    } catch (_) {
      return defaults;
    }
  }
}
