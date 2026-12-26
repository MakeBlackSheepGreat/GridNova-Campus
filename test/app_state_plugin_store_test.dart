import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_data_paths.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_package.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_signing.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_source.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

const _fixtureDir = 'prototypes/p1_runtime/fixtures/demo_school';

Map<String, Object?> _fixture(String name) =>
    (jsonDecode(File('$_fixtureDir/$name').readAsStringSync()) as Map)
        .cast<String, Object?>();

Future<ResolvedPluginCandidate> _candidate(PublisherKeyPair key) async {
  final manifest = {
    ..._fixture('manifest.json'),
    'id': 'org.demo.appstate',
    'version': '0.1.0',
    'hostRange': '>=1.0.0 <2.0.0',
    'dependencies': <Object?>[],
  };
  final package = PluginPackage.fromSources(
    manifest: manifest,
    flows: _fixture('flows.json'),
    views: _fixture('views.json'),
  );
  final source = parsePluginSourceUrl(
    'https://github.com/demo/plugins/tree/0.1.0/plugins/demo',
  );
  final base =
      'https://raw.githubusercontent.com/demo/plugins/0.1.0/plugins/demo/';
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
  late Directory otherRoot;
  late PublisherKeyPair key;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('gridnova_appstate_store_');
    otherRoot = await Directory.systemTemp.createTemp(
      'gridnova_appstate_store_other_',
    );
    key = await PublisherKeyPair.generate();
  });

  tearDown(() async {
    for (final dir in [root, otherRoot]) {
      if (await dir.exists()) await dir.delete(recursive: true);
    }
  });

  test('同一数据目录复用同一个 PluginStoreService 实例', () async {
    final state = AppState(
      vault: Vault(directory: root, keyStore: InMemoryKeyStore()),
    );
    addTearDown(state.dispose);

    final first = state.pluginStore;
    expect(first, isNotNull);
    expect(identical(first, state.pluginStore), isTrue);
    expect(
      first!.rootDirectory.path,
      '${root.path}${Platform.pathSeparator}plugin_store',
    );
    expect(
      first.pluginStateDirectory?.path,
      PluginDataPaths.pluginStateDirectory(root).path,
    );
  });

  test('安装后的 revision 落在 getter 返回的同一实例上', () async {
    final state = AppState(
      vault: Vault(directory: root, keyStore: InMemoryKeyStore()),
    );
    addTearDown(state.dispose);

    final store = state.pluginStore!;
    var revisionBumps = 0;
    void onChange() => revisionBumps++;
    store.revision.addListener(onChange);

    await store.installOrUpdate(await _candidate(key), userApproved: true);
    expect(revisionBumps, greaterThan(0));
    expect(identical(state.pluginStore!.revision, store.revision), isTrue);
    expect(identical(state.pluginStore, store), isTrue);
    expect(
      (await state.pluginStore!.listInstalled()).single.pluginId,
      'org.demo.appstate',
    );

    store.revision.removeListener(onChange);
  });

  test('不同数据目录各自持有独立实例，dispose 后重开得到新实例', () async {
    final state = AppState(
      vault: Vault(directory: root, keyStore: InMemoryKeyStore()),
    );
    final other = AppState(
      vault: Vault(directory: otherRoot, keyStore: InMemoryKeyStore()),
    );
    addTearDown(other.dispose);

    final store = state.pluginStore!;
    final otherStore = other.pluginStore!;
    expect(identical(store, otherStore), isFalse);
    expect(store.rootDirectory.path, isNot(otherStore.rootDirectory.path));

    state.dispose();
    final reopened = AppState(
      vault: Vault(directory: root, keyStore: InMemoryKeyStore()),
    );
    addTearDown(reopened.dispose);
    expect(identical(reopened.pluginStore, store), isFalse);
    expect(identical(reopened.pluginStore, reopened.pluginStore), isTrue);
  });
}
