import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';

const String _pluginId = 'org.example.groupcourses';

ExternalPluginManifest _manifest() => ExternalPluginManifest.parse({
  'schemaVersion': 2,
  'id': _pluginId,
  'name': '学期分组夹具',
  'version': '0.1.0',
  'hostRange': '>=1.0.0 <2.0.0',
  'license': 'MIT',
  'permissions': <Object?>[],
  'dependencies': <Object?>[],
  'entry': {'flows': 'flows.json', 'views': 'views.json'},
  'contributes': [
    {'slot': 'ui.page', 'flow': 'main', 'view': 'home'},
  ],
});

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) async =>
      const TransportResponse(status: 500, body: '');
}

Future<FlowResult> _run(
  DeclarativeFlow flow,
  Map<String, Object?> initialVars,
) {
  final manifest = _manifest();
  return flow.run(
    broker: HostBroker(
      transport: _NoTransport(),
      grants: {manifest.id: PluginGrant.allRequestedForFixture(manifest)},
    ),
    pluginId: manifest.id,
    prompts: (_) async => const {},
    initialVars: initialVars,
  );
}

DeclarativeFlow _flow(List<Map<String, Object?>> steps) =>
    DeclarativeFlow.fromDocument({
      'schemaVersion': 2,
      'flows': {
        'main': {'id': 'main', 'steps': steps},
      },
    }, 'main');

void main() {
  test('group_courses 未安排置尾、其余按学期倒序，并带 completedCredit/allCompleted', () async {
    final rows = <Map<String, Object?>>[
      {
        'courseName': 'A',
        'semesterName': '2025-2026-1',
        'credit': 3,
        'score': 80,
      },
      {
        'courseName': 'B',
        'semesterName': '2026-2027-1',
        'credit': 4,
        'score': 90,
      },
      {'courseName': 'C', 'semesterName': '', 'credit': 2, 'score': 70},
      {'courseName': 'D', 'semesterName': '2026-2027-1', 'credit': 1},
    ];
    final flow = _flow([
      {'id': 'g', 'op': 'group_courses', 'courses': 'rows', 'saveAs': 'groups'},
      {'id': 'out', 'op': 'emit', 'input': 'groups', 'saveAs': 'groups'},
    ]);
    final result = await _run(flow, {'rows': rows});
    final groups = (result.outputs['groups']! as List)
        .cast<Map<String, Object?>>();
    expect(groups.map((g) => g['semester']).toList(), [
      '2026-2027-1',
      '2025-2026-1',
      '未安排学期',
    ]);
    final first = groups.first;
    expect(first['count'], 2);
    expect(first['creditText'], isNotEmpty);
    expect(first.containsKey('completedCredit'), isTrue);
    expect(first.containsKey('allCompleted'), isTrue);
  });

  test('group_courses 自定义 field 与 unassignedLabel', () async {
    final rows = <Map<String, Object?>>[
      {'courseName': 'A', 'term': 'T2', 'credit': 1},
      {'courseName': 'B', 'term': '', 'credit': 1},
    ];
    final flow = _flow([
      {
        'id': 'g',
        'op': 'group_courses',
        'courses': 'rows',
        'field': 'term',
        'unassignedLabel': '无学期',
        'saveAs': 'groups',
      },
      {'id': 'out', 'op': 'emit', 'input': 'groups', 'saveAs': 'groups'},
    ]);
    final result = await _run(flow, {'rows': rows});
    final groups = (result.outputs['groups']! as List)
        .cast<Map<String, Object?>>();
    expect(groups.map((g) => g['semester']).toList(), ['T2', '无学期']);
  });
}
