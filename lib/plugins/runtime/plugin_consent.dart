/// 宿主拥有的插件运行授权记录：只保存授权指纹，按插件、发布者、安装来源
/// 与完整权限快照（能力 + 精确源）匹配；任一维度变化即失效并重新确认。
///
/// 记录位于应用私有插件商店目录，不进入插件可读写的 `plugin_state`，
/// 也不保存 Cookie、账号或令牌。
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'plugin_manifest.dart';

const String kPluginConsentFormat = 'gridnova.plugin-consents';
const int kPluginConsentFormatVersion = 1;
const int kPluginConsentStoreMaxBytes = 128 * 1024;
const int kPluginConsentStoreMaxRecords = 256;
const String kPluginInstallConsentPurpose = 'install';
const String kPluginInstallConsentKind = 'install';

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

/// 授权指纹覆盖插件身份、发布者、安装来源与完整权限/源快照。
String pluginConsentFingerprint({
  required String pluginId,
  String? publisherKeyId,
  String? source,
  required Iterable<PermissionRequest> permissions,
  String purpose = '',
  String scope = '',
}) {
  final payload = jsonEncode([
    if (purpose.trim().isNotEmpty) purpose.trim(),
    pluginId.trim(),
    (publisherKeyId ?? '').trim(),
    (source ?? '').trim(),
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
        !RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(fingerprint) ||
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
  final Map<String, Future<bool>> _pendingConsents = {};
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

  Future<bool> hasConsent({
    required String pluginId,
    String? publisherKeyId,
    String? source,
    required Iterable<PermissionRequest> permissions,
    String purpose = '',
    String scope = '',
  }) async {
    _ensureLoaded();
    final fingerprint = pluginConsentFingerprint(
      pluginId: pluginId,
      publisherKeyId: publisherKeyId,
      source: source,
      permissions: permissions,
      purpose: purpose,
      scope: scope,
    );
    return _records.containsKey(fingerprint);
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

  /// 查找已记录授权；没有记录时只弹一次明确确认，并发调用共享同一个确认结果。
  Future<bool> ensureConsent({
    required String pluginId,
    String? publisherKeyId,
    String? source,
    required Iterable<PermissionRequest> permissions,
    required Future<bool> Function() prompt,
    required String kind,
    String purpose = '',
    String scope = '',
  }) {
    final fingerprint = pluginConsentFingerprint(
      pluginId: pluginId,
      publisherKeyId: publisherKeyId,
      source: source,
      permissions: permissions,
      purpose: purpose,
      scope: scope,
    );
    final pending = _pendingConsents[fingerprint];
    if (pending != null) return pending;
    final future = () async {
      try {
        final remembered = await hasConsent(
          pluginId: pluginId,
          publisherKeyId: publisherKeyId,
          source: source,
          permissions: permissions,
          purpose: purpose,
          scope: scope,
        );
        if (remembered) return true;
        final approved = await prompt();
        if (!approved) return false;
        try {
          await remember(
            pluginId: pluginId,
            publisherKeyId: publisherKeyId,
            source: source,
            permissions: permissions,
            kind: kind,
            purpose: purpose,
            scope: scope,
          );
        } catch (_) {
          // 持久化失败仍允许本次已确认动作，但下次会重新询问。
        }
        return true;
      } finally {
        _pendingConsents.remove(fingerprint);
      }
    }();
    _pendingConsents[fingerprint] = future;
    return future;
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

  /// 撤回某插件的全部运行授权（停用、卸载或用户主动撤回时调用）。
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
