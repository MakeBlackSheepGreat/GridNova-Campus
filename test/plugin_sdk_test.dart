import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_cli.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_package_bridge.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_package.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_signing.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_source.dart';

const fixtureDir = 'prototypes/p1_runtime/fixtures/demo_school';

String _p(Directory dir, String name) =>
    dir.path + Platform.pathSeparator + name;

Matcher sdkFails(String code) => throwsA(
  isA<PluginSdkException>().having((error) => error.code, 'code', code),
);

class _FakeTransport implements PluginSourceTransport {
  _FakeTransport(this.documents);
  final Map<String, List<int>> documents;
  final List<String> requested = [];

  @override
  Future<PluginSourceDocument> get(Uri uri, {required int maxBytes}) async {
    requested.add(uri.toString());
    final bytes = documents[uri.toString()];
    if (bytes == null) {
      throw PluginSdkException('SOURCE_HTTP_404', 'fixture missing: $uri');
    }
    if (bytes.length > maxBytes) {
      throw const PluginSdkException(
        'SOURCE_RESPONSE_TOO_LARGE',
        'oversize fixture',
      );
    }
    return PluginSourceDocument(
      bytes: Uint8List.fromList(bytes),
      finalUri: uri,
    );
  }
}

void main() {
  group('P4 SDK 规范制品', () {
    test('同语义不同空白的插件目录产生完全相同的字节、摘要与运行时对象', () async {
      final first = await PluginPackage.fromDirectory(Directory(fixtureDir));
      final second = await PluginPackage.fromDirectory(Directory(fixtureDir));
      expect(first.digest, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(second.bytes, first.bytes);
      expect(second.digest, first.digest);
      expect(first.pluginId, 'org.demo.timetable');
      expect(first.version, '0.1.0');
      expect(first.files.keys.toSet(), {
        'manifest.json',
        'flows.json',
        'views.json',
      });

      final dir = await Directory.systemTemp.createTemp(
        'plugin_sdk_canonical_',
      );
      addTearDown(() => dir.delete(recursive: true));
      final manifest =
          jsonDecode(
                File(
                  _p(Directory(fixtureDir), 'manifest.json'),
                ).readAsStringSync(),
              )
              as Map<String, dynamic>;
      final reordered = Map.fromEntries(manifest.entries.toList().reversed);
      await File(
        _p(dir, 'manifest.json'),
      ).writeAsString(const JsonEncoder.withIndent('    ').convert(reordered));
      await File(_p(dir, 'flows.json')).writeAsString(
        ' \n${File(_p(Directory(fixtureDir), 'flows.json')).readAsStringSync()}\n',
      );
      await File(_p(dir, 'views.json')).writeAsString(
        File(_p(Directory(fixtureDir), 'views.json')).readAsStringSync(),
      );
      final repacked = await PluginPackage.fromDirectory(dir);
      expect(repacked.bytes, first.bytes);
      expect(repacked.digest, first.digest);

      final parsed = PluginPackage.fromArtifactJson(utf8.decode(first.bytes));
      expect(parsed.digest, first.digest);
      expect(parsed.files, first.files);
      expect(parsed.toExternalPlugin().manifest.id, first.pluginId);
      expect(first.toJson(), utf8.decode(first.bytes));
    });

    test('内容变化改变摘要；缺入口在打包前失败', () async {
      final original = await PluginPackage.fromDirectory(Directory(fixtureDir));
      final dir = await Directory.systemTemp.createTemp('plugin_sdk_change_');
      addTearDown(() => dir.delete(recursive: true));
      for (final name in ['manifest.json', 'flows.json', 'views.json']) {
        await File(_p(Directory(fixtureDir), name)).copy(_p(dir, name));
      }
      final views = File(_p(dir, 'views.json'));
      await views.writeAsString(
        views.readAsStringSync().replaceFirst('演示课表', '演示课表改'),
      );
      final changed = await PluginPackage.fromDirectory(dir);
      expect(changed.digest, isNot(original.digest));
      expect(changed.bytes, isNot(original.bytes));

      await File(_p(dir, 'flows.json')).delete();
      await expectLater(
        PluginPackage.fromDirectory(dir),
        sdkFails('SDK_FILE_MISSING'),
      );
    });

    test('制品拒绝摘要篡改、非规范 JSON、额外字段、非法路径和未知版本', () async {
      final package = await PluginPackage.fromDirectory(Directory(fixtureDir));
      final bytes = package.bytes.toList();
      final decodedText = utf8.decode(bytes);
      final tampered = List<int>.of(bytes);
      final digestIndex = decodedText.indexOf(package.digest);
      tampered[digestIndex] = tampered[digestIndex] == 0x61 ? 0x62 : 0x61;
      await expectLater(
        () async => PluginPackage.fromArtifactJson(utf8.decode(tampered)),
        sdkFails('ARTIFACT_DIGEST_MISMATCH'),
      );

      final json = jsonDecode(decodedText) as Map<String, dynamic>;
      final nonCanonical = jsonDecode(decodedText) as Map<String, dynamic>;
      final files = nonCanonical['files'] as Map<String, dynamic>;
      final pretty = const JsonEncoder.withIndent('  ').convert(
        jsonDecode(utf8.decode(base64Decode(files['flows.json'] as String))),
      );
      files['flows.json'] = base64Encode(utf8.encode(pretty));
      nonCanonical['digest'] = _artifactDigestForTest(files);
      await expectLater(
        () async => PluginPackage.fromArtifactJson(canonicalJson(nonCanonical)),
        sdkFails('ARTIFACT_NON_CANONICAL'),
      );

      json['extra'] = true;
      await expectLater(
        () async => PluginPackage.fromArtifactJson(jsonEncode(json)),
        sdkFails('ARTIFACT_INVALID'),
      );

      final traversal = jsonDecode(decodedText) as Map<String, dynamic>;
      (traversal['files'] as Map<String, dynamic>)['../evil.json'] =
          base64Encode(utf8.encode('{}'));
      await expectLater(
        () async => PluginPackage.fromArtifactJson(canonicalJson(traversal)),
        sdkFails('ARTIFACT_FILES_INVALID'),
      );

      final wrongVersion = jsonDecode(decodedText) as Map<String, dynamic>;
      wrongVersion['formatVersion'] = 2;
      await expectLater(
        () async => PluginPackage.fromArtifactJson(canonicalJson(wrongVersion)),
        sdkFails('ARTIFACT_VERSION_UNSUPPORTED'),
      );
    });
  });

  group('P4 离线签名与 CLI', () {
    test('Ed25519 密钥可持久化重建，签名验签、错 key、错摘要与篡改均失败', () async {
      final package = await PluginPackage.fromDirectory(Directory(fixtureDir));
      final alice = await PublisherKeyPair.generate();
      final bob = await PublisherKeyPair.generate();
      expect(alice.keyId, startsWith('ed25519:'));
      expect(alice.keyId, isNot(bob.keyId));
      final encodedPrivate = await alice.toPrivateJson();
      final restored = await PublisherKeyPair.fromPrivateJson(encodedPrivate);
      expect(restored.keyId, alice.keyId);

      final signature = await alice.sign(package);
      final parsed = PluginSignature.parse(signature.toJson());
      await parsed.verify(package, restored.publicKey);
      await expectLater(
        parsed.verify(package, bob.publicKey),
        sdkFails('SIGNATURE_KEY_MISMATCH'),
      );

      final sigDoc = jsonDecode(signature.toJson()) as Map<String, dynamic>;
      final badSig = List<int>.of(base64Decode(sigDoc['signature'] as String));
      badSig[0] ^= 0xff;
      final tamperedSig = Map<String, dynamic>.of(sigDoc)
        ..['signature'] = base64Encode(badSig);
      await expectLater(
        PluginSignature.parse(
          canonicalJson(tamperedSig),
        ).verify(package, alice.publicKey),
        sdkFails('SIGNATURE_INVALID'),
      );

      final wrongDigest = Map<String, dynamic>.of(sigDoc)
        ..['artifactDigest'] = '0' * 64;
      await expectLater(
        PluginSignature.parse(
          canonicalJson(wrongDigest),
        ).verify(package, alice.publicKey),
        sdkFails('SIGNATURE_DIGEST_MISMATCH'),
      );

      final badKey =
          jsonDecode(alice.publicKey.toJson()) as Map<String, dynamic>;
      badKey['keyId'] = bob.keyId;
      await expectLater(
        PublisherPublicKey.fromJson(canonicalJson(badKey)),
        sdkFails('PUBLISHER_KEY_INVALID'),
      );
    });

    test('CLI keygen → pack → verify 完整闭环，种子不出现在标准输出', () async {
      final temp = await Directory.systemTemp.createTemp('plugin_sdk_cli_');
      addTearDown(() => temp.delete(recursive: true));
      final keyDir = '${temp.path}${Platform.pathSeparator}keys';
      final out = StringBuffer();
      final err = StringBuffer();
      expect(
        await runPluginSdkCli(['keygen', '--out', keyDir], out: out, err: err),
        0,
      );
      final privateText = File(
        '$keyDir${Platform.pathSeparator}signing-key.json',
      ).readAsStringSync();
      final seed = (jsonDecode(privateText) as Map)['seed'] as String;
      expect(out.toString(), isNot(contains(seed)));
      expect(err.toString(), isEmpty);

      final artifactPath =
          '${temp.path}${Platform.pathSeparator}dist${Platform.pathSeparator}demo.gnplugin';
      out.clear();
      expect(
        await runPluginSdkCli(
          [
            'pack',
            fixtureDir,
            '--key',
            '$keyDir${Platform.pathSeparator}signing-key.json',
            '--out',
            artifactPath,
          ],
          out: out,
          err: err,
        ),
        0,
      );
      final signaturePath = '$artifactPath.sig.json';
      expect(File(artifactPath).existsSync(), isTrue);
      expect(File(signaturePath).existsSync(), isTrue);
      expect(
        File(artifactPath).readAsBytesSync(),
        (await PluginPackage.fromDirectory(Directory(fixtureDir))).bytes,
      );
      expect(out.toString(), contains('PACKED'));
      expect(out.toString(), isNot(contains(seed)));

      out.clear();
      expect(
        await runPluginSdkCli(
          [
            'verify',
            artifactPath,
            '--signature',
            signaturePath,
            '--publisher',
            '$keyDir${Platform.pathSeparator}publisher.json',
          ],
          out: out,
          err: err,
        ),
        0,
      );
      expect(out.toString(), contains('VERIFIED plugin=org.demo.timetable'));

      out.clear();
      expect(
        await runPluginSdkCli(['validate', fixtureDir], out: out, err: err),
        0,
      );
      expect(out.toString(), contains('VALID plugin=org.demo.timetable'));

      final tampered = List<int>.of(File(artifactPath).readAsBytesSync());
      tampered[tampered.length ~/ 2] ^= 1;
      File(artifactPath).writeAsBytesSync(tampered);
      err.clear();
      expect(
        await runPluginSdkCli(
          [
            'verify',
            artifactPath,
            '--signature',
            signaturePath,
            '--publisher',
            '$keyDir${Platform.pathSeparator}publisher.json',
          ],
          out: out,
          err: err,
        ),
        2,
      );
      expect(err.toString(), startsWith('ERROR '));
    });
  });

  group('P4 仓库来源与候选解析', () {
    test('GitHub/AtomGit 仓库、tree 子目录与 release tag URL 规范映射', () {
      final gh = parsePluginSourceUrl(
        'https://github.com/demo-org/plugins.git',
      );
      expect(gh.provider, PluginSourceProvider.github);
      expect(gh.owner, 'demo-org');
      expect(gh.repo, 'plugins');
      expect(gh.canonical, 'https://github.com/demo-org/plugins');
      expect(
        gh.descriptorUri.toString(),
        'https://raw.githubusercontent.com/demo-org/plugins/HEAD/gridnova-release.json',
      );

      final tree = parsePluginSourceUrl(
        'https://github.com/demo-org/plugins/tree/v1.2.0/plugins/timetable',
      );
      expect(tree.ref, 'v1.2.0');
      expect(tree.subdirectory, 'plugins/timetable');
      expect(
        tree.descriptorUri.toString(),
        'https://raw.githubusercontent.com/demo-org/plugins/v1.2.0/plugins/timetable/gridnova-release.json',
      );
      expect(
        tree.canonical,
        'https://github.com/demo-org/plugins/tree/v1.2.0/plugins/timetable',
      );

      final atom = parsePluginSourceUrl(
        'https://atomgit.com/demo-org/plugins/tree/main/plugins/grades',
      );
      expect(atom.provider, PluginSourceProvider.atomgit);
      expect(
        atom.descriptorUri.toString(),
        'https://api.atomgit.com/api/v5/repos/demo-org/plugins/raw/plugins/grades/gridnova-release.json?ref=main',
      );

      final release = parsePluginSourceUrl(
        'https://atomgit.com/demo-org/plugins/releases/tag/v2.0.0',
      );
      expect(release.ref, 'v2.0.0');
      expect(release.subdirectory, isEmpty);
      expect(
        release.descriptorUri.toString(),
        'https://api.atomgit.com/api/v5/repos/demo-org/plugins/raw/gridnova-release.json?ref=v2.0.0',
      );

      final rootAtom = parsePluginSourceUrl(
        'https://atomgit.com/demo-org/plugins',
      );
      expect(
        rootAtom.descriptorUri.toString(),
        'https://api.atomgit.com/api/v5/repos/demo-org/plugins/raw/gridnova-release.json',
      );
    });

    test('非法链接、凭据、其他主机、不支持路由与路径穿越被拒绝', () {
      for (final value in [
        'http://github.com/demo/plugins',
        'https://user:pass@github.com/demo/plugins',
        'https://github.com/demo/plugins?token=x',
        'https://github.com/demo/plugins#frag',
        'https://gitlab.com/demo/plugins',
        'https://github.com/demo/plugins/issues/1',
        'https://github.com/demo/plugins/tree',
        'https://github.com/demo/plugins/tree/main/%2e%2e/secret',
        'https://github.com/demo',
        ' https://github.com/demo/plugins',
      ]) {
        expect(
          () => parsePluginSourceUrl(value),
          throwsA(isA<PluginSdkException>()),
          reason: value,
        );
      }
    });

    test('两平台离线发布描述解析到同一候选包并校验文件摘要与发布者签名', () async {
      final package = await PluginPackage.fromDirectory(Directory(fixtureDir));
      final key = await PublisherKeyPair.generate();
      final signature = await key.sign(package);
      final artifactBytes = package.bytes.toList();
      final signatureBytes = utf8.encode(signature.toJson());
      final publisherJson =
          jsonDecode(key.publicKey.toJson()) as Map<String, dynamic>;

      Map<String, Object?> descriptor({
        String artifactPath = 'dist/demo.gnplugin',
      }) => {
        'schemaVersion': 1,
        'artifact': {'path': artifactPath, 'sha256': sha256Hex(artifactBytes)},
        'signature': {'path': 'dist/demo.sig.json'},
        'publisher': publisherJson,
      };

      final ghBase =
          'https://raw.githubusercontent.com/demo/plugins/v1.0.0/plugins/demo';
      final atomBase =
          'https://api.atomgit.com/api/v5/repos/demo/plugins/raw/plugins/demo';
      final documents = <String, List<int>>{
        '$ghBase/gridnova-release.json': utf8.encode(
          canonicalJson(descriptor()),
        ),
        '$ghBase/dist/demo.gnplugin': artifactBytes,
        '$ghBase/dist/demo.sig.json': signatureBytes,
        '$atomBase/gridnova-release.json?ref=v1.0.0': utf8.encode(
          canonicalJson(descriptor()),
        ),
        '$atomBase/dist/demo.gnplugin?ref=v1.0.0': artifactBytes,
        '$atomBase/dist/demo.sig.json?ref=v1.0.0': signatureBytes,
      };
      final transport = _FakeTransport(documents);
      final resolver = PluginSourceResolver(transport);

      final ghSource = parsePluginSourceUrl(
        'https://github.com/demo/plugins/tree/v1.0.0/plugins/demo',
      );
      final atomSource = parsePluginSourceUrl(
        'https://atomgit.com/demo/plugins/tree/v1.0.0/plugins/demo',
      );
      final fromGh = await resolver.resolve(ghSource);
      final fromAtom = await resolver.resolve(atomSource);
      expect(fromGh.package.digest, package.digest);
      expect(fromAtom.package.digest, package.digest);
      expect(fromGh.publisher.keyId, key.keyId);
      expect(fromAtom.publisher.keyId, key.keyId);
      expect(
        transport.requested,
        contains('$atomBase/dist/demo.gnplugin?ref=v1.0.0'),
      );

      final badArtifact = Map<String, List<int>>.of(documents);
      final changed = List<int>.of(artifactBytes)
        ..[artifactBytes.length ~/ 2] ^= 1;
      badArtifact['$ghBase/dist/demo.gnplugin'] = changed;
      await expectLater(
        PluginSourceResolver(_FakeTransport(badArtifact)).resolve(ghSource),
        sdkFails('RELEASE_DIGEST_MISMATCH'),
      );

      final badSignature = Map<String, List<int>>.of(documents);
      final sigJson = jsonDecode(signature.toJson()) as Map<String, dynamic>;
      final rawSig = List<int>.of(base64Decode(sigJson['signature'] as String))
        ..[0] ^= 0xff;
      sigJson['signature'] = base64Encode(rawSig);
      badSignature['$ghBase/dist/demo.sig.json'] = utf8.encode(
        canonicalJson(sigJson),
      );
      await expectLater(
        PluginSourceResolver(_FakeTransport(badSignature)).resolve(ghSource),
        sdkFails('SIGNATURE_INVALID'),
      );

      final badDescriptor = _FakeTransport({
        ...documents,
        '$ghBase/gridnova-release.json': utf8.encode(
          canonicalJson(descriptor(artifactPath: '../escape.gnplugin')),
        ),
      });
      await expectLater(
        PluginSourceResolver(badDescriptor).resolve(ghSource),
        sdkFails('RELEASE_DESCRIPTOR_INVALID'),
      );
    });
  });
}

String _artifactDigestForTest(Map<String, dynamic> files) {
  return crypto.sha256
      .convert(
        utf8.encode(
          canonicalJson({
            'format': kPluginArtifactFormat,
            'formatVersion': kPluginArtifactVersion,
            'files': files,
          }),
        ),
      )
      .toString();
}
