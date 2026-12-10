/// 提醒链路的不变量测试。
///
/// 这些用例守的是「上线之后不会静默失效」——提醒这种东西，坏了不会
/// 报错，只是某天上课没响，用户过很久才发现。所以每条不变量都要钉死。
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/platform/platform_bridge.dart';
import 'package:gridnova_campus/sync/reminder_service.dart';

// 2026-08-31 是周一。第 1 周 = 8/31 ~ 9/6。
final _semester = Semester(
  id: '2026-2027-1',
  name: '2026-2027学年第一学期',
  startDate: DateTime(2026, 8, 31),
  totalWeeks: 20,
);

Repository _repo({
  List<Course> courses = const [],
  List<CourseSession> sessions = const [],
}) {
  return Repository(
    VaultDocument(
      semesters: [_semester],
      settings: const AppSettings(activeSemesterId: '2026-2027-1'),
      courses: courses,
      sessions: sessions,
    ),
  );
}

CourseSession _session({
  required int weekday,
  required int startSlot,
  int endSlot = 1,
  String courseId = 'c1',
}) {
  return CourseSession(
    id: 's-$weekday-$startSlot',
    courseId: courseId,
    semesterId: '2026-2027-1',
    weekday: weekday,
    startSlot: startSlot,
    endSlot: endSlot,
    weeks: const {},
  );
}

List<ReminderSpec> _specs(
  Repository repo, {
  required DateTime now,
  int beforeMinutes = 15,
  bool quiet = false,
  int quietStart = 23,
  int quietEnd = 7,
}) {
  return ReminderService.buildSpecs(
    repo: repo,
    semester: _semester,
    now: now,
    beforeMinutes: beforeMinutes,
    examBeforeMinutes: 30,
    notifyOnExamDay: false,
    quietHoursEnabled: quiet,
    quietStart: quietStart,
    quietEnd: quietEnd,
  );
}

void main() {
  group('时间窗口', () {
    test('所有 spec 的触发时刻都在未来 7 天内', () {
      final sessions = [
        for (var wd = 1; wd <= 5; wd++) _session(weekday: wd, startSlot: 1),
      ];
      final repo = _repo(
        courses: [
          const Course(id: 'c1', semesterId: '2026-2027-1', name: '测试课'),
        ],
        sessions: sessions,
      );

      final now = DateTime(2026, 8, 31, 7);
      final specs = _specs(repo, now: now);
      final until = now.add(const Duration(days: 7));

      for (final s in specs) {
        expect(s.triggerAt.isAfter(now), isTrue, reason: '不能排过去的时刻');
        expect(s.triggerAt.isBefore(until), isTrue, reason: '不能超出 7 天窗口');
      }
    });

    test('id 在同一批里唯一——重复 id 会互相覆盖', () {
      final sessions = [
        for (var wd = 1; wd <= 5; wd++) _session(weekday: wd, startSlot: wd),
      ];
      final repo = _repo(
        courses: [
          const Course(id: 'c1', semesterId: '2026-2027-1', name: '测试课'),
        ],
        sessions: sessions,
      );

      final specs = _specs(repo, now: DateTime(2026, 8, 31, 7));
      final ids = specs.map((s) => s.id).toList();
      expect(ids.toSet().length, ids.length, reason: 'id 必须唯一');
    });
  });

  group('免打扰', () {
    test('跨零点区间内的提醒被过滤', () {
      final repo = _repo(
        courses: [
          const Course(id: 'c1', semesterId: '2026-2027-1', name: '测试课'),
        ],
        sessions: [_session(weekday: 1, startSlot: 1)],
      );

      // 第 1 节 08:00，提前 60 分钟 → 07:00，落在 [23, 08) 内
      final specs = _specs(
        repo,
        now: DateTime(2026, 8, 31, 0),
        beforeMinutes: 60,
        quiet: true,
        quietStart: 23,
        quietEnd: 8,
      );

      expect(
        specs.where((s) => s.triggerAt.hour == 7),
        isEmpty,
        reason: '07:00 在免打扰区间内，不该排',
      );
    });
  });

  group('通知内容', () {
    test('标题必须带课程名', () {
      final repo = _repo(
        courses: [
          const Course(id: 'c1', semesterId: '2026-2027-1', name: '高等数学'),
        ],
        sessions: [_session(weekday: 1, startSlot: 1)],
      );

      final specs = _specs(repo, now: DateTime(2026, 8, 31, 7));
      expect(specs, isNotEmpty);
      expect(specs.first.title, contains('高等数学'));
    });

    test('正文带教室——用户要知道去哪', () {
      final repo = _repo(
        courses: [
          const Course(id: 'c1', semesterId: '2026-2027-1', name: '测试课'),
        ],
        sessions: [
          CourseSession(
            id: 's1',
            courseId: 'c1',
            semesterId: '2026-2027-1',
            weekday: 1,
            startSlot: 1,
            endSlot: 1,
            weeks: const {},
            location: '东2408',
          ),
        ],
      );

      final specs = _specs(repo, now: DateTime(2026, 8, 31, 7));
      expect(specs, isNotEmpty);
      expect(specs.first.body, contains('东2408'));
    });
  });
}
