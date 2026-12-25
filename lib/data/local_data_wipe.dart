/// 「销毁本地数据」的统一清理入口。
///
/// 只处理宿主已知的固定文件名与目录名，不扫描、不推断、不删除未知条目，
/// 避免误删用户自行放入目录的内容。
library;

import 'dart:io';

class LocalDataWipeFailure {
  const LocalDataWipeFailure({
    required this.name,
    required this.path,
    required this.message,
  });

  final String name;
  final String path;
  final String message;

  @override
  String toString() => '$name（$message）';
}

class LocalDataWipeResult {
  const LocalDataWipeResult({
    required this.removed,
    required this.failures,
    required this.absent,
  });

  /// 实际删除成功的条目名。
  final List<String> removed;

  /// 删除失败的条目；非空表示本地数据没有完全清干净。
  final List<LocalDataWipeFailure> failures;

  /// 本就不存在的条目名。
  final List<String> absent;

  bool get complete => failures.isEmpty;

  String get failureSummary =>
      failures.map((failure) => failure.toString()).join('、');
}

class LocalDataWipe {
  LocalDataWipe._();

  /// 宿主在数据根目录下创建的目录型存储。
  static const List<String> directoryNames = [
    'plugin_store',
    'plugin_state',
    'plugin_tasks',
    'agent_chats',
  ];

  /// 宿主在数据根目录下创建的单文件存储。
  static const List<String> fileNames = [
    'vault.sbk',
    'vault.sbk.bak',
    'vault.sbk.tmp',
    'plugin_sessions.sbk',
    'plugin_sessions.sbk.bak',
    'plugin_sessions.sbk.tmp',
    'open_count',
    'open_count.tmp',
    'device_key.b64',
  ];

  /// Agent 供应商密钥文件：`agent_api_key.<provider>.txt`。
  static final RegExp agentKeyFilePattern = RegExp(
    r'^agent_api_key\.[a-z0-9_-]+\.txt$',
  );

  /// 清理 [root] 下所有宿主已知的本地数据。
  ///
  /// 逐项删除并返回结果，单项失败不中断其余条目。调用方必须把
  /// [LocalDataWipeResult.complete] 为 false 的情况告知用户。
  static Future<LocalDataWipeResult> wipe(Directory root) async {
    final removed = <String>[];
    final failures = <LocalDataWipeFailure>[];
    final absent = <String>[];

    final rootPath = _trimTrailingSeparators(root.absolute.path);
    final rootType = await _typeNoFollow(rootPath);
    if (rootType == FileSystemEntityType.notFound) {
      return LocalDataWipeResult(
        removed: const [],
        failures: const [],
        absent: [...fileNames, ...directoryNames],
      );
    }
    if (rootType != FileSystemEntityType.directory) {
      return LocalDataWipeResult(
        removed: const [],
        failures: [
          LocalDataWipeFailure(
            name: '数据根目录',
            path: rootPath,
            message: '不是可清理的普通目录',
          ),
        ],
        absent: const [],
      );
    }

    final names = <String>{...fileNames, ...directoryNames};
    try {
      await for (final entity in Directory(rootPath).list(followLinks: false)) {
        final base = entity.uri.pathSegments.isEmpty
            ? ''
            : entity.uri.pathSegments.last;
        if (base.isNotEmpty && agentKeyFilePattern.hasMatch(base)) {
          names.add(base);
        }
      }
    } on FileSystemException {
      // 列举失败时仍清理已知固定名称；无法确认的密钥文件会体现为残留。
    }

    for (final name in names) {
      final target = _join(rootPath, name);
      if (!_isWithin(rootPath, target)) {
        failures.add(
          LocalDataWipeFailure(
            name: name,
            path: target,
            message: '路径越出数据根目录，已拒绝清理',
          ),
        );
        continue;
      }
      final type = await _typeNoFollow(target);
      if (type == FileSystemEntityType.notFound) {
        absent.add(name);
        continue;
      }
      try {
        await _deleteEntity(target, type);
        removed.add(name);
      } on FileSystemException catch (error) {
        failures.add(
          LocalDataWipeFailure(
            name: name,
            path: target,
            message: _describe(error),
          ),
        );
      } catch (error) {
        failures.add(
          LocalDataWipeFailure(name: name, path: target, message: '$error'),
        );
      }
    }

    removed.sort();
    absent.sort();
    failures.sort((a, b) => a.name.compareTo(b.name));
    return LocalDataWipeResult(
      removed: List.unmodifiable(removed),
      failures: List.unmodifiable(failures),
      absent: List.unmodifiable(absent),
    );
  }

  static Future<void> _deleteEntity(
    String path,
    FileSystemEntityType type,
  ) async {
    switch (type) {
      case FileSystemEntityType.file:
        await File(path).delete();
      case FileSystemEntityType.directory:
        await Directory(path).delete(recursive: true);
      case FileSystemEntityType.link:
        // 只删除链接本身，绝不跟随到链接目标。
        await Link(path).delete();
      case FileSystemEntityType.notFound:
        return;
      case FileSystemEntityType.pipe:
      case FileSystemEntityType.unixDomainSock:
        await File(path).delete();
    }
  }

  static String _describe(FileSystemException error) {
    final code = error.osError?.errorCode;
    return code == null ? error.message : '${error.message}（$code）';
  }

  static Future<FileSystemEntityType> _typeNoFollow(String path) async {
    try {
      return await FileSystemEntity.type(path, followLinks: false);
    } on FileSystemException {
      return FileSystemEntityType.notFound;
    }
  }

  static String _trimTrailingSeparators(String path) {
    var value = path;
    while (value.length > 1 &&
        (value.endsWith(Platform.pathSeparator) ||
            value.endsWith('/') ||
            value.endsWith(r'\'))) {
      value = value.substring(0, value.length - 1);
    }
    return value;
  }

  static String _join(String root, String name) =>
      '$root${Platform.pathSeparator}$name';

  static bool _isWithin(String root, String target) {
    final normalizedRoot = _trimTrailingSeparators(
      File(root).absolute.path,
    ).toLowerCase();
    final normalizedTarget = File(target).absolute.path.toLowerCase();
    return normalizedTarget.startsWith(
          '$normalizedRoot${Platform.pathSeparator}',
        ) ||
        normalizedTarget == normalizedRoot;
  }
}
