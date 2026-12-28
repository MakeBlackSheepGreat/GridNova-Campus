import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_storage.dart';
import 'package:gridnova_campus/ui/external_plugin_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

/// 首读抛错、之后返回固定值的存储：模拟「页面 onLoad 第一次加载失败、重试
/// 恢复」的真实时序，用来核对失败提示与重试入口都会收敛。
class _FlakyStorage implements PluginStorage {
  _FlakyStorage(this.value);

  final Object? value;
  int probeReads = 0;

  @override
  Future<Object?> read(String pluginId, String key) async {
    if (key != 'probe') return null;
    probeReads++;
    if (probeReads == 1) {
      throw const PluginFailure('STORAGE_READ_FAILED', '读取插件数据失败');
    }
    return value;
  }

  @override
  Future<void> write(String pluginId, String key, Object? value) async {}

  @override
  Future<void> remove(String pluginId, String key) async {}
}

ExternalPlugin _probePlugin() {
  final manifest = {
    'schemaVersion': 2,
    'id': 'org.demo.onload.surface',
    'name': 'onLoad 失败面',
    'description': 'onLoad 失败提示回归',
    'functionType': 'page',
    'category': 'tools',
    'version': '0.1.0',
    'hostRange': '>=1.6.0 <2.0.0',
    'license': 'MIT',
    'permissions': [
      {'capability': 'storage.plugin', 'origins': <Object?>[]},
    ],
    'dependencies': <Object?>[],
    'entry': {'flows': 'flows.json', 'views': 'views.json'},
    'contributes': [
      {'slot': 'ui.page', 'flow': 'load', 'view': 'probe'},
    ],
  };
  final flows = {
    'schemaVersion': 2,
    'flows': {
      'load': {
        'id': 'load',
        'steps': [
          {
            'id': 'r',
            'op': 'storage_read',
            'key': 'probe',
            'saveAs': 'probeValue',
          },
          {
            'id': 'e',
            'op': 'emit',
            'input': 'probeValue',
            'saveAs': 'probeValue',
          },
        ],
      },
    },
  };
  final views = {
    'schemaVersion': 2,
    'pages': {
      'probe': {
        'title': '探针',
        'onLoad': 'load',
        'actions': {'load': 'load'},
        'root': {
          'type': 'column',
          'children': [
            {'type': 'styledText', 'value': '值 {{probeValue}}'},
            {
              'type': 'collection',
              'id': 'rows',
              'bind': 'missingRows',
              'titleField': 'name',
              'emptyText': '暂无数据',
              'item': {'type': 'styledText', 'value': '{{name}}'},
            },
          ],
        },
      },
    },
  };
  return ExternalPlugin.fromJson(
    manifestSource: jsonEncode(manifest),
    flowsSource: jsonEncode(flows),
    viewsSource: jsonEncode(views),
  );
}

Future<void> _pump(WidgetTester tester, PluginStorage storage) async {
  final plugin = _probePlugin();
  final state = AppState();
  addTearDown(state.dispose);
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: state,
      child: MaterialApp(
        home: ExternalPluginPage(
          pluginId: plugin.manifest.id,
          viewId: 'probe',
          pluginOverride: plugin,
          grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
          storageOverride: storage,
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('onLoad 失败在页面给出可读错误与重试入口', (tester) async {
    final storage = _FlakyStorage('ready');
    await _pump(tester, storage);

    expect(find.textContaining('页面数据加载失败'), findsOneWidget);
    expect(find.textContaining('STORAGE_READ_FAILED'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('点击重试后 onLoad 重新执行并撤掉失败提示', (tester) async {
    final storage = _FlakyStorage('ready');
    await _pump(tester, storage);
    expect(storage.probeReads, 1);

    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();

    expect(storage.probeReads, 2);
    expect(find.textContaining('页面数据加载失败'), findsNothing);
    expect(find.text('值 ready'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('onLoad 成功时不出现失败提示', (tester) async {
    final storage = MemoryPluginStorage();
    await storage.write('org.demo.onload.surface', 'probe', 'ready');
    await _pump(tester, storage);

    expect(find.textContaining('页面数据加载失败'), findsNothing);
    expect(find.text('值 ready'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
