import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';

// C-47 残余：PDF 明文侧没有「去空白」能力，专业名里带空格、全角空格或 PDF 把
// 名字拆成两段时，`assert containsVar` 只做字面包含就会误判。`normalize_text`
// 让插件对「PDF 里的文本」和「页面上的专业名」各跑一遍同一套规则再比较。

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) async {
    throw StateError('流程不应发起网络请求');
  }
}

HostBroker _broker() => HostBroker(
  transport: _NoTransport(),
  grants: const <String, PluginGrant>{},
);

DeclarativeFlow _flow(List<Map<String, Object?>> steps, {int version = 2}) =>
    DeclarativeFlow.fromDocument({
      'schemaVersion': version,
      'flows': {
        'f': {'id': 'f', 'steps': steps},
      },
    }, 'f');

Future<FlowResult> _run(
  DeclarativeFlow flow, {
  Map<String, Object?>? vars,
  HostBroker? broker,
}) => flow.run(
  broker: broker ?? _broker(),
  pluginId: 'org.example.text',
  prompts: (_) async => const <String, String>{},
  initialVars: vars,
);

/// 一条 normalize_text + emit 的最小流程，方便逐条断言归一化结果。
Future<Object?> _normalized(
  String input, {
  bool? stripWhitespace,
  bool? fullWidthToHalf,
  bool? lowercase,
}) async {
  final result = await _run(
    _flow([
      {
        'id': 'norm',
        'op': 'normalize_text',
        'input': 'text',
        'saveAs': 'normText',
        'stripWhitespace': ?stripWhitespace,
        'fullWidthToHalf': ?fullWidthToHalf,
        'lowercase': ?lowercase,
      },
      {'id': 'out', 'op': 'emit', 'input': 'normText', 'saveAs': 'text'},
    ]),
    vars: {'text': input},
  );
  return result.outputs['text'];
}

void main() {
  test('全角空格、换行、制表符与半角空格全部被删掉', () async {
    expect(await _normalized('计算机\u3000科学\t与\n技术 2026'), '计算机科学与技术2026');
    // PDF 抽取常见的 NBSP 与零宽空格同样要清掉。
    expect(await _normalized('计算\u00a0机\u200b科学'), '计算机科学');
  });

  test('全角 ASCII 折成半角，可用 fullWidthToHalf: false 关掉', () async {
    expect(await _normalized('ＭＡＴＨ\u3000２０２６'), 'MATH2026');
    expect(await _normalized('ＭＡＴＨ２０２６', fullWidthToHalf: false), 'ＭＡＴＨ２０２６');
  });

  test('lowercase 默认关闭，开启后大小写不敏感匹配成立', () async {
    expect(await _normalized('Mathematics  Data'), 'MathematicsData');
    expect(
      await _normalized('Mathematics  Data', lowercase: true),
      'mathematicsdata',
    );
    expect(
      await _normalized('MATHEMATICS DATA', lowercase: true),
      'mathematicsdata',
    );

    // 真实用法：PDF 侧归一后与插件声明的小写字面量直接比。
    final result = await _run(
      _flow([
        {
          'id': 'norm',
          'op': 'normalize_text',
          'input': 'pdfMajor',
          'saveAs': 'pdfMajorNorm',
          'lowercase': true,
        },
        {
          'id': 'guard',
          'op': 'assert',
          'input': 'pdfMajorNorm',
          'equals': 'mathematicsdata',
          'message': 'PDF 与当前专业不匹配',
        },
      ]),
      vars: {'pdfMajor': 'Mathematics\u3000Data'},
    );
    expect(result.outputs, isEmpty);
  });

  test('stripWhitespace: false 时只折全角，空白保留', () async {
    expect(await _normalized('Ａ　Ｂ C', stripWhitespace: false), 'A B C');
    expect(await _normalized('  A  B  ', stripWhitespace: false), '  A  B  ');
  });

  test('null 输入归一为空串；变量缺失与非文本输入分别报错', () async {
    expect(await _normalized(''), '');
    final nullInput = await _run(
      _flow([
        {'id': 'norm', 'op': 'normalize_text', 'input': 'text', 'saveAs': 'n'},
        {'id': 'out', 'op': 'emit', 'input': 'n', 'saveAs': 'out'},
      ]),
      vars: {'text': null},
    );
    expect(nullInput.outputs['out'], '');

    await expectLater(
      _run(
        _flow([
          {
            'id': 'norm',
            'op': 'normalize_text',
            'input': 'text',
            'saveAs': 'n',
          },
        ]),
      ),
      throwsA(
        isA<PluginFailure>().having(
          (e) => e.code,
          'code',
          'FLOW_VARIABLE_MISSING',
        ),
      ),
    );
    await expectLater(
      _run(
        _flow([
          {
            'id': 'norm',
            'op': 'normalize_text',
            'input': 'text',
            'saveAs': 'n',
          },
        ]),
        vars: {'text': 42},
      ),
      throwsA(
        isA<PluginFailure>().having(
          (e) => e.code,
          'code',
          'FLOW_INPUT_INVALID',
        ),
      ),
    );
  });

  test('解析期：选项须为布尔、v1 不认这个算子、trace 不记录原文', () async {
    expect(kFlowOperationsV2.contains('normalize_text'), isTrue);
    expect(kFlowOperationsV1.contains('normalize_text'), isFalse);
    expect(
      () => _flow([
        {'id': 'norm', 'op': 'normalize_text', 'input': 'text', 'saveAs': 'n'},
      ], version: 1),
      throwsA(
        isA<PluginFailure>().having((e) => e.code, 'code', 'FLOW_UNKNOWN_OP'),
      ),
    );
    for (final bad in <Object>['true', 1]) {
      expect(
        () => _flow([
          {
            'id': 'norm',
            'op': 'normalize_text',
            'input': 'text',
            'saveAs': 'n',
            'lowercase': bad,
          },
        ]),
        throwsA(
          isA<PluginFailure>().having((e) => e.code, 'code', 'FLOW_INVALID'),
        ),
        reason: 'lowercase=\u0024bad 应被拒绝',
      );
    }
    // 显式 null 等价于未声明，按默认值（false）处理。
    expect(
      () => _flow([
        {
          'id': 'norm',
          'op': 'normalize_text',
          'input': 'text',
          'saveAs': 'n',
          'lowercase': null,
        },
      ]),
      returnsNormally,
    );

    final broker = _broker();
    await _run(
      _flow([
        {
          'id': 'norm',
          'op': 'normalize_text',
          'input': 'text',
          'saveAs': 'n',
          'lowercase': true,
        },
        {'id': 'out', 'op': 'emit', 'input': 'n', 'saveAs': 'out'},
      ]),
      vars: {'text': '计算机 科学与技术'},
      broker: broker,
    );
    final traces = broker.trace
        .where((entry) => entry['type'] == 'normalize_text')
        .toList();
    expect(traces, hasLength(1));
    expect(traces.single['length'], '计算机科学与技术'.length);
    expect(broker.trace.toString(), isNot(contains('计算机')));
  });
}
