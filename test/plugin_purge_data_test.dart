import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/app_plugins.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_marketplace.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_store_service.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_data_paths.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_storage.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_package.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_signing.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_source.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

const _fixtureDir = 'prototypes/p1_runtime/fixtures/demo_school';

Map<String, Object?> _fixture(String name) =>
    (jsonDecode(File('$_fixtureDir/$name').readAsStringSync()) as Map)
        .cast<String, Object?>();

Matcher _fails(String code) =>
    throwsA(isA<MarketException>().having((error) => error.code, 'code', code));

Future<PluginPackage> _package({
  String version = '0.1.0',
  String id = 'org.demo.timetable',
}) async {
  final manifest = {
    ..._fixture('manifest.json'),
    'id': id,
    'version': version,
    'hostRange': '>=1.0.0 <2.0.0',
    'dependencies': const [],
  };
  return PluginPackage.fromSources(
    manifest: manifest,
    flows: _fixture('flows.json'),
    views: _fixture('views.json'),
  );
}

Future<ResolvedPluginCandidate> _candidate(
  PluginPackage package,
  PublisherKeyPair key,
) async {
  final source = parsePluginSourceUrl(
    'https://github.com/demo/plugins/tree/${package.version}/plugins/demo',
  );
  final base =
      'https://raw.githubusercontent.com/demo/plugins/${package.version}/plugins/demo/';
  return ResolvedPluginCandidate(
    source: source,
    descriptorUri: Uri.parse('${base}gridnova-release.json'),
    artifactUri: Uri.parse('${base}dist/demo.gnplugin'),
    package: package,
    signature: await key.sign(package),
    publisher: PublisherDescriptor.fromKey(key.publicKey),
  );
}

Future<void> _writeState(
  Directory stateRoot,
  String pluginId,
  String key,
  Object value,
) => FilePluginStorage(stateRoot).write(pluginId, key, value);

Future<Directory> _dir(String path) async =>
    Directory(path)..createSync(recursive: true);

void main() {
  late Directory temp;
  late PublisherKeyPair key;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('gridnova_purge_');
    key = await PublisherKeyPair.generate();
  });
  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('purgeData 清理被选插件的市场数据与显式 plugin_state，保留其他插件', () async {
    final marketRoot = await _dir('${temp.path}/market_root');
    final stateRoot = Directory('${temp.path}/plugin_state');
    final market = PluginMarketplace(
      rootDirectory: marketRoot,
      pluginStateDirectory: stateRoot,
      trustedPublishers: {key.keyId},
    );
    const selected = 'org.demo.timetable';
    const other = 'org.demo.notes';
    await market.install(
      await _candidate(await _package(id: selected), key),
      userApproved: true,
    );
    await market.install(
      await _candidate(await _package(id: other), key),
      userApproved: true,
    );
    await _writeState(stateRoot, selected, 'remember', {'keep': true});
    await _writeState(stateRoot, other, 'remember', {'other': true});
    final selectedMarketData = market.pluginDataDirectory(selected)
      ..createSync(recursive: true);
    File('${selectedMarketData.path}/legacy.json').writeAsStringSync('{}');
    final otherMarketData = market.pluginDataDirectory(other)
      ..createSync(recursive: true);
    File('${otherMarketData.path}/legacy.json').writeAsStringSync('{}');

    await market.uninstall(selected);
    expect(selectedMarketData.existsSync(), isTrue);
    expect(
      Directory('${stateRoot.path}/$selected').existsSync(),
      isTrue,
      reason: '保留数据卸载不得触碰 plugin_state',
    );
    expect(
      Directory('${marketRoot.path}/packages/$selected').existsSync(),
      isFalse,
    );

    await market.install(
      await _candidate(await _package(id: selected), key),
      userApproved: true,
    );
    await market.uninstall(selected, purgeData: true);
    expect(selectedMarketData.existsSync(), isFalse);
    expect(Directory('${stateRoot.path}/$selected').existsSync(), isFalse);
    expect(otherMarketData.existsSync(), isTrue);
    expect(Directory('${stateRoot.path}/$other').existsSync(), isTrue);
    expect(
      Directory('${marketRoot.path}/packages/$other').existsSync(),
      isTrue,
    );
    expect(await FilePluginStorage(stateRoot).read(other, 'remember'), {
      'other': true,
    });
  });

  test('未显式提供 plugin_state 的自定义根目录不猜测父路径', () async {
    final customRoot = await _dir('${temp.path}/custom_market_root');
    final guessedSibling = await _dir('${temp.path}/plugin_state');
    final guessedParent = await _dir('${temp.path}/outside/plugin_state');
    const pluginId = 'org.demo.timetable';
    final market = PluginMarketplace(
      rootDirectory: customRoot,
      trustedPublishers: {key.keyId},
    );
    await market.install(
      await _candidate(await _package(id: pluginId), key),
      userApproved: true,
    );
    final marketData = market.pluginDataDirectory(pluginId)
      ..createSync(recursive: true);
    File('${marketData.path}/legacy.json').writeAsStringSync('{}');
    await _writeState(guessedSibling, pluginId, 'keep', true);
    await _writeState(guessedParent, pluginId, 'keep', true);

    await market.uninstall(pluginId, purgeData: true);
    expect(marketData.existsSync(), isFalse);
    expect(Directory('${guessedSibling.path}/$pluginId').existsSync(), isTrue);
    expect(Directory('${guessedParent.path}/$pluginId').existsSync(), isTrue);
  });

  test('多根暂存第二根失败时回滚首根数据，登记与数据不丢失', () async {
    final marketRoot = await _dir('${temp.path}/market_root');
    final stateRoot = await _dir('${temp.path}/plugin_state');
    final market = PluginMarketplace(
      rootDirectory: marketRoot,
      pluginStateDirectory: stateRoot,
      trustedPublishers: {key.keyId},
    );
    const pluginId = 'org.demo.timetable';
    await market.install(
      await _candidate(await _package(id: pluginId), key),
      userApproved: true,
    );
    final marketData = market.pluginDataDirectory(pluginId)
      ..createSync(recursive: true);
    final marketFile = File('${marketData.path}/keep.json')
      ..writeAsStringSync('{"keep":true}');
    await _writeState(stateRoot, pluginId, 'remember', {'state': true});
    final stateDir = Directory('${stateRoot.path}/$pluginId');
    final packageDir = Directory('${marketRoot.path}/packages/$pluginId');
    final blocker = File('${stateRoot.path}/.plugin_purge')
      ..writeAsStringSync('blocked');

    await expectLater(
      market.uninstall(pluginId, purgeData: true),
      _fails('PLUGIN_DATA_PATH_UNSAFE'),
    );
    expect(await market.get(pluginId), isNotNull, reason: '提交前失败不得移除登记');
    expect(packageDir.existsSync(), isTrue);
    expect(marketData.existsSync(), isTrue);
    expect(marketFile.readAsStringSync(), '{"keep":true}');
    expect(stateDir.existsSync(), isTrue);
    expect(await FilePluginStorage(stateRoot).read(pluginId, 'remember'), {
      'state': true,
    });
    expect(
      Directory('${marketRoot.path}/data/.plugin_purge/$pluginId').existsSync(),
      isFalse,
    );
    expect(blocker.existsSync(), isTrue);
  });

  test('提交点 registry 写入失败时回滚所有暂存根数据', () async {
    final marketRoot = await _dir('${temp.path}/market_root');
    final stateRoot = await _dir('${temp.path}/plugin_state');
    final market = PluginMarketplace(
      rootDirectory: marketRoot,
      pluginStateDirectory: stateRoot,
      trustedPublishers: {key.keyId},
    );
    const pluginId = 'org.demo.notes';
    await market.install(
      await _candidate(await _package(id: pluginId), key),
      userApproved: true,
    );
    final marketData = market.pluginDataDirectory(pluginId)
      ..createSync(recursive: true);
    final marketFile = File('${marketData.path}/keep.json')
      ..writeAsStringSync('{"market":true}');
    await _writeState(stateRoot, pluginId, 'remember', {'state': true});
    final stateDir = Directory('${stateRoot.path}/$pluginId');
    final packageDir = Directory('${marketRoot.path}/packages/$pluginId');
    final blocker = Directory('${marketRoot.path}/registry.json.tmp')
      ..createSync(recursive: true);

    await expectLater(
      market.uninstall(pluginId, purgeData: true),
      throwsA(isA<FileSystemException>()),
    );
    expect(await market.get(pluginId), isNotNull);
    expect(packageDir.existsSync(), isTrue);
    expect(marketData.existsSync(), isTrue);
    expect(marketFile.readAsStringSync(), '{"market":true}');
    expect(stateDir.existsSync(), isTrue);
    expect(await FilePluginStorage(stateRoot).read(pluginId, 'remember'), {
      'state': true,
    });
    expect(
      Directory('${marketRoot.path}/data/.plugin_purge').existsSync(),
      isFalse,
    );
    expect(Directory('${stateRoot.path}/.plugin_purge').existsSync(), isFalse);
    await blocker.delete(recursive: true);
  });

  test('提交后暂存清理失败：卸载已提交、暂存保留可查询并可重试', () async {
    final marketRoot = await _dir('${temp.path}/market_root');
    final stateRoot = await _dir('${temp.path}/plugin_state');
    var failedStagedPath = '';
    final market = PluginMarketplace(
      rootDirectory: marketRoot,
      pluginStateDirectory: stateRoot,
      trustedPublishers: {key.keyId},
      beforePurgeCleanup: (stagedPath) async {
        if (stagedPath.contains('plugin_state')) {
          failedStagedPath = stagedPath;
          throw StateError('synthetic post-commit cleanup failure');
        }
      },
    );
    const pluginId = 'org.demo.timetable';
    await market.install(
      await _candidate(await _package(id: pluginId), key),
      userApproved: true,
    );
    final marketData = market.pluginDataDirectory(pluginId)
      ..createSync(recursive: true);
    File('${marketData.path}/keep.json').writeAsStringSync('{"market":true}');
    await _writeState(stateRoot, pluginId, 'remember', {'state': true});

    await expectLater(
      market.uninstall(pluginId, purgeData: true),
      _fails('PLUGIN_DATA_PURGE_INCOMPLETE'),
    );
    expect(await market.get(pluginId), isNull, reason: '提交点已过，插件已卸载');
    expect(marketData.existsSync(), isFalse);
    expect(Directory('${stateRoot.path}/$pluginId').existsSync(), isFalse);
    expect(failedStagedPath, isNotEmpty);
    expect(
      Directory(failedStagedPath).existsSync(),
      isTrue,
      reason: '清理失败的暂存数据必须保留，不能伪称已清',
    );
    expect(
      Directory('${marketRoot.path}/packages/$pluginId').existsSync(),
      isFalse,
    );
    final pending = await market.pendingPurgePaths();
    expect(pending, hasLength(1));
    expect(pending.single, contains('.plugin_purge'));
    expect(pending.single, contains(pluginId));

    expect(await market.retryPendingPurge(pluginId: pluginId), 1);
    expect(Directory(failedStagedPath).existsSync(), isFalse);
    expect(await market.pendingPurgePaths(), isEmpty);
    expect(await market.retryPendingPurge(pluginId: pluginId), 0);
    final reopened = PluginMarketplace(
      rootDirectory: marketRoot,
      trustedPublishers: {key.keyId},
    );
    expect(await reopened.get(pluginId), isNull);
  });

  test('进程中断留下的未提交暂存：已安装插件单项与批量重试均跳过保留', () async {
    final marketRoot = await _dir('${temp.path}/market_root');
    final stateRoot = await _dir('${temp.path}/plugin_state');
    final market = PluginMarketplace(
      rootDirectory: marketRoot,
      pluginStateDirectory: stateRoot,
      trustedPublishers: {key.keyId},
    );
    const installedId = 'org.demo.timetable';
    await market.install(
      await _candidate(await _package(id: installedId), key),
      userApproved: true,
    );
    final marketData = market.pluginDataDirectory(installedId)
      ..createSync(recursive: true);
    File('${marketData.path}/keep.json').writeAsStringSync('{"keep":true}');
    await _writeState(stateRoot, installedId, 'remember', {'state': true});
    final marketStage = await PluginDataPaths.stagePluginDirectoryForPurge(
      rootDirectory: Directory('${marketRoot.path}/data'),
      pluginId: installedId,
    );
    final stateStage = await PluginDataPaths.stagePluginDirectoryForPurge(
      rootDirectory: stateRoot,
      pluginId: installedId,
    );
    expect(marketStage.stagedPath, isNotNull);
    expect(stateStage.stagedPath, isNotNull);
    final stagedMarketFile = File('${marketStage.stagedPath}/keep.json');
    final stagedStateFile = File(
      '${stateStage.stagedPath}${Platform.pathSeparator}state.json',
    );
    expect(stagedMarketFile.existsSync(), isTrue);
    expect(stagedStateFile.existsSync(), isTrue);
    expect(marketData.existsSync(), isFalse);
    expect(Directory('${stateRoot.path}/$installedId').existsSync(), isFalse);

    final abandoned = Directory(
      '${stateRoot.path}/.plugin_purge/org.demo.notes/staged-leftover',
    )..createSync(recursive: true);
    File('${abandoned.path}/leftover.txt').writeAsStringSync('drop');

    final reopened = PluginMarketplace(
      rootDirectory: marketRoot,
      pluginStateDirectory: stateRoot,
      trustedPublishers: {key.keyId},
    );
    expect(await reopened.get(installedId), isNotNull);
    expect(await reopened.retryPendingPurge(pluginId: installedId), 0);
    expect(stagedMarketFile.existsSync(), isTrue);
    expect(stagedStateFile.existsSync(), isTrue);
    expect(await reopened.retryPendingPurge(), 1);
    expect(abandoned.existsSync(), isFalse);
    expect(stagedMarketFile.existsSync(), isTrue);
    expect(stagedStateFile.existsSync(), isTrue);
    final pending = await reopened.pendingPurgePaths();
    expect(pending, hasLength(2));
    expect(pending.every((path) => path.contains(installedId)), isTrue);
    expect(
      await FilePluginStorage(stateRoot).read(installedId, 'remember'),
      isNull,
      reason: '数据仍在隔离区，不应伪称已恢复到原路径',
    );
  });

  test('plugin_state 路径为符号链接、文件或越界 id 时拒绝清理且不谎报成功', () async {
    final marketRoot = await _dir('${temp.path}/market_root');
    final stateRoot = await _dir('${temp.path}/plugin_state');
    final outside = await _dir('${temp.path}/outside');
    final keep = File('${outside.path}/keep.txt')..writeAsStringSync('keep');
    final market = PluginMarketplace(
      rootDirectory: marketRoot,
      pluginStateDirectory: stateRoot,
      trustedPublishers: {key.keyId},
    );
    const linkPlugin = 'org.demo.timetable';
    await market.install(
      await _candidate(await _package(id: linkPlugin), key),
      userApproved: true,
    );
    final linkPath = '${stateRoot.path}/$linkPlugin';
    try {
      await Link(linkPath).create(outside.path);
    } on FileSystemException {
      await File(linkPath).writeAsString('not-a-directory');
    }
    await expectLater(
      market.uninstall(linkPlugin, purgeData: true),
      _fails('PLUGIN_DATA_PATH_UNSAFE'),
    );
    expect(keep.existsSync(), isTrue);
    expect(await market.get(linkPlugin), isNotNull, reason: '预检失败不得移除登记');
    expect(
      Directory('${marketRoot.path}/packages/$linkPlugin').existsSync(),
      isTrue,
    );

    const filePlugin = 'org.demo.notes';
    await market.install(
      await _candidate(await _package(id: filePlugin), key),
      userApproved: true,
    );
    File('${stateRoot.path}/$filePlugin').writeAsStringSync('not-a-directory');
    await expectLater(
      market.uninstall(filePlugin, purgeData: true),
      _fails('PLUGIN_DATA_PATH_UNSAFE'),
    );
    expect(await market.get(filePlugin), isNotNull);

    expect(
      () => PluginDataPaths.validatePluginId('../outside'),
      throwsA(
        isA<PluginDataPathException>().having(
          (error) => error.code,
          'code',
          'PLUGIN_ID_INVALID',
        ),
      ),
    );
    expect(keep.existsSync(), isTrue);
  });

  test(
    'PluginStoreService 显式 pluginStateDirectory 透传并清理实际 FilePluginStorage 目录',
    () async {
      final host = await Directory.systemTemp.createTemp('gridnova_purge_svc_');
      addTearDown(() async {
        if (await host.exists()) await host.delete(recursive: true);
      });
      final service = PluginStoreService(
        rootDirectory: Directory('${host.path}/plugin_store'),
        pluginStateDirectory: PluginDataPaths.pluginStateDirectory(host),
      );
      addTearDown(service.close);
      const pluginId = 'org.demo.timetable';
      final candidate = await _candidate(await _package(id: pluginId), key);
      await service.installOrUpdate(candidate, userApproved: true);
      final stateRoot = PluginDataPaths.pluginStateDirectory(host);
      await _writeState(stateRoot, pluginId, 'remember', {'svc': true});
      final stateDir = Directory('${stateRoot.path}/$pluginId');
      final legacyData = Directory(
        '${host.path}/plugin_store/marketplace/data/$pluginId',
      )..createSync(recursive: true);
      File('${legacyData.path}/settings.json').writeAsStringSync('{}');

      await service.uninstall(pluginId);
      expect(stateDir.existsSync(), isTrue);
      expect(legacyData.existsSync(), isTrue);
      await service.installOrUpdate(candidate, userApproved: true);
      await service.uninstall(pluginId, purgeData: true);
      expect(stateDir.existsSync(), isFalse);
      expect(legacyData.existsSync(), isFalse);
      expect(await service.pendingPurgePaths(), isEmpty);
      expect(await service.retryPendingPurge(), 0);
      expect(
        Directory(
          '${host.path}/plugin_store/marketplace/packages/$pluginId',
        ).existsSync(),
        isFalse,
      );
    },
  );

  test('AppState 生产构造传入 dataDir/plugin_state 与 plugin_store 根目录', () async {
    await appPlugins.detachStore();
    final dir = await Directory.systemTemp.createTemp('gridnova_purge_state_');
    final state = AppState(
      vault: Vault(
        directory: dir,
        keyStore: InMemoryKeyStore(),
        crypto: CryptoService(),
      ),
    );
    addTearDown(() async {
      state.dispose();
      await appPlugins.detachStore();
      try {
        if (await dir.exists()) await dir.delete(recursive: true);
      } on FileSystemException {
        // 并行测试下临时目录可能被并发删除；清理失败不影响断言结果。
      }
    });
    await state.init();
    final store = state.pluginStore!;
    expect(
      store.rootDirectory.path,
      '${dir.path}${Platform.pathSeparator}plugin_store',
    );
    expect(
      store.pluginStateDirectory?.path,
      '${dir.path}${Platform.pathSeparator}plugin_state',
    );
    final storage = FilePluginStorage(store.pluginStateDirectory!);
    const pluginId = 'org.demo.timetable';
    await storage.write(pluginId, 'key', 'value');
    expect(
      File(
        '${dir.path}${Platform.pathSeparator}plugin_state${Platform.pathSeparator}$pluginId${Platform.pathSeparator}state.json',
      ).existsSync(),
      isTrue,
    );
  });
}
