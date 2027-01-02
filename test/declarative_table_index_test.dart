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
      'id': 'org.example.tableindex',
      'name': 'TableIndex',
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

const _page = '''
<html><body>
<table id="nav" class="plain"><tr><th>导航</th><th>说明</th></tr>
  <tr><td>首页</td><td>无关</td></tr></table>
<table id="grades" class="table">
  <tr><th>课程名称</th><th>成绩</th><th>学分</th></tr>
  <tr><td>高等数学</td><td>92</td><td>4.0</td></tr>
  <tr><td>大学物理</td><td>85</td><td>3.0</td></tr>
</table>
<table id="empty"><tr><th>课程名称</th><th>成绩</th></tr>
  <tr><td>暂无数据</td><td></td></tr></table>
</body></html>
''';

void main() {
  test('枚举表格并保留与 parse_table_grid 一致的顺序下标', () {
    final summaries = summarizeHtmlTables(_page);
    expect(summaries.length, 2);
    expect([for (final s in summaries) s.index], [0, 1]);
    expect([for (final s in summaries) s.id], ['nav', 'grades']);
    expect(summaries[0].header, ['导航', '说明']);
    expect(summaries[0].rowCount, 1);
    expect(summaries[1].header, ['课程名称', '成绩', '学分']);
    expect(summaries[1].headerText, '课程名称 成绩 学分');
    expect(summaries[1].rowCount, 2);
    expect(summaries[1].colCount, 3);
  });

  test('includeEmpty 只影响是否列出空表，不改变下标', () {
    final skipped = summarizeHtmlTables(_page, includeEmpty: false);
    expect([for (final s in skipped) s.index], [0, 1]);
    final included = summarizeHtmlTables(_page, includeEmpty: true);
    expect([for (final s in included) s.index], [0, 1, 2]);
    expect(included.last.id, 'empty');
    expect(included.last.rowCount, 0);
    expect(included.last.header, ['课程名称', '成绩']);
  });

  test('合并表头按列去重拼接，headerRows 可为 0', () {
    const html = '''
<table><tr><th colspan="2">上午</th><th rowspan="2">节次</th></tr>
<tr><th>一</th><th>二</th></tr><tr><td>课A</td><td>课B</td><td>1</td></tr></table>
''';
    final twoRows = summarizeHtmlTables(html, headerRows: 2);
    expect(twoRows.single.header, ['上午 一', '上午 二', '节次']);
    expect(twoRows.single.rowCount, 1);
    final zeroRows = summarizeHtmlTables(html, headerRows: 0);
    expect(zeroRows.single.header, isEmpty);
    expect(zeroRows.single.rowCount, 3);
  });

  test('多文档按顺序合并，index 连续', () {
    final summaries = summarizeHtmlTables([
      '<table id="a"><tr><th>课程</th></tr><tr><td>甲</td></tr></table>',
      '<table id="b"><tr><th>课程</th></tr><tr><td>乙</td></tr></table>',
    ]);
    expect([for (final s in summaries) s.id], ['a', 'b']);
    expect([for (final s in summaries) s.index], [0, 1]);
  });

  test('无匹配表时 allowEmpty 决定返回空列表或报错', () {
    expect(
      summarizeHtmlTables('<html><body>没有表格</body></html>', allowEmpty: true),
      isEmpty,
    );
    expect(
      () => summarizeHtmlTables('<html><body>没有表格</body></html>'),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'PARSER_TABLE_NOT_FOUND',
        ),
      ),
    );
  });

  test('非法 headerRows 在库层与解析期分别拒绝', () async {
    expect(
      () => summarizeHtmlTables(_page, headerRows: 4),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'FLOW_INVALID',
        ),
      ),
    );
    await expectLater(
      _run([
        {
          'id': 'index',
          'op': 'parse_table_index',
          'input': 'html',
          'headerRows': 4,
          'saveAs': 'tables',
        },
      ]),
      throwsA(isA<PluginFailure>()),
    );
    await expectLater(
      _run([
        {
          'id': 'index',
          'op': 'parse_table_index',
          'input': 'html',
          'includeEmpty': 'yes',
          'saveAs': 'tables',
        },
      ]),
      throwsA(isA<PluginFailure>()),
    );
  });

  test('flow 枚举后按 headerText 选表并用同一 index 取网格', () async {
    final data = await _run(
      [
        {
          'id': 'index',
          'op': 'parse_table_index',
          'input': 'html',
          'saveAs': 'tables',
        },
        {
          'id': 'list',
          'op': 'extract',
          'input': 'tables',
          'format': 'json',
          'path': 'tables',
          'saveAs': 'tableList',
        },
        {
          'id': 'gradeOnly',
          'op': 'filter_list',
          'input': 'tableList',
          'field': 'headerText',
          'contains': '成绩',
          'saveAs': 'gradeTables',
        },
        {
          'id': 'picked',
          'op': 'extract',
          'input': 'gradeTables',
          'format': 'json',
          'path': '0.index',
          'saveAs': 'gradeIndex',
        },
        {
          'id': 'grid',
          'op': 'parse_table_grid',
          'input': 'html',
          'tableSelector': 'table',
          'tableIndex': 1,
          'headerRows': 1,
          'saveAs': 'grid',
        },
        {
          'id': 'cell',
          'op': 'extract',
          'input': 'grid',
          'format': 'json',
          'path': 'rows.0.1',
          'saveAs': 'cell',
        },
        {
          'id': 'emitIndex',
          'op': 'emit',
          'input': 'gradeIndex',
          'saveAs': 'gradeIndex',
        },
        {'id': 'emitCell', 'op': 'emit', 'input': 'cell', 'saveAs': 'cell'},
        {
          'id': 'emitCount',
          'op': 'emit',
          'input': 'tables',
          'saveAs': 'tables',
        },
      ],
      initialVars: {'html': _page},
    );
    expect(data['gradeIndex'], 1);
    expect(data['cell'], '92');
    final tables = (data['tables'] as Map).cast<String, Object?>();
    expect(tables['count'], 2);
  });

  test('flow 空页面按 allowEmpty 返回 count=0', () async {
    final data = await _run(
      [
        {
          'id': 'index',
          'op': 'parse_table_index',
          'input': 'html',
          'allowEmpty': true,
          'saveAs': 'tables',
        },
        {'id': 'emit', 'op': 'emit', 'input': 'tables', 'saveAs': 'tables'},
      ],
      initialVars: {'html': '<html><body><p>结构变了</p></body></html>'},
    );
    final tables = (data['tables'] as Map).cast<String, Object?>();
    expect(tables['count'], 0);
    expect(tables['tables'], isEmpty);
  });

  test('parse_tables 按序号取表越界时，allowEmpty 决定空结果还是报错', () async {
    final steps = [
      {
        'id': 'byIndex',
        'op': 'parse_tables',
        'input': 'html',
        'tableSelector': 'table',
        'tableIndex': 5,
        'allowEmpty': true,
        'columns': {
          'courseName': '课程名称',
        },
        'saveAs': 'rows',
      },
      {'id': 'emit', 'op': 'emit', 'input': 'rows', 'saveAs': 'rows'},
    ];
    // 真机现象（2027-01-02）：学业要求页在服务端渲染出空树，页面上没有任何
    // `<table>`，按序号取表必然越界。旧实现无视 allowEmpty 直接抛
    // PARSER_TABLE_NOT_FOUND，导致整项同步失败，插件声明 allowEmpty 也救不回来。
    final data = await _run(steps, initialVars: {'html': _page});
    expect(data['rows'], isEmpty, reason: 'allowEmpty 必须覆盖「表格数不足」这一种空');

    final failing = [
      {
        'id': 'byIndex',
        'op': 'parse_tables',
        'input': 'html',
        'tableSelector': 'table',
        'tableIndex': 5,
        'allowEmpty': false,
        'columns': {
          'courseName': '课程名称',
        },
        'saveAs': 'rows',
      },
    ];
    await expectLater(
      () => _run(failing, initialVars: {'html': _page}),
      throwsA(
        predicate<Object>((e) => e.toString().contains('PARSER_TABLE_NOT_FOUND')),
      ),
      reason: '没有声明 allowEmpty 时仍要失败关闭，不能静默返回空',
    );
  });
}