/// 通用页面表格扫描：分类并聚合课表、成绩与考试。
///
/// 对齐 v5.1.1 `GenericTableParser.scanPage`：按表头关键词分类，跳过未知表格，
/// 只把识别出的课表、成绩、考试记录汇总到同一结果。纯函数、无 IO，不包含
/// 学校名称、域名或固定接口路径。
library;

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

import '../../data/models.dart' show parseDouble, stableId;
import '../../fetch/parsers.dart' show normalizeText;
import 'generic_tables.dart';
import '../contracts/plugin_manifest.dart';

class GenericPageScan {
  const GenericPageScan({
    required this.tableCount,
    required this.detectedKinds,
    required this.courses,
    required this.sessions,
    required this.grades,
    required this.exams,
  });

  static const empty = GenericPageScan(
    tableCount: 0,
    detectedKinds: [],
    courses: [],
    sessions: [],
    grades: [],
    exams: [],
  );

  final int tableCount;
  final List<GenericTableKind> detectedKinds;
  final List<Map<String, Object?>> courses;
  final List<Map<String, Object?>> sessions;
  final List<Map<String, Object?>> grades;
  final List<Map<String, Object?>> exams;

  bool get isEmpty => courses.isEmpty && grades.isEmpty && exams.isEmpty;

  Map<String, Object?> toJson() => {
    'tableCount': tableCount,
    'detectedKinds': [for (final kind in detectedKinds) kind.name],
    'courseCount': courses.length,
    'sessionCount': sessions.length,
    'gradeCount': grades.length,
    'examCount': exams.length,
    'courses': courses,
    'sessions': sessions,
    'grades': grades,
    'exams': exams,
  };
}

class GenericPageScanner {
  const GenericPageScanner._();

  static GenericPageScan scanPage(
    String html, {
    String semesterId = '',
    String tableSelector = 'table',
    String? cellBlockSelector,
  }) {
    if (html.length > kGenericTableMaxHtmlBytes) {
      throw const PluginFailure('FLOW_INPUT_INVALID', 'HTML 超过大小上限');
    }
    return scanDocument(
      html_parser.parse(html),
      semesterId: semesterId,
      tableSelector: tableSelector,
      cellBlockSelector: cellBlockSelector,
    );
  }

  static GenericPageScan scanPages(
    List<String> htmlPages, {
    String semesterId = '',
    String tableSelector = 'table',
    String? cellBlockSelector,
  }) {
    var totalLength = 0;
    for (final html in htmlPages) {
      totalLength += html.length;
    }
    if (totalLength > kGenericTableMaxHtmlBytes) {
      throw const PluginFailure('FLOW_INPUT_INVALID', 'HTML 超过大小上限');
    }

    final courses = <Map<String, Object?>>[];
    final sessions = <Map<String, Object?>>[];
    final grades = <Map<String, Object?>>[];
    final exams = <Map<String, Object?>>[];
    final kinds = <GenericTableKind>[];
    var tableCount = 0;
    for (final html in htmlPages) {
      final scan = scanPage(
        html,
        semesterId: semesterId,
        tableSelector: tableSelector,
        cellBlockSelector: cellBlockSelector,
      );
      tableCount += scan.tableCount;
      if (tableCount > kGenericTableMaxTables) {
        throw const PluginFailure('FLOW_INPUT_INVALID', '匹配表数量超过上限');
      }
      kinds.addAll(scan.detectedKinds);
      courses.addAll(scan.courses);
      sessions.addAll(scan.sessions);
      grades.addAll(scan.grades);
      exams.addAll(scan.exams);
    }
    return GenericPageScan(
      tableCount: tableCount,
      detectedKinds: kinds,
      courses: courses,
      sessions: sessions,
      grades: grades,
      exams: exams,
    );
  }

  static GenericPageScan scanDocument(
    dom.Document document, {
    String semesterId = '',
    String tableSelector = 'table',
    String? cellBlockSelector,
  }) {
    List<dom.Element> tables;
    try {
      tables = document.querySelectorAll(tableSelector);
    } catch (_) {
      throw const PluginFailure('FLOW_INVALID', 'tableSelector 无效');
    }
    if (tables.length > kGenericTableMaxTables) {
      throw const PluginFailure('FLOW_INPUT_INVALID', '匹配表数量超过上限');
    }

    final courses = <Map<String, Object?>>[];
    final sessions = <Map<String, Object?>>[];
    final grades = <Map<String, Object?>>[];
    final exams = <Map<String, Object?>>[];
    final kinds = <GenericTableKind>[];

    for (var index = 0; index < tables.length; index++) {
      final table = tables[index];
      final classification = classifyGenericTable(table, index: index);
      if (classification.kind == GenericTableKind.unknown) continue;
      kinds.add(classification.kind);
      switch (classification.kind) {
        case GenericTableKind.timetable:
          final parsed = parseTimetableFromTable(
            table,
            semesterId: semesterId,
            allowEmpty: true,
            cellBlockSelector: cellBlockSelector,
          );
          courses.addAll(parsed.courses);
          sessions.addAll(parsed.sessions);
          break;
        case GenericTableKind.grades:
          grades.addAll(_parseGrades(table, semesterId));
          break;
        case GenericTableKind.exams:
          exams.addAll(_parseExams(table, semesterId));
          break;
        case GenericTableKind.unknown:
          break;
      }
    }

    return GenericPageScan(
      tableCount: tables.length,
      detectedKinds: kinds,
      courses: courses,
      sessions: sessions,
      grades: grades,
      exams: exams,
    );
  }
}

List<List<String?>> _textGrid(dom.Element table) {
  final cells = buildGenericTableElementGrid(table);
  return [
    for (final row in cells)
      [for (final cell in row) cell == null ? null : normalizeText(cell.text)],
  ];
}

int _headerRowIndexOf(List<List<String?>> grid, List<String> keys) {
  for (var row = 0; row < grid.length && row < 8; row++) {
    final joined = grid[row].whereType<String>().join(' ');
    if (keys.every(joined.contains)) return row;
  }
  return -1;
}

int _columnOf(List<String> header, List<String> keys) {
  for (final key in keys) {
    final index = header.indexWhere((cell) => cell.contains(key));
    if (index >= 0) return index;
  }
  return -1;
}

String? _cellAt(List<String?> row, int index) {
  if (index < 0 || index >= row.length) return null;
  return row[index];
}

List<Map<String, Object?>> _parseGrades(dom.Element table, String semesterId) {
  final grid = _textGrid(table);
  final headIndex = _headerRowIndexOf(grid, const ['课程', '成绩']);
  if (headIndex < 0) return const [];

  final header = [for (final cell in grid[headIndex]) cell ?? ''];
  final nameColumn = _columnOf(header, const ['课程名称', '课程名', '课程']);
  final codeColumn = _columnOf(header, const ['课程代码', '课程号', '课程编号']);
  final creditColumn = _columnOf(header, const ['学分']);
  final scoreColumn = _columnOf(header, const ['成绩', '分数']);
  final pointColumn = _columnOf(header, const ['绩点']);
  final typeColumn = _columnOf(header, const ['课程性质', '性质', '类别']);
  final examColumn = _columnOf(header, const ['考试性质', '考核方式', '考核']);
  if (nameColumn < 0 || scoreColumn < 0) return const [];

  final out = <Map<String, Object?>>[];
  for (var rowIndex = headIndex + 1; rowIndex < grid.length; rowIndex++) {
    final row = grid[rowIndex];
    if (row.length > kGenericTableMaxCols) {
      throw const PluginFailure('PARSER_TABLE_INVALID', '表格列数超过上限');
    }
    final name = normalizeText(_cellAt(row, nameColumn) ?? '');
    if (name.isEmpty || name.contains('课程名')) continue;
    final scoreText = normalizeText(_cellAt(row, scoreColumn) ?? '');
    if (scoreText.isEmpty) continue;
    out.add({
      'id': 'mxg-${stableId([semesterId, name])}',
      'semesterId': semesterId,
      'courseName': name,
      'courseCode': _cellAt(row, codeColumn),
      'credit': parseDouble(_cellAt(row, creditColumn)),
      'score': parseDouble(scoreText),
      'scoreText': scoreText,
      'gradePoint': parseDouble(_cellAt(row, pointColumn)),
      'courseType': _cellAt(row, typeColumn),
      'nature': null,
      'examType': _cellAt(row, examColumn),
      'remark': null,
    });
  }
  return out;
}

List<Map<String, Object?>> _parseExams(dom.Element table, String semesterId) {
  final grid = _textGrid(table);
  final headIndex = _headerRowIndexOf(grid, const ['课程']);
  if (headIndex < 0) return const [];

  final header = [for (final cell in grid[headIndex]) cell ?? ''];
  final nameColumn = _columnOf(header, const ['课程名称', '课程']);
  final timeColumn = _columnOf(header, const ['考试时间', '时间']);
  final locationColumn = _columnOf(header, const ['考试地点', '考场', '地点']);
  final seatColumn = _columnOf(header, const ['座位']);
  if (nameColumn < 0) return const [];

  final out = <Map<String, Object?>>[];
  for (var rowIndex = headIndex + 1; rowIndex < grid.length; rowIndex++) {
    final row = grid[rowIndex];
    if (row.length > kGenericTableMaxCols) {
      throw const PluginFailure('PARSER_TABLE_INVALID', '表格列数超过上限');
    }
    final name = normalizeText(_cellAt(row, nameColumn) ?? '');
    if (name.isEmpty || name.contains('课程')) continue;
    final timeText = normalizeText(_cellAt(row, timeColumn) ?? '');
    final parsed = _splitExamTime(timeText);
    out.add({
      'id': 'mxe-${stableId([semesterId, name])}',
      'semesterId': semesterId,
      'courseName': name,
      'examDate': _isoDate(parsed.$1),
      'startTime': parsed.$2,
      'endTime': parsed.$3,
      'location': _cellAt(row, locationColumn),
      'seatNo': _cellAt(row, seatColumn),
      'examType': null,
      'examBatch': null,
      'remark': null,
    });
  }
  return out;
}

(DateTime?, String?, String?) _splitExamTime(String text) {
  if (text.isEmpty) return (null, null, null);
  final normalized = text
      .replaceAll('年', '-')
      .replaceAll('月', '-')
      .replaceAll('日', ' ');
  final dateMatch = RegExp(
    r'(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})',
  ).firstMatch(normalized);
  DateTime? date;
  if (dateMatch != null) {
    date = DateTime(
      int.parse(dateMatch.group(1)!),
      int.parse(dateMatch.group(2)!),
      int.parse(dateMatch.group(3)!),
    );
  }
  final timeMatch = RegExp(
    r'(\d{1,2}:\d{2})\s*[-~至到]\s*(\d{1,2}:\d{2})',
  ).firstMatch(normalized);
  return (date, timeMatch?.group(1), timeMatch?.group(2));
}

String? _isoDate(DateTime? value) {
  if (value == null) return null;
  return '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';
}
