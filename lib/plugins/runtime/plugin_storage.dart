/// 插件独立存储命名空间：按 pluginId 隔离的小型 JSON 键值状态。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../contracts/plugin_manifest.dart';

const int kPluginStorageMaxBytes = 256 * 1024;
const int kPluginStorageMaxKeys = 128;

abstract interface class PluginStorage {
  Future<Object?> read(String pluginId, String key);
  Future<void> write(String pluginId, String key, Object? value);
  Future<void> remove(String pluginId, String key);
}

/// 用于测试或未绑定数据目录的宿主内存实现。
class MemoryPluginStorage implements PluginStorage {
  final Map<String, Map<String, Object?>> _data = {};
  @override
  Future<Object?> read(String pluginId, String key) async =>
      _data[pluginId]?[key];
  @override
  Future<void> write(String pluginId, String key, Object? value) async {
    final namespace = _data.putIfAbsent(pluginId, () => {});
    if (!namespace.containsKey(key) &&
        namespace.length >= kPluginStorageMaxKeys) {
      throw const PluginFailure('STORAGE_LIMIT', '插件存储键数量超过上限');
    }
    namespace[key] = value;
    final encoded = jsonEncode(namespace);
    if (utf8.encode(encoded).length > kPluginStorageMaxBytes) {
      namespace.remove(key);
      throw const PluginFailure('STORAGE_LIMIT', '插件存储超过 256 KiB 上限');
    }
  }

  @override
  Future<void> remove(String pluginId, String key) async {
    _data[pluginId]?.remove(key);
  }
}

/// 文件实现：每个插件一个独立目录/state.json；只存储 JSON 值，原子替换写入。
class FilePluginStorage implements PluginStorage {
  FilePluginStorage(this.rootDirectory);
  final Directory rootDirectory;
  final Map<String, Future<void>> _tails = {};

  Future<T> _serial<T>(String pluginId, Future<T> Function() action) {
    final previous = _tails[pluginId] ?? Future<void>.value();
    final completer = Completer<T>();
    _tails[pluginId] = previous.then((_) async {
      try {
        completer.complete(await action());
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  File _file(String pluginId) => File(
    '${rootDirectory.path}${Platform.pathSeparator}$pluginId${Platform.pathSeparator}state.json',
  );

  Future<Map<String, Object?>> _load(String pluginId) async {
    final file = _file(pluginId);
    if (!await file.exists()) return {};
    try {
      final raw = jsonDecode(await file.readAsString());
      if (raw is! Map ||
          raw['format'] != 'gridnova.plugin-state' ||
          raw['formatVersion'] != 1 ||
          raw['values'] is! Map) {
        throw const PluginFailure('STORAGE_CORRUPT', '插件状态文件格式无效');
      }
      return (raw['values'] as Map).map((k, v) => MapEntry(k.toString(), v));
    } on PluginFailure {
      rethrow;
    } catch (_) {
      throw const PluginFailure('STORAGE_CORRUPT', '插件状态文件损坏');
    }
  }

  Future<void> _save(String pluginId, Map<String, Object?> values) async {
    final encoded = jsonEncode({
      'format': 'gridnova.plugin-state',
      'formatVersion': 1,
      'pluginId': pluginId,
      'values': values,
    });
    if (utf8.encode(encoded).length > kPluginStorageMaxBytes) {
      throw const PluginFailure('STORAGE_LIMIT', '插件存储超过 256 KiB 上限');
    }
    final file = _file(pluginId);
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(encoded, flush: true);
    if (await file.exists()) await file.delete();
    await tmp.rename(file.path);
  }

  @override
  Future<Object?> read(String pluginId, String key) =>
      _serial(pluginId, () async => (await _load(pluginId))[key]);
  @override
  Future<void> write(String pluginId, String key, Object? value) => _serial(
    pluginId,
    () async {
      final values = await _load(pluginId);
      if (!values.containsKey(key) && values.length >= kPluginStorageMaxKeys) {
        throw const PluginFailure('STORAGE_LIMIT', '插件存储键数量超过上限');
      }
      values[key] = value;
      await _save(pluginId, values);
    },
  );
  @override
  Future<void> remove(String pluginId, String key) =>
      _serial(pluginId, () async {
        final values = await _load(pluginId);
        if (values.remove(key) != null) await _save(pluginId, values);
      });
}
