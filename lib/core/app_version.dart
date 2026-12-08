/// 应用版本号的唯一来源。
///
/// ## 为什么需要这个
///
/// 之前版本号散在三处：
///   * `pubspec.yaml` 的 `version:`（真正打进 APK 的）
///   * `about_dialog.dart` 的 `kAppVersion` 常量
///   * `settings_page.dart` 里写死的 `'v0.1.0'`
///
/// 三处不同步，于是软件内同时出现了 v0.1.0 和 v2.2.0——
/// 用户看到两个版本号，不知道哪个是对的。
///
/// 现在统一从 `package_info_plus` 读**运行时**版本，
/// 也就是 `pubspec.yaml` 里写的那一个，改版本只需要改一处。
library;

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

class AppVersion {
  const AppVersion._();

  static String _version = '';
  static String _build = '';

  /// 形如 `2.2.0`。
  static String get version => _version.isEmpty ? '—' : _version;

  /// 构建号，形如 `10`。
  static String get build => _build;

  /// 形如 `v2.2.0`。
  static String get display => _version.isEmpty ? 'v—' : 'v$_version';

  /// 形如 `v2.2.0 (10)`。
  static String get full => _version.isEmpty
      ? 'v—'
      : 'v$_version${_build.isEmpty ? '' : ' ($_build)'}';

  /// 启动时调一次。
  ///
  /// 失败不抛异常——版本号读不到不该阻塞启动，
  /// 界面会显示 `v—` 而不是崩溃。
  static Future<void> load() async {
    try {
      final info = await PackageInfo.fromPlatform();
      _version = info.version;
      _build = info.buildNumber;
    } catch (e) {
      debugPrint('[version] 读取失败: $e');
    }
  }
}
