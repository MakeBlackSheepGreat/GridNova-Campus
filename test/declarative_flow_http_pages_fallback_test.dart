import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';

class _FnTransport implements NetworkTransport {
  _FnTransport(this.handler);
  final Future<TransportResponse> Function(TransportRequest request) handler;
  final List<TransportRequest> requests = [];

  @override
  Future<TransportResponse> send(TransportRequest request) {
    requests.add(request);
    return handler(request);
  }
}

Future<({Map<String, Object?> data, HostBroker broker})> _run(
  List<Map<String, Object?>> steps, {
  required _FnTransport transport,
  int maxRequests = 16,
}) async {
  final plugin = ExternalPlugin.fromJson(
    manifestSource: jsonEncode({
      'schemaVersion': 1,
      'id': 'org.example.pages',
      'name': 'Pages',
      'version': '0.1.0',
      'hostRange': '>=1.0.0 <2.0.0',
      'license': 'MIT',
      'permissions': [
        {
          'capability': 'network.request',
          'origins': ['https://portal.example'],
        },
      ],
      'dependencies': <Object?>[],
      'entry': {'flows': 'flows.json', 'views': 'views.json'},
      'contributes': [
        {'slot': 'ui.page', 'flow': 'main', 'view': 'home'},
      ],
    }),
    flowsSource: jsonEncode({
      'schemaVersion': 2,
      'flows': {
        'main': {'id': 'main', 'steps': steps},
      },
    }),
    viewsSource: jsonEncode({
      'schemaVersion': 1,
      'pages': {
        'home': {
          'title': '结果',
          'root': {'type': 'text', 'value': 'ok'},
        },
      },
    }),
  );
  final broker = HostBroker(
    transport: transport,
    grants: {
      plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
    },
  );
  final data = await plugin.runFlow(
    'main',
    broker: broker,
    prompts: (_) async => const {},
    maxRequests: maxRequests,
  );
  return (data: data, broker: broker);
}

Map<String, Object?> _pagesStep({
  int maxPages = 20,
  String? totalFallbackPattern,
}) => {
  'id': 'pages',
  'op': 'http_pages',
  'firstUrl': 'https://portal.example/list',
  'nextUrlTemplate': 'https://portal.example/list?pageNum={{page}}',
  'pageStart': 2,
  'maxPages': maxPages,
  'totalPattern': r'共\s*(\d+)\s*页',
  'totalFallbackPattern': ?totalFallbackPattern,
  'responseType': 'html',
  'savePagesAs': 'pages',
  'saveCountAs': 'pageCount',
};

Map<String, Object?> _emitCount() => {
  'id': 'emitCount',
  'op': 'emit',
  'input': 'pageCount',
  'saveAs': 'pageCount',
};

void main() {
  test('末页兜底：页体只有 page.pageNum=N 时按 N+1 页抓取且不死循环', () async {
    final transport = _FnTransport((request) async {
      final page = request.url.queryParameters['pageNum'];
      if (page == null) {
        // 真实教务分页页的常见形态：没有「共 N 页」，只有末页链接。
        return const TransportResponse(
          status: 200,
          body: '列表 <a href="/aexp/stuIndex.jsp?page.pageNum=3">末页</a>',
        );
      }
      return TransportResponse(status: 200, body: '第 $page 页');
    });
    final result = await _run([
      _pagesStep(),
      _emitCount(),
    ], transport: transport);
    expect(result.data['pageCount'], 4);
    expect(transport.requests, hasLength(4));
    expect(
      transport.requests
          .skip(1)
          .map((request) => request.url.queryParameters['pageNum']),
      ['2', '3', '4'],
    );
  });

  test('两种分页信号都缺失时只抓 1 页，不发第二次请求', () async {
    // 声明了 nextUrlTemplate 时，没有总数信号就按 maxPages 有界抓取。
    final transport = _FnTransport(
      (request) async => const TransportResponse(status: 200, body: '列表无分页信息'),
    );
    final bounded = await _run([
      _pagesStep(maxPages: 5),
      _emitCount(),
    ], transport: transport);
    expect(bounded.data['pageCount'], 5);
    expect(transport.requests, hasLength(5));

    // 只有一页（maxPages=1，无 nextUrlTemplate）时只发 1 次请求。
    final singleTransport = _FnTransport(
      (request) async => const TransportResponse(status: 200, body: '列表无分页信息'),
    );
    final single = await _run([
      {
        'id': 'pages',
        'op': 'http_pages',
        'firstUrl': 'https://portal.example/list',
        'maxPages': 1,
        'responseType': 'html',
        'savePagesAs': 'pages',
        'saveCountAs': 'pageCount',
      },
      _emitCount(),
    ], transport: singleTransport);
    expect(single.data['pageCount'], 1);
    expect(singleTransport.requests, hasLength(1));
  });

  test('totalPattern 优先于兜底：命中「共 N 页」时按 N 页结束', () async {
    final transport = _FnTransport((request) async {
      final page = request.url.queryParameters['pageNum'];
      if (page == null) {
        return const TransportResponse(
          status: 200,
          body: '共 2 页 <a href="/list?pageNum=9">末页</a>',
        );
      }
      return TransportResponse(status: 200, body: '第 $page 页');
    });
    final result = await _run([
      _pagesStep(),
      _emitCount(),
    ], transport: transport);
    expect(result.data['pageCount'], 2);
    expect(transport.requests, hasLength(2));
  });

  test('显式传空字符串可关闭末页兜底', () async {
    final transport = _FnTransport((request) async {
      final page = request.url.queryParameters['pageNum'];
      if (page == null) {
        return const TransportResponse(
          status: 200,
          body: '列表 <a href="/list?pageNum=3">末页</a>',
        );
      }
      return TransportResponse(status: 200, body: '第 $page 页');
    });
    final result = await _run([
      _pagesStep(maxPages: 3, totalFallbackPattern: ''),
      _emitCount(),
    ], transport: transport);
    // 关闭兜底后没有总数信号，按 maxPages 抓满 3 页（默认兜底会停在 4 页）。
    expect(result.data['pageCount'], 3);
    expect(transport.requests, hasLength(3));
  });

  test('兜底正则非法时在解析期就拒绝', () async {
    await expectLater(
      _run(
        [_pagesStep(totalFallbackPattern: '(')],
        transport: _FnTransport(
          (_) async => const TransportResponse(status: 200, body: ''),
        ),
      ),
      throwsA(
        isA<PluginFailure>().having((e) => e.code, 'code', 'FLOW_INVALID'),
      ),
    );
  });
}
