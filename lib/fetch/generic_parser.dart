/// 通用表格识别与解析。
///
/// 老教务（矩阵 / ColdFusion）这类系统没有稳定的接口，页面结构随模块变化。
/// 策略是：不预设路径，而是把页面上所有表格拿出来，按表头关键词判断它是什么，
/// 再用对应的解析器抽取。识别不出来就跳过并记录原因，不猜。
library;

import 'package:html/dom.dart' as dom;

import '../data/models.dart';
import 'parsers.dart';

/// 表格用途。
enum TableKind { timetable, grades, exams, unknown }

class GenericTableParser {
  const GenericTableParser._();

  /// 判断表格类型。依据表头出现的特征词计数。
  static TableKind classify(HtmlTable table) {
    final text = table.rows
        .take(3)
        .expand((r) => r.whereType<String>())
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

    // 成绩和考试都含"课程"，优先级由分数决定。
    if (examScore >= 3 && examScore > gradeScore) return TableKind.exams;
    if (gradeScore >= 3) return TableKind.grades;
    if (timetableScore >= 4) return TableKind.timetable;
    return TableKind.unknown;
  }

  /// 解析课表网格。返回 (课程, 时段)。
  static (List<Course>, List<CourseSession>) parseTimetable(
    HtmlTable table,
    String semesterId,
    Provenance province,
  ) {
    final courses = <String, Course>{};
    final sessions = <CourseSession>[];

    // 找表头行。
    var headRow = -1;
    for (var r = 0; r < table.rowCount && r < 5; r++) {
      final joined = table.rows[r].whereType<String>().join(' ');
      if (joined.contains('星期') || joined.contains('周一')) {
        headRow = r;
        break;
      }
    }
    if (headRow < 0) return (const <Course>[], const <CourseSession>[]);

    final head = table.rows[headRow];
    final weekdayOfCol = <int, int>{};
    for (var c = 0; c < head.length; c++) {
      final wd = _weekday(head[c] ?? '');
      if (wd != null) weekdayOfCol[c] = wd;
    }
    if (weekdayOfCol.isEmpty) {
      return (const <Course>[], const <CourseSession>[]);
    }

    for (var r = headRow + 1; r < table.rowCount; r++) {
      final row = table.rows[r];
      final slotRange = parseSlots(row.isNotEmpty ? (row.first ?? '') : '');
      for (final entry in weekdayOfCol.entries) {
        final c = entry.key;
        if (c >= row.length) continue;
        final text = normalizeText(row[c] ?? '');
        if (text.isEmpty) continue;
        // 网格里的课程信息通常用换行分隔。
        final cell = _parseCellText(text);
        if (cell == null) continue;

        final courseId =
            'mx-${stableId([semesterId, cell.name, cell.teacher ?? ''])}';
        courses.putIfAbsent(
          courseId,
          () => Course(
            id: courseId,
            semesterId: semesterId,
            name: cell.name,
            teacher: cell.teacher,
            provenance: province,
          ),
        );
        sessions.add(
          CourseSession(
            id: 'mxs-${stableId([courseId, '${entry.value}', '${slotRange?.$1 ?? 1}', '${slotRange?.$2 ?? 1}', WeekCodec.encode(cell.weeks)])}',
            courseId: courseId,
            semesterId: semesterId,
            weekday: entry.value,
            startSlot: slotRange?.$1 ?? 1,
            endSlot: slotRange?.$2 ?? 1,
            weeks: cell.weeks.isEmpty ? {1} : cell.weeks,
            location: cell.location,
            teacher: cell.teacher,
            provenance: province,
          ),
        );
      }
    }

    return (courses.values.toList(), sessions);
  }

  /// 解析成绩表。
  static List<GradeRecord> parseGrades(
    HtmlTable table,
    String semesterId,
    Provenance province,
  ) {
    final out = <GradeRecord>[];
    final headIdx = _headerRowIndexOf(table, ['课程', '成绩']);
    if (headIdx < 0) return out;

    final head = table.rows[headIdx].map((e) => e ?? '').toList();
    int col(List<String> keys) {
      for (final k in keys) {
        final i = head.indexWhere((h) => h.contains(k));
        if (i >= 0) return i;
      }
      return -1;
    }

    final cName = col(['课程名称', '课程名', '课程']);
    final cCode = col(['课程代码', '课程号', '课程编号']);
    final cCredit = col(['学分']);
    final cScore = col(['成绩', '分数']);
    final cPoint = col(['绩点']);
    final cType = col(['课程性质', '性质', '类别']);
    final cExam = col(['考试性质', '考核方式', '考核']);
    if (cName < 0 || cScore < 0) return out;

    for (var r = headIdx + 1; r < table.rowCount; r++) {
      final row = table.rows[r];
      String? cell(int i) => (i >= 0 && i < row.length) ? row[i] : null;
      final name = normalizeText(cell(cName) ?? '');
      if (name.isEmpty || name.contains('课程名')) continue;
      final scoreText = normalizeText(cell(cScore) ?? '');
      if (scoreText.isEmpty) continue;

      out.add(
        GradeRecord(
          id: 'mxg-${stableId([semesterId, name])}',
          semesterId: semesterId,
          courseName: name,
          courseCode: cell(cCode),
          credit: parseDouble(cell(cCredit)),
          score: parseDouble(scoreText),
          scoreText: scoreText,
          gradePoint: parseDouble(cell(cPoint)),
          courseType: cell(cType),
          examType: cell(cExam),
          provenance: province,
        ),
      );
    }
    return out;
  }

  /// 解析考试安排表。
  static List<ExamRecord> parseExams(
    HtmlTable table,
    String semesterId,
    Provenance province,
  ) {
    final out = <ExamRecord>[];
    final headIdx = _headerRowIndexOf(table, ['课程']);
    if (headIdx < 0) return out;

    final head = table.rows[headIdx].map((e) => e ?? '').toList();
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

    for (var r = headIdx + 1; r < table.rowCount; r++) {
      final row = table.rows[r];
      String? cell(int i) => (i >= 0 && i < row.length) ? row[i] : null;
      final name = normalizeText(cell(cName) ?? '');
      if (name.isEmpty || name.contains('课程')) continue;
      final timeText = normalizeText(cell(cTime) ?? '');
      final parsed = _splitExamTime(timeText);
      out.add(
        ExamRecord(
          id: 'mxe-${stableId([semesterId, name])}',
          semesterId: semesterId,
          courseName: name,
          examDate: parsed.$1,
          startTime: parsed.$2,
          endTime: parsed.$3,
          location: cell(cLoc),
          seatNo: cell(cSeat),
          provenance: province,
        ),
      );
    }
    return out;
  }

  /// 从一组页面里扫出所有可解析的数据。
  static GenericScan scanPage(
    dom.Document doc,
    String semesterId,
    Provenance province,
  ) {
    final courses = <Course>[];
    final sessions = <CourseSession>[];
    final grades = <GradeRecord>[];
    final exams = <ExamRecord>[];
    final kinds = <TableKind>[];

    for (final table in HtmlTable.parseAll(doc)) {
      final kind = classify(table);
      if (kind == TableKind.unknown) continue;
      kinds.add(kind);
      switch (kind) {
        case TableKind.timetable:
          final r = parseTimetable(table, semesterId, province);
          courses.addAll(r.$1);
          sessions.addAll(r.$2);
          break;
        case TableKind.grades:
          grades.addAll(parseGrades(table, semesterId, province));
          break;
        case TableKind.exams:
          exams.addAll(parseExams(table, semesterId, province));
          break;
        case TableKind.unknown:
          break;
      }
    }

    return GenericScan(
      courses: courses,
      sessions: sessions,
      grades: grades,
      exams: exams,
      detectedKinds: kinds,
    );
  }

  static int _headerRowIndexOf(HtmlTable table, List<String> keys) {
    for (var r = 0; r < table.rowCount && r < 8; r++) {
      final joined = table.rows[r].whereType<String>().join(' ');
      if (keys.every(joined.contains)) return r;
    }
    return -1;
  }

  static int? _weekday(String text) {
    final t = text.replaceAll(' ', '');
    const map = {
      '一': 1,
      '二': 2,
      '三': 3,
      '四': 4,
      '五': 5,
      '六': 6,
      '日': 7,
      '天': 7,
    };
    for (final e in map.entries) {
      if (t.contains('星期${e.key}') || t.contains('周${e.key}')) return e.value;
    }
    return null;
  }

  static _CellInfo? _parseCellText(String text) {
    final lines = text
        .split(RegExp(r'[\n\r]+|(?<=\S)\s{2,}'))
        .map(normalizeText)
        .where((e) => e.isNotEmpty)
        .toList();
    if (lines.isEmpty) return null;

    final name = lines.first;
    if (name.contains('星期') || name.contains('节次')) return null;

    String? teacher;
    String? location;
    Set<int> weeks = {};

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

    return _CellInfo(
      name: name,
      teacher: teacher,
      location: location,
      weeks: weeks,
    );
  }

  static (DateTime?, String?, String?) _splitExamTime(String text) {
    if (text.isEmpty) return (null, null, null);
    final t = text
        .replaceAll('年', '-')
        .replaceAll('月', '-')
        .replaceAll('日', ' ');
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
}

class _CellInfo {
  _CellInfo({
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

/// 一次通用扫描的结果。
class GenericScan {
  GenericScan({
    required this.courses,
    required this.sessions,
    required this.grades,
    required this.exams,
    required this.detectedKinds,
  });

  final List<Course> courses;
  final List<CourseSession> sessions;
  final List<GradeRecord> grades;
  final List<ExamRecord> exams;
  final List<TableKind> detectedKinds;

  bool get isEmpty => courses.isEmpty && grades.isEmpty && exams.isEmpty;
}
