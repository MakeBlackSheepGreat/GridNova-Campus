import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/pdf_text.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

import 'support/synthetic_pdf_builder.dart';

/// 与插件 0.1.41 `loadPlanPdf` 同形的 inline 夹具（C-45/C-50/C-52/C-54）。
///
/// 这里刻意不读取插件子仓：主仓测试只验证通用运行时能力与这条 flow 形状，
/// 制品侧的参数断言由插件仓的 verify 工具负责。
const String _planUrl =
    'https://jwxt.swust.edu.cn/xsxy/xsxyqk_cxXsxyqkIndex.html';
const String _pdfUrl = 'https://jwxt.swust.edu.cn/attachment/plan-2026.pdf';

Map<String, Object?> _flowDocument() => {
  'schemaVersion': 2,
  'flows': {
    'loadPlanPdf': {
      'id': 'loadPlanPdf',
      'steps': [
        {
          'id': 'page',
          'op': 'request',
          'method': 'GET',
          'url': '$_planUrl?echarts=1&gnmkdm=N105515&layout=default',
          'responseType': 'html',
          'saveAs': 'planPage',
        },
        {
          'id': 'links',
          'op': 'extract_links',
          'input': 'planPage',
          'baseUrl': _planUrl,
          'includeTextAny': ['培养方案', '培养计划'],
          'unwrapQueryParam': 'file',
          'pdfSignalsOnly': true,
          'max': 3,
          'saveAs': 'planPdfLinks',
        },
        {
          'id': 'linksGuard',
          'op': 'assert',
          'input': 'planPdfLinks',
          'empty': false,
          'message': '教务页面未提供可识别的培养方案 PDF 链接',
        },
        {
          'id': 'firstLink',
          'op': 'extract',
          'input': 'planPdfLinks',
          'format': 'json',
          'path': '0.url',
          'saveAs': 'planPdfUrl',
        },
        {
          'id': 'bytes',
          'op': 'request',
          'method': 'GET',
          'urlVar': 'planPdfUrl',
          'headers': {'Accept': 'application/pdf'},
          'responseType': 'base64',
          'saveAs': 'planPdfBase64',
          'saveStatusAs': 'planPdfStatus',
          'saveUrlAs': 'planPdfFinalUrl',
        },
        {
          'id': 'text',
          'op': 'pdf_text',
          'input': 'planPdfBase64',
          'maxPages': 150,
          'maxChars': 400000,
          'saveAs': 'planPdfResult',
        },
        {
          'id': 'body',
          'op': 'extract',
          'input': 'planPdfResult',
          'format': 'json',
          'path': 'text',
          'saveAs': 'planPdfText',
        },
        {
          'id': 'textGuard',
          'op': 'assert',
          'input': 'planPdfText',
          'empty': false,
          'message': '未从培养方案 PDF 中提取到文本',
        },
        {
          'id': 'count',
          'op': 'extract',
          'input': 'planPdfResult',
          'format': 'json',
          'path': 'pageCount',
          'saveAs': 'planPdfPageCount',
        },
        {
          'id': 'truncated',
          'op': 'extract',
          'input': 'planPdfResult',
          'format': 'json',
          'path': 'truncated',
          'saveAs': 'planPdfTruncated',
        },
        {
          'id': 'outLink',
          'op': 'emit',
          'input': 'planPdfUrl',
          'saveAs': 'planPdfLink',
        },
        {
          'id': 'outText',
          'op': 'emit',
          'input': 'planPdfText',
          'saveAs': 'planPdfText',
        },
        {
          'id': 'outCount',
          'op': 'emit',
          'input': 'planPdfPageCount',
          'saveAs': 'planPdfPageCount',
        },
        {
          'id': 'outTruncated',
          'op': 'emit',
          'input': 'planPdfTruncated',
          'saveAs': 'planPdfTruncated',
        },
      ],
    },
  },
};

const String _planPageHtml = '''
<html><body>
  <a href="/attachment/plan-2026.pdf">培养方案 PDF</a>
  <a href="/viewer.html?file=%2Fattachment%2Fplan-2026.pdf">查看培养方案</a>
  <a href="/attachment/notice.doc">培养方案说明</a>
  <a href="/news/1.html">培养方案新闻</a>
  <a href="https://other.example/plan.pdf">培养方案外站</a>
</body></html>
''';

class _PlanTransport implements NetworkTransport {
  _PlanTransport({
    required this.pageHtml,
    Uint8List? pdfBytes,
    this.pdfStatus = 200,
  }) : pdfBytes = pdfBytes ?? _syntheticPlanPdf;

  final String pageHtml;
  final Uint8List pdfBytes;
  final int pdfStatus;
  final List<TransportRequest> requests = <TransportRequest>[];

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    requests.add(request);
    if (request.url.path.contains('xsxyqk_cxXsxyqkIndex')) {
      return TransportResponse(
        status: 200,
        body: pageHtml,
        headers: const {'content-type': 'text/html; charset=utf-8'},
        finalUri: request.url,
      );
    }
    if (pdfStatus != 200) {
      return TransportResponse(
        status: pdfStatus,
        body: '',
        finalUri: request.url,
      );
    }
    return TransportResponse(
      status: 200,
      body: '',
      bodyBytes: pdfBytes,
      headers: const {'content-type': 'application/pdf'},
      finalUri: request.url,
    );
  }
}

final Uint8List _syntheticPlanPdf = buildSyntheticPdf([
  ['Curriculum Plan 2026', 'Course C01 Advanced Mathematics 4.0'],
  ['Course C02 Physics 3.5'],
]);

Future<Map<String, Object?>> _run(
  _PlanTransport transport, {
  String flowId = 'loadPlanPdf',
}) async {
  final broker = HostBroker(
    transport: transport,
    grants: {
      'cn.swust.campus-v2': PluginGrant.fromApproved(
        PluginCapability.networkRequest,
        const ['https://jwxt.swust.edu.cn'],
      ),
    },
  );
  final flow = DeclarativeFlow.fromDocument(_flowDocument(), flowId);
  final result = await flow.run(
    broker: broker,
    pluginId: 'cn.swust.campus-v2',
    prompts: (_) async => const <String, String>{},
  );
  return result.outputs;
}

Future<String> _failureCode(_PlanTransport transport) async {
  try {
    await _run(transport);
    return 'OK';
  } on PluginFailure catch (failure) {
    return failure.code;
  }
}

void main() {
  test('培养方案 PDF 链路：解包预览页链接、按 PDF 信号过滤、base64 直传并提取文本', () async {
    final transport = _PlanTransport(pageHtml: _planPageHtml);
    final outputs = await _run(transport);
    expect(outputs['planPdfLink'], _pdfUrl);
    expect(outputs['planPdfPageCount'], 2);
    expect(outputs['planPdfTruncated'], isFalse);
    final text = outputs['planPdfText'] as String;
    expect(text, contains('Curriculum Plan 2026'));
    expect(text, contains('Course C02 Physics 3.5'));
    expect(transport.requests, hasLength(2));
    expect(transport.requests.last.headers['Accept'], 'application/pdf');
    expect(transport.requests.last.url.toString(), _pdfUrl);
  });

  test('无候选链接、404、扫描版与损坏 PDF 各自给出稳定失败码', () async {
    expect(
      await _failureCode(_PlanTransport(pageHtml: '<a href="/x">通知</a>')),
      'FLOW_ASSERTION_FAILED',
    );
    expect(
      await _failureCode(
        _PlanTransport(pageHtml: _planPageHtml, pdfStatus: 404),
      ),
      'FLOW_HTTP_STATUS',
    );
    expect(
      await _failureCode(
        _PlanTransport(
          pageHtml: _planPageHtml,
          pdfBytes: buildSyntheticPdf([<String>[]]),
        ),
      ),
      'PDF_TEXT_EMPTY',
    );
    expect(
      await _failureCode(
        _PlanTransport(
          pageHtml: _planPageHtml,
          pdfBytes: Uint8List.fromList(utf8.encode('%PDF-1.7 broken')),
        ),
      ),
      'PDF_PARSE_FAILED',
    );
    expect(
      await _failureCode(
        _PlanTransport(
          pageHtml: _planPageHtml,
          pdfBytes: Uint8List(kPluginBinaryPayloadLimitBytes + 1),
        ),
      ),
      'FLOW_RESPONSE_TOO_LARGE',
    );
  });
}
