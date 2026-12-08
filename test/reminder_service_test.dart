/// 提醒调度的纯计算测试。
///
/// 提醒是「等到某个时刻才发生」的功能：算错了不会崩、不会报错，
/// 只是那条通知永远不来，或者来早了/来晚了。
///
/// 真机实测过整条链路（见 v4.3.0 发布说明），但真机只能验证
/// 「现在这批数据算得对」，没法覆盖跨周、免打扰、边界这些分支。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/platform/platform_bridge.dart';
import 'package:gridnova_campus/sync/reminder_service.dart';

void main() {
  // 2026-08-31 是周一。第 1 周 = 8/31 ~ 9/6。
  final semester = Semester(
    id: '2026-2027-1',
    name: '2026-2027学年第一学期',
    startDate: DateTime(2026, 8, 31),
    totalWeeks: 20,
  );

  Repository buildRepo({
    List<CourseSession> sessions = const [],
    List<Course> courses = const [],
    List<ExamRecord> exams = const [],
  }) {
    return Repository(
      VaultDocument(
        semesters: [semester],
        settings: const AppSettings(activeSemesterId: '2026-2027-1'),
        courses: courses,
        sessions: sessions,
        exams: exams,
      ),
    );
  }

  CourseSession session({
    required int weekday,
    required int startSlot,
    required int endSlot,
    Set<int>? weeks,
    String? location,
    String courseId = 'c1',
  }) => CourseSession(
    id: 's-$weekday-$startSlot',
    courseId: courseId,
    semesterId: '2026-2027-1',
    weekday: weekday,
    startSlot: startSlot,
    endSlot: endSlot,
    weeks: weeks ?? const {},
    location: location,
  );

  List<ReminderSpec> specsFor(
    Repository repo, {
    required DateTime now,
    int beforeMinutes = 20,
    bool quietHoursEnabled = false,
    int quietStart = 23,
    int quietEnd = 7,
    bool notifyOnExamDay = false,
    int examBeforeMinutes = 60,
  }) => ReminderService.buildSpecs(
    repo: repo,
    semester: semester,
    now: now,
    beforeMinutes: beforeMinutes,
    examBeforeMinutes: examBeforeMinutes,
    notifyOnExamDay: notifyOnExamDay,
    quietHoursEnabled: quietHoursEnabled,
    quietStart: quietStart,
    quietEnd: quietEnd,
  );

  // 第 2 周周一 08:00 有课；now 设在第 1 周周五
  final week1Friday = DateTime(2026, 9, 4, 12, 0);

  group('上课提醒时间换算', () {
    test('触发时刻 = 上课时刻 - 提前量', () {
      final repo = buildRepo(
        courses: [
          const Course(id: 'c1', semesterId: '2026-2027-1', name: '高等数学'),
        ],
        sessions: [
          session(weekday: 1, startSlot: 1, endSlot: 2, weeks: {2}),
        ],
      );

      final specs = specsFor(repo, now: week1Friday, beforeMinutes: 20);
      expect(specs.length, 1);

      // 第 2 周周一 = 9/7，第 1 节 08:00 → 提前 20 分钟 = 07:40
      expect(specs.first.triggerAt, DateTime(2026, 9, 7, 7, 40));
    });

    test('提前量改变，触发时刻跟着变', () {
      final repo = buildRepo(
        courses: [
          const Course(id: 'c1', semesterId: '2026-2027-1', name: '高等数学'),
        ],
        sessions: [
          session(weekday: 1, startSlot: 1, endSlot: 2, weeks: {2}),
        ],
      );

      expect(
        specsFor(repo, now: week1Friday, beforeMinutes: 5).first.triggerAt,
        DateTime(2026, 9, 7, 7, 55),
      );
      expect(
        specsFor(repo, now: week1Friday, beforeMinutes: 60).first.triggerAt,
        DateTime(2026, 9, 7, 7, 0),
      );
    });

    test('不在该周的课不排', () {
      final repo = buildRepo(
        courses: [
          const Course(id: 'c1', semesterId: '2026-2027-1', name: '只在前三周'),
        ],
        sessions: [
          session(weekday: 1, startSlot: 1, endSlot: 2, weeks: {1, 2, 3}),
        ],
      );
      // now 在第 1 周周五，往后 7 天只覆盖第 1~2 周，应命中第 2 周周一
      final specs = specsFor(repo, now: week1Friday);
      expect(specs.length, 1);
      expect(specs.first.triggerAt, DateTime(2026, 9, 7, 7, 40));
    });

    test('已经过去的课不排', () {
      final repo = buildRepo(
        courses: [
          const Course(id: 'c1', semesterId: '2026-2027-1', name: '高等数学'),
        ],
        sessions: [session(weekday: 1, startSlot: 1, endSlot: 2)],
      );
      // now 是第 2 周周一 09:00，当天 07:40 的提醒已经过去
      final specs = specsFor(repo, now: DateTime(2026, 9, 7, 9, 0));
      expect(specs.where((s) => s.triggerAt.day == 7), isEmpty);
    });

    test('超出 7 天窗口的课不排', () {
      final repo = buildRepo(
        courses: [
          const Course(id: 'c1', semesterId: '2026-2027-1', name: '很远的课'),
        ],
        sessions: [
          session(weekday: 1, startSlot: 1, endSlot: 2, weeks: {10}),
        ],
      );
      expect(specsFor(repo, now: week1Friday), isEmpty);
    });

    test('空周次集合表示每周都有课', () {
      final repo = buildRepo(
        courses: [
          const Course(id: 'c1', semesterId: '2026-2027-1', name: '每周都有'),
        ],
        sessions: [session(weekday: 1, startSlot: 1, endSlot: 2)],
      );
      final specs = specsFor(repo, now: week1Friday);
      expect(specs, isNotEmpty);
    });
  });

  group('免打扰时段', () {
    test('落在同一天区间内的提醒被跳过', () {
      final repo = buildRepo(
        courses: [
          const Course(id: 'c1', semesterId: '2026-2027-1', name: '早八'),
        ],
        sessions: [
          session(weekday: 1, startSlot: 1, endSlot: 2, weeks: {2}),
        ],
      );
      // 07:40 落在 [07:00, 08:00) 内 → 跳过
      final specs = specsFor(
        repo,
        now: week1Friday,
        quietHoursEnabled: true,
        quietStart: 7,
        quietEnd: 8,
      );
      expect(specs, isEmpty);
    });

    test('跨零点区间：07:40 落在 23~09 内被跳过', () {
      final repo = buildRepo(
        courses: [
          const Course(id: 'c1', semesterId: '2026-2027-1', name: '早八'),
        ],
        sessions: [
          session(weekday: 1, startSlot: 1, endSlot: 2, weeks: {2}),
        ],
      );
      final specs = specsFor(
        repo,
        now: week1Friday,
        quietHoursEnabled: true,
        quietStart: 23,
        quietEnd: 9,
      );
      expect(specs, isEmpty);
    });

    test('区间边界是左闭右开：07:00 在内、08:00 已在外', () {
      final repo = buildRepo(
        courses: [const Course(id: 'c1', semesterId: '2026-2027-1', name: 'x')],
        // 第 1 节 08:00，提前 60 分钟 → 07:00（左边界，应被跳过）
        sessions: [
          session(weekday: 1, startSlot: 1, endSlot: 2, weeks: {2}),
        ],
      );
      expect(
        specsFor(
          repo,
          now: week1Friday,
          beforeMinutes: 60,
          quietHoursEnabled: true,
          quietStart: 7,
          quietEnd: 8,
        ),
        isEmpty,
      );
    });

    test('区间外的提醒保留', () {
      final repo = buildRepo(
        courses: [
          const Course(id: 'c1', semesterId: '2026-2027-1', name: '下午课'),
        ],
        sessions: [
          session(weekday: 1, startSlot: 5, endSlot: 6, weeks: {2}),
        ],
      );
      // 14:00 上课 → 13:40 提醒，不在 23~7 区间
      final specs = specsFor(
        repo,
        now: week1Friday,
        quietHoursEnabled: true,
        quietStart: 23,
        quietEnd: 7,
      );
      expect(specs.length, 1);
      expect(specs.first.triggerAt, DateTime(2026, 9, 7, 13, 40));
    });

    test('免打扰关闭时不过滤', () {
      final repo = buildRepo(
        courses: [
          const Course(id: 'c1', semesterId: '2026-2027-1', name: '早八'),
        ],
        sessions: [
          session(weekday: 1, startSlot: 1, endSlot: 2, weeks: {2}),
        ],
      );
      final specs = specsFor(repo, now: week1Friday, quietHoursEnabled: false);
      expect(specs.length, 1);
    });
  });

  group('提醒内容', () {
    test('标题含课程名与提前量，正文含教室与时段', () {
      final repo = buildRepo(
        courses: [
          const Course(
            id: 'c1',
            semesterId: '2026-2027-1',
            name: '高等数学',
            teacher: '张三',
          ),
        ],
        sessions: [
          session(
            weekday: 1,
            startSlot: 1,
            endSlot: 2,
            weeks: {2},
            location: '东1-101',
          ),
        ],
      );

      final s = specsFor(repo, now: week1Friday).single;
      expect(s.title, contains('高等数学'));
      expect(s.title, contains('20'));
      expect(s.body, contains('东1-101'));
      expect(s.body, contains('08:00'));
      expect(s.channel, 'class');
    });

    test('同一条课在不同日期算出不同的 id（否则会互相覆盖）', () {
      final repo = buildRepo(
        courses: [
          const Course(id: 'c1', semesterId: '2026-2027-1', name: '每天都有'),
        ],
        sessions: [
          session(weekday: 1, startSlot: 1, endSlot: 2),
          session(weekday: 2, startSlot: 1, endSlot: 2),
        ],
      );
      final specs = specsFor(repo, now: week1Friday);
      final ids = specs.map((s) => s.id).toList();
      expect(ids.toSet().length, ids.length);
    });
  });

  group('考试提醒', () {
    test('开启时按考试提前量排', () {
      final repo = buildRepo(
        exams: [
          ExamRecord(
            id: 'e1',
            semesterId: '2026-2027-1',
            courseName: '高等数学',
            examDate: DateTime(2026, 9, 8),
            startTime: '09:00',
            location: '东2-201',
          ),
        ],
      );

      final specs = specsFor(
        repo,
        now: week1Friday,
        notifyOnExamDay: true,
        examBeforeMinutes: 60,
      );
      expect(specs.length, 1);
      expect(specs.first.channel, 'exam');
      expect(specs.first.triggerAt, DateTime(2026, 9, 8, 8, 0));
    });

    test('关闭时不排考试', () {
      final repo = buildRepo(
        exams: [
          ExamRecord(
            id: 'e1',
            semesterId: '2026-2027-1',
            courseName: '高等数学',
            examDate: DateTime(2026, 9, 8),
            startTime: '09:00',
          ),
        ],
      );
      expect(
        specsFor(repo, now: week1Friday).where((s) => s.channel == 'exam'),
        isEmpty,
      );
    });
  });
}
