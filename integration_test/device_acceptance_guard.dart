import 'package:package_info_plus/package_info_plus.dart';

/// 此检查保护应用内操作。Runner 清理所用的包名还需在测试前核对旧 APK。
Future<void> requireDeviceAcceptanceBuild() async {
  if (!const bool.fromEnvironment('GRIDNOVA_DEVICE_ACCEPTANCE') ||
      (await PackageInfo.fromPlatform()).packageName !=
          'cn.gridnova.campus.deviceAcceptance') {
    throw StateError('请使用 tool/android_acceptance.ps1 预构建并校验隔离 APK');
  }
}
