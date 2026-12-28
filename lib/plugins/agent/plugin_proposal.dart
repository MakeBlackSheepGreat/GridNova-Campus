/// P9 插件提案对象：校验声明式草稿并区分待确认与已确认宿主草稿。
library;

import 'dart:convert';

import '../contracts/plugin_manifest.dart';
import '../runtime/plugin_package_bridge.dart';
import '../sdk/plugin_package.dart';
import 'agent_types.dart';

class PluginProposal {
  PluginProposal._(this.package, this.manifest, this.flows, this.views);

  final PluginPackage package;
  final Map<String, Object?> manifest;
  final Map<String, Object?> flows;
  final Map<String, Object?> views;

  String get pluginId => package.pluginId;
  String get version => package.version;
  String get digest => package.digest;

  factory PluginProposal.fromPtcValue(Object? value) {
    try {
      if (value is! Map) {
        throw const PluginSdkException('PROPOSAL_INVALID', '提案须为对象');
      }
      if (value.keys.toSet().difference(const {
            'manifest',
            'flows',
            'views',
          }).isNotEmpty ||
          value.length != 3) {
        throw const PluginSdkException(
          'PROPOSAL_INVALID',
          '提案须恰好包含 manifest、flows、views',
        );
      }
      final manifest = _map(value['manifest']);
      final flows = _map(value['flows']);
      final views = _map(value['views']);
      final package = PluginPackage.fromSources(
        manifest: manifest,
        flows: flows,
        views: views,
      );
      final external = package.toExternalPlugin();
      if (external.manifest.id != package.pluginId) {
        throw const AgentException('PROPOSAL_INVALID', 'IDENTITY_MISMATCH');
      }
      return PluginProposal._(
        package,
        _deepCopy(manifest),
        _deepCopy(flows),
        _deepCopy(views),
      );
    } on PluginSdkException catch (error) {
      throw AgentException('PROPOSAL_INVALID', error.code);
    } on PluginFailure catch (error) {
      throw AgentException('PROPOSAL_INVALID', error.code);
    }
  }

  Map<String, Object?> preview() => {
    'draft': true,
    'pluginId': package.pluginId,
    'version': package.version,
    'hostRange': package.hostRange,
    'digest': package.digest,
    'permissionCount': manifest['permissions'] is List
        ? (manifest['permissions'] as List).length
        : 0,
    'flowCount': flows['flows'] is Map ? (flows['flows'] as Map).length : 0,
    'pageCount': views['pages'] is Map ? (views['pages'] as Map).length : 0,
    'requiresUserConfirmation': true,
  };

  /// 用户确认只创建内存中的宿主草稿对象；打包签名、写盘、安装不属于这里。
  ApprovedPluginDraft approve({required bool confirmed}) {
    if (!confirmed) {
      throw const AgentException('USER_CONFIRMATION_REQUIRED', '插件草稿须由用户显式确认');
    }
    return ApprovedPluginDraft._(package);
  }
}

Map<String, Object?> _map(Object? value) {
  if (value is Map) {
    return value.map((key, item) => MapEntry(key.toString(), item));
  }
  throw const PluginSdkException(
    'PROPOSAL_INVALID',
    'proposal sections must be objects',
  );
}

Map<String, Object?> _deepCopy(Map<String, Object?> source) =>
    (jsonDecode(jsonEncode(source)) as Map).cast<String, Object?>();

class ApprovedPluginDraft {
  ApprovedPluginDraft._(this.package);
  final PluginPackage package;
  String get pluginId => package.pluginId;
  String get version => package.version;
  String get digest => package.digest;
  List<int> get artifactBytes => package.bytes.toList(growable: false);
}
