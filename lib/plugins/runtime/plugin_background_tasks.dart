/// 宿主侧后台任务状态：不放入插件可写的 `plugin_state`。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

enum PluginBackgroundTaskPhase { running, succeeded, failed }

class PluginBackgroundTaskState {
  const PluginBackgroundTaskState({
    required this.pluginId,
    required this.taskId,
    required this.flowId,
    required this.phase,
    this.completedSteps = 0,
    this.totalSteps = 0,
    this.currentStep = '',
    this.errorCode,
    this.startedAt,
    this.finishedAt,
    this.updatedAt,
    this.attempts = 0,
    this.nextAttemptAt,
  });

  final String pluginId;
  final String taskId;
  final String flowId;
  final PluginBackgroundTaskPhase phase;
  final int completedSteps;
  final int totalSteps;
  final String currentStep;
  final String? errorCode;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  final DateTime? updatedAt;

  /// 连续失败次数；成功后清零，用于退避间隔计算。
  final int attempts;

  /// 失败退避的最近可重试时间；为空表示按常规间隔调度。
  final DateTime? nextAttemptAt;

  double get progress {
    if (totalSteps <= 0) {
      return phase == PluginBackgroundTaskPhase.succeeded ? 1 : 0;
    }
    return (completedSteps / totalSteps).clamp(0, 1).toDouble();
  }

  PluginBackgroundTaskState copyWith({
    PluginBackgroundTaskPhase? phase,
    int? completedSteps,
    int? totalSteps,
    String? currentStep,
    Object? errorCode = _unset,
    DateTime? startedAt,
    Object? finishedAt = _unset,
    DateTime? updatedAt,
    int? attempts,
    Object? nextAttemptAt = _unset,
  }) => PluginBackgroundTaskState(
    pluginId: pluginId,
    taskId: taskId,
    flowId: flowId,
    phase: phase ?? this.phase,
    completedSteps: completedSteps ?? this.completedSteps,
    totalSteps: totalSteps ?? this.totalSteps,
    currentStep: currentStep ?? this.currentStep,
    errorCode: identical(errorCode, _unset)
        ? this.errorCode
        : errorCode as String?,
    startedAt: startedAt ?? this.startedAt,
    finishedAt: identical(finishedAt, _unset)
        ? this.finishedAt
        : finishedAt as DateTime?,
    updatedAt: updatedAt ?? this.updatedAt,
    attempts: attempts ?? this.attempts,
    nextAttemptAt: identical(nextAttemptAt, _unset)
        ? this.nextAttemptAt
        : nextAttemptAt as DateTime?,
  );

  Map<String, Object?> toJson() => {
    'pluginId': pluginId,
    'taskId': taskId,
    'flowId': flowId,
    'phase': phase.name,
    'completedSteps': completedSteps,
    'totalSteps': totalSteps,
    if (currentStep.isNotEmpty) 'currentStep': currentStep,
    if (errorCode != null) 'errorCode': errorCode,
    if (startedAt != null) 'startedAt': startedAt!.toUtc().toIso8601String(),
    if (finishedAt != null) 'finishedAt': finishedAt!.toUtc().toIso8601String(),
    if (updatedAt != null) 'updatedAt': updatedAt!.toUtc().toIso8601String(),
    if (attempts > 0) 'attempts': attempts,
    if (nextAttemptAt != null)
      'nextAttemptAt': nextAttemptAt!.toUtc().toIso8601String(),
  };

  static PluginBackgroundTaskState? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final pluginId = raw['pluginId'];
    final taskId = raw['taskId'];
    final flowId = raw['flowId'];
    final phaseName = raw['phase'];
    if (pluginId is! String ||
        taskId is! String ||
        flowId is! String ||
        phaseName is! String) {
      return null;
    }
    PluginBackgroundTaskPhase? phase;
    for (final value in PluginBackgroundTaskPhase.values) {
      if (value.name == phaseName) phase = value;
    }
    if (phase == null) return null;
    int readCount(Object? value) => value is int && value >= 0 ? value : 0;
    String? readText(Object? value) =>
        value is String && value.isNotEmpty ? value : null;
    DateTime? readDate(Object? value) =>
        value is String ? DateTime.tryParse(value)?.toUtc() : null;
    return PluginBackgroundTaskState(
      pluginId: pluginId,
      taskId: taskId,
      flowId: flowId,
      phase: phase,
      completedSteps: readCount(raw['completedSteps']),
      totalSteps: readCount(raw['totalSteps']),
      currentStep: readText(raw['currentStep']) ?? '',
      errorCode: readText(raw['errorCode']),
      startedAt: readDate(raw['startedAt']),
      finishedAt: readDate(raw['finishedAt']),
      updatedAt: readDate(raw['updatedAt']),
      attempts: readCount(raw['attempts']),
      nextAttemptAt: readDate(raw['nextAttemptAt']),
    );
  }

  static const Object _unset = Object();
}

/// 宿主任务状态存储；文件损坏或不可读时按空状态失败关闭。
class PluginBackgroundTaskRegistry {
  PluginBackgroundTaskRegistry({required this.dataDirProvider});

  final Directory? Function() dataDirProvider;
  final Map<String, PluginBackgroundTaskState> _tasks = {};
  final Map<String, int> _generations = {};
  Future<void> _tail = Future<void>.value();
  bool _loaded = false;

  static const String directoryName = 'plugin_tasks';
  static const String fileName = 'tasks.json';
  static const String _format = 'gridnova.background-tasks';
  static const int _formatVersion = 1;
  static const int _maxTasks = 128;
  static const int _maxBytes = 512 * 1024;

  Future<T> _serial<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  File? _file() {
    final root = dataDirProvider();
    if (root == null) return null;
    return File(
      '${root.path}${Platform.pathSeparator}$directoryName'
      '${Platform.pathSeparator}$fileName',
    );
  }

  File _backup(File file) => File('${file.path}.bak');

  String _key(String pluginId, String taskId) => '$pluginId::$taskId';

  /// 任务代次：记录被清理或淘汰后自增，调度器据此丢弃过期写回。
  int generationOf(String pluginId, String taskId) =>
      _generations[_key(pluginId, taskId)] ?? 0;

  void _bumpGeneration(String key) {
    _generations[key] = (_generations[key] ?? 0) + 1;
    if (_generations.length <= _maxTasks * 4) return;
    _generations.removeWhere((key, _) => !_tasks.containsKey(key));
  }

  Future<void> _loadIfNeeded() async {
    if (_loaded) return;
    final file = _file();
    if (file == null) return;
    _loaded = true;
    Map<String, Object?>? decoded;
    for (final candidate in [file, _backup(file)]) {
      try {
        if (!await candidate.exists()) continue;
        if (await candidate.length() > _maxBytes) continue;
        final raw = jsonDecode(await candidate.readAsString());
        if (raw is Map &&
            raw['format'] == _format &&
            raw['formatVersion'] == _formatVersion &&
            raw['tasks'] is List) {
          decoded = Map<String, Object?>.from(raw);
          break;
        }
      } catch (_) {
        // 尝试下一个可恢复文件。
      }
    }
    if (decoded == null) return;
    for (final item in decoded['tasks'] as List) {
      final task = PluginBackgroundTaskState.fromJson(item);
      if (task != null) {
        _tasks[_key(task.pluginId, task.taskId)] = task;
      }
    }
  }

  Future<void> _save() async {
    final file = _file();
    if (file == null) return;
    final encoded = jsonEncode({
      'format': _format,
      'formatVersion': _formatVersion,
      'tasks': [for (final task in _tasks.values) task.toJson()],
    });
    if (utf8.encode(encoded).length > _maxBytes) return;
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(encoded, flush: true);
    if (await file.exists()) {
      try {
        final backup = _backup(file);
        if (await backup.exists()) await backup.delete();
        await file.copy(backup.path);
      } catch (_) {
        // 备份是最佳努力，不能阻塞正式替换。
      }
    }
    try {
      await tmp.rename(file.path);
    } catch (_) {
      await tmp.copy(file.path);
      try {
        await tmp.delete();
      } catch (_) {
        // 最佳努力清理临时文件。
      }
    }
  }

  Future<List<PluginBackgroundTaskState>> list() => _serial(() async {
    await _loadIfNeeded();
    return List.unmodifiable(_tasks.values);
  });

  Future<PluginBackgroundTaskState?> read(String pluginId, String taskId) =>
      _serial(() async {
        await _loadIfNeeded();
        return _tasks[_key(pluginId, taskId)];
      });

  /// 写入任务状态；传入 `expectedGeneration` 且代次已变化时丢弃本次写回。
  Future<bool> write(
    PluginBackgroundTaskState task, {
    int? expectedGeneration,
  }) => _serial(() async {
    await _loadIfNeeded();
    final key = _key(task.pluginId, task.taskId);
    if (expectedGeneration != null &&
        generationOf(task.pluginId, task.taskId) != expectedGeneration) {
      return false;
    }
    if (!_tasks.containsKey(key) && _tasks.length >= _maxTasks) {
      final evicted = _tasks.keys.first;
      _tasks.remove(evicted);
      _bumpGeneration(evicted);
    }
    _tasks[key] = task;
    await _save();
    return true;
  });

  /// 卸载插件后清理其全部任务记录；不存在记录时不写盘。
  Future<void> removePlugin(String pluginId) => _serial(() async {
    await _loadIfNeeded();
    final prefix = '$pluginId::';
    final removed = _tasks.keys.where((key) => key.startsWith(prefix)).toList();
    if (removed.isEmpty) return;
    for (final key in removed) {
      _tasks.remove(key);
      _bumpGeneration(key);
    }
    await _save();
  });

  /// 只保留仍然安装的插件任务，避免卸载残留长期占用状态文件。
  Future<void> pruneToInstalled(Set<String> pluginIds) => _serial(() async {
    await _loadIfNeeded();
    final removed = _tasks.values
        .where((task) => !pluginIds.contains(task.pluginId))
        .map((task) => _key(task.pluginId, task.taskId))
        .toList();
    if (removed.isEmpty) return;
    for (final key in removed) {
      _tasks.remove(key);
      _bumpGeneration(key);
    }
    await _save();
  });

  /// 仅清空进程内缓存，下次访问重新从磁盘读取；不删除任务文件。
  void clearMemory() {
    _tasks.clear();
    _loaded = false;
  }
}
