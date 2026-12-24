/// 插件宿主数据目录的通用路径约定与安全清理工具。
library;

import 'dart:io';

class PluginDataPathException implements Exception {
  const PluginDataPathException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'PluginDataPathException($code): $message';
}

class PluginPurgeStage {
  PluginPurgeStage._({
    required String originalPath,
    required this.stagedPath,
    required String quarantineRootPath,
    required String quarantinePluginPath,
  }) : _originalPath = originalPath,
       _quarantineRootPath = quarantineRootPath,
       _quarantinePluginPath = quarantinePluginPath;

  final String _originalPath;
  final String? stagedPath;
  final String _quarantineRootPath;
  final String _quarantinePluginPath;

  /// 提交前失败时把暂存目录原子改回原路径；失败时数据仍保留在暂存路径。
  Future<void> rollback() async {
    final staged = stagedPath;
    if (staged == null) return;
    if (await PluginDataPaths._typeNoFollow(_originalPath) !=
        FileSystemEntityType.notFound) {
      throw PluginDataPathException(
        'PLUGIN_DATA_PURGE_ROLLBACK_FAILED',
        '暂存数据无法恢复原路径，数据保留在 $staged',
      );
    }
    try {
      await Directory(staged).rename(_originalPath);
    } catch (_) {
      throw PluginDataPathException(
        'PLUGIN_DATA_PURGE_ROLLBACK_FAILED',
        '暂存数据无法恢复原路径，数据保留在 $staged',
      );
    }
    await PluginDataPaths._tryRemoveEmptyDirectory(_quarantinePluginPath);
    await PluginDataPaths._tryRemoveEmptyDirectory(_quarantineRootPath);
  }

  /// 提交后清理暂存目录；失败时保留剩余暂存数据以便重试。
  Future<void> deleteStaged() async {
    final staged = stagedPath;
    if (staged == null) return;
    try {
      await PluginDataPaths._deleteTree(staged);
    } on PluginDataPathException {
      rethrow;
    } catch (_) {
      throw PluginDataPathException(
        'PLUGIN_DATA_PURGE_FAILED',
        '暂存数据清理失败，数据保留在 $staged',
      );
    }
    await PluginDataPaths._tryRemoveEmptyDirectory(_quarantinePluginPath);
    await PluginDataPaths._tryRemoveEmptyDirectory(_quarantineRootPath);
  }
}

/// 宿主构造插件数据路径与清理插件数据目录时共用。
///
/// 所有删除操作只接受显式传入的根目录，不会从其它目录推断父路径；
/// 目标目录本身为符号链接、路径越界或不是目录时一律拒绝。
class PluginDataPaths {
  PluginDataPaths._();

  static const String pluginStateDirectoryName = 'plugin_state';
  static const String quarantineDirectoryName = '.plugin_purge';

  static final RegExp _pluginIdPattern = RegExp(
    r'^[a-z][a-z0-9-]*(\.[a-z0-9][a-z0-9-]*){2,}$',
  );

  /// 宿主实际写入插件状态的根目录（`FilePluginStorage` 使用同一约定）。
  static Directory pluginStateDirectory(Directory dataRoot) => Directory(
    _join(
      _trimTrailingSeparators(dataRoot.absolute.path),
      pluginStateDirectoryName,
    ),
  );

  static void validatePluginId(String pluginId) {
    if (!_pluginIdPattern.hasMatch(pluginId)) {
      throw const PluginDataPathException('PLUGIN_ID_INVALID', '插件 id 无效');
    }
  }

  /// 预检 `<rootDirectory>/<pluginId>` 是否存在且为可安全删除的普通目录。
  ///
  /// 返回 true 表示目录存在且安全，false 表示目标不存在（无需清理）；
  /// 根目录无效、目标为符号链接、非目录或解析后越出根目录时抛异常。
  static Future<bool> validatePluginDirectory({
    required Directory rootDirectory,
    required String pluginId,
  }) async {
    final target = await _resolveSafeTarget(
      rootDirectory: rootDirectory,
      pluginId: pluginId,
    );
    return target != null;
  }

  /// 将 `<rootDirectory>/<pluginId>` 原子重命名到同根隔离目录。
  ///
  /// 隔离目录位于 `<rootDirectory>/.plugin_purge/<pluginId>/staged-*`，
  /// 与原目录处于同一文件系统根目录，保证重命名可回滚；目标不存在时返回无数据阶段。
  static Future<PluginPurgeStage> stagePluginDirectoryForPurge({
    required Directory rootDirectory,
    required String pluginId,
  }) async {
    validatePluginId(pluginId);
    final fallbackOriginal = _join(
      _trimTrailingSeparators(rootDirectory.absolute.path),
      pluginId,
    );
    final root = await _resolveRoot(rootDirectory);
    if (root == null) {
      return PluginPurgeStage._(
        originalPath: fallbackOriginal,
        stagedPath: null,
        quarantineRootPath: '',
        quarantinePluginPath: '',
      );
    }
    final targetPath = _join(root.path, pluginId);
    final childType = await _typeNoFollow(targetPath);
    if (childType == FileSystemEntityType.notFound) {
      return PluginPurgeStage._(
        originalPath: targetPath,
        stagedPath: null,
        quarantineRootPath: '',
        quarantinePluginPath: '',
      );
    }
    if (childType == FileSystemEntityType.link) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '插件数据目录是符号链接，拒绝清理',
      );
    }
    if (childType != FileSystemEntityType.directory) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '插件数据路径不是目录，拒绝清理',
      );
    }
    final String childReal;
    try {
      childReal = _trimTrailingSeparators(
        await Directory(targetPath).resolveSymbolicLinks(),
      );
    } catch (_) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '插件数据目录无法解析',
      );
    }
    if (!_samePath(childReal, _join(root.real, pluginId))) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '插件数据路径越界，拒绝清理',
      );
    }

    final quarantineRootPath = _join(root.path, quarantineDirectoryName);
    final quarantineRootReal = _join(root.real, quarantineDirectoryName);
    final quarantinePluginPath = _join(quarantineRootPath, pluginId);
    final quarantinePluginReal = _join(quarantineRootReal, pluginId);
    try {
      await _ensureSafeDirectory(
        path: quarantineRootPath,
        expectedReal: quarantineRootReal,
      );
      await _ensureSafeDirectory(
        path: quarantinePluginPath,
        expectedReal: quarantinePluginReal,
      );
    } on PluginDataPathException {
      await _tryRemoveEmptyDirectory(quarantinePluginPath);
      await _tryRemoveEmptyDirectory(quarantineRootPath);
      rethrow;
    }

    final baseName = 'staged-${DateTime.now().microsecondsSinceEpoch}';
    var stagedName = baseName;
    var attempt = 1;
    while (await _typeNoFollow(_join(quarantinePluginPath, stagedName)) !=
        FileSystemEntityType.notFound) {
      stagedName = '$baseName-${attempt++}';
    }
    final stagedPath = _join(quarantinePluginPath, stagedName);
    try {
      await Directory(targetPath).rename(stagedPath);
    } catch (_) {
      await _tryRemoveEmptyDirectory(quarantinePluginPath);
      await _tryRemoveEmptyDirectory(quarantineRootPath);
      throw const PluginDataPathException(
        'PLUGIN_DATA_PURGE_FAILED',
        '插件数据目录暂存失败，原数据未移动',
      );
    }

    final stage = PluginPurgeStage._(
      originalPath: targetPath,
      stagedPath: stagedPath,
      quarantineRootPath: quarantineRootPath,
      quarantinePluginPath: quarantinePluginPath,
    );
    try {
      final stagedReal = _trimTrailingSeparators(
        await Directory(stagedPath).resolveSymbolicLinks(),
      );
      if (!_samePath(stagedReal, _join(quarantinePluginReal, stagedName))) {
        throw const PluginDataPathException(
          'PLUGIN_DATA_PATH_UNSAFE',
          '插件数据暂存路径越界，拒绝继续',
        );
      }
    } catch (error) {
      try {
        await stage.rollback();
      } on PluginDataPathException {
        rethrow;
      }
      if (error is PluginDataPathException) rethrow;
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '插件数据暂存路径无法验证，拒绝继续',
      );
    }
    return stage;
  }

  /// 列出根目录下仍有待清理暂存数据的插件 id。
  static Future<List<String>> pendingPluginIds({
    required Directory rootDirectory,
  }) async {
    final root = await _resolveRoot(rootDirectory);
    if (root == null) return const [];
    final quarantineRootPath = _join(root.path, quarantineDirectoryName);
    final type = await _typeNoFollow(quarantineRootPath);
    if (type == FileSystemEntityType.notFound) return const [];
    if (type == FileSystemEntityType.link) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '插件数据隔离目录是符号链接，拒绝检查',
      );
    }
    if (type != FileSystemEntityType.directory) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '插件数据隔离路径不是目录',
      );
    }
    final String quarantineReal;
    try {
      quarantineReal = _trimTrailingSeparators(
        await Directory(quarantineRootPath).resolveSymbolicLinks(),
      );
    } catch (_) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '插件数据隔离目录无法解析',
      );
    }
    if (!_samePath(quarantineReal, _join(root.real, quarantineDirectoryName))) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '插件数据隔离目录越界，拒绝检查',
      );
    }
    final ids = <String>[];
    await for (final entity in Directory(
      quarantineRootPath,
    ).list(followLinks: false)) {
      final name = _basename(entity.path);
      if (!_pluginIdPattern.hasMatch(name)) continue;
      if (await _typeNoFollow(entity.path) != FileSystemEntityType.directory) {
        continue;
      }
      ids.add(name);
    }
    ids.sort();
    return List.unmodifiable(ids);
  }

  /// 重试清理某插件在指定根目录下的全部暂存数据。
  ///
  /// 仅用于已提交卸载残留；调用方需过滤仍处于已安装状态的未提交暂存。
  static Future<bool> retryPendingPluginPurge({
    required Directory rootDirectory,
    required String pluginId,
  }) async {
    validatePluginId(pluginId);
    final root = await _resolveRoot(rootDirectory);
    if (root == null) return false;
    final quarantineRootPath = _join(root.path, quarantineDirectoryName);
    final type = await _typeNoFollow(quarantineRootPath);
    if (type == FileSystemEntityType.notFound) return false;
    if (type == FileSystemEntityType.link) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '插件数据隔离目录是符号链接，拒绝清理',
      );
    }
    if (type != FileSystemEntityType.directory) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '插件数据隔离路径不是目录',
      );
    }
    final String quarantineReal;
    try {
      quarantineReal = _trimTrailingSeparators(
        await Directory(quarantineRootPath).resolveSymbolicLinks(),
      );
    } catch (_) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '插件数据隔离目录无法解析',
      );
    }
    if (!_samePath(quarantineReal, _join(root.real, quarantineDirectoryName))) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '插件数据隔离目录越界，拒绝清理',
      );
    }
    final pendingPath = _join(quarantineRootPath, pluginId);
    final pendingType = await _typeNoFollow(pendingPath);
    if (pendingType == FileSystemEntityType.notFound) return false;
    if (pendingType == FileSystemEntityType.link) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '待清理的暂存目录是符号链接，拒绝清理',
      );
    }
    if (pendingType != FileSystemEntityType.directory) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '待清理的暂存路径不是目录',
      );
    }
    final String pendingReal;
    try {
      pendingReal = _trimTrailingSeparators(
        await Directory(pendingPath).resolveSymbolicLinks(),
      );
    } catch (_) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '待清理的暂存目录无法解析',
      );
    }
    if (!_samePath(pendingReal, _join(quarantineReal, pluginId))) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '待清理的暂存目录越界，拒绝清理',
      );
    }
    try {
      await _deleteTree(pendingPath);
    } on PluginDataPathException {
      rethrow;
    } catch (_) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PURGE_FAILED',
        '待重试的插件暂存数据清理失败',
      );
    }
    await _tryRemoveEmptyDirectory(quarantineRootPath);
    return true;
  }

  static Future<String?> _resolveSafeTarget({
    required Directory rootDirectory,
    required String pluginId,
  }) async {
    validatePluginId(pluginId);
    final root = await _resolveRoot(rootDirectory);
    if (root == null) return null;
    final candidatePath = _join(root.path, pluginId);
    final childType = await _typeNoFollow(candidatePath);
    if (childType == FileSystemEntityType.notFound) return null;
    if (childType == FileSystemEntityType.link) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '插件数据目录是符号链接，拒绝清理',
      );
    }
    if (childType != FileSystemEntityType.directory) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '插件数据路径不是目录，拒绝清理',
      );
    }

    final String childReal;
    try {
      childReal = _trimTrailingSeparators(
        await Directory(candidatePath).resolveSymbolicLinks(),
      );
    } catch (_) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '插件数据目录无法解析',
      );
    }
    if (!_samePath(childReal, _join(root.real, pluginId))) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '插件数据路径越界，拒绝清理',
      );
    }
    return candidatePath;
  }

  static Future<_SafeRoot?> _resolveRoot(Directory rootDirectory) async {
    final rootPath = _trimTrailingSeparators(rootDirectory.absolute.path);
    final rootType = await _typeNoFollow(rootPath);
    if (rootType == FileSystemEntityType.notFound) return null;
    if (rootType != FileSystemEntityType.directory &&
        rootType != FileSystemEntityType.link) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '插件数据根目录不是目录',
      );
    }
    final String rootReal;
    try {
      rootReal = _trimTrailingSeparators(
        await Directory(rootPath).resolveSymbolicLinks(),
      );
    } catch (_) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '插件数据根目录无法解析',
      );
    }
    if (await _typeNoFollow(rootReal) != FileSystemEntityType.directory) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '插件数据根目录不是目录',
      );
    }
    return _SafeRoot(rootPath, rootReal);
  }

  static Future<void> _ensureSafeDirectory({
    required String path,
    required String expectedReal,
  }) async {
    var type = await _typeNoFollow(path);
    if (type == FileSystemEntityType.notFound) {
      try {
        await Directory(path).create();
      } catch (_) {
        throw const PluginDataPathException(
          'PLUGIN_DATA_PURGE_FAILED',
          '插件数据隔离目录创建失败',
        );
      }
      type = await _typeNoFollow(path);
    }
    if (type == FileSystemEntityType.link) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '插件数据隔离目录是符号链接，拒绝清理',
      );
    }
    if (type != FileSystemEntityType.directory) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '插件数据隔离路径不是目录',
      );
    }
    final String real;
    try {
      real = _trimTrailingSeparators(
        await Directory(path).resolveSymbolicLinks(),
      );
    } catch (_) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '插件数据隔离目录无法解析',
      );
    }
    if (!_samePath(real, expectedReal)) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '插件数据隔离目录越界，拒绝清理',
      );
    }
  }

  static Future<void> _deleteTree(String path) async {
    final type = await _typeNoFollow(path);
    if (type == FileSystemEntityType.link) {
      await Link(path).delete();
      return;
    }
    if (type == FileSystemEntityType.directory) {
      await for (final entity in Directory(path).list(followLinks: false)) {
        await _deleteTree(entity.path);
      }
      await Directory(path).delete();
      return;
    }
    if (type == FileSystemEntityType.file) {
      await File(path).delete();
      return;
    }
    if (type == FileSystemEntityType.notFound) return;
    throw const PluginDataPathException(
      'PLUGIN_DATA_PATH_UNSAFE',
      '插件数据目录包含不支持的实体类型',
    );
  }

  static Future<FileSystemEntityType> _typeNoFollow(String path) async {
    try {
      return await FileSystemEntity.type(path, followLinks: false);
    } catch (_) {
      throw const PluginDataPathException(
        'PLUGIN_DATA_PATH_UNSAFE',
        '插件数据路径无法检查',
      );
    }
  }

  static String _join(String root, String child) =>
      '$root${Platform.pathSeparator}$child';

  static String _basename(String path) {
    final normalized = _trimTrailingSeparators(path);
    final index = normalized.lastIndexOf(Platform.pathSeparator);
    return index < 0 ? normalized : normalized.substring(index + 1);
  }

  static Future<void> _tryRemoveEmptyDirectory(String path) async {
    if (path.isEmpty) return;
    try {
      if (await _typeNoFollow(path) == FileSystemEntityType.directory) {
        await Directory(path).delete();
      }
    } catch (_) {
      return;
    }
  }

  static String _trimTrailingSeparators(String path) {
    var result = path;
    while (result.length > 1 &&
        (result.endsWith(Platform.pathSeparator) || result.endsWith('/'))) {
      if (Platform.isWindows && result.length <= 3) break;
      result = result.substring(0, result.length - 1);
    }
    return result;
  }

  static bool _samePath(String a, String b) =>
      Platform.isWindows ? a.toLowerCase() == b.toLowerCase() : a == b;
}

class _SafeRoot {
  const _SafeRoot(this.path, this.real);
  final String path;
  final String real;
}
