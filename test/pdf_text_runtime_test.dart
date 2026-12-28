import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/pdf_text.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:pdfrx_engine/pdfrx_engine.dart';

import 'support/synthetic_pdf_builder.dart';

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) async {
    throw StateError('PDF 流程不应发起网络请求');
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

class _StubPage implements PdfPage {
  _StubPage(this.pageNumber, this.text, {this.throws = false});

  @override
  final int pageNumber;
  final String text;
  final bool throws;

  @override
  Future<PdfPageRawText?> loadText() async {
    if (throws) throw StateError('synthetic: 单页抽取失败');
    return PdfPageRawText(text, <PdfRect>[]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubDocument extends PdfDocument {
  _StubDocument(this._pages) : super(sourceName: 'synthetic:stub');

  final List<PdfPage> _pages;

  @override
  List<PdfPage> get pages => _pages;

  @override
  Future<void> dispose() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubEngine implements PdfrxEntryFunctions {
  _StubEngine(this.document);

  final PdfDocument document;

  @override
  Future<void> init() async {}

  @override
  Future<PdfDocument> openData(
    Uint8List data, {
    PdfPasswordProvider? passwordProvider,
    bool firstAttemptByEmptyPassword = true,
    String? sourceName,
    bool allowDataOwnershipTransfer = false,
    bool useProgressiveLoading = false,
    void Function()? onDispose,
  }) async => document;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PdfTransport implements NetworkTransport {
  _PdfTransport(this.respond);

  final TransportResponse Function(TransportRequest request) respond;
  final List<TransportRequest> requests = <TransportRequest>[];

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    requests.add(request);
    return respond(request);
  }
}

DeclarativeFlow _flow(List<Map<String, Object?>> steps, {int version = 2}) =>
    DeclarativeFlow.fromDocument({
      'schemaVersion': version,
      'flows': {
        'f': {'id': 'f', 'steps': steps},
      },
    }, 'f');

HostBroker _broker({PdfTextExtractor? pdfText}) => HostBroker(
  transport: _NoTransport(),
  grants: const <String, PluginGrant>{},
  pdfText: pdfText,
);

Future<FlowResult> _run(
  DeclarativeFlow flow, {
  Map<String, Object?>? vars,
  HostBroker? broker,
  int maxPdfTexts = 2,
}) => flow.run(
  broker: broker ?? _broker(),
  pluginId: 'org.example.pdf',
  prompts: (_) async => const <String, String>{},
  initialVars: vars,
  maxPdfTexts: maxPdfTexts,
);

List<Map<String, Object?>> _extractSteps({int? maxPages, int? maxChars}) => [
  {
    'id': 'pdf',
    'op': 'pdf_text',
    'input': 'doc',
    'saveAs': 'plan',
    'maxPages': ?maxPages,
    'maxChars': ?maxChars,
  },
  {'id': 'out', 'op': 'emit', 'input': 'plan', 'saveAs': 'planOut'},
];

void main() {
  final synthetic = buildSyntheticPdf([
    ['Curriculum Plan 2026', 'Course C01 Advanced Mathematics 4.0'],
    ['Course C02 Physics 3.5'],
  ]);

  test('合成 PDF 由宿主 PDFium 提取真实分页文本，插件只拿到文本与计数', () async {
    final broker = _broker();
    final result = await _run(
      _flow(_extractSteps()),
      vars: {'doc': base64Encode(synthetic)},
      broker: broker,
    );
    final plan = result.outputs['planOut'] as Map<String, Object?>;
    expect(plan['pageCount'], 2);
    expect(plan['extractedPages'], 2);
    expect(plan['truncated'], isFalse);
    expect(plan['truncatedPages'], 0);
    expect(plan['failedPages'], 0);
    expect(plan['textEmpty'], isFalse);
    final text = plan['text'] as String;
    expect(text, contains('Curriculum Plan 2026'));
    expect(text, contains('Course C01 Advanced Mathematics 4.0'));
    expect(text, contains('Course C02 Physics 3.5'));
    final pages = (plan['pages'] as List).cast<Map<String, Object?>>();
    expect(pages.map((page) => page['page']), [1, 2]);
    expect(pages.first['text'], isNot(contains('\r')));
    expect(
      pages.first['text'],
      'Curriculum Plan 2026\nCourse C01 Advanced Mathematics 4.0',
    );
    expect(pages.every((page) => page['truncated'] == false), isTrue);
    expect(pages.every((page) => page['error'] == false), isTrue);
    expect(
      plan['chars'],
      pages.fold<int>(0, (sum, page) => sum + (page['chars'] as int)),
    );
    expect(plan.containsKey('bytes'), isFalse);

    final traces = broker.trace
        .where((entry) => entry['type'] == 'pdf_text')
        .toList();
    expect(traces, hasLength(1));
    expect(traces.single['pageCount'], 2);
    expect(traces.single['pages'], 2);
    expect(traces.single['truncated'], isFalse);
    expect(broker.trace.toString(), isNot(contains('Curriculum')));
    expect(broker.trace.toString(), isNot(contains('Physics')));
  });

  test('无文本层 PDF 以 PDF_TEXT_EMPTY 失败，不返回空计划当成功', () async {
    final scanned = buildSyntheticPdf([<String>[]]);
    try {
      await _run(_flow(_extractSteps()), vars: {'doc': base64Encode(scanned)});
      fail('无文本层 PDF 不应返回成功');
    } on PluginFailure catch (failure) {
      expect(failure.code, 'PDF_TEXT_EMPTY');
      expect(failure.message, contains('文本层'));
    }
  });

  test('被折行包裹的 base64 仍可解析，空白不计入体积上限', () async {
    final wrapped = base64Encode(
      synthetic,
    ).replaceAllMapped(RegExp(r'.{64}'), (match) => '${match[0]}\r\n');
    final result = await _run(_flow(_extractSteps()), vars: {'doc': wrapped});
    final plan = result.outputs['planOut'] as Map<String, Object?>;
    expect(plan['pageCount'], 2);
    expect(plan['text'], contains('Curriculum Plan 2026'));
  });

  test('单页抽取抛错如实标记 error/failedPages，全部页失败才整份失败', () async {
    final original = PdfrxEntryFunctions.instance;
    addTearDown(() => PdfrxEntryFunctions.instance = original);

    PdfrxEntryFunctions.instance = _StubEngine(
      _StubDocument([
        _StubPage(1, '', throws: true),
        _StubPage(2, 'Course C02 Physics 3.5'),
      ]),
    );
    final partial = await _run(
      _flow(_extractSteps()),
      vars: {'doc': base64Encode(synthetic)},
    );
    final plan = partial.outputs['planOut'] as Map<String, Object?>;
    expect(plan['failedPages'], 1);
    expect(plan['extractedPages'], 2);
    expect(plan['truncated'], isFalse);
    expect(plan['textEmpty'], isFalse);
    final pages = (plan['pages'] as List).cast<Map<String, Object?>>();
    expect(pages.first['error'], isTrue);
    expect(pages.first['text'], '');
    expect(pages.last['error'], isFalse);
    expect(plan['text'], 'Course C02 Physics 3.5');

    PdfrxEntryFunctions.instance = _StubEngine(
      _StubDocument([
        _StubPage(1, '', throws: true),
        _StubPage(2, '', throws: true),
      ]),
    );
    try {
      await _run(
        _flow(_extractSteps()),
        vars: {'doc': base64Encode(synthetic)},
      );
      fail('全部页抽取失败应整份失败');
    } on PluginFailure catch (failure) {
      expect(failure.code, 'PDF_PARSE_FAILED');
    }
  });

  test('页数预算截断返回标记 truncated，实际页数仍如实报告', () async {
    final result = await _run(
      _flow(_extractSteps(maxPages: 1)),
      vars: {'doc': base64Encode(synthetic)},
    );
    final plan = result.outputs['planOut'] as Map<String, Object?>;
    expect(plan['pageCount'], 2);
    expect(plan['extractedPages'], 1);
    expect(plan['truncated'], isTrue);
    expect(plan['text'], isNot(contains('Physics')));
  });

  test('字符预算按页截断并累计，不跨页伪造文本', () async {
    final result = await _run(
      _flow(_extractSteps(maxChars: 10)),
      vars: {'doc': base64Encode(synthetic)},
    );
    final plan = result.outputs['planOut'] as Map<String, Object?>;
    expect(plan['chars'], 10);
    expect(plan['truncated'], isTrue);
    expect(plan['truncatedPages'], 1);
    final pages = (plan['pages'] as List).cast<Map<String, Object?>>();
    expect(pages.first['text'], 'Curriculum');
    expect(pages.first['truncated'], isTrue);
    expect(pages, hasLength(1));
  });

  test('非 base64、空输入、非 PDF 与超限输入给出稳定错误码', () async {
    Future<PluginFailure> failureFor(
      Map<String, Object?> vars, {
      int maxPdfTexts = 2,
    }) async {
      try {
        await _run(
          _flow(_extractSteps()),
          vars: vars,
          maxPdfTexts: maxPdfTexts,
        );
      } on PluginFailure catch (failure) {
        return failure;
      }
      fail('流程应失败');
    }

    expect(
      (await failureFor({'doc': 'not-base64!!'})).code,
      'PDF_INPUT_INVALID',
    );
    expect((await failureFor({'doc': '   '})).code, 'PDF_INPUT_INVALID');
    expect(
      (await failureFor({
        'doc': base64Encode(Uint8List.fromList(<int>[137, 80, 78, 71, 13])),
      })).code,
      'PDF_INPUT_INVALID',
    );
    final oversized = Uint8List(kPluginBinaryPayloadLimitBytes + 1);
    expect(
      (await failureFor({'doc': base64Encode(oversized)})).code,
      'PDF_INPUT_TOO_LARGE',
    );
    expect((await failureFor({'plan': 'x'})).code, 'FLOW_VARIABLE_MISSING');
    expect((await failureFor({'doc': 42})).code, 'FLOW_INPUT_INVALID');
  });

  test('PDF 头合法但内容损坏报 PDF_PARSE_FAILED，不伪造解析成功', () async {
    final corrupt = Uint8List.fromList(
      utf8.encode('%PDF-1.7\nthis is not a pdf body\n%%EOF\n'),
    );
    try {
      await _run(_flow(_extractSteps()), vars: {'doc': base64Encode(corrupt)});
      fail('损坏 PDF 不应解析成功');
    } on PluginFailure catch (failure) {
      expect(failure.code, 'PDF_PARSE_FAILED');
    }
  });

  test('单轮解析次数预算默认 2，第 3 次以 FLOW_BUDGET_EXCEEDED 失败', () async {
    final steps = [
      for (var index = 0; index < 3; index++)
        {
          'id': 'pdf$index',
          'op': 'pdf_text',
          'input': 'doc',
          'saveAs': 'plan$index',
        },
      {'id': 'out', 'op': 'emit', 'input': 'plan2', 'saveAs': 'planOut'},
    ];
    try {
      await _run(_flow(steps), vars: {'doc': base64Encode(synthetic)});
      fail('超出解析预算应失败');
    } on PluginFailure catch (failure) {
      expect(failure.code, 'FLOW_BUDGET_EXCEEDED');
    }
    final allowed = await _run(
      _flow(steps),
      vars: {'doc': base64Encode(synthetic)},
      maxPdfTexts: 3,
    );
    expect(allowed.outputs['planOut'], isA<Map<String, Object?>>());
  });

  test('v1 流程拒绝 pdf_text，非法页数与字符预算在解析期拒绝', () {
    expect(
      () => _flow(_extractSteps(), version: 1),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'FLOW_UNKNOWN_OP',
        ),
      ),
    );
    for (final step in <Map<String, Object?>>[
      {
        'id': 'pdf',
        'op': 'pdf_text',
        'input': 'doc',
        'saveAs': 'p',
        'maxPages': 0,
      },
      {
        'id': 'pdf',
        'op': 'pdf_text',
        'input': 'doc',
        'saveAs': 'p',
        'maxPages': 201,
      },
      {
        'id': 'pdf',
        'op': 'pdf_text',
        'input': 'doc',
        'saveAs': 'p',
        'maxChars': 0,
      },
      {
        'id': 'pdf',
        'op': 'pdf_text',
        'input': 'doc',
        'saveAs': 'p',
        'maxChars': kPdfCharLimit + 1,
      },
      {
        'id': 'pdf',
        'op': 'pdf_text',
        'input': 'doc',
        'saveAs': 'p',
        'unknown': 1,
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

  test('PDFium 初始化失败映射为 PDF_ENGINE_UNAVAILABLE', () async {
    final original = PdfrxEntryFunctions.instance;
    PdfrxEntryFunctions.instance = _UnavailableEngine();
    addTearDown(() => PdfrxEntryFunctions.instance = original);
    try {
      await _run(
        _flow(_extractSteps()),
        vars: {'doc': base64Encode(synthetic)},
      );
      fail('引擎不可用时应失败');
    } on PluginFailure catch (failure) {
      expect(failure.code, 'PDF_ENGINE_UNAVAILABLE');
    }
  });

  test('S-50 语义：Accept 头透传、状态可存、非 2xx 与超限下载分别稳定失败', () async {
    final grant = PluginGrant.fromApproved(PluginCapability.networkRequest, [
      'https://school.example',
    ]);
    List<Map<String, Object?>> steps() => [
      {
        'id': 'get',
        'op': 'request',
        'method': 'GET',
        'url': 'https://school.example/plan.pdf',
        'headers': {'Accept': 'application/pdf'},
        'responseType': 'base64',
        'saveAs': 'pdfBase64',
        'saveStatusAs': 'pdfStatus',
      },
      {'id': 'pdf', 'op': 'pdf_text', 'input': 'pdfBase64', 'saveAs': 'plan'},
      {'id': 'out', 'op': 'emit', 'input': 'plan', 'saveAs': 'planOut'},
      {
        'id': 'statusOut',
        'op': 'emit',
        'input': 'pdfStatus',
        'saveAs': 'status',
      },
    ];

    var payload = synthetic;
    final transport = _PdfTransport(
      (request) => TransportResponse(
        status: payload.isEmpty ? 404 : 200,
        body: '',
        bodyBytes: payload,
        headers: const {'content-type': 'application/pdf'},
        finalUri: request.url,
      ),
    );
    final broker = HostBroker(
      transport: transport,
      grants: {'org.example.pdf': grant},
    );
    final ok = await _run(_flow(steps()), broker: broker);
    expect(transport.requests.single.headers['Accept'], 'application/pdf');
    expect(ok.outputs['status'], 200);
    expect((ok.outputs['planOut'] as Map<String, Object?>)['pageCount'], 2);

    payload = Uint8List(0);
    try {
      await _run(_flow(steps()), broker: broker);
      fail('非 2xx 下载应失败');
    } on PluginFailure catch (failure) {
      expect(failure.code, 'FLOW_HTTP_STATUS');
      expect(failure.message, contains('404'));
    }

    payload = Uint8List(kPluginBinaryPayloadLimitBytes + 1);
    try {
      await _run(_flow(steps()), broker: broker);
      fail('超过体积上限的下载应失败');
    } on PluginFailure catch (failure) {
      expect(failure.code, 'FLOW_RESPONSE_TOO_LARGE');
    }
  });
}
