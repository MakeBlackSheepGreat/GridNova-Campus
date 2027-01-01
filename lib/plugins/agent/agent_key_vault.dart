/// BYOK 模型密钥存储抽象：工作台只保存用户自己的 API Key，不把密钥写入日志、
/// 会话记录或插件包。测试使用内存实现，生产使用系统安全存储（鸿蒙用应用私有文件）。
///
/// 多配置接入后，密钥既可以按「提供商」保存（旧版行为，仍在用），也可以按
/// 「API 配置 id」保存（同一个提供商的多套端点各自持有自己的密钥）。
library;

import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import 'agent_types.dart';

abstract interface class AgentKeyVault {
  Future<String?> read(AgentProvider provider);
  Future<void> write(AgentProvider provider, String key);
  Future<void> delete(AgentProvider provider);

  /// 按 API 配置 id 读取密钥；没有时为 null（不会抛错）。
  Future<String?> readForProfile(String profileId);

  /// 按 API 配置 id 写入密钥；空串等价于删除。
  Future<void> writeForProfile(String profileId, String key);

  /// 删除某条配置的密钥。
  Future<void> deleteForProfile(String profileId);
}

/// 配置 id 会变成存储键与文件名，只保留安全字符。
String sanitizeAgentProfileKeyId(String profileId) =>
    profileId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');

class MemoryAgentKeyVault implements AgentKeyVault {
  final Map<AgentProvider, String> _keys = {};
  final Map<String, String> _profileKeys = {};

  @override
  Future<String?> read(AgentProvider provider) async => _keys[provider];

  @override
  Future<void> write(AgentProvider provider, String key) async {
    if (key.trim().isEmpty) {
      _keys.remove(provider);
    } else {
      _keys[provider] = key.trim();
    }
  }

  @override
  Future<void> delete(AgentProvider provider) async => _keys.remove(provider);

  @override
  Future<String?> readForProfile(String profileId) async =>
      _profileKeys[profileId];

  @override
  Future<void> writeForProfile(String profileId, String key) async {
    if (key.trim().isEmpty) {
      _profileKeys.remove(profileId);
    } else {
      _profileKeys[profileId] = key.trim();
    }
  }

  @override
  Future<void> deleteForProfile(String profileId) async =>
      _profileKeys.remove(profileId);
}

class DeviceAgentKeyVault implements AgentKeyVault {
  DeviceAgentKeyVault({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const String _prefix = 'gridnova_campus.agent_api_key.v1.';
  static const String _profilePrefix = 'gridnova_campus.agent_api_key.v2.profile.';

  String _storageKey(AgentProvider provider) => '$_prefix${provider.name}';

  String _profileStorageKey(String profileId) =>
      '$_profilePrefix${sanitizeAgentProfileKeyId(profileId)}';

  bool get _isOhos => Platform.operatingSystem == 'ohos';

  Future<Directory> _directory() async {
    final dir = await getApplicationSupportDirectory();
    final d = Directory('${dir.path}${Platform.pathSeparator}gridnova_campus');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  Future<File> _file(AgentProvider provider) async => File(
    '${(await _directory()).path}${Platform.pathSeparator}'
    'agent_api_key.${provider.name}.txt',
  );

  Future<File> _profileFile(String profileId) async => File(
    '${(await _directory()).path}${Platform.pathSeparator}'
    'agent_api_key.profile.${sanitizeAgentProfileKeyId(profileId)}.txt',
  );

  @override
  Future<String?> read(AgentProvider provider) async {
    try {
      if (_isOhos) {
        final file = await _file(provider);
        if (!await file.exists()) return null;
        final value = (await file.readAsString()).trim();
        return value.isEmpty ? null : value;
      }
      final value = await _storage.read(key: _storageKey(provider));
      return (value == null || value.trim().isEmpty) ? null : value.trim();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(AgentProvider provider, String key) async {
    final value = key.trim();
    if (_isOhos) {
      final file = await _file(provider);
      if (value.isEmpty) {
        if (await file.exists()) await file.delete();
      } else {
        await file.writeAsString(value, flush: true);
      }
      return;
    }
    if (value.isEmpty) {
      await _storage.delete(key: _storageKey(provider));
    } else {
      await _storage.write(key: _storageKey(provider), value: value);
    }
  }

  @override
  Future<void> delete(AgentProvider provider) => write(provider, '');

  @override
  Future<String?> readForProfile(String profileId) async {
    try {
      if (_isOhos) {
        final file = await _profileFile(profileId);
        if (!await file.exists()) return null;
        final value = (await file.readAsString()).trim();
        return value.isEmpty ? null : value;
      }
      final value = await _storage.read(key: _profileStorageKey(profileId));
      return (value == null || value.trim().isEmpty) ? null : value.trim();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeForProfile(String profileId, String key) async {
    final value = key.trim();
    if (_isOhos) {
      final file = await _profileFile(profileId);
      if (value.isEmpty) {
        if (await file.exists()) await file.delete();
      } else {
        await file.writeAsString(value, flush: true);
      }
      return;
    }
    if (value.isEmpty) {
      await _storage.delete(key: _profileStorageKey(profileId));
    } else {
      await _storage.write(key: _profileStorageKey(profileId), value: value);
    }
  }

  @override
  Future<void> deleteForProfile(String profileId) =>
      writeForProfile(profileId, '');
}

/// 按配置 id 读取/写入密钥，并兼容旧版「按提供商一份」的密钥库。
///
/// 旧库里的 key 仍在用：某条配置没有自己的密钥、且它是该提供商的第一条配置时，
/// 读取会回落到提供商维度的旧密钥，并顺手迁移到该配置名下（只写不删旧键，
/// 旧版页面与其读取路径不受影响）。
class AgentProfileKeyStore {
  AgentProfileKeyStore(this.vault);

  final AgentKeyVault vault;

  Future<String?> read(
    String profileId,
    AgentProvider provider, {
    bool allowProviderFallback = true,
  }) async {
    try {
      final direct = (await vault.readForProfile(profileId))?.trim();
      if (direct != null && direct.isNotEmpty) return direct;
      if (!allowProviderFallback) return null;
      final legacy = (await vault.read(provider))?.trim();
      if (legacy == null || legacy.isEmpty) return null;
      await vault.writeForProfile(profileId, legacy);
      return legacy;
    } catch (_) {
      return null;
    }
  }

  /// 写入某条配置的密钥；[mirrorProvider] 用于把该提供商第一条配置的密钥
  /// 同步到旧键位，让仍按提供商取密钥的页面拿到同一份。
  Future<void> write(
    String profileId,
    String key, {
    AgentProvider? mirrorProvider,
  }) async {
    await vault.writeForProfile(profileId, key);
    if (mirrorProvider != null) await vault.write(mirrorProvider, key);
  }

  Future<void> delete(
    String profileId, {
    AgentProvider? mirrorProvider,
  }) async {
    await vault.deleteForProfile(profileId);
    if (mirrorProvider != null) await vault.delete(mirrorProvider);
  }
}

class VaultAgentApiKeyProvider implements AgentApiKeyProvider {
  VaultAgentApiKeyProvider(this.vault);
  final AgentKeyVault vault;
  @override
  Future<String?> keyFor(AgentProvider provider) => vault.read(provider);
}

/// 以「当前选中配置」为准的密钥提供器：请求层只问提供商，多配置下真正
/// 属于哪条配置由调用方在 [resolve] 里决定。
class ProfileAgentApiKeyProvider implements AgentApiKeyProvider {
  ProfileAgentApiKeyProvider(this.resolve);

  final Future<String?> Function(AgentProvider provider) resolve;

  @override
  Future<String?> keyFor(AgentProvider provider) => resolve(provider);
}
