import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) async {
    throw StateError('列表与日期运算不应发起网络请求');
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
    pluginId: 'org.example.list',
    prompts: (_) async => const <String, String>{},
    initialVars: vars,
  );
  return result.outputs;
}

/// 合成考试行：id、开始时间与阶段都是测试固定值。
const List<Map<String, Object?>> _exams = [
  {'id': 'e1', 'startsAt': '2026-12-27T09:00:00', 'phase': 'upcoming'},
  {'id': 'e2', 'startsAt': '2027-01-16T10:00:00', 'phase': 'upcoming'},
  {'id': 'e3', 'startsAt': '2027-01-17T09:00:00', 'phase': 'upcoming'},
  {'id': 'e4', 'startsAt': null, 'phase': 'upcoming'},
  {'id': 'e5', 'startsAt': '2026-12-26T08:00:00', 'phase': 'ongoing'},
  {'id': 'e6', 'startsAt': '2026-12-20T08:00:00', 'phase': 'ended'},
];

const String _nowIso = '2026-12-26T10:00:00';

void main() {
  group('sort_list', () {
    test('E-34：按 startsAt 升序、null 排最后', () async {
      final result = await _run(
        [
          {
            'id': 'sorted',
            'op': 'sort_list',
            'input': 'exams',
            'keys': [
              {'field': 'startsAt', 'order': 'asc', 'kind': 'dateTime'},
            ],
            'saveAs': 'sorted',
          },
          {'id': 'out', 'op': 'emit', 'input': 'sorted', 'saveAs': 'rows'},
        ],
        vars: {'exams': _exams},
      );
      final rows = (result['rows'] as List).cast<Map<String, Object?>>();
      expect(rows.map((row) => row['id']), [
        'e6',
        'e5',
        'e1',
        'e2',
        'e3',
        'e4',
      ]);
    });

    test('G-58：按 startDate 倒序，缺失键值可放到最前', () async {
      Future<List<Object?>> ids(String missing) async {
        final result = await _run(
          [
            {
              'id': 'sorted',
              'op': 'sort_list',
              'input': 'semesters',
              'keys': [
                {'field': 'startDate', 'order': 'desc', 'missing': missing},
              ],
              'saveAs': 'sorted',
            },
            {'id': 'out', 'op': 'emit', 'input': 'sorted', 'saveAs': 'rows'},
          ],
          vars: {
            'semesters': [
              {'id': 's1', 'startDate': '2026-02-20'},
              {'id': 's2', 'startDate': '2026-08-31'},
              {'id': 's3'},
              {'id': 's4', 'startDate': '2027-02-22'},
            ],
          },
        );
        final rows = (result['rows'] as List).cast<Map<String, Object?>>();
        return rows.map((row) => row['id']).toList();
      }

      expect(await ids('last'), ['s4', 's2', 's1', 's3']);
      expect(await ids('first'), ['s3', 's4', 's2', 's1']);
    });

    test('数字按键值大小排序而不是字典序', () async {
      final result = await _run(
        [
          {
            'id': 'sorted',
            'op': 'sort_list',
            'input': 'rows',
            'keys': [
              {'field': 'credit', 'kind': 'number'},
            ],
            'saveAs': 'sorted',
          },
          {'id': 'out', 'op': 'emit', 'input': 'sorted', 'saveAs': 'rows'},
        ],
        vars: {
          'rows': [
            {'credit': '10'},
            {'credit': '9.5'},
            {'credit': 2},
          ],
        },
      );
      final sorted = (result['rows'] as List).cast<Map<String, Object?>>();
      expect(sorted.map((row) => row['credit']), [2, '9.5', '10']);
    });

    test('相同键值保持原顺序，且不改动源变量', () async {
      final result = await _run(
        [
          {
            'id': 'sorted',
            'op': 'sort_list',
            'input': 'rows',
            'keys': [
              {'field': 'group'},
            ],
            'saveAs': 'sorted',
          },
          {
            'id': 'outSorted',
            'op': 'emit',
            'input': 'sorted',
            'saveAs': 'sorted',
          },
          {
            'id': 'outSource',
            'op': 'emit',
            'input': 'rows',
            'saveAs': 'source',
          },
        ],
        vars: {
          'rows': [
            {'id': 'a', 'group': 'x'},
            {'id': 'b', 'group': 'x'},
            {'id': 'c', 'group': 'x'},
          ],
        },
      );
      expect(
        (result['sorted'] as List).cast<Map<String, Object?>>().map(
          (r) => r['id'],
        ),
        ['a', 'b', 'c'],
      );
      expect(
        (result['source'] as List).cast<Map<String, Object?>>().map(
          (r) => r['id'],
        ),
        ['a', 'b', 'c'],
      );
    });

    test('多键排序：先组后分数', () async {
      final result = await _run(
        [
          {
            'id': 'sorted',
            'op': 'sort_list',
            'input': 'rows',
            'keys': [
              {'field': 'group'},
              {'field': 'score', 'order': 'desc', 'kind': 'number'},
            ],
            'saveAs': 'sorted',
          },
          {'id': 'out', 'op': 'emit', 'input': 'sorted', 'saveAs': 'rows'},
        ],
        vars: {
          'rows': [
            {'id': 'a', 'group': 'y', 'score': 80},
            {'id': 'b', 'group': 'x', 'score': 70},
            {'id': 'c', 'group': 'x', 'score': 95},
          ],
        },
      );
      final rows = (result['rows'] as List).cast<Map<String, Object?>>();
      expect(rows.map((row) => row['id']), ['c', 'b', 'a']);
    });

    test('非数组输入与非法键在运行/解析期被拒绝', () async {
      Object? runtimeFailure;
      try {
        await _run(
          [
            {
              'id': 'sorted',
              'op': 'sort_list',
              'input': 'rows',
              'keys': [
                {'field': 'id'},
              ],
              'saveAs': 'sorted',
            },
          ],
          vars: {'rows': 'not-a-list'},
        );
      } on PluginFailure catch (error) {
        runtimeFailure = error.code;
      }
      expect(runtimeFailure, 'FLOW_INPUT_INVALID');

      for (final step in <Map<String, Object?>>[
        {
          'id': 'sorted',
          'op': 'sort_list',
          'input': 'rows',
          'keys': const [],
          'saveAs': 'sorted',
        },
        {
          'id': 'sorted',
          'op': 'sort_list',
          'input': 'rows',
          'keys': [
            {'field': 'id', 'order': 'down'},
          ],
          'saveAs': 'sorted',
        },
        {
          'id': 'sorted',
          'op': 'sort_list',
          'input': 'rows',
          'keys': [
            {'field': 'id', 'kind': 'money'},
          ],
          'saveAs': 'sorted',
        },
        {
          'id': 'sorted',
          'op': 'sort_list',
          'input': 'rows',
          'keys': [
            {'field': 'id', 'missing': 'middle'},
          ],
          'saveAs': 'sorted',
        },
      ]) {
        expect(
          () => _flow([step]),
          throwsA(
            isA<PluginFailure>().having(
              (failure) => failure.code,
              'code',
              'FLOW_INVALID',
            ),
          ),
        );
      }
    });
  });

  group('fallback_value（G-18 范围失效回退）', () {
    Future<Object?> scope({
      required Map<String, Object?> vars,
      String? input = 'selected',
      String? allowedVar = 'ids',
      Object? fallback = 'all',
    }) async {
      final step = <String, Object?>{
        'id': 'scope',
        'op': 'fallback_value',
        'input': input ?? 'missingVar',
        'fallback': fallback,
        'saveAs': 'scope',
      };
      if (allowedVar != null) step['allowedVar'] = allowedVar;
      final result = await _run([
        step,
        {'id': 'out', 'op': 'emit', 'input': 'scope', 'saveAs': 'scope'},
      ], vars: vars);
      return result['scope'];
    }

    const ids = {
      'ids': ['s1', 's2'],
    };

    test('值仍存在时原样保留，消失时回退', () async {
      expect(await scope(vars: {...ids, 'selected': 's2'}), 's2');
      expect(await scope(vars: {...ids, 'selected': 's3'}), 'all');
    });

    test('变量缺失、空串与允许列表缺失都回退', () async {
      expect(await scope(vars: ids), 'all');
      expect(await scope(vars: {...ids, 'selected': '  '}), 'all');
      expect(await scope(vars: {'selected': 's2'}), 'all');
    });

    test('不声明 allowedVar 时只做非空校验', () async {
      expect(await scope(vars: {'selected': 's9'}, allowedVar: null), 's9');
      expect(await scope(vars: const {}, allowedVar: null), 'all');
    });

    test('非标量 fallback 在解析期被拒绝', () {
      expect(
        () => _flow([
          {
            'id': 'scope',
            'op': 'fallback_value',
            'input': 'selected',
            'fallback': ['a'],
            'saveAs': 'scope',
          },
        ]),
        throwsA(
          isA<PluginFailure>().having(
            (failure) => failure.code,
            'code',
            'FLOW_INVALID',
          ),
        ),
      );
    });
  });

  group('filter_list 成员与日期窗口', () {
    test('inVar：按标量列表成员过滤', () async {
      final result = await _run(
        [
          {
            'id': 'kept',
            'op': 'filter_list',
            'input': 'rows',
            'field': 'id',
            'inVar': 'ids',
            'saveAs': 'kept',
          },
          {'id': 'out', 'op': 'emit', 'input': 'kept', 'saveAs': 'rows'},
        ],
        vars: {
          'rows': [
            {'id': 'a'},
            {'id': 'b'},
            {'id': null},
          ],
          'ids': ['b'],
        },
      );
      final rows = (result['rows'] as List).cast<Map<String, Object?>>();
      expect(rows.map((row) => row['id']), ['b']);
    });

    test('G-58：inFieldVar 取另一列表的列做成员过滤，再按日期倒序', () async {
      final result = await _run(
        [
          {
            'id': 'withGrades',
            'op': 'filter_list',
            'input': 'semesters',
            'field': 'id',
            'inFieldVar': 'grades',
            'inField': 'semesterId',
            'saveAs': 'withGrades',
          },
          {
            'id': 'sorted',
            'op': 'sort_list',
            'input': 'withGrades',
            'keys': [
              {'field': 'startDate', 'order': 'desc'},
            ],
            'saveAs': 'sorted',
          },
          {'id': 'out', 'op': 'emit', 'input': 'sorted', 'saveAs': 'rows'},
        ],
        vars: {
          'semesters': [
            {'id': 's1', 'startDate': '2026-02-20'},
            {'id': 's2', 'startDate': '2026-08-31'},
            {'id': 's3', 'startDate': '2027-02-22'},
          ],
          'grades': [
            {'semesterId': 's2'},
            {'semesterId': 's3'},
            {'semesterId': 's3'},
          ],
        },
      );
      final rows = (result['rows'] as List).cast<Map<String, Object?>>();
      expect(rows.map((row) => row['id']), ['s3', 's2']);
    });

    test('E-37：21 天窗口包含边界，null 与窗口外被排除', () async {
      final result = await _run(
        [
          {
            'id': 'upper',
            'op': 'date_math',
            'input': 'nowIso',
            'offsetDays': 21,
            'format': 'isoDateTime',
            'saveAs': 'upperIso',
          },
          {
            'id': 'window',
            'op': 'filter_list',
            'input': 'exams',
            'field': 'startsAt',
            'afterVar': 'nowIso',
            'beforeVar': 'upperIso',
            'saveAs': 'window',
          },
          {
            'id': 'ongoing',
            'op': 'filter_list',
            'input': 'exams',
            'field': 'phase',
            'equals': 'ongoing',
            'saveAs': 'ongoing',
          },
          {
            'id': 'merged',
            'op': 'append_list',
            'inputs': ['window', 'ongoing'],
            'uniqueBy': 'id',
            'saveAs': 'upcoming',
          },
          {'id': 'out', 'op': 'emit', 'input': 'upcoming', 'saveAs': 'rows'},
        ],
        vars: {'exams': _exams, 'nowIso': _nowIso},
      );
      final rows = (result['rows'] as List).cast<Map<String, Object?>>();
      expect(rows.map((row) => row['id']), ['e1', 'e2', 'e5']);
    });

    test('inclusive:false 时边界被排除', () async {
      final result = await _run(
        [
          {
            'id': 'upper',
            'op': 'date_math',
            'input': 'nowIso',
            'offsetDays': 21,
            'format': 'isoDateTime',
            'saveAs': 'upperIso',
          },
          {
            'id': 'window',
            'op': 'filter_list',
            'input': 'exams',
            'field': 'startsAt',
            'afterVar': 'nowIso',
            'beforeVar': 'upperIso',
            'inclusive': false,
            'saveAs': 'window',
          },
          {'id': 'out', 'op': 'emit', 'input': 'window', 'saveAs': 'rows'},
        ],
        vars: {'exams': _exams, 'nowIso': _nowIso},
      );
      final rows = (result['rows'] as List).cast<Map<String, Object?>>();
      expect(rows.map((row) => row['id']), ['e1']);
    });

    test('成员过滤与日期窗口互斥、inField 依赖 inFieldVar 在解析期拒绝', () {
      for (final step in <Map<String, Object?>>[
        {
          'id': 'f',
          'op': 'filter_list',
          'input': 'rows',
          'field': 'id',
          'inVar': 'ids',
          'afterVar': 'nowIso',
          'saveAs': 'f',
        },
        {
          'id': 'f',
          'op': 'filter_list',
          'input': 'rows',
          'field': 'id',
          'inField': 'semesterId',
          'saveAs': 'f',
        },
        {
          'id': 'f',
          'op': 'filter_list',
          'input': 'rows',
          'field': 'id',
          'inVar': 'ids',
          'inFieldVar': 'grades',
          'inField': 'semesterId',
          'saveAs': 'f',
        },
        {
          'id': 'f',
          'op': 'filter_list',
          'input': 'rows',
          'field': 'id',
          'afterVar': 'nowIso',
          'inclusive': 'yes',
          'saveAs': 'f',
        },
      ]) {
        expect(
          () => _flow([step]),
          throwsA(
            isA<PluginFailure>().having(
              (failure) => failure.code,
              'code',
              'FLOW_INVALID',
            ),
          ),
        );
      }
    });
  });

  group('E-36 空态判定', () {
    test('count_list.saveNonEmptyAs 直接给布尔', () async {
      Future<Object?> flag(List<Object?> rows) async {
        final result = await _run(
          [
            {
              'id': 'count',
              'op': 'count_list',
              'input': 'rows',
              'saveNonEmptyAs': 'hasAny',
            },
            {'id': 'out', 'op': 'emit', 'input': 'hasAny', 'saveAs': 'hasAny'},
          ],
          vars: {'rows': rows},
        );
        return result['hasAny'];
      }

      expect(await flag(const []), isFalse);
      expect(
        await flag(const [
          {'id': 'a'},
        ]),
        isTrue,
      );
    });
  });

  group('filter_list fields/optionalVars', () {
    const rows = [
      {
        'courseName': '高等数学',
        'courseType': '必修',
        'nature': '学科基础',
        'passed': true,
      },
      {
        'courseName': '体育（一）',
        'courseType': '必修',
        'nature': '通识',
        'passed': false,
      },
      {
        'courseName': '创新实践',
        'courseType': '任选',
        'nature': '素拓',
        'passed': true,
      },
    ];

    test('G-44：courseType+nature 拼接后包含匹配', () async {
      final result = await _run(
        [
          {
            'id': 'f',
            'op': 'filter_list',
            'input': 'rows',
            'fields': ['courseType', 'nature'],
            'contains': '学科',
            'saveAs': 'kept',
          },
          {'id': 'out', 'op': 'emit', 'input': 'kept', 'saveAs': 'kept'},
        ],
        vars: {'rows': rows},
      );
      final kept = (result['kept'] as List).cast<Map>();
      expect(kept.map((row) => row['courseName']), ['高等数学']);
    });

    test('G-44：体育按课程名包含匹配', () async {
      final result = await _run(
        [
          {
            'id': 'f',
            'op': 'filter_list',
            'input': 'rows',
            'field': 'courseName',
            'contains': '体育',
            'saveAs': 'kept',
          },
          {'id': 'out', 'op': 'emit', 'input': 'kept', 'saveAs': 'kept'},
        ],
        vars: {'rows': rows},
      );
      expect((result['kept'] as List).length, 1);
    });

    test('optionalVars：条件变量缺失/null/空白时该谓词不生效', () async {
      Future<List<Object?>> run(Object? type, Object? query) async {
        final result = await _run(
          [
            {
              'id': 'type',
              'op': 'filter_list',
              'input': 'rows',
              'fields': ['courseType', 'nature'],
              'containsVar': 'typeToken',
              'optionalVars': true,
              'saveAs': 'byType',
            },
            {
              'id': 'query',
              'op': 'filter_list',
              'input': 'byType',
              'field': 'courseName',
              'containsVar': 'keyword',
              'optionalVars': true,
              'saveAs': 'byQuery',
            },
            {'id': 'out', 'op': 'emit', 'input': 'byQuery', 'saveAs': 'rows'},
          ],
          vars: {'rows': rows, 'typeToken': type, 'keyword': query},
        );
        return result['rows'] as List<Object?>;
      }

      expect((await run('', '')).length, 3);
      expect((await run(null, null)).length, 3);
      expect((await run('任选', '')).length, 1);
      expect((await run('', '数学')).length, 1);
      expect((await run('必修', '体育')).length, 1);
    });

    test('optionalVars=false 保持旧行为：变量缺失时过滤为空', () async {
      final result = await _run(
        [
          {
            'id': 'f',
            'op': 'filter_list',
            'input': 'rows',
            'field': 'courseName',
            'containsVar': 'keyword',
            'saveAs': 'kept',
          },
          {'id': 'out', 'op': 'emit', 'input': 'kept', 'saveAs': 'kept'},
        ],
        vars: {'rows': rows},
      );
      expect(result['kept'], isEmpty);
    });

    test('trimVar：关键词首尾空白不影响包含匹配', () async {
      final result = await _run(
        [
          {
            'id': 'f',
            'op': 'filter_list',
            'input': 'rows',
            'field': 'courseName',
            'containsVar': 'keyword',
            'trimVar': true,
            'optionalVars': true,
            'saveAs': 'kept',
          },
          {'id': 'out', 'op': 'emit', 'input': 'kept', 'saveAs': 'kept'},
        ],
        vars: {'rows': rows, 'keyword': '  数学  '},
      );
      expect((result['kept'] as List).length, 1);
    });

    test('field 与 fields 互斥、日期窗口只允许单字段', () {
      expect(
        () => _flow([
          {
            'id': 'f',
            'op': 'filter_list',
            'input': 'rows',
            'field': 'courseName',
            'trimVar': true,
            'saveAs': 'kept',
          },
        ]),
        throwsA(
          isA<PluginFailure>().having((e) => e.code, 'code', 'FLOW_INVALID'),
        ),
      );
      expect(
        () => _flow([
          {
            'id': 'f',
            'op': 'filter_list',
            'input': 'rows',
            'field': 'courseName',
            'fields': ['courseType', 'nature'],
            'contains': '必修',
            'saveAs': 'kept',
          },
        ]),
        throwsA(
          isA<PluginFailure>().having((e) => e.code, 'code', 'FLOW_INVALID'),
        ),
      );
      expect(
        () => _flow([
          {
            'id': 'f',
            'op': 'filter_list',
            'input': 'rows',
            'fields': ['courseType', 'nature'],
            'afterVar': 'from',
            'saveAs': 'kept',
          },
        ]),
        throwsA(
          isA<PluginFailure>().having((e) => e.code, 'code', 'FLOW_INVALID'),
        ),
      );
    });
  });

  group('sort_list fieldVar/orderVar', () {
    const rows = [
      {'name': '甲', 'score': 60, 'credit': 3},
      {'name': '乙', 'score': 90, 'credit': 1},
      {'name': '丙', 'score': 75, 'credit': 2},
    ];

    Future<List<Object?>> sortWith(String? field, String? order) async {
      final result = await _run(
        [
          {
            'id': 'sorted',
            'op': 'sort_list',
            'input': 'rows',
            'keys': [
              {
                'fieldVar': 'sortField',
                'orderVar': 'sortOrder',
                'kind': 'number',
              },
            ],
            'saveAs': 'sorted',
          },
          {'id': 'out', 'op': 'emit', 'input': 'sorted', 'saveAs': 'rows'},
        ],
        vars: {'rows': rows, 'sortField': ?field, 'sortOrder': ?order},
      );
      return result['rows'] as List<Object?>;
    }

    test('字段名与方向由变量给出', () async {
      final desc = (await sortWith('score', 'desc')).cast<Map>();
      expect(desc.map((row) => row['name']), ['乙', '丙', '甲']);
      final byCredit = (await sortWith('credit', 'asc')).cast<Map>();
      expect(byCredit.map((row) => row['name']), ['乙', '丙', '甲']);
    });

    test('字段变量为空或缺失时保持原顺序（中性）', () async {
      final empty = (await sortWith('', 'desc')).cast<Map>();
      expect(empty.map((row) => row['name']), ['甲', '乙', '丙']);
      final missing = (await sortWith(null, null)).cast<Map>();
      expect(missing.map((row) => row['name']), ['甲', '乙', '丙']);
    });

    test('field 与 fieldVar、order 与 orderVar 不能同时声明', () {
      expect(
        () => _flow([
          {
            'id': 's',
            'op': 'sort_list',
            'input': 'rows',
            'keys': [
              {'field': 'score', 'fieldVar': 'sortField'},
            ],
            'saveAs': 'sorted',
          },
        ]),
        throwsA(
          isA<PluginFailure>().having((e) => e.code, 'code', 'FLOW_INVALID'),
        ),
      );
      expect(
        () => _flow([
          {
            'id': 's',
            'op': 'sort_list',
            'input': 'rows',
            'keys': [
              {'field': 'score', 'order': 'desc', 'orderVar': 'sortOrder'},
            ],
            'saveAs': 'sorted',
          },
        ]),
        throwsA(
          isA<PluginFailure>().having((e) => e.code, 'code', 'FLOW_INVALID'),
        ),
      );
    });
  });
}
