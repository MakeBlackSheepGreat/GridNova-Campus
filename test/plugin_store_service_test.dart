import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_marketplace.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_store_service.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_package.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_signing.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_source.dart';

const fixtureDir = 'prototypes/p1_runtime/fixtures/demo_school';

Map<String, Object?> _fixture(String name) =>
    (jsonDecode(File('$fixtureDir/$name').readAsStringSync()) as Map)
        .cast<String, Object?>();

Matcher _sdkFails(String code) => throwsA(
  isA<PluginSdkException>().having((error) => error.code, 'code', code),
);
Matcher _marketFails(String code) =>
    throwsA(isA<MarketException>().having((error) => error.code, 'code', code));

Future<PluginPackage> _package({String version = '0.1.0'}) => Future.value(
  PluginPackage.fromSources(
    manifest: {
      ..._fixture('manifest.json'),
      'id': 'org.demo.store',
      'version': version,
      'hostRange': '>=1.0.0 <2.0.0',
    },
    flows: _fixture('flows.json'),
    views: _fixture('views.json'),
  ),
);

class _StoreFixture {
  _StoreFixture(
    this.server,
    this.root,
    this.service,
    this.transport,
    this.files,
  );
  final HttpServer server;
  final Directory root;
  final PluginStoreService service;
  final HttpPluginSourceTransport transport;
  final Map<String, List<int>> files;

  String get rawBase => 'http://127.0.0.1:${server.port}/';

  Future<void> close() async {
    transport.close();
    await server.close(force: true);
    if (await root.exists()) await root.delete(recursive: true);
  }

  Future<Map<String, Object?>> publish(
    PluginPackage package,
    PublisherKeyPair key, {
    bool secondMirror = false,
  }) async {
    final base = 'plugins/${package.pluginId}/${package.version}';
    final signature = await key.sign(package);
    files['/$base/plugin.gnplugin'] = package.bytes;
    files['/$base/plugin.sig.json'] = utf8.encode(signature.toJson());
    files['/$base/publisher.json'] = utf8.encode(key.publicKey.toJson());
    final repository = {
      'provider': 'github',
      'url': secondMirror
          ? 'https://github.com/demo/mirror'
          : 'https://github.com/demo/plugins',
      'rawBase': rawBase,
    };
    final catalog = <String, Object?>{
      'schemaVersion': 1,
      'repositories': [
        if (secondMirror)
          {
            'provider': 'github',
            'url': 'https://github.com/demo/broken',
            'rawBase': '${rawBase}missing/',
          },
        repository,
      ],
      'plugins': [
        {
          'id': package.pluginId,
          'name': '演示商店插件',
          'summary': '合成安装测试插件',
          'version': package.version,
          'sha256': sha256Hex(package.bytes),
          'sizeBytes': package.bytes.length,
          'publisherKeyId': key.keyId,
          'permissions': <Object?>[],
          'paths': {
            'artifact': '$base/plugin.gnplugin',
            'signature': '$base/plugin.sig.json',
            'publisher': '$base/publisher.json',
          },
        },
      ],
    };
    final origins = parseCatalogOrigins(catalog);
    final plugin = (catalog['plugins'] as List).single.cast<String, Object?>();
    return {...plugin, '_origins': origins, '_sourceName': '合成源'};
  }
}

Future<_StoreFixture> _startFixture() async {
  final root = await Directory.systemTemp.createTemp('gridnova_store_');
  final files = <String, List<int>>{};
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) async {
    final data = files[request.uri.path];
    if (data == null) {
      request.response.statusCode = HttpStatus.notFound;
    } else {
      request.response.add(data);
    }
    await request.response.close();
  });
  final transport = HttpPluginSourceTransport(
    timeout: const Duration(seconds: 5),
    allowInsecureLoopback: true,
  );
  final service = PluginStoreService(
    rootDirectory: Directory('${root.path}/host'),
    transport: transport,
  );
  return _StoreFixture(server, root, service, transport, files);
}

void main() {
  late _StoreFixture fixture;
  late PublisherKeyPair key;

  setUp(() async {
    fixture = await _startFixture();
    key = await PublisherKeyPair.generate();
  });
  tearDown(() async => fixture.close());

  test('目录条目经下载验签后须用户批准，安装/停用/重启/卸载保持数据边界', () async {
    final package = await _package();
    final raw = await fixture.publish(package, key);
    final entry = PluginCatalogEntry.tryParse(raw)!;
    expect(entry.publisherKeyId, key.keyId);
    final candidate = await fixture.service.downloadAndVerify(entry);
    expect(candidate.package.pluginId, 'org.demo.store');
    expect(candidate.publisher.keyId, key.keyId);
    await expectLater(
      fixture.service.installOrUpdate(candidate, userApproved: false),
      _marketFails('USER_APPROVAL_REQUIRED'),
    );
    expect(await fixture.service.listInstalled(), isEmpty);
    expect(await fixture.service.isTrustedPublisher(key.keyId), isFalse);

    final installed = await fixture.service.installOrUpdate(
      candidate,
      userApproved: true,
      permissionsConfirmed: true,
    );
    expect(installed.activeVersion, '0.1.0');
    expect(installed.enabled, isTrue);
    expect(await fixture.service.isTrustedPublisher(key.keyId), isTrue);
    expect(
      await File('${fixture.root.path}/host/trusted_publishers.json').exists(),
      isTrue,
    );
    expect(
      (await fixture.service.loadActive('org.demo.store')).manifest.id,
      'org.demo.store',
    );
    final loaded = await fixture.service.loadActive('org.demo.store');
    expect(
      await fixture.service.consentStore.hasInstallConsent(
        pluginId: 'org.demo.store',
        publisherKeyId: candidate.publisher.keyId,
        source: loaded.source,
        permissions: loaded.manifest.permissions,
      ),
      isTrue,
    );

    await fixture.service.setEnabled('org.demo.store', false);
    expect(
      await fixture.service.consentStore.hasRuntimeAuthorization(
        pluginId: 'org.demo.store',
        publisherKeyId: candidate.publisher.keyId,
        source: loaded.source,
        permissions: loaded.manifest.permissions,
      ),
      isTrue,
    );
    await expectLater(
      fixture.service.loadActive('org.demo.store'),
      _marketFails('PLUGIN_DISABLED'),
    );
    await fixture.service.setEnabled('org.demo.store', true);
    expect(
      await fixture.service.consentStore.hasRuntimeAuthorization(
        pluginId: 'org.demo.store',
        publisherKeyId: candidate.publisher.keyId,
        source: loaded.source,
        permissions: loaded.manifest.permissions,
      ),
      isTrue,
    );

    final restarted = PluginStoreService(
      rootDirectory: Directory('${fixture.root.path}/host'),
      transport: HttpPluginSourceTransport(allowInsecureLoopback: true),
    );
    addTearDown(restarted.close);
    final reopened = await restarted.listInstalled();
    expect(reopened.single.pluginId, 'org.demo.store');
    expect(await restarted.isTrustedPublisher(key.keyId), isTrue);

    final data = File(
      '${fixture.root.path}/host/marketplace/data/org.demo.store/settings.json',
    );
    await data.parent.create(recursive: true);
    await data.writeAsString('{"keep":true}');
    await fixture.service.uninstall('org.demo.store');
    expect(await fixture.service.listInstalled(), isEmpty);
    expect(await data.exists(), isTrue);
    await fixture.service.installOrUpdate(candidate, userApproved: true);
    await fixture.service.uninstall('org.demo.store', purgeData: true);
    expect(await data.exists(), isFalse);
  });

  test('制品摘要、公钥与签名任一不匹配均在写入前拒绝', () async {
    final package = await _package();
    final raw = await fixture.publish(package, key);
    final entry = PluginCatalogEntry.tryParse(raw)!;
    final artifactPath = '/plugins/org.demo.store/0.1.0/plugin.gnplugin';
    final original = List<int>.of(fixture.files[artifactPath]!);
    final mutated = List<int>.of(original);
    mutated[original.length ~/ 2] = mutated[original.length ~/ 2] == 65
        ? 66
        : 65;
    fixture.files[artifactPath] = mutated;
    await expectLater(
      fixture.service.downloadAndVerify(entry),
      _sdkFails('ARTIFACT_SHA256_MISMATCH'),
    );
    fixture.files[artifactPath] = original;

    final other = await PublisherKeyPair.generate();
    final wrongPublisher = PluginCatalogEntry.tryParse({
      ...raw,
      'publisherKeyId': other.keyId,
    })!;
    await expectLater(
      fixture.service.downloadAndVerify(wrongPublisher),
      _sdkFails('PUBLISHER_KEY_MISMATCH'),
    );

    final signaturePath = '/plugins/org.demo.store/0.1.0/plugin.sig.json';
    final originalSig = fixture.files[signaturePath]!;
    final badSig = await other.sign(package);
    fixture.files[signaturePath] = utf8.encode(badSig.toJson());
    await expectLater(
      fixture.service.downloadAndVerify(entry),
      _sdkFails('SIGNATURE_KEY_MISMATCH'),
    );
    fixture.files[signaturePath] = originalSig;
    expect(await fixture.service.listInstalled(), isEmpty);
  });

  test('首个镜像不可用时回退到声明镜像，更新与回滚保留旧版本', () async {
    final v1 = await _package();
    final raw1 = await fixture.publish(v1, key, secondMirror: true);
    final entry1 = PluginCatalogEntry.tryParse(raw1)!;
    expect(entry1.origins.length, 2);
    final candidate1 = await fixture.service.downloadAndVerify(entry1);
    expect(candidate1.source.owner, 'demo');
    expect(candidate1.source.repo, 'mirror');
    await fixture.service.installOrUpdate(candidate1, userApproved: true);

    final v2 = await _package(version: '0.2.0');
    final raw2 = await fixture.publish(v2, key);
    final candidate2 = await fixture.service.downloadAndVerify(
      PluginCatalogEntry.tryParse(raw2)!,
    );
    final updated = await fixture.service.installOrUpdate(
      candidate2,
      userApproved: true,
    );
    expect(updated.activeVersion, '0.2.0');
    expect(updated.previousVersion, '0.1.0');
    expect(
      (await fixture.service.loadActive('org.demo.store')).manifest.version,
      '0.2.0',
    );

    final rolled = await fixture.service.rollback('org.demo.store');
    expect(rolled.activeVersion, '0.1.0');
    expect(rolled.previousVersion, '0.2.0');
    expect(
      (await fixture.service.loadActive('org.demo.store')).manifest.version,
      '0.1.0',
    );
  });

  test('拒绝目录中的绝对路径与点段遍历', () async {
    final package = await _package();
    final raw = await fixture.publish(package, key);
    final good = PluginCatalogEntry.tryParse(raw)!;
    final badPaths = Map<String, Object?>.of(
      (raw['paths'] as Map).cast<String, Object?>(),
    )..['artifact'] = '../escape.gnplugin';
    expect(PluginCatalogEntry.tryParse({...raw, 'paths': badPaths}), isNull);
    final absolute = Map<String, Object?>.of(
      (raw['paths'] as Map).cast<String, Object?>(),
    )..['signature'] = '/tmp/plugin.sig.json';
    expect(PluginCatalogEntry.tryParse({...raw, 'paths': absolute}), isNull);
    expect(good.origins, isNotEmpty);
  });

  test('catalog@2 元数据解析标签/基础软件范围/渠道并拒绝不合规或 hostRange 不一致制品', () async {
    final package = await _package();
    final raw = await fixture.publish(package, key);
    final enriched = {
      ...raw,
      'tags': ['gridnova.campus.plugin', 'sync'],
      'hostRange': '>=1.0.0 <2.0.0',
      'supportedAppVersions': '>=5.2.0-pre.1 <6.0.0',
      'channel': 'beta',
    };
    final parsed = PluginCatalogEntry.tryParse(enriched)!;
    expect(parsed.tags, ['gridnova.campus.plugin', 'sync']);
    expect(parsed.supportedAppVersions, '>=5.2.0-pre.1 <6.0.0');
    expect(parsed.channel, 'beta');
    expect(parsed.hostRange, '>=1.0.0 <2.0.0');
    expect(
      PluginCatalogEntry.tryParse({
        ...enriched,
        'tags': ['Bad Tag'],
      }),
      isNull,
    );
    expect(
      PluginCatalogEntry.tryParse({
        ...enriched,
        'tags': ['sync'],
      }),
      isNull,
    );
    expect(
      PluginCatalogEntry.tryParse({...enriched, 'channel': 'nightly'}),
      isNull,
    );
    expect(
      PluginCatalogEntry.tryParse({...enriched, 'supportedAppVersions': 3}),
      isNull,
    );
    final mismatch = PluginCatalogEntry.tryParse({
      ...enriched,
      'hostRange': '>=2.0.0 <3.0.0',
    })!;
    await expectLater(
      fixture.service.downloadAndVerify(mismatch),
      throwsA(
        isA<PluginSdkException>().having(
          (e) => e.code,
          'code',
          'CATALOG_HOST_RANGE_MISMATCH',
        ),
      ),
    );
  });
}
