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
  test('gpa_projection 使用当前 gpa/学分和用户输入计算试算结果', () async {
    final manifest = {
      'schemaVersion': 2,
      'id': 'org.demo.gpa',
      'name': '试算演示',
      'description': 'gpa',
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
    };
    final flows = {
      'schemaVersion': 2,
      'flows': {
        'preview': {
          'id': 'preview',
          'steps': [
            {'id': 's', 'op': 'set', 'value': 'ok', 'saveAs': 'status'},
          ],
        },
        'trial': {
          'id': 'trial',
          'steps': [
            {
              'id': 'ask',
              'op': 'prompt',
              'fields': [
                {
                  'name': 'targetGpa',
                  'label': '目标绩点',
                  'kind': 'text',
                  'secret': false,
                },
                {
                  'name': 'projectedCredits',
                  'label': '预计学分',
                  'kind': 'text',
                  'secret': false,
                },
                {
                  'name': 'projectedScore',
                  'label': '预计分数',
                  'kind': 'text',
                  'secret': false,
                },
              ],
            },
            {
              'id': 'calc',
              'op': 'gpa_projection',
              'currentGpa': 'gpa',
              'currentCredits': 'totalCredit',
              'targetGpa': 'targetGpa',
              'projectedCredits': 'projectedCredits',
              'projectedScore': 'projectedScore',
              'saveProjectedAs': 'projectedGpa',
              'saveRequiredAs': 'requiredScore',
              'saveReachableAs': 'reachable',
            },
            {
              'id': 'p',
              'op': 'emit',
              'input': 'projectedGpa',
              'saveAs': 'trialProjected',
            },
            {
              'id': 'r',
              'op': 'emit',
              'input': 'requiredScore',
              'saveAs': 'trialRequired',
            },
            {
              'id': 'ok',
              'op': 'emit',
              'input': 'reachable',
              'saveAs': 'trialReachable',
            },
          ],
        },
      },
    };
    final views = {
      'schemaVersion': 2,
      'pages': {
        'home': {
          'title': '试算',
          'actions': {'trial': 'trial'},
          'root': {'type': 'styledText', 'value': 'ok'},
        },
      },
    };
    final plugin = ExternalPlugin.fromJson(
      manifestSource: jsonEncode(manifest),
      flowsSource: jsonEncode(flows),
      viewsSource: jsonEncode(views),
    );
    final out = await plugin.runFlow(
      'trial',
      broker: HostBroker(
        transport: _NoTransport(),
        grants: {
          plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
        },
      ),
      prompts: (_) async => {
        'targetGpa': '3.5',
        'projectedCredits': '2',
        'projectedScore': '90',
      },
      initialVars: const {'gpa': 0.0, 'totalCredit': 0.0},
    );
    expect(out['trialProjected'], '4.00');
    expect(out['trialRequired'], '85.0');
    expect(out['trialReachable'], '可达');

    Future<Map<String, Object?>> run(
      Map<String, String> input, {
      double gpa = 0,
      double credits = 0,
    }) => plugin.runFlow(
      'trial',
      broker: HostBroker(
        transport: _NoTransport(),
        grants: {
          plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
        },
      ),
      prompts: (_) async => input,
      initialVars: {'gpa': gpa, 'totalCredit': credits},
    );

    final low = await run(
      {'targetGpa': '4.5', 'projectedCredits': '2', 'projectedScore': '50'},
      gpa: 4.0,
      credits: 20,
    );
    expect(low['trialProjected'], '3.64');
    expect(low['trialRequired'], '不可达');
    expect(low['trialReachable'], '不可达');

    await expectLater(
      run({
        'targetGpa': '3.5',
        'projectedCredits': '2',
        'projectedScore': '101',
      }),
      throwsA(
        isA<PluginFailure>().having(
          (e) => e.code,
          'code',
          'FLOW_INPUT_INVALID',
        ),
      ),
    );
  });
}
