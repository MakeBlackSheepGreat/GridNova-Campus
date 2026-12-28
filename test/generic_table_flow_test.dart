import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart' show WeekCodec, stableId;
import 'package:gridnova_campus/fetch/parsers.dart' as parsers;
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/generic_tables.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:html/parser.dart' as html_parser;

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) =>
      throw StateError('unexpected network request');
}

ExternalPlugin _plugin(List<Map<String, Object?>> steps) =>
    ExternalPlugin.fromJson(
      manifestSource: jsonEncode({
        'schemaVersion': 1,
        'id': 'org.example.tables',
        'name': '通用表格',
        'version': '0.1.0',
        'hostRange': '>=1.21.0 <2.0.0',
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

Future<({Map<String, Object?> data, HostBroker broker})> _run(
  List<Map<String, Object?>> steps, {
  Map<String, Object?> initialVars = const {},
}) async {
  final plugin = _plugin(steps);
  final broker = HostBroker(
    transport: _NoTransport(),
    grants: {
      plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
    },
  );
  final data = await plugin.runFlow(
    'main',
    broker: broker,
    prompts: (_) async => const {},
    initialVars: initialVars,
  );
  return (data: data, broker: broker);
}

GenericTableClassification _classify(String tableHtml) =>
    classifyGenericTables(['<html><body>$tableHtml</body></html>']).single;

const _timetableHtml = '''
<table id="kb">
  <tr><th>节次</th><th>星期一</th><th>星期二</th></tr>
  <tr>
    <td>1-2节</td>
    <td>高等数学<br>张三<br>1-16周<br>东1-101</td>
    <td>大学英语<br>李四<br>1-16周(单)<br>西2-201</td>
  </tr>
  <tr>
    <td>3-4节</td>
    <td>体育</td>
    <td></td>
  </tr>
</table>
''';

({String kind, int timetable, int grades, int exams}) _legacyClassify(
  String tableHtml,
) {
  final table = parsers.HtmlTable.parseAll(
    html_parser.parse('<html><body>$tableHtml</body></html>'),
  ).first;
  final text = table.rows
      .take(3)
      .expand((row) => row.whereType<String>())
      .join(' ');

  var timetableScore = 0;
  if (text.contains('星期一') || text.contains('周一')) timetableScore += 3;
  if (text.contains('星期日') || text.contains('周七') || text.contains('周日')) {
    timetableScore += 3;
  }
  if (text.contains('节次')) timetableScore += 2;
  if (text.contains('星期')) timetableScore += 1;

  var gradeScore = 0;
  if (text.contains('成绩')) gradeScore += 3;
  if (text.contains('学分')) gradeScore += 2;
  if (text.contains('绩点')) gradeScore += 3;
  if (text.contains('课程名称') || text.contains('课程名')) gradeScore += 1;

  var examScore = 0;
  if (text.contains('考试时间')) examScore += 3;
  if (text.contains('考试地点') || text.contains('考场')) examScore += 3;
  if (text.contains('座位号')) examScore += 2;

  final kind = examScore >= 3 && examScore > gradeScore
      ? 'exams'
      : gradeScore >= 3
      ? 'grades'
      : timetableScore >= 4
      ? 'timetable'
      : 'unknown';
  return (
    kind: kind,
    timetable: timetableScore,
    grades: gradeScore,
    exams: examScore,
  );
}

TimetableCellInfo? _legacyParseCell(String raw) {
  final lines = raw
      .split(RegExp(r'[\n\r]+|(?<=\S)\s{2,}'))
      .map(parsers.normalizeText)
      .where((line) => line.isNotEmpty)
      .toList();
  if (lines.isEmpty) return null;

  final name = lines.first;
  if (name.contains('星期') || name.contains('节次')) return null;

  String? teacher;
  String? location;
  var weeks = <int>{};
  for (final line in lines.skip(1)) {
    if (line.contains('周') && RegExp(r'\d').hasMatch(line) && weeks.isEmpty) {
      weeks = parsers.parseWeeks(line);
      continue;
    }
    if (RegExp(r'楼|室|馆|场|中心').hasMatch(line) ||
        RegExp(r'[A-Za-z]?\d+-\d+').hasMatch(line)) {
      location ??= line;
      continue;
    }
    teacher ??= line;
  }
  if (teacher != null && teacher.contains('周')) teacher = null;
  return TimetableCellInfo(
    name: name,
    teacher: teacher,
    location: location,
    weeks: weeks,
  );
}

ParsedTimetable _legacyParseTimetable(
  String html, {
  required String semesterId,
}) {
  final tables = parsers.HtmlTable.parseAll(html_parser.parse(html));
  if (tables.isEmpty) return ParsedTimetable.empty;
  final table = tables.first;

  var headRow = -1;
  for (var row = 0; row < table.rowCount && row < 5; row++) {
    final joined = table.rows[row].whereType<String>().join(' ');
    if (joined.contains('星期') || joined.contains('周一')) {
      headRow = row;
      break;
    }
  }
  if (headRow < 0) return ParsedTimetable.empty;

  final head = table.rows[headRow];
  final weekdayOfCol = <int, int>{};
  for (var column = 0; column < head.length; column++) {
    final text = (head[column] ?? '').replaceAll(' ', '');
    const weekdays = {
      '一': 1,
      '二': 2,
      '三': 3,
      '四': 4,
      '五': 5,
      '六': 6,
      '日': 7,
      '天': 7,
    };
    for (final entry in weekdays.entries) {
      if (text.contains('星期${entry.key}') || text.contains('周${entry.key}')) {
        weekdayOfCol[column] = entry.value;
        break;
      }
    }
  }
  if (weekdayOfCol.isEmpty) return ParsedTimetable.empty;

  final courses = <String, Map<String, Object?>>{};
  final sessions = <Map<String, Object?>>[];
  for (var rowIndex = headRow + 1; rowIndex < table.rowCount; rowIndex++) {
    final row = table.rows[rowIndex];
    final slotRange = parsers.parseSlots(row.isEmpty ? '' : (row.first ?? ''));
    for (final entry in weekdayOfCol.entries) {
      final column = entry.key;
      if (column >= row.length) continue;
      final text = parsers.normalizeText(row[column] ?? '');
      if (text.isEmpty) continue;
      final cell = _legacyParseCell(text);
      if (cell == null) continue;

      final courseId =
          'mx-${stableId([semesterId, cell.name, cell.teacher ?? ''])}';
      courses.putIfAbsent(
        courseId,
        () => {
          'id': courseId,
          'semesterId': semesterId,
          'name': cell.name,
          'teacher': cell.teacher,
        },
      );
      final startSlot = slotRange?.$1 ?? 1;
      final endSlot = slotRange?.$2 ?? 1;
      final outputWeeks = cell.weeks.isEmpty ? <int>{1} : cell.weeks;
      sessions.add({
        'id':
            'mxs-${stableId([courseId, '${entry.value}', '$startSlot', '$endSlot', WeekCodec.encode(outputWeeks)])}',
        'courseId': courseId,
        'semesterId': semesterId,
        'weekday': entry.value,
        'startSlot': startSlot,
        'endSlot': endSlot,
        'weeks': (outputWeeks.toList()..sort()),
        'location': cell.location,
        'teacher': cell.teacher,
      });
    }
  }
  return ParsedTimetable(courses: courses.values.toList(), sessions: sessions);
}

const _legacyParityHtml = '''
<table>
  <tr><th>节次</th><th>星期一</th><th>星期二</th><th>星期日</th></tr>
  <tr>
    <td>1-2节</td>
    <td>高等数学
张三
1-16周
东1-101</td>
    <td>大学英语
李四
1-16周(单)
西2-201</td>
    <td>体育</td>
  </tr>
  <tr>
    <td>3-4节</td>
    <td>线性代数
赵六
3-8周
东2-202</td>
    <td></td>
    <td></td>
  </tr>
</table>
''';

void main() {
  test('v5.1.1 差分：分类结果与三项分数逐项一致', () {
    final cases = [
      '''
<table><tr><th>节次</th><th>星期一</th><th>星期日</th><th>星期</th></tr></table>''',
      '''
<table><tr><th>课程名称</th><th>成绩</th><th>学分</th><th>绩点</th></tr></table>''',
      '''
<table><tr><th>课程</th><th>成绩</th><th>学分</th><th>考试时间</th>
<th>考试地点</th><th>座位号</th></tr></table>''',
      '''
<table><tr><th>课程</th><th>成绩</th><th>考试时间</th></tr></table>''',
      '''
<table><tr><th>课程</th><th>教师</th></tr></table>''',
      '''
<table><tr><th>周七</th><th>节次</th></tr></table>''',
      '''
<table><tr><th>星期<br>一</th><th>节次</th></tr></table>''',
      '''
<table><tr><td>a</td></tr><tr><td>b</td></tr><tr><td>c</td></tr>
<tr><td>成绩</td><td>学分</td><td>绩点</td></tr></table>''',
    ];

    for (final html in cases) {
      final expected = _legacyClassify(html);
      final actual = _classify(html);
      expect(actual.kind.name, expected.kind, reason: html);
      expect(actual.timetableScore, expected.timetable, reason: html);
      expect(actual.gradeScore, expected.grades, reason: html);
      expect(actual.examScore, expected.exams, reason: html);
    }
  });

  test('v5.1.1 差分：课表字段、默认值与 id 逐项一致', () {
    final expected = _legacyParseTimetable(
      _legacyParityHtml,
      semesterId: 'parity-2026',
    );
    final actual = parseTimetableTable([
      _legacyParityHtml,
    ], semesterId: 'parity-2026');

    expect(jsonEncode(actual.toJson()), jsonEncode(expected.toJson()));
    final sport = actual.sessions.firstWhere(
      (session) => session['teacher'] == null && session['location'] == null,
    );
    expect(sport['weeks'], [1]);
    expect(sport['id'], startsWith('mxs-'));
  });

  test('v5.1.1 已知差异：压缩 <br> 单元格旧版合并文本，新版保留行结构', () {
    const html = '''
<table>
  <tr><th>节次</th><th>星期一</th></tr>
  <tr><td>1-2节</td><td>高等数学<br>张三<br>1-16周<br>东1-101</td></tr>
</table>''';
    final legacy = _legacyParseTimetable(html, semesterId: 'br');
    final current = parseTimetableTable([html], semesterId: 'br');

    expect(legacy.courses.single['name'], isNot('高等数学'));
    expect(legacy.courses.single['teacher'], isNull);
    expect(current.courses.single['name'], '高等数学');
    expect(current.courses.single['teacher'], '张三');
    expect(current.sessions.single['location'], '东1-101');
  });

  test('v5.1.1 差分：表头中的 <br> 按旧版拼接语义识别星期列', () {
    const html = '''
<table>
  <tr><th>节次</th><th>星期<br>一</th></tr>
  <tr><td>1-2节</td><td>体育</td></tr>
</table>''';
    final expected = _legacyParseTimetable(html, semesterId: 'br-head');
    final actual = parseTimetableTable([html], semesterId: 'br-head');

    expect(actual.sessions.single['weekday'], 1);
    expect(jsonEncode(actual.toJson()), jsonEncode(expected.toJson()));
  });

  test('分类打分精确匹配 v5.1.1 阈值与优先级', () {
    final timetable = _classify('''
<table>
  <tr><th>节次</th><th>星期一</th><th>星期二</th><th>星期日</th></tr>
</table>''');
    expect(timetable.kind, GenericTableKind.timetable);
    expect(timetable.timetableScore, 3 + 3 + 2 + 1);
    expect(timetable.gradeScore, 0);
    expect(timetable.examScore, 0);

    final grades = _classify('''
<table>
  <tr><th>课程名称</th><th>成绩</th><th>学分</th><th>绩点</th></tr>
</table>''');
    expect(grades.kind, GenericTableKind.grades);
    expect(grades.gradeScore, 3 + 2 + 3 + 1);

    final exams = _classify('''
<table>
  <tr><th>课程</th><th>成绩</th><th>学分</th><th>考试时间</th>
      <th>考试地点</th><th>座位号</th></tr>
</table>''');
    expect(exams.kind, GenericTableKind.exams);
    expect(exams.examScore, 3 + 3 + 2);
    expect(exams.gradeScore, 3 + 2);
  });

  test('考试与成绩同分时成绩优先，未知表与仅第 4 行关键词不误判', () {
    final tie = _classify('''
<table>
  <tr><th>课程</th><th>成绩</th><th>考试时间</th></tr>
</table>''');
    expect(tie.examScore, 3);
    expect(tie.gradeScore, 3);
    expect(tie.kind, GenericTableKind.grades);

    final unknown = _classify(
      '''
<table><tr><th>课程</th><th>教师</th></tr><tr><td>数学</td><td>张三</td></tr></table>''',
    );
    expect(unknown.kind, GenericTableKind.unknown);

    final lateKeyword = _classify('''
<table>
  <tr><td>a</td></tr><tr><td>b</td></tr><tr><td>c</td></tr>
  <tr><td>成绩</td><td>学分</td><td>绩点</td></tr>
</table>''');
    expect(lateKeyword.kind, GenericTableKind.unknown);
  });

  test('分类 JSON 含 kind、index 与三项分数，可枚举全部表格', () {
    final all = classifyGenericTables([
      '''
<html><body>
<table><tr><th>课程名称</th><th>成绩</th><th>学分</th><th>绩点</th></tr></table>
<table><tr><th>节次</th><th>星期一</th><th>星期二</th><th>星期日</th></tr></table>
<table><tr><th>课程</th><th>教师</th></tr></table>
</body></html>''',
    ]);
    expect(all, hasLength(3));
    expect(
      [for (final item in all) item.kind],
      [
        GenericTableKind.grades,
        GenericTableKind.timetable,
        GenericTableKind.unknown,
      ],
    );
    expect(all[1].toJson(), {
      'index': 1,
      'kind': 'timetable',
      'scores': {'timetable': 9, 'grades': 0, 'exams': 0},
    });
  });

  test('课表解析：星期列映射、单元格拆分、默认节次与周次', () {
    final parsed = parseTimetableTable([
      _timetableHtml,
    ], semesterId: '2026-2027-1');
    expect(parsed.courses, hasLength(3));
    final byName = {
      for (final course in parsed.courses) course['name']: course,
    };
    expect(byName['高等数学']!['teacher'], '张三');
    expect(byName['高等数学']!['id'], startsWith('mx-'));
    expect(byName['大学英语']!['teacher'], '李四');

    expect(parsed.sessions, hasLength(3));
    final math = parsed.sessions.firstWhere(
      (session) => session['courseId'] == byName['高等数学']!['id'],
    );
    expect(math['weekday'], 1);
    expect(math['startSlot'], 1);
    expect(math['endSlot'], 2);
    expect(math['weeks'], [for (var week = 1; week <= 16; week++) week]);
    expect(math['location'], '东1-101');
    expect(math['teacher'], '张三');
    expect(math['id'], startsWith('mxs-'));

    final english = parsed.sessions.firstWhere(
      (session) => session['courseId'] == byName['大学英语']!['id'],
    );
    expect(english['weekday'], 2);
    expect(english['weeks'], [1, 3, 5, 7, 9, 11, 13, 15]);
    expect(english['location'], '西2-201');

    final sport = parsed.sessions.firstWhere(
      (session) => session['courseId'] == byName['体育']!['id'],
    );
    expect(sport['weekday'], 1);
    expect(sport['startSlot'], 3);
    expect(sport['endSlot'], 4);
    expect(sport['weeks'], [1]);
    expect(sport['teacher'], isNull);
    expect(sport['location'], isNull);
  });

  test('课表表头可落在前 5 行，rowspan 覆盖格不重复生成时段', () {
    const html = '''
<table>
  <tr><td colspan="3">2026-2027 学年第一学期课表</td></tr>
  <tr><td>班级：示例班</td><td>人数：40</td><td>制表：教务处</td></tr>
  <tr><th>节次</th><th>星期一</th><th>星期二</th></tr>
  <tr>
    <td rowspan="2">1-2节</td>
    <td rowspan="2">高等数学<br>张三<br>1-18周<br>东1-101</td>
    <td>形势与政策<br>王五<br>3-6周<br>西2-201</td>
  </tr>
  <tr>
    <td>创新创业<br>赵六<br>7-8周<br>西2-202</td>
  </tr>
</table>
''';
    final parsed = parseTimetableTable([html], semesterId: 'demo');
    expect(parsed.courses, hasLength(3));
    expect(parsed.sessions, hasLength(3));
    final mathSessions = parsed.sessions.where(
      (session) => session['teacher'] == '张三',
    );
    expect(mathSessions, hasLength(1));
    final policy = parsed.sessions.firstWhere(
      (session) => session['teacher'] == '王五',
    );
    expect(policy['weeks'], [3, 4, 5, 6]);
    final innovation = parsed.sessions.firstWhere(
      (session) => session['teacher'] == '赵六',
    );
    expect(innovation['startSlot'], 1);
    expect(innovation['endSlot'], 1);
  });

  test('识别周天别名，无星期表头的表与非课表单元格安全跳过', () {
    const html = '''
<table>
  <tr><th>节次</th><th>星期一</th><th>周天</th></tr>
  <tr><td>5-6节</td><td>星期一 休息</td><td>实验课<br>孙七<br>2-4周<br>东3-301</td></tr>
</table>
''';
    final parsed = parseTimetableTable([html], semesterId: 'demo');
    expect(parsed.courses, hasLength(1));
    expect(parsed.sessions.single['weekday'], 7);
    expect(parsed.sessions.single['location'], '东3-301');

    expect(
      () => parseTimetableTable([
        '<table><tr><th>课程</th><th>教师</th></tr>'
            '<tr><td>数学</td><td>张三</td></tr></table>',
      ]),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'PARSER_TABLE_INVALID',
        ),
      ),
    );
    final empty = parseTimetableTable([
      '<table><tr><th>课程</th></tr></table>',
    ], allowEmpty: true);
    expect(empty.courses, isEmpty);
  });

  test('同一输入多次解析得到相同课程与时段 id', () {
    final first = parseTimetableTable([_timetableHtml], semesterId: 's1');
    final second = parseTimetableTable([_timetableHtml], semesterId: 's1');
    expect(
      [for (final session in first.sessions) session['id']],
      [for (final session in second.sessions) session['id']],
    );
    final other = parseTimetableTable([_timetableHtml], semesterId: 's2');
    expect([
      for (final session in other.sessions) session['id'],
    ], isNot([for (final session in first.sessions) session['id']]));
  });

  test('flow 层 table_classify 支持单表与 all，结果进入变量并可 emit', () async {
    final single = await _run(
      [
        {
          'id': 'kind',
          'op': 'table_classify',
          'input': 'html',
          'tableSelector': '#kb',
          'saveAs': 'kind',
        },
        {'id': 'emit', 'op': 'emit', 'input': 'kind', 'saveAs': 'kind'},
      ],
      initialVars: {'html': _timetableHtml},
    );
    expect(single.data['kind'], {
      'index': 0,
      'kind': 'timetable',
      'scores': {'timetable': 6, 'grades': 0, 'exams': 0},
    });

    final all = await _run(
      [
        {
          'id': 'kinds',
          'op': 'table_classify',
          'input': 'html',
          'all': true,
          'saveAs': 'kinds',
        },
        {'id': 'emit', 'op': 'emit', 'input': 'kinds', 'saveAs': 'kinds'},
      ],
      initialVars: {'html': _timetableHtml},
    );
    final kinds = all.data['kinds']! as Map<String, Object?>;
    expect(kinds['count'], 1);
    expect(
      (kinds['tables']! as List).single,
      containsPair('kind', 'timetable'),
    );
  });

  test('flow 层 parse_timetable_table 支持 semesterId 模板与 trace 不泄露课程名', () async {
    final result = await _run(
      [
        {'id': 'seed', 'op': 'set', 'value': '2026-2027-1', 'saveAs': 'term'},
        {
          'id': 'table',
          'op': 'parse_timetable_table',
          'input': 'html',
          'tableSelector': 'table',
          'semesterId': '{{term}}',
          'saveAs': 'timetable',
        },
        {
          'id': 'emit',
          'op': 'emit',
          'input': 'timetable',
          'saveAs': 'timetable',
        },
      ],
      initialVars: {'html': _timetableHtml},
    );
    final table = result.data['timetable']! as Map<String, Object?>;
    expect(table['courseCount'], 3);
    expect(table['sessionCount'], 3);
    final courses = (table['courses']! as List).cast<Map<String, Object?>>();
    expect(courses.first['semesterId'], '2026-2027-1');
    final sessions = (table['sessions']! as List).cast<Map<String, Object?>>();
    expect(sessions.first['semesterId'], '2026-2027-1');
    expect(result.broker.trace.toString(), isNot(contains('高等数学')));
    expect(result.broker.trace.toString(), contains('parse_timetable_table'));
  });

  test('flow 层缺表、越界与非法字段按既有错误码失败', () async {
    await expectLater(
      _run(
        [
          {
            'id': 'kind',
            'op': 'table_classify',
            'input': 'html',
            'tableSelector': '#missing',
            'saveAs': 'kind',
          },
        ],
        initialVars: {'html': _timetableHtml},
      ),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'PARSER_TABLE_NOT_FOUND',
        ),
      ),
    );

    final empty = await _run(
      [
        {
          'id': 'kind',
          'op': 'table_classify',
          'input': 'html',
          'tableSelector': '#missing',
          'allowEmpty': true,
          'saveAs': 'kind',
        },
        {'id': 'emit', 'op': 'emit', 'input': 'kind', 'saveAs': 'kind'},
      ],
      initialVars: {'html': _timetableHtml},
    );
    expect(empty.data['kind'], containsPair('kind', 'unknown'));

    await expectLater(
      _run(
        [
          {
            'id': 'table',
            'op': 'parse_timetable_table',
            'input': 'html',
            'tableIndex': 3,
            'saveAs': 'timetable',
          },
        ],
        initialVars: {'html': _timetableHtml},
      ),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'PARSER_TABLE_NOT_FOUND',
        ),
      ),
    );

    expect(
      () => _plugin([
        {
          'id': 'table',
          'op': 'parse_timetable_table',
          'input': 'html',
          'unknownKey': true,
          'saveAs': 'timetable',
        },
      ]),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'FLOW_INVALID',
        ),
      ),
    );
  });

  test('纯函数对空输入与非法选择器的边界', () {
    expect(
      () => classifyGenericTables(['<html></html>'], tableSelector: 'table['),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'FLOW_INVALID',
        ),
      ),
    );
    final table = html_parser.parse('<table><tr><td>纯文本</td></tr></table>');
    final grid = buildGenericTableGrid(table.querySelector('table')!);
    expect(grid, [
      ['纯文本'],
    ]);
  });

  test('parse_timetable_tables 扫描整页：混合成绩/考试/课表只解析课表', () {
    final html =
        '''
<html><body>
<table id="grades"><tr><th>课程名称</th><th>成绩</th><th>学分</th><th>绩点</th></tr>
<tr><td>高等数学</td><td>92</td><td>4</td><td>4.2</td></tr></table>
<table id="exams"><tr><th>课程</th><th>考试时间</th><th>考试地点</th><th>座位号</th></tr>
<tr><td>大学英语</td><td>2026-01-05</td><td>西2-201</td><td>12</td></tr></table>
$_timetableHtml
</body></html>
''';
    final scanned = parseTimetableTables([html], semesterId: 'scan-1');
    expect(scanned.tableCount, 3);
    expect(scanned.sources, hasLength(1));
    expect(scanned.sources.single.index, 2);
    expect(scanned.sources.single.courseCount, 3);
    expect(scanned.sources.single.sessionCount, 3);
    expect(scanned.courses, hasLength(3));
    expect(scanned.sessions, hasLength(3));

    final single = parseTimetableTable([_timetableHtml], semesterId: 'scan-1');
    expect(jsonEncode(scanned.courses), jsonEncode(single.courses));
    expect(jsonEncode(scanned.sessions), jsonEncode(single.sessions));

    final emitted = scanned.toJson();
    expect(emitted['tableCount'], 3);
    expect(emitted['timetableCount'], 1);
    expect(emitted['courseCount'], 3);
    expect(emitted['sessionCount'], 3);
    expect(emitted['sources'], [
      {'index': 2, 'courseCount': 3, 'sessionCount': 3},
    ]);
  });

  test('parse_timetable_tables 无表与无课表：allowEmpty 两态', () {
    expect(
      () => parseTimetableTables(['<html><body><p>没有表格</p></body></html>']),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'PARSER_TABLE_NOT_FOUND',
        ),
      ),
    );
    final noTable = parseTimetableTables([
      '<html><body><p>没有表格</p></body></html>',
    ], allowEmpty: true);
    expect(noTable.tableCount, 0);
    expect(noTable.sources, isEmpty);
    expect(noTable.courses, isEmpty);
    expect(noTable.sessions, isEmpty);

    const gradesOnly =
        '<table><tr><th>课程名称</th><th>成绩</th><th>学分</th><th>绩点</th></tr>'
        '<tr><td>高等数学</td><td>92</td><td>4</td><td>4.2</td></tr></table>';
    expect(
      () => parseTimetableTables([gradesOnly]),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'PARSER_TABLE_INVALID',
        ),
      ),
    );
    final skipped = parseTimetableTables([gradesOnly], allowEmpty: true);
    expect(skipped.tableCount, 1);
    expect(skipped.sources, isEmpty);
    expect(skipped.toJson(), {
      'tableCount': 1,
      'timetableCount': 0,
      'courseCount': 0,
      'sessionCount': 0,
      'sources': <Object?>[],
      'courses': <Object?>[],
      'sessions': <Object?>[],
    });
  });

  test('parse_timetable_tables 重复星期列与跨行跨列：覆盖格不重复出时段', () {
    const html = '''
<table>
  <tr><th>节次</th><th>星期一</th><th>星期一</th></tr>
  <tr>
    <td rowspan="2">1-2节</td>
    <td rowspan="2">高等数学<br>张三<br>1-16周<br>东1-101</td>
    <td>线性代数<br>赵六<br>3-8周<br>东2-202</td>
  </tr>
  <tr><td>概率论<br>钱七<br>1-8周<br>东3-303</td></tr>
</table>
''';
    final scanned = parseTimetableTables([html], semesterId: 'span');
    expect(scanned.courses, hasLength(3));
    expect(scanned.sessions, hasLength(3));
    expect(
      [for (final session in scanned.sessions) session['weekday']],
      [1, 1, 1],
    );
    expect(
      scanned.sessions.where((session) => session['teacher'] == '张三'),
      hasLength(1),
    );
    expect(
      [for (final session in scanned.sessions) session['startSlot']],
      [1, 1, 1],
    );
    expect(
      [for (final session in scanned.sessions) session['endSlot']],
      [2, 2, 1],
    );
  });

  test('parse_timetable_tables 表数量与行数超限照既有上限报错', () {
    final many = StringBuffer('<html><body>');
    for (var index = 0; index < 65; index += 1) {
      many.write(
        '<table><tr><th>节次</th><th>星期一</th></tr>'
        '<tr><td>1-2节</td><td>课程$index</td></tr></table>',
      );
    }
    many.write('</body></html>');
    expect(
      () => parseTimetableTables([many.toString()], allowEmpty: true),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'FLOW_INPUT_INVALID',
        ),
      ),
    );

    final tall = StringBuffer('<table><tr><th>节次</th><th>星期一</th></tr>');
    for (var index = 0; index < 5001; index += 1) {
      tall.write('<tr><td>1-2节</td><td>课程</td></tr>');
    }
    tall.write('</table>');
    expect(
      () => parseTimetableTables([tall.toString()], allowEmpty: true),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'PARSER_TABLE_INVALID',
        ),
      ),
    );
  });

  test('parse_timetable_tables 缺省值与 malformed HTML 不崩', () {
    const malformed =
        '<html><body><table><tr><th>节次<th>星期一'
        '<tr><td>1-2节<td>课程A';
    final scanned = parseTimetableTables([malformed]);
    expect(scanned.courses, hasLength(1));
    expect(scanned.courses.single['name'], '课程A');
    expect(scanned.courses.single['semesterId'], '');
    expect(scanned.sessions, hasLength(1));
    expect(scanned.sessions.single['weekday'], 1);
    expect(scanned.sessions.single['startSlot'], 1);
    expect(scanned.sessions.single['endSlot'], 2);
    expect(scanned.sessions.single['weeks'], [1]);
    expect(scanned.sessions.single['location'], isNull);
    expect(scanned.sessions.single['teacher'], isNull);
    expect(scanned.sources.single.index, 0);
  });

  test('parse_timetable_tables headerRows 收窄星期表头扫描范围', () {
    const html = '''
<table>
  <tr><td>2026-2027 学年第一学期课表</td><td>示例学院</td></tr>
  <tr><td>班级：示例班</td><td>人数：40</td></tr>
  <tr><th>节次</th><th>星期一</th></tr>
  <tr><td>1-2节</td><td>高等数学<br>张三<br>1-16周<br>东1-101</td></tr>
</table>
''';
    final wide = parseTimetableTables([html], semesterId: 'head');
    expect(wide.courses.single['name'], '高等数学');

    final narrow = parseTimetableTables(
      [html],
      headerRows: 2,
      allowEmpty: true,
    );
    expect(narrow.sources, isEmpty);
    expect(narrow.courses, isEmpty);

    expect(
      () => parseTimetableTables([html], headerRows: 2),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'PARSER_TABLE_INVALID',
        ),
      ),
    );
  });

  test('parse_timetable_tables 多文档合并与跨表去重', () {
    const second = '''
<table>
  <tr><th>节次</th><th>星期一</th></tr>
  <tr><td>1-2节</td><td>高等数学<br>张三<br>1-16周<br>东1-101</td></tr>
  <tr><td>1-2节</td><td>概率论<br>钱七<br>1-8周<br>东3-303</td></tr>
</table>
''';
    final scanned = parseTimetableTables([
      _timetableHtml,
      second,
    ], semesterId: 'multi');
    expect(scanned.tableCount, 2);
    expect([for (final source in scanned.sources) source.index], [0, 1]);
    expect([for (final source in scanned.sources) source.sessionCount], [3, 2]);
    expect(scanned.courses, hasLength(4));
    expect(scanned.sessions, hasLength(4));
    expect([
      for (final course in scanned.courses) course['name'],
    ], containsAll(<String>['高等数学', '大学英语', '体育', '概率论']));
    expect([
      for (final course in scanned.courses)
        if (course['name'] == '高等数学') course,
    ], hasLength(1));
  });

  test('parse_timetable_tables 表头落在第 4/5 行时与 parse_timetable_table 一致', () {
    const headerRow4 = '''
<table>
  <tr><td colspan="2">2026-2027 学年第一学期课表</td></tr>
  <tr><td>班级：示例班</td><td>人数：40</td></tr>
  <tr><td>制表：教务处</td><td>打印：2026-09-01</td></tr>
  <tr><th>节次</th><th>星期一</th></tr>
  <tr><td>1-2节</td><td>高等数学<br>张三<br>1-16周<br>东1-101</td></tr>
</table>
''';
    const headerRow5 = '''
<table>
  <tr><td colspan="2">2026-2027 学年第一学期课表</td></tr>
  <tr><td>班级：示例班</td><td>人数：40</td></tr>
  <tr><td>制表：教务处</td><td>打印：2026-09-01</td></tr>
  <tr><td>备注：第 4 行为说明行</td><td>校对：教务处</td></tr>
  <tr><th>节次</th><th>星期一</th></tr>
  <tr><td>1-2节</td><td>高等数学<br>张三<br>1-16周<br>东1-101</td></tr>
</table>
''';

    expect(
      classifyGenericTables([headerRow4]).single.kind,
      GenericTableKind.unknown,
    );
    expect(
      classifyGenericTables([headerRow5]).single.kind,
      GenericTableKind.unknown,
    );

    for (final html in [headerRow4, headerRow5]) {
      final scanned = parseTimetableTables([html], semesterId: 'head-scan');
      final single = parseTimetableTable([html], semesterId: 'head-scan');
      expect(scanned.tableCount, 1, reason: html);
      expect(scanned.sources.single.index, 0, reason: html);
      expect(scanned.courses, hasLength(1), reason: html);
      expect(scanned.courses.single['name'], '高等数学', reason: html);
      expect(
        jsonEncode(scanned.courses),
        jsonEncode(single.courses),
        reason: html,
      );
      expect(
        jsonEncode(scanned.sessions),
        jsonEncode(single.sessions),
        reason: html,
      );
    }

    expect(
      parseTimetableTables(
        [headerRow4],
        semesterId: 'head-4',
        headerRows: 4,
      ).courses,
      hasLength(1),
    );
    expect(
      parseTimetableTables(
        [headerRow4],
        headerRows: 3,
        allowEmpty: true,
      ).sources,
      isEmpty,
    );
    expect(
      () => parseTimetableTables([headerRow4], headerRows: 3),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'PARSER_TABLE_INVALID',
        ),
      ),
    );
    expect(
      () => parseTimetableTables([headerRow5], headerRows: 4),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'PARSER_TABLE_INVALID',
        ),
      ),
    );
  });

  test('parse_timetable_tables 默认周次与显式 1 周按同一键去重', () {
    const bare =
        '<table><tr><th>节次</th><th>星期一</th></tr>'
        '<tr><td>1-2节</td><td>体育</td></tr></table>';
    const withWeek =
        '<table><tr><th>节次</th><th>星期一</th></tr>'
        '<tr><td>1-2节</td><td>体育<br>1周</td></tr></table>';

    final bareOnly = parseTimetableTable([bare], semesterId: 'dedupe');
    final weekOnly = parseTimetableTable([withWeek], semesterId: 'dedupe');
    expect(bareOnly.sessions.single['weeks'], [1]);
    expect(weekOnly.sessions.single['weeks'], [1]);
    expect(bareOnly.sessions.single['id'], weekOnly.sessions.single['id']);

    final scanned = parseTimetableTables([
      bare,
      withWeek,
    ], semesterId: 'dedupe');
    expect(scanned.tableCount, 2);
    expect(scanned.courses, hasLength(1));
    expect(scanned.sessions, hasLength(1));
    expect(scanned.sessions.single['weeks'], [1]);
    expect([for (final source in scanned.sources) source.sessionCount], [1, 1]);
  });

  test('flow 层 parse_timetable_tables：semesterId 模板与 trace 不泄露课程名', () async {
    final html =
        '''
<html><body>
<table><tr><th>课程名称</th><th>成绩</th><th>学分</th><th>绩点</th></tr>
<tr><td>高等数学</td><td>92</td><td>4</td><td>4.2</td></tr></table>
$_timetableHtml
</body></html>
''';
    final result = await _run(
      [
        {'id': 'seed', 'op': 'set', 'value': '2026-2027-1', 'saveAs': 'term'},
        {
          'id': 'scan',
          'op': 'parse_timetable_tables',
          'input': 'html',
          'tableSelector': 'table',
          'semesterId': '{{term}}',
          'saveAs': 'timetable',
        },
        {
          'id': 'emit',
          'op': 'emit',
          'input': 'timetable',
          'saveAs': 'timetable',
        },
      ],
      initialVars: {'html': html},
    );
    final timetable = result.data['timetable']! as Map<String, Object?>;
    expect(timetable['tableCount'], 2);
    expect(timetable['timetableCount'], 1);
    expect(timetable['courseCount'], 3);
    expect(timetable['sessionCount'], 3);
    expect(timetable['sources'], [
      {'index': 1, 'courseCount': 3, 'sessionCount': 3},
    ]);
    final courses = (timetable['courses']! as List)
        .cast<Map<String, Object?>>();
    expect(courses.first['semesterId'], '2026-2027-1');
    final sessions = (timetable['sessions']! as List)
        .cast<Map<String, Object?>>();
    expect(sessions.first['semesterId'], '2026-2027-1');
    expect(result.broker.trace.toString(), contains('parse_timetable_tables'));
    expect(result.broker.trace.toString(), isNot(contains('高等数学')));
  });

  test('flow 层 parse_timetable_tables 参数校验与空输入', () async {
    expect(
      () => _plugin([
        {
          'id': 'scan',
          'op': 'parse_timetable_tables',
          'input': 'html',
          'unknownKey': true,
          'saveAs': 'timetable',
        },
      ]),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'FLOW_INVALID',
        ),
      ),
    );
    for (final raw in <Object>[0, 6, '5', 2.5]) {
      expect(
        () => _plugin([
          {
            'id': 'scan',
            'op': 'parse_timetable_tables',
            'input': 'html',
            'headerRows': raw,
            'saveAs': 'timetable',
          },
        ]),
        throwsA(
          isA<PluginFailure>().having(
            (failure) => failure.code,
            'code',
            'FLOW_INVALID',
          ),
        ),
        reason: '$raw',
      );
    }
    expect(
      _plugin([
        {
          'id': 'scan',
          'op': 'parse_timetable_tables',
          'input': 'html',
          'headerRows': 1,
          'tableSelector': '#kb',
          'allowEmpty': true,
          'saveAs': 'timetable',
        },
      ]).manifest.version,
      '0.1.0',
    );

    await expectLater(
      _run([
        {
          'id': 'scan',
          'op': 'parse_timetable_tables',
          'input': 'html',
          'saveAs': 'timetable',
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

    final empty = await _run(
      [
        {
          'id': 'scan',
          'op': 'parse_timetable_tables',
          'input': 'html',
          'allowEmpty': true,
          'saveAs': 'timetable',
        },
        {
          'id': 'emit',
          'op': 'emit',
          'input': 'timetable',
          'saveAs': 'timetable',
        },
      ],
      initialVars: {'html': null},
    );
    expect(empty.data['timetable'], {
      'tableCount': 0,
      'timetableCount': 0,
      'courseCount': 0,
      'sessionCount': 0,
      'sources': <Object?>[],
      'courses': <Object?>[],
      'sessions': <Object?>[],
    });
  });

  test('cellBlockSelector 拆分同一格的 .kbcontent 多课程', () {
    const html = '''
<table>
  <tr><th>节次</th><th>星期一</th></tr>
  <tr>
    <td>1-2节</td>
    <td>
      <div class="kbcontent">课程A<br>教师A<br>1-16周<br>东1-101</div>
      <div class="kbcontent">课程B<br>教师B<br>3-4周<br>西2-201</div>
    </td>
  </tr>
</table>
''';
    final parsed = parseTimetableTable(
      [html],
      semesterId: 'blocks',
      cellBlockSelector: '.kbcontent',
    );
    expect(parsed.courses, hasLength(2));
    expect(parsed.sessions, hasLength(2));
    expect(
      [for (final course in parsed.courses) course['name']],
      ['课程A', '课程B'],
    );
    expect(
      [for (final session in parsed.sessions) session['teacher']],
      ['教师A', '教师B'],
    );
    expect(
      [for (final session in parsed.sessions) session['startSlot']],
      [1, 1],
    );
    expect([for (final session in parsed.sessions) session['endSlot']], [2, 2]);
    expect(parsed.sessions[0]['weeks'], [
      for (var week = 1; week <= 16; week++) week,
    ]);
    expect(parsed.sessions[1]['weeks'], [3, 4]);

    final scanned = parseTimetableTables(
      [html],
      semesterId: 'blocks',
      cellBlockSelector: '.kbcontent',
    );
    expect(scanned.sources.single.sessionCount, 2);
    expect(scanned.sessions, hasLength(2));
  });

  test('flow 层 parse_timetable_table 透传 cellBlockSelector', () async {
    const html = '''
<table>
  <tr><th>节次</th><th>星期一</th></tr>
  <tr>
    <td>1-2节</td>
    <td>
      <div class="kbcontent">课程A<br>教师A<br>1-16周</div>
      <div class="kbcontent">课程B<br>教师B<br>3-4周</div>
    </td>
  </tr>
</table>
''';
    final result = await _run(
      [
        {
          'id': 'table',
          'op': 'parse_timetable_table',
          'input': 'html',
          'cellBlockSelector': '.kbcontent',
          'saveAs': 'timetable',
        },
        {
          'id': 'emit',
          'op': 'emit',
          'input': 'timetable',
          'saveAs': 'timetable',
        },
      ],
      initialVars: {'html': html},
    );
    final timetable = result.data['timetable']! as Map<String, Object?>;
    expect(timetable['courseCount'], 2);
    expect(timetable['sessionCount'], 2);
    expect(result.broker.trace.toString(), isNot(contains('课程A')));
    expect(result.broker.trace.toString(), contains('parse_timetable_table'));
  });

  test('parse_timetable_rows 归一化列表课表行', () {
    final parsed = parseTimetableRows([
      {
        'name': '课程A',
        'teacher': '教师A',
        'location': '东1-101',
        'slots': '1-2节',
        'weekday': '星期一',
        'weeks': '1-16周',
      },
      {
        'courseName': '课程B',
        'teacher': '教师B',
        'location': '西2-201',
        'slots': '3-4节',
        'weekday': '3',
        'weeks': [3, 4],
      },
      {'name': '课程C', 'slots': '5-6节', 'weekday': '周日'},
    ], semesterId: 'list');
    expect(parsed.courses, hasLength(3));
    expect(parsed.sessions, hasLength(3));
    expect(parsed.sessions[0]['weekday'], 1);
    expect(parsed.sessions[0]['weeks'], [
      for (var week = 1; week <= 16; week++) week,
    ]);
    expect(parsed.sessions[1]['weekday'], 3);
    expect(parsed.sessions[1]['weeks'], [3, 4]);
    expect(parsed.sessions[2]['weekday'], 7);
    expect(parsed.sessions[2]['weeks'], [1]);
    expect(parsed.courses.first['semesterId'], 'list');
  });

  test('flow 层 parse_timetable_rows 输出课程/时段且 trace 不泄露课程名', () async {
    final result = await _run(
      [
        {
          'id': 'rows',
          'op': 'parse_timetable_rows',
          'input': 'rows',
          'semesterId': '2026-2027-1',
          'saveAs': 'timetable',
        },
        {
          'id': 'emit',
          'op': 'emit',
          'input': 'timetable',
          'saveAs': 'timetable',
        },
      ],
      initialVars: {
        'rows': [
          {
            'name': '课程A',
            'teacher': '教师A',
            'slots': '1-2节',
            'weekday': '周一',
            'weeks': '1-16周',
          },
        ],
      },
    );
    final timetable = result.data['timetable']! as Map<String, Object?>;
    expect(timetable['courseCount'], 1);
    expect(timetable['sessionCount'], 1);
    expect(result.broker.trace.toString(), isNot(contains('课程A')));
    expect(result.broker.trace.toString(), contains('parse_timetable_rows'));
  });

  test('#kblist 列表回退可由 parse_tables 接 parse_timetable_rows', () async {
    const html = '''
<table id="kblist">
  <tr>
    <th>课程名称</th><th>教师</th><th>地点</th>
    <th>节次</th><th>周次</th><th>星期</th>
  </tr>
  <tr>
    <td>课程A</td><td>教师A</td><td>东1-101</td>
    <td>1-2节</td><td>1-16周</td><td>星期一</td>
  </tr>
  <tr>
    <td>课程B</td><td>教师B</td><td>西2-201</td>
    <td>3-4节</td><td>2-16周(双)</td><td>周三</td>
  </tr>
</table>
''';
    final result = await _run(
      [
        {
          'id': 'rows',
          'op': 'parse_tables',
          'input': 'html',
          'tableSelector': '#kblist',
          'columns': {
            'name': ['课程名称', '课程'],
            'teacher': '教师',
            'location': '地点',
            'slots': '节次',
            'weeks': '周次',
            'weekday': '星期',
          },
          'saveAs': 'rows',
        },
        {
          'id': 'timetable',
          'op': 'parse_timetable_rows',
          'input': 'rows',
          'semesterId': 'list',
          'saveAs': 'timetable',
        },
        {
          'id': 'emit',
          'op': 'emit',
          'input': 'timetable',
          'saveAs': 'timetable',
        },
      ],
      initialVars: {'html': html},
    );
    final timetable = result.data['timetable']! as Map<String, Object?>;
    expect(timetable['courseCount'], 2);
    expect(timetable['sessionCount'], 2);
    final sessions = (timetable['sessions']! as List)
        .cast<Map<String, Object?>>();
    expect(sessions[0]['weekday'], 1);
    expect(sessions[0]['startSlot'], 1);
    expect(sessions[0]['endSlot'], 2);
    expect(sessions[1]['weekday'], 3);
    expect(sessions[1]['weeks'], [2, 4, 6, 8, 10, 12, 14, 16]);
  });

  test('新参数与行输入的非法形态按既有错误码拒绝', () async {
    await expectLater(
      _run([
        {
          'id': 'table',
          'op': 'parse_timetable_table',
          'input': 'html',
          'cellBlockSelector': '',
          'saveAs': 'timetable',
        },
      ]),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'FLOW_INVALID',
        ),
      ),
    );
    await expectLater(
      _run(
        [
          {
            'id': 'rows',
            'op': 'parse_timetable_rows',
            'input': 'rows',
            'saveAs': 'timetable',
          },
        ],
        initialVars: {'rows': 'not-a-list'},
      ),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'FLOW_INPUT_INVALID',
        ),
      ),
    );
  });
}
