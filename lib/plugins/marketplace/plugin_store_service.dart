/// 插件商店的宿主安装服务：目录条目 → 下载校验 → 用户确认 → 持久安装/更新/管理。
///
/// 安全边界：目录只提供相对路径与期望摘要；真正的发布者公钥来自同名仓库的
/// publisher.json，keyId 必须与公钥指纹、签名与目录一致，Ed25519 验签通过后
/// 才会交给 PluginMarketplace；首次信任发布者前必须由用户明确确认。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueNotifier, visibleForTesting;

import '../../school/school_profile.dart';
import '../runtime/external_plugin.dart';
import '../contracts/host_version.dart';
import '../contracts/plugin_manifest.dart';
import '../contracts/plugin_primitives.dart';
import '../runtime/plugin_consent.dart';
import '../runtime/plugin_install_port.dart';
import '../runtime/plugin_package_bridge.dart';
import '../sdk/plugin_bundle.dart';
import '../sdk/plugin_package.dart';
import '../sdk/plugin_signing.dart';
import '../sdk/plugin_source.dart';
import 'plugin_marketplace.dart';

const int _maxPublisherBytes = 16 * 1024;
const int _maxSignatureBytes = 16 * 1024;
const int _maxTrustFileBytes = 128 * 1024;

/// 目录根中声明的一个制品镜像来源。路径与来源分离，避免目录条目跳到任意主机。
class CatalogOrigin {
  const CatalogOrigin({
    required this.source,
    required this.rawBase,
    required this.refQuery,
  });
  final PluginSourceRef source;
  final String rawBase;
  final String refQuery;
}

/// 从目录根的 repositories 读取可用镜像；只接受 GitHub/AtomGit 仓库链接与无凭据的 rawBase。
List<CatalogOrigin> parseCatalogOrigins(Map<String, Object?> catalog) {
  final result = <CatalogOrigin>[];
  final raw = catalog['repositories'];
  if (raw is! List) return result;
  for (final item in raw) {
    if (item is! Map) continue;
    try {
      final url = item['url'];
      final baseRaw = item['rawBase'];
      final refRaw = item['refQuery'];
      if (url is! String || baseRaw is! String) continue;
      final base = parsePluginSourceUrl(url);
      var rawBase = baseRaw.trim();
      if (!rawBase.endsWith('/')) rawBase = '$rawBase/';
      final rawUri = Uri.parse(rawBase);
      final okBase =
          (rawUri.scheme == 'https' || rawUri.scheme == 'http') &&
          rawUri.hasAuthority &&
          rawUri.userInfo.isEmpty &&
          !rawUri.hasQuery &&
          !rawUri.hasFragment;
      if (!okBase) continue;
      final refQuery = refRaw == null ? '' : refRaw as String;
      if (refQuery.isNotEmpty &&
          (!refQuery.startsWith('?') ||
              refQuery.contains('#') ||
              refQuery.length > 96)) {
        continue;
      }
      String? ref;
      final m = RegExp(r'^\?ref=([^&]+)$').firstMatch(refQuery);
      if (m != null) ref = Uri.decodeComponent(m.group(1)!);
      result.add(
        CatalogOrigin(
          source: PluginSourceRef(
            provider: base.provider,
            owner: base.owner,
            repo: base.repo,
            ref: ref,
          ),
          rawBase: rawBase,
          refQuery: refQuery,
        ),
      );
    } catch (_) {
      continue;
    }
  }
  return result;
}

/// 商店页合并后保留在条目里的最小来源信息。
class PluginCatalogEntry {
  const PluginCatalogEntry({
    required this.id,
    required this.version,
    required this.name,
    required this.summary,
    required this.sha256,
    required this.sizeBytes,
    required this.publisherKeyId,
    required this.permissions,
    required this.artifactPath,
    required this.signaturePath,
    required this.publisherPath,
    required this.origins,
    required this.sourceName,
    this.tags = const [],
    this.hostRange = '',
    this.supportedAppVersions = '',
    this.channel = 'stable',
  });
  final String id;
  final String version;
  final String name;
  final String summary;
  final String sha256;
  final int? sizeBytes;
  final String publisherKeyId;
  final List<String> permissions;
  final String artifactPath;
  final String signaturePath;
  final String publisherPath;
  final List<CatalogOrigin> origins;
  final String sourceName;

  /// 标准化发现元数据：标签用于检索/归属，hostRange 为插件协议兼容范围，
  /// supportedAppVersions 为应用版本范围声明，channel 为 stable/beta/experimental。
  final List<String> tags;
  final String hostRange;
  final String supportedAppVersions;
  final String channel;

  static bool isStandardTag(String tag) =>
      RegExp(r'^[a-z0-9][a-z0-9._-]{0,31}$').hasMatch(tag);

  static String _relativePath(Object? raw, String field) {
    final path = boundedRelativePath(raw);
    if (path == null) {
      throw const PluginSdkException('CATALOG_PATH_INVALID', '目录缺少有效的制品路径');
    }
    if (hasAbsoluteOrSeparatorMarker(path) ||
        path.contains('?') ||
        path.contains('#')) {
      throw PluginSdkException('CATALOG_PATH_INVALID', '目录路径 $field 非法');
    }
    final parts = path.split('/');
    if (hasDotSegment(parts)) {
      throw PluginSdkException('CATALOG_PATH_INVALID', '目录路径 $field 非法');
    }
    return path;
  }

  /// 解析合并后条目；路径、摘要与发布者身份不完整时返回 null，界面将禁用安装。
  static PluginCatalogEntry? tryParse(Map<String, Object?> raw) {
    try {
      final id = raw['id'];
      final version = raw['version'];
      final sha = raw['sha256'];
      final paths = raw['paths'];
      final publisherKeyId = raw['publisherKeyId'];
      if (id is! String ||
          id.isEmpty ||
          version is! String ||
          version.isEmpty) {
        return null;
      }
      if (sha is! String || !isValidSha256Hex(sha)) {
        return null;
      }
      if (paths is! Map || publisherKeyId is! String) return null;
      final originsRaw = raw['_origins'];
      final origins = <CatalogOrigin>[];
      if (originsRaw is List) {
        for (final o in originsRaw) {
          if (o is CatalogOrigin) origins.add(o);
        }
      }
      if (origins.isEmpty) return null;
      final permsRaw = raw['permissions'];
      final permissions = <String>[
        if (permsRaw is List)
          for (final p in permsRaw)
            if (p is String) p,
      ];
      final size = raw['sizeBytes'];
      final rawTags = raw['tags'];
      final tags = <String>[];
      if (rawTags != null) {
        if (rawTags is! List || rawTags.length > 12) return null;
        for (final item in rawTags) {
          if (item is! String || !isStandardTag(item) || tags.contains(item)) {
            return null;
          }
          tags.add(item);
        }
        // 只要声明了标签，就必须带应用归属标签；缺省 tags 仅兼容旧目录。
        if (!tags.contains('gridnova.campus.plugin')) return null;
      }
      final hostRange = raw['hostRange'];
      if (hostRange != null &&
          (hostRange is! String ||
              hostRange.isEmpty ||
              hostRange.length > 80)) {
        return null;
      }
      final supportedAppVersions = raw['supportedAppVersions'];
      if (supportedAppVersions != null &&
          (supportedAppVersions is! String ||
              supportedAppVersions.isEmpty ||
              supportedAppVersions.length > 80)) {
        return null;
      }
      final channel = raw['channel'];
      if (channel != null && channel is! String ||
          channel != null &&
              !const {'stable', 'beta', 'experimental'}.contains(channel)) {
        return null;
      }
      return PluginCatalogEntry(
        id: id,
        version: version,
        name: raw['name']?.toString() ?? id,
        summary:
            raw['summary']?.toString() ?? raw['description']?.toString() ?? '',
        sha256: sha,
        sizeBytes: size is int && size >= 0 ? size : null,
        publisherKeyId: publisherKeyId,
        permissions: List.unmodifiable(permissions),
        artifactPath: _relativePath(paths['artifact'], 'artifact'),
        signaturePath: _relativePath(paths['signature'], 'signature'),
        publisherPath: _relativePath(paths['publisher'], 'publisher'),
        origins: List.unmodifiable(origins),
        sourceName: raw['_sourceName']?.toString() ?? '',
        tags: List.unmodifiable(tags),
        hostRange: hostRange as String? ?? '',
        supportedAppVersions: supportedAppVersions as String? ?? '',
        channel: channel as String? ?? 'stable',
      );
    } catch (_) {
      return null;
    }
  }
}

/// 生产可用的安装/管理入口；一个实例串行处理市场写入并持久化发布者信任。
class PluginStoreService implements InstalledPluginCatalog {
  PluginStoreService({
    required this.rootDirectory,
    this.pluginStateDirectory,
    PluginSourceTransport? transport,
    this.hostVersion = kHostProtocolVersion,
    this.schoolProfileRegistry,
  }) : _transport =
           transport ??
           RetryingPluginSourceTransport(
             HttpPluginSourceTransport(timeout: const Duration(seconds: 15)),
           ),
       _ownsTransport = transport == null {
    consentStore = PluginConsentStore(rootDirectory);
  }

  final Directory rootDirectory;

  /// 宿主实际使用的 `plugin_state` 根目录；未显式提供时不推断、不清理。
  final Directory? pluginStateDirectory;
  final String hostVersion;
  final SchoolProfileRegistry? schoolProfileRegistry;
  late final PluginConsentStore consentStore;
  final PluginSourceTransport _transport;
  final bool _ownsTransport;
  final Set<String> _trusted = <String>{};

  /// 安装/更新/启停/回滚/卸载后递增，供宿主导航与设置入口即时刷新。
  @override
  final ValueNotifier<int> revision = ValueNotifier<int>(0);
  PluginMarketplace? _marketplace;
  Future<void>? _ready;
  Future<void> _tail = Future<void>.value();

  Directory get _marketRoot =>
      Directory('${rootDirectory.path}${Platform.pathSeparator}marketplace');
  File get _trustFile => File(
    '${rootDirectory.path}${Platform.pathSeparator}trusted_publishers.json',
  );

  Future<T> _serial<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        await _ensureReady();
        completer.complete(await action());
      } catch (error, stack) {
        completer.completeError(error, stack);
      }
    });
    return completer.future;
  }

  Future<void> _ensureReady() {
    return _ready ??= _loadTrust();
  }

  Future<void> _loadTrust() async {
    await rootDirectory.create(recursive: true);
    _trusted.clear();
    if (await _trustFile.exists()) {
      final text = await _trustFile.readAsString();
      if (text.length > _maxTrustFileBytes) {
        throw const MarketException('TRUST_STORE_CORRUPT', '发布者信任文件超过上限');
      }
      final raw = jsonDecode(text);
      if (raw is! Map || raw['schemaVersion'] != 1 || raw['keyIds'] is! List) {
        throw const MarketException('TRUST_STORE_CORRUPT', '发布者信任文件格式无效');
      }
      for (final id in raw['keyIds'] as List) {
        if (id is String && isValidPublisherKeyId(id)) {
          _trusted.add(id);
        }
      }
    }
    _marketplace = PluginMarketplace(
      rootDirectory: _marketRoot,
      trustedPublishers: Set.unmodifiable(_trusted),
      pluginStateDirectory: pluginStateDirectory,
      hostVersion: hostVersion,
    );
  }

  Future<void> _saveTrust() async {
    final ids = _trusted.toList()..sort();
    final tmp = File('${_trustFile.path}.tmp');
    await tmp.writeAsString(
      jsonEncode({'schemaVersion': 1, 'keyIds': ids}),
      flush: true,
    );
    if (await _trustFile.exists()) await _trustFile.delete();
    await tmp.rename(_trustFile.path);
  }

  void close() {
    if (!_ownsTransport) return;
    final transport = _transport;
    if (transport is RetryingPluginSourceTransport) {
      transport.close();
    } else if (transport is HttpPluginSourceTransport) {
      transport.close();
    }
  }

  Future<bool> isTrustedPublisher(String keyId) =>
      _serial(() async => _trusted.contains(keyId));

  @override
  Future<List<InstalledPlugin>> listInstalled() =>
      _serial(() async => _marketplace!.list());

  Future<InstalledPlugin?> installed(String pluginId) =>
      _serial(() async => _marketplace!.get(pluginId));

  Future<void> setEnabled(String pluginId, bool enabled) async {
    await _serial(() async {
      await _marketplace!.setEnabled(pluginId, enabled);
      await _retainCurrentConsent(pluginId);
      revision.value++;
    });
    await refreshSchoolProfiles();
  }

  Future<void> uninstall(String pluginId, {bool purgeData = false}) async {
    await _serial(() async {
      try {
        await _marketplace!.uninstall(pluginId, purgeData: purgeData);
      } on MarketException catch (error) {
        if (error.code == 'PLUGIN_DATA_PURGE_INCOMPLETE' ||
            error.code == 'PLUGIN_UNINSTALL_INCOMPLETE') {
          await _revokeConsent(pluginId);
          revision.value++;
        }
        rethrow;
      }
      await _revokeConsent(pluginId);
      revision.value++;
    });
    await refreshSchoolProfiles();
  }

  /// 宿主可见的待清理暂存目录；提交后清理失败时用于展示与重试。
  Future<List<String>> pendingPurgePaths() =>
      _serial(() async => _marketplace!.pendingPurgePaths());

  /// 重试清理已提交卸载留下的隔离暂存目录；返回清理的插件目录数量。
  Future<int> retryPendingPurge({String? pluginId}) =>
      _serial(() async => _marketplace!.retryPendingPurge(pluginId: pluginId));

  Future<InstalledPlugin> rollback(String pluginId) async {
    final result = await _serial(() async {
      final result = await _marketplace!.rollback(pluginId);
      await _retainCurrentConsent(pluginId);
      revision.value++;
      return result;
    });
    await refreshSchoolProfiles();
    return result;
  }

  /// 用户显式撤回该插件的全部运行授权，并通知宿主清理运行会话。
  Future<void> revokeConsent(String pluginId) async {
    await consentStore.revokePlugin(pluginId);
    revision.value++;
  }

  /// 调度器端口：页面/同步动作是否已有有效运行授权，转发给同意存储。
  @override
  Future<bool> hasRuntimeAuthorization({
    required String pluginId,
    String? publisherKeyId,
    String? source,
    required Iterable<PermissionRequest> permissions,
  }) => consentStore.hasRuntimeAuthorization(
    pluginId: pluginId,
    publisherKeyId: publisherKeyId,
    source: source,
    permissions: permissions,
  );

  Future<ExternalPlugin> loadActive(String pluginId) =>
      _serial(() async => _marketplace!.loadActive(pluginId));

  /// 读取已安装插件的清单元数据（包含停用插件），供管理页展示名称与子功能。
  @override
  Future<ExternalPlugin> describeInstalled(String pluginId) =>
      _serial(() async => _marketplace!.describeActive(pluginId));

  /// 从当前已启用插件重建学校档案注册表；停用、更新、回滚与卸载都会调用。
  ///
  /// 没有注册表注入时该方法无操作，测试与纯插件使用方不会被全局状态影响。
  Future<void> refreshSchoolProfiles() async {
    final registry = schoolProfileRegistry;
    if (registry == null) return;
    await _serial(() async {
      final installed = await _marketplace!.list();
      final profiles = <String, SchoolProfile>{};
      for (final entry in installed) {
        if (!entry.enabled) continue;
        final plugin = await _marketplace!.describeActive(entry.pluginId);
        for (final contribution in plugin.manifest.contributes) {
          final profile = contribution.schoolProfile;
          if (contribution.slot != 'school.profile' || profile == null) {
            continue;
          }
          if (profiles.containsKey(entry.pluginId)) {
            throw const MarketException(
              'SCHOOL_PROFILE_DUPLICATE',
              '同一插件只能声明一份学校档案',
            );
          }
          profiles[entry.pluginId] = profile;
        }
      }
      registry.replaceAll(profiles);
    });
  }

  Future<void> _revokeConsent(String pluginId) async {
    try {
      await consentStore.revokePlugin(pluginId);
    } catch (_) {
      // 授权记录清理失败不阻断卸载；旧记录仍受发布者、来源与权限快照约束。
    }
  }

  /// 已安装插件在权限范围变化后由用户重新确认时写回运行授权。
  ///
  /// 授权范围变化（例如新版本新增了一个源）会挂起而不是删除宿主会话；用户
  /// 确认后调用本方法，会话随即恢复，不需要重新收短信取证。
  Future<bool> reauthorizeInstalled(String pluginId) async {
    final granted = await _serial(() async {
      final plugin = await _marketplace!.describeActive(pluginId);
      final publisherKeyId = plugin.publisherKeyId?.trim() ?? '';
      final source = plugin.source?.trim() ?? '';
      if (publisherKeyId.isEmpty || source.isEmpty) return false;
      await consentStore.rememberInstallConsent(
        pluginId: plugin.manifest.id,
        publisherKeyId: publisherKeyId,
        source: source,
        permissions: plugin.manifest.permissions,
      );
      revision.value++;
      return true;
    });
    await refreshSchoolProfiles();
    return granted;
  }

  /// 按当前激活版本的完整范围收敛授权：同范围保留，范围变化清理旧记录。
  Future<void> _retainCurrentConsent(String pluginId) async {
    try {
      final plugin = await _marketplace!.describeActive(pluginId);
      await consentStore.retainAuthorizationFor(
        pluginId: plugin.manifest.id,
        publisherKeyId: plugin.publisherKeyId,
        source: plugin.source,
        permissions: plugin.manifest.permissions,
      );
    } catch (_) {
      await _revokeConsent(pluginId);
    }
  }

  /// 从目录条目声明的镜像依次下载并完整校验；全部失败时抛出最后一个错误。
  Future<ResolvedPluginCandidate> downloadAndVerify(
    PluginCatalogEntry entry, {
    String? appVersion,
  }) async {
    await _ensureReady();
    _ensureAppVersionSupported(entry, appVersion);
    PluginSdkException? last;
    for (final origin in entry.origins) {
      try {
        return await _downloadFrom(entry, origin);
      } on PluginSdkException catch (e) {
        last = e;
      }
    }
    throw last ??
        const PluginSdkException('PLUGIN_SOURCE_UNAVAILABLE', '目录未提供可用的制品来源');
  }

  /// `supportedAppVersions` 此前只做格式校验与界面展示，从不参与安装判定，
  /// 于是「声明不支持当前基础软件版本」的插件照样能装。这里补上真正的门禁。
  void _ensureAppVersionSupported(PluginCatalogEntry entry, String? appVersion) {
    final spec = entry.supportedAppVersions.trim();
    final current = (appVersion ?? '').trim();
    if (spec.isEmpty || current.isEmpty) return;
    if (appVersionAllowed(spec, current)) return;
    throw PluginSdkException(
      'PLUGIN_APP_VERSION_UNSUPPORTED',
      '该插件声明适配的基础软件版本为 $spec，当前版本 $current 不在范围内',
    );
  }

  /// 从本地选择的签名 zip 包构造安装候选：完全离线、不信任压缩包外元数据。
  /// 摘要与 Ed25519 验签在 [PluginBundle.fromZipBytes] 内完成；后续仍须用户确认。
  Future<ResolvedPluginCandidate> prepareLocalBundle(
    Uint8List bytes, {
    String fileName = 'plugin.gnplugin.zip',
  }) async {
    final bundle = await PluginBundle.fromZipBytes(bytes);
    // 本地来源按插件 id 固定：文件名随版本变化，若进来源身份，同一插件的
    // 每次升级都会被判成「来源变化」，连带撤销授权并删除宿主会话。
    final source = PluginSourceRef(
      provider: PluginSourceProvider.local,
      owner: 'bundle',
      repo: bundle.package.pluginId,
    );
    return ResolvedPluginCandidate(
      source: source,
      descriptorUri: source.descriptorUri,
      artifactUri: source.descriptorUri,
      package: bundle.package,
      signature: bundle.signature,
      publisher: bundle.publisher,
    );
  }

  Uri _uri(CatalogOrigin origin, String relative) =>
      Uri.parse('${origin.rawBase}$relative${origin.refQuery}');

  Future<ResolvedPluginCandidate> _downloadFrom(
    PluginCatalogEntry entry,
    CatalogOrigin origin,
  ) async {
    final publisherUri = _uri(origin, entry.publisherPath);
    final signatureUri = _uri(origin, entry.signaturePath);
    final artifactUri = _uri(origin, entry.artifactPath);
    final publisherDoc = await _transport.get(
      publisherUri,
      maxBytes: _maxPublisherBytes,
    );
    final publisherKey = await PublisherPublicKey.fromJson(publisherDoc.text);
    if (publisherKey.keyId != entry.publisherKeyId) {
      throw const PluginSdkException(
        'PUBLISHER_KEY_MISMATCH',
        '目录登记的发布者与制品公钥不一致',
      );
    }
    final artifactDoc = await _transport.get(
      artifactUri,
      maxBytes: kMaxPluginArtifactBytes,
    );
    if (entry.sizeBytes != null &&
        artifactDoc.bytes.length != entry.sizeBytes) {
      throw const PluginSdkException('ARTIFACT_SIZE_MISMATCH', '制品大小与目录声明不一致');
    }
    if (sha256Hex(artifactDoc.bytes) != entry.sha256) {
      throw const PluginSdkException(
        'ARTIFACT_SHA256_MISMATCH',
        '制品摘要与目录声明不一致',
      );
    }
    final package = PluginPackage.fromArtifactJson(artifactDoc.text);
    if (package.pluginId != entry.id || package.version != entry.version) {
      throw const PluginSdkException(
        'ARTIFACT_IDENTITY_MISMATCH',
        '制品身份与目录登记不一致',
      );
    }
    if (entry.hostRange.isNotEmpty && package.hostRange != entry.hostRange) {
      throw const PluginSdkException(
        'CATALOG_HOST_RANGE_MISMATCH',
        '目录声明的支持基础版本与制品清单不一致',
      );
    }
    final signatureDoc = await _transport.get(
      signatureUri,
      maxBytes: _maxSignatureBytes,
    );
    final signature = PluginSignature.parse(signatureDoc.text);
    if (signature.keyId != publisherKey.keyId) {
      throw const PluginSdkException('SIGNATURE_KEY_MISMATCH', '签名发布者与制品公钥不一致');
    }
    await signature.verify(package, publisherKey);
    // 清单在解析期解析一次，随候选交给安装段，避免重复验签与重复解析。
    final manifest = ExternalPluginManifest.parse(
      jsonDecode(package.files['manifest.json']!),
    );
    return ResolvedPluginCandidate(
      source: origin.source,
      descriptorUri: publisherUri,
      artifactUri: artifactUri,
      package: package,
      signature: signature,
      publisher: PublisherDescriptor.fromKey(publisherKey),
      verified: true,
      manifest: manifest,
    );
  }

  /// 用户确认后：首次确认的发布者写入宿主信任集；新版本走 update，否则 install。
  /// 已安装相同版本且内容摘要相同时为幂等成功；同版本不同内容由市场核心拒绝。
  Future<InstalledPlugin> installOrUpdate(
    ResolvedPluginCandidate candidate, {
    required bool userApproved,
    bool permissionsConfirmed = false,
  }) async {
    final result = await _serial(() async {
      final result = await _installOrUpdateCore(
        candidate,
        userApproved: userApproved,
      );
      if (permissionsConfirmed) {
        await _rememberInstallConsent(candidate);
      }
      await _retainCurrentConsent(candidate.package.pluginId);
      revision.value++;
      return result;
    });
    await refreshSchoolProfiles();
    return result;
  }

  Future<void> _rememberInstallConsent(
    ResolvedPluginCandidate candidate,
  ) async {
    try {
      final manifest = candidate.package
          .toExternalPlugin(hostVersion: hostVersion)
          .manifest;
      if (manifest.permissions.isEmpty) return;
      await consentStore.rememberInstallConsent(
        pluginId: manifest.id,
        publisherKeyId: candidate.publisher.keyId,
        source: candidate.source.canonical,
        permissions: manifest.permissions,
      );
    } catch (_) {
      // 授权记录写入失败不阻断安装；页面会显示非阻塞的启用提示。
    }
  }

  Future<InstalledPlugin> _installOrUpdateCore(
    ResolvedPluginCandidate candidate, {
    required bool userApproved,
  }) async {
    if (!userApproved) {
      throw const MarketException('USER_APPROVAL_REQUIRED', '安装前须由用户确认发布者与权限');
    }
    final keyId = candidate.publisher.publicKey.keyId;
    if (!_trusted.contains(keyId)) {
      _trusted.add(keyId);
      try {
        await _saveTrust();
      } catch (_) {
        _trusted.remove(keyId);
        rethrow;
      }
      _marketplace = PluginMarketplace(
        rootDirectory: _marketRoot,
        trustedPublishers: Set.unmodifiable(_trusted),
        pluginStateDirectory: pluginStateDirectory,
        hostVersion: hostVersion,
      );
    }
    final market = _marketplace!;
    final existing = await market.get(candidate.package.pluginId);
    if (existing == null) {
      return market.install(candidate, userApproved: true);
    }
    if (existing.activeVersion == candidate.package.version) {
      // 幂等判定复用核心：同摘要成功，同版本不同内容抛 VERSION_CONFLICT。
      return market.install(candidate, userApproved: true);
    }
    return market.update(candidate, userApproved: true);
  }
}

/// `supportedAppVersions` 判定：声明可解析成一个或多个 semver 范围（空格/逗号分隔，
/// 任一命中即算支持）。含无法解析的片段时视为历史自由文本，一律放行。
@visibleForTesting
bool appVersionAllowed(String spec, String current) {
  final trimmedSpec = spec.trim();
  final trimmedCurrent = current.trim();
  if (trimmedSpec.isEmpty || trimmedCurrent.isEmpty) return true;
  // 应用版本常带预发布/构建后缀（本项目是 `5.2.0-pre.9-debug`），
  // SemVer 只接受 x.y.z，直接解析会失败并让门禁整体放行。先取核心三段。
  final core = RegExp(
    r'^(\d+)\.(\d+)\.(\d+)',
  ).firstMatch(trimmedCurrent)?.group(0);
  if (core == null) return true;
  final SemVer app;
  try {
    app = SemVer.parse(core);
  } on Object {
    return true;
  }
  // 先把整串当一个范围解析：复合范围（如 >=5.0.0 <5.3.0）必须整体判定，
  // 不能按空格拆成两个候选，否则 >=5.0.0 会把 5.3.0 判成支持。
  try {
    return SemVerRange.parse(trimmedSpec).allows(app);
  } on Object {
    // 解析失败再看是不是逗号分隔的多候选。
  }
  final ranges = <SemVerRange>[];
  for (final part in trimmedSpec.split(',')) {
    if (part.trim().isEmpty) continue;
    try {
      ranges.add(SemVerRange.parse(part.trim()));
    } on Object {
      return true;
    }
  }
  if (ranges.isEmpty) return true;
  return ranges.any((range) => range.allows(app));
}
