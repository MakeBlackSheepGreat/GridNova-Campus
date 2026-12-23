/// 校历自动获取。
///
/// ## 数据来源
///
/// 学校官网「校历」栏目 `https://www.swust.edu.cn/11130/list.htm`
/// 页面里嵌的是 pdfjs 渲染的 PDF，正文是 CID 编码的表格。
///
/// ## 为什么这样做
///
/// PDF 文字用 `Identity-H` 编码 + 子集字体，字符码不等于 Unicode。
/// 但 PDF 内嵌了 `ToUnicode` CMap，把 CID 映射回 Unicode。
/// 我们内置数字的映射（实测固定为 6FA4..6FAD → 0..9），
/// 就能从内容流里还原出所有日期数字。
///
/// ## 降低请求量
///
/// 只用 `HEAD` 探测 PDF 的 `Last-Modified` / `ETag`：
///   * 没变化 → 不下载，直接用本地缓存
///   * 有变化 → 才下载解析
/// 学校一学期只更新两次校历，绝大多数同步都不会触发下载。
library;

import 'dart:convert';
import 'dart:io' show ZLibDecoder;
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// 一个学期的校历信息。
class CalendarTerm {
  const CalendarTerm({
    required this.semesterId,
    required this.startDate,
    required this.weeks,
  });

  /// 形如 `2026-2027-1`。
  final String semesterId;

  /// 第 1 周周一。
  final DateTime startDate;

  /// 总周数。
  final int weeks;

  Map<String, dynamic> toJson() => {
    'id': semesterId,
    'start': startDate.toIso8601String().substring(0, 10),
    'weeks': weeks,
  };

  static CalendarTerm? fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String?;
    final start = json['start'] as String?;
    final weeks = (json['weeks'] as num?)?.toInt();
    if (id == null || start == null || weeks == null) return null;
    final d = DateTime.tryParse(start);
    if (d == null) return null;
    return CalendarTerm(semesterId: id, startDate: d, weeks: weeks);
  }
}

/// 校历抓取结果。
class CalendarFetchResult {
  const CalendarFetchResult({
    required this.terms,
    required this.updated,
    this.etag,
    this.lastModified,
  });

  final List<CalendarTerm> terms;

  /// 远端是否有变化。false 表示命中缓存，`terms` 来自本地。
  final bool updated;

  final String? etag;
  final String? lastModified;
}

/// 校历页面地址。
const String kCalendarPageUrl = 'https://www.swust.edu.cn/11130/list.htm';

/// 数字的 CID 映射。
///
/// 实测 SWUST 校历 PDF 的子集字体固定为：
///   6FA4→0 6FA5→1 6FA6→2 6FA7→3 6FA8→4
///   6FA9→5 6FAA→6 6FAB→7 6FAC→8 6FAD→9
///
/// 若学校换了字体导致解析失败，这里会返回空表，
/// 上层退回内置常量表，不影响使用。
const Map<int, String> _digitCid = {
  0x6FA4: '0',
  0x6FA5: '1',
  0x6FA6: '2',
  0x6FA7: '3',
  0x6FA8: '4',
  0x6FA9: '5',
  0x6FAA: '6',
  0x6FAB: '7',
  0x6FAC: '8',
  0x6FAD: '9',
};

/// 校历抓取器。
class CalendarFetcher {
  CalendarFetcher({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  void dispose() => _client.close();

  /// 探测校历页，找出 PDF 地址。
  Future<String?> _findPdfUrl() async {
    try {
      final res = await _client.get(Uri.parse(kCalendarPageUrl));
      if (res.statusCode != 200) return null;
      final html = utf8.decode(res.bodyBytes, allowMalformed: true);
      // 页面里附件形如 /_upload/article/files/xx/xx/xxx/xxx.pdf
      final m = RegExp(
        r'''/_upload/article/files/[^"']+\.pdf''',
      ).firstMatch(html);
      if (m == null) return null;
      final path = m.group(0)!;
      return Uri.parse(kCalendarPageUrl).resolve(path).toString();
    } catch (_) {
      return null;
    }
  }

  /// 获取校历。
  ///
  /// [cachedEtag] / [cachedLastModified] 是上次保存的探测标记。
  /// 远端未变化时返回 `updated: false`，调用方继续用本地数据。
  Future<CalendarFetchResult?> fetch({
    String? cachedEtag,
    String? cachedLastModified,
  }) async {
    final pdfUrl = await _findPdfUrl();
    if (pdfUrl == null) return null;

    // 先探测：只发 HEAD，不下载正文
    String? etag;
    String? lastModified;
    try {
      final head = await _client.head(Uri.parse(pdfUrl));
      etag = head.headers['etag'];
      lastModified = head.headers['last-modified'];
    } catch (_) {
      // HEAD 不支持就退回 GET，下面会整体下载
    }

    final unchanged =
        etag != null &&
        cachedEtag != null &&
        etag == cachedEtag &&
        (lastModified == null ||
            cachedLastModified == null ||
            lastModified == cachedLastModified);

    if (unchanged) {
      return CalendarFetchResult(
        terms: const [],
        updated: false,
        etag: etag,
        lastModified: lastModified,
      );
    }

    // 有变化或首次：下载并解析
    try {
      final res = await _client.get(Uri.parse(pdfUrl));
      if (res.statusCode != 200) return null;
      final terms = parseCalendarPdf(res.bodyBytes);
      if (terms.isEmpty) return null;
      return CalendarFetchResult(
        terms: terms,
        updated: true,
        etag: etag ?? res.headers['etag'],
        lastModified: lastModified ?? res.headers['last-modified'],
      );
    } catch (_) {
      return null;
    }
  }
}

/// 从校历 PDF 字节里解析出各学期的开学日与周数。
///
/// ## 算法要点（都是踩过坑的）
///
/// 1. **按内容流分页**：PDF 里每页一个 FlateDecode 流，
///    用 `BT` 出现次数 > 50 过滤掉字体流。
///
/// 2. **y 轴向上为正**：PDF 原始坐标，不是屏幕坐标。
///
/// 3. **日期可能被拆成多个文本块**：「31」会拆成 `3`(x=144) 和
///    `1`(x=149) 两个块，必须按 x 相邻拼接。
///
/// 4. **月份标签是区间中点**：「3月」标签在 y=161.9，
///    而第 1 周在 y=135.3（在标签上方），
///    所以按相邻标签的中点划分区间，不能简单取「最近的上方标签」。
///
/// 5. **年份由月份推断**：8~12 月开学属起始年，1~7 月属结束年。
List<CalendarTerm> parseCalendarPdf(Uint8List bytes) {
  final out = <CalendarTerm>[];

  for (final page in _contentStreams(bytes)) {
    final items = _textItems(page);
    if (items.length < 100) continue;

    // 周次列 x≈98，周一列 x≈146
    final weekCells = items.where((e) => e.x > 94 && e.x < 102).toList();
    if (weekCells.isEmpty) continue;

    // 找周次 1 的行
    double? week1Y;
    for (final c in weekCells) {
      if (c.text == '1') {
        week1Y = c.y;
        break;
      }
    }
    if (week1Y == null) continue;

    // 周一日期：同一行（±10）内 x 相邻的块拼接
    final dayText = _joinAdjacent(items, week1Y, 138, 160);
    final day = int.tryParse(dayText);
    if (day == null || day < 1 || day > 31) continue;

    // 月份：区间中点规则
    final month = _monthFor(week1Y, items);
    if (month == null) continue;

    // 学年与学期序号。
    //
    // 校历 PDF 里一页是一个学期的表格，但标题是 CID 编码的汉字，
    // 拿不到可靠的学年数字，所以按开学月份推：
    //   8~12 月开学 → 该年秋季，学年起始年 = 该年，第 1 学期
    //   2~7 月开学  → 次年春季，学年起始年 = 该年 - 1，第 2 学期
    //
    // 用 PDF 里出现的最大年份作为「当前参考年」，比 DateTime.now()
    // 更稳（历史校历 PDF 也能算对）。
    // 学年推断。
    //
    // 校历 PDF 标题含「2025-2026」这样的学年区间，但汉字是 CID 编码，
    // 我们只能可靠拿到数字。表格里最大的年份通常是「结束年」，
    // 所以：
    //   秋季（8~12 月开学）：日历年份 = 结束年 - 1
    //   春季（2~7 月开学） ：日历年份 = 结束年
    //
    // 用「结束年」这个锚点，两页各自独立推算，不依赖页面顺序。
    final maxY = _maxYear(items) ?? DateTime.now().year;
    final idx = month >= 8 ? 1 : 2;
    final calendarYear = idx == 1 ? maxY - 1 : maxY;

    final start = DateTime(calendarYear, month, day);
    if (start.weekday != DateTime.monday) continue;

    // 最大周次
    var maxWeek = 0;
    for (final c in weekCells) {
      final w = int.tryParse(c.text);
      if (w != null && w > maxWeek) maxWeek = w;
    }
    if (maxWeek < 10) continue;

    // 学期 id 用学年区间表示：
    //   秋季（calendarYear 是学年起始年）→ 2026-2027-1
    //   春季（calendarYear 是学年结束年）→ 2025-2026-2
    final idYear = idx == 1 ? calendarYear : calendarYear - 1;
    out.add(
      CalendarTerm(
        semesterId: '$idYear-${idYear + 1}-$idx',
        startDate: start,
        weeks: maxWeek,
      ),
    );
  }

  return out;
}

/// 取出所有「有实质文本」的内容流（过滤字体流）。
List<String> _contentStreams(Uint8List bytes) {
  final out = <String>[];
  final data = latin1.decode(bytes, allowInvalid: true);
  for (final m in RegExp(r'stream\r?\n').allMatches(data)) {
    final start = m.end;
    final end = data.indexOf('endstream', start);
    if (end < 0) continue;
    final raw = bytes.sublist(start, end);
    String decoded;
    try {
      decoded = latin1.decode(ZLibDecoder().convert(raw), allowInvalid: true);
    } catch (_) {
      continue;
    }
    // 字体流里 BT 只有 1 次，页面流有几百次
    if (RegExp('BT').allMatches(decoded).length > 50) out.add(decoded);
  }
  return out;
}

/// 从一页的内容流里取出所有 (x, y, 数字文本)。
List<({double x, double y, String text})> _textItems(String content) {
  final out = <({double x, double y, String text})>[];
  for (final m in RegExp(r'BT(.*?)ET', dotAll: true).allMatches(content)) {
    final block = m.group(1)!;
    final tm = RegExp(r'([\d.]+)\s+([\d.]+)\s+Tm').firstMatch(block);
    if (tm == null) continue;
    final x = double.tryParse(tm.group(1)!) ?? 0;
    final y = double.tryParse(tm.group(2)!) ?? 0;

    final buf = StringBuffer();
    for (final h in RegExp(r'<([0-9A-Fa-f]+)>\s*Tj').allMatches(block)) {
      final hex = h.group(1)!;
      for (var i = 0; i + 4 <= hex.length; i += 4) {
        final cid = int.tryParse(hex.substring(i, i + 4), radix: 16);
        if (cid == null) continue;
        final d = _digitCid[cid];
        if (d != null) buf.write(d);
      }
    }
    if (buf.isNotEmpty) out.add((x: x, y: y, text: buf.toString()));
  }
  return out;
}

/// PDF 里出现过的最大四位数年份（如 2026）。
///
/// 校历 PDF 标题和表格里都含年份，取最大值就是「最新的那个学年」。
int? _maxYear(List<({double x, double y, String text})> items) {
  // 范围收紧到 2020~2035：表格里还有 2040、2200 这类数字
  //（学时/教室编号），放宽会把它们误当成学年。
  final now = DateTime.now().year;
  var best = 0;
  for (final e in items) {
    if (e.text.length != 4) continue;
    final v = int.tryParse(e.text);
    if (v == null) continue;
    if (v < 2020 || v > 2035) continue;
    // 不能比当前年份早太多，否则是历史数据
    if (v < now - 3) continue;
    if (v > best) best = v;
  }
  return best == 0 ? null : best;
}

/// 把某一行（±10）内 x 相邻的块拼成一个数字。
String _joinAdjacent(
  List<({double x, double y, String text})> items,
  double y,
  double xLo,
  double xHi,
) {
  final seg =
      items
          .where((e) => (e.y - y).abs() < 10 && e.x > xLo && e.x < xHi)
          .toList()
        ..sort((a, b) => a.x.compareTo(b.x));
  if (seg.isEmpty) return '';

  final buf = StringBuffer(seg.first.text);
  var lastX = seg.first.x;
  for (var i = 1; i < seg.length; i++) {
    // x 间距 < 8 视为同一个数字的两部分（「31」拆成 3 和 1）
    if (seg[i].x - lastX < 8) {
      buf.write(seg[i].text);
      lastX = seg[i].x;
    } else {
      break;
    }
  }
  return buf.toString();
}

/// 用区间中点规则判断某行属于哪个月。
int? _monthFor(double y, List<({double x, double y, String text})> items) {
  final marks = <({double y, int month})>[];
  for (final e in items) {
    if (e.x > 60) continue;
    final v = int.tryParse(e.text);
    if (v == null || v < 1 || v > 12) continue;
    marks.add((y: e.y, month: v));
  }
  if (marks.isEmpty) return null;
  marks.sort((a, b) => a.y.compareTo(b.y));
  if (marks.length == 1) return marks.first.month;

  for (var i = 0; i < marks.length - 1; i++) {
    final mid = (marks[i].y + marks[i + 1].y) / 2;
    if (y < mid) return marks[i].month;
  }
  return marks.last.month;
}
