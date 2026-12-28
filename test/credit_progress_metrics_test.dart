import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/credit_metrics.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';

// 本文件逐条对拍 v5.1.1 基准，期望值出处写在每条断言上方：
//   * 在修/要求达成/证据行：git show v5.1.1:lib/ui/credit_page.dart:496-501, 620-626
//   * satisfied / SemesterGroup / groupBySemester：git show v5.1.1:lib/ui/credit_model.dart:80, 114-154
//   * ratio / missingCredits / computeProgress：git show v5.1.1:lib/school/degree_courses.dart:189-291

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) =>
      throw StateError('unused');
}

Map<String, Object?> _course(
  String name,
  double credit,
  String status, {
  String category = '通识选修',
  double? planCredit,
}) => {
  'courseName': name,
  'credit': credit,
  'planCredit': planCredit ?? credit,
  'courseType': '任选',
  'category': category,
  'status': status,
  'completed': status == '4',
  'inPlan': true,
};

void main() {
  group('C-16 在修文本口径（credit_page.dart:620-626）', () {
    test('在修为 0 输出「0」，非 0 保留 1 位小数', () {
      final zero = computeCreditSummary([
        _course('军事理论', 2, '4'),
        _course('心理健康教育', 1, '4'),
      ]);
      // 基准：summary.ongoing > 0 ? toStringAsFixed(1) : '0'
      expect(zero['ongoing'], 0.0);
      expect(zero['ongoingText'], '0');

      final withOngoing = computeCreditSummary([
        _course('军事理论', 2, '4'),
        _course('操作系统', 4, '1'),
        _course('计算机网络', 3, '1'),
      ]);
      expect(withOngoing['ongoing'], 7.0);
      expect(withOngoing['ongoingText'], '7.0');
    });

    test('全 0 空方案：各项文本为 0 且不出现 NaN', () {
      final empty = computeCreditSummary(const []);
      expect(empty['earnedText'], '0.0');
      expect(empty['ongoingText'], '0');
      expect(empty['pendingText'], '0.0');
      expect(empty['remainingText'], '0.0');
      expect(empty['ratio'], isNull);
      expect(empty['ratioText'], '');
      expect(empty['missingCredits'], isNull);
      expect(empty['missingCreditsText'], '');
      expect(empty['courseCount'], 0);
    });
  });

  group('C-43 ratio null 与 missingCredits（degree_courses.dart:217-229）', () {
    test('无要求时 ratio 为 null 而不是 0，missingCredits 同为 null', () {
      // 只有计划外课程：inPlan=false 不进 requiredTotal，要求总量为 0。
      final summary = computeCreditSummary([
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
      expect(summary['earnedText'], '3.0');
      expect(summary['requiredTotal'], 0.0);
      expect(summary['ratio'], isNull);
      expect(summary['ratioText'], '');
      expect(summary['missingCredits'], isNull);
      expect(summary['missingCreditsText'], '');
    });

    test('有要求时 missingCredits 与 remaining 同值', () {
      final summary = computeCreditSummary([
        _course('培养方案课', 10, '4'),
        _course('待修课', 6, '3'),
      ]);
      expect(summary['remaining'], 6.0);
      expect(summary['missingCredits'], 6.0);
      expect(summary['missingCreditsText'], '6.0');
      expect(summary['ratio'] as double, closeTo(0.625, 1e-9));
      expect(summary['ratioText'], '62.5%');
    });
  });

  group('C-18 satisfied 不再被 credit > 0 短路（credit_model.dart:80）', () {
    test('要求学分为 0 时视为已满足', () {
      final result = computeRequirementMatches(const [], const [
        {'name': '占位要求', 'credit': 0, 'matchers': <String>[]},
      ]);
      final item = (result['items']! as List).cast<Map>().single;
      expect(item['satisfied'], isTrue);
    });

    test('要求学分大于已修时仍未满足', () {
      final result = computeRequirementMatches(
        [_course('美育鉴赏', 1, '4')],
        const [
          {
            'name': '美育通识课',
            'credit': 2,
            'matchers': ['美育'],
          },
        ],
      );
      final item = (result['items']! as List).cast<Map>().single;
      expect(item['earned'], 1.0);
      expect(item['satisfied'], isFalse);
    });
  });

  group('C-12 证据行去重与排除同名（credit_page.dart:496-501）', () {
    test('同名课程只列一次，学分仍按每门累加', () {
      final result = computeRequirementMatches(
        [
          _course('通识写作', 2, '4'),
          _course('通识写作', 2, '4'),
          _course('艺术鉴赏', 1, '4'),
        ],
        const [
          {
            'name': '其他任选通识课',
            'credit': 4,
            'matchers': ['通识', '鉴赏'],
          },
        ],
      );
      final item = (result['items']! as List).cast<Map>().single;
      // 证据行：names.where((n) => n != status.name) 后再 join('、')
      expect(item['matchedText'], '通识写作、艺术鉴赏');
      expect(item['matchedCount'], 2);
      // 学分口径不变：两门「通识写作」都计入
      expect(item['hitCount'], 3);
      expect(item['earned'], 5.0);
    });

    test('命中课程名与本项要求同名时证据行为空，达成判定照常', () {
      final result = computeRequirementMatches(
        [_course('国家安全教育', 1, '4')],
        const [
          {
            'name': '国家安全教育',
            'credit': 1,
            'matchers': ['国家安全'],
          },
        ],
      );
      final item = (result['items']! as List).cast<Map>().single;
      expect(item['matchedText'], '');
      expect(item['matchedCount'], 0);
      expect(item['hitCount'], 1);
      expect(item['satisfied'], isTrue);
    });
  });

  group('C-20 学期分组（credit_model.dart:114-154）', () {
    test('三个学期倒序、未安排学期排最后', () {
      final groups = groupCoursesBySemester([
        {..._course('甲', 1, '4'), 'semesterName': '2025-2026-2'},
        {..._course('乙', 2, '4'), 'semesterName': '2024-2025-1'},
        {..._course('丙', 3, '1'), 'semesterName': '2026-2027-1'},
        {..._course('丁', 4, '3'), 'semesterName': null},
      ]);
      expect(groups.map((g) => g['semester']), [
        '2026-2027-1',
        '2025-2026-2',
        '2024-2025-1',
        '未安排学期',
      ]);
      expect(groups.last['count'], 1);
      expect(groups.first['allCompleted'], isFalse);
      expect(groups[1]['allCompleted'], isTrue);
      expect(groups[1]['completedCredit'], 1.0);
      expect(groups[1]['completedCreditText'], '1');
    });

    test('credit 回退 planCredit，completedCredit 只累加显式 credit', () {
      // 基准 SemesterGroup.credit 用 credit ?? planCredit ?? 0；
      // completedCredit（credit_model.dart:127-129）只取 c.credit ?? 0。
      final groups = groupCoursesBySemester([
        {..._course('戊', 0, '4', planCredit: 5), 'semesterName': '2026-2027-1'},
      ]);
      final group = groups.single;
      expect(group['credit'], 5.0);
      expect(group['completedCredit'], 0.0);
      expect(group['allCompleted'], isTrue);
    });
  });

  group('C-44 培养方案 × 成绩单三态（degree_courses.dart:236-291）', () {
    Map<String, Object?> planRow(String code, String name, double credit) => {
      'courseCode': code,
      'courseName': name,
      'credit': credit,
    };

    test('课程号命中 + 名称命中（含全角空格）+ 未命中进 unknown', () {
      final progress = computeDegreeProgress(
        [
          planRow('CS101', '高等数学A[1]', 5),
          planRow('', '大学物理', 4),
          planRow('CS103', '数据结构', 4),
        ],
        [
          {'courseCode': 'CS101', 'courseName': '换了个名字也按课程号命中'},
          {'courseCode': '', 'courseName': '大学\u3000物理'},
          {'courseCode': 'XX999', 'courseName': '跨专业选修'},
        ],
      );
      expect(progress['completedCount'], 2);
      expect(progress['remainingCount'], 1);
      expect(progress['unknownCount'], 1);
      expect(progress['unknown'], ['跨专业选修']);
      expect(progress['earnedCredits'], 9.0);
      expect(progress['requiredCredits'], 13.0);
      expect(progress['ratio'] as double, closeTo(9 / 13, 1e-9));
      expect(progress['missingCredits'], 4.0);
      final remaining = (progress['remaining']! as List).cast<Map>();
      expect(remaining.single['courseName'], '数据结构');
    });

    test('课程号对不上时回退按课程名命中，不误判为 unknown', () {
      final progress = computeDegreeProgress(
        [planRow('CS101', '高等数学A[1]', 5)],
        [
          {'courseCode': 'ZZZ', 'courseName': '高等数学 A[1]'},
        ],
      );
      expect(progress['completedCount'], 1);
      expect(progress['unknownCount'], 0);
    });

    test('显式总学分覆盖、无要求时 ratio/missingCredits 为 null', () {
      final progress = computeDegreeProgress(
        [planRow('CS101', '高等数学A[1]', 5)],
        [
          {'courseCode': 'CS101', 'courseName': '高等数学A[1]'},
        ],
        totalCredits: 20,
      );
      expect(progress['requiredCredits'], 20.0);
      expect(progress['ratio'] as double, closeTo(0.25, 1e-9));
      expect(progress['missingCredits'], 15.0);

      final noPlan = computeDegreeProgress(const [], const []);
      expect(noPlan['hasPlan'], isFalse);
      expect(noPlan['ratio'], isNull);
      expect(noPlan['ratioText'], '');
      expect(noPlan['missingCredits'], isNull);
    });
  });

  group('degree_progress op 接线', () {
    DeclarativeFlow flow(List<Map<String, Object?>> steps) =>
        DeclarativeFlow.fromDocument({
          'schemaVersion': 2,
          'flows': {
            'f': {'id': 'f', 'steps': steps},
          },
        }, 'f');

    test('flow v2 degree_progress 输出 completed/remaining/unknown', () async {
      final out =
          await flow([
            {
              'id': 'dp',
              'op': 'degree_progress',
              'planCourses': 'planCourses',
              'grades': 'grades',
              'saveCompletedCountAs': 'completedCount',
              'saveRemainingCountAs': 'remainingCount',
              'saveUnknownAs': 'unknown',
              'saveRatioTextAs': 'ratioText',
              'saveMissingCreditsAs': 'missingCredits',
            },
            {
              'id': 'e1',
              'op': 'emit',
              'input': 'completedCount',
              'saveAs': 'c',
            },
            {'id': 'e2', 'op': 'emit', 'input': 'unknown', 'saveAs': 'u'},
            {'id': 'e3', 'op': 'emit', 'input': 'ratioText', 'saveAs': 'r'},
            {
              'id': 'e4',
              'op': 'emit',
              'input': 'missingCredits',
              'saveAs': 'missing',
            },
          ]).run(
            broker: HostBroker(
              transport: _NoTransport(),
              grants: const <String, PluginGrant>{},
            ),
            pluginId: 'org.demo.credit',
            prompts: (_) async => const <String, String>{},
            initialVars: {
              'planCourses': [
                {'courseCode': 'CS101', 'courseName': '高等数学A[1]', 'credit': 5},
                {'courseCode': 'CS102', 'courseName': '大学物理', 'credit': 5},
              ],
              'grades': [
                {'courseCode': 'CS101', 'courseName': '高等数学A[1]'},
                {'courseCode': 'XX1', 'courseName': '跨专业选修'},
              ],
            },
          );
      expect(out.outputs['c'], 1);
      expect(out.outputs['u'], ['跨专业选修']);
      expect(out.outputs['r'], '50.0%');
      expect(out.outputs['missing'], 5.0);
    });

    test('flow v2 degree_progress 拒绝空输出与非法键', () {
      expect(
        () => flow([
          {
            'id': 'dp',
            'op': 'degree_progress',
            'planCourses': 'p',
            'grades': 'g',
          },
        ]),
        throwsA(
          isA<PluginFailure>().having((f) => f.code, 'code', 'FLOW_INVALID'),
        ),
      );
      expect(
        () => flow([
          {
            'id': 'dp',
            'op': 'degree_progress',
            'planCourses': 'p',
            'grades': 'g',
            'saveCompletedCountAs': 'n',
            'bogus': 1,
          },
        ]),
        throwsA(
          isA<PluginFailure>().having((f) => f.code, 'code', 'FLOW_INVALID'),
        ),
      );
    });
  });

  test('ExternalPlugin 侧 degree_progress 可被 runFlow 调用', () async {
    final manifest = {
      'schemaVersion': 2,
      'id': 'org.demo.progress',
      'name': '方案进度演示',
      'description': 'degree progress',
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
        'run': {
          'id': 'run',
          'steps': [
            {
              'id': 'dp',
              'op': 'degree_progress',
              'planCourses': 'planCourses',
              'grades': 'grades',
              'totalCredits': 'totalCredits',
              'saveHasPlanAs': 'hasPlan',
              'saveEarnedCreditsTextAs': 'earnedCreditsText',
              'saveRequiredCreditsTextAs': 'requiredCreditsText',
              'saveMissingCreditsTextAs': 'missingCreditsText',
              'saveUnknownCountAs': 'unknownCount',
            },
            {'id': 'e1', 'op': 'emit', 'input': 'hasPlan', 'saveAs': 'hasPlan'},
            {
              'id': 'e2',
              'op': 'emit',
              'input': 'earnedCreditsText',
              'saveAs': 'earnedCreditsText',
            },
            {
              'id': 'e3',
              'op': 'emit',
              'input': 'requiredCreditsText',
              'saveAs': 'requiredCreditsText',
            },
            {
              'id': 'e4',
              'op': 'emit',
              'input': 'missingCreditsText',
              'saveAs': 'missingCreditsText',
            },
            {
              'id': 'e5',
              'op': 'emit',
              'input': 'unknownCount',
              'saveAs': 'unknownCount',
            },
          ],
        },
      },
    };
    final views = {
      'schemaVersion': 2,
      'pages': {
        'home': {
          'title': '方案进度',
          'actions': {'run': 'run'},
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
      'run',
      broker: HostBroker(
        transport: _NoTransport(),
        grants: {
          plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
        },
      ),
      prompts: (_) async => {},
      initialVars: {
        'planCourses': [
          {'courseCode': 'CS101', 'courseName': '高等数学A[1]', 'credit': 5},
          {'courseCode': 'CS102', 'courseName': '大学物理', 'credit': 5},
        ],
        'grades': [
          {'courseCode': 'CS101', 'courseName': '高等数学A[1]'},
          {'courseCode': 'XX1', 'courseName': '跨专业选修'},
        ],
        'totalCredits': 10,
      },
    );
    expect(out['hasPlan'], isTrue);
    expect(out['earnedCreditsText'], '5');
    expect(out['requiredCreditsText'], '10');
    expect(out['missingCreditsText'], '5');
    expect(out['unknownCount'], 1);
  });
}
