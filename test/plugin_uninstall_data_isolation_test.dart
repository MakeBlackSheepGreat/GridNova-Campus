import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_store_service.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_background_scheduler.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_background_tasks.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_data_paths.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_storage.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_package.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_signing.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_source.dart';

const _fixtureDir = 'prototypes/p1_runtime/fixtures/demo_school';

Map<String, Object?> _fixture(String name) =>
    (jsonDecode(File('$_fixtureDir/$name').readAsStringSync()) as Map)
        .cast<String, Object?>();

Future<ResolvedPluginCandidate> _candidate(
  PublisherKeyPair key,
  String pluginId,
) async {
  final manifest = {
    ..._fixture('manifest.json'),
    'id': pluginId,
    'version': '0.1.0',
    'hostRange': '>=1.0.0 <2.0.0',
    'dependencies': const <Object?>[],
  };
  final package = PluginPackage.fromSources(
    manifest: manifest,
    flows: _fixture('flows.json'),
    views: _fixture('views.json'),
  );
  final source = parsePluginSourceUrl(
    'https://github.com/demo/plugins/tree/0.1.0/plugins/$pluginId',
  );
  final base =
      'https://raw.githubusercontent.com/demo/plugins/0.1.0/plugins/$pluginId/';
  return ResolvedPluginCandidate(
    source: source,
    descriptorUri: Uri.parse('${base}gridnova-release.json'),
    artifactUri: Uri.parse('${base}dist/demo.gnplugin'),
    package: package,
    signature: await key.sign(package),
    publisher: PublisherDescriptor.fromKey(key.publicKey),
  );
}

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) =>
      throw StateError('unused');
}

void main() {
  late Directory dataDir;
  late PublisherKeyPair key;
  late PluginStoreService service;
  late FilePluginStorage storage;

  const selected = 'org.demo.iso.alpha';
  const other = 'org.demo.iso.beta';

  setUp(() async {
    dataDir = await Directory.systemTemp.createTemp('gridnova_uninstall_iso_');
    key = await PublisherKeyPair.generate();
    service = PluginStoreService(
      rootDirectory: Directory(
        '${dataDir.path}${Platform.pathSeparator}plugin_store',
      ),
      pluginStateDirectory: PluginDataPaths.pluginStateDirectory(dataDir),
    );
    storage = FilePluginStorage(PluginDataPaths.pluginStateDirectory(dataDir));
  });

  tearDown(() async {
    service.close();
    if (await dataDir.exists()) await dataDir.delete(recursive: true);
  });

  test('清除数据卸载只删目标插件命名空间，旧库与其他插件状态逐字节保留', () async {
    await service.installOrUpdate(
      await _candidate(key, selected),
      userApproved: true,
    );
    await service.installOrUpdate(
      await _candidate(key, other),
      userApproved: true,
    );
    await storage.write(selected, 'remember', {'owner': 'alpha'});
    await storage.write(other, 'remember', {'owner': 'beta'});

    final hostFiles = <File>[
      File('${dataDir.path}${Platform.pathSeparator}vault.sbk')
        ..writeAsBytesSync(const [1, 2, 3, 4]),
      File('${dataDir.path}${Platform.pathSeparator}plugin_sessions.sbk')
        ..writeAsBytesSync(const [5, 6, 7]),
      File(
          '${dataDir.path}${Platform.pathSeparator}plugin_tasks'
          '${Platform.pathSeparator}notes.txt',
        )
        ..createSync(recursive: true)
        ..writeAsStringSync('keep'),
    ];
    final before = {
      for (final file in hostFiles) file.path: file.readAsBytesSync(),
    };

    Directory marketData(String pluginId) => Directory(
      '${service.rootDirectory.path}${Platform.pathSeparator}marketplace'
      '${Platform.pathSeparator}data${Platform.pathSeparator}$pluginId',
    );
    final selectedData = marketData(selected)..createSync(recursive: true);
    File('${selectedData.path}/legacy.json').writeAsStringSync('{}');
    final otherData = marketData(other)..createSync(recursive: true);
    File('${otherData.path}/legacy.json').writeAsStringSync('{}');

    await service.uninstall(selected, purgeData: true);

    expect(
      Directory(
        '${PluginDataPaths.pluginStateDirectory(dataDir).path}'
        '${Platform.pathSeparator}$selected',
      ).existsSync(),
      isFalse,
    );
    expect(selectedData.existsSync(), isFalse);
    expect(await storage.read(other, 'remember'), {'owner': 'beta'});
    expect(
      Directory(
        '${dataDir.path}${Platform.pathSeparator}plugin_store'
        '${Platform.pathSeparator}marketplace${Platform.pathSeparator}packages'
        '${Platform.pathSeparator}$selected',
      ).existsSync(),
      isFalse,
    );
    expect(otherData.existsSync(), isTrue);
    for (final entry in before.entries) {
      expect(File(entry.key).readAsBytesSync(), entry.value);
    }
    expect(
      Directory(
        '${PluginDataPaths.pluginStateDirectory(dataDir).path}'
        '${Platform.pathSeparator}${PluginDataPaths.quarantineDirectoryName}',
      ).existsSync(),
      isFalse,
    );
    expect(
      Directory(
        '${dataDir.path}${Platform.pathSeparator}plugin_store'
        '${Platform.pathSeparator}marketplace${Platform.pathSeparator}data'
        '${Platform.pathSeparator}${PluginDataPaths.quarantineDirectoryName}',
      ).existsSync(),
      isFalse,
    );
    expect(await service.listInstalled(), hasLength(1));
    expect((await service.listInstalled()).single.pluginId, other);
  });

  test('保留数据卸载后重装仍读回原插件状态', () async {
    await service.installOrUpdate(
      await _candidate(key, selected),
      userApproved: true,
    );
    await storage.write(selected, 'remember', {'owner': 'alpha'});

    await service.uninstall(selected);

    expect(await storage.read(selected, 'remember'), {'owner': 'alpha'});
    await service.installOrUpdate(
      await _candidate(key, selected),
      userApproved: true,
    );
    expect(await storage.read(selected, 'remember'), {'owner': 'alpha'});
  });

  test('卸载只撤回目标插件授权并只清理目标插件后台任务记录', () async {
    await service.installOrUpdate(
      await _candidate(key, selected),
      userApproved: true,
    );
    await service.installOrUpdate(
      await _candidate(key, other),
      userApproved: true,
    );
    final selectedPermissions = (await service.describeInstalled(
      selected,
    )).manifest.permissions;
    final otherPermissions = (await service.describeInstalled(
      other,
    )).manifest.permissions;
    await service.consentStore.rememberInstallConsent(
      pluginId: selected,
      permissions: selectedPermissions,
    );
    await service.consentStore.rememberInstallConsent(
      pluginId: other,
      permissions: otherPermissions,
    );

    final scheduler = PluginBackgroundScheduler(
      storeProvider: () => service,
      transport: _NoTransport(),
      dataDirProvider: () => dataDir,
      tickInterval: const Duration(days: 1),
    );
    PluginBackgroundTaskState task(String pluginId) =>
        PluginBackgroundTaskState(
          pluginId: pluginId,
          taskId: 'light',
          flowId: 'sync',
          phase: PluginBackgroundTaskPhase.succeeded,
          totalSteps: 1,
          completedSteps: 1,
        );
    await scheduler.taskRegistry.write(task(selected));
    await scheduler.taskRegistry.write(task(other));

    await service.uninstall(selected, purgeData: true);
    await scheduler.pruneTasksForInstalled();

    expect(
      await service.consentStore.hasRuntimeAuthorization(
        pluginId: selected,
        permissions: selectedPermissions,
      ),
      isFalse,
    );
    expect(
      await service.consentStore.hasRuntimeAuthorization(
        pluginId: other,
        permissions: otherPermissions,
      ),
      isTrue,
    );
    final tasks = await scheduler.taskRegistry.list();
    expect(tasks.map((entry) => entry.pluginId), [other]);
  });
}
