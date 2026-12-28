/// 后台调度所需的安装记录端口：runtime 只声明能力，由市场侧实现，
/// 从而不反向依赖具体市场实现。
library;

import 'package:flutter/foundation.dart' show Listenable;

import '../contracts/plugin_manifest.dart';
import 'external_plugin.dart';

/// 调度器只需要插件的标识与启用状态，端口不暴露安装记录的其余细节。
abstract class InstalledPluginRef {
  String get pluginId;

  bool get enabled;
}

/// 安装记录目录：列出已安装插件、读取已安装清单、查询运行授权。
abstract class InstalledPluginCatalog {
  /// 安装/更新/启停/回滚/卸载/授权变化时通知，调度器据此立即收敛任务记录。
  Listenable get revision;

  Future<List<InstalledPluginRef>> listInstalled();

  Future<ExternalPlugin> describeInstalled(String pluginId);

  Future<bool> hasRuntimeAuthorization({
    required String pluginId,
    String? publisherKeyId,
    String? source,
    required Iterable<PermissionRequest> permissions,
  });
}
