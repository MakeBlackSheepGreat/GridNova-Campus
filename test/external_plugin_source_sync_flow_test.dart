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

Map<String, Object?> _manifest() => {
  'schemaVersion': 2,
  'id': 'org.demo.sourcesync.registry',
  'name': '数据源流程登记',
  'description': 'sourceSync 流程登记回归',
  'functionType': 'page',
  'category': 'tools',
  'version': '0.1.0',
  'hostRange': '>=1.0.0 <2.0.0',
  'license': 'MIT',
  'permissions': <Object?>[],
  'dependencies': <Object?>[],
  'entry': {'flows': 'flows.json', 'views': 'views.json'},
  'contributes': [
    {'slot': 'ui.page', 'flow': 'refresh', 'view': 'home'},
  ],
};

Map<String, Object?> _views() => {
  'schemaVersion': 2,
  'pages': {
    'home': {
      'title': '成绩',
      'actions': {'refresh': 'refresh', 'aliasSync': 'aliasFlow'},
      'sourceSync': {
        'gradesSync': [
          {
            'action': 'syncJwglxtGrades',
            'sourceId': 'jwglxt',
            'enabledField': 'jwglxtEnabled',
          },
          {
            'action': 'aliasSync',
            'sourceId': 'alias',
            'enabledField': 'aliasEnabled',
          },
        ],
        'missingSync': [
          {
            'action': 'undeclaredFlow',
            'sourceId': 'missing',
            'enabledField': 'missingEnabled',
          },
        ],
      },
      'root': {
        'type': 'column',
        'children': [
          {'type': 'button', 'label': '同步成绩', 'action': 'gradesSync'},
        ],
      },
    },
  },
};

Map<String, Object?> _flows() => {
  'schemaVersion': 2,
  'flows': {
    'refresh': {
      'id': 'refresh',
      'steps': [
        {'id': 'ready', 'op': 'set', 'value': true, 'saveAs': 'ready'},
        {'id': 'emitReady', 'op': 'emit', 'input': 'ready', 'saveAs': 'ready'},
      ],
    },
    'syncJwglxtGrades': {
      'id': 'syncJwglxtGrades',
      'steps': [
        {'id': 'grades', 'op': 'set', 'value': 'grades', 'saveAs': 'synced'},
        {
          'id': 'emitGrades',
          'op': 'emit',
          'input': 'synced',
          'saveAs': 'synced',
        },
      ],
    },
    'aliasFlow': {
      'id': 'aliasFlow',
      'steps': [
        {'id': 'alias', 'op': 'set', 'value': 'alias', 'saveAs': 'aliasRan'},
        {
          'id': 'emitAlias',
          'op': 'emit',
          'input': 'aliasRan',
          'saveAs': 'aliasRan',
        },
      ],
    },
  },
};

ExternalPlugin _plugin() => ExternalPlugin.fromJson(
  manifestSource: jsonEncode(_manifest()),
  flowsSource: jsonEncode(_flows()),
  viewsSource: jsonEncode(_views()),
);

HostBroker _broker(ExternalPlugin plugin) => HostBroker(
  transport: _NoTransport(),
  grants: {
    plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
  },
);

void main() {
  test('sourceSync 数据源动作直接引用流程 id 时登记为可执行流程', () async {
    final plugin = _plugin();
    expect(plugin.hasFlow('syncJwglxtGrades'), isTrue);

    final out = await plugin.runFlow(
      'syncJwglxtGrades',
      broker: _broker(plugin),
      prompts: (_) async => const {},
    );
    expect(out['synced'], 'grades');
  });

  test('普通 actions 与 manifest 贡献流程仍按原规则登记', () async {
    final plugin = _plugin();
    expect(plugin.hasFlow('refresh'), isTrue);
    expect(plugin.hasFlow('aliasFlow'), isTrue);

    final out = await plugin.runFlow(
      'aliasFlow',
      broker: _broker(plugin),
      prompts: (_) async => const {},
    );
    expect(out['aliasRan'], 'alias');
  });

  test('sourceSync 引用 actions 键时不把键名当流程解析', () {
    final plugin = _plugin();
    expect(plugin.hasFlow('aliasSync'), isFalse);
    expect(plugin.hasFlow('undeclaredFlow'), isFalse);
  });

  test('未登记的流程 id 仍以 FLOW_NOT_FOUND 拒绝', () async {
    final plugin = _plugin();
    await expectLater(
      plugin.runFlow(
        'undeclaredFlow',
        broker: _broker(plugin),
        prompts: (_) async => const {},
      ),
      throwsA(
        isA<PluginFailure>().having((e) => e.code, 'code', 'FLOW_NOT_FOUND'),
      ),
    );
  });
}
