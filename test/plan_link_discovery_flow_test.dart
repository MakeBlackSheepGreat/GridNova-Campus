import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_manifest.dart';

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) async {
    throw StateError('链接发现不应发起网络请求');
  }
}

/// 合成培养方案页：所有链接与文案都是测试用固定值，不含真实教务页面内容。
const String _planPageHtml = '''
<html><body>
  <a href="/viewer.html?file=%2Fattachment%2Fplan-2026.pdf">查看培养方案</a>
  <a href="/attachment/plan-2026.pdf">培养方案 PDF</a>
  <a href="/attachment/plan-old.pdf">我的培养计划</a>
  <a href="/attachment/notice.doc">培养方案说明</a>
  <a href="/viewer.html?file=%2Fattachment%2Fsheet.xlsx">培养计划表格</a>
  <a href="/news/2026/plan.html">培养方案新闻</a>
  <a href="https://other.example/attachment/plan-2026.pdf">培养方案外站</a>
  <a href="/viewer.html?file=https://other.example/plan.pdf">培养方案外站预览</a>
  <a href="/viewer.html?file=%2Fattachment%2Fplan-2026.pdf">查看培养方案</a>
  <a href="javascript:void(0)">培养方案下载</a>
  <a href="/attachment/bus.pdf">校车时刻</a>
</body></html>
''';

DeclarativeFlow _flow(Map<String, Object?> step) =>
    DeclarativeFlow.fromDocument({
      'schemaVersion': 2,
      'flows': {
        'f': {
          'id': 'f',
          'steps': [
            step,
            {
              'id': 'out',
              'op': 'emit',
              'input': step['saveAs'],
              'saveAs': 'links',
            },
          ],
        },
      },
    }, 'f');

Future<List<Map<String, Object?>>> _discover(Map<String, Object?> step) async {
  final broker = HostBroker(
    transport: _NoTransport(),
    grants: const <String, PluginGrant>{},
  );
  final result = await _flow(step).run(
    broker: broker,
    pluginId: 'org.example.plan',
    prompts: (_) async => const <String, String>{},
    initialVars: {'page': _planPageHtml},
  );
  return (result.outputs['links'] as List).cast<Map<String, Object?>>();
}

void main() {
  test('extract_links 解包预览页包裹并只保留同源 PDF 附件，丢弃 office/外站/新闻/脚本链接', () async {
    final links = await _discover({
      'id': 'links',
      'op': 'extract_links',
      'input': 'page',
      'baseUrl': 'https://jw.example/xsxy/plan.html',
      'includeTextAny': ['培养方案', '培养计划'],
      'unwrapQueryParam': 'file',
      'pdfSignalsOnly': true,
      'max': 8,
      'saveAs': 'links',
    });

    expect(links.map((link) => link['url']), [
      'https://jw.example/attachment/plan-2026.pdf',
      'https://jw.example/attachment/plan-old.pdf',
    ]);
    expect(links.map((link) => link['label']), ['查看培养方案', '我的培养计划']);
    expect(links.first['unwrapped'], isTrue);
    expect(
      links.first['wrapperUrl'],
      'https://jw.example/viewer.html?file=%2Fattachment%2Fplan-2026.pdf',
    );
    // 未解包的链接保持原形状，只含 label/url。
    expect(links.last.keys.toSet(), {'label', 'url'});
  });

  test('pdfSignalsOnly 关闭时保持原行为，包裹链接原样返回', () async {
    final links = await _discover({
      'id': 'links',
      'op': 'extract_links',
      'input': 'page',
      'baseUrl': 'https://jw.example/xsxy/plan.html',
      'includeTextAny': ['培养方案'],
      'max': 8,
      'saveAs': 'links',
    });
    expect(links.map((link) => link['label']), [
      '查看培养方案',
      '培养方案 PDF',
      '培养方案说明',
      '培养方案新闻',
      '培养方案外站预览',
    ]);
    expect(
      links.every((link) => link.keys.toSet().contains('unwrapped')),
      isFalse,
    );
    // 未开解包时，外站只可能出现在预览页参数里；链接自身仍是同源地址。
    expect(links.map((link) => Uri.parse(link['url'] as String).host).toSet(), {
      'jw.example',
    });
  });

  test('解包目标跨源、非 HTTPS 或带 userInfo 时丢弃该候选', () async {
    const html = '''
<a href="/viewer.html?file=http%3A%2F%2Fjw.example%2Fa.pdf">培养方案</a>
<a href="/viewer.html?file=https%3A%2F%2Fuser%40jw.example%2Fb.pdf">培养方案</a>
<a href="/viewer.html?file=https%3A%2F%2Fother.example%2Fc.pdf">培养方案</a>
<a href="/viewer.html?file=%2Fok.pdf">培养方案</a>
''';
    final broker = HostBroker(
      transport: _NoTransport(),
      grants: const <String, PluginGrant>{},
    );
    final result =
        await _flow({
          'id': 'links',
          'op': 'extract_links',
          'input': 'page',
          'baseUrl': 'https://jw.example/xsxy/plan.html',
          'includeTextAny': ['培养方案'],
          'unwrapQueryParam': 'file',
          'pdfSignalsOnly': true,
          'saveAs': 'links',
        }).run(
          broker: broker,
          pluginId: 'org.example.plan',
          prompts: (_) async => const <String, String>{},
          initialVars: {'page': html},
        );
    final links = (result.outputs['links'] as List)
        .cast<Map<String, Object?>>();
    expect(links.map((link) => link['url']), ['https://jw.example/ok.pdf']);
    expect(links.single['unwrapped'], isTrue);
  });

  test('unwrapQueryParam / pdfSignalsOnly 的非法取值在解析期被拒绝', () {
    for (final step in <Map<String, Object?>>[
      {
        'id': 'links',
        'op': 'extract_links',
        'input': 'page',
        'baseUrl': 'https://jw.example/x.html',
        'unwrapQueryParam': '../file',
        'saveAs': 'links',
      },
      {
        'id': 'links',
        'op': 'extract_links',
        'input': 'page',
        'baseUrl': 'https://jw.example/x.html',
        'pdfSignalsOnly': 'yes',
        'saveAs': 'links',
      },
    ]) {
      expect(
        () => _flow(step),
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
}
