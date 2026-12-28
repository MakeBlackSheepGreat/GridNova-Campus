import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';

/// `repeat` 循环算子的宿主侧验收。
///
/// 主线用例就是 S-23 那个真实形状：先把历史学年列表放进变量，再「每学年一次
/// 请求」把每学年的培养方案抓回来并按学年拼装。
const String _pluginId = 'org.example.loopop';

ExternalPluginManifest _manifest() => ExternalPluginManifest.parse({
  'schemaVersion': 2,
  'id': _pluginId,
  'name': '循环算子夹具',
  'version': '0.1.0',
  'hostRange': '>=1.0.0 <2.0.0',
  'license': 'MIT',
  'permissions': [
    {
      'capability': 'network.request',
      'origins': ['https://school.example'],
    },
  ],
  'dependencies': <Object?>[],
  'entry': {'flows': 'flows.json', 'views': 'views.json'},
  'contributes': [
    {'slot': 'ui.page', 'flow': 'main', 'view': 'home'},
  ],
});

DeclarativeFlow _flow(List<Map<String, Object?>> steps) =>
    DeclarativeFlow.fromDocument({
      'schemaVersion': 2,
      'flows': {
        'main': {'id': 'main', 'steps': steps},
      },
    }, 'main');

class _QueueTransport implements NetworkTransport {
  _QueueTransport(this.responses);

  final List<TransportResponse> responses;
  final List<TransportRequest> requests = [];

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    requests.add(request);
    if (requests.length > responses.length) {
      throw StateError('循环体发出的请求数超过夹具预期');
    }
    return responses[requests.length - 1];
  }
}

Future<FlowResult> _run(
  DeclarativeFlow flow,
  _QueueTransport transport, {
  Map<String, Object?> initialVars = const {},
}) {
  final manifest = _manifest();
  return flow.run(
    broker: HostBroker(
      transport: transport,
      grants: {manifest.id: PluginGrant.allRequestedForFixture(manifest)},
    ),
    pluginId: manifest.id,
    prompts: (_) async => const {},
    initialVars: initialVars,
  );
}

const List<String> _historyYears = [
  '2021-2022',
  '2022-2023',
  '2023-2024',
  '2024-2025',
];

void main() {
  group('repeat 覆盖「4 个历史学年 × 每学年一次请求」', () {
    test('按下标迭代学年列表，每轮发一次请求并按学年累积结果', () async {
      final transport = _QueueTransport(const [
        TransportResponse(status: 200, body: 'plan-2021'),
        TransportResponse(status: 200, body: 'plan-2022'),
        TransportResponse(status: 200, body: 'plan-2023'),
        TransportResponse(status: 200, body: 'plan-2024'),
      ]);
      final result = await _run(
        _flow([
          {
            'id': 'fetchPlans',
            'op': 'repeat',
            'over': 'years',
            'as': 'year',
            'indexAs': 'yearIndex',
            'maxIterations': 6,
            'steps': [
              {
                'id': 'planRequest',
                'op': 'request',
                'method': 'GET',
                'url':
                    'https://school.example/plan?year={{year}}&slot={{yearIndex}}',
                'responseType': 'text',
                'saveAs': 'planPage',
              },
              {
                'id': 'collectPlan',
                'op': 'set',
                'value': '{{collected}}[{{year}}>{{planPage}}]',
                'saveAs': 'collected',
              },
            ],
          },
          {
            'id': 'emitCollected',
            'op': 'emit',
            'input': 'collected',
            'saveAs': 'collected',
          },
        ]),
        transport,
        initialVars: {'years': _historyYears, 'collected': ''},
      );

      expect(transport.requests.length, 4);
      expect(transport.requests[0].url.query, 'year=2021-2022&slot=0');
      expect(transport.requests[3].url.query, 'year=2024-2025&slot=3');
      expect(
        result.outputs['collected'],
        '[2021-2022>plan-2021][2022-2023>plan-2022]'
        '[2023-2024>plan-2023][2024-2025>plan-2024]',
      );
    });

    test('over 为空数组时零次迭代：不发请求也不改外部变量', () async {
      final transport = _QueueTransport(const []);
      final result = await _run(
        _flow([
          {
            'id': 'noop',
            'op': 'repeat',
            'over': 'years',
            'steps': [
              {
                'id': 'wouldRequest',
                'op': 'request',
                'method': 'GET',
                'url': 'https://school.example/plan?year={{year}}',
                'responseType': 'text',
                'saveAs': 'planPage',
              },
            ],
          },
          {
            'id': 'emitYears',
            'op': 'emit',
            'input': 'years',
            'saveAs': 'years',
          },
          {
            'id': 'emitIndex',
            'op': 'default_var',
            'input': 'index',
            'default': '未定义',
            'saveAs': 'loopIndex',
          },
          {
            'id': 'emitLoopIndex',
            'op': 'emit',
            'input': 'loopIndex',
            'saveAs': 'loopIndex',
          },
        ]),
        transport,
        initialVars: {'years': const <String>[]},
      );

      expect(transport.requests, isEmpty);
      expect(result.outputs['years'], isEmpty);
      // 迭代变量只在迭代内存在：没跑过就应当完全没有这个变量。
      expect(result.outputs['loopIndex'], '未定义');
    });
  });

  group('repeat 的迭代变量作用域', () {
    test('count 模式按 0 基下标迭代', () async {
      final result = await _run(
        _flow([
          {
            'id': 'counts',
            'op': 'repeat',
            'count': 3,
            'indexAs': 'n',
            'steps': [
              {
                'id': 'collectCount',
                'op': 'set',
                'value': '{{seq}}{{n}}',
                'saveAs': 'seq',
              },
            ],
          },
          {'id': 'emitSeq', 'op': 'emit', 'input': 'seq', 'saveAs': 'seq'},
        ]),
        _QueueTransport(const []),
        initialVars: {'seq': ''},
      );
      expect(result.outputs['seq'], '012');
    });

    test('内层循环结束后把外层同名的下标变量还原', () async {
      final result = await _run(
        _flow([
          {
            'id': 'outer',
            'op': 'repeat',
            'over': 'groups',
            'indexAs': 'shared',
            'steps': [
              {
                'id': 'inner',
                'op': 'repeat',
                'count': 2,
                'indexAs': 'shared',
                'steps': [
                  {
                    'id': 'collectInner',
                    'op': 'set',
                    'value': '{{trace}}i{{shared}};',
                    'saveAs': 'trace',
                  },
                ],
              },
              {
                'id': 'collectOuter',
                'op': 'set',
                'value': '{{trace}}o{{shared}};',
                'saveAs': 'trace',
              },
            ],
          },
          {
            'id': 'emitTrace',
            'op': 'emit',
            'input': 'trace',
            'saveAs': 'trace',
          },
        ]),
        _QueueTransport(const []),
        initialVars: {
          'groups': const ['a', 'b'],
          'trace': '',
        },
      );
      // 内层循环结束后 shared 必须回到外层的 0，而不是留在内层的 1。
      expect(result.outputs['trace'], 'i0;i1;o0;i0;i1;o1;');
    });

    test('循环体外的同名变量在循环结束后还原', () async {
      final result = await _run(
        _flow([
          {
            'id': 'bump',
            'op': 'repeat',
            'count': 2,
            'steps': [
              {
                'id': 'ignoreIndex',
                'op': 'set',
                'value': '{{index}}',
                'saveAs': 'seen',
              },
            ],
          },
          {'id': 'emitSeen', 'op': 'emit', 'input': 'seen', 'saveAs': 'seen'},
          {
            'id': 'emitIndex',
            'op': 'emit',
            'input': 'index',
            'saveAs': 'index',
          },
        ]),
        _QueueTransport(const []),
        initialVars: {'index': 'outer-value'},
      );
      // `set` 的 value 正好是一个占位符时保留变量原值（这里是整数下标）。
      expect(result.outputs['seen'], 1);
      expect(result.outputs['index'], 'outer-value');
    });
  });

  group('repeat 的运行期上限', () {
    test('列表长度超过 maxIterations 直接报错而不是静默截断', () async {
      await expectLater(
        _run(
          _flow([
            {
              'id': 'tooMany',
              'op': 'repeat',
              'over': 'years',
              'as': 'year',
              'maxIterations': 3,
              'steps': [
                {
                  'id': 'touch',
                  'op': 'set',
                  'value': '{{year}}',
                  'saveAs': 'lastYear',
                },
              ],
            },
          ]),
          _QueueTransport(const []),
          initialVars: {'years': _historyYears},
        ),
        throwsA(
          isA<PluginFailure>().having(
            (error) => error.code,
            'code',
            'FLOW_BUDGET_EXCEEDED',
          ),
        ),
      );
    });

    test('over 指向非数组变量报 FLOW_INPUT_INVALID', () async {
      await expectLater(
        _run(
          _flow([
            {
              'id': 'notList',
              'op': 'repeat',
              'over': 'years',
              'steps': [
                {
                  'id': 'touchAgain',
                  'op': 'set',
                  'value': '{{year}}',
                  'saveAs': 'lastYear',
                },
              ],
            },
          ]),
          _QueueTransport(const []),
          initialVars: {'years': '2021-2022'},
        ),
        throwsA(
          isA<PluginFailure>().having(
            (error) => error.code,
            'code',
            'FLOW_INPUT_INVALID',
          ),
        ),
      );
    });

    test('over 变量缺失报 FLOW_VARIABLE_MISSING', () async {
      await expectLater(
        _run(
          _flow([
            {
              'id': 'missingList',
              'op': 'repeat',
              'over': 'years',
              'steps': [
                {
                  'id': 'touchMissing',
                  'op': 'set',
                  'value': '{{year}}',
                  'saveAs': 'lastYear',
                },
              ],
            },
          ]),
          _QueueTransport(const []),
        ),
        throwsA(
          isA<PluginFailure>().having(
            (error) => error.code,
            'code',
            'FLOW_VARIABLE_MISSING',
          ),
        ),
      );
    });

    test('嵌套展开后的步骤总数超限时报 FLOW_BUDGET_EXCEEDED', () async {
      await expectLater(
        _run(
          _flow([
            {
              'id': 'outerWide',
              'op': 'repeat',
              'count': 64,
              'maxIterations': 64,
              'steps': [
                {
                  'id': 'innerWide',
                  'op': 'repeat',
                  'count': 64,
                  'maxIterations': 64,
                  'steps': [
                    {
                      'id': 'noopInner',
                      'op': 'set',
                      'value': 'x',
                      'saveAs': 'x',
                    },
                  ],
                },
              ],
            },
          ]),
          _QueueTransport(const []),
        ),
        throwsA(
          isA<PluginFailure>().having(
            (error) => error.code,
            'code',
            'FLOW_BUDGET_EXCEEDED',
          ),
        ),
      );
    });
  });

  group('repeat 解析期校验', () {
    Map<String, Object?> repeat(Map<String, Object?> overrides) => {
      'id': 'r',
      'op': 'repeat',
      'count': 2,
      'steps': [
        {'id': 'rBody', 'op': 'set', 'value': 'x', 'saveAs': 'x'},
      ],
      ...overrides,
    };

    void expectInvalid(List<Map<String, Object?>> steps, String reason) {
      expect(
        () => _flow(steps),
        throwsA(
          isA<PluginFailure>().having((e) => e.code, 'code', 'FLOW_INVALID'),
        ),
        reason: reason,
      );
    }

    test('over 与 count 必须二选一', () {
      expectInvalid([
        repeat({'over': 'years'}),
      ], 'over 与 count 同时给出应拒绝');
      expectInvalid([
        repeat({'count': null}),
      ], 'over 与 count 都不给应拒绝');
    });

    test('steps 不得为空或过多', () {
      expectInvalid([
        repeat({'steps': const []}),
      ], '空迭代体应拒绝');
      expectInvalid([
        repeat({
          'steps': [
            for (var i = 0; i < 33; i++)
              {'id': 's$i', 'op': 'set', 'value': 'x', 'saveAs': 'x'},
          ],
        }),
      ], '33 步子迭代体应拒绝');
    });

    test('maxIterations / count 的取值区间', () {
      expectInvalid([
        repeat({'maxIterations': 0}),
      ], 'maxIterations=0 应拒绝');
      expectInvalid([
        repeat({'maxIterations': 65}),
      ], 'maxIterations=65 应拒绝');
      expectInvalid([
        repeat({'count': 3, 'maxIterations': 2}),
      ], 'count 超过 maxIterations 应拒绝');
      expectInvalid([
        repeat({'count': 65}),
      ], 'count=65 应拒绝');
    });

    test('as 与 indexAs 不能同名', () {
      expectInvalid([
        repeat({'as': 'hop', 'indexAs': 'hop'}),
      ], 'as 与 indexAs 同名应拒绝');
    });

    test('嵌套层数上限为 3', () {
      Map<String, Object?> nest(int depth) => depth == 1
          ? {
              'id': 'lvl1',
              'op': 'repeat',
              'count': 1,
              'steps': [
                {'id': 'leaf', 'op': 'set', 'value': 'x', 'saveAs': 'x'},
              ],
            }
          : {
              'id': 'lvl$depth',
              'op': 'repeat',
              'count': 1,
              'steps': [nest(depth - 1)],
            };
      expect(() => _flow([nest(3)]), isNotNull);
      expectInvalid([nest(4)], '4 层嵌套应拒绝');
    });

    test('嵌套步骤与顶层步骤共用 id 命名空间', () {
      expectInvalid([
        {'id': 'dup', 'op': 'set', 'value': 'x', 'saveAs': 'x'},
        {
          'id': 'outer',
          'op': 'repeat',
          'count': 1,
          'steps': [
            {'id': 'dup', 'op': 'set', 'value': 'y', 'saveAs': 'y'},
          ],
        },
      ], '嵌套步骤 id 与顶层重复应拒绝');
    });

    test('未知字段与非 v2 版本', () {
      expectInvalid([
        repeat({'loop': 3}),
      ], '未知字段应拒绝');
      expect(
        () => DeclarativeFlow.fromDocument({
          'schemaVersion': 1,
          'flows': {
            'main': {
              'id': 'main',
              'steps': [repeat(const {})],
            },
          },
        }, 'main'),
        throwsA(
          isA<PluginFailure>().having((e) => e.code, 'code', 'FLOW_UNKNOWN_OP'),
        ),
        reason: 'repeat 是 v2 操作码，v1 文档必须拒绝',
      );
    });
  });
}
