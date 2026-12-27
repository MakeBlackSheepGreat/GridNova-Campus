import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_store_service.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_package.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_signing.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_source.dart';
import 'package:gridnova_campus/school/school_profile.dart';

const _fixtureDir = 'prototypes/p1_runtime/fixtures/demo_school';

Map<String, Object?> _fixture(String name) =>
    (jsonDecode(File('$_fixtureDir/$name').readAsStringSync()) as Map)
        .cast<String, Object?>();

Map<String, Object?> _profile() => {
  'id': 'example',
  'name': 'Example University',
  'shortName': 'Example',
  'tagline': 'Synthetic profile for lifecycle tests',
  'sourceKinds': [
    {'id': 'primary', 'label': 'Primary'},
  ],
  'campusLinks': [
    {
      'title': 'Library',
      'subtitle': 'Catalogue',
      'url': 'https://library.example.edu/',
    },
  ],
};

Map<String, Object?> _manifest({
  required String version,
  required bool withProfile,
}) => {
  ..._fixture('manifest.json'),
  'schemaVersion': 2,
  'id': 'org.example.school',
  'version': version,
  'hostRange': '>=1.20.0 <2.0.0',
  'contributes': [
    if (withProfile) {'slot': 'school.profile', 'profile': _profile()},
    {
      'slot': 'ui.page',
      'id': 'home',
      'flow': 'loginAndFetch',
      'view': 'timetable',
    },
  ],
};

Future<PluginPackage> _package({
  required String version,
  required bool withProfile,
}) async => PluginPackage.fromSources(
  manifest: _manifest(version: version, withProfile: withProfile),
  flows: _fixture('flows.json'),
  views: _fixture('views.json'),
);

Future<ResolvedPluginCandidate> _candidate(PluginPackage package) async {
  final key = await PublisherKeyPair.generate();
  final ref = package.version;
  final base =
      'https://raw.githubusercontent.com/example/plugins/$ref/plugins/school/';
  return ResolvedPluginCandidate(
    source: parsePluginSourceUrl(
      'https://github.com/example/plugins/tree/$ref/plugins/school',
    ),
    descriptorUri: Uri.parse('${base}gridnova-release.json'),
    artifactUri: Uri.parse('${base}dist/school.gnplugin'),
    package: package,
    signature: await key.sign(package),
    publisher: PublisherDescriptor.fromKey(key.publicKey),
  );
}

void main() {
  test('学校档案随插件安装、停用、更新和卸载注册或清理', () async {
    final root = await Directory.systemTemp.createTemp('school_profile_');
    addTearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });
    final registry = SchoolProfileRegistry();
    final service = PluginStoreService(
      rootDirectory: root,
      schoolProfileRegistry: registry,
    );

    final installed = await service.installOrUpdate(
      await _candidate(await _package(version: '0.1.0', withProfile: true)),
      userApproved: true,
    );
    expect(installed.activeVersion, '0.1.0');
    expect(registry.byId('example')?.name, 'Example University');
    expect(registry.forPlugin('org.example.school')?.id, 'example');

    await service.setEnabled('org.example.school', false);
    expect(registry.forPlugin('org.example.school'), isNull);
    expect(registry.all, isEmpty);

    await service.setEnabled('org.example.school', true);
    expect(registry.forPlugin('org.example.school')?.id, 'example');

    await service.installOrUpdate(
      await _candidate(await _package(version: '0.2.0', withProfile: false)),
      userApproved: true,
    );
    expect(registry.forPlugin('org.example.school'), isNull);

    await service.uninstall('org.example.school');
    expect(registry.all, isEmpty);
  });
}
