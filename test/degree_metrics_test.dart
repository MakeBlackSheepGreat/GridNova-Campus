import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/degree_metrics.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) async {
    throw StateError('学位课匹配不应发起网络请求');
  }
}

DeclarativeFlow _flow(List<Map<String, Object?>> steps) =>
    DeclarativeFlow.fromDocument({
      'schemaVersion': 2,
      'flows': {
        'f': {'id': 'f', 'steps': steps},
      },
    }, 'f');

Future<Map<String, Object?>> _run(
  List<Map<String, Object?>> steps, {
  Map<String, Object?> vars = const {},
}) async {
  final broker = HostBroker(
    transport: _NoTransport(),
    grants: const <String, PluginGrant>{},
  );
  final result = await _flow(steps).run(
    broker: broker,
    pluginId: 'org.example.degree',
    prompts: (_) async => const <String, String>{},
    initialVars: vars,
  );
  return result.outputs;
}

void main() {
  group('学位课匹配口径（C-41）', () {
    test('名称归一化去掉半角与全角空白', () {
      expect(normalizeDegreeKey(' 高等 数学\u3000A[1] '), '高等数学A[1]');
    });

    test('双方代码都非空时只比代码，不等不回退名称', () {
      const degreeCourses = [
        {'courseName': '高等数学 A[1]', 'courseCode': 'CS101'},
      ];
      expect(
        isDegreeCourseRow({
          'courseName': '别的课名',
          'courseCode': 'CS101',
        }, degreeCourses),
        true,
      );
      expect(
        isDegreeCourseRow({
          'courseName': '高等数学 A[1]',
          'courseCode': 'CS102',
        }, degreeCourses),
        false,
      );
    });

    test('缺代码时按去空白名称匹配，空清单与空名称返回 false', () {
      const degreeCourses = [
        {'courseName': '线性代数', 'courseCode': 'CS201'},
      ];
      expect(
        isDegreeCourseRow({
          'courseName': '线性 代数',
          'courseCode': '',
        }, degreeCourses),
        true,
      );
      expect(isDegreeCourseRow({'courseName': '线性代数'}, const []), false);
      expect(isDegreeCourseRow({'courseName': '  '}, degreeCourses), false);
    });

    test('flagDegreeCourses 追加 isDegree 且不改动源行与顺序', () {
      final courses = [
        {'courseName': '高等数学A[1]', 'score': 90.0},
        {'courseName': '体育（一）', 'score': 88.0},
      ];
      final rows = flagDegreeCourses(courses, const [
        {'courseName': '高等数学A[1]'},
      ]);
      expect(rows[0]['isDegree'], true);
      expect(rows[0]['score'], 90.0);
      expect(rows[1]['isDegree'], false);
      expect(courses[0].containsKey('isDegree'), false);
    });
  });

  group('培养方案匹配口径（C-42）', () {
    const plans = [
      {'major': '计算机科学与技术', 'degreeCourses': <Object?>[]},
      {'major': '计算机', 'degreeCourses': <Object?>[]},
      {'major': '软件工程', 'degreeCourses': <Object?>[]},
    ];

    test('精确相等立即命中', () {
      final result = lookupDegreePlan('计算机', plans);
      expect(result.index, 1);
      expect(result.major, '计算机');
      expect(result.plan!['major'], '计算机');
    });

    test('双向包含命中，取归一化名称最长者', () {
      expect(lookupDegreePlan('计算机科学与技术（本科）', plans).index, 0);
      expect(lookupDegreePlan('计算机类', plans).index, 1);
      expect(lookupDegreePlan('软件工程专业', plans).index, 2);
    });

    test('同长命中保留先出现的方案', () {
      final tie = [
        {'major': 'abc'},
        {'major': 'bcd'},
      ];
      expect(lookupDegreePlan('abcd', tie).index, 0);
    });

    test('null、空白专业与空白方案名都不命中', () {
      final withBlank = [
        {'major': '  '},
        ...plans,
      ];
      final none = lookupDegreePlan(null, withBlank);
      expect(none.hasPlan, false);
      expect(none.index, -1);
      expect(none.major, '');
      expect(lookupDegreePlan('   ', withBlank).hasPlan, false);
      expect(lookupDegreePlan('计算机', withBlank).index, 2);
    });
  });

  group('flow v2 plan_lookup / degree_match', () {
    test('degree_match 输出标记行与命中数，支持自定义字段名', () async {
      final out = await _run(
        [
          {
            'id': 'dm',
            'op': 'degree_match',
            'courses': 'courses',
            'degreeCourses': 'degreeList',
            'nameField': 'name',
            'codeField': 'code',
            'saveRowsAs': 'rows',
            'saveDegreeCountAs': 'degreeCount',
          },
          {'id': 'e1', 'op': 'emit', 'input': 'rows', 'saveAs': 'rows'},
          {
            'id': 'e2',
            'op': 'emit',
            'input': 'degreeCount',
            'saveAs': 'degreeCount',
          },
        ],
        vars: {
          'courses': [
            {'name': '高等数学A', 'code': 'CS101', 'score': 92.0},
            {'name': '体育（一）', 'code': 'PE101', 'score': 90.0},
          ],
          'degreeList': [
            {'name': '高等数学 A', 'code': 'CS101'},
          ],
        },
      );
      final rows = out['rows']! as List;
      expect((rows[0]! as Map)['isDegree'], true);
      expect((rows[1]! as Map)['isDegree'], false);
      expect(out['degreeCount'], 1);
    });

    test('plan_lookup 输出方案、下标、专业名与课程列表', () async {
      final out = await _run(
        [
          {
            'id': 'pl',
            'op': 'plan_lookup',
            'major': 'major',
            'plans': 'plans',
            'savePlanAs': 'plan',
            'savePlanIndexAs': 'planIndex',
            'savePlanMajorAs': 'planMajor',
            'saveHasPlanAs': 'hasPlan',
            'saveCoursesAs': 'planCourses',
          },
          {
            'id': 'e1',
            'op': 'emit',
            'input': 'planIndex',
            'saveAs': 'planIndex',
          },
          {
            'id': 'e2',
            'op': 'emit',
            'input': 'planMajor',
            'saveAs': 'planMajor',
          },
          {'id': 'e3', 'op': 'emit', 'input': 'hasPlan', 'saveAs': 'hasPlan'},
          {
            'id': 'e4',
            'op': 'emit',
            'input': 'planCourses',
            'saveAs': 'planCourses',
          },
        ],
        vars: {
          'major': '计算机科学与技术专业',
          'plans': [
            {
              'major': '计算机科学与技术',
              'degreeCourses': [
                {'courseName': '高等数学A[1]'},
              ],
            },
            {'major': '软件工程'},
          ],
        },
      );
      expect(out['planIndex'], 0);
      expect(out['planMajor'], '计算机科学与技术');
      expect(out['hasPlan'], true);
      expect((out['planCourses']! as List).length, 1);
    });

    test('未命中时 plan_lookup 给出空方案与空课程列表', () async {
      final out = await _run(
        [
          {
            'id': 'pl',
            'op': 'plan_lookup',
            'major': 'major',
            'plans': 'plans',
            'savePlanIndexAs': 'planIndex',
            'saveHasPlanAs': 'hasPlan',
            'saveCoursesAs': 'planCourses',
          },
          {
            'id': 'e1',
            'op': 'emit',
            'input': 'planIndex',
            'saveAs': 'planIndex',
          },
          {'id': 'e2', 'op': 'emit', 'input': 'hasPlan', 'saveAs': 'hasPlan'},
          {
            'id': 'e3',
            'op': 'emit',
            'input': 'planCourses',
            'saveAs': 'planCourses',
          },
        ],
        vars: {
          'major': '外语',
          'plans': [
            {'major': '计算机科学与技术'},
          ],
        },
      );
      expect(out['planIndex'], -1);
      expect(out['hasPlan'], false);
      expect(out['planCourses'], isEmpty);
    });

    test('运行期错误：输入非数组、缺变量、方案数超限', () async {
      Future<PluginFailure> failureFor(
        List<Map<String, Object?>> steps,
        Map<String, Object?> vars,
      ) async {
        try {
          await _run(steps, vars: vars);
        } on PluginFailure catch (failure) {
          return failure;
        }
        fail('预期抛出 PluginFailure');
      }

      final notList = await failureFor(
        [
          {
            'id': 'dm',
            'op': 'degree_match',
            'courses': 'courses',
            'degreeCourses': 'degreeList',
            'saveRowsAs': 'rows',
          },
        ],
        {'courses': 'x', 'degreeList': const <Object?>[]},
      );
      expect(notList.code, 'FLOW_INPUT_INVALID');

      final missingMajor = await failureFor(
        [
          {
            'id': 'pl',
            'op': 'plan_lookup',
            'major': 'missingMajor',
            'plans': 'plans',
            'saveHasPlanAs': 'hasPlan',
          },
        ],
        {'plans': const <Object?>[]},
      );
      expect(missingMajor.code, 'FLOW_VARIABLE_MISSING');

      final tooManyPlans = await failureFor(
        [
          {
            'id': 'pl',
            'op': 'plan_lookup',
            'major': 'major',
            'plans': 'plans',
            'saveHasPlanAs': 'hasPlan',
          },
        ],
        {
          'major': '计算机',
          'plans': [
            for (var i = 0; i < 201; i++) {'major': '计算机$i'},
          ],
        },
      );
      expect(tooManyPlans.code, 'FLOW_INPUT_INVALID');

      for (final badMajor in <Object?>[
        123,
        1.5,
        true,
        {'major': 'x'},
        ['x'],
      ]) {
        final invalidMajor = await failureFor(
          [
            {
              'id': 'pl',
              'op': 'plan_lookup',
              'major': 'major',
              'plans': 'plans',
              'saveHasPlanAs': 'hasPlan',
            },
          ],
          {
            'major': badMajor,
            'plans': [
              {'major': '计算机科学与技术'},
            ],
          },
        );
        expect(invalidMajor.code, 'FLOW_INPUT_INVALID');
      }

      final nullMajor = await _run(
        [
          {
            'id': 'pl',
            'op': 'plan_lookup',
            'major': 'major',
            'plans': 'plans',
            'saveHasPlanAs': 'hasPlan',
            'savePlanIndexAs': 'planIndex',
          },
          {'id': 'e1', 'op': 'emit', 'input': 'hasPlan', 'saveAs': 'hasPlan'},
          {
            'id': 'e2',
            'op': 'emit',
            'input': 'planIndex',
            'saveAs': 'planIndex',
          },
        ],
        vars: {
          'major': null,
          'plans': [
            {'major': '计算机科学与技术'},
          ],
        },
      );
      expect(nullMajor['hasPlan'], false);
      expect(nullMajor['planIndex'], -1);
    });

    test('解析期错误：未知键、非法字段名、缺少输出', () {
      PluginFailure parseFailure(List<Map<String, Object?>> steps) {
        try {
          _flow(steps);
        } on PluginFailure catch (failure) {
          return failure;
        }
        fail('预期解析期 PluginFailure');
      }

      expect(
        parseFailure([
          {
            'id': 'dm',
            'op': 'degree_match',
            'courses': 'courses',
            'degreeCourses': 'degreeList',
            'saveRowsAs': 'rows',
            'extra': true,
          },
        ]).code,
        'FLOW_INVALID',
      );
      expect(
        parseFailure([
          {
            'id': 'dm',
            'op': 'degree_match',
            'courses': 'courses',
            'degreeCourses': 'degreeList',
            'nameField': 'bad field',
            'saveRowsAs': 'rows',
          },
        ]).code,
        'FLOW_INVALID',
      );
      expect(
        parseFailure([
          {'id': 'pl', 'op': 'plan_lookup', 'major': 'major', 'plans': 'plans'},
        ]).code,
        'FLOW_INVALID',
      );
    });
  });
}
