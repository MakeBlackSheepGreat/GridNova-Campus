import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_primitives.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_package.dart';

// 契约原语收敛的回归用例：入口名的「连续点段」约束只在
// lib/plugins/contracts/plugin_primitives.dart 的 isValidPluginEntryName 里
// 有一份，清单侧与 SDK 侧都必须按同一结论拒绝 `a..b.json`。
const _fixtureDir = 'prototypes/p1_runtime/fixtures/demo_school';

String _p(Directory dir, String name) =>
    dir.path + Platform.pathSeparator + name;

Map<String, Object?> _fixtureManifest() =>
    jsonDecode(File(_p(Directory(_fixtureDir), 'manifest.json')).readAsStringSync())
        as Map<String, Object?>;

Map<String, Object?> _entryOf(Map<String, Object?> manifest) =>
    manifest['entry'] as Map<String, Object?>;

Matcher _manifestFails(String code) => throwsA(
  isA<PluginFailure>().having((error) => error.code, 'code', code),
);

Matcher _sdkFails(String code) => throwsA(
  isA<PluginSdkException>().having((error) => error.code, 'code', code),
);

void main() {
  group('入口名契约原语', () {
    test('原语层拒绝连续点段，其余接受集不变', () {
      for (final accepted in [
        'manifest.json',
        'flows.json',
        'a.b.json',
        'a_b-c.2.json',
        '0.json',
      ]) {
        expect(
          isValidPluginEntryName(accepted),
          isTrue,
          reason: '入口名应被接受: $accepted',
        );
      }
      for (final rejected in [
        'a..b.json',
        'a..json',
        'a...json',
        '..json',
        '../a.json',
        'a/../b.json',
        'a/b.json',
        'A.json',
        'a.JSON',
        'a.json.bak',
        '',
      ]) {
        expect(
          isValidPluginEntryName(rejected),
          isFalse,
          reason: '入口名应被拒绝: $rejected',
        );
      }
    });
  });

  group('清单侧入口名', () {
    test('a..b.json 在 flows / views 两个入口都被 MANIFEST_ENTRY_INVALID 拦下', () {
      for (final key in ['flows', 'views']) {
        final manifest = _fixtureManifest();
        _entryOf(manifest)[key] = 'a..b.json';
        expect(
          () => ExternalPluginManifest.parse(manifest),
          _manifestFails('MANIFEST_ENTRY_INVALID'),
          reason: 'entry.$key',
        );
      }
    });

    test('单个点段的入口名仍然接受，收严只针对连续点段', () {
      final manifest = _fixtureManifest();
      _entryOf(manifest)['flows'] = 'a.b.json';
      final parsed = ExternalPluginManifest.parse(manifest);
      expect(parsed.flowsEntry, 'a.b.json');
    });
  });

  group('SDK 侧入口名', () {
    test('制品文件表拒绝连续点段，等价形态只在摘要处失败', () async {
      final package = await PluginPackage.fromDirectory(Directory(_fixtureDir));
      final decoded =
          jsonDecode(utf8.decode(package.bytes)) as Map<String, Object?>;
      final files = decoded['files'] as Map<String, Object?>;
      expect(files.length, 3);

      final dotted = Map<String, Object?>.of(files)
        ..remove('views.json')
        ..['a..b.json'] = base64Encode(utf8.encode('{}'));
      expect(
        () => PluginPackage.fromArtifactJson(
          canonicalJson({...decoded, 'files': dotted}),
        ),
        _sdkFails('ARTIFACT_FILES_INVALID'),
      );

      final singleDot = Map<String, Object?>.of(files)
        ..remove('views.json')
        ..['a.b.json'] = base64Encode(utf8.encode('{}'));
      expect(
        () => PluginPackage.fromArtifactJson(
          canonicalJson({...decoded, 'files': singleDot}),
        ),
        _sdkFails('ARTIFACT_DIGEST_MISMATCH'),
      );
    });

    test('从目录装载时连续点段入口同样被拒', () async {
      final dir = await Directory.systemTemp.createTemp('plugin_entry_dot_');
      addTearDown(() => dir.delete(recursive: true));
      for (final name in ['manifest.json', 'flows.json', 'views.json']) {
        File(_p(Directory(_fixtureDir), name)).copySync(_p(dir, name));
      }
      final manifest =
          jsonDecode(File(_p(dir, 'manifest.json')).readAsStringSync())
              as Map<String, Object?>;
      _entryOf(manifest)['flows'] = 'a..b.json';
      File(_p(dir, 'manifest.json')).writeAsStringSync(canonicalJson(manifest));
      File(_p(dir, 'a..b.json')).writeAsStringSync('{}');
      await expectLater(
        PluginPackage.fromDirectory(dir),
        _sdkFails('MANIFEST_ENTRY_INVALID'),
      );
    });
  });
}