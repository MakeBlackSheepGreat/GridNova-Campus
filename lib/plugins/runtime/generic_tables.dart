/// 通用表格分类与课表网格解析（S-31/S-32）。
///
/// 纯函数、无 IO，不包含任何学校名称、域名、认证或校历常量。插件只声明
/// 选择器与表格下标，宿主按 v5.1.1 的关键词打分规则判定表格用途，再按
/// 星期表头把网格还原成课程与上课时段。
library;

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

import '../../data/models.dart' show WeekCodec, stableId;
import '../../fetch/parsers.dart' show normalizeText, parseSlots, parseWeeks;
import 'plugin_manifest.dart';

const int kGenericTableMaxHtmlBytes = 8 * 1024 * 1024;
const int kGenericTableMaxTables = 64;
const int kGenericTableMaxRows = 5000;
const int kGenericTableMaxCols = 64;
const int kGenericTableMaxSpan = 64;
const int kGenericTableMaxCourses = 2000;
const int kGenericTableMaxSessions = 5000;
const int kGenericTableClassifyRows = 3;
const int kGenericTableHeadScanRows = 5;

/// 表格用途；与 v5.1.1 `TableKind` 同名同义。
enum GenericTableKind { timetable, grades, exams, unknown }

String _kindName(GenericTableKind kind) => kind.name;

/// 一次分类的打分明细，便于插件排查「为什么不是课表」。
class GenericTableClassification {
  const GenericTableClassification({
    required this.index,
    required this.kind,
    required this.timetableScore,
    required this.gradeScore,
    required this.examScore,
  });

  final int index;
  final GenericTableKind kind;
  final int timetableScore;
  final int gradeScore;
  final int examScore;

  Map<String, Object?> toJson() => {
    'index': index,
    'kind': _kindName(kind),
    'scores': {
      'timetable': timetableScore,
      'grades': gradeScore,
      'exams': examScore,
    },
  };
}

/// 课表单元格里推断出的字段。
class TimetableCellInfo {
  const TimetableCellInfo({
    required this.name,
    this.teacher,
    this.location,
    this.weeks = const {},
  });

  final String name;
  final String? teacher;
  final String? location;
  final Set<int> weeks;
}

/// 一次课表解析的结果；字段名与插件写入的 normalized JSON 对齐。
class ParsedTimetable {
  const ParsedTimetable({required this.courses, required this.sessions});

  static const empty = ParsedTimetable(courses: [], sessions: []);

  final List<Map<String, Object?>> courses;
  final List<Map<String, Object?>> sessions;

  Map<String, Object?> toJson() => {
    'courseCount': courses.length,
    'sessionCount': sessions.length,
    'courses': courses,
    'sessions': sessions,
  };
}

/// 单元格原始文本：`<br>` 与块级包装保留为换行，不做空白折叠。
///
/// v5.1.1 用 `cell.text` 直接取文本，多数教务页面的 `<br>` 会因此被抹平，
/// 课程名、教师、周次、地点挤成一行，单元格推断实际失效。这里保留换行，
/// 让「按换行拆分」的规则真正生效；关键词打分不受影响。
String _cellRawText(dom.Element cell) {
  final buffer = StringBuffer();
  const blockTags = {'div', 'p', 'li', 'tr'};

  void walk(dom.Node node) {
    if (node.nodeType == dom.Node.TEXT_NODE) {
      buffer.write(node.text);
      return;
    }
    if (node is! dom.Element) return;
    final name = node.localName;
    if (name == 'br') {
      buffer.write('\n');
      return;
    }
    final block = blockTags.contains(name);
    if (block) buffer.write('\n');
    for (final child in node.nodes) {
      walk(child);
    }
    if (block) buffer.write('\n');
  }

  for (final node in cell.nodes) {
    walk(node);
  }
  return buffer
      .toString()
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .replaceAll(RegExp(r'\n{2,}'), '\n')
      .trim();
}

int _span(String? raw) {
  final parsed = int.tryParse((raw ?? '').trim());
  if (parsed == null || parsed < 1) return 1;
  return parsed > kGenericTableMaxSpan ? kGenericTableMaxSpan : parsed;
}

/// 把 `<table>` 还原成矩形网格；被 `rowspan`/`colspan` 覆盖的位置记 `null`，
/// 与 v5.1.1 `HtmlTable.fromElement` 的语义一致。
List<List<String?>> buildGenericTableGrid(dom.Element table) {
  final grid = <List<String?>>[];
  final active = <int, int>{};

  for (final rowElement in table.querySelectorAll('tr')) {
    final row = <String?>[];
    var column = 0;

    void drainCovered() {
      while ((active[column] ?? 0) > 0) {
        row.add(null);
        column++;
      }
    }

    for (final cell in rowElement.children) {
      if (cell.localName != 'td' && cell.localName != 'th') continue;
      drainCovered();
      while (row.length < column) {
        row.add(null);
      }
      row.add(_cellRawText(cell));
      final colspan = _span(cell.attributes['colspan']);
      final rowspan = _span(cell.attributes['rowspan']);
      for (var i = 1; i < colspan; i++) {
        row.add(null);
      }
      if (rowspan > 1) {
        for (var i = 0; i < colspan; i++) {
          active[column + i] = rowspan;
        }
      }
      column += colspan;
    }
    drainCovered();

    final keys = active.keys.toList();
    for (final key in keys) {
      final remaining = active[key]! - 1;
      if (remaining <= 0) {
        active.remove(key);
      } else {
        active[key] = remaining;
      }
    }
    if (row.isEmpty) continue;
    grid.add(row);
    if (grid.length > kGenericTableMaxRows) {
      throw const PluginFailure('PARSER_TABLE_INVALID', '表格超过行数上限');
    }
  }
  return grid;
}

List<dom.Element> _tablesOf(
  List<String> documents, {
  required String selector,
  required String op,
  bool allowEmpty = false,
}) {
  var totalLength = 0;
  for (final document in documents) {
    totalLength += document.length;
  }
  if (totalLength > kGenericTableMaxHtmlBytes) {
    throw const PluginFailure('FLOW_INPUT_INVALID', 'HTML 超过大小上限');
  }
  final tables = <dom.Element>[];
  for (final source in documents) {
    final document = html_parser.parse(source);
    List<dom.Element> found;
    try {
      found = document.querySelectorAll(selector);
    } catch (_) {
      throw PluginFailure('FLOW_INVALID', '$op.tableSelector 无效');
    }
    tables.addAll(found);
    if (tables.length > kGenericTableMaxTables) {
      throw PluginFailure('FLOW_INPUT_INVALID', '$op 匹配表数量超过上限');
    }
  }
  if (tables.isEmpty && !allowEmpty) {
    throw const PluginFailure('PARSER_TABLE_NOT_FOUND', '页面中未找到目标表格');
  }
  return tables;
}

dom.Element _tableAt(
  List<dom.Element> tables, {
  required int index,
  required String op,
}) {
  if (index < 0 || index >= tables.length) {
    throw const PluginFailure('PARSER_TABLE_NOT_FOUND', '页面中未找到目标表格');
  }
  return tables[index];
}

GenericTableClassification classifyGenericTable(
  dom.Element table, {
  int index = 0,
}) {
  final grid = buildGenericTableGrid(table);
  final text = grid
      .take(kGenericTableClassifyRows)
      .expand(
        (row) => row
            .whereType<String>()
            .map(normalizeText)
            .map((cell) => cell.replaceAll(RegExp(r'[\r\n]+'), ''))
            .where((cell) => cell.isNotEmpty),
      )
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

  final GenericTableKind kind;
  if (examScore >= 3 && examScore > gradeScore) {
    kind = GenericTableKind.exams;
  } else if (gradeScore >= 3) {
    kind = GenericTableKind.grades;
  } else if (timetableScore >= 4) {
    kind = GenericTableKind.timetable;
  } else {
    kind = GenericTableKind.unknown;
  }

  return GenericTableClassification(
    index: index,
    kind: kind,
    timetableScore: timetableScore,
    gradeScore: gradeScore,
    examScore: examScore,
  );
}

/// 枚举页面上所有表格并逐张分类；顺序与 `tableIndex` 一致。
List<GenericTableClassification> classifyGenericTables(
  List<String> documents, {
  String tableSelector = 'table',
  bool allowEmpty = false,
}) {
  final tables = _tablesOf(
    documents,
    selector: tableSelector,
    op: 'table_classify',
    allowEmpty: allowEmpty,
  );
  return [
    for (var index = 0; index < tables.length; index++)
      classifyGenericTable(tables[index], index: index),
  ];
}

/// 分类单张表格。
GenericTableClassification classifyGenericTableAt(
  List<String> documents, {
  String tableSelector = 'table',
  int tableIndex = 0,
  bool allowEmpty = false,
}) {
  final tables = _tablesOf(
    documents,
    selector: tableSelector,
    op: 'table_classify',
    allowEmpty: allowEmpty,
  );
  if (tables.isEmpty) {
    return const GenericTableClassification(
      index: 0,
      kind: GenericTableKind.unknown,
      timetableScore: 0,
      gradeScore: 0,
      examScore: 0,
    );
  }
  final table = _tableAt(tables, index: tableIndex, op: 'table_classify');
  return classifyGenericTable(table, index: tableIndex);
}

int? weekdayOfHeaderCell(String raw) {
  final text = raw.replaceAll(RegExp(r'\s+'), '');
  const map = {'一': 1, '二': 2, '三': 3, '四': 4, '五': 5, '六': 6, '日': 7, '天': 7};
  for (final entry in map.entries) {
    if (text.contains('星期${entry.key}') || text.contains('周${entry.key}')) {
      return entry.value;
    }
  }
  return null;
}

/// 拆分并推断课表单元格：首行课程名；含「周」且有数字的行按周次解析；
/// 含楼/室/馆/场/中心的或 `字母?数字-数字` 的行按地点；其余首条作教师。
TimetableCellInfo? parseTimetableCell(String raw) {
  final lines = raw
      .split(RegExp(r'[\n\r]+|(?<=\S)[ \t\u00a0\u3000]{2,}'))
      .map(normalizeText)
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
      weeks = parseWeeks(line);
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

/// 解析课表网格；缺少星期表头视为不是课表网格，抛 `PARSER_TABLE_INVALID`。
///
/// `headScanRows` 限定星期表头的向下扫描行数，缺省与 v5.1.1 一致为前 5 行。
ParsedTimetable parseTimetableFromTable(
  dom.Element table, {
  required String semesterId,
  bool allowEmpty = false,
  int headScanRows = kGenericTableHeadScanRows,
}) {
  final grid = buildGenericTableGrid(table);
  var headRow = -1;
  for (var row = 0; row < grid.length && row < headScanRows; row++) {
    final joined = grid[row]
        .whereType<String>()
        .map(normalizeText)
        .map((cell) => cell.replaceAll(RegExp(r'[\r\n]+'), ''))
        .join(' ');
    if (joined.contains('星期') || joined.contains('周一')) {
      headRow = row;
      break;
    }
  }
  if (headRow < 0) {
    if (allowEmpty) return ParsedTimetable.empty;
    throw const PluginFailure('PARSER_TABLE_INVALID', '表格缺少星期表头');
  }

  final head = grid[headRow];
  if (head.length > kGenericTableMaxCols) {
    throw const PluginFailure('PARSER_TABLE_INVALID', '表格列数超过上限');
  }
  final weekdayOfCol = <int, int>{};
  for (var column = 0; column < head.length; column++) {
    final weekday = weekdayOfHeaderCell(head[column] ?? '');
    if (weekday != null) weekdayOfCol[column] = weekday;
  }
  if (weekdayOfCol.isEmpty) {
    if (allowEmpty) return ParsedTimetable.empty;
    throw const PluginFailure('PARSER_TABLE_INVALID', '表格缺少星期列');
  }

  final courses = <String, Map<String, Object?>>{};
  final sessions = <Map<String, Object?>>[];

  for (var rowIndex = headRow + 1; rowIndex < grid.length; rowIndex++) {
    final row = grid[rowIndex];
    if (row.length > kGenericTableMaxCols) {
      throw const PluginFailure('PARSER_TABLE_INVALID', '表格列数超过上限');
    }
    final slotRange = parseSlots(row.isNotEmpty ? (row.first ?? '') : '');
    for (final entry in weekdayOfCol.entries) {
      final column = entry.key;
      if (column >= row.length) continue;
      final text = (row[column] ?? '').trim();
      if (text.isEmpty) continue;
      final cell = parseTimetableCell(text);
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
      if (courses.length > kGenericTableMaxCourses) {
        throw const PluginFailure('PARSER_TABLE_INVALID', '课程数量超过上限');
      }
      final startSlot = slotRange?.$1 ?? 1;
      final endSlot = slotRange?.$2 ?? 1;
      final weeks = cell.weeks.isEmpty ? <int>{1} : cell.weeks;
      sessions.add({
        'id':
            'mxs-${stableId([courseId, '${entry.value}', '$startSlot', '$endSlot', WeekCodec.encode(cell.weeks)])}',
        'courseId': courseId,
        'semesterId': semesterId,
        'weekday': entry.value,
        'startSlot': startSlot,
        'endSlot': endSlot,
        'weeks': (weeks.toList()..sort()),
        'location': cell.location,
        'teacher': cell.teacher,
      });
      if (sessions.length > kGenericTableMaxSessions) {
        throw const PluginFailure('PARSER_TABLE_INVALID', '上课时段数量超过上限');
      }
    }
  }

  return ParsedTimetable(courses: courses.values.toList(), sessions: sessions);
}

/// 按选择器与下标解析课表。
///
/// `allowEmpty` 为 `true` 时，没有匹配表格或表格不是课表网格都返回空结果；
/// 为 `false` 时分别抛 `PARSER_TABLE_NOT_FOUND` 与 `PARSER_TABLE_INVALID`。
ParsedTimetable parseTimetableTable(
  List<String> documents, {
  String tableSelector = 'table',
  int tableIndex = 0,
  String semesterId = '',
  bool allowEmpty = false,
}) {
  final tables = _tablesOf(
    documents,
    selector: tableSelector,
    op: 'parse_timetable_table',
    allowEmpty: allowEmpty,
  );
  if (tables.isEmpty) return ParsedTimetable.empty;
  final table = _tableAt(
    tables,
    index: tableIndex,
    op: 'parse_timetable_table',
  );
  return parseTimetableFromTable(
    table,
    semesterId: semesterId,
    allowEmpty: allowEmpty,
  );
}

/// 扫描结果里的一张来源表：在跨文档匹配序列中的下标与它贡献的行数。
class TimetableTableSource {
  const TimetableTableSource({
    required this.index,
    required this.courseCount,
    required this.sessionCount,
  });

  final int index;
  final int courseCount;
  final int sessionCount;

  Map<String, Object?> toJson() => {
    'index': index,
    'courseCount': courseCount,
    'sessionCount': sessionCount,
  };
}

/// 整页扫描结果：候选表总数、命中课表的来源下标与汇总后的课程/时段。
class ScannedTimetable {
  const ScannedTimetable({
    required this.tableCount,
    required this.sources,
    required this.courses,
    required this.sessions,
  });

  static const empty = ScannedTimetable(
    tableCount: 0,
    sources: [],
    courses: [],
    sessions: [],
  );

  final int tableCount;
  final List<TimetableTableSource> sources;
  final List<Map<String, Object?>> courses;
  final List<Map<String, Object?>> sessions;

  Map<String, Object?> toJson() => {
    'tableCount': tableCount,
    'timetableCount': sources.length,
    'courseCount': courses.length,
    'sessionCount': sessions.length,
    'sources': [for (final source in sources) source.toJson()],
    'courses': courses,
    'sessions': sessions,
  };
}

/// 扫描整页候选表：按同一分类阈值判定用途，只解析课表表。
///
/// 行为对齐 v5.1.1 `GenericTableParser.scanPage` 与 `parseTimetable`：
/// 分类仍只读前 3 行；课表网格仍在前 `headerRows` 行内定位星期表头，
/// `rowspan`/`colspan` 覆盖格不重复出时段，`<br>` 与块级包装保留为换行，
/// 节次与周次缺省仍为 `1..1` 与 `[1]`。同一课程或同一时段在多个表重复出现
/// 时按 id 去重，来源下标仍逐表记录。
///
/// 没有候选表时按 `allowEmpty` 返回空结果或抛 `PARSER_TABLE_NOT_FOUND`；
/// 候选表全部不是课表（或课表表没有可解析行）时按 `allowEmpty` 返回空结果
/// 或抛 `PARSER_TABLE_INVALID`。表数、HTML 体积、行数、列数、课程与时段
/// 数量上限沿用既有常量，超限为 `FLOW_INPUT_INVALID` 或 `PARSER_TABLE_INVALID`。
ScannedTimetable parseTimetableTables(
  List<String> documents, {
  String tableSelector = 'table',
  int headerRows = kGenericTableHeadScanRows,
  String semesterId = '',
  bool allowEmpty = false,
}) {
  final tables = _tablesOf(
    documents,
    selector: tableSelector,
    op: 'parse_timetable_tables',
    allowEmpty: allowEmpty,
  );
  if (tables.isEmpty) return ScannedTimetable.empty;

  final courses = <String, Map<String, Object?>>{};
  final sessions = <String, Map<String, Object?>>{};
  final sources = <TimetableTableSource>[];

  for (var index = 0; index < tables.length; index++) {
    final table = tables[index];
    final kind = classifyGenericTable(table, index: index).kind;
    if (kind != GenericTableKind.timetable) continue;
    final parsed = parseTimetableFromTable(
      table,
      semesterId: semesterId,
      allowEmpty: true,
      headScanRows: headerRows,
    );
    if (parsed.courses.isEmpty) continue;
    for (final course in parsed.courses) {
      courses.putIfAbsent(course['id']! as String, () => course);
    }
    for (final session in parsed.sessions) {
      sessions.putIfAbsent(session['id']! as String, () => session);
    }
    if (courses.length > kGenericTableMaxCourses) {
      throw const PluginFailure('PARSER_TABLE_INVALID', '课程数量超过上限');
    }
    if (sessions.length > kGenericTableMaxSessions) {
      throw const PluginFailure('PARSER_TABLE_INVALID', '上课时段数量超过上限');
    }
    sources.add(
      TimetableTableSource(
        index: index,
        courseCount: parsed.courses.length,
        sessionCount: parsed.sessions.length,
      ),
    );
  }

  if (sources.isEmpty && !allowEmpty) {
    throw const PluginFailure('PARSER_TABLE_INVALID', '页面中未找到可识别的课表表格');
  }

  return ScannedTimetable(
    tableCount: tables.length,
    sources: sources,
    courses: courses.values.toList(),
    sessions: sessions.values.toList(),
  );
}
