/// 日程提醒：解析 → 落库 → 排程。
///
/// 用户反馈「日程内容太空泛，什么时候提醒都没有」。
/// 根因是 ReminderService.buildSpecs 只处理课程和考试，自建日程
/// 根本不进提醒链路——建完就是死的。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/platform/platform_bridge.dart';
import 'package:gridnova_campus/sync/reminder_service.dart';
import 'package:gridnova_campus/ui/ai_command.dart';

void main() {
  group('AI 解析提醒', () {
    final now = DateTime(2026, 12, 8, 0, 40);
    AiCommand parse(String s) => AiCommand.parse(s, now: now);

    test('提前 30 分钟', () {
      final c = parse('明天早上11点去东八抽签，提前30分钟提醒');
      expect(c.remindBeforeMinutes, 30);
      expect(c.eventTitle, '抽签', reason: '提醒表达不能混进标题');
    });

    test('提前 1 小时', () {
      expect(parse('明天下午3点开会，提前1小时提醒').remindBeforeMinutes, 60);
    });

    test('提前 1 天', () {
      expect(parse('后天交作业，提前1天提醒').remindBeforeMinutes, 1440);
    });

    test('只说提醒不给数字 → 默认 15 分钟', () {
      expect(parse('明天下午3点开会，提醒我').remindBeforeMinutes, 15);
    });

    test('明确说不用提醒 → null', () {
      expect(parse('明天下午3点开会，不用提醒').remindBeforeMinutes, isNull);
    });

    test('没提提醒 → null', () {
      expect(parse('明天下午3点开班会').remindBeforeMinutes, isNull);
    });

    test('超长提前量被拒（>7 天）', () {
      expect(parse('明天下午3点开会，提前30天提醒').remindBeforeMinutes, isNull);
    });
  });

  group('排程产出日程提醒', () {
    late Repository repo;
    final now = DateTime(2026, 12, 8, 8, 0);
    // 2026-08-31 是周一，第 1 周 = 8/31 ~ 9/6，12/8 落在第 15 周。
    final semester = Semester(
      id: '2026-2027-1',
      name: '2026-2027学年第一学期',
      startDate: DateTime(2026, 8, 31),
      totalWeeks: 20,
    );

    setUp(() {
      repo = Repository(
        VaultDocument(
          semesters: [semester],
          settings: const AppSettings(activeSemesterId: '2026-2027-1'),
        ),
      );
    });

    List<ReminderSpec> build() => ReminderService.buildSpecs(
      repo: repo,
      semester: semester,
      now: now,
      beforeMinutes: 20,
      examBeforeMinutes: 30,
      notifyOnExamDay: true,
      quietHoursEnabled: false,
      quietStart: 23,
      quietEnd: 7,
    );

    test('带提醒的日程会进排程', () {
      repo.document.calendarEvents.add(
        CalendarEvent(
          id: 'e1',
          title: '抽签',
          startAt: DateTime(2026, 12, 9, 11),
          endAt: DateTime(2026, 12, 9, 12),
          location: '东八',
          remindBeforeMinutes: 30,
        ),
      );

      final specs = build();
      final ev = specs.where((s) => s.channel == 'event').toList();
      expect(ev.length, 1);
      expect(ev.single.triggerAt, DateTime(2026, 12, 9, 10, 30));
      expect(ev.single.title, contains('抽签'));
      expect(ev.single.body, contains('东八'));
      expect(ev.single.subText, '日程提醒');
    });

    test('不带提醒的日程不进排程', () {
      repo.document.calendarEvents.add(
        CalendarEvent(
          id: 'e2',
          title: '随便记一下',
          startAt: DateTime(2026, 12, 9, 11),
          endAt: DateTime(2026, 12, 9, 12),
        ),
      );
      expect(build().where((s) => s.channel == 'event'), isEmpty);
    });

    test('已过去的日程不再排程', () {
      repo.document.calendarEvents.add(
        CalendarEvent(
          id: 'e3',
          title: '昨天的事',
          startAt: DateTime(2026, 12, 7, 11),
          endAt: DateTime(2026, 12, 7, 12),
          remindBeforeMinutes: 15,
        ),
      );
      expect(build().where((s) => s.channel == 'event'), isEmpty);
    });

    test('免打扰时段内不排程', () {
      repo.document.calendarEvents.add(
        CalendarEvent(
          id: 'e4',
          title: '深夜的事',
          startAt: DateTime(2026, 12, 9, 2),
          endAt: DateTime(2026, 12, 9, 3),
          remindBeforeMinutes: 15,
        ),
      );
      final specs = ReminderService.buildSpecs(
        repo: repo,
        semester: semester,
        now: now,
        beforeMinutes: 20,
        examBeforeMinutes: 30,
        notifyOnExamDay: true,
        quietHoursEnabled: true,
        quietStart: 23,
        quietEnd: 7,
      );
      expect(specs.where((s) => s.channel == 'event'), isEmpty);
    });
  });

  group('落库', () {
    test('提醒值能进 JSON 并读回', () {
      final e = CalendarEvent(
        id: 'x',
        title: '抽签',
        startAt: DateTime(2026, 12, 9, 11),
        endAt: DateTime(2026, 12, 9, 12),
        remindBeforeMinutes: 30,
      );
      expect(e.toJson()['remindBeforeMinutes'], 30);
      expect(CalendarEvent.fromJson(e.toJson()).remindBeforeMinutes, 30);
    });

    test('0 是合法值（准时提醒），不能被当成关闭', () {
      final e = CalendarEvent(
        id: 'x',
        title: '准时',
        startAt: DateTime(2026, 12, 9, 11),
        endAt: DateTime(2026, 12, 9, 12),
        remindBeforeMinutes: 0,
      );
      expect(CalendarEvent.fromJson(e.toJson()).remindBeforeMinutes, 0);
    });

    test('老数据没有该字段时为 null', () {
      final e = CalendarEvent.fromJson({
        'id': 'x',
        'title': '旧日程',
        'startAt': '2026-12-09T11:00:00.000',
        'endAt': '2026-12-09T12:00:00.000',
      });
      expect(e.remindBeforeMinutes, isNull);
    });
  });
}
