/// iCalendar 编解码测试。
///
/// .ics 是外部格式，字段名、折行、转义规则都不能凭感觉——错一个字节
/// 别的日历就导不进去。这里钉住格式细节，也验证「导出再导入」能闭环。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/core/campus_time.dart';
import 'package:gridnova_campus/data/ics.dart';
import 'package:gridnova_campus/data/models.dart';

void main() {
  // 2026-08-31 周一，和真实学期一致。
  final start = DateTime(2026, 8, 31);
  final sem = Semester(
    id: '2026-2027-1',
    name: '2026-2027学年第一学期',
    startDate: start,
    totalWeeks: 20,
  );
  final schedule = Schedule.defaults;

  group('生成 .ics', () {
    test('基本结构完整', () {
      final text = buildIcs(
        events: [
          IcsEvent(
            uid: 'u1',
            summary: '高等数学',
            start: DateTime(2026, 9, 7, 8, 0),
            end: DateTime(2026, 9, 7, 9, 40),
            location: '东2408',
          ),
        ],
        calendarName: '测试课表',
      );

      expect(text, contains('BEGIN:VCALENDAR'));
      expect(text, contains('VERSION:2.0'));
      expect(text, contains('PRODID:'));
      expect(text, contains('BEGIN:VEVENT'));
      expect(text, contains('END:VEVENT'));
      expect(text, contains('END:VCALENDAR'));
      expect(text, contains('SUMMARY:高等数学'));
      expect(text, contains('LOCATION:东2408'));
      // 本地时间带 TZID，不带 Z
      expect(text, contains('DTSTART;TZID=Asia/Shanghai:20260907T080000'));
      expect(text, contains('DTEND;TZID=Asia/Shanghai:20260907T094000'));
    });

    test('逗号分号换行被转义', () {
      final text = buildIcs(
        events: [
          IcsEvent(
            uid: 'u1',
            summary: '课A,课B;课C',
            start: DateTime(2026, 9, 7, 8, 0),
            end: DateTime(2026, 9, 7, 9, 0),
            description: '第一行\n第二行',
          ),
        ],
        calendarName: 'x',
      );

      // 不转义的话 ICS 解析器会把逗号当分隔符，标题被截断。
      expect(text, contains(r'SUMMARY:课A\,课B\;课C'));
      expect(text, contains(r'第一行\n第二行'));
    });
  });

  group('解析 .ics', () {
    test('解析自己生成的文件能还原', () {
      final original = [
        IcsEvent(
          uid: 'u1',
          summary: '高等数学',
          start: DateTime(2026, 9, 7, 8, 0),
          end: DateTime(2026, 9, 7, 9, 40),
          location: '东2408',
        ),
        IcsEvent(
          uid: 'u2',
          summary: '线性代数',
          start: DateTime(2026, 9, 8, 10, 0),
          end: DateTime(2026, 9, 8, 11, 40),
        ),
      ];
      final text = buildIcs(events: original, calendarName: 'x');
      final parsed = parseIcs(text);

      expect(parsed.length, 2);
      expect(parsed[0].summary, '高等数学');
      expect(parsed[0].start, DateTime(2026, 9, 7, 8, 0));
      expect(parsed[0].end, DateTime(2026, 9, 7, 9, 40));
      expect(parsed[0].location, '东2408');
      expect(parsed[1].summary, '线性代数');
    });

    test('折行（RFC 5545 续行）能拼回去', () {
      // 长标题在 75 字节处被折成两行，续行以空格开头。
      const text =
          'BEGIN:VCALENDAR\r\n'
          'BEGIN:VEVENT\r\n'
          'UID:u1\r\n'
          'SUMMARY:这是一个非常非常长的课程名称会被折行处理\r\n'
          ' 后半截\r\n'
          'DTSTART:20260907T080000\r\n'
          'DTEND:20260907T094000\r\n'
          'END:VEVENT\r\n'
          'END:VCALENDAR\r\n';

      final parsed = parseIcs(text);
      expect(parsed.length, 1);
      expect(parsed[0].summary, '这是一个非常非常长的课程名称会被折行处理后半截');
    });

    test('Z 结尾的 UTC 时间转成本地', () {
      const text =
          'BEGIN:VCALENDAR\r\n'
          'BEGIN:VEVENT\r\n'
          'SUMMARY:x\r\n'
          'DTSTART:20260907T000000Z\r\n'
          'END:VEVENT\r\n'
          'END:VCALENDAR\r\n';

      final parsed = parseIcs(text);
      expect(parsed.length, 1);
      // UTC 0 点 → 本地时间（东八区是 8 点）
      expect(parsed[0].start.toUtc().hour, 0);
    });

    test('缺 DTEND 时默认一小时', () {
      const text =
          'BEGIN:VCALENDAR\r\n'
          'BEGIN:VEVENT\r\n'
          'SUMMARY:x\r\n'
          'DTSTART:20260907T080000\r\n'
          'END:VEVENT\r\n'
          'END:VCALENDAR\r\n';

      final parsed = parseIcs(text);
      expect(
        parsed[0].end.difference(parsed[0].start),
        const Duration(hours: 1),
      );
    });

    test('没有 SUMMARY 的事件被丢弃', () {
      const text =
          'BEGIN:VCALENDAR\r\n'
          'BEGIN:VEVENT\r\n'
          'DTSTART:20260907T080000\r\n'
          'END:VEVENT\r\n'
          'END:VCALENDAR\r\n';

      expect(parseIcs(text), isEmpty);
    });

    test('空文件不崩', () {
      expect(parseIcs(''), isEmpty);
      expect(parseIcs('随便什么内容'), isEmpty);
    });
  });

  group('导出 → 导入闭环', () {
    test('课程展开成事件再收回成课程', () {
      const course = Course(
        id: 'c1',
        semesterId: '2026-2027-1',
        name: '高等数学',
        teacher: '张老师',
      );
      final session = CourseSession(
        id: 's1',
        courseId: 'c1',
        semesterId: '2026-2027-1',
        weekday: 1, // 周一
        startSlot: 1,
        endSlot: 2,
        weeks: {2, 3, 4}, // 第 2-4 周
        location: '东2408',
      );

      final events = expandTimetable(
        semester: sem,
        schedule: schedule,
        courses: {'c1': course},
        sessions: [session],
      );

      // 3 个周次 → 3 条事件
      expect(events.length, 3);
      expect(events.every((e) => e.summary == '高等数学'), isTrue);
      // 第 2 周周一是 9 月 7 日
      expect(events[0].start, DateTime(2026, 9, 7, 8, 0));

      final text = buildIcs(events: events, calendarName: 'x');
      final parsed = parseIcs(text);
      expect(parsed.length, 3);

      final result = groupIcsIntoCourses(
        events: parsed,
        semester: sem,
        schedule: schedule,
      );

      expect(result.courses.length, 1, reason: '3 条事件应合并回 1 门课');
      final back = result.courses.first;
      expect(back.name, '高等数学');
      expect(back.weekday, 1);
      expect(back.startSlot, 1);
      expect(back.endSlot, 2);
      expect(back.weeks, {2, 3, 4});
      expect(back.location, '东2408');
      expect(back.teacher, '张老师');
    });

    test('UID 稳定：同样的课导出两次结果一致', () {
      const course = Course(id: 'c1', semesterId: 's', name: 'x');
      final session = CourseSession(
        id: 's1',
        courseId: 'c1',
        semesterId: '2026-2027-1',
        weekday: 1,
        startSlot: 1,
        endSlot: 2,
        weeks: {2},
      );

      final a = expandTimetable(
        semester: sem,
        schedule: schedule,
        courses: {'c1': course},
        sessions: [session],
      );
      final b = expandTimetable(
        semester: sem,
        schedule: schedule,
        courses: {'c1': course},
        sessions: [session],
      );

      // UID 一致，重复导入时日历按 UID 覆盖而不是新增。
      expect(a[0].uid, b[0].uid);
    });

    test('不在本学期的事件被跳过并记录原因', () {
      final events = [
        IcsEvent(
          uid: 'u1',
          summary: '很老的课',
          start: DateTime(2025, 3, 3, 8, 0),
          end: DateTime(2025, 3, 3, 9, 0),
        ),
      ];

      final result = groupIcsIntoCourses(
        events: events,
        semester: sem,
        schedule: schedule,
      );

      expect(result.courses, isEmpty);
      expect(result.skipped.length, 1);
      expect(result.skipped.first, contains('不在本学期'));
    });

    test('时间对不上任何节次的事件被跳过', () {
      final events = [
        IcsEvent(
          uid: 'u1',
          summary: '凌晨的课',
          // 2026-09-07 是第 2 周周一，但 03:00 不在任何节次上
          start: DateTime(2026, 9, 7, 3, 0),
          end: DateTime(2026, 9, 7, 3, 30),
        ),
      ];

      final result = groupIcsIntoCourses(
        events: events,
        semester: sem,
        schedule: schedule,
      );

      expect(result.courses, isEmpty);
      expect(result.skipped.first, contains('对不上任何节次'));
    });
  });
}
