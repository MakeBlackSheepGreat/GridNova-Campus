import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_store_service.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_bundle.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_package.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_signing.dart';

Map<String, Object?> _fixture(String name) =>
    (jsonDecode(
              File(
                'prototypes/p1_runtime/fixtures/demo_school/$name',
              ).readAsStringSync(),
            )
            as Map)
        .cast<String, Object?>();

PluginPackage _package() => PluginPackage.fromSources(
  manifest: {
    ..._fixture('manifest.json'),
    'id': 'org.demo.localbundle',
    'version': '0.1.0',
    'hostRange': '>=1.0.0 <2.0.0',
  },
  flows: _fixture('flows.json'),
  views: _fixture('views.json'),
);

Uint8List _zip(Map<String, List<int>> files) {
  final archive = Archive();
  for (final entry in files.entries) {
    archive.addFile(ArchiveFile.bytes(entry.key, entry.value));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

Matcher _sdkFails(String code) =>
    throwsA(isA<PluginSdkException>().having((e) => e.code, 'code', code));

void main() {
  late PublisherKeyPair key;
  late PluginPackage package;
  late String signature;
  setUp(() async {
    key = await PublisherKeyPair.generate();
    package = _package();
    signature = (await key.sign(package)).toJson();
  });

  test('签名 zip 包可离线导入，安装记录本地来源且重开后仍可加载', () async {
    final root = await Directory.systemTemp.createTemp('gridnova_bundle_');
    addTearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });
    final zip = _zip({
      'plugin.gnplugin': package.bytes,
      'plugin.sig.json': utf8.encode(signature),
      'publisher.json': utf8.encode(key.publicKey.toJson()),
      'README.md': utf8.encode('demo'),
    });
    final service = PluginStoreService(
      rootDirectory: Directory('${root.path}/host'),
    );
    addTearDown(service.close);
    final candidate = await service.prepareLocalBundle(
      zip,
      fileName: 'demo.gnplugin.zip',
    );
    expect(candidate.package.pluginId, 'org.demo.localbundle');
    expect(candidate.publisher.keyId, key.keyId);
    expect(candidate.source.canonical, startsWith('local://bundle/'));
    await expectLater(
      service.installOrUpdate(candidate, userApproved: false),
      throwsA(isA<Exception>()),
    );
    final installed = await service.installOrUpdate(
      candidate,
      userApproved: true,
    );
    expect(installed.activeVersion, '0.1.0');
    expect(installed.source, startsWith('local://bundle/demo.gnplugin.zip'));
    expect(
      (await service.loadActive('org.demo.localbundle')).manifest.id,
      'org.demo.localbundle',
    );
    final restarted = PluginStoreService(
      rootDirectory: Directory('${root.path}/host'),
    );
    addTearDown(restarted.close);
    final reopened = await restarted.installed('org.demo.localbundle');
    expect(reopened?.source, startsWith('local://'));
    expect(await restarted.isTrustedPublisher(key.keyId), isTrue);
  });

  test('支持单层顶层目录；拒绝缺文件、路径遍历、重复条目与超限输入', () async {
    final nested = _zip({
      'demo/plugin.gnplugin': package.bytes,
      'demo/plugin.sig.json': utf8.encode(signature),
      'demo/publisher.json': utf8.encode(key.publicKey.toJson()),
    });
    expect((await PluginBundle.fromZipBytes(nested)).package.version, '0.1.0');
    final missing = _zip({
      'plugin.gnplugin': package.bytes,
      'publisher.json': utf8.encode(key.publicKey.toJson()),
    });
    await expectLater(
      PluginBundle.fromZipBytes(missing),
      _sdkFails('BUNDLE_ENTRY_MISSING'),
    );
    final traversal = _zip({
      '../plugin.gnplugin': package.bytes,
      'plugin.sig.json': utf8.encode(signature),
      'publisher.json': utf8.encode(key.publicKey.toJson()),
    });
    await expectLater(
      PluginBundle.fromZipBytes(traversal),
      _sdkFails('BUNDLE_PATH_INVALID'),
    );
    final unknown = _zip({
      'plugin.gnplugin': package.bytes,
      'plugin.sig.json': utf8.encode(signature),
      'publisher.json': utf8.encode(key.publicKey.toJson()),
      'evil.sh': utf8.encode('no'),
    });
    await expectLater(
      PluginBundle.fromZipBytes(unknown),
      _sdkFails('BUNDLE_ENTRY_INVALID'),
    );
    final duplicate = _zip({
      'plugin.gnplugin': package.bytes,
      'demo/plugin.gnplugin': package.bytes,
      'plugin.sig.json': utf8.encode(signature),
      'publisher.json': utf8.encode(key.publicKey.toJson()),
    });
    await expectLater(
      PluginBundle.fromZipBytes(duplicate),
      _sdkFails('BUNDLE_ENTRY_DUPLICATE'),
    );
    await expectLater(
      PluginBundle.fromZipBytes(Uint8List(0)),
      _sdkFails('BUNDLE_SIZE_INVALID'),
    );
    await expectLater(
      PluginBundle.fromZipBytes(Uint8List.fromList(List.filled(10, 1))),
      _sdkFails('BUNDLE_ZIP_INVALID'),
    );
  });

  test('已发布 SWUST 离线签名包可由宿主解析并校验同一发布者', () async {
    for (final item in const [
      ('cn.swust.campus-index', '0.3.0'),
      ('cn.swust.jwglxt-sync', '0.1.0'),
    ]) {
      final path =
          'third_party/swust_plugins_repo/plugins/${item.$1}/${item.$2}/plugin.gnplugin.zip';
      final bundle = await PluginBundle.fromZipBytes(
        Uint8List.fromList(File(path).readAsBytesSync()),
      );
      expect(bundle.package.pluginId, item.$1);
      expect(bundle.package.version, item.$2);
      expect(bundle.publisher.keyId, 'ed25519:c152c23e418c28d8');
    }
  });

  test('篡改签名或发布者公钥会被 Ed25519 验签拒绝', () async {
    final sigMap = (jsonDecode(signature) as Map).cast<String, Object?>();
    final sig = sigMap['signature']! as String;
    sigMap['signature'] = (sig.startsWith('A') ? 'B' : 'A') + sig.substring(1);
    final badSignature = _zip({
      'plugin.gnplugin': package.bytes,
      'plugin.sig.json': utf8.encode(jsonEncode(sigMap)),
      'publisher.json': utf8.encode(key.publicKey.toJson()),
    });
    await expectLater(
      PluginBundle.fromZipBytes(badSignature),
      _sdkFails('SIGNATURE_INVALID'),
    );
    final other = await PublisherKeyPair.generate();
    final wrongPublisher = _zip({
      'plugin.gnplugin': package.bytes,
      'plugin.sig.json': utf8.encode(signature),
      'publisher.json': utf8.encode(other.publicKey.toJson()),
    });
    await expectLater(
      PluginBundle.fromZipBytes(wrongPublisher),
      _sdkFails('SIGNATURE_KEY_MISMATCH'),
    );
  });
}
