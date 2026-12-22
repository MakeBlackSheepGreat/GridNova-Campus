/// BYOK 模型密钥存储抽象：工作台只保存用户自己的 API Key，不把密钥写入日志、
/// 会话记录或插件包。测试使用内存实现，生产使用系统安全存储（鸿蒙用应用私有文件）。
library;

import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import 'agent_types.dart';

abstract interface class AgentKeyVault {
  Future<String?> read(AgentProvider provider);
  Future<void> write(AgentProvider provider, String key);
  Future<void> delete(AgentProvider provider);
}

class MemoryAgentKeyVault implements AgentKeyVault {
  final Map<AgentProvider, String> _keys = {};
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
}

class DeviceAgentKeyVault implements AgentKeyVault {
  DeviceAgentKeyVault({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const String _prefix = 'gridnova_campus.agent_api_key.v1.';
  String _storageKey(AgentProvider provider) => '$_prefix${provider.name}';

  bool get _isOhos => Platform.operatingSystem == 'ohos';

  Future<File> _file(AgentProvider provider) async {
    final dir = await getApplicationSupportDirectory();
    final d = Directory('${dir.path}${Platform.pathSeparator}gridnova_campus');
    if (!await d.exists()) await d.create(recursive: true);
    return File(
      '${d.path}${Platform.pathSeparator}agent_api_key.${provider.name}.txt',
    );
  }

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
}

class VaultAgentApiKeyProvider implements AgentApiKeyProvider {
  VaultAgentApiKeyProvider(this.vault);
  final AgentKeyVault vault;
  @override
  Future<String?> keyFor(AgentProvider provider) => vault.read(provider);
}
