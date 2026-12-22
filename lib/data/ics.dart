/// iCalendar（.ics）编解码。
///
/// ## 为什么选 .ics
///
/// RFC 5545 是唯一被所有日历应用认的标准格式——Apple 日历、Google 日历、
/// Outlook、Thunderbird 都能直接导入。国内外几个高校课表导出项目
/// （西交、电子科大、台南一中）也都选它，而不是各自造格式。
///
/// ## 关键设计：把「周次规则」展开成具体日期
///
/// 课表事实只有三样：星期 + 节次 + 教学周。而日历要的是「某个具体
/// 时刻的一件事」。
///
/// 这里选择**展开**：每门课在每个上课周生成一条独立的 VEVENT，而不是
/// 用 RRULE 表达重复。原因：
///
///   * 课表的周次常常不连续（1-8 周、10-16 周），RRULE 表达不了；
///   * 一条课的周次集合可能和另一条课重叠，用 RRULE + EXDATE 很容易算错；
///   * 展开后每条事件有稳定 UID，重复导入时能按 UID 增量更新，
///     不会产生一堆重复日程。
///
/// 代价是文件大一些（一学期约 200 条事件），但 .ics 本来就不追求小。
library;

import '../data/models.dart';
import '../core/campus_time.dart';

/// 一条待导出的课程事件。
class IcsEvent {
  const IcsEvent({
    required this.uid,
    required this.summary,
    required this.start,
    required this.end,
    this.location,
    this.description,
  });

  final String uid;
  final String summary;
  final DateTime start;
  final DateTime end;
  final String? location;
  final String? description;
}

/// 把课表展开成事件列表。
///
/// [courses] 按 id 索引，[sessions] 是本学期的全部时段。
List<IcsEvent> expandTimetable({
  required Semester semester,
  required Schedule schedule,
  required Map<String, Course> courses,
  required List<CourseSession> sessions,
}) {
  final out = <IcsEvent>[];
  final seen = <String>{};

  for (final s in sessions) {
    final course = courses[s.courseId];
    if (course == null) continue;

    // 空周次集合 = 每周都有（自定义课程的语义）。
    final weeks =
        s.weeks.isEmpty
              ? List<int>.generate(semester.totalWeeks, (i) => i + 1)
              : s.weeks.toList()
          ..sort();

    for (final w in weeks) {
      if (w < 1 || w > semester.totalWeeks) continue;

      final day = semester.dateOf(w, s.weekday);
      final startSlot = schedule.slotAt(s.startSlot);
      final endSlot = schedule.slotAt(s.endSlot);

      final start = DateTime(
        day.year,
        day.month,
        day.day,
        startSlot.startTime.hour,
        startSlot.startTime.minute,
      );
      final end = DateTime(
        day.year,
        day.month,
        day.day,
        endSlot.endTime.hour,
        endSlot.endTime.minute,
      );

      // UID 由「课程 + 日期 + 节次」拼成，同一节课每次导出都一样，
      // 重复导入时日历会按 UID 覆盖而不是新增。
      final uid =
          '${course.id}-${s.weekday}-${s.startSlot}-${s.endSlot}-'
          '${day.year}${day.month.toString().padLeft(2, '0')}'
          '${day.day.toString().padLeft(2, '0')}@gridnova.local';
      if (!seen.add(uid)) continue;

      out.add(
        IcsEvent(
          uid: uid,
          summary: course.name,
          start: start,
          end: end,
          location: s.location,
          description: [
            if (course.teacher != null) '教师：${course.teacher}',
            if (s.location != null) '地点：${s.location}',
            '第 $w 周 · 第 ${s.startSlot}-${s.endSlot} 节',
          ].join('\n'),
        ),
      );
    }
  }

  out.sort((a, b) => a.start.compareTo(b.start));
  return out;
}

/// 生成 .ics 文本。
String buildIcs({
  required List<IcsEvent> events,
  required String calendarName,
}) {
  final b = StringBuffer();
  b.writeln('BEGIN:VCALENDAR');
  b.writeln('VERSION:2.0');
  b.writeln('PRODID:-//GridNova-Campus//格新校园//CN');
  b.writeln('CALSCALE:GREGORIAN');
  b.writeln('METHOD:PUBLISH');
  b.writeln('X-WR-CALNAME:${_escape(calendarName)}');
  // 中国标准时间，无夏令时
  b.writeln('X-WR-TIMEZONE:Asia/Shanghai');

  final stamp = _utcNow();
  for (final e in events) {
    b.writeln('BEGIN:VEVENT');
    b.writeln('UID:${e.uid}');
    b.writeln('DTSTAMP:$stamp');
    b.writeln('DTSTART;TZID=Asia/Shanghai:${_local(e.start)}');
    b.writeln('DTEND;TZID=Asia/Shanghai:${_local(e.end)}');
    b.writeln('SUMMARY:${_escape(e.summary)}');
    if (e.location != null && e.location!.isNotEmpty) {
      b.writeln('LOCATION:${_escape(e.location!)}');
    }
    if (e.description != null && e.description!.isNotEmpty) {
      b.writeln('DESCRIPTION:${_escape(e.description!)}');
    }
    b.writeln('END:VEVENT');
  }

  b.writeln('END:VCALENDAR');
  return b.toString();
}

/// 解析 .ics，返回其中的事件。
///
/// 只认 VEVENT 里的 DTSTART / DTEND / SUMMARY / LOCATION / DESCRIPTION /
/// UID。够用来导回我们自己的导出文件，也能吃下别的工具导出的课表。
List<IcsEvent> parseIcs(String text) {
  final events = <IcsEvent>[];

  // 展开折行：RFC 5545 规定长行在 75 字节处折行，续行以空格或 tab 开头。
  final lines = <String>[];
  for (final raw in text.split(RegExp(r'\r?\n'))) {
    if (raw.isNotEmpty &&
        (raw[0] == ' ' || raw[0] == '\t') &&
        lines.isNotEmpty) {
      lines[lines.length - 1] += raw.substring(1);
    } else {
      lines.add(raw);
    }
  }

  var inEvent = false;
  var uid = '';
  var summary = '';
  String? location;
  String? description;
  DateTime? start;
  DateTime? end;

  void reset() {
    uid = '';
    summary = '';
    location = null;
    description = null;
    start = null;
    end = null;
  }

  for (final line in lines) {
    final s = line.trim();
    if (s == 'BEGIN:VEVENT') {
      inEvent = true;
      reset();
      continue;
    }
    if (s == 'END:VEVENT') {
      if (inEvent && summary.isNotEmpty && start != null) {
        events.add(
          IcsEvent(
            uid: uid.isEmpty
                ? '${summary.hashCode}-${start!.millisecondsSinceEpoch}'
                : uid,
            summary: summary,
            start: start!,
            end: end ?? start!.add(const Duration(hours: 1)),
            location: location,
            description: description,
          ),
        );
      }
      inEvent = false;
      continue;
    }
    if (!inEvent) continue;

    final colon = s.indexOf(':');
    if (colon < 0) continue;
    final key = s.substring(0, colon);
    final value = s.substring(colon + 1);

    if (key.startsWith('DTSTART')) {
      start = _parseIcsDate(value);
    } else if (key.startsWith('DTEND')) {
      end = _parseIcsDate(value);
    } else if (key == 'SUMMARY') {
      summary = _unescape(value);
    } else if (key == 'LOCATION') {
      location = _unescape(value);
    } else if (key == 'DESCRIPTION') {
      description = _unescape(value);
    } else if (key == 'UID') {
      uid = value.trim();
    }
  }

  return events;
}

// ── 内部工具 ──────────────────────────────────────────────

String _utcNow() {
  final n = DateTime.now().toUtc();
  return '${n.year.toString().padLeft(4, '0')}'
      '${n.month.toString().padLeft(2, '0')}'
      '${n.day.toString().padLeft(2, '0')}T'
      '${n.hour.toString().padLeft(2, '0')}'
      '${n.minute.toString().padLeft(2, '0')}'
      '${n.second.toString().padLeft(2, '0')}Z';
}

String _local(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.day.toString().padLeft(2, '0')}T'
    '${d.hour.toString().padLeft(2, '0')}'
    '${d.minute.toString().padLeft(2, '0')}'
    '${d.second.toString().padLeft(2, '0')}';

DateTime? _parseIcsDate(String raw) {
  final s = raw.trim();
  // 形如 20261207T080000 或 20261207T080000Z
  final m = RegExp(
    r'^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})(Z?)$',
  ).firstMatch(s);
  if (m == null) {
    // 只有日期：20261207
    final d = RegExp(r'^(\d{4})(\d{2})(\d{2})$').firstMatch(s);
    if (d == null) return null;
    return DateTime(
      int.parse(d.group(1)!),
      int.parse(d.group(2)!),
      int.parse(d.group(3)!),
    );
  }
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final d = int.parse(m.group(3)!);
  final h = int.parse(m.group(4)!);
  final mi = int.parse(m.group(5)!);
  final sec = int.parse(m.group(6)!);

  // Z 结尾是 UTC。必须用 DateTime.utc 构造——用 DateTime(...) 会
  // 按本地时区解释，再 toLocal() 是空操作，时间就整体偏了时区差。
  if (m.group(7) == 'Z') {
    return DateTime.utc(y, mo, d, h, mi, sec).toLocal();
  }
  return DateTime(y, mo, d, h, mi, sec);
}

/// ICS 文本转义：反斜杠、分号、逗号、换行。
String _escape(String s) => s
    .replaceAll('\\', '\\\\')
    .replaceAll(';', '\\;')
    .replaceAll(',', '\\,')
    .replaceAll('\n', '\\n');

String _unescape(String s) => s
    .replaceAll('\\n', '\n')
    .replaceAll('\\N', '\n')
    .replaceAll('\\,', ',')
    .replaceAll('\\;', ';')
    .replaceAll('\\\\', '\\');

// ── 导入：把 .ics 事件还原成课程 ──────────────────────────

/// 从 .ics 还原出来的一门课（还没写进库）。
class ImportedCourse {
  const ImportedCourse({
    required this.name,
    required this.weekday,
    required this.startSlot,
    required this.endSlot,
    required this.weeks,
    this.teacher,
    this.location,
  });

  final String name;
  final int weekday;
  final int startSlot;
  final int endSlot;
  final Set<int> weeks;
  final String? teacher;
  final String? location;
}

/// 把事件按「课程名 + 星期 + 起止节次」合并成课程。
///
/// .ics 里一节课被展开成 N 条事件（每个上课周一条），导入时要收回去。
/// 收不回去的（时间对不上任何节次、日期不在本学期）跳过并记录原因。
({List<ImportedCourse> courses, List<String> skipped}) groupIcsIntoCourses({
  required List<IcsEvent> events,
  required Semester semester,
  required Schedule schedule,
}) {
  final groups = <String, _Group>{};
  final skipped = <String>[];

  for (final e in events) {
    final week = semester.weekOf(e.start);
    if (week < 1 || week > semester.totalWeeks) {
      skipped.add('${e.summary}（${e.start.month}/${e.start.day} 不在本学期）');
      continue;
    }

    final startSlot = _slotOf(e.start, schedule);
    final endSlot = _slotOf(e.end, schedule, isEnd: true) ?? startSlot;
    if (startSlot == null) {
      skipped.add('${e.summary}（${_hhmm(e.start)} 对不上任何节次）');
      continue;
    }

    final key = '${e.summary}|${e.start.weekday}|$startSlot|$endSlot';
    final g = groups.putIfAbsent(
      key,
      () => _Group(
        name: e.summary,
        weekday: e.start.weekday,
        startSlot: startSlot,
        endSlot: endSlot ?? startSlot,
        location: e.location,
        description: e.description,
      ),
    );
    g.weeks.add(week);
  }

  return (
    courses: groups.values.map((g) => g.toCourse()).toList(),
    skipped: skipped,
  );
}

class _Group {
  _Group({
    required this.name,
    required this.weekday,
    required this.startSlot,
    required this.endSlot,
    this.location,
    this.description,
  });

  final String name;
  final int weekday;
  final int startSlot;
  final int endSlot;
  final Set<int> weeks = {};
  final String? location;
  final String? description;

  ImportedCourse toCourse() {
    // 从 DESCRIPTION 里捞教师：「教师：张三」
    String? teacher;
    final d = description;
    if (d != null) {
      for (final line in d.split('\n')) {
        if (line.startsWith('教师：')) {
          teacher = line.substring(3).trim();
          break;
        }
      }
    }
    return ImportedCourse(
      name: name,
      weekday: weekday,
      startSlot: startSlot,
      endSlot: endSlot,
      weeks: weeks,
      teacher: teacher,
      location: location,
    );
  }
}

/// 时刻 → 节次。容差 10 分钟，容忍别的工具导出的时间有几分钟偏差。
int? _slotOf(DateTime t, Schedule schedule, {bool isEnd = false}) {
  final minutes = t.hour * 60 + t.minute;
  int? best;
  var bestDiff = 11;
  for (var i = 1; i <= schedule.slotCount; i++) {
    final s = schedule.slotAt(i);
    final ref = isEnd ? s.endTime : s.startTime;
    final diff = (ref.hour * 60 + ref.minute - minutes).abs();
    if (diff < bestDiff) {
      bestDiff = diff;
      best = i;
    }
  }
  return best;
}

String _hhmm(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
