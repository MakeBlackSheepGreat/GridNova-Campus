import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/grade_metrics.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) =>
      throw StateError('unused');
}

List<Map<String, Object?>> _sampleGrades() => [
  {
    'semesterId': '2026-2027-1',
    'courseName': '高等数学（一）',
    'credit': 5.0,
    'score': 92.0,
    'courseType': '必修',
  },
  {
    'semesterId': '2026-2027-1',
    'courseName': '大学英语（一）',
    'credit': 3.0,
    'score': 85.0,
    'courseType': '必修',
  },
  {
    'semesterId': '2026-2027-1',
    'courseName': '程序设计基础',
    'credit': 3.5,
    'score': 78.0,
    'courseType': '必修',
  },
  {
    'semesterId': '2026-2027-1',
    'courseName': '线性代数',
    'credit': 2.5,
    'score': 88.0,
    'courseType': '限选',
  },
  {
    'semesterId': '2026-2027-1',
    'courseName': '体育（一）',
    'credit': 1.0,
    'score': 90.0,
    'courseType': '体育',
  },
  {
    'semesterId': '2026-2027-1',
    'courseName': '大学物理',
    'credit': 4.0,
    'score': 56.0,
    'courseType': '必修',
  },
  {
    'semesterId': '2026-2027-1',
    'courseName': '军事理论',
    'credit': 2.0,
    'scoreText': '优秀',
    'courseType': '任选',
  },
  {
    'semesterId': '2026-2027-1',
    'courseName': '心理健康教育',
    'credit': 1.0,
    'scoreText': '良好',
    'courseType': '任选',
  },
  {
    'semesterId': '2025-2026-2',
    'courseName': '数据结构',
    'credit': 4.0,
    'score': 83.0,
    'courseType': '必修',
  },
  {
    'semesterId': '2025-2026-2',
    'courseName': '中国近现代史纲要',
    'credit': 3.0,
    'score': 76.0,
    'courseType': '必修',
  },
  {
    'semesterId': '2025-2026-2',
    'courseName': '大学英语（二）',
    'credit': 3.0,
    'score': 89.0,
    'courseType': '必修',
  },
  {
    'semesterId': '2025-2026-2',
    'courseName': '概率论与数理统计',
    'credit': 3.0,
    'score': 72.0,
    'courseType': '必修',
  },
  {
    'semesterId': '2025-2026-2',
    'courseName': '体育（二）',
    'credit': 1.0,
    'score': 86.0,
    'courseType': '体育',
  },
];

void main() {
  test('grade_stats 按 v5.1.1 口径复现成绩页总览数值', () {
    final stats = computeGradeStats(_sampleGrades());
    expect(stats['gpaText'], '3.37');
    expect(stats['weightedAverageText'], '80.3');
    expect(stats['requiredGpaText'], '3.29');
    expect(stats['requiredCredit'], closeTo(24.5, 1e-9));
    expect(stats['totalCreditText'], '36.0');
    expect(stats['earnedCreditText'], '32.0');
    expect(stats['failedCount'], 1);
    expect(stats['courseCount'], 13);
    expect((stats['gpa'] as double), closeTo(3.3689, 0.0001));
    expect(stats['simCreditsText'], '33.0');
    expect(stats['simGpa'] as double, closeTo(97.7 / 33, 1e-9));
  });

  test('grade_stats 用 requiredCredit 区分「没有必修」与零绩点', () {
    final noRequired = computeGradeStats([
      {'credit': 2.0, 'score': 90.0, 'courseType': '限选'},
    ]);
    expect(noRequired['requiredGpa'], 0.0);
    expect(noRequired['requiredCredit'], 0.0);

    final failedRequired = computeGradeStats([
      {'credit': 4.0, 'score': 50.0, 'courseType': '必修'},
    ]);
    expect(failedRequired['requiredGpa'], 0.0);
    expect(failedRequired['requiredCredit'], 0.0);
  });

  test('grade_stats 原始绩点优先，零学分与文字成绩按规则排除', () {
    final stats = computeGradeStats([
      {'credit': 3.0, 'score': 59.0, 'gradePoint': 4.2},
      {'credit': 0.0, 'score': 90.0},
      {'credit': 2.0, 'scoreText': '通过'},
      {'credit': 2.0, 'score': 100.0},
    ]);
    // 第一条用原始绩点 4.2（即使分数低于 60）；第二条零学分不计入绩点分母；
    // 第三条没有分数/绩点被排除；第四条按公式 5.0。
    expect(stats['gpa'] as double, closeTo((4.2 * 3 + 5.0 * 2) / 5, 1e-9));
    expect(stats['earnedCreditText'], '4.0');
    expect(stats['failedCount'], 1);
  });

  test('grade_analysis 复现分布分桶与学期趋势', () {
    final analysis = computeGradeAnalysis(_sampleGrades());
    expect(analysis['bucket90'], 2);
    expect(analysis['bucket80'], 5);
    expect(analysis['bucket70'], 3);
    expect(analysis['bucket60'], 0);
    expect(analysis['bucketFail'], 1);
    expect(analysis['nonNumeric'], 2);
    expect(analysis['trendCount'], 2);
    final trend = analysis['trend']! as List<Map<String, Object>>;
    expect(trend[0]['semesterId'], '2025-2026-2');
    expect(trend[0]['count'], 5);
    expect(trend[0]['creditText'], '14.0');
    expect(trend[0]['gpaText'], '3.06');
    expect(trend[0]['weightedAverageText'], '80.6');
    expect(trend[1]['semesterId'], '2026-2027-1');
    expect(trend[1]['count'], 6);
    expect(trend[1]['creditText'], '19.0');
    expect(trend[1]['gpaText'], '2.88');
    expect(trend[1]['weightedAverageText'], '80.1');
  });

  test('grade_analysis 越界分数计入非数值，空成绩返回零分布', () {
    final empty = computeGradeAnalysis(const []);
    expect(empty['bucket90'], 0);
    expect(empty['nonNumeric'], 0);
    expect(empty['trendCount'], 0);

    final analysis = computeGradeAnalysis([
      {'semesterId': 's1', 'credit': 1.0, 'score': 101.0},
      {'semesterId': 's1', 'credit': 1.0, 'score': -1.0},
      {'semesterId': 's1', 'credit': 1.0, 'score': 100.0},
    ]);
    expect(analysis['nonNumeric'], 2);
    expect(analysis['bucket90'], 1);
    expect(analysis['trendCount'], 1);
  });

  test('gradeDistributionCounts 与 v5.1.1 分桶边界一致', () {
    final counts = gradeDistributionCounts([
      {'score': 100.0},
      {'score': 90.0},
      {'score': 89.9},
      {'score': 60.0},
      {'score': 59.9},
      {'score': 100.1},
      {'score': -0.1},
      {'score': null, 'scoreText': '优秀'},
    ]);
    expect(counts.bucket90, 2);
    expect(counts.bucket80, 1);
    expect(counts.bucket70, 0);
    expect(counts.bucket60, 1);
    expect(counts.bucketFail, 1);
    expect(counts.nonNumeric, 3);
    expect(counts.numericCount, 5);
  });

  test('flow v2 grade_stats 与 grade_analysis 通过 runFlow 输出', () async {
    final manifest = {
      'schemaVersion': 2,
      'id': 'org.demo.grades',
      'name': '成绩统计演示',
      'description': 'grades',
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
        'stats': {
          'id': 'stats',
          'steps': [
            {
              'id': 'st',
              'op': 'grade_stats',
              'input': 'grades',
              'saveGpaTextAs': 'gpaText',
              'saveRequiredGpaTextAs': 'reqText',
              'saveRequiredCreditAs': 'reqCredit',
              'saveEarnedCreditTextAs': 'earnedText',
            },
            {
              'id': 'an',
              'op': 'grade_analysis',
              'input': 'grades',
              'saveBucket90As': 'b90',
              'saveNonNumericAs': 'nonNum',
              'saveTrendCountAs': 'trendCount',
            },
            {'id': 'e1', 'op': 'emit', 'input': 'gpaText', 'saveAs': 'gpaText'},
            {'id': 'e2', 'op': 'emit', 'input': 'reqText', 'saveAs': 'reqText'},
            {
              'id': 'e3',
              'op': 'emit',
              'input': 'earnedText',
              'saveAs': 'earnedText',
            },
            {'id': 'e4', 'op': 'emit', 'input': 'b90', 'saveAs': 'b90'},
            {'id': 'e5', 'op': 'emit', 'input': 'nonNum', 'saveAs': 'nonNum'},
            {
              'id': 'e6',
              'op': 'emit',
              'input': 'trendCount',
              'saveAs': 'trendCount',
            },
            {
              'id': 'e7',
              'op': 'emit',
              'input': 'reqCredit',
              'saveAs': 'reqCredit',
            },
          ],
        },
      },
    };
    final views = {
      'schemaVersion': 2,
      'pages': {
        'home': {
          'title': '成绩统计',
          'actions': {'run': 'stats'},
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
      'stats',
      broker: HostBroker(
        transport: _NoTransport(),
        grants: {
          plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
        },
      ),
      prompts: (_) async => {},
      initialVars: {'grades': _sampleGrades()},
    );
    expect(out['gpaText'], '3.37');
    expect(out['reqText'], '3.29');
    expect(out['earnedText'], '32.0');
    expect(out['b90'], 2);
    expect(out['nonNum'], 2);
    expect(out['trendCount'], 2);
    expect(out['reqCredit'], closeTo(24.5, 1e-9));
  });

  test('grade_analysis 输出最近两学期对比（G-26）', () {
    final analysis = computeGradeAnalysis(_sampleGrades());
    expect(analysis['hasRecentComparison'], true);
    final recent = analysis['recentComparison']! as Map<String, Object?>;
    expect(recent['fromSemesterId'], '2025-2026-2');
    expect(recent['toSemesterId'], '2026-2027-1');
    expect(recent['fromGpaText'], '3.06');
    expect(recent['toGpaText'], '2.88');
    expect(recent['fromWeightedAverageText'], '80.6');
    expect(recent['toWeightedAverageText'], '80.1');
    expect(recent['gpaLine'], '2025-2026-2  3.06 → 2026-2027-1  2.88');
    expect(recent['weightedLine'], '加权均分 80.6 → 80.1');
    expect(analysis['recentGpaLine'], '2025-2026-2  3.06 → 2026-2027-1  2.88');
    expect(analysis['recentWeightedLine'], '加权均分 80.6 → 80.1');

    final single = computeGradeAnalysis([
      {'semesterId': '2026-2027-1', 'credit': 3.0, 'score': 90.0},
    ]);
    expect(single['hasRecentComparison'], false);
    expect(single['recentComparison'], isNull);
    expect(single['recentGpaLine'], '');
    expect(single['recentWeightedLine'], '');
  });

  test('grade_analysis 输出前 5 条计算口径说明（G-27/G-29~G-31）', () {
    final analysis = computeGradeAnalysis([
      {'courseName': '零学分课', 'credit': 0.0, 'score': 90.0},
      {'courseName': '文字成绩', 'credit': 3.0, 'scoreText': '优秀'},
      {'courseName': '原始绩点课', 'credit': 3.0, 'score': 88.0, 'gradePoint': 4.2},
      {'courseName': '挂科课', 'credit': 4.0, 'score': 56.0},
      {'courseName': '公式换算课', 'credit': 3.5, 'score': 85.0},
      {'courseName': '第六条不输出', 'credit': 2.0, 'score': 80.0},
    ]);
    final rows = analysis['explanations']! as List<Map<String, Object?>>;
    expect(rows.length, 5);
    expect(rows[0]['courseName'], '零学分课');
    expect(rows[0]['included'], false);
    expect(rows[0]['weight'], isNull);
    expect(rows[0]['explanation'], '学分为零或缺失，不计入学分加权统计');
    expect(rows[1]['explanation'], '成绩为文字状态，且没有教务绩点，不计入数值绩点');
    expect(rows[1]['included'], false);
    expect(rows[2]['explanation'], '采用教务系统提供的原始绩点；按 3.0 学分加权');
    expect(rows[2]['weight']! as double, closeTo(12.6, 1e-9));
    expect(rows[3]['explanation'], '成绩低于 60，按学校五分制公式计为 0；按 4.0 学分加权');
    expect(rows[3]['weight']! as double, closeTo(0, 1e-9));
    expect(rows[4]['explanation'], '按学校五分制公式“成绩 / 10 - 5”换算；按 3.5 学分加权');
    expect(rows[4]['weight']! as double, closeTo(12.25, 1e-9));
  });

  test('flow v2 grade_analysis 新输出可直接 emit', () async {
    final flow = DeclarativeFlow.fromDocument({
      'schemaVersion': 2,
      'flows': {
        'f': {
          'id': 'f',
          'steps': [
            {
              'id': 'an',
              'op': 'grade_analysis',
              'input': 'grades',
              'saveRecentComparisonAs': 'recent',
              'saveHasRecentComparisonAs': 'hasRecent',
              'saveRecentGpaLineAs': 'recentGpaLine',
              'saveRecentWeightedLineAs': 'recentWeightedLine',
              'saveExplanationsAs': 'explain',
            },
            {'id': 'e1', 'op': 'emit', 'input': 'recent', 'saveAs': 'recent'},
            {
              'id': 'e2',
              'op': 'emit',
              'input': 'hasRecent',
              'saveAs': 'hasRecent',
            },
            {'id': 'e3', 'op': 'emit', 'input': 'explain', 'saveAs': 'explain'},
            {
              'id': 'e4',
              'op': 'emit',
              'input': 'recentGpaLine',
              'saveAs': 'recentGpaLine',
            },
            {
              'id': 'e5',
              'op': 'emit',
              'input': 'recentWeightedLine',
              'saveAs': 'recentWeightedLine',
            },
          ],
        },
      },
    }, 'f');
    final out = await flow.run(
      broker: HostBroker(
        transport: _NoTransport(),
        grants: const <String, PluginGrant>{},
      ),
      pluginId: 'org.demo.grades',
      prompts: (_) async => const <String, String>{},
      initialVars: {'grades': _sampleGrades()},
    );
    final recent = out.outputs['recent']! as Map<String, Object?>;
    expect(recent['gpaLine'], '2025-2026-2  3.06 → 2026-2027-1  2.88');
    expect(out.outputs['hasRecent'], true);
    expect((out.outputs['explain']! as List).length, 5);
    expect(
      out.outputs['recentGpaLine'],
      '2025-2026-2  3.06 → 2026-2027-1  2.88',
    );
    expect(out.outputs['recentWeightedLine'], '加权均分 80.6 → 80.1');
  });
}
