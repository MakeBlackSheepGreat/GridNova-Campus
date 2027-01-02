import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';

class _FnTransport implements NetworkTransport {
  _FnTransport(this.handler);
  final Future<TransportResponse> Function(TransportRequest r) handler;
  @override
  Future<TransportResponse> send(TransportRequest r) => handler(r);
}

Future<Map<String, Object?>> _run(List<Map<String, Object?>> steps, Map<String, Object?> vars) async {
  final plugin = ExternalPlugin.fromJson(
    manifestSource: jsonEncode({
      'schemaVersion': 1,
      'id': 'org.example.htmlrec',
      'name': 'HtmlRec',
      'version': '0.1.0',
      'hostRange': '>=1.0.0 <2.0.0',
      'license': 'MIT',
      'permissions': <Object?>[],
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
          'title': 'r',
          'root': {'type': 'text', 'value': 'ok'},
        },
      },
    }),
  );
  return plugin.runFlow(
    'main',
    broker: HostBroker(
      transport: _FnTransport((_) async => throw StateError('no network')),
      grants: {plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest)},
    ),
    prompts: (_) async => const {},
    initialVars: vars,
  );
}

const _html = '<html><body>'
    '<input type="hidden" id="xh_id" name="xh_id" value="5120252791" />'
    '<ul class="treeview" id="ul5120252791start">'
    '<li xfyqjd_id="202531105zx1wfx" fxfyqjd_id=""><div class="title" data-content="必修(默认)">x</div></li>'
    '<li xfyqjd_id="qtkcxfyq"><div class="title" data-content="其他课程">y</div></li>'
    '</ul></body></html>';

void main() {
  test('parse_html_records 能取到属性 id（与真机页面同结构）', () async {
    final data = await _run([
      {
        'id': 'rows',
        'op': 'parse_html_records',
        'input': 'html',
        'itemSelector': '[xfyqjd_id]',
        'allowEmpty': true,
        'saveAs': 'rows',
        'fields': {
          'id': {'attributes': ['xfyqjd_id'], 'textFallback': false},
        },
      },
      {'id': 'emit', 'op': 'emit', 'input': 'rows', 'saveAs': 'rows'},
    ], {'html': _html});
    final rows = (data['rows'] as List).cast<Object?>();
    expect(rows, hasLength(2));
    expect((rows.first as Map)['id'], '202531105zx1wfx');
  });

  test('#id 选择器也能取到隐藏域', () async {
    final data = await _run([
      {
        'id': 'xh',
        'op': 'parse_html_records',
        'input': 'html',
        'itemSelector': '#xh_id',
        'allowEmpty': true,
        'saveAs': 'xh',
        'fields': {
          'v': {'attributes': ['value'], 'textFallback': false},
        },
      },
      {'id': 'emit', 'op': 'emit', 'input': 'xh', 'saveAs': 'xh'},
    ], {'html': _html});
    final rows = (data['xh'] as List).cast<Object?>();
    expect(rows, hasLength(1));
    expect((rows.first as Map)['v'], '5120252791');
  });

  test('extract format=json 支持数字下标路径（0.v）', () async {
    final data = await _run([
      {
        'id': 'rows',
        'op': 'parse_html_records',
        'input': 'html',
        'itemSelector': '#xh_id',
        'allowEmpty': true,
        'saveAs': 'rows',
        'fields': {
          'v': {'attributes': ['value'], 'textFallback': false},
        },
      },
      {
        'id': 'first',
        'op': 'extract',
        'input': 'rows',
        'format': 'json',
        'path': '0.v',
        'optional': true,
        'default': 'NONE',
        'saveAs': 'first',
      },
      {'id': 'emit', 'op': 'emit', 'input': 'first', 'saveAs': 'first'},
    ], {'html': _html});
    expect(data['first'], '5120252791', reason: '列表下标路径必须能取到 0.v');
  });
}