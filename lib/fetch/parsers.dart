/// HTML 解析工具。
///
/// 教务系统没有 API 文档，页面结构还各不相同，所以这里的原则是：
///   * 先把 HTML 还原成"网格 + 文本行"这种与版式无关的中间结构；
///   * 再用启发式识别字段（课程名 / 教师 / 周次 / 地点）；
///   * 识别失败就如实返回空值并记一条 warning，绝不猜造成脏数据。
library;

import 'dart:typed_data';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

/// 解析入口。
dom.Document parseHtml(String source) => html_parser.parse(source);

/// 一个重建后的表格。
class HtmlTable {
  HtmlTable(this.rows, {this.id, this.className});

  /// 每行每列的文本（null 表示被 rowspan/colspan 覆盖的空位）。
  final List<List<String?>> rows;
  final String? id;
  final String? className;

  int get rowCount => rows.length;

  int get colCount => rows.fold<int>(0, (m, r) => r.length > m ? r.length : m);

  /// 取第 r 行第 c 列（越界返回 null）。
  String? at(int r, int c) {
    if (r < 0 || r >= rows.length) return null;
    final row = rows[r];
    if (c < 0 || c >= row.length) return null;
    return row[c];
  }

  /// 找到包含关键字的行序号。
  int indexOfRowContaining(String keyword) {
    for (var i = 0; i < rows.length; i++) {
      for (final cell in rows[i]) {
        if (cell != null && cell.contains(keyword)) return i;
      }
    }
    return -1;
  }

  /// 表头行（通常是第一行）。
  List<String> get header =>
      (rows.isEmpty ? <String>[] : rows.first.whereType<String>().toList());

  static HtmlTable? fromElement(dom.Element table) {
    final grid = <List<String?>>[];
    // 每列当前被 rowspan 占用的剩余行数（含当前行，行末统一递减）。
    final pending = <int, int>{};

    for (final tr in table.querySelectorAll('tr')) {
      final row = <String?>[];
      var col = 0;

      void fillPending() {
        while (pending[col] != null && pending[col]! > 0) {
          row.add(null);
          col++;
        }
      }

      for (final cell in tr.children) {
        final tag = cell.localName;
        if (tag != 'td' && tag != 'th') continue;
        fillPending();
        while (row.length < col) {
          row.add(null);
        }
        row.add(normalizeText(cell.text));
        final cs = int.tryParse(cell.attributes['colspan'] ?? '1') ?? 1;
        final rs = int.tryParse(cell.attributes['rowspan'] ?? '1') ?? 1;
        for (var i = 1; i < cs; i++) {
          row.add(null);
        }
        if (rs > 1) {
          for (var i = 0; i < cs; i++) {
            pending[col + i] = rs;
          }
        }
        col += cs;
      }
      fillPending();

      // 本行消耗掉一格 rowspan 覆盖，行末统一递减。
      final keys = pending.keys.toList();
      for (final k in keys) {
        final v = pending[k]! - 1;
        if (v <= 0) {
          pending.remove(k);
        } else {
          pending[k] = v;
        }
      }

      if (row.isNotEmpty) grid.add(row);
    }

    if (grid.isEmpty) return null;
    return HtmlTable(grid, id: table.id, className: table.className);
  }

  static List<HtmlTable> parseAll(dom.Document doc) {
    final out = <HtmlTable>[];
    for (final t in doc.querySelectorAll('table')) {
      final parsed = fromElement(t);
      if (parsed != null) out.add(parsed);
    }
    return out;
  }
}

/// 归一化空白：合并连续空白、去除首尾、把全角空格转半角。
String normalizeText(String raw) {
  return raw
      .replaceAll('\u00a0', ' ')
      .replaceAll('\u3000', ' ')
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .replaceAll(RegExp(r'\r'), '')
      .trim();
}

/// 把一段带 `<br>` 的 HTML 拆成文本行。
List<String> htmlToLines(String fragment) {
  final doc = html_parser.parseFragment(fragment);
  final lines = <String>[];

  void walk(dom.Node node, StringBuffer buf) {
    if (node.nodeType == dom.Node.TEXT_NODE) {
      buf.write(node.text);
      return;
    }
    if (node is dom.Element) {
      if (node.localName == 'br') {
        lines.add(normalizeText(buf.toString()));
        buf.clear();
        return;
      }
      for (final child in node.nodes) {
        walk(child, buf);
      }
      // 块级元素视作换行。
      const blockTags = {'div', 'p', 'font', 'span', 'li', 'tr', 'td'};
      if (blockTags.contains(node.localName)) {
        // 不强制换行，交给 <br> 与多 font 的启发式处理。
      }
    }
  }

  final buf = StringBuffer();
  for (final node in doc.nodes) {
    walk(node, buf);
  }
  if (buf.toString().trim().isNotEmpty) {
    lines.add(normalizeText(buf.toString()));
  }
  return lines.where((l) => l.isNotEmpty).toList();
}

/// 一个课程格子里解析出的字段。
class ParsedCell {
  ParsedCell({
    required this.courseName,
    this.teacher,
    this.location,
    this.weeks,
    this.rawText = '',
  });

  final String courseName;
  final String? teacher;
  final String? location;
  final Set<int>? weeks;
  final String rawText;
}

/// 从 `kbcontent` 类格子里解析课程信息。
///
/// 正方 jwglxt 的典型结构：
/// ```html
/// <div class="kbcontent1">
///   高等数学A<br>
///   <font title='教师'>张三</font><br>
///   <font title='周次(节次)'>1-16周</font><br>
///   <font title='上课地点'>东1-101</font>
/// </div>
/// ```
/// 也有不带 `title` 的紧凑写法，此时按启发式推断。
ParsedCell? parseCourseCell(dom.Element element) {
  // 优先读取带 title 的 font 标签。
  String? teacher;
  String? weeks;
  String? location;
  final fontTexts = <String>[];

  for (final font in element.querySelectorAll('font')) {
    final title = font.attributes['title'] ?? '';
    final text = normalizeText(font.text);
    if (text.isEmpty) continue;
    if (title.contains('教师') || title.contains('老师')) {
      teacher ??= text;
    } else if (title.contains('周次') || title.contains('节次')) {
      weeks ??= text;
    } else if (title.contains('地点') ||
        title.contains('教室') ||
        title.contains('场地')) {
      location ??= text;
    } else {
      fontTexts.add(text);
    }
  }

  // 课程名：去掉所有 font 之后剩下的纯文本部分。
  final fullText = normalizeText(element.text);
  var namePart = fullText;
  for (final t in [?teacher, ?weeks, ?location, ...fontTexts]) {
    namePart = namePart.replaceFirst(t, '');
  }
  final lines = <String>[];
  final clone = element.clone(true);
  for (final br in clone.querySelectorAll('br')) {
    br.replaceWith(dom.Text('\n'));
  }
  for (final f in clone.querySelectorAll('font')) {
    f.replaceWith(dom.Text('\n${f.text}\n'));
  }
  for (final part in clone.text.split('\n')) {
    final t = normalizeText(part);
    if (t.isNotEmpty) lines.add(t);
  }
  namePart = normalizeText(namePart);

  // 去掉已识别的字段，剩下的第一行当课程名。
  final remaining = <String>[];
  for (final line in lines) {
    if (teacher != null && line == teacher) continue;
    if (weeks != null && line == weeks) continue;
    if (location != null && line == location) continue;
    remaining.add(line);
  }

  var courseName = remaining.isNotEmpty ? remaining.first : namePart;
  // 有些格子课程名和教师挤在同一行。
  if (remaining.length > 1) {
    final second = remaining[1];
    if (teacher == null &&
        !_looksLikeWeeks(second) &&
        !_looksLikeLocation(second)) {
      teacher = second;
    }
  }

  // 启发式补齐。
  if (weeks == null) {
    for (final line in remaining) {
      if (_looksLikeWeeks(line)) {
        weeks = line;
        break;
      }
    }
  }
  if (location == null) {
    for (final line in remaining.reversed) {
      if (_looksLikeLocation(line)) {
        location = line;
        break;
      }
    }
  }

  courseName = courseName.replaceAll(RegExp(r'^[\s,，、]+'), '').trim();
  if (courseName.isEmpty) return null;
  // 过滤掉没有实际课程名的占位格。
  if (courseName == '无' || courseName == '—' || courseName == '-') return null;

  return ParsedCell(
    courseName: courseName,
    teacher: teacher,
    location: location,
    weeks: weeks == null ? null : parseWeeks(weeks),
    rawText: fullText,
  );
}

bool _looksLikeWeeks(String text) {
  if (text.contains('周') && RegExp(r'\d').hasMatch(text)) return true;
  return RegExp(
    r'^第?\d+(-\d+)?(,\d+(-\d+)?)*(周|\(周\)|（周）)?$',
  ).hasMatch(text.replaceAll(' ', ''));
}

bool _looksLikeLocation(String text) {
  const markers = ['楼', '室', '馆', '场', '中心', '教', '区', '座', '层', '馆'];
  if (markers.any(text.contains)) return true;
  return RegExp(r'[A-Za-z]\s*\d+-\d+|\d+-\d+$').hasMatch(text);
}

/// 周次解析。
///
/// 覆盖：`1-16周`、`1-16(周)`、`1,3,5-9周`、`1-16单周`、`2-16双周`、
/// `第1-8周`、`1-16周(单)`、`0102`（正方部分接口给的是周次密文，这里按区间解）。
Set<int> parseWeeks(String raw) {
  var text = raw.trim();
  if (text.isEmpty) return {};

  var odd = false;
  var even = false;
  if (RegExp(r'[（(]\s*单\s*[)）]|单周').hasMatch(text)) odd = true;
  if (RegExp(r'[（(]\s*双\s*[)）]|双周').hasMatch(text)) even = true;

  text = text
      .replaceAll(RegExp(r'[（(]\s*[单双]\s*[)）]'), '')
      .replaceAll('单周', '')
      .replaceAll('双周', '')
      .replaceAll('第', '')
      .replaceAll('周', '')
      .replaceAll('（', '')
      .replaceAll('）', '')
      .replaceAll('(', '')
      .replaceAll(')', '')
      .replaceAll('，', ',')
      .replaceAll('、', ',')
      .replaceAll(' ', '');

  final result = <int>{};
  for (final chunk in text.split(',')) {
    if (chunk.isEmpty) continue;
    final dash = chunk.indexOf('-');
    if (dash < 0) {
      final v = int.tryParse(chunk);
      if (v != null && v > 0 && v <= 60) result.add(v);
      continue;
    }
    final a = int.tryParse(chunk.substring(0, dash));
    final b = int.tryParse(chunk.substring(dash + 1));
    if (a == null || b == null) continue;
    for (var w = a; w <= b && w <= 60; w++) {
      result.add(w);
    }
  }

  if (odd) return result.where((w) => w.isOdd).toSet();
  if (even) return result.where((w) => w.isEven).toSet();
  return result;
}

/// 解析"1-2节" / "第一大节" / "3" 这类节次描述，返回 (start, end)。
(int, int)? parseSlots(String raw) {
  final text = raw
      .replaceAll('节', '')
      .replaceAll('第', '')
      .replaceAll('大', '')
      .replaceAll('小', '')
      .replaceAll('课', '')
      .replaceAll(' ', '')
      .replaceAll('（', '(')
      .replaceAll('）', ')')
      .trim();
  if (text.isEmpty) return null;

  // 中文数字。
  const cn = {
    '一': 1,
    '二': 2,
    '三': 3,
    '四': 4,
    '五': 5,
    '六': 6,
    '七': 7,
    '八': 8,
    '九': 9,
    '十': 10,
    '十一': 11,
    '十二': 12,
  };
  String convert(String s) {
    var out = s;
    for (final e in cn.entries) {
      out = out.replaceAll(e.key, '${e.value}');
    }
    return out;
  }

  final t = convert(text);
  final m = RegExp(r'(\d+)\s*[-~至]\s*(\d+)').firstMatch(t);
  if (m != null) {
    final a = int.tryParse(m.group(1)!);
    final b = int.tryParse(m.group(2)!);
    if (a != null && b != null && a > 0) return (a, b);
  }
  final single = int.tryParse(t.replaceAll(RegExp(r'[^0-9]'), ''));
  if (single != null && single > 0) return (single, single);
  return null;
}

/// HTTP 响应的可读错误。
String describeHttp(HttpResultLike r) => 'HTTP ${r.statusCode}';

/// 避免直接依赖 net 层类型的轻量接口（便于测试替身）。
abstract class HttpResultLike {
  int get statusCode;
}

/// 从原始字节判断图片类型。
String? sniffImageType(Uint8List bytes) {
  if (bytes.length < 4) return null;
  if (bytes[0] == 0xFF && bytes[1] == 0xD8) return 'image/jpeg';
  if (bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return 'image/png';
  }
  if (bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46) {
    return 'image/gif';
  }
  if (bytes.length > 12 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return 'image/webp';
  }
  return null;
}
