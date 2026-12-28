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
  'id': 'org.demo.filter',
  'name': '过滤演示',
  'description': 'filter_list',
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

Map<String, Object?> _views() => {
  'schemaVersion': 2,
  'pages': {
    'home': {
      'title': '过滤',
      'actions': {'run': 'run'},
      'root': {'type': 'styledText', 'value': 'ok'},
    },
  },
};

final _grades = [
  {'courseName': 'A', 'passed': true, 'courseType': '必修'},
  {'courseName': 'B', 'passed': false, 'courseType': '必修'},
  {'courseName': 'C', 'passed': true, 'courseType': '限选'},
  {'courseName': 'D', 'passed': false},
];

void main() {
  test('filter_list 支持 equals 与 contains 过滤并保持原对象', () async {
    final flows = {
      'schemaVersion': 2,
      'flows': {
        'preview': {
          'id': 'preview',
          'steps': [
            {'id': 's', 'op': 'set', 'value': 'ok', 'saveAs': 'status'},
          ],
        },
        'run': {
          'id': 'run',
          'steps': [
            {
              'id': 'f1',
              'op': 'filter_list',
              'input': 'grades',
              'field': 'passed',
              'equals': false,
              'saveAs': 'failed',
            },
            {
              'id': 'f2',
              'op': 'filter_list',
              'input': 'grades',
              'field': 'courseType',
              'contains': '必修',
              'saveAs': 'required',
            },
            {
              'id': 'c',
              'op': 'count_list',
              'input': 'failed',
              'saveAs': 'failedCount',
              'saveNonEmptyAs': 'hasFailed',
            },
            {'id': 'e1', 'op': 'emit', 'input': 'failed', 'saveAs': 'failed'},
            {
              'id': 'e2',
              'op': 'emit',
              'input': 'required',
              'saveAs': 'required',
            },
            {
              'id': 'e3',
              'op': 'emit',
              'input': 'failedCount',
              'saveAs': 'failedCount',
            },
            {
              'id': 'e4',
              'op': 'emit',
              'input': 'hasFailed',
              'saveAs': 'hasFailed',
            },
          ],
        },
      },
    };
    final plugin = ExternalPlugin.fromJson(
      manifestSource: jsonEncode(_manifest()),
      flowsSource: jsonEncode(flows),
      viewsSource: jsonEncode(_views()),
    );
    final out = await plugin.runFlow(
      'run',
      broker: HostBroker(
        transport: _NoTransport(),
        grants: {
          plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
        },
      ),
      prompts: (_) async => {},
      initialVars: {'grades': _grades},
    );
    final failed = (out['failed']! as List).cast<Map>();
    expect(failed.map((row) => row['courseName']), ['B', 'D']);
    final required = (out['required']! as List).cast<Map>();
    expect(required.map((row) => row['courseName']), ['A', 'B']);
    expect(out['failedCount'], 2);
    expect(out['hasFailed'], isTrue);
  });

  test('filter_list 缺少 equals 与 contains 在解析期拒绝', () {
    final flows = {
      'schemaVersion': 2,
      'flows': {
        'preview': {
          'id': 'preview',
          'steps': [
            {'id': 's', 'op': 'set', 'value': 'ok', 'saveAs': 'status'},
          ],
        },
        'run': {
          'id': 'run',
          'steps': [
            {
              'id': 'f',
              'op': 'filter_list',
              'input': 'grades',
              'field': 'passed',
              'saveAs': 'failed',
            },
          ],
        },
      },
    };
    expect(
      () => ExternalPlugin.fromJson(
        manifestSource: jsonEncode(_manifest()),
        flowsSource: jsonEncode(flows),
        viewsSource: jsonEncode(_views()),
      ),
      throwsA(isA<PluginFailure>()),
    );
  });
}
