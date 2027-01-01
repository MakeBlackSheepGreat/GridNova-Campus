/// 插件独立存储命名空间：按 pluginId 隔离的小型 JSON 键值状态。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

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
///
/// 写入策略与保险库一致：临时文件 → 轮转 `state.json.bak` → 原子替换，任何一步
/// 崩溃磁盘上都留得下一份可解析的完整状态；主文件缺失或损坏时自动回退到备份，
/// 而不是把插件配置当成「空」。
///
/// 读取走进程内缓存：一次同步会连续 `storage_write` 几十个键，旧实现对每次写入
/// 都要重新读盘并解析整份 state.json（上限 256 KiB），缓存后每个插件只解析一次。
/// 同一状态文件在本进程内的写入代次。
///
/// 只靠文件修改时间判定失效并不可靠：同一次同步会在毫秒级连续写同一份等长
/// 内容，部分文件系统的 mtime 精度不足以区分，缓存会读到旧值。代次由所有
/// 实例共享，任何实例写盘都会让其它实例的缓存失效。
final Map<String, int> _pluginStateGenerations = {};

/// 单个插件的进程内状态缓存；[stamp] 记录对应磁盘文件的修改时间与大小。
class _CachedPluginState {
  _CachedPluginState(this.values, this.stamp, this.generation);

  final Map<String, Object?> values;
  String stamp;
  int generation;
}

class FilePluginStorage implements PluginStorage {
  FilePluginStorage(this.rootDirectory);
  final Directory rootDirectory;
  final Map<String, Future<void>> _tails = {};
  final Map<String, _CachedPluginState> _cache = {};
  int _fileWrites = 0;

  /// 实际写盘次数（诊断与测试用）。
  @visibleForTesting
  int get fileWriteCount => _fileWrites;

  /// 清空缓存（例如外部改动了状态文件后）。
  @visibleForTesting
  void resetCache() => _cache.clear();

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

  File _backupFile(String pluginId) => File('${_file(pluginId).path}.bak');

  /// 文件戳：修改时间 + 大小。同一根目录下可能有多个实例（插件页、后台调度、
  /// AI 工作台各自持有），缓存必须靠戳失效，否则一个实例的写入对另一个不可见。
  Future<String?> _stampOf(File file) async {
    try {
      if (!await file.exists()) return null;
      final stat = await file.stat();
      return '${stat.modified.microsecondsSinceEpoch}:${stat.size}';
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, Object?>> _load(String pluginId) async {
    final file = _file(pluginId);
    final stamp = await _stampOf(file) ?? '';
    final generation = _pluginStateGenerations[file.path] ?? 0;
    final cached = _cache[pluginId];
    if (cached != null &&
        cached.generation == generation &&
        cached.stamp == stamp) {
      return cached.values;
    }
    final values =
        await _tryRead(file) ??
        await _tryRead(_backupFile(pluginId)) ??
        <String, Object?>{};
    _cache[pluginId] = _CachedPluginState(values, stamp, generation);
    return values;
  }

  /// 读取并解析一份状态文件；不存在或损坏时返回 null，交给调用方回退。
  Future<Map<String, Object?>?> _tryRead(File file) async {
    if (!await file.exists()) return null;
    try {
      final raw = jsonDecode(await file.readAsString());
      if (raw is! Map ||
          raw['format'] != 'gridnova.plugin-state' ||
          raw['formatVersion'] != 1 ||
          raw['values'] is! Map) {
        return null;
      }
      return (raw['values'] as Map).map((k, v) => MapEntry(k.toString(), v));
    } catch (_) {
      return null;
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
    // 先复制备份再替换：直接 delete 主文件会让「删掉旧文件、搬入新文件」之间
    // 出现主文件不存在的窗口，进程在这个窗口被杀就丢整份插件状态。
    if (await file.exists()) {
      try {
        await file.copy(_backupFile(pluginId).path);
      } catch (_) {
        // 备份失败不阻断主流程：主文件仍在，最坏情况是少一份回退副本。
      }
    }
    try {
      await tmp.rename(file.path);
    } catch (_) {
      await tmp.copy(file.path);
      try {
        await tmp.delete();
      } catch (_) {
        // 最佳努力：残留临时文件不影响读取。
      }
    }
    _fileWrites++;
    final generation = (_pluginStateGenerations[file.path] ?? 0) + 1;
    _pluginStateGenerations[file.path] = generation;
    final cached = _cache[pluginId];
    if (cached != null) {
      cached.stamp = await _stampOf(file) ?? '';
      cached.generation = generation;
    }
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
