import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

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
  Map<String, Object?> initialVars = const {},
  _FnTransport? transport,
  int maxRequests = 16,
}) async {
  final plugin = ExternalPlugin.fromJson(
    manifestSource: jsonEncode({
      'schemaVersion': 1,
      'id': 'org.example.batch',
      'name': 'Batch',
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
    transport:
        transport ??
        _FnTransport(
          (_) async => throw StateError('unexpected network request'),
        ),
    grants: {
      plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
    },
  );
  final data = await plugin.runFlow(
    'main',
    broker: broker,
    prompts: (_) async => const {},
    maxRequests: maxRequests,
    initialVars: initialVars,
  );
  return (data: data, broker: broker);
}

void main() {
  test('filter_list 支持 matches、notEquals 与 notEmpty 丢弃坏行', () async {
    final result = await _run(
      [
        {'id': 'parse', 'op': 'parse_json', 'input': 'raw', 'saveAs': 'api'},
        {
          'id': 'validDates',
          'op': 'filter_list',
          'input': 'api',
          'field': 'examDate',
          'matches': r'^\d{4}-\d{2}-\d{2}$',
          'notEmpty': true,
          'saveAs': 'validDates',
        },
        {
          'id': 'active',
          'op': 'filter_list',
          'input': 'api',
          'field': 'status',
          'notEquals': 'cancelled',
          'notEmpty': true,
          'saveAs': 'active',
        },
        {
          'id': 'emitDates',
          'op': 'emit',
          'input': 'validDates',
          'saveAs': 'validDates',
        },
        {
          'id': 'emitActive',
          'op': 'emit',
          'input': 'active',
          'saveAs': 'active',
        },
      ],
      initialVars: {
        'raw': jsonEncode([
          {'id': 'a', 'examDate': '2026-12-30', 'status': 'ok'},
          {'id': 'b', 'examDate': 'bad', 'status': 'ok'},
          {'id': 'c', 'examDate': '', 'status': 'cancelled'},
          {'id': 'd', 'examDate': '2027-01-02', 'status': null},
        ]),
      },
    );
    expect((result.data['validDates']! as List).map((row) => row['id']), [
      'a',
      'd',
    ]);
    expect((result.data['active']! as List).map((row) => row['id']), [
      'a',
      'b',
    ]);
  });

  test('parse_tables 聚合多页 tablelist 并兼容表头行、可选列与占位空表', () async {
    const html1 = '''
<table class="tablelist">
  <thead><tr><th colspan="5"><label>已预约项目汇总</label></th></tr></thead>
  <tbody>
    <tr><th>课程名称</th><th>项目名称</th><th>上课时间</th><th>上课地点</th><th>指导老师</th></tr>
    <tr>
      <td><strong>课程A</strong></td>
      <td>项目 A</td>
      <td>
        3周星期三7-8节
      </td>
      <td>东区实验室</td>
      <td> 教师A </td>
    </tr>
    <tr><td>暂无数据</td><td></td><td></td><td></td><td></td></tr>
  </tbody>
</table>
''';
    const html2 = '''
<table><tr><td>无关表</td><td>说明</td></tr></table>
<table>
  <tr><td>课程名称</td><td>上课时间</td><td>指导老师</td><td>课程号</td></tr>
  <tr><td><em>课程B</em></td><td>4周星期四5-6节</td><td>教师B</td><td></td></tr>
</table>
''';
    const columns = {
      'courseName': ['课程名称'],
      'project': {
        'aliases': ['项目名称'],
        'optional': true,
      },
      'time': ['上课时间'],
      'location': {
        'aliases': ['上课地点'],
        'optional': true,
      },
      'teacher': ['指导老师'],
      'code': {
        'aliases': ['课程号'],
        'optional': true,
      },
    };
    final result = await _run(
      [
        {
          'id': 'parse',
          'op': 'parse_tables',
          'input': 'pages',
          'tableSelector': 'table',
          'columns': columns,
          'all': true,
          'allowEmpty': true,
          'saveAs': 'rows',
        },
        {'id': 'emit', 'op': 'emit', 'input': 'rows', 'saveAs': 'rows'},
      ],
      initialVars: {
        'pages': [html1, html2],
      },
    );
    expect(result.data['rows'], [
      {
        'courseName': '课程A',
        'project': '项目 A',
        'time': '3周星期三7-8节',
        'location': '东区实验室',
        'teacher': '教师A',
        'code': null,
      },
      {
        'courseName': '课程B',
        'project': null,
        'time': '4周星期四5-6节',
        'location': null,
        'teacher': '教师B',
        'code': '',
      },
    ]);

    const emptyHtml = '''
<table class="tablelist">
  <thead><tr><th>汇总</th></tr></thead>
  <tbody>
    <tr><th>课程名称</th><th>上课时间</th></tr>
    <tr><td>暂无记录</td><td></td></tr>
  </tbody>
</table>
''';
    final empty = await _run(
      [
        {
          'id': 'parse',
          'op': 'parse_tables',
          'input': 'pages',
          'tableSelector': 'table.tablelist',
          'columns': {
            'courseName': ['课程名称'],
            'time': ['上课时间'],
          },
          'all': true,
          'allowEmpty': true,
          'saveAs': 'rows',
        },
        {'id': 'emit', 'op': 'emit', 'input': 'rows', 'saveAs': 'rows'},
      ],
      initialVars: {
        'pages': [emptyHtml],
      },
    );
    expect(empty.data['rows'], isEmpty);
  });

  test('append_list 合并、忽略缺失源并按 uniqueBy 去重', () async {
    final result = await _run(
      [
        {
          'id': 'append',
          'op': 'append_list',
          'inputs': ['first', 'missing', 'second'],
          'uniqueBy': 'id',
          'saveAs': 'rows',
        },
        {'id': 'emit', 'op': 'emit', 'input': 'rows', 'saveAs': 'rows'},
      ],
      initialVars: {
        'first': [
          {'id': 'a', 'value': 1},
          {'id': 'b', 'value': 2},
        ],
        'second': [
          {'id': 'b', 'value': 20},
          {'id': 'c', 'value': 3},
          {'id': null, 'value': 4},
        ],
      },
    );
    expect(result.data['rows'], [
      {'id': 'a', 'value': 1},
      {'id': 'b', 'value': 2},
      {'id': 'c', 'value': 3},
      {'id': null, 'value': 4},
    ]);
  });

  test('extract_links 与 fetch_urls 限定同源、逐页容错且不记录 URL/正文', () async {
    final transport = _FnTransport((request) async {
      if (request.url.path == '/grades') {
        return const TransportResponse(status: 200, body: 'grades-body');
      }
      if (request.url.path == '/exams') {
        return const TransportResponse(status: 500, body: 'exams-error');
      }
      if (request.url.path == '/timetable') {
        return const TransportResponse(status: 200, body: 'time-body');
      }
      throw StateError('unexpected path');
    });
    const portalHtml = '''
<a href="/grades"> 成绩 查询 </a>
<a href="/grades#again">成绩重复</a>
<a href="exams?x=1">考试安排</a>
<a href="https://other.example/grades">外站成绩</a>
<a href="/logout">成绩退出</a>
<a href="javascript:void(0)">课表</a>
<a href="/timetable">课表</a>
<a href="/notice">通知</a>
''';
    final result = await _run(
      [
        {
          'id': 'links',
          'op': 'extract_links',
          'input': 'portalHtml',
          'baseUrl': 'https://portal.example/index.cfm',
          'selector': 'a[href]',
          'includeTextAny': ['成绩', '考试', '课表'],
          'excludeUrlContains': ['logout', 'javascript:'],
          'max': 8,
          'saveAs': 'links',
        },
        {
          'id': 'fetch',
          'op': 'fetch_urls',
          'input': 'links',
          'headers': {'X-Trace': 'syn'},
          'responseType': 'html',
          'max': 8,
          'saveAs': 'pages',
        },
        {'id': 'emitLinks', 'op': 'emit', 'input': 'links', 'saveAs': 'links'},
        {'id': 'emitPages', 'op': 'emit', 'input': 'pages', 'saveAs': 'pages'},
      ],
      initialVars: {'portalHtml': portalHtml},
      transport: transport,
    );
    expect(result.data['links'], [
      {'label': '成绩 查询', 'url': 'https://portal.example/grades'},
      {'label': '考试安排', 'url': 'https://portal.example/exams?x=1'},
      {'label': '课表', 'url': 'https://portal.example/timetable'},
    ]);
    final pages = result.data['pages']! as List;
    expect(pages, hasLength(3));
    expect(pages[0]['ok'], isTrue);
    expect(pages[0]['body'], 'grades-body');
    expect(pages[1]['ok'], isFalse);
    expect(pages[1]['status'], 500);
    expect(pages[1]['error'], 'HTTP_STATUS');
    expect(pages[2]['ok'], isTrue);
    expect(transport.requests, hasLength(3));
    expect(
      transport.requests.every((r) => r.headers['X-Trace'] == 'syn'),
      isTrue,
    );
    final trace = result.broker.trace.toString();
    expect(trace, isNot(contains('portal.example')));
    expect(trace, isNot(contains('grades-body')));
    expect(trace, isNot(contains('/grades')));
  });

  test('http_pages 按总页数有界分页并受 flow 请求预算约束', () async {
    final transport = _FnTransport((request) async {
      if (request.url.queryParameters['term'] != '2026-2027-1') {
        return const TransportResponse(status: 400, body: 'bad term');
      }
      expect(request.headers['X-Term'], '2026-2027-1');
      final page = request.url.queryParameters['pageNum'];
      if (page == null) {
        return const TransportResponse(status: 200, body: 'page-1 共 3 页');
      }
      return TransportResponse(status: 200, body: 'page-$page');
    });
    final result = await _run(
      [
        {
          'id': 'pages',
          'op': 'http_pages',
          'firstUrl': 'https://portal.example/list?term={{activeSemesterId}}',
          'nextUrlTemplate':
              'https://portal.example/list?term={{activeSemesterId}}&pageNum={{page}}',
          'pageStart': 2,
          'maxPages': 20,
          'totalPattern': r'共\s*(\d+)\s*页',
          'headers': {'X-Term': '{{activeSemesterId}}'},
          'responseType': 'html',
          'savePagesAs': 'pages',
          'saveCountAs': 'pageCount',
        },
        {'id': 'emitPages', 'op': 'emit', 'input': 'pages', 'saveAs': 'pages'},
        {
          'id': 'emitCount',
          'op': 'emit',
          'input': 'pageCount',
          'saveAs': 'pageCount',
        },
      ],
      initialVars: {'activeSemesterId': '2026-2027-1'},
      transport: transport,
    );
    expect(result.data['pages'], ['page-1 共 3 页', 'page-2', 'page-3']);
    expect(result.data['pageCount'], 3);
    expect(transport.requests, hasLength(3));
    final trace = result.broker.trace.toString();
    expect(trace, isNot(contains('portal.example')));
    expect(trace, isNot(contains('page-1')));

    final budgetTransport = _FnTransport((request) async {
      final page = request.url.queryParameters['pageNum'];
      return TransportResponse(
        status: 200,
        body: page == null ? '共 4 页' : 'page-$page',
      );
    });
    await expectLater(
      _run(
        [
          {
            'id': 'pages',
            'op': 'http_pages',
            'firstUrl': 'https://portal.example/list',
            'nextUrlTemplate': 'https://portal.example/list?pageNum={{page}}',
            'maxPages': 4,
            'totalPattern': r'共\s*(\d+)\s*页',
            'responseType': 'html',
            'savePagesAs': 'pages',
          },
        ],
        transport: budgetTransport,
        maxRequests: 2,
      ),
      throwsA(
        isA<PluginFailure>().having(
          (error) => error.code,
          'code',
          'FLOW_BUDGET_EXCEEDED',
        ),
      ),
    );
    expect(budgetTransport.requests, hasLength(2));
  });

  test(
    'parse_html_records 支持多 selector、value/文本兜底、optional/default 与正则捕获',
    () async {
      const html = '''
<html><body>
  <input id="xh_id" value=" S001 ">
  <span id="nameText"> 示例　学生 </span>
  <input name="xh" value="SHOULD_NOT_WIN">
  <input name="zy_id" value="计算机">
  <div data-content="示例学院">忽略文本</div>
  <span class="code">CODE-2026-07</span>
</body></html>
''';
      final result = await _run(
        [
          {
            'id': 'records',
            'op': 'parse_html_records',
            'input': 'html',
            'fields': {
              'studentNo': {
                'selectors': ['#xh_id', 'input[name="xh"]'],
              },
              'name': {
                'selectors': ['#missing', '#nameText'],
                'regex': r'^\s*(.*?)\s*$',
                'group': 1,
              },
              'major': {
                'selectors': ['input[name="zy_id"]'],
              },
              'college': {
                'selectors': ['[data-content]'],
                'attributes': ['data-content'],
              },
              'code': {
                'selectors': ['.code'],
                'regex': r'CODE-(\d+)-(\d+)',
                'group': 2,
              },
              'className': {
                'selectors': ['#missing'],
                'optional': true,
              },
              'grade': {
                'selectors': ['#missing'],
                'default': '2026',
              },
            },
            'allowEmpty': false,
            'saveAs': 'records',
          },
          {'id': 'emit', 'op': 'emit', 'input': 'records', 'saveAs': 'records'},
        ],
        initialVars: {'html': html},
      );
      expect(result.data['records'], [
        {
          'studentNo': 'S001',
          'name': '示例 学生',
          'major': '计算机',
          'college': '示例学院',
          'code': '07',
          'className': null,
          'grade': '2026',
        },
      ]);
      expect(result.broker.trace.toString(), isNot(contains('S001')));
    },
  );

  test('parse_html_records 支持节点属性与子节点多列，缺必需字段/空结果安全失败', () async {
    const html = '''
<section>
  <div class="req" xfyqjd_id="req-1" data-content="必修要求">
    <p yxxf="6.0" yqzdxf="10" sftg="0"></p>
    <span class="name">名称 一</span>
  </div>
  <div class="req" xfyqjd_id="req-2" data-content="选修要求">
    <p yxxf="4" yqzdxf="6" sftg="1"></p>
  </div>
</section>
''';
    final result = await _run(
      [
        {
          'id': 'records',
          'op': 'parse_html_records',
          'input': 'html',
          'itemSelector': ['section.absent', 'div.req'],
          'fields': {
            'id': {
              'attributes': ['xfyqjd_id'],
              'textFallback': false,
            },
            'name': {
              'selectors': ['.name'],
              'optional': true,
            },
            'label': {
              'attributes': ['data-content'],
              'textFallback': true,
            },
            'earnedCredit': {
              'selectors': ['p[yxxf]'],
              'attributes': ['yxxf'],
              'textFallback': false,
            },
            'requiredCredit': {
              'selectors': ['p[yqzdxf]'],
              'attributes': ['yqzdxf'],
              'textFallback': false,
            },
            'passed': {
              'selectors': ['p[sftg]'],
              'attributes': ['sftg'],
              'textFallback': false,
            },
            'code': {
              'selectors': ['p[yxxf]'],
              'attributes': ['yxxf'],
              'textFallback': false,
              'regex': r'^(\d+)',
              'group': 1,
            },
          },
          'saveAs': 'records',
        },
        {'id': 'emit', 'op': 'emit', 'input': 'records', 'saveAs': 'records'},
      ],
      initialVars: {'html': html},
    );
    expect(result.data['records'], [
      {
        'id': 'req-1',
        'name': '名称 一',
        'label': '必修要求',
        'earnedCredit': '6.0',
        'requiredCredit': '10',
        'passed': '0',
        'code': '6',
      },
      {
        'id': 'req-2',
        'name': null,
        'label': '选修要求',
        'earnedCredit': '4',
        'requiredCredit': '6',
        'passed': '1',
        'code': '4',
      },
    ]);

    final empty = await _run(
      [
        {
          'id': 'records',
          'op': 'parse_html_records',
          'input': 'html',
          'itemSelector': '.absent',
          'fields': {
            'id': {
              'attributes': ['xfyqjd_id'],
              'textFallback': false,
            },
          },
          'saveAs': 'records',
        },
        {'id': 'emit', 'op': 'emit', 'input': 'records', 'saveAs': 'records'},
      ],
      initialVars: {'html': '<div class="empty"></div>'},
    );
    expect(empty.data['records'], isEmpty);

    await expectLater(
      _run(
        [
          {
            'id': 'records',
            'op': 'parse_html_records',
            'input': 'html',
            'itemSelector': 'div.req',
            'fields': {
              'id': {
                'attributes': ['xfyqjd_id'],
                'textFallback': false,
              },
            },
            'saveAs': 'records',
          },
        ],
        initialVars: {'html': '<div class="req"></div>'},
      ),
      throwsA(
        isA<PluginFailure>().having(
          (error) => error.code,
          'code',
          'PARSER_FIELD_MISSING',
        ),
      ),
    );
    await expectLater(
      _run(
        [
          {
            'id': 'records',
            'op': 'parse_html_records',
            'input': 'html',
            'itemSelector': '.absent',
            'allowEmpty': false,
            'fields': {
              'id': {
                'attributes': ['xfyqjd_id'],
                'textFallback': false,
              },
            },
            'saveAs': 'records',
          },
        ],
        initialVars: {'html': '<div></div>'},
      ),
      throwsA(
        isA<PluginFailure>().having(
          (error) => error.code,
          'code',
          'PARSER_RECORD_NOT_FOUND',
        ),
      ),
    );
  });
}
