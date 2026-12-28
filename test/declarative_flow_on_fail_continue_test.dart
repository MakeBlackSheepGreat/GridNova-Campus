import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:pdfrx_engine/pdfrx_engine.dart';

import 'support/synthetic_pdf_builder.dart';

// C-47 空文本降级：`pdf_text` 过去把「没有文本层」直接抛成 PDF_TEXT_EMPTY，
// 整条流程中断，插件没法像基准那样「返回 issue、继续展示上次成功解析的内容」。
// 本文件锁定 onFail: 'continue' 的步骤级容错契约：
// - 只降级「附件内容不可用」类可预期失败，宿主环境/预算/流程写错仍然中断；
// - 失败原因写进 saveErrorAs（缺省 <id>Error —— 注意 id 的字面值，不做大小写转换），
// - 主输出置 null / 空列表，`default_var` 与 `assert empty` 都能接住。

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) async {
    throw StateError('流程不应发起网络请求');
  }
}

class _UnavailableEngine implements PdfrxEntryFunctions {
  @override
  Future<void> init() async {
    throw StateError('synthetic: pdfium 不可用');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

DeclarativeFlow _flow(List<Map<String, Object?>> steps) =>
    DeclarativeFlow.fromDocument({
      'schemaVersion': 2,
      'flows': {
        'f': {'id': 'f', 'steps': steps},
      },
    }, 'f');

HostBroker _broker() => HostBroker(
  transport: _NoTransport(),
  grants: const <String, PluginGrant>{},
);

Future<FlowResult> _run(
  DeclarativeFlow flow, {
  Map<String, Object?>? vars,
  int maxPdfTexts = 2,
}) => flow.run(
  broker: _broker(),
  pluginId: 'org.example.pdf',
  prompts: (_) async => const <String, String>{},
  initialVars: vars,
  maxPdfTexts: maxPdfTexts,
);

/// 扫描版 PDF：有页面、没有文本层，宿主按 PDF_TEXT_EMPTY 报错。
List<int> _scannedPdf() => buildSyntheticPdf([<String>[]]);

List<Map<String, Object?>> _pdfSteps({
  Object? onFail,
  String? saveErrorAs,
  String id = 'text',
}) {
  // 错误变量名的口径与宿主一致：显式 saveErrorAs 优先，否则步骤 id 加 Error。
  final errorVar = saveErrorAs ?? '${id}Error';
  return [
    {
      'id': id,
      'op': 'pdf_text',
      'input': 'doc',
      'saveAs': 'plan',
      'onFail': ?onFail,
      'saveErrorAs': ?saveErrorAs,
    },
    {'id': 'planOut', 'op': 'emit', 'input': 'plan', 'saveAs': 'planOut'},
    {'id': 'issueOut', 'op': 'emit', 'input': errorVar, 'saveAs': 'issue'},
  ];
}

void main() {
  test('pdf_text onFail: continue —— 空文本不中断，错误变量可读、主输出置空', () async {
    final broker = _broker();
    final result = await _flow(_pdfSteps(onFail: 'continue')).run(
      broker: broker,
      pluginId: 'org.example.pdf',
      prompts: (_) async => const <String, String>{},
      initialVars: {'doc': base64Encode(_scannedPdf())},
    );
    expect(result.outputs['planOut'], isNull);
    final issue = result.outputs['issue'] as Map<String, Object?>;
    expect(issue['code'], 'PDF_TEXT_EMPTY');
    expect((issue['message'] as String), contains('文本层'));

    final traces = broker.trace
        .where((entry) => entry['type'] == 'pdf_text')
        .toList();
    expect(traces, hasLength(1));
    expect(traces.single['continued'], isTrue);
    expect(traces.single['code'], 'PDF_TEXT_EMPTY');
  });

  test('saveErrorAs 可显式命名；未声明 onFail 时仍按原样中断', () async {
    final custom =
        await _flow(_pdfSteps(onFail: 'continue', saveErrorAs: 'pdfIssue')).run(
          broker: _broker(),
          pluginId: 'org.example.pdf',
          prompts: (_) async => const <String, String>{},
          initialVars: {'doc': base64Encode(_scannedPdf())},
        );
    expect(
      (custom.outputs['issue'] as Map<String, Object?>)['code'],
      'PDF_TEXT_EMPTY',
    );

    await expectLater(
      _run(_flow(_pdfSteps()), vars: {'doc': base64Encode(_scannedPdf())}),
      throwsA(
        isA<PluginFailure>().having((e) => e.code, 'code', 'PDF_TEXT_EMPTY'),
      ),
    );
  });

  test('可预期失败会被降级，宿主环境类失败仍要中断', () async {
    final original = PdfrxEntryFunctions.instance;
    addTearDown(() => PdfrxEntryFunctions.instance = original);
    PdfrxEntryFunctions.instance = _UnavailableEngine();
    await expectLater(
      _run(
        _flow(_pdfSteps(onFail: 'continue')),
        vars: {'doc': base64Encode(_scannedPdf())},
      ),
      throwsA(
        isA<PluginFailure>().having(
          (e) => e.code,
          'code',
          'PDF_ENGINE_UNAVAILABLE',
        ),
      ),
    );
  });

  test('onFail / saveErrorAs 的解析期校验', () {
    List<Map<String, Object?>> steps(Map<String, Object?> step) => [step];
    Matcher invalid = throwsA(
      isA<PluginFailure>().having((e) => e.code, 'code', 'FLOW_INVALID'),
    );
    for (final bad in <Map<String, Object?>>[
      {
        'id': 'text',
        'op': 'pdf_text',
        'input': 'doc',
        'saveAs': 'plan',
        'onFail': 'skip',
      },
      {
        'id': 'text',
        'op': 'pdf_text',
        'input': 'doc',
        'saveAs': 'plan',
        'onFail': true,
      },
      {
        'id': 'text',
        'op': 'pdf_text',
        'input': 'doc',
        'saveAs': 'plan',
        'saveErrorAs': 'pdfIssue',
      },
      {
        'id': 'text',
        'op': 'pdf_text',
        'input': 'doc',
        'saveAs': 'plan',
        'onFail': 'continue',
        'saveErrorAs': 'plan',
      },
      {
        'id': 'text',
        'op': 'pdf_text',
        'input': 'doc',
        'saveAs': 'plan',
        'onFail': 'continue',
        'unknown': 1,
      },
    ]) {
      expect(() => _flow(steps(bad)), invalid, reason: '$bad 应被拒绝');
    }
    expect(
      () => _flow(
        steps({
          'id': 'text',
          'op': 'pdf_text',
          'input': 'doc',
          'saveAs': 'plan',
          'onFail': 'fail',
        }),
      ),
      returnsNormally,
    );
  });

  test('单轮解析预算仍按原口径计数，continue 之后照样触发上限', () async {
    final steps = [
      for (var index = 0; index < 3; index++)
        {
          'id': 'pdf$index',
          'op': 'pdf_text',
          'input': 'doc',
          'saveAs': 'plan$index',
          'onFail': 'continue',
        },
    ];
    await expectLater(
      _run(
        _flow(steps),
        vars: {'doc': base64Encode(_scannedPdf())},
        maxPdfTexts: 2,
      ),
      throwsA(
        isA<PluginFailure>().having(
          (e) => e.code,
          'code',
          'FLOW_BUDGET_EXCEEDED',
        ),
      ),
    );
  });

  test('parse_table onFail: continue —— 缺表降级成空列表 + 可读 issue', () async {
    List<Map<String, Object?>> steps({Object? onFail}) => [
      {
        'id': 'rows',
        'op': 'parse_table',
        'input': 'html',
        'tableSelector': 'table',
        'columns': {'name': '课程'},
        'saveAs': 'rows',
        'onFail': ?onFail,
      },
      {'id': 'issueOut', 'op': 'emit', 'input': 'rowsError', 'saveAs': 'issue'},
    ];

    final continued = await _run(
      _flow(steps(onFail: 'continue')),
      vars: {'html': '<html><body><p>没有表格</p></body></html>'},
    );
    expect(continued.outputs['rows'], isEmpty);
    final issue = continued.outputs['issue'] as Map<String, Object?>;
    expect(issue['code'], 'PARSER_TABLE_NOT_FOUND');

    await expectLater(
      _run(
        _flow(steps()),
        vars: {'html': '<html><body><p>没有表格</p></body></html>'},
      ),
      throwsA(
        isA<PluginFailure>().having(
          (e) => e.code,
          'code',
          'PARSER_TABLE_NOT_FOUND',
        ),
      ),
    );
  });

  test('parse_table 表头对不上也是可预期失败，降级不影响正常解析', () async {
    const html =
        '<table><thead><tr><th>课程</th></tr></thead>'
        '<tbody><tr><td>高等数学</td></tr></tbody></table>';
    final missing = await _run(
      _flow([
        {
          'id': 'rows',
          'op': 'parse_table',
          'input': 'html',
          'tableSelector': 'table',
          'columns': {'name': '专业名称'},
          'saveAs': 'rows',
          'onFail': 'continue',
        },
        {
          'id': 'issueOut',
          'op': 'emit',
          'input': 'rowsError',
          'saveAs': 'issue',
        },
      ]),
      vars: {'html': html},
    );
    expect(missing.outputs['rows'], isEmpty);
    expect(
      (missing.outputs['issue'] as Map<String, Object?>)['code'],
      'PARSER_COLUMNS_MISSING',
    );

    final ok = await _run(
      _flow([
        {
          'id': 'rows',
          'op': 'parse_table',
          'input': 'html',
          'tableSelector': 'table',
          'columns': {'name': '课程'},
          'saveAs': 'rows',
          'onFail': 'continue',
        },
      ]),
      vars: {'html': html},
    );
    final rows = (ok.outputs['rows'] as List).cast<Map<String, Object?>>();
    expect(rows.single['name'], '高等数学');
  });
}
