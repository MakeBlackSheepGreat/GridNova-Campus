/// 宿主侧插件包桥：SDK 制品到运行时声明式插件的唯一连接点。
///
/// SDK 只负责规范化与制品校验（文件集合、清单、宿主兼容）；声明式
/// flows/views 的深度校验由本桥在安装、启用与运行时路径上完成。
library;

import '../contracts/host_version.dart';
import '../contracts/plugin_manifest.dart';
import '../contracts/plugin_primitives.dart';
import '../sdk/plugin_package.dart';
import 'external_plugin.dart';

extension PluginPackageBridge on PluginPackage {
  /// 解析为宿主运行时对象并按目标宿主版本重新校验。
  ExternalPlugin toExternalPlugin({String hostVersion = kHostProtocolVersion}) {
    try {
      final manifest = ExternalPluginManifest.parse(
        _decodeObject(files['manifest.json']!, 'manifest.json'),
      );
      return ExternalPlugin.fromJson(
        manifestSource: files['manifest.json']!,
        flowsSource: files[manifest.flowsEntry]!,
        viewsSource: files[manifest.viewsEntry]!,
        hostVersion: hostVersion,
      );
    } on PluginFailure catch (failure) {
      throw PluginSdkException(failure.code, failure.message);
    }
  }
}

Map<String, dynamic> _decodeObject(String source, String path) {
  try {
    return decodeStrictJson(
      source,
      code: 'JSON_INVALID',
      message: '$path 不是有效 JSON',
      objectMessage: '$path 顶层必须为对象',
    );
  } on PluginContractException catch (error) {
    throw PluginSdkException(error.code, error.message);
  }
}
