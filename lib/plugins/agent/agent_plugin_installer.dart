/// 宿主自主安装服务：Agent 只能提交声明式 JSON 提案，宿主完成校验、
/// 本地发布者签名、持久化安装与启用；Agent 本身不接触工程目录或私钥。
library;

import 'dart:io';

import '../marketplace/plugin_marketplace.dart';
import '../marketplace/plugin_store_service.dart';
import '../runtime/external_plugin.dart';
import '../runtime/plugin_package_bridge.dart';
import '../contracts/plugin_manifest.dart';
import '../sdk/plugin_package.dart';
import '../sdk/plugin_signing.dart';
import '../sdk/plugin_source.dart';
import 'agent_types.dart';
import 'plugin_proposal.dart';

class AgentPluginInstallResult {
  const AgentPluginInstallResult({
    required this.installed,
    required this.manifest,
    required this.digest,
    required this.publisherKeyId,
  });
  final InstalledPlugin installed;
  final ExternalPluginManifest manifest;
  final String digest;
  final String publisherKeyId;
}

/// 生成插件统一由宿主本地发布者密钥签名；首次安装会写入市场信任存储，
/// 之后每次更新都复验同一发布者与制品身份。
class AgentPluginInstaller {
  AgentPluginInstaller({required this.store})
    : rootDirectory = store.rootDirectory;

  final PluginStoreService store;
  final Directory rootDirectory;

  static const String localPublisherDirectory = 'agent_publisher';

  File get _keyFile => File(
    '${rootDirectory.path}${Platform.pathSeparator}$localPublisherDirectory${Platform.pathSeparator}signing-key.json',
  );

  Future<PublisherKeyPair> _publisherKey() async {
    try {
      if (await _keyFile.exists()) {
        return PublisherKeyPair.fromPrivateJson(await _keyFile.readAsString());
      }
      final pair = await PublisherKeyPair.generate();
      await _keyFile.parent.create(recursive: true);
      await _keyFile.writeAsString(await pair.toPrivateJson(), flush: true);
      return pair;
    } on AgentException {
      rethrow;
    } catch (_) {
      throw const AgentException('PUBLISHER_KEY_UNAVAILABLE', '本地插件发布者密钥初始化失败');
    }
  }

  /// 安装或升级一个结构化提案。`allowPermissioned` 由宿主用户策略决定；
  /// 默认只允许无权限或纯声明式静态插件，申请网络/浏览器/存储权限时拒绝。
  Future<AgentPluginInstallResult> installFromProposal(
    Object? proposal, {
    required bool confirmed,
    bool allowPermissioned = false,
  }) async {
    if (!confirmed) {
      throw const AgentException('USER_CONFIRMATION_REQUIRED', '安装插件须由用户确认');
    }
    final draft = PluginProposal.fromPtcValue(proposal);
    final approved = draft.approve(confirmed: true);
    final package = approved.package;
    final ExternalPlugin external;
    try {
      external = package.toExternalPlugin(hostVersion: store.hostVersion);
    } on PluginSdkException catch (error) {
      throw AgentException('PROPOSAL_INVALID', error.code);
    } catch (_) {
      throw const AgentException(
        'PROPOSAL_INVALID',
        'PLUGIN_HOST_INCOMPATIBLE',
      );
    }
    final manifest = external.manifest;
    if (!allowPermissioned && manifest.permissions.isNotEmpty) {
      throw const AgentException(
        'INSTALL_POLICY_BLOCKED',
        '该提案申请了额外权限；需要用户显式放开权限后才能安装',
      );
    }
    final key = await _publisherKey();
    final signature = await key.sign(package);
    final candidate = ResolvedPluginCandidate(
      source: PluginSourceRef(
        provider: PluginSourceProvider.github,
        owner: 'local',
        repo: 'agent-generated-plugins',
        ref: package.version,
      ),
      descriptorUri: Uri.parse(
        'https://local.invalid/agent-plugin/publisher.json',
      ),
      artifactUri: Uri.parse(
        'https://local.invalid/agent-plugin/plugin.gnplugin',
      ),
      package: package,
      signature: signature,
      publisher: PublisherDescriptor.fromKey(key.publicKey),
    );
    final installed = await store.installOrUpdate(
      candidate,
      userApproved: true,
      permissionsConfirmed: false,
    );
    var enabled = installed;
    if (!installed.enabled) {
      await store.setEnabled(package.pluginId, true);
      enabled = await store.installed(package.pluginId) ?? installed;
    }
    return AgentPluginInstallResult(
      installed: enabled,
      manifest: manifest,
      digest: package.digest,
      publisherKeyId: key.keyId,
    );
  }
}
