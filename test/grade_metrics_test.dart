import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/grade_metrics.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_manifest.dart';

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
    expect(stats['totalCreditText'], '36.0');
    expect(stats['earnedCreditText'], '32.0');
    expect(stats['failedCount'], 1);
    expect(stats['courseCount'], 13);
    expect((stats['gpa'] as double), closeTo(3.3689, 0.0001));
    expect(stats['simCreditsText'], '33.0');
    expect(stats['simGpa'] as double, closeTo(97.7 / 33, 1e-9));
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
  });
}
