/// 通用 HTML 表格网格解析。
///
/// 把任意 `<table>` 还原成矩形网格：按 `rowspan`/`colspan` 展开被覆盖的格子，
/// 覆盖格填入来源格文本，并给出每格的 span 信息。纯函数、无 IO，
/// 不包含任何学校名称、域名、认证或校历规则；表头行数与选择器全部由插件声明。
library;

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

import '../contracts/plugin_manifest.dart';

const int kTableGridMaxHtmlBytes = 8 * 1024 * 1024;
const int kTableGridMaxTables = 64;
const int kTableGridMaxRows = 5000;
const int kTableGridMaxCols = 64;
const int kTableGridMaxHeaderRows = 3;
const int kTableGridMaxSpan = 64;
const Set<String> kTableGridPlaceholders = {'暂无数据', '暂无记录', '没有记录'};

/// 归一化单元格文本：合并连续空白（含全角空格与不换行空格）并去除首尾。
String normalizeTableGridText(String raw) =>
    raw.replaceAll(RegExp(r'[\s\u00a0\u3000]+'), ' ').trim();

/// 归一化单元格文本但保留原始换行：逐行合并空白、丢弃空行，用 `\n` 连接。
///
/// 教务表格常在同一个单元格内用换行分隔多门课程，保留换行才能让插件按行拆分。
String normalizeGridCellText(String raw) {
  final lines = <String>[];
  for (final line in raw.split(RegExp(r'\r?\n'))) {
    final normalized = line
        .replaceAll(RegExp(r'[\s\u00a0\u3000]+'), ' ')
        .trim();
    if (normalized.isNotEmpty) lines.add(normalized);
  }
  return lines.join('\n');
}

/// 读取单元格原始文本：`<br>` 与块级包装保留为换行，交给
/// [normalizeGridCellText] 逐行归一。`cell.text` 会直接拼接 `<br>` 两侧的
/// 文本，导致一个单元格里的多门课程、教师和周次边界全部丢失。
String _gridCellRawText(dom.Element cell) {
  final buffer = StringBuffer();
  const blockTags = {'div', 'p', 'li', 'tr', 'section', 'article', 'ul', 'ol'};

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
  return buffer.toString();
}

class _GridCell {
  const _GridCell(this.text, this.colspan, this.rowspan);
  final String text;
  final int colspan;
  final int rowspan;
}

class _SpanFill {
  const _SpanFill(this.text, this.remaining);
  final String text;
  final int remaining;
}

/// 一张表格的矩形网格。
class HtmlTableGrid {
  HtmlTableGrid({
    required this.header,
    required this.rows,
    required this.spans,
  });

  /// 表头行的列标签；`headerRows` 为 0 时为空数组。
  final List<String> header;

  /// 数据行，已按最大列数补齐空串。
  final List<List<String>> rows;

  /// 与 [rows] 对齐的 span 信息：来源格为 `[colspan, rowspan]`，覆盖格为 `[0, 0]`。
  final List<List<List<int>>> spans;

  int get rowCount => rows.length;

  int get colCount => header.isNotEmpty
      ? header.length
      : (rows.isEmpty ? 0 : rows.first.length);

  Map<String, Object?> toJson() => {
    'rowCount': rowCount,
    'colCount': colCount,
    'header': header,
    'rows': rows,
    'spans': spans,
  };
}

/// 一张表格的概要，供插件先分类再按 `index` 取网格。
class HtmlTableSummary {
  HtmlTableSummary({
    required this.index,
    required this.id,
    required this.className,
    required this.rowCount,
    required this.colCount,
    required this.header,
  });

  /// 在跨文档、同选择器匹配顺序中的下标，可直接作为 `parse_table_grid.tableIndex`。
  final int index;
  final String id;
  final String className;
  final int rowCount;
  final int colCount;
  final List<String> header;

  /// 表头各行非空文本去重后用空格拼接，便于插件做关键词匹配。
  String get headerText => header.where((cell) => cell.isNotEmpty).join(' ');

  Map<String, Object?> toJson() => {
    'index': index,
    'id': id,
    'className': className,
    'rowCount': rowCount,
    'colCount': colCount,
    'header': header,
    'headerText': headerText,
  };
}

int _clampSpan(String? raw) {
  final parsed = int.tryParse((raw ?? '').trim());
  if (parsed == null || parsed < 1) return 1;
  return parsed > kTableGridMaxSpan ? kTableGridMaxSpan : parsed;
}

List<List<_GridCell>> _buildGrid(dom.Element table) {
  final grid = <List<_GridCell>>[];
  // 列号 -> 还需覆盖的行数与来源文本；行末统一递减，跨行覆盖格重复来源文本。
  final active = <int, _SpanFill>{};
  for (final rowElement in table.querySelectorAll('tr')) {
    final row = <_GridCell>[];
    var column = 0;

    void drainCovered() {
      while (active.containsKey(column)) {
        row.add(_GridCell(active[column]!.text, 0, 0));
        column++;
      }
    }

    for (final cell in rowElement.children) {
      if (cell.localName != 'td' && cell.localName != 'th') continue;
      drainCovered();
      while (row.length < column) {
        row.add(const _GridCell('', 0, 0));
      }
      final text = normalizeGridCellText(_gridCellRawText(cell));
      final colspan = _clampSpan(cell.attributes['colspan']);
      final rowspan = _clampSpan(cell.attributes['rowspan']);
      for (var i = 0; i < colspan; i++) {
        row.add(_GridCell(text, i == 0 ? colspan : 0, i == 0 ? rowspan : 0));
      }
      if (rowspan > 1) {
        for (var i = 0; i < colspan; i++) {
          active[column + i] = _SpanFill(text, rowspan);
        }
      }
      column += colspan;
    }
    drainCovered();
    if (row.isEmpty) continue;
    grid.add(row);
    final keys = active.keys.toList();
    for (final key in keys) {
      final fill = active[key]!;
      if (fill.remaining - 1 <= 0) {
        active.remove(key);
      } else {
        active[key] = _SpanFill(fill.text, fill.remaining - 1);
      }
    }
  }
  return grid;
}

List<String> _gridHeader(List<List<String>> rows, int headerRows) {
  if (headerRows <= 0 || rows.isEmpty) return const [];
  final width = rows.first.length;
  final header = <String>[];
  for (var column = 0; column < width; column++) {
    final parts = <String>[];
    final seen = <String>{};
    for (
      var rowIndex = 0;
      rowIndex < headerRows && rowIndex < rows.length;
      rowIndex++
    ) {
      final text = normalizeTableGridText(rows[rowIndex][column]);
      if (text.isEmpty) continue;
      if (seen.add(text)) parts.add(text);
    }
    header.add(parts.join(' '));
  }
  return header;
}

bool _isPlaceholderRow(List<String> cells) {
  final nonEmpty = cells
      .map(normalizeTableGridText)
      .where((cell) => cell.isNotEmpty)
      .toList();
  if (nonEmpty.isEmpty) return true;
  return nonEmpty.every(kTableGridPlaceholders.contains);
}

/// 从一批 HTML 文档中解析指定表格为矩形网格。
///
/// `tableSelector` 命中多张表时按文档顺序合并，`tableIndex` 在合并后的列表上取值。
HtmlTableGrid parseHtmlTableGrids(
  List<String> documents, {
  required String selector,
  int tableIndex = 0,
  int headerRows = 0,
  bool skipEmptyRows = true,
  bool allowEmpty = false,
}) {
  var totalLength = 0;
  for (final document in documents) {
    totalLength += document.length;
  }
  if (totalLength > kTableGridMaxHtmlBytes) {
    throw const PluginFailure('FLOW_INPUT_INVALID', 'HTML 超过大小上限');
  }
  if (headerRows < 0 || headerRows > kTableGridMaxHeaderRows) {
    throw const PluginFailure(
      'FLOW_INVALID',
      'parse_table_grid.headerRows 须为 0..3 整数',
    );
  }
  final tables = <dom.Element>[];
  for (final source in documents) {
    final document = html_parser.parse(source);
    List<dom.Element> found;
    try {
      found = document.querySelectorAll(selector);
    } catch (_) {
      throw const PluginFailure(
        'FLOW_INVALID',
        'parse_table_grid.tableSelector 无效',
      );
    }
    tables.addAll(found);
  }
  if (tables.length > kTableGridMaxTables) {
    throw const PluginFailure(
      'FLOW_INPUT_INVALID',
      'parse_table_grid 匹配表数量超过上限',
    );
  }
  if (tables.isEmpty && allowEmpty) {
    return HtmlTableGrid(header: const [], rows: const [], spans: const []);
  }
  if (tableIndex < 0 || tableIndex >= tables.length) {
    throw const PluginFailure('PARSER_TABLE_NOT_FOUND', '页面中未找到目标表格');
  }
  final grid = _buildGrid(tables[tableIndex]);
  if (grid.isEmpty) {
    if (allowEmpty) {
      return HtmlTableGrid(header: const [], rows: [], spans: []);
    }
    throw const PluginFailure('PARSER_TABLE_INVALID', '表格没有数据行');
  }
  final width = grid.fold<int>(
    0,
    (max, row) => row.length > max ? row.length : max,
  );
  if (width > kTableGridMaxCols) {
    throw const PluginFailure('PARSER_TABLE_INVALID', '表格列数超过上限');
  }
  final padded = <List<_GridCell>>[
    for (final row in grid)
      [
        ...row,
        for (var i = row.length; i < width; i++) const _GridCell('', 0, 0),
      ],
  ];
  final effectiveHeaderRows = headerRows > padded.length
      ? padded.length
      : headerRows;
  final textRows = <List<String>>[
    for (final row in padded) [for (final cell in row) cell.text],
  ];
  final header = _gridHeader(textRows, effectiveHeaderRows);
  final rows = <List<String>>[];
  final spans = <List<List<int>>>[];
  for (
    var rowIndex = effectiveHeaderRows;
    rowIndex < padded.length;
    rowIndex++
  ) {
    final cells = textRows[rowIndex];
    if (skipEmptyRows && _isPlaceholderRow(cells)) continue;
    rows.add(cells);
    spans.add([
      for (final cell in padded[rowIndex]) [cell.colspan, cell.rowspan],
    ]);
    if (rows.length > kTableGridMaxRows) {
      throw const PluginFailure('PARSER_TABLE_INVALID', '表格超过行数上限');
    }
  }
  if (rows.isEmpty && !allowEmpty) {
    throw const PluginFailure('PARSER_TABLE_INVALID', '表格没有数据行');
  }
  return HtmlTableGrid(header: header, rows: rows, spans: spans);
}

List<String> _parseTableDocuments(Object? input) {
  if (input is String) return [input];
  if (input is List) {
    if (input.length > 32) {
      throw const PluginFailure('FLOW_INPUT_INVALID', 'HTML 文档数量超过上限');
    }
    final out = <String>[];
    for (final item in input) {
      if (item is String) {
        out.add(item);
        continue;
      }
      if (item is Map && item['ok'] != false && item['body'] is String) {
        out.add(item['body'] as String);
        continue;
      }
      throw const PluginFailure(
        'FLOW_INPUT_INVALID',
        'HTML 输入项须为文本或含 body 的对象',
      );
    }
    return out;
  }
  throw const PluginFailure('FLOW_INPUT_INVALID', 'HTML 输入须为文本或文本数组');
}

/// 枚举选择器命中的所有表格，输出概要列表；不判定业务类型。
///
/// `index` 与 [parseHtmlTableGrids] 的 `tableIndex` 使用同一匹配顺序，
/// 插件可先按 `header`/`headerText` 分类，再用该下标取网格。
List<HtmlTableSummary> summarizeHtmlTables(
  Object? input, {
  String selector = 'table',
  int headerRows = 1,
  bool includeEmpty = false,
  bool allowEmpty = false,
}) {
  final documents = _parseTableDocuments(input);
  var totalLength = 0;
  for (final document in documents) {
    totalLength += document.length;
  }
  if (totalLength > kTableGridMaxHtmlBytes) {
    throw const PluginFailure('FLOW_INPUT_INVALID', 'HTML 超过大小上限');
  }
  if (headerRows < 0 || headerRows > kTableGridMaxHeaderRows) {
    throw const PluginFailure(
      'FLOW_INVALID',
      'parse_table_index.headerRows 须为 0..3 整数',
    );
  }
  final tables = <dom.Element>[];
  for (final source in documents) {
    final document = html_parser.parse(source);
    List<dom.Element> found;
    try {
      found = document.querySelectorAll(selector);
    } catch (_) {
      throw const PluginFailure(
        'FLOW_INVALID',
        'parse_table_index.tableSelector 无效',
      );
    }
    tables.addAll(found);
  }
  if (tables.length > kTableGridMaxTables) {
    throw const PluginFailure(
      'FLOW_INPUT_INVALID',
      'parse_table_index 匹配表数量超过上限',
    );
  }
  if (tables.isEmpty && !allowEmpty) {
    throw const PluginFailure('PARSER_TABLE_NOT_FOUND', '页面中未找到目标表格');
  }
  final summaries = <HtmlTableSummary>[];
  for (var index = 0; index < tables.length; index++) {
    final table = tables[index];
    final grid = _buildGrid(table);
    final width = grid.fold<int>(
      0,
      (max, row) => row.length > max ? row.length : max,
    );
    if (width > kTableGridMaxCols) {
      throw const PluginFailure('PARSER_TABLE_INVALID', '表格列数超过上限');
    }
    final padded = <List<_GridCell>>[
      for (final row in grid)
        [
          ...row,
          for (var i = row.length; i < width; i++) const _GridCell('', 0, 0),
        ],
    ];
    final effectiveHeaderRows = headerRows > padded.length
        ? padded.length
        : headerRows;
    final textRows = <List<String>>[
      for (final row in padded) [for (final cell in row) cell.text],
    ];
    final dataRows = <List<String>>[];
    for (
      var rowIndex = effectiveHeaderRows;
      rowIndex < textRows.length;
      rowIndex++
    ) {
      final cells = textRows[rowIndex];
      if (_isPlaceholderRow(cells)) continue;
      dataRows.add(cells);
      if (dataRows.length > kTableGridMaxRows) {
        throw const PluginFailure('PARSER_TABLE_INVALID', '表格超过行数上限');
      }
    }
    if (dataRows.isEmpty && !includeEmpty) continue;
    summaries.add(
      HtmlTableSummary(
        index: index,
        id: table.id,
        className: table.className,
        rowCount: dataRows.length,
        colCount: width,
        header: _gridHeader(textRows, effectiveHeaderRows),
      ),
    );
  }
  return summaries;
}
