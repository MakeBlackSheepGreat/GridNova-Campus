import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart' show parseDouble, stableId;
import 'package:gridnova_campus/fetch/parsers.dart' as parsers;
import 'package:gridnova_campus/plugins/runtime/generic_tables.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

/// v5.1.1 `GenericTableParser.parseGrades` 的逐行复刻，作为对拍基准。
///
/// 源码：`git show v5.1.1:lib/fetch/generic_parser.dart`（约 `:126-179`）。
List<Map<String, Object?>> _v511Grades(dom.Element table, String semesterId) {
  final rows = parsers.HtmlTable.fromElement(table)!.rows;
  final out = <Map<String, Object?>>[];
  var headIdx = -1;
  for (var r = 0; r < rows.length && r < 8; r++) {
    final joined = rows[r].whereType<String>().join(' ');
    if (['课程', '成绩'].every(joined.contains)) {
      headIdx = r;
      break;
    }
  }
  if (headIdx < 0) return out;

  final head = rows[headIdx].map((e) => e ?? '').toList();
  int col(List<String> keys) {
    for (final k in keys) {
      final i = head.indexWhere((h) => h.contains(k));
      if (i >= 0) return i;
    }
    return -1;
  }

  final cName = col(['课程名称', '课程名', '课程']);
  final cCredit = col(['学分']);
  final cScore = col(['成绩', '分数']);
  final cPoint = col(['绩点']);
  if (cName < 0 || cScore < 0) return out;

  for (var r = headIdx + 1; r < rows.length; r++) {
    final row = rows[r];
    String? cell(int i) => (i >= 0 && i < row.length) ? row[i] : null;
    final name = parsers.normalizeText(cell(cName) ?? '');
    if (name.isEmpty || name.contains('课程名')) continue;
    final scoreText = parsers.normalizeText(cell(cScore) ?? '');
    if (scoreText.isEmpty) continue;
    out.add({
      'id': 'mxg-${stableId([semesterId, name])}',
      'semesterId': semesterId,
      'courseName': name,
      'credit': parseDouble(cell(cCredit)),
      'score': parseDouble(scoreText),
      'scoreText': scoreText,
      'gradePoint': parseDouble(cell(cPoint)),
    });
  }
  return out;
}

/// v5.1.1 `GenericTableParser.parseExams` 的逐行复刻，作为对拍基准。
///
/// 源码：`git show v5.1.1:lib/fetch/generic_parser.dart`（约 `:180-215`）。
List<Map<String, Object?>> _v511Exams(dom.Element table, String semesterId) {
  final rows = parsers.HtmlTable.fromElement(table)!.rows;
  final out = <Map<String, Object?>>[];
  var headIdx = -1;
  for (var r = 0; r < rows.length && r < 8; r++) {
    final joined = rows[r].whereType<String>().join(' ');
    if (joined.contains('课程')) {
      headIdx = r;
      break;
    }
  }
  if (headIdx < 0) return out;

  final head = rows[headIdx].map((e) => e ?? '').toList();
  int col(List<String> keys) {
    for (final k in keys) {
      final i = head.indexWhere((h) => h.contains(k));
      if (i >= 0) return i;
    }
    return -1;
  }

  final cName = col(['课程名称', '课程']);
  final cTime = col(['考试时间', '时间']);
  final cLoc = col(['考试地点', '考场', '地点']);
  final cSeat = col(['座位']);
  if (cName < 0) return out;

  for (var r = headIdx + 1; r < rows.length; r++) {
    final row = rows[r];
    String? cell(int i) => (i >= 0 && i < row.length) ? row[i] : null;
    final name = parsers.normalizeText(cell(cName) ?? '');
    if (name.isEmpty || name.contains('课程')) continue;
    final timeText = parsers.normalizeText(cell(cTime) ?? '');
    final parsed = _v511SplitExamTime(timeText);
    out.add({
      'id': 'mxe-${stableId([semesterId, name])}',
      'semesterId': semesterId,
      'courseName': name,
      'examDate': parsed.$1,
      'startTime': parsed.$2,
      'endTime': parsed.$3,
      'location': cell(cLoc),
      'seatNo': cell(cSeat),
    });
  }
  return out;
}

(DateTime?, String?, String?) _v511SplitExamTime(String text) {
  if (text.isEmpty) return (null, null, null);
  final t = text.replaceAll('年', '-').replaceAll('月', '-').replaceAll('日', ' ');
  final m = RegExp(r'(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})').firstMatch(t);
  DateTime? date;
  if (m != null) {
    date = DateTime(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
    );
  }
  final tm = RegExp(
    r'(\d{1,2}:\d{2})\s*[-~至到]\s*(\d{1,2}:\d{2})',
  ).firstMatch(t);
  return (date, tm?.group(1), tm?.group(2));
}

String? _isoDate(Object? value) {
  if (value is! DateTime) return null;
  return '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';
}

dom.Element _tableOf(String html) =>
    html_parser.parse(html).querySelector('table')!;

/// 表头 7 列，数据行宽度 1..7 混杂，覆盖「尾部单元格缺失」的全部形态。
const String _sparseGradeTable = '''
<table id="grades">
  <tr><th colspan="7">2026-2027 学年第一学期成绩</th></tr>
  <tr>
    <th>课程名称</th><th>成绩</th><th>学分</th><th>绩点</th>
    <th>课程代码</th><th>课程性质</th><th>考试性质</th>
  </tr>
  <tr>
    <td>高等数学</td><td>92</td><td>5</td><td>4.2</td>
    <td>MATH101</td><td>必修</td><td>考试</td>
  </tr>
  <tr><td>大学物理</td><td>85</td><td>3.5</td></tr>
  <tr><td>体育</td></tr>
  <tr><td></td><td>77</td></tr>
  <tr><td>线性代数</td><td>优秀</td><td>3</td><td>4.0</td><td>MATH102</td></tr>
</table>
''';

const String _sparseExamTable = '''
<table id="exams">
  <tr>
    <th>课程名称</th><th>考试时间</th><th>考试地点</th><th>座位号</th>
  </tr>
  <tr>
    <td>高等数学</td><td>2026年1月8日 09:00-11:00</td><td>东1-201</td><td>15</td>
  </tr>
  <tr><td>大学物理</td><td>2026年1月10日 14:00-16:00</td></tr>
  <tr><td>线性代数</td></tr>
  <tr><td>大学英语</td><td></td><td>东2-305</td></tr>
</table>
''';

void main() {
  group('短行取值语义', () {
    test('越界与覆盖位取 null，不补空串也不报错', () {
      const row = <String?>['高等数学', null, '92'];
      expect(genericTableColumnValue(row, 0), '高等数学');
      expect(genericTableColumnValue(row, 1), isNull);
      expect(genericTableColumnValue(row, 3), isNull);
      expect(genericTableColumnValue(row, -1), isNull);
      expect(genericTableColumnValue(const <String?>[], 0), isNull);
    });
  });

  group('parseGradesFromTable 稀疏行', () {
    test('短行不抛错，缺列按 null 输出，空名/空成绩行跳过', () {
      final grades = parseGradesFromTable(
        _tableOf(_sparseGradeTable),
        semesterId: '2026-2027-1',
      );

      expect(grades.map((grade) => grade['courseName']), [
        '高等数学',
        '大学物理',
        '线性代数',
      ]);

      final full = grades[0];
      expect(full['courseCode'], 'MATH101');
      expect(full['credit'], 5.0);
      expect(full['gradePoint'], 4.2);
      expect(full['courseType'], '必修');
      expect(full['examType'], '考试');

      final short = grades[1];
      expect(short['courseCode'], isNull);
      expect(short['courseType'], isNull);
      expect(short['examType'], isNull);
      expect(short['credit'], 3.5);
      expect(short['score'], 85.0);
      expect(short['scoreText'], '85');

      final textScore = grades[2];
      expect(textScore['scoreText'], '优秀');
      expect(textScore['score'], isNull);
      expect(textScore['courseCode'], 'MATH102');
      expect(textScore['courseType'], isNull);
      expect(textScore['examType'], isNull);
    });

    test('与 v5.1.1 逐行结果一致', () {
      final table = _tableOf(_sparseGradeTable);
      final baseline = _v511Grades(table, '2026-2027-1');
      final current = parseGradesFromTable(table, semesterId: '2026-2027-1');
      expect(current.length, baseline.length);
      for (var i = 0; i < baseline.length; i++) {
        for (final key in baseline[i].keys) {
          expect(current[i][key], baseline[i][key], reason: '$key@$i');
        }
      }
    });

    test('rowspan 覆盖位不压缩列下标，后续行仍按原列取值', () {
      const html = '''
<table>
  <tr><th>课程名称</th><th>成绩</th><th>学分</th><th>绩点</th><th>课程代码</th></tr>
  <tr>
    <td>高等数学</td><td>92</td><td>5</td><td>4.2</td>
    <td rowspan="2">MATH101</td>
  </tr>
  <tr><td>大学物理</td><td>85</td><td>3.5</td><td>3.4</td></tr>
</table>
''';
      final grades = parseGradesFromTable(_tableOf(html), semesterId: 's1');
      expect(grades.length, 2);
      expect(grades[0]['courseCode'], 'MATH101');
      expect(grades[1]['courseCode'], isNull);
      expect(grades[1]['gradePoint'], 3.4);
    });
  });

  group('parseExamsFromTable 稀疏行', () {
    test('时间/地点/座位缺失时记录仍输出，时间字段为 null', () {
      final exams = parseExamsFromTable(
        _tableOf(_sparseExamTable),
        semesterId: '2026-2027-1',
      );

      expect(exams.map((exam) => exam['courseName']), [
        '高等数学',
        '大学物理',
        '线性代数',
        '大学英语',
      ]);
      expect(exams[0]['id'], 'mxe-${stableId(['2026-2027-1', '高等数学'])}');
      expect(exams[0]['examDate'], '2026-01-08');
      expect(exams[0]['startTime'], '09:00');
      expect(exams[0]['endTime'], '11:00');
      expect(exams[0]['location'], '东1-201');
      expect(exams[0]['seatNo'], '15');

      expect(exams[1]['examDate'], '2026-01-10');
      expect(exams[1]['location'], isNull);
      expect(exams[1]['seatNo'], isNull);

      final short = exams[2];
      expect(short['examDate'], isNull);
      expect(short['startTime'], isNull);
      expect(short['endTime'], isNull);
      expect(short['location'], isNull);
      expect(short['seatNo'], isNull);

      expect(exams[3]['examDate'], isNull);
      expect(exams[3]['location'], '东2-305');
    });

    test('与 v5.1.1 逐行结果一致', () {
      final table = _tableOf(_sparseExamTable);
      final baseline = _v511Exams(table, '2026-2027-1');
      final current = parseExamsFromTable(table, semesterId: '2026-2027-1');
      expect(current.length, baseline.length);
      for (var i = 0; i < baseline.length; i++) {
        expect(current[i]['id'], baseline[i]['id'], reason: 'id@$i');
        expect(
          current[i]['examDate'],
          _isoDate(baseline[i]['examDate']),
          reason: 'examDate@$i',
        );
        for (final key in const [
          'startTime',
          'endTime',
          'location',
          'seatNo',
        ]) {
          expect(current[i][key], baseline[i][key], reason: '$key@$i');
        }
      }
    });
  });

  group('列数超过表头', () {
    test('成绩表数据行更宽时按统一错误失败', () {
      const html = '''
<table>
  <tr><th>课程名称</th><th>成绩</th></tr>
  <tr><td>高等数学</td><td>92</td><td>多余的列</td></tr>
</table>
''';
      expect(
        () => parseGradesFromTable(_tableOf(html), semesterId: 's1'),
        throwsA(
          isA<PluginFailure>()
              .having((e) => e.code, 'code', 'PARSER_TABLE_INVALID')
              .having(
                (e) => e.message,
                'message',
                kGenericTableRowWiderThanHeader,
              ),
        ),
      );
    });

    test('考试表数据行更宽时按同一错误失败', () {
      const html = '''
<table>
  <tr><th>课程名称</th><th>考试时间</th></tr>
  <tr><td>大学物理</td><td>2026年1月10日 14:00-16:00</td><td>多余的列</td></tr>
</table>
''';
      expect(
        () => parseExamsFromTable(_tableOf(html), semesterId: 's1'),
        throwsA(
          isA<PluginFailure>()
              .having((e) => e.code, 'code', 'PARSER_TABLE_INVALID')
              .having(
                (e) => e.message,
                'message',
                kGenericTableRowWiderThanHeader,
              ),
        ),
      );
    });

    test('等宽数据行不受影响', () {
      const html = '''
<table>
  <tr><th>课程名称</th><th>成绩</th><th>学分</th></tr>
  <tr><td>高等数学</td><td>92</td><td>5</td></tr>
</table>
''';
      final grades = parseGradesFromTable(_tableOf(html), semesterId: 's1');
      expect(grades.single['credit'], 5.0);
    });
  });

  group('文档级入口', () {
    test('选择器无命中按 allowEmpty 返回空或报未找到表格', () {
      expect(
        () => parseGradesTable([_sparseGradeTable], tableSelector: '#missing'),
        throwsA(
          isA<PluginFailure>().having(
            (e) => e.code,
            'code',
            'PARSER_TABLE_NOT_FOUND',
          ),
        ),
      );
      expect(
        parseGradesTable(
          [_sparseGradeTable],
          tableSelector: '#missing',
          allowEmpty: true,
        ),
        isEmpty,
      );
      expect(
        parseExamsTable(
          [_sparseExamTable],
          tableSelector: '#missing',
          allowEmpty: true,
        ),
        isEmpty,
      );
    });

    test('表头不匹配时返回空列表，不抛错', () {
      const html =
          '<table><tr><th>课程名称</th></tr>'
          '<tr><td>高等数学</td></tr></table>';
      expect(parseGradesTable([html], semesterId: 's1'), isEmpty);
    });

    test('多文档按 tableIndex 取值', () {
      const noise = '<table><tr><td>说明</td></tr></table>';
      final grades = parseGradesTable(
        [noise, _sparseGradeTable],
        tableIndex: 1,
        semesterId: '2026-2027-1',
      );
      expect(grades.length, 3);
      expect(grades.first['courseName'], '高等数学');
    });
  });
}
