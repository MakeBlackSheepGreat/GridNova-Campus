/// 生产环境的更新控制器装配。测试通过构造函数注入假设备与假下载器。
library;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:path_provider/path_provider.dart';

import '../core/app_version.dart';
import '../platform/platform_bridge.dart';
import 'update_client.dart';
import 'update_controller.dart';
import 'update_device.dart';

AppUpdateController createLiveUpdateController() {
  return AppUpdateController(
    client: UpdateClient(userAgent: 'GridNova-Campus/${AppVersion.version}'),
    loadDevice: () => collectUpdateDevice(
      currentVersion: AppVersion.version,
      currentBuild: AppVersion.build,
      isDebug: kDebugMode,
    ),
    loadDirectory: getTemporaryDirectory,
    installApk: (path) async {
      final result = await PlatformBridge.installUpdateApk(path);
      return switch (result) {
        ApkInstallStatus.started => UpdateInstallOutcome.started,
        ApkInstallStatus.permissionRequired =>
          UpdateInstallOutcome.permissionRequired,
        ApkInstallStatus.failed => UpdateInstallOutcome.failed,
      };
    },
  );
}
