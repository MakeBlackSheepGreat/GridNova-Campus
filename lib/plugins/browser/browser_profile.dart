/// P8 浏览器兼容配置模型：模板值离线校验，不宣称已验证真实站点风控兼容。
library;

enum BrowserDeviceClass { phone, tablet, desktop }

class BrowserProfileException implements Exception {
  const BrowserProfileException(this.code, this.message);
  final String code;
  final String message;
}

class BrowserProfile {
  const BrowserProfile({
    required this.id,
    required this.deviceClass,
    required this.userAgent,
    required this.platform,
    required this.platformVersion,
    required this.language,
    required this.timezone,
    required this.viewportWidth,
    required this.viewportHeight,
    required this.devicePixelRatio,
    required this.maxTouchPoints,
  });

  final String id;
  final BrowserDeviceClass deviceClass;
  final String userAgent;
  final String platform;
  final String platformVersion;
  final String language;
  final String timezone;
  final int viewportWidth;
  final int viewportHeight;
  final double devicePixelRatio;
  final int maxTouchPoints;

  bool get declaresMobile => userAgent.contains('Mobile');

  Map<String, String> get headers => {
    'User-Agent': userAgent,
    'Accept-Language': language,
    'Sec-CH-UA-Mobile': deviceClass == BrowserDeviceClass.desktop ? '?0' : '?1',
    'Sec-CH-UA-Platform': '"$platform"',
    'Sec-CH-UA-Platform-Version': '"$platformVersion"',
  };

  List<String> consistencyIssues() {
    final issues = <String>[];
    if (id.isEmpty) issues.add('PROFILE_ID_EMPTY');
    if (userAgent.isEmpty) issues.add('USER_AGENT_EMPTY');
    if (platform.isEmpty) issues.add('PLATFORM_EMPTY');
    if (!RegExp(r'^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})*$').hasMatch(language)) {
      issues.add('LANGUAGE_INVALID');
    }
    if (!RegExp(r'^[A-Za-z_]+/[A-Za-z0-9+_-]+$').hasMatch(timezone)) {
      issues.add('TIMEZONE_INVALID');
    }
    if (viewportWidth < 320 ||
        viewportWidth > 10000 ||
        viewportHeight < 320 ||
        viewportHeight > 10000) {
      issues.add('VIEWPORT_INVALID');
    }
    if (!devicePixelRatio.isFinite ||
        devicePixelRatio < 1 ||
        devicePixelRatio > 6) {
      issues.add('DPR_INVALID');
    }
    if (maxTouchPoints < 0 || maxTouchPoints > 10) {
      issues.add('TOUCH_POINTS_INVALID');
    }
    if (deviceClass == BrowserDeviceClass.phone && !declaresMobile) {
      issues.add('PHONE_UA_NOT_MOBILE');
    }
    if (deviceClass != BrowserDeviceClass.phone && declaresMobile) {
      issues.add('LARGE_SCREEN_UA_CLAIMS_MOBILE');
    }
    if (deviceClass == BrowserDeviceClass.desktop && maxTouchPoints != 0) {
      issues.add('DESKTOP_TOUCH_INCONSISTENT');
    }
    if (deviceClass != BrowserDeviceClass.desktop && maxTouchPoints == 0) {
      issues.add('TOUCH_SCREEN_ZERO_TOUCH');
    }
    return issues;
  }

  void validate() {
    final issues = consistencyIssues();
    if (issues.isNotEmpty) {
      throw BrowserProfileException('PROFILE_INCONSISTENT', issues.join(','));
    }
  }

  Map<String, Object?> toJson() {
    validate();
    return {
      'headers': headers,
      'id': id,
      'deviceClass': deviceClass.name,
      'language': language,
      'timezone': timezone,
      'viewport': [viewportWidth, viewportHeight],
      'devicePixelRatio': devicePixelRatio,
      'maxTouchPoints': maxTouchPoints,
    };
  }
}

/// 与 P4 canonicalJson 独立的小型确定性序列化，避免浏览器层依赖 SDK。
String canonical(Object? value) {
  if (value == null || value is num || value is bool || value is String) {
    return _jsonEncodePrimitive(value);
  }
  if (value is List) return '[${value.map(canonical).join(',')}]';
  if (value is Map) {
    final keys = value.keys.map((key) => key.toString()).toList()..sort();
    return '{${keys.map((key) => '${_jsonEncodePrimitive(key)}:${canonical(value[key])}').join(',')}}';
  }
  throw const BrowserProfileException('PROFILE_INVALID', '仅支持 JSON 值');
}

String _jsonEncodePrimitive(Object? value) {
  if (value is String) {
    final escaped = value
        .replaceAll('\\', '\\\\')
        .replaceAll('"', '\\"')
        .replaceAll('\n', '\\n');
    return '"$escaped"';
  }
  return value.toString();
}

abstract final class BrowserProfileCatalog {
  static const phone = BrowserProfile(
    id: 'phone-chrome-android15',
    deviceClass: BrowserDeviceClass.phone,
    userAgent:
        'Mozilla/5.0 (Linux; Android 15; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Mobile Safari/537.36',
    platform: 'Android',
    platformVersion: '15.0.0',
    language: 'zh-CN',
    timezone: 'Asia/Shanghai',
    viewportWidth: 412,
    viewportHeight: 915,
    devicePixelRatio: 2.625,
    maxTouchPoints: 5,
  );

  static const tablet = BrowserProfile(
    id: 'tablet-chrome-android15',
    deviceClass: BrowserDeviceClass.tablet,
    userAgent:
        'Mozilla/5.0 (Linux; Android 15; Tablet) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36',
    platform: 'Android',
    platformVersion: '15.0.0',
    language: 'zh-CN',
    timezone: 'Asia/Shanghai',
    viewportWidth: 1062,
    viewportHeight: 677,
    devicePixelRatio: 1.0,
    maxTouchPoints: 5,
  );

  static const desktop = BrowserProfile(
    id: 'desktop-chrome-windows',
    deviceClass: BrowserDeviceClass.desktop,
    userAgent:
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36',
    platform: 'Windows',
    platformVersion: '10.0.0',
    language: 'zh-CN',
    timezone: 'Asia/Shanghai',
    viewportWidth: 1366,
    viewportHeight: 768,
    devicePixelRatio: 1.0,
    maxTouchPoints: 0,
  );

  static const all = [phone, tablet, desktop];
}
