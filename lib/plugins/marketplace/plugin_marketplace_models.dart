part of 'plugin_marketplace.dart';

class MarketException implements Exception {
  const MarketException(this.code, this.message);
  final String code;
  final String message;
  @override
  String toString() => 'MarketException($code): $message';
}

class InstalledPlugin implements InstalledPluginRef {
  const InstalledPlugin({
    required this.pluginId,
    required this.activeVersion,
    required this.enabled,
    required this.versions,
    required this.previousVersion,
    required this.source,
  });
  @override
  final String pluginId;
  final String activeVersion;
  @override
  final bool enabled;
  final List<String> versions;
  final String? previousVersion;
  final String? source;

  Map<String, Object?> toJson() => {
    'activeVersion': activeVersion,
    'enabled': enabled,
    'versions': versions,
    'previousVersion': previousVersion,
    'source': source,
  };

  static InstalledPlugin fromJson(String id, Object? raw) {
    if (raw is! Map) {
      throw const MarketException('REGISTRY_INVALID', '插件登记项须为对象');
    }
    final active = raw['activeVersion'];
    final enabled = raw['enabled'];
    final versionsRaw = raw['versions'];
    final previous = raw['previousVersion'];
    final source = raw['source'];
    if (active is! String ||
        SemVer.tryParse(active) == null ||
        enabled is! bool ||
        versionsRaw is! List ||
        versionsRaw.any(
          (item) => item is! String || SemVer.tryParse(item) == null,
        ) ||
        (previous != null &&
            (previous is! String || !versionsRaw.contains(previous))) ||
        (source != null && source is! String)) {
      throw const MarketException('REGISTRY_INVALID', '插件登记字段无效');
    }
    final versions = List<String>.unmodifiable(versionsRaw.cast<String>());
    if (!versions.contains(active)) {
      throw const MarketException('REGISTRY_INVALID', '活跃版本不在已安装版本集合');
    }
    return InstalledPlugin(
      pluginId: id,
      activeVersion: active,
      enabled: enabled,
      versions: versions,
      previousVersion: previous as String?,
      source: source as String?,
    );
  }

  Map<String, Object?> withoutActive() => {
    'enabled': enabled,
    'versions': versions,
    'previousVersion': previousVersion,
    'source': source,
  };
}
