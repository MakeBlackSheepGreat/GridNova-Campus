import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

class _Transport implements NetworkTransport {
  @override
  Future<TransportResponse> send(
    TransportRequest request,
  ) async => const TransportResponse(
    status: 200,
    body:
        '{"data":{"list":[{"name":"高等数学","credit":"3.5","slot":"1-2节","time":"周一 1-2","weeks":"1-4周(双)"},{"name":"大学物理","credit":"4","slot":"3-4节","time":"周三 3-4","weeks":"1-3,5"}]}}',
  );
}

Future<Map<String, Object?>> _run(Object flowDoc) async {
  final manifest = {
    'schemaVersion': 1,
    'id': 'org.example.mapper',
    'name': 'Mapper',
    'version': '0.1.0',
    'hostRange': '>=1.0.0 <2.0.0',
    'license': 'MIT',
    'permissions': [
      {
        'capability': 'network.request',
        'origins': ['https://school.example'],
      },
    ],
    'dependencies': [],
    'entry': {'flows': 'f.json', 'views': 'v.json'},
    'contributes': [
      {'slot': 'ui.page', 'flow': 'main', 'view': 'home'},
    ],
  };
  final views = {
    'schemaVersion': 1,
    'pages': {
      'home': {
        'title': '结果',
        'root': {'type': 'text', 'value': 'ok'},
      },
    },
  };
  final plugin = ExternalPlugin.fromJson(
    manifestSource: jsonEncode(manifest),
    flowsSource: jsonEncode(flowDoc),
    viewsSource: jsonEncode(views),
  );
  final broker = HostBroker(
    transport: _Transport(),
    grants: {
      plugin.manifest.id: PluginGrant.allRequestedForFixture(plugin.manifest),
    },
  );
  final result = await plugin.runContribution(
    slot: 'ui.page',
    broker: broker,
    prompts: (_) async => const {},
  );
  return result.data;
}

void main() {
  test('flow v2 map_records 将 JSON 数组声明式映射为类型化记录并通过 emit 输出', () async {
    final flow = {
      'schemaVersion': 2,
      'flows': {
        'main': {
          'id': 'main',
          'steps': [
            {
              'id': 'get',
              'op': 'request',
              'method': 'GET',
              'url': 'https://school.example/list',
              'responseType': 'json',
              'saveAs': 'api',
            },
            {
              'id': 'semesterId',
              'op': 'set',
              'value': '2026-2027-1',
              'saveAs': 'semesterId',
            },
            {
              'id': 'map',
              'op': 'map_records',
              'input': 'api',
              'items': 'data.list',
              'saveAs': 'rows',
              'fields': {
                'courseName': {'path': 'name', 'type': 'string'},
                'semesterId': {'value': '{{semesterId}}', 'type': 'string'},
                'weeks': {'path': 'weeks', 'type': 'weeks'},
                'credit': {'path': 'credit', 'type': 'double'},
                'startSlot': {
                  'path': 'slot',
                  'regex': '^(\\d+)',
                  'group': 1,
                  'type': 'int',
                },
                'time': {'path': 'time', 'type': 'string'},
                'note': {'path': 'note', 'type': 'string', 'default': '无'},
              },
            },
            {'id': 'out', 'op': 'emit', 'input': 'rows', 'saveAs': 'rows'},
          ],
        },
      },
    };
    final out = await _run(flow);
    expect(out['rows'], [
      {
        'courseName': '高等数学',
        'semesterId': '2026-2027-1',
        'weeks': [2, 4],
        'credit': 3.5,
        'startSlot': 1,
        'time': '周一 1-2',
        'note': '无',
      },
      {
        'courseName': '大学物理',
        'semesterId': '2026-2027-1',
        'weeks': [1, 2, 3, 5],
        'credit': 4.0,
        'startSlot': 3,
        'time': '周三 3-4',
        'note': '无',
      },
    ]);
  });

  test('map_records 源不是数组时返回 FLOW_MAP_INVALID', () async {
    final flow = {
      'schemaVersion': 2,
      'flows': {
        'main': {
          'id': 'main',
          'steps': [
            {
              'id': 'get',
              'op': 'request',
              'method': 'GET',
              'url': 'https://school.example/list',
              'responseType': 'json',
              'saveAs': 'api',
            },
            {
              'id': 'semesterId',
              'op': 'set',
              'value': '2026-2027-1',
              'saveAs': 'semesterId',
            },
            {
              'id': 'map',
              'op': 'map_records',
              'input': 'api',
              'items': 'data',
              'saveAs': 'rows',
              'fields': {
                'x': {'path': 'a'},
              },
            },
          ],
        },
      },
    };
    await expectLater(
      _run(flow),
      throwsA(
        isA<PluginFailure>().having((e) => e.code, 'code', 'FLOW_MAP_INVALID'),
      ),
    );
  });

  test('map_records 空串在类型化字段上回退 default，空文本字段保留空串', () async {
    final flow = {
      'schemaVersion': 2,
      'flows': {
        'main': {
          'id': 'main',
          'steps': [
            {
              'id': 'seed',
              'op': 'set',
              'value': [
                {'semester': null, 'name': null, 'count': '2'},
                {'semester': '3', 'name': '线性代数', 'count': null},
                {'semester': '', 'name': '', 'count': ''},
              ],
              'saveAs': 'rows',
            },
            {
              'id': 'map',
              'op': 'map_records',
              'input': 'rows',
              'saveAs': 'mapped',
              'fields': {
                'semesterSort': {
                  'path': 'semester',
                  'type': 'int',
                  'default': 0,
                },
                'name': {'path': 'name', 'type': 'string', 'default': '未命名'},
                'count': {'path': 'count', 'type': 'int', 'default': 1},
              },
            },
            {'id': 'out', 'op': 'emit', 'input': 'mapped', 'saveAs': 'mapped'},
          ],
        },
      },
    };
    final out = await _run(flow);
    expect(out['mapped'], [
      {'semesterSort': 0, 'name': '未命名', 'count': 2},
      {'semesterSort': 3, 'name': '线性代数', 'count': 1},
      {'semesterSort': 0, 'name': '', 'count': 1},
    ]);
  });

  test('map_records 非空非法整数仍然报错，不会被 default 掩盖', () async {
    final flow = {
      'schemaVersion': 2,
      'flows': {
        'main': {
          'id': 'main',
          'steps': [
            {
              'id': 'seed',
              'op': 'set',
              'value': [
                {'semester': '第一学期'},
              ],
              'saveAs': 'rows',
            },
            {
              'id': 'map',
              'op': 'map_records',
              'input': 'rows',
              'saveAs': 'mapped',
              'fields': {
                'semesterSort': {
                  'path': 'semester',
                  'type': 'int',
                  'default': 0,
                },
              },
            },
          ],
        },
      },
    };
    await expectLater(
      _run(flow),
      throwsA(
        isA<PluginFailure>().having((e) => e.code, 'code', 'FLOW_MAP_INVALID'),
      ),
    );
  });
}
