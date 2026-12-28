import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/table_grid.dart';

class _FnTransport implements NetworkTransport {
  _FnTransport(this.handler);
  final Future<TransportResponse> Function(TransportRequest request) handler;

  @override
  Future<TransportResponse> send(TransportRequest request) => handler(request);
}

Future<Map<String, Object?>> _run(
  List<Map<String, Object?>> steps, {
  Map<String, Object?> initialVars = const {},
}) async {
  final plugin = ExternalPlugin.fromJson(
    manifestSource: jsonEncode({
      'schemaVersion': 1,
      'id': 'org.example.grid',
      'name': 'Grid',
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
          'title': '结果',
          'root': {'type': 'text', 'value': 'ok'},
        },
      },
    }),
  );
  return plugin.runFlow(
    'main',
    broker: HostBroker(
      transport: _FnTransport(
        (_) async => throw StateError('unexpected network request'),
      ),
      grants: {
        plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
      },
    ),
    prompts: (_) async => const {},
    initialVars: initialVars,
  );
}

const _gridHtml = '''
<table id="kb">
  <tr><td rowspan="2">1-2</td><td>语文</td><td>数学</td></tr>
  <tr><td colspan="2">实验</td></tr>
  <tr><td>3-4</td><td>英语</td></tr>
</table>
''';

void main() {
  test('rowspan/colspan 展开为矩形网格并保留 span 信息', () {
    final grid = parseHtmlTableGrids([_gridHtml], selector: '#kb');
    expect(grid.rowCount, 3);
    expect(grid.colCount, 3);
    expect(grid.header, isEmpty);
    expect(grid.rows, [
      ['1-2', '语文', '数学'],
      ['1-2', '实验', '实验'],
      ['3-4', '英语', ''],
    ]);
    expect(grid.spans, [
      [
        [1, 2],
        [1, 1],
        [1, 1],
      ],
      [
        [0, 0],
        [2, 1],
        [0, 0],
      ],
      [
        [1, 1],
        [1, 1],
        [0, 0],
      ],
    ]);
  });

  test('多行合并表头按列去重拼接', () {
    final grid = parseHtmlTableGrids(
      [
        '''
<table id="g">
  <tr><th colspan="2">上午</th><th rowspan="2">节次</th></tr>
  <tr><th>一</th><th>二</th></tr>
  <tr><td>课A</td><td>课B</td><td>1</td></tr>
</table>
''',
      ],
      selector: 'table',
      headerRows: 2,
    );
    expect(grid.header, ['上午 一', '上午 二', '节次']);
    expect(grid.rows, [
      ['课A', '课B', '1'],
    ]);
  });

  test('单元格内换行保留，多课程行可由插件再拆分', () {
    final grid = parseHtmlTableGrids(
      [
        '''
<table>
  <tr><th>课程</th><th>时间</th></tr>
  <tr><td>语文
教师甲</td><td>1-2
1-16周</td></tr>
</table>
''',
      ],
      selector: 'table',
      headerRows: 1,
    );
    expect(grid.header, ['课程', '时间']);
    expect(grid.rows, [
      ['语文\n教师甲', '1-2\n1-16周'],
    ]);
  });

  test('单元格内 <br> 与块级课程格保留换行边界', () {
    final grid = parseHtmlTableGrids(
      [
        '''
<table>
  <tr><th>课程</th><th>时间</th></tr>
  <tr>
    <td><div class="kbcontent">课程A<br>教师A<br>1-16周<br>东1-101</div><div class="kbcontent">课程B<br>教师B<br>3-4周<br>西2-201</div></td>
    <td>1-2节<br>1-16周</td>
  </tr>
</table>
''',
      ],
      selector: 'table',
      headerRows: 1,
    );
    expect(grid.rows, [
      ['课程A\n教师A\n1-16周\n东1-101\n课程B\n教师B\n3-4周\n西2-201', '1-2节\n1-16周'],
    ]);
  });

  test('tableIndex 在多文档合并后的表列表上取值', () {
    final grid = parseHtmlTableGrids(
      [
        '<table><tr><td>第一页</td></tr></table>',
        '<table><tr><td>第二页</td></tr></table>',
      ],
      selector: 'table',
      tableIndex: 1,
    );
    expect(grid.rows, [
      ['第二页'],
    ]);
  });

  test('占位行与空行按 skipEmptyRows 跳过或保留', () {
    const html = '''
<table>
  <tr><td>课</td><td>师</td></tr>
  <tr><td>暂无数据</td><td></td></tr>
  <tr><td></td><td></td></tr>
</table>
''';
    final skipped = parseHtmlTableGrids([html], selector: 'table');
    expect(skipped.rows, [
      ['课', '师'],
    ]);
    final kept = parseHtmlTableGrids(
      [html],
      selector: 'table',
      skipEmptyRows: false,
    );
    expect(kept.rowCount, 3);
    expect(kept.rows[1], ['暂无数据', '']);
    expect(kept.rows[2], ['', '']);
  });

  test('无匹配表时 allowEmpty 决定返回空网格或报错', () {
    final empty = parseHtmlTableGrids(
      const [],
      selector: 'table',
      allowEmpty: true,
    );
    expect(empty.rowCount, 0);
    expect(empty.colCount, 0);
    expect(empty.header, isEmpty);
    expect(
      () => parseHtmlTableGrids(const [], selector: 'table'),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'PARSER_TABLE_NOT_FOUND',
        ),
      ),
    );
    final onlyPlaceholder = parseHtmlTableGrids(
      ['<table><tr><td>暂无记录</td></tr></table>'],
      selector: 'table',
      allowEmpty: true,
    );
    expect(onlyPlaceholder.rows, isEmpty);
  });

  test('越界表序号与非法 headerRows 分别报错', () {
    expect(
      () => parseHtmlTableGrids([_gridHtml], selector: '#kb', tableIndex: 1),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'PARSER_TABLE_NOT_FOUND',
        ),
      ),
    );
    expect(
      () => parseHtmlTableGrids([_gridHtml], selector: '#kb', headerRows: 4),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'FLOW_INVALID',
        ),
      ),
    );
  });

  test('flow parse_table_grid 输出可被 extract 按下标取值', () async {
    final data = await _run(
      [
        {
          'id': 'grid',
          'op': 'parse_table_grid',
          'input': 'html',
          'tableSelector': '#kb',
          'saveAs': 'grid',
        },
        {
          'id': 'cell',
          'op': 'extract',
          'input': 'grid',
          'format': 'json',
          'path': 'rows.1.1',
          'saveAs': 'cell',
        },
        {
          'id': 'span',
          'op': 'extract',
          'input': 'grid',
          'format': 'json',
          'path': 'spans.1.1.0',
          'saveAs': 'span',
        },
        {
          'id': 'count',
          'op': 'extract',
          'input': 'grid',
          'format': 'json',
          'path': 'rowCount',
          'saveAs': 'count',
        },
        {'id': 'emitCell', 'op': 'emit', 'input': 'cell', 'saveAs': 'cell'},
        {'id': 'emitSpan', 'op': 'emit', 'input': 'span', 'saveAs': 'span'},
        {'id': 'emitCount', 'op': 'emit', 'input': 'count', 'saveAs': 'count'},
        {'id': 'emitGrid', 'op': 'emit', 'input': 'grid', 'saveAs': 'grid'},
      ],
      initialVars: {'html': _gridHtml},
    );
    expect(data['cell'], '实验');
    expect(data['span'], 2);
    expect(data['count'], 3);
    final grid = (data['grid'] as Map).cast<String, Object?>();
    expect(grid['colCount'], 3);
    expect((grid['rows'] as List).length, 3);
  });

  test('flow 解析期拒绝非法 headerRows/skipEmptyRows 与缺失选择器', () async {
    await expectLater(
      _run([
        {
          'id': 'grid',
          'op': 'parse_table_grid',
          'input': 'html',
          'tableSelector': '#kb',
          'headerRows': 4,
          'saveAs': 'grid',
        },
      ]),
      throwsA(isA<PluginFailure>()),
    );
    await expectLater(
      _run([
        {
          'id': 'grid',
          'op': 'parse_table_grid',
          'input': 'html',
          'tableSelector': '#kb',
          'skipEmptyRows': 'yes',
          'saveAs': 'grid',
        },
      ]),
      throwsA(isA<PluginFailure>()),
    );
    await expectLater(
      _run([
        {
          'id': 'grid',
          'op': 'parse_table_grid',
          'input': 'html',
          'saveAs': 'grid',
        },
      ]),
      throwsA(isA<PluginFailure>()),
    );
  });

  test('flow 空页面由 allowEmpty 决定，null 输入按缺失变量处理', () async {
    final data = await _run(
      [
        {
          'id': 'grid',
          'op': 'parse_table_grid',
          'input': 'html',
          'tableSelector': 'table',
          'allowEmpty': true,
          'saveAs': 'grid',
        },
        {'id': 'emit', 'op': 'emit', 'input': 'grid', 'saveAs': 'grid'},
      ],
      initialVars: {'html': '<html><body><p>页面结构变了</p></body></html>'},
    );
    final grid = (data['grid'] as Map).cast<String, Object?>();
    expect(grid['rowCount'], 0);
    expect(grid['rows'], isEmpty);
    await expectLater(
      _run([
        {
          'id': 'grid',
          'op': 'parse_table_grid',
          'input': 'html',
          'tableSelector': 'table',
          'saveAs': 'grid',
        },
      ], initialVars: const {}),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'FLOW_VARIABLE_MISSING',
        ),
      ),
    );
  });
}
