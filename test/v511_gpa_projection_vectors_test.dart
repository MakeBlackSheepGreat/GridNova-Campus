import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_manifest.dart';

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) =>
      throw StateError('unused');
}

ExternalPlugin _buildPlugin() {
  final manifest = {
    'schemaVersion': 2,
    'id': 'org.demo.gpa.vectors',
    'name': '试算向量演示',
    'description': 'v5.1.1 gpa projection vectors',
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
          {'id': 'status', 'op': 'set', 'value': 'ok', 'saveAs': 'status'},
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
            'id': 'emitProjected',
            'op': 'emit',
            'input': 'projectedGpa',
            'saveAs': 'trialProjected',
          },
          {
            'id': 'emitRequired',
            'op': 'emit',
            'input': 'requiredScore',
            'saveAs': 'trialRequired',
          },
          {
            'id': 'emitReachable',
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
        'title': '试算向量',
        'actions': {'trial': 'trial'},
        'root': {'type': 'styledText', 'value': 'ok'},
      },
    },
  };
  return ExternalPlugin.fromJson(
    manifestSource: jsonEncode(manifest),
    flowsSource: jsonEncode(flows),
    viewsSource: jsonEncode(views),
  );
}

Future<Map<String, Object>> _runTrial(
  ExternalPlugin plugin, {
  required double currentGpa,
  required double currentCredits,
  required String targetGpa,
  required String projectedCredits,
  required String projectedScore,
}) {
  return plugin.runFlow(
    'trial',
    broker: HostBroker(
      transport: _NoTransport(),
      grants: {
        plugin.manifest.id: PluginGrant.fromManifestApproved(
          plugin.manifest,
        ),
      },
    ),
    prompts: (_) async => {
      'targetGpa': targetGpa,
      'projectedCredits': projectedCredits,
      'projectedScore': projectedScore,
    },
    initialVars: {'gpa': currentGpa, 'totalCredit': currentCredits},
  );
}

void main() {
  final plugin = _buildPlugin();

  final vectors = [
    (
      name: '空累计 3.5/2/90',
      gpa: 0.0,
      credits: 0.0,
      target: '3.5',
      projectedCredits: '2',
      score: '90',
      projected: '4.00',
      required: '85.0',
      reachable: '可达',
    ),
    (
      name: '目标不可达 4.5',
      gpa: 4.0,
      credits: 20.0,
      target: '4.5',
      projectedCredits: '2',
      score: '50',
      projected: '3.64',
      required: '不可达',
      reachable: '不可达',
    ),
    (
      name: '60 分边界',
      gpa: 3.0,
      credits: 30.0,
      target: '3.0',
      projectedCredits: '2',
      score: '60',
      projected: '2.88',
      required: '80.0',
      reachable: '可达',
    ),
    (
      name: '满分 5.0 边界',
      gpa: 0.0,
      credits: 0.0,
      target: '5.0',
      projectedCredits: '1',
      score: '100',
      projected: '5.00',
      required: '100.0',
      reachable: '可达',
    ),
    (
      name: '所需分数下限 0',
      gpa: 5.0,
      credits: 10.0,
      target: '1.0',
      projectedCredits: '1',
      score: '100',
      projected: '5.00',
      required: '0.0',
      reachable: '可达',
    ),
    (
      name: '所需分数下限 60',
      gpa: 2.0,
      credits: 10.0,
      target: '1.9',
      projectedCredits: '1',
      score: '100',
      projected: '2.27',
      required: '60.0',
      reachable: '可达',
    ),
    (
      name: '预计分数低于 60 按 0 绩点',
      gpa: 0.0,
      credits: 0.0,
      target: '0.0',
      projectedCredits: '1',
      score: '59.9',
      projected: '0.00',
      required: '0.0',
      reachable: '可达',
    ),
  ];

  for (final vector in vectors) {
    test('v5.1.1 试算向量：${vector.name}', () async {
      final out = await _runTrial(
        plugin,
        currentGpa: vector.gpa,
        currentCredits: vector.credits,
        targetGpa: vector.target,
        projectedCredits: vector.projectedCredits,
        projectedScore: vector.score,
      );
      expect(out['trialProjected'], vector.projected);
      expect(out['trialRequired'], vector.required);
      expect(out['trialReachable'], vector.reachable);
    });
  }

  test('v5.1.1 试算向量：参数越界报 FLOW_INPUT_INVALID', () async {
    final invalidCases = [
      (target: '5.1', credits: '1', score: '90'),
      (target: '3.5', credits: '0', score: '90'),
      (target: '3.5', credits: '1', score: '100.1'),
    ];
    for (final invalid in invalidCases) {
      await expectLater(
        _runTrial(
          plugin,
          currentGpa: 0.0,
          currentCredits: 0.0,
          targetGpa: invalid.target,
          projectedCredits: invalid.credits,
          projectedScore: invalid.score,
        ),
        throwsA(
          isA<PluginFailure>().having(
            (failure) => failure.code,
            'code',
            'FLOW_INPUT_INVALID',
          ),
        ),
      );
    }
  });
}
