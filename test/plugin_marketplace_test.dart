import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_marketplace.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_package.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_signing.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_source.dart';

const fixtureDir = 'prototypes/p1_runtime/fixtures/demo_school';

Map<String, Object?> _fixture(String name) =>
    (jsonDecode(File('$fixtureDir/$name').readAsStringSync()) as Map)
        .cast<String, Object?>();

Matcher _fails(String code) =>
    throwsA(isA<MarketException>().having((error) => error.code, 'code', code));

Future<PluginPackage> _package({
  String version = '0.1.0',
  String id = 'org.demo.timetable',
  String hostRange = '>=1.0.0 <2.0.0',
  List<Map<String, Object?>> dependencies = const [],
}) async {
  final manifest = {
    ..._fixture('manifest.json'),
    'id': id,
    'version': version,
    'hostRange': hostRange,
    'dependencies': dependencies,
  };
  return PluginPackage.fromSources(
    manifest: manifest,
    flows: _fixture('flows.json'),
    views: _fixture('views.json'),
  );
}

Future<ResolvedPluginCandidate> _candidate(
  PluginPackage package,
  PublisherKeyPair key, {
  String? tag,
}) async {
  final ref = tag ?? package.version;
  final source = parsePluginSourceUrl(
    'https://github.com/demo/plugins/tree/$ref/plugins/demo',
  );
  final base =
      'https://raw.githubusercontent.com/demo/plugins/$ref/plugins/demo/';
  return ResolvedPluginCandidate(
    source: source,
    descriptorUri: Uri.parse('${base}gridnova-release.json'),
    artifactUri: Uri.parse('${base}dist/demo.gnplugin'),
    package: package,
    signature: await key.sign(package),
    publisher: PublisherDescriptor.fromKey(key.publicKey),
  );
}

void main() {
  late Directory root;
  late PublisherKeyPair key;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('gridnova_market_');
    key = await PublisherKeyPair.generate();
  });
  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('受信发布者与用户批准后安装并加载，登记可重新打开', () async {
    final market = PluginMarketplace(
      rootDirectory: root,
      trustedPublishers: {key.keyId},
    );
    final candidate = await _candidate(await _package(), key);
    final installed = await market.install(candidate, userApproved: true);
    expect(installed.pluginId, 'org.demo.timetable');
    expect(installed.activeVersion, '0.1.0');
    expect(installed.enabled, isTrue);
    expect(installed.previousVersion, isNull);
    expect(installed.source, candidate.source.canonical);
    final loaded = await market.loadActive('org.demo.timetable');
    expect(loaded.manifest.id, 'org.demo.timetable');
    expect(loaded.manifest.version, '0.1.0');
    expect(File('${root.path}/registry.json').existsSync(), isTrue);

    final reopened = PluginMarketplace(
      rootDirectory: root,
      trustedPublishers: {key.keyId},
    );
    final persisted = await reopened.get('org.demo.timetable');
    expect(persisted!.activeVersion, '0.1.0');
    expect(
      (await reopened.loadActive('org.demo.timetable')).manifest.version,
      '0.1.0',
    );
  });

  test('未批准、发布者未受信、签名错配、宿主不兼容均在写入前拒绝', () async {
    final market = PluginMarketplace(
      rootDirectory: root,
      trustedPublishers: {key.keyId},
    );
    final package = await _package();
    final approved = await _candidate(package, key);
    await expectLater(
      market.install(approved, userApproved: false),
      _fails('USER_APPROVAL_REQUIRED'),
    );

    final untrusted = PluginMarketplace(
      rootDirectory: root,
      trustedPublishers: {'ed25519:0000000000000000'},
    );
    await expectLater(
      untrusted.install(approved, userApproved: true),
      _fails('PUBLISHER_UNTRUSTED'),
    );

    final other = await PublisherKeyPair.generate();
    final wrongSignature = ResolvedPluginCandidate(
      source: approved.source,
      descriptorUri: approved.descriptorUri,
      artifactUri: approved.artifactUri,
      package: package,
      signature: await other.sign(package),
      publisher: approved.publisher,
    );
    await expectLater(
      market.install(wrongSignature, userApproved: true),
      _fails('SIGNATURE_KEY_MISMATCH'),
    );
    final incompatible = await _candidate(await _package(), key);
    final newerHost = PluginMarketplace(
      rootDirectory: root,
      trustedPublishers: {key.keyId},
      hostVersion: '2.0.0',
    );
    await expectLater(
      newerHost.install(incompatible, userApproved: true),
      _fails('MANIFEST_HOST_INCOMPATIBLE'),
    );
    expect(market.installedPlugins(), isEmpty);
    expect(
      File(
        '${root.path}/packages/org.demo.timetable/0.1.0.gnplugin',
      ).existsSync(),
      isFalse,
    );
  });

  test('依赖缺失或版本不满足被拒，启用依赖者存在时阻止卸载', () async {
    final market = PluginMarketplace(
      rootDirectory: root,
      trustedPublishers: {key.keyId},
    );
    final dependent = await _candidate(
      await _package(
        id: 'org.demo.dependent',
        dependencies: [
          {'id': 'org.demo.timetable', 'range': '^0.2.0'},
        ],
      ),
      key,
    );
    await expectLater(
      market.install(dependent, userApproved: true),
      _fails('DEPENDENCY_MISSING'),
    );
    await market.install(
      await _candidate(await _package(version: '0.1.0'), key),
      userApproved: true,
    );
    await expectLater(
      market.install(dependent, userApproved: true),
      _fails('DEPENDENCY_INCOMPATIBLE'),
    );
    await market.update(
      await _candidate(await _package(version: '0.2.0'), key),
      userApproved: true,
    );
    await market.install(dependent, userApproved: true);
    await expectLater(
      market.uninstall('org.demo.timetable'),
      _fails('DEPENDENCY_IN_USE'),
    );
    await market.setEnabled('org.demo.dependent', false);
    await market.uninstall('org.demo.timetable');
    expect(await market.get('org.demo.timetable'), isNull);
    expect((await market.get('org.demo.dependent'))!.enabled, isFalse);
  });

  test('更新记录上一版本并可回滚；非更新入口与非递增版本被拒；重启后保留回滚点', () async {
    final market = PluginMarketplace(
      rootDirectory: root,
      trustedPublishers: {key.keyId},
    );
    final v1 = await _candidate(await _package(version: '0.1.0'), key);
    await market.install(v1, userApproved: true);
    final v2Package = await _package(version: '0.2.0');
    final v2 = await _candidate(v2Package, key);
    await expectLater(
      market.install(v2, userApproved: true),
      _fails('PLUGIN_ALREADY_INSTALLED'),
    );
    final updated = await market.update(v2, userApproved: true);
    expect(updated.activeVersion, '0.2.0');
    expect(updated.previousVersion, '0.1.0');
    expect(updated.versions, ['0.1.0', '0.2.0']);
    expect(
      (await market.loadActive('org.demo.timetable')).manifest.version,
      '0.2.0',
    );
    await expectLater(
      market.update(
        await _candidate(await _package(version: '0.1.0'), key),
        userApproved: true,
      ),
      _fails('UPDATE_NOT_NEWER'),
    );

    final reopened = PluginMarketplace(
      rootDirectory: root,
      trustedPublishers: {key.keyId},
    );
    final rolledBack = await reopened.rollback('org.demo.timetable');
    expect(rolledBack.activeVersion, '0.1.0');
    expect(rolledBack.previousVersion, '0.2.0');
    expect(
      (await reopened.loadActive('org.demo.timetable')).manifest.version,
      '0.1.0',
    );

    final changedManifest = {
      ..._fixture('manifest.json'),
      'description': '不同内容',
    };
    final different = PluginPackage.fromSources(
      manifest: changedManifest,
      flows: _fixture('flows.json'),
      views: _fixture('views.json'),
    );
    final conflict = await _candidate(different, key);
    await expectLater(
      market.install(conflict, userApproved: true),
      _fails('VERSION_CONFLICT'),
    );
  });

  test('停用与启用持久化，停用状态不能加载运行时对象；未知卸载目标返回固定错误', () async {
    final market = PluginMarketplace(
      rootDirectory: root,
      trustedPublishers: {key.keyId},
    );
    final candidate = await _candidate(await _package(), key);
    await market.install(candidate, userApproved: true);
    final disabled = await market.setEnabled('org.demo.timetable', false);
    expect(disabled.enabled, isFalse);
    await expectLater(
      market.loadActive('org.demo.timetable'),
      _fails('PLUGIN_DISABLED'),
    );
    expect(
      (await market.describeActive('org.demo.timetable')).manifest.id,
      'org.demo.timetable',
    );
    final reopened = PluginMarketplace(
      rootDirectory: root,
      trustedPublishers: {key.keyId},
    );
    expect((await reopened.get('org.demo.timetable'))!.enabled, isFalse);
    await reopened.setEnabled('org.demo.timetable', true);
    expect(
      (await reopened.loadActive('org.demo.timetable')).manifest.version,
      '0.1.0',
    );
    await expectLater(
      reopened.uninstall('org.demo.missing'),
      _fails('PLUGIN_NOT_INSTALLED'),
    );
    await expectLater(
      market.rollback('org.demo.timetable'),
      _fails('NO_ROLLBACK'),
    );
  });

  test('落盘制品被篡改后拒绝加载，发布者移出信任集合后也拒绝加载', () async {
    final market = PluginMarketplace(
      rootDirectory: root,
      trustedPublishers: {key.keyId},
    );
    await market.install(
      await _candidate(await _package(), key),
      userApproved: true,
    );
    final artifact = File(
      '${root.path}/packages/org.demo.timetable/0.1.0.gnplugin',
    );
    final original = artifact.readAsBytesSync();
    original[original.length ~/ 2] ^= 1;
    artifact.writeAsBytesSync(original);
    await expectLater(
      market.loadActive('org.demo.timetable'),
      _fails('MARKET_CORRUPT'),
    );

    artifact.writeAsBytesSync((await _package()).bytes);
    await market.loadActive('org.demo.timetable');
    final distrust = PluginMarketplace(
      rootDirectory: root,
      trustedPublishers: const {},
    );
    await expectLater(
      distrust.install(
        await _candidate(await _package(), key),
        userApproved: true,
      ),
      _fails('PUBLISHER_UNTRUSTED'),
    );
    final installedDistrust = PluginMarketplace(
      rootDirectory: root,
      trustedPublishers: const {},
    );
    await expectLater(
      installedDistrust.loadActive('org.demo.timetable'),
      _fails('PUBLISHER_UNTRUSTED'),
    );
  });

  test('卸载默认保留插件数据，重装可读回；显式清除才删除数据', () async {
    final market = PluginMarketplace(
      rootDirectory: root,
      trustedPublishers: {key.keyId},
    );
    final candidate = await _candidate(await _package(), key);
    await market.install(candidate, userApproved: true);
    final data = market.pluginDataDirectory('org.demo.timetable')
      ..createSync(recursive: true);
    final note = File('${data.path}/settings.json')
      ..writeAsStringSync('{"keep":true}');
    await market.uninstall('org.demo.timetable');
    expect(note.existsSync(), isTrue);
    expect(
      Directory('${root.path}/packages/org.demo.timetable').existsSync(),
      isFalse,
    );
    await market.install(candidate, userApproved: true);
    expect(note.readAsStringSync(), '{"keep":true}');
    await market.uninstall('org.demo.timetable', purgeData: true);
    expect(data.existsSync(), isFalse);
    expect(
      market.pluginDataDirectory('org.demo.timetable').existsSync(),
      isFalse,
    );
  });

  test('更新引入的相互依赖在提交前被依赖环检测拒绝', () async {
    final market = PluginMarketplace(
      rootDirectory: root,
      trustedPublishers: {key.keyId},
    );

    final beta = await _package(id: 'org.demo.beta');
    await market.install(await _candidate(beta, key), userApproved: true);
    final alpha = await _package(
      id: 'org.demo.alpha',
      dependencies: [
        {'id': 'org.demo.beta', 'range': '^0.1.0'},
      ],
    );
    await market.install(await _candidate(alpha, key), userApproved: true);
    final betaV2 = await _package(
      id: 'org.demo.beta',
      version: '0.2.0',
      dependencies: [
        {'id': 'org.demo.alpha', 'range': '^0.1.0'},
      ],
    );
    await expectLater(
      market.update(await _candidate(betaV2, key), userApproved: true),
      _fails('DEPENDENCY_CYCLE'),
    );
    final remained = await market.get('org.demo.beta');
    expect(remained!.activeVersion, '0.1.0');
    expect(remained.versions, ['0.1.0']);
    expect(
      File('${root.path}/packages/org.demo.beta/0.2.0.gnplugin').existsSync(),
      isFalse,
    );
    expect(
      (await market.loadActive('org.demo.alpha')).manifest.id,
      'org.demo.alpha',
    );
  });

  test('落盘制品或登记超过有界读取上限时在解析前拦截', () async {
    final market = PluginMarketplace(
      rootDirectory: root,
      trustedPublishers: {key.keyId},
    );
    await market.install(
      await _candidate(await _package(), key),
      userApproved: true,
    );
    final artifact = File(
      '${root.path}/packages/org.demo.timetable/0.1.0.gnplugin',
    );
    artifact.writeAsBytesSync(
      List<int>.filled(PluginMarketplace.maxArtifactFileBytes + 1, 65),
      flush: true,
    );
    await expectLater(
      market.loadActive('org.demo.timetable'),
      _fails('MARKET_CORRUPT'),
    );

    File('${root.path}/registry.json').writeAsStringSync(
      '{"padding":"${'x' * PluginMarketplace.maxRegistryFileBytes}"}',
      flush: true,
    );
    final reopened = PluginMarketplace(
      rootDirectory: root,
      trustedPublishers: {key.keyId},
    );
    await expectLater(
      reopened.get('org.demo.timetable'),
      _fails('REGISTRY_INVALID'),
    );
  });
}
