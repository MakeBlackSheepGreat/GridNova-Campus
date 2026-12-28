import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_storage.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

class _NoopTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) =>
      throw StateError('no network in storage test');
}

Matcher _failure(String code) =>
    throwsA(isA<PluginFailure>().having((e) => e.code, 'code', code));

void main() {
  test('内存/文件插件存储按插件隔离、可持久化并可删除', () async {
    final root = await Directory.systemTemp.createTemp('plugin_storage_');
    addTearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });
    final memory = MemoryPluginStorage();
    await memory.write('org.demo.a', 'count', 3);
    expect(await memory.read('org.demo.a', 'count'), 3);
    expect(await memory.read('org.demo.b', 'count'), isNull);
    await memory.remove('org.demo.a', 'count');
    expect(await memory.read('org.demo.a', 'count'), isNull);
    final file = FilePluginStorage(root);
    await file.write('org.demo.a', 'profile', {'name': '测试', 'lucky': 7});
    final reopened = FilePluginStorage(root);
    expect(await reopened.read('org.demo.a', 'profile'), {
      'name': '测试',
      'lucky': 7,
    });
    expect(await reopened.read('org.demo.b', 'profile'), isNull);
    await reopened.remove('org.demo.a', 'profile');
    expect(await reopened.read('org.demo.a', 'profile'), isNull);
  });

  test('AppState 在同一应用生命周期内复用宿主会话传输（各插件 Cookie 仍按 sessionKey 隔离）', () {
    final state = AppState();
    addTearDown(state.dispose);
    expect(
      identical(state.pluginSessionTransport, state.pluginSessionTransport),
      isTrue,
    );
  });

  test('HostBroker 仅向已授权插件开放 storage.plugin 并校验键名', () async {
    final storage = MemoryPluginStorage();
    await storage.write('org.demo.storage', 'ready', true);
    final brokerDenied = HostBroker(
      transport: _NoopTransport(),
      grants: {},
      storage: storage,
    );
    await expectLater(
      brokerDenied.storageRead('org.demo.storage', 'ready'),
      _failure('PERMISSION_DENIED'),
    );
    final broker = HostBroker(
      transport: _NoopTransport(),
      grants: {
        'org.demo.storage': PluginGrant.fromApproved(
          PluginCapability.storagePlugin,
          const [],
        ),
      },
      storage: storage,
    );
    expect(await broker.storageRead('org.demo.storage', 'ready'), isTrue);
    await expectLater(
      broker.storageRead('org.demo.storage', '../bad'),
      _failure('STORAGE_KEY_INVALID'),
    );
    await expectLater(
      broker.storageRead('org.other.plugin', 'ready'),
      _failure('PERMISSION_DENIED'),
    );
    expect(broker.trace.any((e) => e['type'] == 'storage_read'), isTrue);
  });

  test(
    'flow v2 storage_write/storage_read/storage_remove 经同一插件命名空间工作',
    () async {
      final manifest = {
        'schemaVersion': 2,
        'id': 'org.demo.storage',
        'name': '存储演示',
        'description': 'storage flow',
        'functionType': 'page',
        'category': 'tools',
        'version': '0.1.0',
        'hostRange': '>=1.0.0 <2.0.0',
        'license': 'MIT',
        'permissions': [
          {'capability': 'storage.plugin', 'origins': <Object?>[]},
        ],
        'dependencies': <Object?>[],
        'entry': {'flows': 'flows.json', 'views': 'views.json'},
        'contributes': [
          {'slot': 'ui.page', 'flow': 'preview', 'view': 'home'},
        ],
      };
      final flows = {
        'schemaVersion': 2,
        'flows': {
          'preview': {
            'id': 'preview',
            'steps': [
              {'id': 'seed', 'op': 'set', 'value': 'ready', 'saveAs': 'status'},
            ],
          },
          'save': {
            'id': 'save',
            'steps': [
              {'id': 'v', 'op': 'set', 'value': 'persisted', 'saveAs': 'value'},
              {
                'id': 'w',
                'op': 'storage_write',
                'key': 'lastValue',
                'input': 'value',
              },
              {
                'id': 'r',
                'op': 'storage_read',
                'key': 'lastValue',
                'saveAs': 'readBack',
              },
              {'id': 'e', 'op': 'emit', 'input': 'readBack', 'saveAs': 'shown'},
            ],
          },
          'clear': {
            'id': 'clear',
            'steps': [
              {'id': 'd', 'op': 'storage_remove', 'key': 'lastValue'},
            ],
          },
        },
      };
      final views = {
        'schemaVersion': 2,
        'pages': {
          'home': {
            'title': '存储',
            'actions': {'save': 'save', 'clear': 'clear'},
            'root': {'type': 'styledText', 'value': 'ok'},
          },
        },
      };
      final plugin = ExternalPlugin.fromJson(
        manifestSource: jsonEncode(manifest),
        flowsSource: jsonEncode(flows),
        viewsSource: jsonEncode(views),
      );
      final storage = MemoryPluginStorage();
      final broker = HostBroker(
        transport: _NoopTransport(),
        grants: {
          plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
        },
        storage: storage,
      );
      final out = await plugin.runFlow(
        'save',
        broker: broker,
        prompts: (_) async => throw StateError('unused'),
      );
      expect(out['shown'], 'persisted');
      expect(await storage.read('org.demo.storage', 'lastValue'), 'persisted');
      await plugin.runFlow(
        'clear',
        broker: broker,
        prompts: (_) async => throw StateError('unused'),
      );
      expect(await storage.read('org.demo.storage', 'lastValue'), isNull);
      final noStorageBroker = HostBroker(
        transport: _NoopTransport(),
        grants: {
          plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
        },
      );
      await expectLater(
        plugin.runFlow(
          'save',
          broker: noStorageBroker,
          prompts: (_) async => throw StateError('unused'),
        ),
        _failure('STORAGE_UNAVAILABLE'),
      );
    },
  );
}
