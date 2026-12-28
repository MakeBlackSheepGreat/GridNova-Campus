/// 插件市场发现仓库与自动检查策略。
///
/// 默认不预置任何发现仓库，由用户显式添加 GitHub / AtomGit 仓库链接
/// 或直接的 raw catalog.json 地址。
/// 解码旧配置时保留用户已保存的来源，不在用户未配置或清空后重新回填。
library;

import 'dart:convert';

import '../sdk/plugin_package.dart';
import '../sdk/plugin_source.dart';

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
  static const defaults = PluginMarketplaceConfig(repositories: []);
  static const allowedIntervals = [360, 720, 1440, 4320, 10080];

  /// 接受仓库链接（自动定位 catalog.json）或旧版 raw 清单地址。
  static String validateCatalogUrl(String raw) {
    final trimmed = raw.trim();
    final uri = Uri.tryParse(trimmed);
    final rawCatalog = uri != null && _isRawCatalog(uri);
    if (rawCatalog) return uri.toString();
    try {
      return parsePluginSourceUrl(trimmed).catalogUri.toString();
    } on PluginSdkException catch (error) {
      throw FormatException(
        '仅支持 GitHub / AtomGit 仓库链接或 raw catalog.json 地址：${error.message}',
      );
    }
  }

  static bool _isRawCatalog(Uri uri) {
    if (uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        !uri.hasAuthority ||
        uri.hasFragment) {
      return false;
    }
    final segments = uri.pathSegments;
    if (uri.host == 'raw.githubusercontent.com') {
      return !uri.hasQuery &&
          segments.length >= 4 &&
          segments.last == 'catalog.json';
    }
    if (uri.host != 'api.atomgit.com') return false;
    final repos = segments.indexOf('repos');
    if (repos < 0 ||
        repos + 4 >= segments.length ||
        segments[repos + 3] != 'raw' ||
        segments.last != 'catalog.json') {
      return false;
    }
    if (!uri.hasQuery) return true;
    final ref = uri.queryParameters['ref'];
    return uri.queryParameters.length == 1 && ref != null && ref.isNotEmpty;
  }

  /// 仓库名称留空时，用 owner/repo 生成可读名称。
  static String suggestName(String raw) {
    final trimmed = raw.trim();
    try {
      final source = parsePluginSourceUrl(trimmed);
      return _limitName('${source.owner}/${source.repo}');
    } on PluginSdkException {
      final uri = Uri.tryParse(trimmed);
      final segments = uri?.pathSegments ?? const <String>[];
      if (uri?.host == 'api.atomgit.com') {
        final index = segments.indexOf('repos');
        if (index >= 0 && index + 2 < segments.length) {
          return _limitName('${segments[index + 1]}/${segments[index + 2]}');
        }
      }
      if (segments.length >= 2) {
        return _limitName('${segments.first}/${segments[1]}');
      }
      return '发现仓库';
    }
  }

  static String _limitName(String value) =>
      value.length <= 40 ? value : value.substring(0, 40);

  static String validateName(String raw) {
    final v = raw.trim();
    if (v.isEmpty || v.length > 40) {
      throw const FormatException('仓库名称须为1到40个字符');
    }
    return v;
  }

  PluginMarketplaceConfig add(String name, String url) {
    final catalog = validateCatalogUrl(url);
    final title = name.trim().isEmpty ? suggestName(url) : validateName(name);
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
  PluginMarketplaceConfig rename(String id, String name) => copyWith(
    repositories: [
      for (final r in repositories)
        r.id == id
            ? PluginDiscoveryRepository(
                id: r.id,
                name: validateName(name),
                catalogUrl: r.catalogUrl,
                enabled: r.enabled,
              )
            : r,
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
            if (repos.any((existing) => existing.catalogUrl == r.catalogUrl)) {
              continue;
            }
            repos.add(r);
          } catch (_) {}
        }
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
