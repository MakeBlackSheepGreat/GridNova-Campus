/// 宿主专用的插件持久会话存储：设备绑定 AES-GCM 加密文件，只保存服务端明确
/// 过期的 Cookie 与脱敏会话元数据，不进入插件可读写目录。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;

import '../../data/crypto.dart';
import '../../data/device_key_store.dart';
import '../../data/vault.dart' show Vault;
import '../contracts/plugin_primitives.dart';

/// 会话身份指纹：只覆盖插件 id 与发布者密钥。
///
/// 安装来源、版本号与权限快照都不进入会话身份——它们会随正常升级变化，而
/// 登录态不该因此失效。来源与权限仍分别由授权记录（`PluginConsentStore`）
/// 与每次请求的源白名单把关。
String pluginSessionFingerprint({
  required String pluginId,
  String? publisherKeyId,
}) {
  final payload = jsonEncode([
    'session',
    pluginId.trim(),
    (publisherKeyId ?? '').trim(),
  ]);
  return 'sha256:${sha256.convert(utf8.encode(payload))}';
}

const String kPluginSessionFormat = 'gridnova.plugin-sessions';
const int kPluginSessionFormatVersion = 1;
const int kPluginSessionStoreMaxBytes = 512 * 1024;
const int kPluginSessionStoreMaxSessions = 64;
const int kPluginSessionStoreMaxCookies = 128;
const int kPluginSessionCookieMaxValueBytes = 8192;

class PersistedSessionCookie {
  const PersistedSessionCookie({
    required this.name,
    required this.value,
    required this.domain,
    required this.path,
    required this.hostOnly,
    required this.secure,
    required this.expiresAt,
    this.sessionOnly = false,
  });

  final String name;
  final String value;
  final String domain;
  final String path;
  final bool hostOnly;
  final bool secure;
  final DateTime expiresAt;

  /// 服务端没有给过期时间的会话级 Cookie。
  ///
  /// 这类 Cookie 原本不落盘（浏览器语义下关掉进程就没了）；为了让登录态能在
  /// 重启与插件升级后延续，宿主只在插件已授权的精确源范围内、以不超过
  /// [PluginSessionStore] 的 TTL 上限保存，并在恢复后仍要求服务端复核。
  final bool sessionOnly;

  Map<String, Object?> toJson() => {
    'name': name,
    'value': value,
    'domain': domain,
    'path': path,
    'hostOnly': hostOnly,
    'secure': secure,
    'expiresAt': expiresAt.toUtc().toIso8601String(),
    if (sessionOnly) 'sessionOnly': true,
  };

  static PersistedSessionCookie fromJson(Object? raw) {
    if (raw is! Map) throw const FormatException('cookie must be object');
    final name = raw['name'];
    final value = raw['value'];
    final domain = raw['domain'];
    final path = raw['path'];
    final hostOnly = raw['hostOnly'];
    final secure = raw['secure'];
    final expiresAtRaw = raw['expiresAt'];
    if (name is! String ||
        !RegExp(r"^[A-Za-z0-9!#$%&'*+\-.^_`|~]+$").hasMatch(name) ||
        name.length > 256 ||
        value is! String ||
        utf8.encode(value).length > kPluginSessionCookieMaxValueBytes ||
        value.contains('\r') ||
        value.contains('\n') ||
        domain is! String ||
        domain.length > 253 ||
        !RegExp(
          r'^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)*$',
        ).hasMatch(domain) ||
        path is! String ||
        !path.startsWith('/') ||
        path.length > 1024 ||
        path.contains('\r') ||
        path.contains('\n') ||
        hostOnly is! bool ||
        secure is! bool ||
        expiresAtRaw is! String) {
      throw const FormatException('invalid persisted cookie');
    }
    final expiresAt = DateTime.tryParse(expiresAtRaw);
    if (expiresAt == null) {
      throw const FormatException('invalid cookie expiry');
    }
    return PersistedSessionCookie(
      name: name,
      value: value,
      domain: domain,
      path: path,
      hostOnly: hostOnly,
      secure: secure,
      expiresAt: expiresAt,
      // 旧文件没有该字段：按「服务端明确过期」处理，行为与升级前一致。
      sessionOnly: raw['sessionOnly'] == true,
    );
  }
}

class PluginSessionRecord {
  const PluginSessionRecord({
    required this.pluginId,
    required this.sessionKey,
    required this.fingerprint,
    required this.publisherKeyId,
    required this.source,
    required this.vaultBinding,
    required this.maskedIdentifier,
    required this.activatedAt,
    required this.expiresAt,
    required this.cookies,
  });

  final String pluginId;
  final String sessionKey;
  final String fingerprint;
  final String publisherKeyId;
  final String source;
  final String vaultBinding;
  final String maskedIdentifier;
  final DateTime activatedAt;
  final DateTime expiresAt;
  final List<PersistedSessionCookie> cookies;

  PluginSessionRecord copyWith({
    List<PersistedSessionCookie>? cookies,
    DateTime? expiresAt,
    String? fingerprint,
    String? source,
  }) => PluginSessionRecord(
    pluginId: pluginId,
    sessionKey: sessionKey,
    fingerprint: fingerprint ?? this.fingerprint,
    publisherKeyId: publisherKeyId,
    source: source ?? this.source,
    vaultBinding: vaultBinding,
    maskedIdentifier: maskedIdentifier,
    activatedAt: activatedAt,
    expiresAt: expiresAt ?? this.expiresAt,
    cookies: cookies ?? this.cookies,
  );

  Map<String, Object?> toJson() => {
    'pluginId': pluginId,
    'sessionKey': sessionKey,
    'fingerprint': fingerprint,
    'publisherKeyId': publisherKeyId,
    'source': source,
    'vaultBinding': vaultBinding,
    'maskedIdentifier': maskedIdentifier,
    'activatedAt': activatedAt.toUtc().toIso8601String(),
    'expiresAt': expiresAt.toUtc().toIso8601String(),
    'cookies': [for (final cookie in cookies) cookie.toJson()],
  };

  static PluginSessionRecord fromJson(Object? raw) {
    if (raw is! Map) throw const FormatException('session must be object');
    final pluginId = raw['pluginId'];
    final sessionKey = raw['sessionKey'];
    final fingerprint = raw['fingerprint'];
    final publisherKeyId = raw['publisherKeyId'];
    final source = raw['source'];
    final vaultBinding = raw['vaultBinding'];
    final maskedIdentifier = raw['maskedIdentifier'];
    final activatedAtRaw = raw['activatedAt'];
    final expiresAtRaw = raw['expiresAt'];
    final rawCookies = raw['cookies'];
    if (pluginId is! String ||
        !isValidPluginId(pluginId) ||
        sessionKey != '$pluginId#session' ||
        fingerprint is! String ||
        !isValidSessionFingerprint(fingerprint) ||
        publisherKeyId is! String ||
        publisherKeyId.isEmpty ||
        publisherKeyId.length > 256 ||
        source is! String ||
        source.isEmpty ||
        source.length > 1024 ||
        vaultBinding is! String ||
        !isValidSha256Hex(vaultBinding) ||
        maskedIdentifier is! String ||
        maskedIdentifier.isEmpty ||
        maskedIdentifier.length > 64 ||
        !maskedIdentifier.contains('*') ||
        activatedAtRaw is! String ||
        expiresAtRaw is! String ||
        rawCookies is! List ||
        rawCookies.isEmpty ||
        rawCookies.length > kPluginSessionStoreMaxCookies) {
      throw const FormatException('invalid session record');
    }
    final activatedAt = DateTime.tryParse(activatedAtRaw);
    final expiresAt = DateTime.tryParse(expiresAtRaw);
    if (activatedAt == null ||
        expiresAt == null ||
        !expiresAt.isAfter(activatedAt)) {
      throw const FormatException('invalid session timeline');
    }
    final cookies =
        [for (final item in rawCookies) PersistedSessionCookie.fromJson(item)]
          ..sort((a, b) {
            final byDomain = a.domain.compareTo(b.domain);
            if (byDomain != 0) return byDomain;
            final byPath = a.path.compareTo(b.path);
            if (byPath != 0) return byPath;
            return a.name.compareTo(b.name);
          });
    return PluginSessionRecord(
      pluginId: pluginId,
      sessionKey: sessionKey,
      fingerprint: fingerprint,
      publisherKeyId: publisherKeyId,
      source: source,
      vaultBinding: vaultBinding,
      maskedIdentifier: maskedIdentifier,
      activatedAt: activatedAt,
      expiresAt: expiresAt,
      cookies: List.unmodifiable(cookies),
    );
  }
}

/// 独立加密文件；读、解密或结构校验失败时返回空记录（失败关闭）。
class PluginSessionStore {
  PluginSessionStore({
    required this.directory,
    required this.keyStore,
    required this.crypto,
    this.maxSessionTtl = const Duration(days: 7),
  });

  final Directory directory;
  final KeyStore keyStore;
  final CryptoService crypto;
  final Duration maxSessionTtl;

  static const String fileName = 'plugin_sessions.sbk';
  static const String backupName = 'plugin_sessions.sbk.bak';
  static const String tmpName = 'plugin_sessions.sbk.tmp';

  final Map<String, PluginSessionRecord> _records = {};
  Future<void>? _loadFuture;
  Future<void> _tail = Future<void>.value();

  File get _file => File('${directory.path}${Platform.pathSeparator}$fileName');
  File get _backup =>
      File('${directory.path}${Platform.pathSeparator}$backupName');
  File get _tmp => File('${directory.path}${Platform.pathSeparator}$tmpName');

  static Future<bool> hasStoreFile(Directory vaultDirectory) async {
    try {
      return await File(
        '${vaultDirectory.path}${Platform.pathSeparator}$fileName',
      ).exists();
    } catch (_) {
      return false;
    }
  }

  /// 由保险库密文容器中稳定的 salt 派生；密文内容每次保存变化不会影响它。
  static Future<String?> computeVaultBinding(Directory vaultDirectory) async {
    try {
      final file = File(
        '${vaultDirectory.path}${Platform.pathSeparator}${Vault.fileName}',
      );
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      final payload = VaultFormat.decode(bytes);
      if (payload.params.kdf != KdfAlgorithm.deviceBound) return null;
      return sha256.convert(payload.salt).toString();
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, PluginSessionRecord>> load() async {
    await _ensureLoaded();
    return Map.unmodifiable(_records);
  }

  Future<void> put(PluginSessionRecord record) {
    return _serial(() async {
      await _ensureLoaded();
      if (record.expiresAt.difference(record.activatedAt) > maxSessionTtl) {
        throw StateError('会话有效期超过宿主上限');
      }
      final previous = Map<String, PluginSessionRecord>.of(_records);
      _records[record.pluginId] = record;
      try {
        await _persist();
      } catch (_) {
        _records
          ..clear()
          ..addAll(previous);
        rethrow;
      }
    });
  }

  Future<void> remove(String pluginId) => removeMany([pluginId]);

  Future<void> removeMany(Iterable<String> pluginIds) {
    return _serial(() async {
      await _ensureLoaded();
      final ids = pluginIds.toSet();
      final previous = Map<String, PluginSessionRecord>.of(_records);
      _records.removeWhere((key, _) => ids.contains(key));
      if (_records.length == previous.length) return;
      if (_records.isEmpty && await _deleteAllFiles()) return;
      try {
        await _persist();
      } catch (_) {
        // 登出/撤销后的旧密文不能留待下次恢复：删除主文件即失败关闭为空会话。
        final deleted = await _deleteAllFiles();
        if (deleted) {
          _records.clear();
          return;
        }
        _records
          ..clear()
          ..addAll(previous);
        rethrow;
      }
    });
  }

  Future<void> clear() {
    return _serial(() async {
      _records.clear();
      _loadFuture = Future<void>.value();
      await _deleteAllFiles();
    });
  }

  Future<T> _serial<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stack) {
        completer.completeError(error, stack);
      }
    });
    return completer.future;
  }

  Future<void> _ensureLoaded() => _loadFuture ??= _load();

  Future<void> _load() async {
    _records.clear();
    try {
      if (!await _file.exists()) return;
      final length = await _file.length();
      if (length <= VaultFormat.headerFixedSize ||
          length > kPluginSessionStoreMaxBytes + 4096) {
        throw const FormatException('session store size invalid');
      }
      final rawKey = await keyStore.read();
      if (rawKey == null) throw const FormatException('device key missing');
      final payload = VaultFormat.decode(await _file.readAsBytes());
      if (payload.params.kdf != KdfAlgorithm.deviceBound) {
        throw const FormatException('session store kdf unsupported');
      }
      final key = crypto.keyFromRaw(
        rawKey,
        salt: payload.salt,
        params: payload.params,
      );
      try {
        final clear = await crypto.unseal(payload, key);
        final decoded = jsonDecode(utf8.decode(clear));
        if (decoded is! Map ||
            decoded['format'] != kPluginSessionFormat ||
            decoded['formatVersion'] != kPluginSessionFormatVersion ||
            decoded['sessions'] is! List) {
          throw const FormatException('session store format invalid');
        }
        final sessions = decoded['sessions'] as List;
        if (sessions.length > kPluginSessionStoreMaxSessions) {
          throw const FormatException('session store too many records');
        }
        final loaded = <String, PluginSessionRecord>{};
        for (final item in sessions) {
          final record = PluginSessionRecord.fromJson(item);
          if (loaded.containsKey(record.pluginId)) {
            throw const FormatException('duplicate session record');
          }
          if (record.expiresAt.difference(record.activatedAt) > maxSessionTtl) {
            throw const FormatException('session ttl exceeds limit');
          }
          loaded[record.pluginId] = record;
        }
        _records.addAll(loaded);
      } finally {
        key.wipe();
      }
    } catch (_) {
      _records.clear();
    }
  }

  Future<void> _persist() async {
    if (_records.length > kPluginSessionStoreMaxSessions) {
      throw StateError('会话记录超过上限');
    }
    final rawKey = await keyStore.ensure();
    final ordered = _records.values.toList()
      ..sort((a, b) => a.pluginId.compareTo(b.pluginId));
    final encoded = jsonEncode({
      'format': kPluginSessionFormat,
      'formatVersion': kPluginSessionFormatVersion,
      'sessions': [for (final record in ordered) record.toJson()],
    });
    final plain = Uint8List.fromList(utf8.encode(encoded));
    if (plain.length > kPluginSessionStoreMaxBytes) {
      throw StateError('会话存储超过大小上限');
    }
    final key = crypto.keyFromRaw(rawKey);
    try {
      final sealed = await crypto.seal(plain, key);
      final bytes = VaultFormat.encode(sealed);
      await directory.create(recursive: true);
      await _tmp.writeAsBytes(bytes, flush: true);
      if (await _file.exists()) {
        try {
          if (await _backup.exists()) await _backup.delete();
          await _file.copy(_backup.path);
        } catch (_) {
          // 最佳努力备份旧主文件。
        }
      }
      try {
        await _tmp.rename(_file.path);
      } catch (_) {
        await _tmp.copy(_file.path);
        try {
          await _tmp.delete();
        } catch (_) {}
      }
    } finally {
      key.wipe();
    }
  }

  Future<bool> _deleteAllFiles() async {
    var ok = true;
    for (final file in [_tmp, _file, _backup]) {
      try {
        if (await file.exists()) await file.delete();
      } catch (_) {
        if (file.path == _file.path) ok = false;
      }
    }
    return ok;
  }
}
