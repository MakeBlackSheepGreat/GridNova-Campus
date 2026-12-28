import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/agent/external_agent_tools.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) =>
      throw StateError('unused');
}

void main() {
  test('manifest v2 ai.tool 可声明只读 flow 工具并接收参数', () async {
    final manifest = {
      'schemaVersion': 2,
      'id': 'org.demo.tool',
      'name': '只读工具演示',
      'description': 'read only tool',
      'functionType': 'page',
      'category': 'tools',
      'version': '0.1.0',
      'hostRange': '>=1.0.0 <2.0.0',
      'license': 'MIT',
      'permissions': <Object?>[],
      'dependencies': <Object?>[],
      'entry': {'flows': 'flows.json', 'views': 'views.json'},
      'contributes': [
        {
          'slot': 'ai.tool',
          'flow': 'lookup',
          'view': 'home',
          'id': 'demo.lookup',
          'label': '只读查询',
          'description': '按 query 返回只读结果',
          'inputSchema': {
            'type': 'object',
            'properties': {
              'query': {'type': 'string'},
            },
          },
        },
      ],
    };
    final flows = {
      'schemaVersion': 2,
      'flows': {
        'lookup': {
          'id': 'lookup',
          'steps': [
            {'id': 'e', 'op': 'emit', 'input': 'query', 'saveAs': 'result'},
          ],
        },
      },
    };
    final views = {
      'schemaVersion': 2,
      'pages': {
        'home': {
          'title': '只读工具',
          'root': {'type': 'styledText', 'value': 'ok'},
        },
      },
    };
    final plugin = ExternalPlugin.fromJson(
      manifestSource: jsonEncode(manifest),
      flowsSource: jsonEncode(flows),
      viewsSource: jsonEncode(views),
    );
    final contribution = plugin.manifest.contributes.single;
    final tool = ExternalAgentTool(
      plugin: plugin,
      contribution: contribution,
      brokerFactory: () => HostBroker(
        transport: _NoTransport(),
        grants: {
          plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
        },
      ),
    );
    expect(tool.definition.name, 'demo.lookup');
    expect(tool.definition.description, '按 query 返回只读结果');
    expect(tool.definition.inputSchema['type'], 'object');
    expect(tool.definition.mutatesState, isFalse);
    expect(await tool.call({'query': 'hello'}), {'result': 'hello'});
  });
}
