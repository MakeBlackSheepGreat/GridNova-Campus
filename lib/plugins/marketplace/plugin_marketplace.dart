/// P5 本地插件市场核心：受信安装、依赖检查、原子登记、更新回滚、启停与数据保留。
///
/// 不发起网络请求，不承担发布者首次信任流程；调用方提供已解析并验签的候选。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../runtime/external_plugin.dart';
import '../runtime/plugin_install_port.dart';
import '../contracts/host_version.dart';
import '../runtime/plugin_data_paths.dart';
import '../runtime/plugin_package_bridge.dart';
import '../contracts/plugin_manifest.dart';
import '../contracts/plugin_primitives.dart';
import '../sdk/plugin_package.dart';
import '../sdk/plugin_signing.dart';
import '../sdk/plugin_source.dart';

part 'plugin_marketplace_models.dart';
part 'plugin_marketplace_storage.dart';

class PluginMarketplace {
  PluginMarketplace({
    required this.rootDirectory,
    required this.trustedPublishers,
    this.pluginStateDirectory,
    this.hostVersion = kHostProtocolVersion,
    this.beforePurgeCleanup,
  });

  static const int maxRegistryFileBytes = 1024 * 1024;
  static const int maxArtifactFileBytes = 9 * 1024 * 1024;
  static const int maxMetadataFileBytes = 128 * 1024;

  final Directory rootDirectory;
  final Set<String> trustedPublishers;
  final Directory? pluginStateDirectory;
  final String hostVersion;

  /// 测试可注入提交后清理失败点；生产为空。
  final Future<void> Function(String stagedPath)? beforePurgeCleanup;
  final Map<String, InstalledPlugin> _plugins = {};
  Future<void> _tail = Future.value();
  bool _loaded = false;

  Directory get _packages =>
      Directory('${rootDirectory.path}${Platform.pathSeparator}packages');
  Directory get _staging =>
      Directory('${rootDirectory.path}${Platform.pathSeparator}.staging');
  Directory get _data =>
      Directory('${rootDirectory.path}${Platform.pathSeparator}data');
  File get _registry =>
      File('${rootDirectory.path}${Platform.pathSeparator}registry.json');

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        await _ensureLoaded();
        completer.complete(await action());
      } catch (error, stack) {
        completer.completeError(error, stack);
      }
    });
    return completer.future;
  }

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    await rootDirectory.create(recursive: true);
    await _packages.create(recursive: true);
    await _data.create(recursive: true);
    if (!await _registry.exists()) {
      await _writeRegistry(const {});
      _loaded = true;
      return;
    }
    final registryText = await _readBoundedText(
      _registry,
      maxRegistryFileBytes,
      'REGISTRY_INVALID',
      '市场登记文件超过读取上限',
    );
    final raw = _decodeObject(registryText, 'REGISTRY_INVALID');
    if (raw['schemaVersion'] != 1 || raw['plugins'] is! Map) {
      throw const MarketException('REGISTRY_INVALID', '市场登记文件版本或结构无效');
    }
    _plugins.clear();
    for (final entry in (raw['plugins'] as Map).entries) {
      final id = entry.key.toString();
      _validateId(id);
      _plugins[id] = InstalledPlugin.fromJson(id, entry.value);
    }
    _loaded = true;
  }

  Future<Map<String, Object?>> _registryJson([
    Map<String, InstalledPlugin>? override,
  ]) async {
    final plugins = override ?? _plugins;
    final entries = plugins.keys.toList()..sort();
    return {
      'schemaVersion': 1,
      'plugins': {for (final id in entries) id: plugins[id]!.toJson()},
    };
  }

  Future<void> _writeRegistry(
    Map<String, InstalledPlugin> plugins, {
    bool writeDisk = true,
  }) async {
    await rootDirectory.create(recursive: true);
    if (!writeDisk) return;
    final temp = File('${_registry.path}.tmp');
    await temp.writeAsString(
      canonicalJson(await _registryJson(plugins)),
      flush: true,
    );
    await temp.rename(_registry.path);
  }

  List<InstalledPlugin> installedPlugins() {
    final list = _plugins.values.toList()
      ..sort((a, b) => a.pluginId.compareTo(b.pluginId));
    return List.unmodifiable(list);
  }

  /// 触发首次加载后返回按插件 id 排序的已安装快照。
  Future<List<InstalledPlugin>> list() => _enqueue(() async {
    final items = _plugins.values.toList()
      ..sort((a, b) => a.pluginId.compareTo(b.pluginId));
    return List.unmodifiable(items);
  });

  Future<InstalledPlugin?> get(String pluginId) =>
      _enqueue(() async => _plugins[pluginId]);

  Future<InstalledPlugin> install(
    ResolvedPluginCandidate candidate, {
    required bool userApproved,
  }) => _enqueue(() async {
    await _verifyCandidate(candidate, userApproved: userApproved);
    final package = candidate.package;
    final id = package.pluginId;
    final version = package.version;
    final existing = _plugins[id];
    if (existing != null && existing.versions.contains(version)) {
      final stored = await _readVerifiedPackage(id, version);
      if (stored.package.digest == package.digest) return existing;
      throw const MarketException('VERSION_CONFLICT', '同一版本已安装不同内容，须更换版本号');
    }
    if (existing != null) {
      throw const MarketException(
        'PLUGIN_ALREADY_INSTALLED',
        '插件已安装其他版本，请使用更新流程',
      );
    }
    await _checkDependencies(package, parsedManifest: candidate.manifest);
    await _checkNoDependencyCycle(package);
    await _commitPackage(candidate);
    final updated = InstalledPlugin(
      pluginId: id,
      activeVersion: version,
      enabled: true,
      versions: List.unmodifiable([version]),
      previousVersion: null,
      source: candidate.source.canonical,
    );
    return _commitRegistry(updated, newlyWrittenVersion: version);
  });

  Future<InstalledPlugin> update(
    ResolvedPluginCandidate candidate, {
    required bool userApproved,
  }) => _enqueue(() async {
    await _verifyCandidate(candidate, userApproved: userApproved);
    final existing = _plugins[candidate.package.pluginId];
    if (existing == null) {
      throw const MarketException('PLUGIN_NOT_INSTALLED', '更新目标尚未安装');
    }
    final oldV = SemVer.tryParse(existing.activeVersion)!;
    final newV = SemVer.tryParse(candidate.package.version)!;
    if (newV <= oldV) {
      throw const MarketException('UPDATE_NOT_NEWER', '更新版本须高于活跃版本');
    }
    if (existing.versions.contains(candidate.package.version)) {
      throw const MarketException('VERSION_CONFLICT', '目标版本已存在');
    }
    await _checkDependencies(candidate.package);
    await _checkNoDependencyCycle(candidate.package);
    await _commitPackage(candidate);
    final updated = InstalledPlugin(
      pluginId: existing.pluginId,
      activeVersion: candidate.package.version,
      enabled: existing.enabled,
      versions: List.unmodifiable([
        ...existing.versions,
        candidate.package.version,
      ]),
      previousVersion: existing.activeVersion,
      source: candidate.source.canonical,
    );
    return _commitRegistry(
      updated,
      newlyWrittenVersion: candidate.package.version,
    );
  });

  Future<InstalledPlugin> rollback(String pluginId) => _enqueue(() async {
    final existing = _plugins[pluginId];
    if (existing == null) {
      throw const MarketException('PLUGIN_NOT_INSTALLED', '回滚目标尚未安装');
    }
    final previous = existing.previousVersion;
    if (previous == null) {
      throw const MarketException('NO_ROLLBACK', '没有可回滚的上一版本');
    }
    await _readVerifiedPackage(pluginId, previous);
    final updated = InstalledPlugin(
      pluginId: pluginId,
      activeVersion: previous,
      enabled: existing.enabled,
      versions: existing.versions,
      previousVersion: existing.activeVersion,
      source: existing.source,
    );
    return _commitRegistry(updated);
  });

  Future<InstalledPlugin> setEnabled(String pluginId, bool enabled) =>
      _enqueue(() async {
        final existing = _plugins[pluginId];
        if (existing == null) {
          throw const MarketException('PLUGIN_NOT_INSTALLED', '启停目标尚未安装');
        }
        if (existing.enabled == enabled) return existing;
        final updated = InstalledPlugin(
          pluginId: existing.pluginId,
          activeVersion: existing.activeVersion,
          enabled: enabled,
          versions: existing.versions,
          previousVersion: existing.previousVersion,
          source: existing.source,
        );
        return _commitRegistry(updated);
      });

  Future<void> uninstall(
    String pluginId, {
    bool purgeData = false,
  }) => _enqueue(() async {
    final existing = _plugins[pluginId];
    if (existing == null) {
      throw const MarketException('PLUGIN_NOT_INSTALLED', '卸载目标尚未安装');
    }
    final dependents = <String>[];
    for (final other in _plugins.values) {
      if (other.pluginId == pluginId || !other.enabled) continue;
      final pkg = await _readVerifiedPackage(
        other.pluginId,
        other.activeVersion,
      );
      if ((pkg.manifest?.dependencies ?? const []).any(
        (dependency) => dependency.id == pluginId,
      )) {
        dependents.add(other.pluginId);
      }
    }
    if (dependents.isNotEmpty) {
      throw MarketException(
        'DEPENDENCY_IN_USE',
        '已启用插件依赖该插件: ${dependents.join(', ')}',
      );
    }
    final purgeRoots = purgeData ? _purgeRoots() : const <Directory>[];
    if (purgeData) {
      for (final root in purgeRoots) {
        await _validatePurgeDirectory(root, pluginId);
      }
    }

    final stages = <PluginPurgeStage>[];
    if (purgeData) {
      try {
        for (final root in purgeRoots) {
          stages.add(
            await PluginDataPaths.stagePluginDirectoryForPurge(
              rootDirectory: root,
              pluginId: pluginId,
            ),
          );
        }
      } catch (error) {
        final rollbackErrors = await _rollbackStages(stages);
        if (rollbackErrors.isNotEmpty) {
          throw MarketException(
            'PLUGIN_DATA_PURGE_ROLLBACK_FAILED',
            '暂存清理失败且部分数据未能恢复原路径，数据保留在隔离目录：${rollbackErrors.join('；')}',
          );
        }
        throw _asMarketPurgeError(error);
      }
    }

    final next = Map<String, InstalledPlugin>.of(_plugins)..remove(pluginId);
    try {
      await _writeRegistry(next);
    } catch (_) {
      final rollbackErrors = await _rollbackStages(stages);
      if (rollbackErrors.isNotEmpty) {
        throw MarketException(
          'PLUGIN_DATA_PURGE_ROLLBACK_FAILED',
          '卸载登记写入失败且部分暂存数据未能恢复原路径，数据保留在隔离目录：${rollbackErrors.join('；')}',
        );
      }
      rethrow;
    }
    _plugins
      ..clear()
      ..addAll(next);

    final packageDir = Directory(
      _packages.path + Platform.pathSeparator + pluginId,
    );
    String? packageFailure;
    try {
      if (await packageDir.exists()) {
        await packageDir.delete(recursive: true);
      }
    } catch (error) {
      packageFailure = error.toString();
    }
    final cleanupFailures = <String>[];
    for (final stage in stages) {
      try {
        final stagedPath = stage.stagedPath;
        if (stagedPath != null && beforePurgeCleanup != null) {
          await beforePurgeCleanup!(stagedPath);
        }
        await stage.deleteStaged();
      } on PluginDataPathException catch (error) {
        cleanupFailures.add(error.message);
      } catch (_) {
        final stagedPath = stage.stagedPath;
        cleanupFailures.add(
          stagedPath == null ? '暂存数据清理失败' : '暂存数据清理失败，数据保留在 $stagedPath',
        );
      }
    }
    if (cleanupFailures.isNotEmpty) {
      throw MarketException(
        'PLUGIN_DATA_PURGE_INCOMPLETE',
        '插件已卸载，但部分暂存数据清理未完成，可调用 retryPendingPurge 重试：${cleanupFailures.join('；')}',
      );
    }
    if (packageFailure != null) {
      throw MarketException(
        'PLUGIN_UNINSTALL_INCOMPLETE',
        '插件已卸载，但包目录清理失败：$packageFailure',
      );
    }
  });

  List<Directory> _purgeRoots() {
    final roots = <Directory>[_data];
    final stateRoot = pluginStateDirectory;
    if (stateRoot != null) {
      final statePath = stateRoot.absolute.path;
      if (!roots.any((root) => root.absolute.path == statePath)) {
        roots.add(stateRoot);
      }
    }
    return roots;
  }

  Future<List<String>> _rollbackStages(List<PluginPurgeStage> stages) async {
    final errors = <String>[];
    for (final stage in stages.reversed) {
      try {
        await stage.rollback();
      } on PluginDataPathException catch (error) {
        errors.add(error.message);
      } catch (_) {
        errors.add('暂存数据回滚失败：${stage.stagedPath}');
      }
    }
    return errors;
  }

  MarketException _asMarketPurgeError(Object error) {
    if (error is MarketException) return error;
    if (error is PluginDataPathException) {
      return MarketException(error.code, error.message);
    }
    return const MarketException('PLUGIN_DATA_PURGE_FAILED', '插件数据目录暂存或清理失败');
  }

  Future<void> _validatePurgeDirectory(Directory root, String pluginId) async {
    try {
      await PluginDataPaths.validatePluginDirectory(
        rootDirectory: root,
        pluginId: pluginId,
      );
    } on PluginDataPathException catch (error) {
      throw MarketException(error.code, error.message);
    }
  }

  /// 列出当前配置根目录下尚未清理完成的隔离暂存目录。
  Future<List<String>> pendingPurgePaths() => _enqueue(() async {
    final pending = <String>[];
    for (final root in _purgeRoots()) {
      try {
        final ids = await PluginDataPaths.pendingPluginIds(rootDirectory: root);
        final base = root.absolute.path;
        for (final id in ids) {
          pending.add(
            '$base${Platform.pathSeparator}${PluginDataPaths.quarantineDirectoryName}${Platform.pathSeparator}$id',
          );
        }
      } on PluginDataPathException catch (error) {
        throw MarketException(error.code, error.message);
      }
    }
    pending.sort();
    return List.unmodifiable(pending);
  });

  /// 重试清理已提交卸载留下的隔离暂存目录；返回清理的插件目录数量。
  ///
  /// 仍登记在已安装集合中的插件视为未提交暂存（例如进程在提交前中断），
  /// 单项与批量重试都会跳过并保留，不将其当作已提交垃圾删除。
  Future<int> retryPendingPurge({String? pluginId}) async {
    if (pluginId != null) {
      try {
        PluginDataPaths.validatePluginId(pluginId);
      } on PluginDataPathException catch (error) {
        throw MarketException(error.code, error.message);
      }
    }
    return _enqueue(() async {
      var removed = 0;
      for (final root in _purgeRoots()) {
        try {
          if (pluginId != null) {
            if (_plugins.containsKey(pluginId)) continue;
            if (await PluginDataPaths.retryPendingPluginPurge(
              rootDirectory: root,
              pluginId: pluginId,
            )) {
              removed++;
            }
          } else {
            final ids = await PluginDataPaths.pendingPluginIds(
              rootDirectory: root,
            );
            for (final id in ids) {
              if (_plugins.containsKey(id)) continue;
              if (await PluginDataPaths.retryPendingPluginPurge(
                rootDirectory: root,
                pluginId: id,
              )) {
                removed++;
              }
            }
          }
        } on PluginDataPathException catch (error) {
          throw MarketException(error.code, error.message);
        }
      }
      return removed;
    });
  }

  /// 读取已安装插件的已验证清单元数据；插件停用时也可用于管理页展示。
  Future<ExternalPlugin> describeActive(String pluginId) => _enqueue(() async {
    final existing = _plugins[pluginId];
    if (existing == null) {
      throw const MarketException('PLUGIN_NOT_INSTALLED', '插件尚未安装');
    }
    final entry = await _readVerifiedPackage(pluginId, existing.activeVersion);
    try {
      return entry.package
          .toExternalPlugin(hostVersion: hostVersion)
          .withInstallIdentity(
            publisherKeyId: entry.publisher.keyId,
            source: existing.source,
          );
    } on PluginSdkException catch (error) {
      throw MarketException(error.code, '已安装插件与目标宿主不兼容');
    }
  });

  Future<ExternalPlugin> loadActive(String pluginId) => _enqueue(() async {
    final existing = _plugins[pluginId];
    if (existing == null) {
      throw const MarketException('PLUGIN_NOT_INSTALLED', '插件尚未安装');
    }
    if (!existing.enabled) {
      throw const MarketException('PLUGIN_DISABLED', '插件当前处于停用状态');
    }
    final entry = await _readVerifiedPackage(pluginId, existing.activeVersion);
    try {
      return entry.package
          .toExternalPlugin(hostVersion: hostVersion)
          .withInstallIdentity(
            publisherKeyId: entry.publisher.keyId,
            source: existing.source,
          );
    } on PluginSdkException catch (error) {
      throw MarketException(error.code, '已安装插件与目标宿主不兼容');
    }
  });

  /// 插件私有数据命名空间；市场核心只创建/保留目录，卸载默认保留。
  Directory pluginDataDirectory(String pluginId) {
    _validateId(pluginId);
    return Directory(_data.path + Platform.pathSeparator + pluginId);
  }

  Future<InstalledPlugin> _commitRegistry(
    InstalledPlugin updated, {
    String? newlyWrittenVersion,
  }) async {
    final next = Map<String, InstalledPlugin>.of(_plugins)
      ..[updated.pluginId] = updated;
    try {
      await _writeRegistry(next);
    } catch (_) {
      if (newlyWrittenVersion != null) {
        await _removeVersionFiles(updated.pluginId, newlyWrittenVersion);
      }
      throw const MarketException(
        'REGISTRY_WRITE_FAILED',
        '市场登记写入失败，已回退本次新增制品',
      );
    }
    _plugins
      ..clear()
      ..addAll(next);
    return updated;
  }

  Future<void> _removeVersionFiles(String pluginId, String version) async {
    final dir = Directory(_packages.path + Platform.pathSeparator + pluginId);
    for (final suffix in ['', '.sig.json', '.publisher.json']) {
      final file = File(
        '${dir.path}${Platform.pathSeparator}$version.gnplugin$suffix',
      );
      if (await file.exists()) await file.delete();
    }
  }

  Future<void> _commitPackage(ResolvedPluginCandidate candidate) async {
    final id = candidate.package.pluginId;
    final version = candidate.package.version;
    await _staging.create(recursive: true);
    final stage = Directory(
      _staging.path +
          Platform.pathSeparator +
          DateTime.now().microsecondsSinceEpoch.toString(),
    );
    await stage.create(recursive: true);
    try {
      await File(
        '${stage.path}${Platform.pathSeparator}package.gnplugin',
      ).writeAsBytes(candidate.package.bytes, flush: true);
      await File(
        '${stage.path}${Platform.pathSeparator}signature.sig.json',
      ).writeAsString(candidate.signature.toJson(), flush: true);
      await File(
        '${stage.path}${Platform.pathSeparator}publisher.json',
      ).writeAsString(candidate.publisher.publicKey.toJson(), flush: true);
      final target = Directory(_packages.path + Platform.pathSeparator + id);
      await target.create(recursive: true);
      for (final entry in {
        'package.gnplugin': '$version.gnplugin',
        'signature.sig.json': '$version.gnplugin.sig.json',
        'publisher.json': '$version.gnplugin.publisher.json',
      }.entries) {
        final destination = File(
          target.path + Platform.pathSeparator + entry.value,
        );
        if (await destination.exists()) await destination.delete();
        await File(
          stage.path + Platform.pathSeparator + entry.key,
        ).rename(destination.path);
      }
    } finally {
      if (await stage.exists()) await stage.delete(recursive: true);
    }
  }

  Future<void> _verifyCandidate(
    ResolvedPluginCandidate candidate, {
    required bool userApproved,
  }) async {
    if (!userApproved) {
      throw const MarketException('USER_APPROVAL_REQUIRED', '安装插件须经用户显式确认');
    }
    if (!trustedPublishers.contains(candidate.publisher.publicKey.keyId)) {
      throw const MarketException('PUBLISHER_UNTRUSTED', '发布者公钥未纳入宿主信任集合');
    }
    try {
      // 解析期已验过的候选不再重复验签：同一份字节只做一次 Ed25519 验签，
      // 其余校验（信任集、宿主范围、清单形状）每次都照做。
      if (!candidate.verified) {
        await candidate.signature.verify(
          candidate.package,
          candidate.publisher.publicKey,
        );
      }
      candidate.package.toExternalPlugin(hostVersion: hostVersion);
    } on PluginSdkException catch (error) {
      throw MarketException(error.code, '候选插件校验失败: ${error.code}');
    }
  }

  /// 候选携带的已解析清单；旧构造路径（测试/本地包）没有则就地解析一次。
  ExternalPluginManifest _manifestOf(PluginPackage package) =>
      ExternalPluginManifest.parse(jsonDecode(package.files['manifest.json']!));

  Future<void> _checkDependencies(
    PluginPackage package, {
    ExternalPluginManifest? parsedManifest,
  }) async {
    final manifest = parsedManifest ?? _manifestOf(package);
    for (final dependency in manifest.dependencies) {
      if (dependency.id == package.pluginId) {
        throw const MarketException('DEPENDENCY_CYCLE', '插件不得声明依赖自身');
      }
      final info = _plugins[dependency.id];
      if (info == null) {
        throw MarketException('DEPENDENCY_MISSING', '缺少依赖: ${dependency.id}');
      }
      final version = SemVer.tryParse(info.activeVersion);
      if (version == null ||
          !SemVerRange.parse(dependency.range).allows(version)) {
        throw MarketException(
          'DEPENDENCY_INCOMPATIBLE',
          '依赖版本不满足: ${dependency.id}',
        );
      }
    }
  }

  /// 安装/更新候选替换该 id 后，在完整活跃依赖图上做环检测；失败时不提交包或登记。
  Future<void> _checkNoDependencyCycle(PluginPackage rootPackage) async {
    final manifests = <String, ExternalPluginManifest>{};
    for (final entry in _plugins.values) {
      if (entry.pluginId == rootPackage.pluginId) continue;
      final stored = await _readVerifiedPackage(
        entry.pluginId,
        entry.activeVersion,
      );
      final manifest = stored.manifest;
      if (manifest == null) {
        throw const MarketException('MARKET_CORRUPT', '依赖清单缺失');
      }
      manifests[entry.pluginId] = manifest;
    }
    final rootManifest = ExternalPluginManifest.parse(
      jsonDecode(rootPackage.files['manifest.json']!),
    );
    manifests[rootPackage.pluginId] = rootManifest;
    final completed = <String>{};
    var cycleFound = false;
    Future<void> visit(String id, Set<String> path) async {
      if (cycleFound || completed.contains(id)) return;
      if (!path.add(id)) {
        cycleFound = true;
        return;
      }
      for (final dependency
          in manifests[id]?.dependencies ?? const <PluginDependency>[]) {
        if (!manifests.containsKey(dependency.id)) continue;
        await visit(dependency.id, path);
        if (cycleFound) return;
      }
      path.remove(id);
      completed.add(id);
    }

    final ids = manifests.keys.toList()..sort();
    for (final id in ids) {
      await visit(id, <String>{});
      if (cycleFound) break;
    }
    if (cycleFound) {
      throw const MarketException('DEPENDENCY_CYCLE', '安装或更新会引入循环依赖');
    }
  }

  Future<_StoredPackage> _readVerifiedPackage(
    String pluginId,
    String version,
  ) async {
    _validateId(pluginId);
    if (SemVer.tryParse(version) == null) {
      throw const MarketException('MARKET_CORRUPT', '版本号无效');
    }
    final base =
        '${_packages.path}${Platform.pathSeparator}$pluginId${Platform.pathSeparator}$version.gnplugin';
    try {
      const corrupt = '已安装插件文件超过宿主读取上限';
      final package = PluginPackage.fromArtifactJson(
        await _readBoundedText(
          File(base),
          maxArtifactFileBytes,
          'MARKET_CORRUPT',
          corrupt,
        ),
      );
      final signature = PluginSignature.parse(
        await _readBoundedText(
          File('$base.sig.json'),
          maxMetadataFileBytes,
          'MARKET_CORRUPT',
          corrupt,
        ),
      );
      final publisher = await PublisherPublicKey.fromJson(
        await _readBoundedText(
          File('$base.publisher.json'),
          maxMetadataFileBytes,
          'MARKET_CORRUPT',
          corrupt,
        ),
      );
      if (!trustedPublishers.contains(publisher.keyId)) {
        throw const MarketException('PUBLISHER_UNTRUSTED', '已安装包发布者不再受信');
      }
      if (package.pluginId != pluginId || package.version != version) {
        throw const MarketException('MARKET_CORRUPT', '包身份与安装槽不一致');
      }
      await signature.verify(package, publisher);
      final manifest = ExternalPluginManifest.parse(
        jsonDecode(package.files['manifest.json']!),
      );
      return _StoredPackage(package, signature, publisher, manifest: manifest);
    } on MarketException {
      rethrow;
    } catch (_) {
      throw const MarketException('MARKET_CORRUPT', '已安装插件完整性校验失败');
    }
  }
}
