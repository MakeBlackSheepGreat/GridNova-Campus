import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) async {
    throw StateError('文本记录解析不应发起网络请求');
  }
}

/// 合成培养方案分页文本：课程号、名称与数值都是测试固定值。
const List<List<String>> _planPages = [
  [
    '2024级样本工程专业本科人才培养方案',
    '2024版',
    '学位课 课程号 课程名称 学分 总学时 理论 实践 开课学期',
    'CS123456 高等数学A[1] 5.0 80 64 16 1 ★',
    'CS223457 大学英语[1] 3.0 48 32 16 1',
  ],
  [
    '课程号 课程名称 学分 总学时 理论 实践 开课学期',
    'CS323458 数据结构 3.5 56 40 16 2 √',
    'CS423459 计算机网络 3.0 48 32 16 3',
    'CS523460 概率论与数理统计 3.0 48 32 8 4',
    'CS623461 Programming 2.0 32 32 0 5',
  ],
  ['CS323458 数据结构 3.5 56 40 16 2'],
];

/// 插件侧声明的分条正则：命名组即记录字段，行尾由 `(?:\n|$)` 收口。
const String _planPattern =
    r'(?<code>\b[A-Z]{2,4}\d{5,7}\b)(?<name>[^\n]{0,360}?)'
    r'(?<credit>[0-9]{1,2}(?:\.[0-9]{1,2})?)\s+(?<hours>[0-9]{1,3})\s+'
    r'(?<theory>[0-9]{1,3})\s+(?<practice>[0-9]{1,3})\s+'
    r'(?<semester>1[0-2]|[1-9])(?:[ \t]*(?<degree>★|√|是))?[ \t]*(?:\n|$)';

List<Map<String, Object?>> _pageVars() => [
  for (var index = 0; index < _planPages.length; index++)
    {'page': index + 1, 'text': _planPages[index].join('\n')},
];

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
    pluginId: 'org.example.records',
    prompts: (_) async => const <String, String>{},
    initialVars: vars,
  );
  return result.outputs;
}

Map<String, Object?> _contractStep({int maxMillis = 2000}) => {
  'id': 'records',
  'op': 'match_records',
  'input': 'pages',
  'pattern': _planPattern,
  'requireItemMatches': '学位课',
  'where': [
    {
      'groupSum': {
        'target': 'hours',
        'parts': ['theory', 'practice'],
      },
    },
  ],
  'flags': {
    'isDegree': {
      'all': [
        {'itemMatches': '学位课'},
        {'groupNotEmpty': 'degree'},
      ],
    },
    'hasChineseName': {
      'all': [
        {
          'groupMatches': {'group': 'name', 'pattern': r'[\u4e00-\u9fff]'},
        },
      ],
    },
  },
  'dedupeBy': ['code', 'semester', 'name'],
  'max': 400,
  'maxMillis': maxMillis,
  'allowEmpty': false,
  'saveAs': 'records',
};

void main() {
  group('契约向量（C-48 文本 → 课程记录）', () {
    test('按页匹配、数值校验、去重与页级学位课门控', () async {
      final result = await _run(
        [
          _contractStep(),
          {'id': 'out', 'op': 'emit', 'input': 'records', 'saveAs': 'rows'},
        ],
        vars: {'pages': _pageVars()},
      );
      final rows = (result['rows'] as List).cast<Map<String, Object?>>();
      expect(rows.map((row) => row['code']), [
        'CS123456',
        'CS223457',
        'CS323458',
        'CS423459',
        'CS623461',
      ]);
      // 页内没有「学位课」表头时，行内的 ★/√ 不算学位课。
      expect(rows.map((row) => row['isDegree']), [
        true,
        false,
        false,
        false,
        false,
      ]);
      expect(rows.map((row) => row['_itemMatched']), [
        true,
        true,
        false,
        false,
        false,
      ]);
      expect(rows.map((row) => row['_item']), [0, 0, 1, 1, 1]);
      expect((rows.first['name'] as String).trim(), '高等数学A[1]');
      expect(rows.first['semester'], '1');
      // 总学时 ≠ 理论 + 实践的行被丢弃，重复行被 dedupeBy 合并。
      expect(rows.any((row) => row['code'] == 'CS523460'), isFalse);
      expect(rows.where((row) => row['code'] == 'CS323458'), hasLength(1));
    });

    test('拼接 filter_list 得到 4 条合同记录', () async {
      final result = await _run(
        [
          _contractStep(),
          {
            'id': 'keep',
            'op': 'filter_list',
            'input': 'records',
            'field': 'hasChineseName',
            'equals': true,
            'saveAs': 'planRecords',
          },
          {'id': 'out', 'op': 'emit', 'input': 'planRecords', 'saveAs': 'rows'},
        ],
        vars: {'pages': _pageVars()},
      );
      final rows = (result['rows'] as List).cast<Map<String, Object?>>();
      expect(rows.map((row) => row['code']), [
        'CS123456',
        'CS223457',
        'CS323458',
        'CS423459',
      ]);
      expect(rows.map((row) => row['isDegree']), [true, false, false, false]);
    });
  });

  group('输入与下标', () {
    test('字符串输入恒为 0，跳过空元素不压缩原始下标', () async {
      final result = await _run(
        [
          {
            'id': 'records',
            'op': 'match_records',
            'input': 'pages',
            'pattern': r'(?<code>[A-Z]{2}\d{4})',
            'saveAs': 'records',
          },
          {'id': 'out', 'op': 'emit', 'input': 'records', 'saveAs': 'rows'},
        ],
        vars: {
          'pages': [
            'AA1111',
            '   ',
            'BB2222',
            {'ok': false, 'text': 'CC3333'},
            {'error': 'HTTP_STATUS', 'text': 'DD4444'},
            {'body': 'EE5555'},
          ],
        },
      );
      final rows = (result['rows'] as List).cast<Map<String, Object?>>();
      expect(rows.map((row) => row['code']), ['AA1111', 'BB2222']);
      expect(rows.map((row) => row['_item']), [0, 2]);
    });

    test('itemPath 指向自定义文本字段', () async {
      final result = await _run(
        [
          {
            'id': 'records',
            'op': 'match_records',
            'input': 'pages',
            'itemPath': 'body',
            'pattern': r'(?<code>[A-Z]{2}\d{4})',
            'saveAs': 'records',
          },
          {'id': 'out', 'op': 'emit', 'input': 'records', 'saveAs': 'rows'},
        ],
        vars: {
          'pages': [
            {'body': 'AA1111'},
            {'text': 'BB2222'},
          ],
        },
      );
      final rows = (result['rows'] as List).cast<Map<String, Object?>>();
      expect(rows.map((row) => row['code']), ['AA1111']);
      expect(rows.single['_item'], 0);
    });
  });

  group('where 与 dedupeBy', () {
    test('groupNotEmpty 丢弃该组为空的记录', () async {
      final result = await _run(
        [
          {
            'id': 'records',
            'op': 'match_records',
            'input': 'text',
            'pattern': r'(?<code>[A-Z]{2}\d{4})(?: (?<note>[^\n]*))?',
            'where': [
              {'groupNotEmpty': 'note'},
            ],
            'saveAs': 'records',
          },
          {'id': 'out', 'op': 'emit', 'input': 'records', 'saveAs': 'rows'},
        ],
        vars: {'text': 'AA1111 有备注\nBB2222\nCC3333 也有'},
      );
      final rows = (result['rows'] as List).cast<Map<String, Object?>>();
      expect(rows.map((row) => row['code']), ['AA1111', 'CC3333']);
    });

    test('groupSum 数值不成立或非数值时丢弃', () async {
      final result = await _run(
        [
          {
            'id': 'records',
            'op': 'match_records',
            'input': 'text',
            'pattern':
                r'(?<code>[A-Z]{2}\d{4}) (?<hours>\S+) (?<theory>\S+) '
                r'(?<practice>\S+)',
            'where': [
              {
                'groupSum': {
                  'target': 'hours',
                  'parts': ['theory', 'practice'],
                },
              },
            ],
            'saveAs': 'records',
          },
          {'id': 'out', 'op': 'emit', 'input': 'records', 'saveAs': 'rows'},
        ],
        vars: {
          'text':
              'AA1111 80 64 16\nBB2222 80 64 8\n'
              'CC3333 未填 1 1\nDD4444 6 4 2',
        },
      );
      final rows = (result['rows'] as List).cast<Map<String, Object?>>();
      expect(rows.map((row) => row['code']), ['AA1111', 'DD4444']);
    });

    test('dedupeBy 按去空白后的组值去重，先到先留', () async {
      final result = await _run(
        [
          {
            'id': 'records',
            'op': 'match_records',
            'input': 'text',
            'pattern': r'(?<code>[A-Z]{2}\d{4})',
            'dedupeBy': ['code'],
            'saveAs': 'records',
          },
          {'id': 'out', 'op': 'emit', 'input': 'records', 'saveAs': 'rows'},
        ],
        vars: {'text': 'AA1111\nAA1111\nBB2222'},
      );
      final rows = (result['rows'] as List).cast<Map<String, Object?>>();
      expect(rows.map((row) => row['code']), ['AA1111', 'BB2222']);
      expect(rows.first['_item'], 0);
    });
  });

  group('正则作用域与限额', () {
    Future<List<Object?>> codes({
      required Map<String, Object?> text,
      required bool multiLine,
    }) async {
      final step = <String, Object?>{
        'id': 'records',
        'op': 'match_records',
        'input': 'text',
        'pattern': r'^(?<code>[A-Z]{2}\d{4,7})$',
        'saveAs': 'records',
      };
      if (multiLine) step['multiLine'] = true;
      final result = await _run(
        [
          step,
          {'id': 'out', 'op': 'emit', 'input': 'records', 'saveAs': 'rows'},
        ],
        vars: {'text': text['value']},
      );
      final rows = (result['rows'] as List).cast<Map<String, Object?>>();
      return rows.map((row) => row['code']).toList();
    }

    test('multiLine 默认关闭，开启后 ^/\$ 逐行生效', () async {
      const text = {'value': 'AA12345\nBB12345'};
      expect(await codes(text: text, multiLine: false), isEmpty);
      expect(await codes(text: text, multiLine: true), ['AA12345', 'BB12345']);
    });

    test('记录数超过 max 报 FLOW_MAP_INVALID，空结果按 allowEmpty 决定', () async {
      Future<Object?> failureOf(Map<String, Object?> extra, String text) async {
        try {
          await _run(
            [
              {
                'id': 'records',
                'op': 'match_records',
                'input': 'text',
                'pattern': r'(?<code>[A-Z]{2}\d{4})',
                'saveAs': 'records',
                ...extra,
              },
            ],
            vars: {'text': text},
          );
        } on PluginFailure catch (error) {
          return error.code;
        }
        return null;
      }

      expect(await failureOf({'max': 1}, 'AA1111\nBB2222'), 'FLOW_MAP_INVALID');
      expect(
        await failureOf({'allowEmpty': false}, '没有课程'),
        'FLOW_RECORDS_EMPTY',
      );
      expect(await failureOf(const {}, '没有课程'), isNull);
    });

    test('不受信任正则超时后被终止', () async {
      final watch = Stopwatch()..start();
      Object? failure;
      try {
        await _run(
          [
            {
              'id': 'records',
              'op': 'match_records',
              'input': 'text',
              'pattern': r'(?<run>a+)+b',
              'maxMillis': 100,
              'saveAs': 'records',
            },
          ],
          vars: {'text': 'a' * 40000},
        );
      } on PluginFailure catch (error) {
        failure = error.code;
      }
      watch.stop();
      expect(failure, 'FLOW_RECORDS_TIMEOUT');
      expect(watch.elapsed.inSeconds, lessThan(20));
    });
  });

  group('extract.optional', () {
    Future<Object?> versionValue({
      required String text,
      required Map<String, Object?> extra,
    }) async {
      final result = await _run(
        [
          {
            'id': 'version',
            'op': 'extract',
            'input': 'text',
            'format': 'regex',
            'pattern': r'(20\d{2})\s*版',
            'group': 1,
            'saveAs': 'version',
            ...extra,
          },
          {'id': 'out', 'op': 'emit', 'input': 'version', 'saveAs': 'version'},
        ],
        vars: {'text': text},
      );
      return result['version'];
    }

    test('未命中写 default，命中取捕获组', () async {
      expect(
        await versionValue(
          text: '方案正文',
          extra: {'optional': true, 'default': ''},
        ),
        '',
      );
      expect(
        await versionValue(
          text: '方案正文',
          extra: {'optional': true, 'default': '未知版本'},
        ),
        '未知版本',
      );
      expect(
        await versionValue(
          text: '2024版培养方案',
          extra: {'optional': true, 'default': ''},
        ),
        '2024',
      );
    });

    test('未声明 optional 时保持原有失败语义', () async {
      Object? failure;
      try {
        await versionValue(text: '方案正文', extra: const {});
      } on PluginFailure catch (error) {
        failure = error.code;
      }
      expect(failure, 'FLOW_EXTRACT_NOT_FOUND');
    });

    Future<Object?> jsonValue({
      required Object? source,
      required String path,
      Map<String, Object?> extra = const {},
    }) async {
      final result = await _run(
        [
          {
            'id': 'field',
            'op': 'extract',
            'input': 'payload',
            'format': 'json',
            'path': path,
            'saveAs': 'field',
            ...extra,
          },
          {'id': 'out', 'op': 'emit', 'input': 'field', 'saveAs': 'field'},
        ],
        vars: {'payload': source},
      );
      return result['field'];
    }

    Future<String?> jsonFailure({
      required Object? source,
      required String path,
      Map<String, Object?> extra = const {},
    }) async {
      try {
        await jsonValue(source: source, path: path, extra: extra);
      } on PluginFailure catch (error) {
        return error.code;
      }
      return null;
    }

    test('json 路径缺失时 optional 回退到 default', () async {
      const page = {
        'url': 'https://example.invalid/login',
        'status': 200,
        'ok': true,
      };
      expect(
        await jsonValue(
          source: [page],
          path: '0.body',
          extra: {'optional': true, 'default': ''},
        ),
        '',
      );
      expect(
        await jsonValue(
          source: [page],
          path: '0.finalUrl',
          extra: {'optional': true, 'default': 'https://example.invalid/login'},
        ),
        'https://example.invalid/login',
      );
      expect(
        await jsonValue(
          source: page,
          path: 'status',
          extra: {'optional': true, 'default': 0},
        ),
        200,
      );
    });

    test('json 索引越界与中间节点非容器同样回退', () async {
      const page = {'body': '<html></html>'};
      expect(
        await jsonValue(
          source: [page],
          path: '1.body',
          extra: {'optional': true, 'default': '无'},
        ),
        '无',
      );
      expect(
        await jsonValue(
          source: page,
          path: 'body.0',
          extra: {'optional': true},
        ),
        '',
      );
      expect(
        await jsonValue(
          source: 'text',
          path: 'body',
          extra: {'optional': true, 'default': '缺'},
        ),
        '缺',
      );
    });

    test('json 路径存在但值为 null 时 optional 写 default', () async {
      expect(
        await jsonValue(
          source: {'finalUrl': null},
          path: 'finalUrl',
          extra: {'optional': true, 'default': '未跳转'},
        ),
        '未跳转',
      );
    });

    test('json 未声明 optional 时三种缺失原因仍失败', () async {
      expect(
        await jsonFailure(source: {'a': 1}, path: 'b'),
        'FLOW_EXTRACT_NOT_FOUND',
      );
      expect(
        await jsonFailure(source: [1], path: '3'),
        'FLOW_EXTRACT_NOT_FOUND',
      );
      expect(
        await jsonFailure(source: 'text', path: 'a.b'),
        'FLOW_EXTRACT_NOT_FOUND',
      );
    });

    test('optional/default 的非法组合在解析期被拒绝', () {
      final invalid = <Map<String, Object?>>[
        {
          'id': 'version',
          'op': 'extract',
          'input': 'text',
          'format': 'html',
          'selector': 'a[href]',
          'optional': true,
          'saveAs': 'version',
        },
        {
          'id': 'version',
          'op': 'extract',
          'input': 'text',
          'format': 'regex',
          'pattern': 'x',
          'optional': 'yes',
          'saveAs': 'version',
        },
        {
          'id': 'version',
          'op': 'extract',
          'input': 'text',
          'format': 'regex',
          'pattern': 'x',
          'default': 'v',
          'saveAs': 'version',
        },
        {
          'id': 'version',
          'op': 'extract',
          'input': 'text',
          'format': 'regex',
          'pattern': 'x',
          'optional': true,
          'default': ['v'],
          'saveAs': 'version',
        },
      ];
      for (final step in invalid) {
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

  group('match_records 解析期校验', () {
    Map<String, Object?> base(Map<String, Object?> extra) => {
      'id': 'records',
      'op': 'match_records',
      'input': 'text',
      'pattern': r'(?<code>[A-Z]{2}\d{4})',
      'saveAs': 'records',
      ...extra,
    };

    test('非法参数在解析期被拒绝', () {
      final invalid = <Map<String, Object?>>[
        base({'pattern': r'[A-Z]+'}),
        base({'pattern': '('}),
        base({
          'pattern': [
            for (var index = 0; index < 17; index++) '(?<g$index>x)',
          ].join(),
        }),
        base({'itemPath': '../text'}),
        base({
          'dedupeBy': ['code', 'missing'],
        }),
        base({
          'where': [
            {
              'groupSum': {
                'target': 'missing',
                'parts': ['code'],
              },
            },
          ],
        }),
        base({
          'where': [
            {'groupNotEmpty': 'missing'},
          ],
        }),
        base({
          'where': [
            {
              'groupSum': {
                'target': 'code',
                'parts': ['code'],
              },
              'groupNotEmpty': 'code',
            },
          ],
        }),
        base({
          'flags': {
            '_bad': {
              'all': [
                {'groupNotEmpty': 'code'},
              ],
            },
          },
        }),
        base({
          'flags': {
            'code': {
              'all': [
                {'groupNotEmpty': 'code'},
              ],
            },
          },
        }),
        base({
          'flags': {
            'isX': {
              'all': [
                {'groupNotEmpty': 'code'},
              ],
              'any': [
                {'groupNotEmpty': 'code'},
              ],
            },
          },
        }),
        base({
          'flags': {
            'isX': {'all': const []},
          },
        }),
        base({
          'flags': {
            'isX': {
              'all': [
                {'groupNotEmpty': 'missing'},
              ],
            },
          },
        }),
        base({
          'flags': {
            'isX': {
              'all': [
                {'itemMatches': '['},
              ],
            },
          },
        }),
        base({'max': 0}),
        base({'max': 5000}),
        base({'maxMillis': 10}),
        base({'allowEmpty': 'yes'}),
        base({'multiLine': 'yes'}),
        base({'unknown': 1}),
      ];
      for (final step in invalid) {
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
}
