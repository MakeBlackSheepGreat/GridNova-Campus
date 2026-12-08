import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/fetch/generic_parser.dart';
import 'package:gridnova_campus/fetch/parsers.dart';

/// 一段仿真的正方 jwglxt 课表 HTML（结构取自实际页面特征：`#kbtable` 网格 +
/// 带 `title` 属性的 `<font>` 标注教师/周次/地点）。
const _kbTableHtml = '''
<table id="kbtable" class="Nsb_r_list">
  <thead>
    <tr><th>节次</th><th>星期一</th><th>星期二</th><th>星期三</th><th>星期四</th><th>星期五</th><th>星期六</th><th>星期日</th></tr>
  </thead>
  <tbody>
    <tr>
      <th>1-2节</th>
      <td>
        <div class="kbcontent1">
          高等数学A<br>
          <font title="教师">张三</font><br>
          <font title="周次(节次)">1-16周</font><br>
          <font title="上课地点">东1-101</font>
        </div>
      </td>
      <td></td>
      <td>
        <div class="kbcontent1">
          大学物理<br>
          <font title="教师">李四</font><br>
          <font title="周次(节次)">2-16双周</font><br>
          <font title="上课地点">西2-305</font>
        </div>
      </td>
      <td></td><td></td><td></td><td></td>
    </tr>
    <tr>
      <th>3-4节</th>
      <td></td>
      <td>
        <div class="kbcontent1">
          程序设计基础<br>
          <font title="教师">王五</font><br>
          <font title="周次(节次)">3-18周</font><br>
          <font title="上课地点">实验楼A302</font>
        </div>
      </td>
      <td></td><td></td><td></td><td></td><td></td>
    </tr>
  </tbody>
</table>
''';

/// 一份成绩表格。
const _gradeHtml = '''
<table id="tabGrid">
  <thead>
    <tr><th>序号</th><th>课程名称</th><th>课程代码</th><th>学分</th><th>课程性质</th><th>成绩</th><th>绩点</th></tr>
  </thead>
  <tbody>
    <tr><td>1</td><td>高等数学A</td><td>MATH1001</td><td>4.0</td><td>必修</td><td>92</td><td>4.2</td></tr>
    <tr><td>2</td><td>大学物理</td><td>PHYS1002</td><td>3.0</td><td>必修</td><td>58</td><td>0</td></tr>
    <tr><td>3</td><td>通识选修</td><td>GEN1003</td><td>2.0</td><td>选修</td><td>优秀</td><td>4.5</td></tr>
  </tbody>
</table>
''';

/// 一份考试安排表。
const _examHtml = '''
<table>
  <thead>
    <tr><th>课程名称</th><th>考试时间</th><th>考试地点</th><th>座位号</th></tr>
  </thead>
  <tbody>
    <tr><td>高等数学A</td><td>2027-01-12 08:00-09:40</td><td>东1-101</td><td>12</td></tr>
    <tr><td>大学物理</td><td>2027-01-15 14:00-15:40</td><td>西2-305</td><td>8</td></tr>
  </tbody>
</table>
''';

void main() {
  group('HtmlTable 网格重建', () {
    test('能解析带表头的表格', () {
      final doc = html_parser.parse(_kbTableHtml);
      final table = HtmlTable.parseAll(doc).first;
      expect(table.id, 'kbtable');
      expect(table.rowCount, 3); // 表头 + 2 行
      expect(table.at(0, 0), '节次');
      expect(table.at(0, 1), '星期一');
    });

    test('rowspan 覆盖的单元格填 null 而不是错位', () {
      const html = '''
      <table>
        <tr><td rowspan="2">A</td><td>B</td></tr>
        <tr><td>C</td></tr>
      </table>''';
      final table = HtmlTable.parseAll(html_parser.parse(html)).first;
      expect(table.at(0, 0), 'A');
      expect(table.at(0, 1), 'B');
      // 第二行第一列被上一行 rowspan 占据。
      expect(table.at(1, 0), isNull);
      expect(table.at(1, 1), 'C');
    });

    test('colspan 占位保持列对齐', () {
      const html = '''
      <table>
        <tr><td colspan="2">合并</td><td>X</td></tr>
        <tr><td>1</td><td>2</td><td>3</td></tr>
      </table>''';
      final table = HtmlTable.parseAll(html_parser.parse(html)).first;
      expect(table.at(0, 0), '合并');
      expect(table.at(0, 2), 'X');
      expect(table.at(1, 2), '3');
    });
  });

  group('课程格子解析 parseCourseCell', () {
    test('读取带 title 标注的教师、周次、地点', () {
      final doc = html_parser.parse(_kbTableHtml);
      final cell = doc.querySelector('.kbcontent1')!;
      final parsed = parseCourseCell(cell);

      expect(parsed, isNotNull);
      expect(parsed!.courseName, '高等数学A');
      expect(parsed.teacher, '张三');
      expect(parsed.location, '东1-101');
      expect(parsed.weeks, {for (var i = 1; i <= 16; i++) i});
    });

    test('识别双周课', () {
      final doc = html_parser.parse(_kbTableHtml);
      final cells = doc.querySelectorAll('.kbcontent1');
      final physics = parseCourseCell(cells[1]);

      expect(physics!.courseName, '大学物理');
      expect(physics.weeks, {2, 4, 6, 8, 10, 12, 14, 16});
    });

    test('无标注时靠启发式区分教师与地点', () {
      const html = '<div class="kbcontent1">线性代数<br>赵六<br>1-8周<br>东3-201</div>';
      final doc = html_parser.parseFragment(html);
      final parsed = parseCourseCell(doc.children.first);

      expect(parsed!.courseName, '线性代数');
      expect(parsed.location, contains('东3-201'));
    });

    test('空白占位格返回 null', () {
      final doc = html_parser.parseFragment('<div class="kbcontent1"> </div>');
      expect(parseCourseCell(doc.children.first), isNull);
    });
  });

  group('GenericTableParser 表格分类', () {
    test('课表网格被识别为 timetable', () {
      final table = HtmlTable.parseAll(html_parser.parse(_kbTableHtml)).first;
      expect(GenericTableParser.classify(table), TableKind.timetable);
    });

    test('成绩表被识别为 grades', () {
      final table = HtmlTable.parseAll(html_parser.parse(_gradeHtml)).first;
      expect(GenericTableParser.classify(table), TableKind.grades);
    });

    test('考试表被识别为 exams', () {
      final table = HtmlTable.parseAll(html_parser.parse(_examHtml)).first;
      expect(GenericTableParser.classify(table), TableKind.exams);
    });

    test('无关表格返回 unknown', () {
      const html = '<table><tr><td>欢迎使用</td><td>2026</td></tr></table>';
      final table = HtmlTable.parseAll(html_parser.parse(html)).first;
      expect(GenericTableParser.classify(table), TableKind.unknown);
    });
  });

  group('成绩解析', () {
    late List<GradeRecord> grades;

    setUp(() {
      final table = HtmlTable.parseAll(html_parser.parse(_gradeHtml)).first;
      grades = GenericTableParser.parseGrades(
        table,
        '2026-2027-1',
        Provenance(sourceId: 'test', fetchedAt: DateTime(2026, 12, 3)),
      );
    });

    test('解析出全部记录', () {
      expect(grades.length, 3);
    });

    test('正常成绩的分数、学分、绩点', () {
      final math = grades.firstWhere((g) => g.courseName == '高等数学A');
      expect(math.score, 92);
      expect(math.credit, 4.0);
      expect(math.gradePoint, 4.2);
      expect(math.courseType, '必修');
      expect(math.courseCode, 'MATH1001');
      expect(math.passed, isTrue);
    });

    test('低于 60 分判为未通过', () {
      final phys = grades.firstWhere((g) => g.courseName == '大学物理');
      expect(phys.score, 58);
      expect(phys.passed, isFalse);
    });

    test('等级制成绩按文本判定通过', () {
      final gen = grades.firstWhere((g) => g.courseName == '通识选修');
      expect(gen.score, isNull);
      expect(gen.scoreText, '优秀');
      expect(gen.passed, isTrue);
    });
  });

  group('考试解析', () {
    test('拆出日期与起止时间', () {
      final table = HtmlTable.parseAll(html_parser.parse(_examHtml)).first;
      final exams = GenericTableParser.parseExams(
        table,
        '2026-2027-1',
        Provenance(sourceId: 'test', fetchedAt: DateTime(2026, 12, 3)),
      );

      expect(exams.length, 2);
      final math = exams.first;
      expect(math.courseName, '高等数学A');
      expect(math.examDate, DateTime(2027, 1, 12));
      expect(math.startTime, '08:00');
      expect(math.endTime, '09:40');
      expect(math.location, '东1-101');
      expect(math.seatNo, '12');
    });

    test('startsAt 组合日期与时间', () {
      final table = HtmlTable.parseAll(html_parser.parse(_examHtml)).first;
      final exams = GenericTableParser.parseExams(
        table,
        '2026-2027-1',
        Provenance(sourceId: 'test', fetchedAt: DateTime(2026, 12, 3)),
      );
      expect(exams.first.startsAt, DateTime(2027, 1, 12, 8, 0));
    });
  });

  group('课表整页扫描', () {
    test('从网格表格抽出课程与时段', () {
      final scan = GenericTableParser.scanPage(
        html_parser.parse(_kbTableHtml),
        '2026-2027-1',
        Provenance(sourceId: 'test', fetchedAt: DateTime(2026, 12, 3)),
      );

      expect(scan.detectedKinds, contains(TableKind.timetable));
      expect(scan.courses.isNotEmpty, isTrue);
      expect(scan.sessions.isNotEmpty, isTrue);

      final math = scan.courses.firstWhere((c) => c.name == '高等数学A');
      final mathSession = scan.sessions.firstWhere(
        (s) => s.courseId == math.id,
      );
      expect(mathSession.weekday, 1);
      expect(mathSession.startSlot, 1);
      expect(mathSession.endSlot, 2);
      expect(mathSession.location, '东1-101');
    });
  });

  group('HTML 文本归一化', () {
    test('折叠空白与全角空格', () {
      expect(normalizeText('  高等  \u3000 数学  '), '高等 数学');
      expect(normalizeText('a\u00a0b'), 'a b');
    });

    test('htmlToLines 按 br 断行', () {
      expect(htmlToLines('第一行<br>第二行<br>第三行'), ['第一行', '第二行', '第三行']);
    });
  });

  group('图片类型嗅探', () {
    test('识别 JPEG 与 PNG', () {
      expect(
        sniffImageType(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0])),
        'image/jpeg',
      );
      expect(
        sniffImageType(Uint8List.fromList([0x89, 0x50, 0x4E, 0x47])),
        'image/png',
      );
      expect(sniffImageType(Uint8List.fromList([0x00, 0x01])), isNull);
    });
  });
}
