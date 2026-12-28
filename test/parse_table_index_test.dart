import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) =>
      throw StateError('unused');
}

void main() {
  test('parse_table tableIndex 从同选择器命中的多张表中取指定表', () async {
    final plugin = ExternalPlugin.fromJson(
      manifestSource: jsonEncode({
        'schemaVersion': 2,
        'id': 'org.demo.tables',
        'name': '表格演示',
        'description': 'parse_table index',
        'functionType': 'page',
        'category': 'tools',
        'version': '0.1.0',
        'hostRange': '>=1.0.0 <2.0.0',
        'license': 'MIT',
        'permissions': <Object?>[],
        'dependencies': <Object?>[],
        'entry': {'flows': 'flows.json', 'views': 'views.json'},
        'contributes': [
          {'slot': 'ui.page', 'flow': 'preview', 'view': 'home'},
        ],
      }),
      flowsSource: jsonEncode({
        'schemaVersion': 2,
        'flows': {
          'preview': {
            'id': 'preview',
            'steps': [
              {
                'id': 'first',
                'op': 'parse_table',
                'input': 'html',
                'tableSelector': 'table.item',
                'tableIndex': 0,
                'columns': {'name': '课程'},
                'saveAs': 'first',
              },
              {
                'id': 'second',
                'op': 'parse_table',
                'input': 'html',
                'tableSelector': 'table.item',
                'tableIndex': 1,
                'columns': {'name': '课程'},
                'saveAs': 'second',
              },
            ],
          },
        },
      }),
      viewsSource: jsonEncode({
        'schemaVersion': 2,
        'pages': {
          'home': {
            'title': '表格',
            'root': {'type': 'styledText', 'value': 'ok'},
          },
        },
      }),
    );
    final out = await plugin.runFlow(
      'preview',
      broker: HostBroker(
        transport: _NoTransport(),
        grants: {
          plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
        },
      ),
      prompts: (_) async => {},
      initialVars: const {
        'html':
            '<table class="item"><thead><tr><th>课程</th></tr></thead>'
            '<tbody><tr><td>甲</td></tr></tbody></table>'
            '<table class="item"><thead><tr><th>课程</th></tr></thead>'
            '<tbody><tr><td>乙</td></tr></tbody></table>',
      },
    );
    expect(out['first'], [
      {'name': '甲'},
    ]);
    expect(out['second'], [
      {'name': '乙'},
    ]);
  });
}
