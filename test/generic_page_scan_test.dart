import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/generic_page_scan.dart';
import 'package:gridnova_campus/plugins/runtime/generic_tables.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) {
    throw StateError('unexpected network request: ${request.url}');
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

Future<({Map<String, Object?> outputs, HostBroker broker})> _run(
  List<Map<String, Object?>> steps, {
  Map<String, Object?> vars = const {},
}) async {
  final broker = HostBroker(transport: _NoTransport(), grants: const {});
  final result = await _flow(steps).run(
    broker: broker,
    pluginId: 'org.example.genericscan',
    prompts: (_) async => const {},
    initialVars: vars,
  );
  return (outputs: result.outputs, broker: broker);
}

String _stableId(List<String> parts) {
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(parts.join('\u0001'))) {
    hash ^= byte;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

String _gradeTable({String score = '85'}) =>
    '''
<table id="grades">
  <tr><th colspan="7">2026-2027 学年成绩</th></tr>
  <tr>
    <th>课程名称</th><th>成绩</th><th>学分</th><th>绩点</th>
    <th>课程代码</th><th>课程性质</th><th>考试性质</th>
  </tr>
  <tr>
    <td>高等数学</td><td>$score</td><td>4</td><td>3.5</td>
    <td>MATH101</td><td>必修</td><td>考试</td>
  </tr>
  <tr>
    <td>课程名称</td><td>90</td><td>2</td><td>4.0</td>
    <td>SKIP</td><td>必修</td><td>考试</td>
  </tr>
  <tr>
    <td>大学物理</td><td></td><td>3</td><td>2.5</td>
    <td>PHYS101</td><td>必修</td><td>考试</td>
  </tr>
  <tr>
    <td>体育</td><td>优秀</td><td>1</td><td></td>
    <td></td><td>必修</td><td>考查</td>
  </tr>
</table>
''';

const _timetableTable = '''
<table id="timetable">
  <tr>
    <th>节次</th><th>星期一</th><th>星期二</th><th>星期三</th>
    <th>星期四</th><th>星期五</th><th>星期六</th><th>星期日</th>
  </tr>
  <tr>
    <td>第1-2节</td>
    <td>高等数学<br>张老师<br>1-16周<br>东1-101</td>
    <td></td><td></td><td></td><td></td><td></td><td></td>
  </tr>
</table>
''';

const _examTable = '''
<table id="exams">
  <tr><td>考试安排</td></tr>
  <tr>
    <th>课程名称</th><th>考试时间</th><th>考试地点</th><th>座位号</th>
  </tr>
  <tr>
    <td>高等数学</td><td>2026年1月12日 09:00~11:00</td>
    <td>东1-101</td><td>12</td>
  </tr>
  <tr>
    <td>大学物理</td><td>2026/2/3 14:00-16:00</td>
    <td>西2-202</td><td>7</td>
  </tr>
  <tr>
    <td>课程设计</td><td>2026-03-04 09:00-10:00</td>
    <td>实验楼</td><td>3</td>
  </tr>
  <tr>
    <td>无时间</td><td></td><td></td><td></td>
  </tr>
</table>
''';

const _unknownTable = '''
<table id="unknown">
  <tr><th>项目</th><th>数值</th></tr>
  <tr><td>合计</td><td>10</td></tr>
</table>
''';

void main() {
  group('GenericPageScanner', () {
    test('混合页面按分类聚合课表、成绩与考试，跳过未知表', () {
      final scan = GenericPageScanner.scanPage(
        '$_unknownTable${_gradeTable()}$_timetableTable$_examTable',
        semesterId: '2026-2027-1',
      );

      expect(scan.tableCount, 4);
      expect(scan.detectedKinds, [
        GenericTableKind.grades,
        GenericTableKind.timetable,
        GenericTableKind.exams,
      ]);
      expect(scan.isEmpty, isFalse);

      expect(scan.courses, hasLength(1));
      final course = scan.courses.single;
      final courseId = 'mx-${_stableId(['2026-2027-1', '高等数学', '张老师'])}';
      expect(course['id'], courseId);
      expect(course['semesterId'], '2026-2027-1');
      expect(course['name'], '高等数学');
      expect(course['teacher'], '张老师');

      expect(scan.sessions, hasLength(1));
      final session = scan.sessions.single;
      expect(
        session['id'],
        'mxs-${_stableId([courseId, '1', '1', '2', '1-16'])}',
      );
      expect(session['courseId'], courseId);
      expect(session['weekday'], 1);
      expect(session['startSlot'], 1);
      expect(session['endSlot'], 2);
      expect(session['weeks'], [for (var week = 1; week <= 16; week++) week]);
      expect(session['location'], '东1-101');
      expect(session['teacher'], '张老师');

      expect(scan.grades, hasLength(2));
      final mathGrade = scan.grades[0];
      expect(mathGrade['id'], 'mxg-${_stableId(['2026-2027-1', '高等数学'])}');
      expect(mathGrade['courseName'], '高等数学');
      expect(mathGrade['courseCode'], 'MATH101');
      expect(mathGrade['credit'], 4.0);
      expect(mathGrade['score'], 85.0);
      expect(mathGrade['scoreText'], '85');
      expect(mathGrade['gradePoint'], 3.5);
      expect(mathGrade['courseType'], '必修');
      expect(mathGrade['examType'], '考试');

      final peGrade = scan.grades[1];
      expect(peGrade['id'], 'mxg-${_stableId(['2026-2027-1', '体育'])}');
      expect(peGrade['courseCode'], '');
      expect(peGrade['credit'], 1.0);
      expect(peGrade['score'], isNull);
      expect(peGrade['scoreText'], '优秀');
      expect(peGrade['gradePoint'], isNull);
      expect(peGrade['examType'], '考查');

      expect(scan.exams, hasLength(3));
      final mathExam = scan.exams[0];
      expect(mathExam['id'], 'mxe-${_stableId(['2026-2027-1', '高等数学'])}');
      expect(mathExam['examDate'], '2026-01-12');
      expect(mathExam['startTime'], '09:00');
      expect(mathExam['endTime'], '11:00');
      expect(mathExam['location'], '东1-101');
      expect(mathExam['seatNo'], '12');

      final physicsExam = scan.exams[1];
      expect(physicsExam['examDate'], '2026-02-03');
      expect(physicsExam['startTime'], '14:00');
      expect(physicsExam['endTime'], '16:00');

      final noTime = scan.exams[2];
      expect(noTime['courseName'], '无时间');
      expect(noTime['examDate'], isNull);
      expect(noTime['startTime'], isNull);
      expect(noTime['endTime'], isNull);
    });

    test('只有未知表时结果为空，tableCount 仍统计候选表', () {
      final scan = GenericPageScanner.scanPage(_unknownTable);
      expect(scan.tableCount, 1);
      expect(scan.detectedKinds, isEmpty);
      expect(scan.isEmpty, isTrue);
      expect(scan.toJson(), {
        'tableCount': 1,
        'detectedKinds': <String>[],
        'courseCount': 0,
        'sessionCount': 0,
        'gradeCount': 0,
        'examCount': 0,
        'courses': <Object?>[],
        'sessions': <Object?>[],
        'grades': <Object?>[],
        'exams': <Object?>[],
      });
    });

    test('多页按页面顺序拼接，保持 v5.1.1 absorb 语义', () {
      final scan = GenericPageScanner.scanPages([
        _gradeTable(),
        '${_gradeTable()}$_examTable',
      ], semesterId: '2026-2027-1');

      expect(scan.tableCount, 3);
      expect(scan.detectedKinds, [
        GenericTableKind.grades,
        GenericTableKind.grades,
        GenericTableKind.exams,
      ]);
      expect(scan.grades, hasLength(4));
      expect(scan.exams, hasLength(3));
    });

    test('tableSelector 与 cellBlockSelector 透传拆分同格多课程', () {
      const html = '''
<div id="page">
  <table>
    <tr>
      <th>节次</th><th>星期一</th><th>星期二</th><th>星期三</th>
      <th>星期四</th><th>星期五</th><th>星期六</th><th>星期日</th>
    </tr>
    <tr>
      <td>第3-4节</td>
      <td>
        <div class="block">课程A<br>老师A<br>1周<br>A1-101</div>
        <div class="block">课程B<br>老师B<br>2周<br>B2-202</div>
      </td>
      <td></td><td></td><td></td><td></td><td></td><td></td>
    </tr>
  </table>
  <table><tr><th>项目</th><th>数值</th></tr></table>
</div>
''';
      final scan = GenericPageScanner.scanPage(
        html,
        semesterId: '2026-2027-1',
        tableSelector: '#page table',
        cellBlockSelector: '.block',
      );

      expect(scan.tableCount, 2);
      expect(scan.detectedKinds, [GenericTableKind.timetable]);
      expect(scan.courses.map((item) => item['name']), ['课程A', '课程B']);
      expect(scan.sessions, hasLength(2));
      expect(scan.sessions[0]['weeks'], [1]);
      expect(scan.sessions[1]['weeks'], [2]);
      expect(scan.sessions[0]['location'], 'A1-101');
      expect(scan.sessions[1]['location'], 'B2-202');
    });

    test('非法选择器与候选表超限以稳定错误拒绝', () {
      expect(
        () =>
            GenericPageScanner.scanPage('<table></table>', tableSelector: '['),
        throwsA(
          isA<PluginFailure>().having((e) => e.code, 'code', 'FLOW_INVALID'),
        ),
      );

      final tables = List.filled(65, '<table></table>').join();
      expect(
        () => GenericPageScanner.scanPage(tables),
        throwsA(
          isA<PluginFailure>().having(
            (e) => e.code,
            'code',
            'FLOW_INPUT_INVALID',
          ),
        ),
      );
    });
  });

  group('scan_generic_page flow op', () {
    test('扫描 HTML 变量并将聚合结果写入 saveAs，trace 不含课程名', () async {
      final outputs = await _run(
        [
          {
            'id': 'scan',
            'op': 'scan_generic_page',
            'input': 'pageHtml',
            'semesterId': '{{term}}',
            'saveAs': 'scan',
          },
          {'id': 'out', 'op': 'emit', 'input': 'scan', 'saveAs': 'result'},
        ],
        vars: {
          'term': '2026-2027-1',
          'pageHtml': '${_gradeTable()}$_timetableTable$_examTable',
        },
      );
      final result = outputs.outputs['result'] as Map;
      expect(result['tableCount'], 3);
      expect(result['detectedKinds'], ['grades', 'timetable', 'exams']);
      expect(result['courseCount'], 1);
      expect(result['sessionCount'], 1);
      expect(result['gradeCount'], 2);
      expect(result['examCount'], 3);
      final courses = result['courses'] as List;
      expect((courses.single as Map)['semesterId'], '2026-2027-1');
      expect((courses.single as Map)['name'], '高等数学');
      final grades = result['grades'] as List;
      expect((grades.first as Map)['semesterId'], '2026-2027-1');
      final exams = result['exams'] as List;
      expect((exams.first as Map)['examDate'], '2026-01-12');
      final trace = outputs.broker.trace;
      final entry = trace.firstWhere(
        (item) => item['type'] == 'scan_generic_page',
      );
      expect(entry['tables'], 3);
      expect(entry['courses'], 1);
      expect(entry['grades'], 2);
      expect(entry['exams'], 3);
      expect(jsonEncode(trace), isNot(contains('高等数学')));
    });

    test('接受 fetch_urls 结果数组并跳过 ok:false 项', () async {
      final outputs = await _run(
        [
          {
            'id': 'scan',
            'op': 'scan_generic_page',
            'input': 'pages',
            'semesterId': '2026-2027-1',
            'saveAs': 'scan',
          },
          {'id': 'out', 'op': 'emit', 'input': 'scan', 'saveAs': 'result'},
        ],
        vars: {
          'pages': [
            {'ok': false, 'body': ''},
            {'ok': true, 'body': _gradeTable()},
          ],
        },
      );
      final result = outputs.outputs['result'] as Map;
      expect(result['tableCount'], 1);
      expect(result['gradeCount'], 2);
      expect(result['courses'], isEmpty);
      expect(result['exams'], isEmpty);
    });

    test('解析期校验字段、选择器与 v1 能力门禁', () {
      expect(kFlowOperationsV2.contains('scan_generic_page'), isTrue);
      expect(kFlowOperationsV1.contains('scan_generic_page'), isFalse);
      expect(
        () => _flow([
          {
            'id': 'scan',
            'op': 'scan_generic_page',
            'input': 'page',
            'saveAs': 'scan',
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
      for (final step in [
        {
          'id': 'scan',
          'op': 'scan_generic_page',
          'input': 'page',
          'tableSelector': '',
          'saveAs': 'scan',
        },
        {
          'id': 'scan',
          'op': 'scan_generic_page',
          'input': 'page',
          'semesterId': 1,
          'saveAs': 'scan',
        },
        {
          'id': 'scan',
          'op': 'scan_generic_page',
          'input': 'page',
          'cellBlockSelector': '',
          'saveAs': 'scan',
        },
        {'id': 'scan', 'op': 'scan_generic_page', 'input': 'page'},
      ]) {
        expect(
          () => _flow([step]),
          throwsA(isA<PluginFailure>()),
          reason: '步骤应被拒绝：$step',
        );
      }
      expect(
        () => _flow([
          {
            'id': 'scan',
            'op': 'scan_generic_page',
            'input': 'page',
            'saveAs': 'scan',
          },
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

    test('flow 透传 tableSelector 与 cellBlockSelector 拆分同格多课程', () async {
      const html = '''
<div id="page">
  <table>
    <tr>
      <th>节次</th><th>星期一</th><th>星期二</th><th>星期三</th>
      <th>星期四</th><th>星期五</th><th>星期六</th><th>星期日</th>
    </tr>
    <tr>
      <td>第3-4节</td>
      <td>
        <div class="block">课程A<br>老师A<br>1周<br>A1-101</div>
        <div class="block">课程B<br>老师B<br>2周<br>B2-202</div>
      </td>
      <td></td><td></td><td></td><td></td><td></td><td></td>
    </tr>
  </table>
</div>
''';
      final outputs = await _run(
        [
          {
            'id': 'scan',
            'op': 'scan_generic_page',
            'input': 'pageHtml',
            'tableSelector': '#page table',
            'cellBlockSelector': '.block',
            'saveAs': 'scan',
          },
          {'id': 'out', 'op': 'emit', 'input': 'scan', 'saveAs': 'result'},
        ],
        vars: {'pageHtml': html},
      );
      final result = outputs.outputs['result'] as Map;
      expect(result['courseCount'], 2);
      expect(result['sessionCount'], 2);
      expect((result['courses'] as List).map((item) => (item as Map)['name']), [
        '课程A',
        '课程B',
      ]);
      expect(
        (result['sessions'] as List).map((item) => (item as Map)['weeks']),
        [
          [1],
          [2],
        ],
      );
    });

    test('运行期拒绝缺失变量、非 HTML 输入与非法 cellBlockSelector', () async {
      await expectLater(
        _run([
          {
            'id': 'scan',
            'op': 'scan_generic_page',
            'input': 'page',
            'saveAs': 'scan',
          },
        ]),
        throwsA(
          isA<PluginFailure>().having(
            (failure) => failure.code,
            'code',
            'FLOW_VARIABLE_MISSING',
          ),
        ),
      );
      await expectLater(
        _run(
          [
            {
              'id': 'scan',
              'op': 'scan_generic_page',
              'input': 'page',
              'saveAs': 'scan',
            },
          ],
          vars: {'page': 1},
        ),
        throwsA(
          isA<PluginFailure>().having(
            (failure) => failure.code,
            'code',
            'FLOW_INPUT_INVALID',
          ),
        ),
      );
      await expectLater(
        _run(
          [
            {
              'id': 'scan',
              'op': 'scan_generic_page',
              'input': 'page',
              'cellBlockSelector': '[',
              'saveAs': 'scan',
            },
          ],
          vars: {'page': _timetableTable},
        ),
        throwsA(
          isA<PluginFailure>().having(
            (failure) => failure.code,
            'code',
            'FLOW_INVALID',
          ),
        ),
      );
    });
  });
}
