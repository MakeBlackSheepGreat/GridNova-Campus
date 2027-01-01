/// 宿主拥有的插件运行授权记录：只保存授权指纹，按插件、发布者、安装来源
/// 与完整权限快照（能力 + 精确源）匹配；任一维度变化即失效并重新确认。
///
/// 记录位于应用私有插件商店目录，不进入插件可读写的 `plugin_state`，
/// 也不保存 Cookie、账号或令牌。
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../contracts/plugin_manifest.dart';
import '../contracts/plugin_primitives.dart';
import 'plugin_source_identity.dart';

const String kPluginConsentFormat = 'gridnova.plugin-consents';
const int kPluginConsentFormatVersion = 1;
const int kPluginConsentStoreMaxBytes = 128 * 1024;
const int kPluginConsentStoreMaxRecords = 256;
const String kPluginInstallConsentPurpose = 'install';
const String kPluginInstallConsentKind = 'install';
const String kPluginTlsExceptionPurpose = 'tls-self-signed';
const String kPluginTlsExceptionKind = 'tls-exception';

/// 将权限声明归一化为稳定顺序（按能力名与精确源排序并去重）。
List<PermissionRequest> canonicalPermissionRequests(
  Iterable<PermissionRequest> permissions,
) {
  final byCapability = <PluginCapability, Set<String>>{};
  for (final permission in permissions) {
    final origins = byCapability.putIfAbsent(
      permission.capability,
      () => <String>{},
    );
    for (final origin in permission.origins) {
      origins.add(normalizeHttpsOrigin(origin));
    }
  }
  final capabilities = byCapability.keys.toList()
    ..sort((a, b) => a.wireName.compareTo(b.wireName));
  return List.unmodifiable([
    for (final capability in capabilities)
      PermissionRequest(
        capability: capability,
        origins: List.unmodifiable(byCapability[capability]!.toList()..sort()),
      ),
  ]);
}

String permissionSnapshotSignature(Iterable<PermissionRequest> permissions) {
  final canonical = canonicalPermissionRequests(permissions);
  return jsonEncode([
    for (final permission in canonical)
      [permission.capability.wireName, permission.origins],
  ]);
}

/// 当前权限快照里可由 `network.request` 使用的精确 HTTPS 源。
///
/// 自签证书例外只使用这里的源；`browserSession` 等其它能力的源不能作为 TLS
/// 例外依据，避免把浏览会话范围混入网络请求范围。
Set<String> networkRequestOrigins(Iterable<PermissionRequest> permissions) {
  final origins = <String>{};
  for (final permission in canonicalPermissionRequests(permissions)) {
    if (permission.capability == PluginCapability.networkRequest) {
      origins.addAll(permission.origins);
    }
  }
  return Set.unmodifiable(origins);
}

/// 授权指纹覆盖插件身份、发布者、安装来源与完整权限/源快照。
///
/// [normalizeSource] 为真（默认）时来源先经 [pluginSourceIdentity] 归一，
/// 因此本地安装包换了文件名不会让授权失效；为假时按传入原样计算，仅用于
/// 兼容升级前按原始来源写入的历史记录。
String pluginConsentFingerprint({
  required String pluginId,
  String? publisherKeyId,
  String? source,
  required Iterable<PermissionRequest> permissions,
  String purpose = '',
  String scope = '',
  bool normalizeSource = true,
}) {
  final payload = jsonEncode([
    if (purpose.trim().isNotEmpty) purpose.trim(),
    pluginId.trim(),
    (publisherKeyId ?? '').trim(),
    normalizeSource
        ? pluginSourceIdentity(source)
        : (source ?? '').trim(),
    permissionSnapshotSignature(permissions),
    if (scope.trim().isNotEmpty) scope.trim(),
  ]);
  return 'sha256:${sha256.convert(utf8.encode(payload))}';
}

class PluginConsentRecord {
  const PluginConsentRecord({
    required this.pluginId,
    required this.fingerprint,
    required this.kind,
    required this.approvedAt,
  });

  final String pluginId;
  final String fingerprint;
  final String kind;
  final String approvedAt;

  Map<String, Object?> toJson() => {
    'pluginId': pluginId,
    'fingerprint': fingerprint,
    'kind': kind,
    'approvedAt': approvedAt,
  };

  static PluginConsentRecord fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('consent record must be an object');
    }
    final pluginId = raw['pluginId'];
    final fingerprint = raw['fingerprint'];
    final kind = raw['kind'];
    final approvedAt = raw['approvedAt'];
    if (pluginId is! String ||
        pluginId.trim().isEmpty ||
        fingerprint is! String ||
        !isValidSessionFingerprint(fingerprint) ||
        (kind != null && kind is! String) ||
        (approvedAt != null && approvedAt is! String)) {
      throw const FormatException('invalid consent record');
    }
    return PluginConsentRecord(
      pluginId: pluginId.trim(),
      fingerprint: fingerprint,
      kind: kind as String? ?? 'unknown',
      approvedAt: approvedAt as String? ?? '',
    );
  }
}

/// 宿主侧的插件授权持久化；读取损坏文件时按未授权处理（失败关闭）。
class PluginConsentStore {
  PluginConsentStore(this.rootDirectory);

  final Directory rootDirectory;
  final Map<String, PluginConsentRecord> _records = {};
  bool _loaded = false;

  File get _file => File(
    '${rootDirectory.path}${Platform.pathSeparator}plugin_consents.json',
  );

  void _ensureLoaded() {
    if (_loaded) return;
    _records.clear();
    try {
      final file = _file;
      if (file.existsSync()) {
        if (file.lengthSync() > kPluginConsentStoreMaxBytes) {
          throw const FormatException('consent store too large');
        }
        final raw = jsonDecode(file.readAsStringSync());
        if (raw is! Map ||
            raw['format'] != kPluginConsentFormat ||
            raw['formatVersion'] != kPluginConsentFormatVersion ||
            raw['consents'] is! List) {
          throw const FormatException('invalid consent store');
        }
        for (final item in raw['consents'] as List) {
          final record = PluginConsentRecord.fromJson(item);
          _records[record.fingerprint] = record;
        }
      }
    } catch (_) {
      _records.clear();
    }
    _loaded = true;
  }

  /// 同一范围可能命中的全部指纹：归一化来源（现行口径）与原始来源
  /// （升级前写入的历史记录）。命中任意一枚即视为同一授权范围。
  Iterable<String> _fingerprintCandidates({
    required String pluginId,
    String? publisherKeyId,
    String? source,
    required Iterable<PermissionRequest> permissions,
    String purpose = '',
    String scope = '',
  }) sync* {
    final seen = <String>{};
    for (final normalizeSource in const [true, false]) {
      final fingerprint = pluginConsentFingerprint(
        pluginId: pluginId,
        publisherKeyId: publisherKeyId,
        source: source,
        permissions: permissions,
        purpose: purpose,
        scope: scope,
        normalizeSource: normalizeSource,
      );
      if (seen.add(fingerprint)) yield fingerprint;
    }
  }

  Future<bool> hasConsent({
    required String pluginId,
    String? publisherKeyId,
    String? source,
    required Iterable<PermissionRequest> permissions,
    String purpose = '',
    String scope = '',
  }) async {
    _ensureLoaded();
    for (final fingerprint in _fingerprintCandidates(
      pluginId: pluginId,
      publisherKeyId: publisherKeyId,
      source: source,
      permissions: permissions,
      purpose: purpose,
      scope: scope,
    )) {
      if (_records.containsKey(fingerprint)) return true;
    }
    return false;
  }

  Future<void> remember({
    required String pluginId,
    String? publisherKeyId,
    String? source,
    required Iterable<PermissionRequest> permissions,
    required String kind,
    String purpose = '',
    String scope = '',
  }) async {
    _ensureLoaded();
    final previous = Map<String, PluginConsentRecord>.of(_records);
    final record = PluginConsentRecord(
      pluginId: pluginId.trim(),
      fingerprint: pluginConsentFingerprint(
        pluginId: pluginId,
        publisherKeyId: publisherKeyId,
        source: source,
        permissions: permissions,
        purpose: purpose,
        scope: scope,
      ),
      kind: kind,
      approvedAt: DateTime.now().toUtc().toIso8601String(),
    );
    _records[record.fingerprint] = record;
    if (_records.length > kPluginConsentStoreMaxRecords) {
      final oldest = _records.values.toList()
        ..sort((a, b) => a.approvedAt.compareTo(b.approvedAt));
      for (final stale in oldest) {
        if (_records.length <= kPluginConsentStoreMaxRecords) break;
        _records.remove(stale.fingerprint);
      }
    }
    try {
      _save();
    } catch (_) {
      _records
        ..clear()
        ..addAll(previous);
      rethrow;
    }
  }

  /// 用户在安装/更新确认弹窗中已核对并同意当前权限与精确源。
  Future<bool> hasInstallConsent({
    required String pluginId,
    String? publisherKeyId,
    String? source,
    required Iterable<PermissionRequest> permissions,
  }) => hasConsent(
    pluginId: pluginId,
    publisherKeyId: publisherKeyId,
    source: source,
    permissions: permissions,
    purpose: kPluginInstallConsentPurpose,
  );

  Future<void> rememberInstallConsent({
    required String pluginId,
    String? publisherKeyId,
    String? source,
    required Iterable<PermissionRequest> permissions,
  }) => remember(
    pluginId: pluginId,
    publisherKeyId: publisherKeyId,
    source: source,
    permissions: permissions,
    kind: kPluginInstallConsentKind,
    purpose: kPluginInstallConsentPurpose,
  );

  /// 该插件是否为某个精确 `network.request` 源保存过自签证书例外。
  ///
  /// 默认无记录即严格校验。指纹同时覆盖插件、发布者、安装来源、完整权限快照、
  /// 固定用途和精确源，因此清单里声明了该源也不会自动变成例外。
  Future<bool> hasTlsExceptionConsent({
    required String pluginId,
    String? publisherKeyId,
    String? source,
    required Iterable<PermissionRequest> permissions,
    required String origin,
  }) async {
    _ensureLoaded();
    final normalized = normalizeHttpsOrigin(origin);
    if (!networkRequestOrigins(permissions).contains(normalized)) return false;
    for (final fingerprint in _fingerprintCandidates(
      pluginId: pluginId,
      publisherKeyId: publisherKeyId,
      source: source,
      permissions: permissions,
      purpose: kPluginTlsExceptionPurpose,
      scope: normalized,
    )) {
      if (_records.containsKey(fingerprint)) return true;
    }
    return false;
  }

  /// 用户在一次明确确认后为单个精确源保存自签证书例外。
  ///
  /// 调用方只能传入当前 `network.request` 已批准的源；不在该范围时写入失败。
  Future<void> rememberTlsExceptionConsent({
    required String pluginId,
    String? publisherKeyId,
    String? source,
    required Iterable<PermissionRequest> permissions,
    required String origin,
  }) async {
    final normalized = normalizeHttpsOrigin(origin);
    if (!networkRequestOrigins(permissions).contains(normalized)) {
      throw const PluginFailure(
        'TLS_EXCEPTION_ORIGIN_NOT_APPROVED',
        '自签证书例外必须是当前 network.request 已批准的精确源',
      );
    }
    await remember(
      pluginId: pluginId,
      publisherKeyId: publisherKeyId,
      source: source,
      permissions: permissions,
      kind: kPluginTlsExceptionKind,
      purpose: kPluginTlsExceptionPurpose,
      scope: normalized,
    );
  }

  /// 撤回单个精确源的自签证书例外；不存在时无操作。
  Future<void> revokeTlsExceptionConsent({
    required String pluginId,
    String? publisherKeyId,
    String? source,
    required Iterable<PermissionRequest> permissions,
    required String origin,
  }) async {
    _ensureLoaded();
    final normalized = normalizeHttpsOrigin(origin);
    final fingerprint = pluginConsentFingerprint(
      pluginId: pluginId,
      publisherKeyId: publisherKeyId,
      source: source,
      permissions: permissions,
      purpose: kPluginTlsExceptionPurpose,
      scope: normalized,
    );
    if (!_records.containsKey(fingerprint)) return;
    final previous = Map<String, PluginConsentRecord>.of(_records);
    _records.remove(fingerprint);
    try {
      _save();
    } catch (_) {
      _records
        ..clear()
        ..addAll(previous);
      rethrow;
    }
  }

  /// 当前安装范围内仍有效的自签证书例外源。
  ///
  /// 只返回同时存在于当前 `network.request` 权限快照和例外记录中的精确源；
  /// 发布者、来源、权限快照任一变化都会让旧记录自然落选。
  Future<Set<String>> tlsExceptionOriginsFor({
    required String pluginId,
    String? publisherKeyId,
    String? source,
    required Iterable<PermissionRequest> permissions,
  }) async {
    _ensureLoaded();
    final out = <String>{};
    for (final origin in networkRequestOrigins(permissions)) {
      if (_records.containsKey(
        pluginConsentFingerprint(
          pluginId: pluginId,
          publisherKeyId: publisherKeyId,
          source: source,
          permissions: permissions,
          purpose: kPluginTlsExceptionPurpose,
          scope: origin,
        ),
      )) {
        out.add(origin);
      }
    }
    return Set.unmodifiable(out);
  }

  /// 页面/同步动作是否已有有效授权：兼容商店安装确认与旧版已保存的明确同意记录。
  Future<bool> hasRuntimeAuthorization({
    required String pluginId,
    String? publisherKeyId,
    String? source,
    required Iterable<PermissionRequest> permissions,
  }) async {
    if (await hasInstallConsent(
      pluginId: pluginId,
      publisherKeyId: publisherKeyId,
      source: source,
      permissions: permissions,
    )) {
      return true;
    }
    return hasConsent(
      pluginId: pluginId,
      publisherKeyId: publisherKeyId,
      source: source,
      permissions: permissions,
    );
  }

  /// 仅保留当前身份、发布者、来源与权限快照仍匹配的授权记录。
  ///
  /// 停用再启用或回滚到同范围版本时命中并复用原授权；权限、发布者或来源
  /// **身份**任一变化会清理旧范围记录，避免后续操作重新激活旧范围时绕过
  /// 确认。来源身份经 [pluginSourceIdentity] 归一，因此本地安装包换文件名
  /// （同一插件的不同版本）不算范围变化。
  Future<void> retainAuthorizationFor({
    required String pluginId,
    String? publisherKeyId,
    String? source,
    required Iterable<PermissionRequest> permissions,
  }) async {
    _ensureLoaded();
    final normalized = pluginId.trim();
    final snapshot = canonicalPermissionRequests(permissions);
    final keep = <String>{
      for (final normalizeSource in const [true, false]) ...{
        pluginConsentFingerprint(
          pluginId: normalized,
          publisherKeyId: publisherKeyId,
          source: source,
          permissions: snapshot,
          normalizeSource: normalizeSource,
        ),
        pluginConsentFingerprint(
          pluginId: normalized,
          publisherKeyId: publisherKeyId,
          source: source,
          permissions: snapshot,
          purpose: kPluginInstallConsentPurpose,
          normalizeSource: normalizeSource,
        ),
        for (final origin in networkRequestOrigins(snapshot))
          pluginConsentFingerprint(
            pluginId: normalized,
            publisherKeyId: publisherKeyId,
            source: source,
            permissions: snapshot,
            purpose: kPluginTlsExceptionPurpose,
            scope: origin,
            normalizeSource: normalizeSource,
          ),
      },
    };
    final previous = Map<String, PluginConsentRecord>.of(_records);
    _records.removeWhere(
      (fingerprint, record) =>
          record.pluginId == normalized && !keep.contains(fingerprint),
    );
    if (_records.length == previous.length) return;
    try {
      _save();
    } catch (_) {
      _records
        ..clear()
        ..addAll(previous);
      rethrow;
    }
  }

  /// 撤回某插件的全部运行授权（卸载或用户主动撤回时调用）。
  Future<void> revokePlugin(String pluginId) async {
    _ensureLoaded();
    final normalized = pluginId.trim();
    final previous = Map<String, PluginConsentRecord>.of(_records);
    final before = _records.length;
    _records.removeWhere((_, record) => record.pluginId == normalized);
    if (_records.length == before) return;
    try {
      _save();
    } catch (_) {
      _records
        ..clear()
        ..addAll(previous);
      rethrow;
    }
  }

  void _save() {
    final records = _records.values.toList()
      ..sort((a, b) => a.fingerprint.compareTo(b.fingerprint));
    final encoded = jsonEncode({
      'format': kPluginConsentFormat,
      'formatVersion': kPluginConsentFormatVersion,
      'consents': [for (final record in records) record.toJson()],
    });
    if (utf8.encode(encoded).length > kPluginConsentStoreMaxBytes) {
      throw const PluginFailure('CONSENT_STORE_LIMIT', '授权记录超过大小上限');
    }
    rootDirectory.createSync(recursive: true);
    final temp = File('${_file.path}.tmp');
    temp.writeAsStringSync(encoded, flush: true);
    if (_file.existsSync()) _file.deleteSync();
    temp.renameSync(_file.path);
  }
}
