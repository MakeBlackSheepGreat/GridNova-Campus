import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/row_metrics.dart';

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) async {
    throw StateError('行运算不应发起网络请求');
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
  final result = await _flow(steps).run(
    broker: HostBroker(
      transport: _NoTransport(),
      grants: const <String, PluginGrant>{},
    ),
    pluginId: 'org.example.rows',
    prompts: (_) async => const <String, String>{},
    initialVars: vars,
  );
  return result.outputs;
}

Future<PluginFailure> _failureFor(
  List<Map<String, Object?>> steps, {
  Map<String, Object?> vars = const {},
}) async {
  try {
    await _run(steps, vars: vars);
  } on PluginFailure catch (failure) {
    return failure;
  }
  fail('预期抛出 PluginFailure');
}

void main() {
  group('limit_list', () {
    test('按输入顺序保留前 max 项，超限静默截断', () async {
      final out = await _run(
        [
          {
            'id': 'l',
            'op': 'limit_list',
            'input': 'items',
            'max': 2,
            'saveAs': 'limited',
          },
          {'id': 'e', 'op': 'emit', 'input': 'limited', 'saveAs': 'limited'},
        ],
        vars: {
          'items': [
            {'id': 1},
            {'id': 2},
            {'id': 3},
          ],
        },
      );
      final limited = out['limited']! as List;
      expect(limited.length, 2);
      expect((limited.first! as Map)['id'], 1);
      expect((limited.last! as Map)['id'], 2);
    });

    test('不足 max 时原样返回，空数组返回空', () async {
      final out = await _run(
        [
          {
            'id': 'l',
            'op': 'limit_list',
            'input': 'items',
            'max': 8,
            'saveAs': 'limited',
          },
          {'id': 'e', 'op': 'emit', 'input': 'limited', 'saveAs': 'limited'},
        ],
        vars: {
          'items': [1],
        },
      );
      expect((out['limited']! as List).length, 1);
    });

    test('输入非数组或变量缺失明确报错', () async {
      final notList = await _failureFor(
        [
          {
            'id': 'l',
            'op': 'limit_list',
            'input': 'items',
            'max': 3,
            'saveAs': 'limited',
          },
        ],
        vars: {'items': 'x'},
      );
      expect(notList.code, 'FLOW_INPUT_INVALID');
      final missing = await _failureFor([
        {
          'id': 'l',
          'op': 'limit_list',
          'input': 'items',
          'max': 3,
          'saveAs': 'limited',
        },
      ]);
      expect(missing.code, 'FLOW_VARIABLE_MISSING');
    });
  });

  group('group_rows', () {
    const rows = [
      {
        'courseCode': ' CS1 ',
        'courseName': '高等 数学',
        'credit': 5.0,
        'hours': 80,
      },
      {'courseCode': 'CS1', 'courseName': '高等数学', 'credit': 5.0, 'hours': 80},
      {'courseCode': '', 'courseName': '体育', 'credit': 1.0, 'hours': 32},
      {'courseCode': '', 'courseName': '体 育', 'credit': 1.0, 'hours': 32},
    ];

    test('按 code 与非空白名称合并，保留原条数与求和', () async {
      final out = await _run(
        [
          {
            'id': 'g',
            'op': 'group_rows',
            'input': 'rows',
            'keyFields': ['courseCode', 'courseName'],
            'nameField': 'courseName',
            'ignoreWhitespace': true,
            'countAs': 'rawCount',
            'sumFields': {'credit': 'creditSum', 'hours': 'hoursSum'},
            'firstRowAs': 'row',
            'saveAs': 'merged',
          },
          {'id': 'e', 'op': 'emit', 'input': 'merged', 'saveAs': 'merged'},
        ],
        vars: {'rows': rows},
      );
      final merged = out['merged']! as List;
      expect(merged.length, 2);
      expect((merged[0]! as Map)['semester'], isNull);
      expect((merged[0]! as Map)['courseCode'], 'CS1');
      expect((merged[0]! as Map)['courseName'], '高等 数学');
      expect((merged[0]! as Map)['rawCount'], 2);
      expect((merged[0]! as Map)['creditSum'], 10.0);
      expect((merged[0]! as Map)['hoursSum'], 160.0);
      expect(((merged[0]! as Map)['row']! as Map)['courseCode'], ' CS1 ');
      expect((merged[1]! as Map)['rawCount'], 2);
      expect((merged[1]! as Map)['creditSum'], 2.0);
    });

    test('unifyHyphens 把全角破折号与连字符视为同一课程', () {
      const hyphenRows = [
        {'courseCode': 'M1', 'courseName': '高等—数学'},
        {'courseCode': 'M1', 'courseName': '高等–数学'},
        {'courseCode': 'M1', 'courseName': '高等-数学'},
      ];
      expect(
        groupRows(
          hyphenRows,
          keyFields: const ['courseCode', 'courseName'],
          nameField: 'courseName',
        ).length,
        3,
      );
      expect(
        groupRows(
          hyphenRows,
          keyFields: const ['courseCode', 'courseName'],
          nameField: 'courseName',
          unifyHyphens: true,
        ).length,
        1,
      );
    });

    test('关闭去空白时不同的空格写法不合并', () async {
      final merged = groupRows(
        rows,
        keyFields: const ['courseCode', 'courseName'],
        nameField: 'courseName',
      );
      expect(merged.length, 4);
    });

    test('键值含分隔符时不串组（结构化键）', () {
      final merged = groupRows(
        [
          {'a': 'x\u001fy', 'b': ''},
          {'a': 'x', 'b': 'y'},
        ],
        keyFields: const ['a', 'b'],
      );
      expect(merged.length, 2);
    });

    test('首行键与原字段保持不变，sumFields 缺字段按 0 计', () async {
      final merged = groupRows(
        [
          {'code': 'A', 'name': '课程', 'credit': 2.0},
          {'code': 'A', 'name': '课程'},
        ],
        keyFields: const ['code', 'name'],
        sumFields: const {'credit': 'creditSum', 'hours': 'hoursSum'},
        countAs: 'n',
        firstRowAs: 'head',
      );
      expect((merged.single['head']! as Map)['credit'], 2.0);
      expect(merged.single['n'], 2);
      expect(merged.single['creditSum'], 2.0);
      expect(merged.single['hoursSum'], 0.0);
    });

    test('解析期拒绝非法 keyFields、同名输出与非法 sumFields', () {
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
            'id': 'g',
            'op': 'group_rows',
            'input': 'rows',
            'keyFields': <Object?>[],
            'saveAs': 'merged',
          },
        ]).code,
        'FLOW_INVALID',
      );
      expect(
        parseFailure([
          {
            'id': 'g',
            'op': 'group_rows',
            'input': 'rows',
            'keyFields': ['a', 'a'],
            'saveAs': 'merged',
          },
        ]).code,
        'FLOW_INVALID',
      );
      expect(
        parseFailure([
          {
            'id': 'g',
            'op': 'group_rows',
            'input': 'rows',
            'keyFields': ['a'],
            'countAs': 'row',
            'firstRowAs': 'row',
            'saveAs': 'merged',
          },
        ]).code,
        'FLOW_INVALID',
      );
      expect(
        parseFailure([
          {
            'id': 'g',
            'op': 'group_rows',
            'input': 'rows',
            'keyFields': ['a'],
            'sumFields': {'credit': 'row'},
            'saveAs': 'merged',
          },
        ]).code,
        'FLOW_INVALID',
      );
      expect(
        parseFailure([
          {
            'id': 'g',
            'op': 'group_rows',
            'input': 'rows',
            'keyFields': ['a'],
            'unifyHyphens': 'yes',
            'saveAs': 'merged',
          },
        ]).code,
        'FLOW_INVALID',
      );
    });
  });

  group('group_rows 明细聚合', () {
    const detailRows = [
      {'code': 'A', 'name': '课程', 'detail': '5学分（80学时）'},
      {'code': 'A', 'name': '课程', 'detail': '  '},
      {'code': 'A', 'name': '课程', 'detail': '2学分（32学时）'},
    ];

    test('按输入顺序拼接、默认去空、默认分隔符顿号', () {
      final merged = groupRows(
        detailRows,
        keyFields: const ['code', 'name'],
        detailField: 'detail',
        detailAs: 'detailText',
      );
      expect(merged.single['detailText'], '5学分（80学时）、2学分（32学时）');
      expect(merged.single['count'], 3);
    });

    test('全组无有效明细时给空串而不是 null 或占位符', () {
      final merged = groupRows(
        [
          {'code': 'A', 'detail': ''},
          {'code': 'A'},
        ],
        keyFields: const ['code'],
        detailField: 'detail',
        detailAs: 'detailText',
      );
      expect(merged.single['detailText'], '');
      expect(merged.single.containsKey('detailText'), isTrue);
    });

    test('skipEmpty:false 保留空值位置，分隔符可自定义', () {
      final merged = groupRows(
        [
          {'code': 'A', 'detail': '5学分'},
          {'code': 'A', 'detail': ''},
          {'code': 'A', 'detail': '2学分'},
        ],
        keyFields: const ['code'],
        detailField: 'detail',
        detailAs: 'detailText',
        detailSeparator: ' | ',
        skipEmpty: false,
      );
      expect(merged.single['detailText'], '5学分 |  | 2学分');
    });

    test('未声明 detailField 时不写出任何明细键', () {
      final merged = groupRows(detailRows, keyFields: const ['code', 'name']);
      expect(merged.single.keys, isNot(contains('detail')));
      expect(merged.single.keys, containsAll(['row', 'count', 'code', 'name']));
    });

    test('flow 内与 countAs/sumFields 同时生效且顺序不变', () async {
      final out = await _run(
        [
          {
            'id': 'g',
            'op': 'group_rows',
            'input': 'rows',
            'keyFields': ['code'],
            'countAs': 'rawCount',
            'sumFields': {'credit': 'creditSum'},
            'detailField': 'detail',
            'detailAs': 'detailText',
            'saveAs': 'merged',
          },
          {'id': 'e', 'op': 'emit', 'input': 'merged', 'saveAs': 'merged'},
        ],
        vars: {
          'rows': [
            {'code': 'A', 'credit': 2.5, 'detail': '2.5学分（40学时）'},
            {'code': 'B', 'credit': 3.0, 'detail': '3学分（48学时）'},
            {'code': 'A', 'credit': 2.5, 'detail': '2.5学分（40学时）'},
          ],
        },
      );
      final merged = (out['merged']! as List).cast<Map>();
      expect(merged.length, 2);
      expect(merged[0]['rawCount'], 2);
      expect(merged[0]['creditSum'], 5.0);
      expect(merged[0]['detailText'], '2.5学分（40学时）、2.5学分（40学时）');
      expect(merged[1]['detailText'], '3学分（48学时）');
      expect(merged[1]['creditSum'], 3.0);
    });

    test('解析期拒绝缺对、重名、超长分隔符与非布尔 skipEmpty', () {
      PluginFailure parseFailure(List<Map<String, Object?>> steps) {
        try {
          _flow(steps);
        } on PluginFailure catch (failure) {
          return failure;
        }
        fail('预期解析期 PluginFailure');
      }

      Map<String, Object?> step(Map<String, Object?> extra) => {
        'id': 'g',
        'op': 'group_rows',
        'input': 'rows',
        'keyFields': ['code'],
        'saveAs': 'merged',
        ...extra,
      };

      expect(
        parseFailure([
          step({'detailField': 'detail'}),
        ]).code,
        'FLOW_INVALID',
      );
      expect(
        parseFailure([
          step({'detailAs': 'detailText'}),
        ]).code,
        'FLOW_INVALID',
      );
      expect(
        parseFailure([
          step({'detailField': 'detail', 'detailAs': 'count'}),
        ]).code,
        'FLOW_INVALID',
      );
      expect(
        parseFailure([
          step({'detailField': 'detail', 'detailAs': 'code'}),
        ]).code,
        'FLOW_INVALID',
      );
      expect(
        parseFailure([
          step({
            'detailField': 'detail',
            'detailAs': 'detailText',
            'detailSeparator': '0123456789',
          }),
        ]).code,
        'FLOW_INVALID',
      );
      expect(
        parseFailure([
          step({
            'detailField': 'detail',
            'detailAs': 'detailText',
            'skipEmpty': 'true',
          }),
        ]).code,
        'FLOW_INVALID',
      );
      expect(
        parseFailure([
          step({'detailSeparator': '、'}),
        ]).code,
        'FLOW_INVALID',
      );
      expect(
        parseFailure([
          step({'skipEmpty': false}),
        ]).code,
        'FLOW_INVALID',
      );
      expect(
        parseFailure([
          step({'detailField': 'detail', 'detailAs': 'row'}),
        ]).code,
        'FLOW_INVALID',
      );
    });
  });

  group('format_number', () {
    test('最多 2 位小数、去尾零、null 显示缺省符', () {
      expect(formatNumberText(85), '85');
      expect(formatNumberText(85.0), '85');
      expect(formatNumberText(3.5), '3.5');
      expect(formatNumberText(85.555), '85.56');
      expect(formatNumberText(0.104), '0.1');
      expect(formatNumberText(null), '—');
      expect(formatNumberText('abc'), '—');
      expect(formatNumberText(double.nan), '—');
      expect(formatNumberText(double.infinity), '—');
      expect(formatNumberText(double.negativeInfinity), '—');
      expect(formatNumberText('NaN'), '—');
      expect(formatNumberText('Infinity'), '—');
      expect(formatNumberText(null, nullText: ''), '');
      expect(formatNumberText(85.5, decimals: 0), '86');
      expect(formatNumberText(85.50, trimZeros: false), '85.50');
    });

    test('通过 flow 输出文本并拒绝非法 decimals', () async {
      final out = await _run(
        [
          {
            'id': 'f',
            'op': 'format_number',
            'input': 'credit',
            'saveAs': 'creditText',
          },
          {
            'id': 'e',
            'op': 'emit',
            'input': 'creditText',
            'saveAs': 'creditText',
          },
        ],
        vars: {'credit': 3.5},
      );
      expect(out['creditText'], '3.5');
      final failure = await _failureFor([
        {
          'id': 'f',
          'op': 'format_number',
          'input': 'credit',
          'decimals': 5,
          'saveAs': 'creditText',
        },
      ]);
      expect(failure.code, 'FLOW_INVALID');
    });
  });

  test('归一化去掉半角与全角空白', () {
    expect(normalizeRowKeyText(' 高等 数学\u3000A '), '高等数学A');
  });
}
