import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_data_snapshot.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

/// 绩点试算的数据面：快照 `simGpa`/`simCredits` 必须能还原 v5.1.1
/// `simulateGpa` 的有效成绩集合（`credit > 0 且 score/gradePoint 至少一项`）。
///
/// 对应《SWUST_V511_TEST_VECTORS.md》第 3 节向量与 3.3 的「关键口径风险」：
/// `gpa` 排除有效绩点 0 的记录、`totalCredit` 包含全部记录，两者一起喂
/// `gpa_projection` 得不到 `P = Σ(有效绩点 × 学分)`。
class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) =>
      throw StateError('试算不应发起网络请求');
}

ExternalPlugin _plugin() {
  final manifest = {
    'schemaVersion': 2,
    'id': 'org.demo.trial.vectors',
    'name': '试算向量',
    'description': 'v5.1.1 simulateGpa vectors',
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
            'id': 'calc',
            'op': 'gpa_projection',
            'currentGpa': 'currentGpa',
            'currentCredits': 'currentCredits',
            'targetGpa': 'targetGpa',
            'projectedCredits': 'projectedCredits',
            'projectedScore': 'projectedScore',
            'saveProjectedAs': 'projectedGpa',
            'saveRequiredAs': 'requiredScore',
            'saveReachableAs': 'reachable',
          },
          {'id': 'p', 'op': 'emit', 'input': 'projectedGpa', 'saveAs': 'p'},
          {'id': 'r', 'op': 'emit', 'input': 'requiredScore', 'saveAs': 'r'},
          {'id': 'o', 'op': 'emit', 'input': 'reachable', 'saveAs': 'o'},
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

Future<AppState> _stateWithGrades(List<GradeRecord> grades) async {
  final temp = Directory.systemTemp.createTempSync('trial-vectors-');
  final state = AppState(
    vault: Vault(directory: temp, keyStore: InMemoryKeyStore()),
  );
  addTearDown(() async {
    state.dispose();
    await temp.delete(recursive: true);
  });
  await state.init();
  await state.createVault();
  state.repository!.document.grades.addAll(grades);
  return state;
}

final _pluginUnderTest = _plugin();

Future<Map<String, Object?>> _runTrial({
  required Object? currentGpa,
  required Object? currentCredits,
  required String targetGpa,
  required String projectedCredits,
  required String projectedScore,
}) => _pluginUnderTest.runFlow(
  'trial',
  broker: HostBroker(
    transport: _NoTransport(),
    grants: {
      _pluginUnderTest.manifest.id: PluginGrant.fromManifestApproved(
        _pluginUnderTest.manifest,
      ),
    },
  ),
  prompts: (_) async => {},
  initialVars: {
    'currentGpa': currentGpa,
    'currentCredits': currentCredits,
    'targetGpa': targetGpa,
    'projectedCredits': projectedCredits,
    'projectedScore': projectedScore,
  },
);

GradeRecord _grade(
  String id, {
  String semesterId = 's1',
  double? credit,
  double? score,
  String? scoreText,
  double? gradePoint,
}) => GradeRecord(
  id: id,
  semesterId: semesterId,
  courseName: '课程$id',
  credit: credit,
  score: score,
  scoreText: scoreText,
  gradePoint: gradePoint,
);

void main() {
  test('快照提供 v5.1.1 试算输入 simGpa / simCredits', () async {
    final state = await _stateWithGrades([
      _grade('a', credit: 2, score: 50),
      _grade('b', credit: 3, score: 90),
      _grade('c', credit: 4, scoreText: '通过'),
    ]);
    final snapshot = buildPluginDataSnapshot(state);
    // 有效成绩集合 = a(2 学分, 0 绩点) + b(3 学分, 4.0 绩点)；c 无分数无绩点排除。
    expect(snapshot['simCredits'] as double, closeTo(5, 1e-9));
    expect(snapshot['simGpa'] as double, closeTo(12 / 5, 1e-9));
    expect(snapshot['simCreditsText'], '5.0');
    // 既有字段保持原口径：gpa 排除挂科、totalCredit 含全部记录。
    expect(snapshot['gpa'] as double, closeTo(4.0, 1e-9));
    expect(snapshot['totalCredit'] as double, closeTo(9, 1e-9));
  });

  test('3.3 反例：只有 simGpa/simCredits 能还原 v5.1.1 试算结果', () async {
    final state = await _stateWithGrades([
      _grade('a', credit: 2, score: 50),
      _grade('b', credit: 3, score: 90),
    ]);
    final snapshot = buildPluginDataSnapshot(state);

    final viaSim = await _runTrial(
      currentGpa: snapshot['simGpa'],
      currentCredits: snapshot['simCredits'],
      targetGpa: '3.5',
      projectedCredits: '1',
      projectedScore: '90',
    );
    // v5.1.1 simulateGpa：C=5、P=12、currentGpa=2.4，试算 16/6≈2.67、需 9.0 分→不可达。
    expect(viaSim['p'], '2.67');
    expect(viaSim['r'], '不可达');
    expect(viaSim['o'], '不可达');

    final viaLegacyPair = await _runTrial(
      currentGpa: snapshot['gpa'],
      currentCredits: snapshot['totalCredit'],
      targetGpa: '3.5',
      projectedCredits: '1',
      projectedScore: '90',
    );
    // 反推 points = 4.0 × 5 = 20，与真实 P=12 不符：给出 4.00 与「1 分即可达标」。
    expect(viaLegacyPair['p'], '4.00');
    expect(viaLegacyPair['r'], '60.0');
    expect(viaLegacyPair['o'], '可达');
  });

  test('3-1~3-10 向量：快照输入经 gpa_projection 复现 v5.1.1', () async {
    final cases =
        <
          ({
            String id,
            List<GradeRecord> grades,
            String target,
            String credits,
            String score,
            double currentGpa,
            String projected,
            String required,
            String reachable,
          })
        >[
          (
            id: '3-1',
            grades: [_grade('a', credit: 3, score: 80)],
            target: '3.5',
            credits: '3',
            score: '90',
            currentGpa: 3.0,
            projected: '3.50',
            required: '90.0',
            reachable: '可达',
          ),
          (
            id: '3-2',
            grades: [_grade('a', credit: 3, score: 80)],
            target: '4.5',
            credits: '1',
            score: '100',
            currentGpa: 3.0,
            projected: '3.50',
            required: '不可达',
            reachable: '不可达',
          ),
          (
            id: '3-3',
            grades: <GradeRecord>[],
            target: '3.0',
            credits: '2',
            score: '70',
            currentGpa: 0.0,
            projected: '2.00',
            required: '80.0',
            reachable: '可达',
          ),
          (
            id: '3-4',
            grades: [_grade('a', credit: 5, score: 100)],
            target: '3.0',
            credits: '2',
            score: '50',
            currentGpa: 5.0,
            projected: '3.57',
            required: '0.0',
            reachable: '可达',
          ),
          (
            id: '3-5',
            grades: <GradeRecord>[],
            target: '0.25',
            credits: '2',
            score: '60',
            currentGpa: 0.0,
            projected: '1.00',
            required: '60.0',
            reachable: '可达',
          ),
          (
            id: '3-6',
            grades: <GradeRecord>[],
            target: '1.0',
            credits: '1',
            score: '60',
            currentGpa: 0.0,
            projected: '1.00',
            required: '60.0',
            reachable: '可达',
          ),
          (
            id: '3-7',
            grades: <GradeRecord>[],
            target: '5.0',
            credits: '1',
            score: '100',
            currentGpa: 0.0,
            projected: '5.00',
            required: '100.0',
            reachable: '可达',
          ),
          (
            id: '3-8',
            grades: [_grade('a', credit: 3, score: 59.9)],
            target: '2.0',
            credits: '1',
            score: '80',
            currentGpa: 0.0,
            projected: '0.75',
            required: '不可达',
            reachable: '不可达',
          ),
          (
            id: '3-9',
            grades: <GradeRecord>[],
            target: '0.0',
            credits: '1',
            score: '59.9',
            currentGpa: 0.0,
            projected: '0.00',
            required: '0.0',
            reachable: '可达',
          ),
          (
            id: '3-10',
            grades: <GradeRecord>[],
            target: '0.0',
            credits: '1',
            score: '60',
            currentGpa: 0.0,
            projected: '1.00',
            required: '0.0',
            reachable: '可达',
          ),
        ];

    for (final item in cases) {
      final state = await _stateWithGrades(item.grades);
      final snapshot = buildPluginDataSnapshot(state);
      final currentGpa = snapshot['simGpa']! as double;
      expect(
        currentGpa,
        closeTo(item.currentGpa, 1e-9),
        reason: '${item.id} currentGpa',
      );
      final out = await _runTrial(
        currentGpa: snapshot['simGpa'],
        currentCredits: snapshot['simCredits'],
        targetGpa: item.target,
        projectedCredits: item.credits,
        projectedScore: item.score,
      );
      expect(out['p'], item.projected, reason: '${item.id} 试算后绩点');
      expect(out['r'], item.required, reason: '${item.id} 所需分数');
      expect(out['o'], item.reachable, reason: '${item.id} 可达性');
    }
  });
}
