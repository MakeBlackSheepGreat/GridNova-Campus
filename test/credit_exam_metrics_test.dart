import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/credit_metrics.dart';
import 'package:gridnova_campus/plugins/runtime/exam_metrics.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) =>
      throw StateError('unused');
}

Map<String, Object?> _planCourse(
  String name,
  double credit,
  String type,
  String status,
) => {
  'courseName': name,
  'credit': credit,
  'planCredit': credit,
  'courseType': type,
  'status': status,
  'completed': status == '4',
  'inPlan': true,
};

List<Map<String, Object?>> _planCourses() => [
  _planCourse('高等数学（一）', 5, '必修', '4'),
  _planCourse('大学英语（一）', 3, '必修', '4'),
  _planCourse('程序设计基础', 3.5, '必修', '4'),
  _planCourse('线性代数', 2.5, '限选', '4'),
  _planCourse('体育（一）', 1, '必修', '4'),
  _planCourse('大学物理', 4, '必修', '4'),
  _planCourse('军事理论', 2, '任选', '4'),
  _planCourse('心理健康教育', 1, '任选', '4'),
  _planCourse('数据结构', 4, '必修', '4'),
  _planCourse('中国近现代史纲要', 3, '必修', '4'),
  _planCourse('大学英语（二）', 3, '必修', '4'),
  _planCourse('概率论与数理统计', 3, '必修', '4'),
  _planCourse('体育（二）', 1, '必修', '4'),
  _planCourse('国家安全教育', 1, '任选', '4'),
  _planCourse('操作系统', 4, '必修', '1'),
  _planCourse('计算机网络', 3, '必修', '1'),
  _planCourse('软件工程', 3, '必修', '3'),
  _planCourse('编译原理', 3, '必修', '3'),
  _planCourse('人工智能导论', 2, '限选', '3'),
  _planCourse('创新创业实践', 2, '任选', '3'),
];

List<Map<String, Object?>> _exams() => [
  {
    'id': 'e2',
    'semesterId': '2026-2027-1',
    'courseName': '大学英语（一）',
    'examDate': '2026-12-24T00:00:00.000',
    'startTime': '14:00',
    'endTime': '16:00',
    'location': '东区教学楼 203',
    'seatNo': '08',
  },
  {
    'id': 'e1',
    'semesterId': '2026-2027-1',
    'courseName': '高等数学（一）',
    'examDate': '2026-12-26T00:00:00.000',
    'startTime': '09:00',
    'endTime': '11:00',
    'location': '东区教学楼 101',
    'seatNo': '12',
  },
  {
    'id': 'e3',
    'semesterId': '2026-2027-1',
    'courseName': '线性代数',
    'examDate': '2027-01-06T00:00:00.000',
    'startTime': '09:00',
    'endTime': '11:00',
    'location': '西区教学楼 305',
    'seatNo': '21',
  },
  {'id': 'e4', 'semesterId': '2026-2027-1', 'courseName': '大学物理'},
  {
    'id': 'e5',
    'semesterId': '2025-2026-2',
    'courseName': '大学英语（二）',
    'examDate': '2026-07-01T00:00:00.000',
    'startTime': '09:00',
    'endTime': '11:00',
    'location': '东区教学楼 105',
    'seatNo': '03',
  },
  {
    'id': 'e6',
    'semesterId': '2026-2027-1',
    'courseName': '程序设计基础',
    'examDate': '2026-12-18T00:00:00.000',
    'startTime': '14:00',
    'endTime': '16:00',
    'location': '实验楼 302',
    'seatNo': '15',
  },
];

List<Map<String, Object?>> _semesters() => [
  {
    'id': '2026-2027-1',
    'name': '2026-2027学年第一学期',
    'startDate': '2026-09-01T00:00:00.000',
    'totalWeeks': 20,
  },
  {
    'id': '2025-2026-2',
    'name': '2025-2026学年第二学期',
    'startDate': '2026-02-23T00:00:00.000',
    'totalWeeks': 20,
  },
];

void main() {
  test('credit_summary 复现 v5.1.1 学分修读进度总览', () {
    final summary = computeCreditSummary(_planCourses());
    expect(summary['earnedText'], '37.0');
    expect(summary['planEarnedText'], '37.0');
    expect(summary['requiredTotalText'], '54.0');
    expect(summary['mandatoryTotalText'], '43.5');
    expect(summary['requiredEarnedText'], '30.5');
    expect(summary['electiveEarnedText'], '6.5');
    expect(summary['electiveTotalText'], '10.5');
    expect(summary['ongoingText'], '7.0');
    expect(summary['pendingText'], '10.0');
    expect(summary['remainingText'], '17.0');
    expect(summary['ratioText'], '68.5%');
    expect(summary['ratio'] as double, closeTo(0.685185, 0.0001));
  });

  test('credit_summary 计划外课程计入 earned，不计入培养方案进度', () {
    final summary = computeCreditSummary([
      _planCourse('培养方案课', 10, '必修', '4'),
      {
        'courseName': '计划外课程',
        'credit': 3,
        'planCredit': 3,
        'courseType': '任选',
        'status': '4',
        'completed': true,
        'inPlan': false,
      },
    ]);
    expect(summary['earnedText'], '13.0');
    expect(summary['planEarnedText'], '10.0');
    expect(summary['requiredTotalText'], '10.0');
    expect(summary['remainingText'], '0.0');
    expect(summary['ratioText'], '100.0%');
  });

  test('exam_overview 复现 v5.1.1 考试分组、下一场与展示文案', () {
    final overview = computeExamOverview(
      exams: _exams(),
      semesters: _semesters(),
      now: DateTime(2026, 12, 24, 2, 0),
    );
    expect(overview['hasNext'], isTrue);
    final next = overview['next']! as Map<String, Object?>;
    expect(next['id'], 'e2');
    expect(next['courseName'], '大学英语（一）');
    expect(next['countdownText'], '还有 12 小时');
    expect(next['nextDetail'], '12月24日 · 14:00 · 东区教学楼 203 · 座位 08');
    expect(next['nextSemesterLine'], '2026-2027学年第一学期 · 第 17 周');
    expect(next['dayText'], '今天');
    expect(next['startsAtIso'], '2026-12-24T14:00:00.000');

    expect(overview['upcomingCount'], 2);
    final upcoming = overview['upcoming']! as List<Map<String, Object?>>;
    expect(upcoming.map((row) => row['id']), ['e1', 'e3']);
    expect(upcoming[0]['dayText'], '2 天后');
    expect(upcoming[0]['dateShort'], '12/26');
    expect(upcoming[0]['weekdayName'], '周六');
    expect(upcoming[0]['weekText'], '第17周');
    expect(upcoming[0]['timeRange'], '09:00 - 11:00');
    expect(upcoming[0]['locationLine'], '东区教学楼 101 · 座位 12');
    expect(upcoming[1]['dayText'], '13 天后');

    expect(overview['pendingCount'], 1);
    final pending = overview['pending']! as List<Map<String, Object?>>;
    expect(pending.single['id'], 'e4');
    expect(pending.single['phaseLabel'], '时间待确认');

    expect(overview['finishedCount'], 2);
    final finished = overview['finished']! as List<Map<String, Object?>>;
    expect(finished.map((row) => row['id']), ['e6', 'e5']);
    expect(finished[0]['phaseLabel'], '已结束');
    expect(finished[0]['dayText'], '');

    final all = overview['all']! as List<Map<String, Object?>>;
    expect(all, hasLength(6));
    expect(all.where((row) => row['isNext'] == true).single['id'], 'e2');
  });

  test('exam_overview 无即将考试时 hasNext 为 false 且计数为零', () {
    final overview = computeExamOverview(
      exams: [
        {'id': 'p', 'semesterId': 's1', 'courseName': '无日期考试'},
      ],
      semesters: _semesters(),
      now: DateTime(2026, 12, 24, 2, 0),
    );
    expect(overview['hasNext'], isFalse);
    expect(overview['next'], isNull);
    expect(overview['pendingCount'], 1);
    expect(overview['upcomingCount'], 0);
  });

  test('flow v2 credit_summary 与 exam_overview 通过 runFlow 输出', () async {
    final manifest = {
      'schemaVersion': 2,
      'id': 'org.demo.credit.exam',
      'name': '学分考试演示',
      'description': 'credit/exam',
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
        'overview': {
          'id': 'overview',
          'steps': [
            {
              'id': 'ex',
              'op': 'exam_overview',
              'exams': 'exams',
              'semesters': 'semesters',
              'now': 'now',
              'saveNextCourseNameAs': 'nextCourse',
              'saveNextCountdownAs': 'nextCountdown',
              'saveUpcomingCountAs': 'upcomingCount',
              'saveHasNextAs': 'hasNext',
            },
            {
              'id': 'cs',
              'op': 'credit_summary',
              'input': 'planCourses',
              'saveEarnedTextAs': 'earnedText',
              'saveRequiredTotalTextAs': 'requiredTotalText',
              'saveRemainingTextAs': 'remainingText',
              'saveRatioTextAs': 'ratioText',
            },
            {
              'id': 'e1',
              'op': 'emit',
              'input': 'nextCourse',
              'saveAs': 'nextCourse',
            },
            {
              'id': 'e2',
              'op': 'emit',
              'input': 'nextCountdown',
              'saveAs': 'nextCountdown',
            },
            {
              'id': 'e3',
              'op': 'emit',
              'input': 'upcomingCount',
              'saveAs': 'upcomingCount',
            },
            {'id': 'e4', 'op': 'emit', 'input': 'hasNext', 'saveAs': 'hasNext'},
            {
              'id': 'e5',
              'op': 'emit',
              'input': 'earnedText',
              'saveAs': 'earnedText',
            },
            {
              'id': 'e6',
              'op': 'emit',
              'input': 'requiredTotalText',
              'saveAs': 'requiredTotalText',
            },
            {
              'id': 'e7',
              'op': 'emit',
              'input': 'remainingText',
              'saveAs': 'remainingText',
            },
            {
              'id': 'e8',
              'op': 'emit',
              'input': 'ratioText',
              'saveAs': 'ratioText',
            },
          ],
        },
      },
    };
    final views = {
      'schemaVersion': 2,
      'pages': {
        'home': {
          'title': '学分考试',
          'actions': {'run': 'overview'},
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
      'overview',
      broker: HostBroker(
        transport: _NoTransport(),
        grants: {
          plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
        },
      ),
      prompts: (_) async => {},
      initialVars: {
        'exams': _exams(),
        'semesters': _semesters(),
        'now': '2026-12-24T02:00:00',
        'planCourses': _planCourses(),
      },
    );
    expect(out['nextCourse'], '大学英语（一）');
    expect(out['nextCountdown'], '还有 12 小时');
    expect(out['upcomingCount'], 2);
    expect(out['hasNext'], isTrue);
    expect(out['earnedText'], '37.0');
    expect(out['requiredTotalText'], '54.0');
    expect(out['remainingText'], '17.0');
    expect(out['ratioText'], '68.5%');
  });
}
