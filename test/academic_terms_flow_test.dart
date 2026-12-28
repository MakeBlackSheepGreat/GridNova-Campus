import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/academic_terms.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

class _NoTransport implements NetworkTransport {
  int calls = 0;

  @override
  Future<TransportResponse> send(TransportRequest request) {
    calls++;
    throw StateError('unexpected network request: ${request.url}');
  }
}

class _ScriptedTransport implements NetworkTransport {
  _ScriptedTransport(this.responses);

  final Map<String, TransportResponse> responses;
  final List<TransportRequest> requests = [];

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    requests.add(request);
    final response = responses[request.url.path];
    if (response == null) {
      throw StateError('unexpected request: ${request.url}');
    }
    return response;
  }
}

DeclarativeFlow _flow(
  List<Map<String, Object?>> steps, {
  int schemaVersion = 2,
}) => DeclarativeFlow.fromDocument({
  'schemaVersion': schemaVersion,
  'flows': {
    'main': {'id': 'main', 'steps': steps},
  },
}, 'main');

Future<Map<String, Object?>> _run(
  List<Map<String, Object?>> steps, {
  Map<String, Object?> vars = const {},
  NetworkTransport? transport,
}) => _flow(steps)
    .run(
      broker: HostBroker(
        transport: transport ?? _NoTransport(),
        grants: {
          'org.example.terms': PluginGrant.fromApproved(
            PluginCapability.networkRequest,
            const ['https://example.test'],
          ),
        },
      ),
      pluginId: 'org.example.terms',
      prompts: (_) async => const {},
      initialVars: vars,
    )
    .then((result) => result.outputs);

Map<String, Object?> _term({
  String xnm = '2026',
  String xqm = '3',
  String start = '2026-09-07',
  String end = '2026-12-27',
}) => {'xnm': xnm, 'xqm': xqm, 'xqkssj': start, 'xqjssj': end};

void main() {
  group('纯学期算法', () {
    test('日期解析接受三种常见分隔并校验月日范围', () {
      expect(parseAcademicDate('2026-09-07'), DateTime(2026, 9, 7));
      expect(parseAcademicDate('2026/9/7'), DateTime(2026, 9, 7));
      expect(parseAcademicDate('2026年9月7日'), DateTime(2026, 9, 7));
      expect(parseAcademicDate(''), isNull);
      expect(parseAcademicDate('2026-13-01'), isNull);
      expect(parseAcademicDate('2026-00-01'), isNull);
      expect(parseAcademicDate('2026-02-32'), isNull);
      expect(parseAcademicDate('2026-02-31'), DateTime(2026, 3, 3));
    });

    test('学期 id 反推 xnm/xqm，第三学期与越界序号都落 16', () {
      final first = resolveSemesterTerm(semesterId: '2026-2027-1');
      expect(first.xnm, '2026');
      expect(first.xqm, '3');
      expect(first.source, 'semester');

      expect(resolveSemesterTerm(semesterId: '2026-2027-2').xqm, '12');
      expect(resolveSemesterTerm(semesterId: '2026-2027-3').xqm, '16');
      expect(resolveSemesterTerm(semesterId: '2026-2027-4').xqm, '16');
    });

    test('课表页优先 selected，其次第一项，再回退 hidden input', () {
      final selected = parseAcademicTermPage(
        '<select id="xnm">'
        '<option value="2025">2025</option>'
        '<option value="2026" selected>2026</option>'
        '</select>'
        '<select name="xqm">'
        '<option value="3">秋</option>'
        '<option value="12" selected>春</option>'
        '</select>',
      );
      expect(selected?.xnm, '2026');
      expect(selected?.xqm, '12');

      final first = parseAcademicTermPage(
        '<select id="xnm"><option value="2024">2024</option></select>'
        '<select id="xqm"><option value="16">第三</option></select>',
      );
      expect(first?.xnm, '2024');
      expect(first?.xqm, '16');

      final hidden = parseAcademicTermPage(
        '<input id="xnm" value="2023">'
        '<input id="xqm" value="12">',
      );
      expect(hidden?.xnm, '2023');
      expect(hidden?.xqm, '12');

      expect(parseAcademicTermPage('<html></html>'), isNull);
    });

    test('8 月边界按本地月份选择当年秋或上一年春', () {
      final august = resolveSemesterTerm(now: DateTime(2026, 8, 1, 0, 1));
      expect(august.xnm, '2026');
      expect(august.xqm, '3');
      expect(august.source, 'month');

      final july = resolveSemesterTerm(now: DateTime(2026, 7, 31, 23, 59));
      expect(july.xnm, '2025');
      expect(july.xqm, '12');

      final january = resolveSemesterTerm(now: DateTime(2026, 1, 1));
      expect(january.xnm, '2025');
      expect(january.xqm, '12');
    });

    test('按学号入学年倒序枚举，当前学年只补已开始学期', () {
      final autumn = enumerateSemesterTerms(
        xnm: '2026',
        xqm: '3',
        now: DateTime(2026, 12, 1),
        studentId: '20230001',
      );
      expect(autumn.map((item) => '${item['xnm']}/${item['xqm']}').toList(), [
        '2026/3',
        '2025/3',
        '2025/12',
        '2024/3',
        '2024/12',
        '2023/3',
        '2023/12',
      ]);
      expect(autumn.first['semesterId'], '2026-2027-1');
      expect(autumn[1]['semesterId'], '2025-2026-1');

      final spring = enumerateSemesterTerms(
        xnm: '2026',
        xqm: '12',
        now: DateTime(2026, 12, 1),
        historyYears: 1,
      );
      expect(spring.map((item) => '${item['xnm']}/${item['xqm']}').toList(), [
        '2026/3',
        '2026/12',
        '2025/3',
        '2025/12',
      ]);
    });

    test('学号无效或早于下限时回退当前学年减 historyYears', () {
      final invalid = enumerateSemesterTerms(
        xnm: '2026',
        xqm: '3',
        now: DateTime(2026, 12, 1),
        studentId: 'abc',
        historyYears: 0,
      );
      expect(invalid, hasLength(1));
      expect(invalid.single['xnm'], '2026');

      final old = enumerateSemesterTerms(
        xnm: '2026',
        xqm: '3',
        now: DateTime(2026, 12, 1),
        studentId: '20140001',
        historyYears: 1,
      );
      expect(old.map((item) => item['xnm']).toList(), ['2026', '2025', '2025']);
    });

    test('自定义 indexCodes 仍保持序号映射与第三学期兜底', () {
      expect(semesterIndexFromCode('2', indexCodes: ['1', '2', '3']), 2);
      expect(semesterIndexFromCode('9', indexCodes: ['1', '2', '3']), 2);
      expect(termCodeForIndex(3, indexCodes: ['1', '2', '3']), '3');
      expect(termCodeForIndex(9, indexCodes: ['1', '2', '3']), '3');
    });
  });

  group('semester_terms flow op', () {
    test('学期 id 优先于页面，输出解析结果与枚举列表且不触网', () async {
      final transport = _NoTransport();
      final outputs = await _run(
        [
          {
            'id': 'terms',
            'op': 'semester_terms',
            'semester': 'semesterId',
            'page': 'pageHtml',
            'now': 'now',
            'studentId': 'studentId',
            'historyYears': 0,
            'saveXnmAs': 'xnm',
            'saveXqmAs': 'xqm',
            'saveSourceAs': 'source',
            'saveTermsAs': 'terms',
            'saveSemesterIdAs': 'semesterIdOut',
          },
          {'id': 'outXnm', 'op': 'emit', 'input': 'xnm', 'saveAs': 'xnm'},
          {'id': 'outXqm', 'op': 'emit', 'input': 'xqm', 'saveAs': 'xqm'},
          {
            'id': 'outSource',
            'op': 'emit',
            'input': 'source',
            'saveAs': 'source',
          },
          {'id': 'outTerms', 'op': 'emit', 'input': 'terms', 'saveAs': 'terms'},
          {
            'id': 'outId',
            'op': 'emit',
            'input': 'semesterIdOut',
            'saveAs': 'semesterIdOut',
          },
        ],
        vars: {
          'semesterId': '2025-2026-2',
          'pageHtml':
              '<select id="xnm"><option value="2024" selected>2024</option></select>'
              '<select id="xqm"><option value="3" selected>3</option></select>',
          'now': '2026-12-01T00:00:00',
          'studentId': '20250001',
        },
        transport: transport,
      );
      expect(transport.calls, 0);
      expect(outputs['xnm'], '2025');
      expect(outputs['xqm'], '12');
      expect(outputs['source'], 'semester');
      expect(outputs['semesterIdOut'], '2025-2026-2');
      expect(outputs['terms'], [
        {'xnm': '2025', 'xqm': '3', 'index': 1, 'semesterId': '2025-2026-1'},
        {'xnm': '2025', 'xqm': '12', 'index': 2, 'semesterId': '2025-2026-2'},
      ]);
    });

    test('无学期 id 时读取页面选中项，页面不可用时按月兜底', () async {
      final pageOutputs = await _run(
        [
          {
            'id': 'terms',
            'op': 'semester_terms',
            'page': 'pageHtml',
            'saveXnmAs': 'xnm',
            'saveXqmAs': 'xqm',
            'saveSourceAs': 'source',
          },
          {'id': 'outXnm', 'op': 'emit', 'input': 'xnm', 'saveAs': 'xnm'},
          {'id': 'outXqm', 'op': 'emit', 'input': 'xqm', 'saveAs': 'xqm'},
          {
            'id': 'outSource',
            'op': 'emit',
            'input': 'source',
            'saveAs': 'source',
          },
        ],
        vars: {
          'pageHtml':
              '<select name="xnm"><option value="2024" selected>2024</option></select>'
              '<select name="xqm"><option value="12" selected>12</option></select>',
        },
      );
      expect(pageOutputs, {'xnm': '2024', 'xqm': '12', 'source': 'page'});

      final monthOutputs = await _run(
        [
          {
            'id': 'terms',
            'op': 'semester_terms',
            'now': 'now',
            'saveXnmAs': 'xnm',
            'saveXqmAs': 'xqm',
            'saveSourceAs': 'source',
          },
          {'id': 'outXnm', 'op': 'emit', 'input': 'xnm', 'saveAs': 'xnm'},
          {'id': 'outXqm', 'op': 'emit', 'input': 'xqm', 'saveAs': 'xqm'},
          {
            'id': 'outSource',
            'op': 'emit',
            'input': 'source',
            'saveAs': 'source',
          },
        ],
        vars: {'now': '2026-07-31T23:59:00'},
      );
      expect(monthOutputs, {'xnm': '2025', 'xqm': '12', 'source': 'month'});
    });

    test('解析期拒绝空输出、重复输出、非法代码与未知字段', () {
      expect(
        () => _flow([
          {'id': 'terms', 'op': 'semester_terms'},
        ]),
        throwsA(
          isA<PluginFailure>().having(
            (failure) => failure.message,
            'message',
            contains('至少提供一个'),
          ),
        ),
      );
      expect(
        () => _flow([
          {
            'id': 'terms',
            'op': 'semester_terms',
            'saveXnmAs': 'same',
            'saveXqmAs': 'same',
          },
        ]),
        throwsA(
          isA<PluginFailure>().having(
            (failure) => failure.message,
            'message',
            contains('不得重复'),
          ),
        ),
      );
      expect(
        () => _flow([
          {
            'id': 'terms',
            'op': 'semester_terms',
            'indexCodes': ['3'],
            'saveTermsAs': 'terms',
          },
        ]),
        throwsA(
          isA<PluginFailure>().having(
            (failure) => failure.message,
            'message',
            contains('2..4'),
          ),
        ),
      );
      expect(
        () => _flow([
          {
            'id': 'terms',
            'op': 'semester_terms',
            'historyYears': 11,
            'saveTermsAs': 'terms',
          },
        ]),
        throwsA(
          isA<PluginFailure>().having(
            (failure) => failure.message,
            'message',
            contains('historyYears'),
          ),
        ),
      );
      expect(
        () => _flow([
          {
            'id': 'terms',
            'op': 'semester_terms',
            'saveTermsAs': 'terms',
            'extra': true,
          },
        ]),
        throwsA(
          isA<PluginFailure>().having(
            (failure) => failure.message,
            'message',
            contains('未知字段'),
          ),
        ),
      );
    });

    test('v1 流程不能使用 semester_terms', () {
      expect(
        () => _flow([
          {'id': 'terms', 'op': 'semester_terms', 'saveTermsAs': 'terms'},
        ], schemaVersion: 1),
        throwsA(
          isA<PluginFailure>().having(
            (failure) => failure.code,
            'code',
            'FLOW_UNKNOWN_OP',
          ),
        ),
      );
    });
  });

  group('校历归一化', () {
    test('默认字段候选、结束日缺失与周数 ceil+clamp 对齐 5.1.1', () {
      final terms = parseCalendarTermPayload({
        'xqlbList': [
          _term(),
          {'xnm': '2026', 'xqm': '12', 'qsrq': '2026/2/23'},
          {
            'xnm': '2027',
            'xqm': '16',
            'startDate': '2027年3月1日',
            'endDate': '2027-09-06',
          },
          {'xnm': '2027', 'xqm': '3', 'xqkssj': '2027-02-30'},
          {
            'xnm': '2028',
            'xqm': '3',
            'xqkssj': '2028-09-01',
            'xqjssj': '2028-09-02',
          },
          {'xnm': '2027', 'xqm': '3', 'xqkssj': 'bad'},
          {'xnm': '', 'xqm': '3', 'xqkssj': '2027-09-01'},
        ],
      });
      expect(terms, isNotNull);
      expect(terms!, hasLength(5));
      expect(terms[0]['name'], '2026-2027学年第一学期');
      expect(terms[0]['totalWeeks'], 16);
      expect(terms[0]['startDate'], '2026-09-07');
      expect(terms[0]['endDate'], '2026-12-27');
      expect(terms[1]['name'], '2026-2027学年第二学期');
      expect(terms[1]['totalWeeks'], 20);
      expect(terms[1]['endDate'], '');
      expect(terms[2]['index'], 3);
      expect(terms[2]['name'], '2027-2028学年第三学期');
      expect(terms[2]['totalWeeks'], 26);
      expect(terms[3]['startDate'], '2027-03-02');
      expect(terms[3]['totalWeeks'], 20);
      expect(terms[4]['totalWeeks'], 16);
    });

    test('字段候选与学期名模板可替换，列表字段按 null 回退', () {
      final terms = parseCalendarTermPayload(
        {
          'xqlbList': null,
          'data': [
            {
              'year': '2026',
              'term': '3',
              'begin': '2026-09-01',
              'finish': '2026-12-22',
            },
          ],
        },
        rules: const CalendarTermRules(
          listFields: ['xqlbList', 'data'],
          xnmFields: ['year'],
          xqmFields: ['term'],
          startFields: ['begin'],
          endFields: ['finish'],
          nameTemplate: '{xnm}-{nextYear}:{label}:{index}:{xqm}',
          minWeeks: 1,
          maxWeeks: 30,
          defaultWeeks: 10,
        ),
      );
      expect(terms, isNotNull);
      expect(terms!.single['name'], '2026-2027:第一:1:3');
      expect(terms.single['totalWeeks'], 16);
    });

    test('响应不是对象或没有列表字段时返回 null，空列表返回空数组', () {
      expect(parseCalendarTermPayload(null), isNull);
      expect(parseCalendarTermPayload([]), isNull);
      expect(parseCalendarTermPayload({'items': 'bad'}), isNull);
      expect(parseCalendarTermPayload({'items': []}), isEmpty);
    });
  });

  group('calendar_terms flow op', () {
    test('按候选顺序请求，首个非 2xx 后继续，保留表单与 Referer', () async {
      final transport = _ScriptedTransport({
        '/missing': const TransportResponse(status: 404, body: 'not found'),
        '/calendar': TransportResponse(
          status: 200,
          body: jsonEncode({
            'xqlbList': [_term()],
          }),
          headers: const {'content-type': 'application/json'},
        ),
      });
      final outputs = await _run([
        {
          'id': 'calendar',
          'op': 'calendar_terms',
          'candidates': [
            {
              'url': 'https://example.test/missing',
              'method': 'POST',
              'form': {'xnm': '', 'xqm': ''},
              'headers': {'Referer': 'https://example.test/missing'},
            },
            {
              'url': 'https://example.test/calendar',
              'method': 'POST',
              'form': {'xnm': '', 'xqm': ''},
              'headers': {'Referer': 'https://example.test/calendar'},
            },
          ],
          'saveTermsAs': 'terms',
          'saveSourceAs': 'source',
        },
        {'id': 'outTerms', 'op': 'emit', 'input': 'terms', 'saveAs': 'terms'},
        {
          'id': 'outSource',
          'op': 'emit',
          'input': 'source',
          'saveAs': 'source',
        },
      ], transport: transport);
      expect(transport.requests, hasLength(2));
      expect(transport.requests.first.method, 'POST');
      expect(transport.requests.first.formBody, {'xnm': '', 'xqm': ''});
      expect(
        transport.requests.first.headers['Referer'],
        'https://example.test/missing',
      );
      expect(outputs['source'], 1);
      final terms = outputs['terms'] as List;
      expect(terms, hasLength(1));
      expect(terms.single['semesterId'], '2026-2027-1');
      expect(terms.single['totalWeeks'], 16);
    });

    test('非法 JSON、空列表与错误结构都继续尝试后续候选', () async {
      final transport = _ScriptedTransport({
        '/invalid': const TransportResponse(status: 200, body: 'not json'),
        '/empty': const TransportResponse(status: 200, body: '{"items":[]}'),
        '/bad-shape': const TransportResponse(
          status: 200,
          body: '{"xqlbList":"bad"}',
        ),
        '/bad-xnm': const TransportResponse(
          status: 200,
          body: '{"items":[{"xnm":"2026级","xqm":"3","xqkssj":"2026-09-01"}]}',
        ),
        '/ok': TransportResponse(
          status: 200,
          body: jsonEncode({
            'rows': [_term(xnm: '2025', xqm: '12', start: '2025-02-24')],
          }),
        ),
      });
      final outputs = await _run([
        {
          'id': 'calendar',
          'op': 'calendar_terms',
          'candidates': [
            {'url': 'https://example.test/invalid'},
            {'url': 'https://example.test/empty'},
            {'url': 'https://example.test/bad-shape'},
            {'url': 'https://example.test/bad-xnm'},
            {'url': 'https://example.test/ok'},
          ],
          'saveTermsAs': 'terms',
          'saveSourceAs': 'source',
        },
        {'id': 'outTerms', 'op': 'emit', 'input': 'terms', 'saveAs': 'terms'},
        {
          'id': 'outSource',
          'op': 'emit',
          'input': 'source',
          'saveAs': 'source',
        },
      ], transport: transport);
      expect(transport.requests, hasLength(5));
      expect(outputs['source'], 4);
      final terms = outputs['terms'] as List;
      expect(terms.single['name'], '2025-2026学年第二学期');
    });

    test('allowEmpty 默认输出空列表，false 时失败关闭', () async {
      final transport = _ScriptedTransport({
        '/empty': const TransportResponse(status: 200, body: '{"items":[]}'),
      });
      final empty = await _run([
        {
          'id': 'calendar',
          'op': 'calendar_terms',
          'candidates': [
            {'url': 'https://example.test/empty'},
          ],
          'saveTermsAs': 'terms',
          'saveSourceAs': 'source',
        },
        {'id': 'out', 'op': 'emit', 'input': 'terms', 'saveAs': 'terms'},
        {
          'id': 'outSource',
          'op': 'emit',
          'input': 'source',
          'saveAs': 'source',
        },
      ], transport: transport);
      expect(empty['terms'], isEmpty);
      expect(empty['source'], -1);

      await expectLater(
        _run([
          {
            'id': 'calendar',
            'op': 'calendar_terms',
            'candidates': [
              {'url': 'https://example.test/empty'},
            ],
            'allowEmpty': false,
            'saveTermsAs': 'terms',
          },
        ], transport: transport),
        throwsA(
          isA<PluginFailure>().having(
            (failure) => failure.code,
            'code',
            'FLOW_RESPONSE_INVALID',
          ),
        ),
      );
    });

    test('字段映射与名称模板在 flow 中生效', () async {
      final transport = _ScriptedTransport({
        '/calendar': TransportResponse(
          status: 200,
          body: jsonEncode({
            'data': [
              {
                'year': '2026',
                'term': '16',
                'begin': '2026-09-01',
                'finish': '2026-12-22',
              },
            ],
          }),
        ),
      });
      final outputs = await _run([
        {
          'id': 'calendar',
          'op': 'calendar_terms',
          'candidates': [
            {'url': 'https://example.test/calendar'},
          ],
          'listFields': ['data'],
          'xnmFields': ['year'],
          'xqmFields': ['term'],
          'startFields': ['begin'],
          'endFields': ['finish'],
          'nameTemplate': '{xnm}/{nextYear}/{label}/{index}/{xqm}',
          'saveTermsAs': 'terms',
        },
        {'id': 'out', 'op': 'emit', 'input': 'terms', 'saveAs': 'terms'},
      ], transport: transport);
      final terms = outputs['terms'] as List;
      expect(terms.single['name'], '2026/2027/第三/3/16');
      expect(terms.single['semesterId'], '2026-2027-3');
    });

    test('解析期拒绝候选数量、方法体、模板与周数边界', () {
      Map<String, Object?> step(Map<String, Object?> extra) => {
        'id': 'calendar',
        'op': 'calendar_terms',
        'candidates': [
          {'url': 'https://example.test/calendar'},
        ],
        'saveTermsAs': 'terms',
        ...extra,
      };

      expect(
        () => _flow([
          {
            'id': 'calendar',
            'op': 'calendar_terms',
            'candidates': <Object?>[],
            'saveTermsAs': 'terms',
          },
        ]),
        throwsA(
          isA<PluginFailure>().having(
            (failure) => failure.message,
            'message',
            contains('1..8'),
          ),
        ),
      );
      expect(
        () => _flow([
          step({
            'candidates': [
              {
                'url': 'https://example.test/calendar',
                'form': {'xnm': ''},
              },
            ],
          }),
        ]),
        throwsA(
          isA<PluginFailure>().having(
            (failure) => failure.message,
            'message',
            contains('GET 不接受'),
          ),
        ),
      );
      expect(
        () => _flow([
          step({
            'candidates': [
              {'url': 'https://example.test/calendar', 'method': 'POST'},
            ],
          }),
        ]),
        throwsA(
          isA<PluginFailure>().having(
            (failure) => failure.message,
            'message',
            contains('POST 须提供'),
          ),
        ),
      );
      expect(
        () => _flow([
          step({'nameTemplate': '{unknown}'}),
        ]),
        throwsA(
          isA<PluginFailure>().having(
            (failure) => failure.message,
            'message',
            contains('未知占位符'),
          ),
        ),
      );
      expect(
        () => _flow([
          step({'minWeeks': 30, 'maxWeeks': 20}),
        ]),
        throwsA(
          isA<PluginFailure>().having(
            (failure) => failure.message,
            'message',
            contains('maxWeeks'),
          ),
        ),
      );
      expect(
        () => _flow([
          step({'saveTermsAs': ''}),
        ]),
        throwsA(isA<PluginFailure>()),
      );
      expect(
        () => _flow([
          step({'extra': true}),
        ]),
        throwsA(
          isA<PluginFailure>().having(
            (failure) => failure.message,
            'message',
            contains('未知字段'),
          ),
        ),
      );
    });

    test('候选 URL 使用模板变量，GET 不携带请求体', () async {
      final transport = _ScriptedTransport({
        '/calendar': TransportResponse(
          status: 200,
          body: jsonEncode({
            'items': [_term()],
          }),
        ),
      });
      final outputs = await _run(
        [
          {
            'id': 'calendar',
            'op': 'calendar_terms',
            'candidates': [
              {
                'url': 'https://example.test/{{termPath}}',
                'headers': {'X-Term': '{{term}}'},
              },
            ],
            'saveTermsAs': 'terms',
          },
          {'id': 'out', 'op': 'emit', 'input': 'terms', 'saveAs': 'terms'},
        ],
        vars: {'termPath': 'calendar', 'term': '2026'},
        transport: transport,
      );
      expect(transport.requests.single.method, 'GET');
      expect(transport.requests.single.jsonBody, isNull);
      expect(transport.requests.single.formBody, isNull);
      expect(transport.requests.single.headers['X-Term'], '2026');
      expect((outputs['terms'] as List), hasLength(1));
    });
  });
}
