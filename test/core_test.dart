import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/core/campus_time.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/fetch/adapter.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/fetch/parsers.dart';
import 'package:gridnova_campus/sync/sync_engine.dart';

void main() {
  group('SWUST 作息时间', () {
    test('共 12 节、6 个讲次（含部分专业的第六讲）', () {
      const s = Schedule.defaults;
      expect(s.slots.length, 12);
      expect(s.slots.map((e) => e.period).toSet().length, 6);

      // 逐节核对上/下课时间。
      expect(s.slotAt(1).timeRange, '08:00-08:45');
      expect(s.slotAt(2).timeRange, '08:55-09:40');
      expect(s.slotAt(3).timeRange, '10:00-10:45');
      expect(s.slotAt(4).timeRange, '10:55-11:40');
      expect(s.slotAt(5).timeRange, '14:00-14:45');
      expect(s.slotAt(6).timeRange, '14:55-15:40');
      expect(s.slotAt(7).timeRange, '16:00-16:45');
      expect(s.slotAt(8).timeRange, '16:55-17:40');
      expect(s.slotAt(9).timeRange, '19:00-19:45');
      expect(s.slotAt(10).timeRange, '19:55-20:40');
      expect(s.slotAt(11).timeRange, '20:50-21:35');
      expect(s.slotAt(12).timeRange, '21:45-22:30');
    });

    test('第 1 讲两节都是 45 分钟', () {
      expect(Schedule.defaults.slotAt(1).durationMinutes, 45);
      expect(Schedule.defaults.slotAt(2).durationMinutes, 45);
    });

    test('跨节区间取首尾时间', () {
      expect(Schedule.defaults.rangeOf(1, 2), '08:00-09:40');
      expect(Schedule.defaults.rangeOf(5, 8), '14:00-17:40');
    });

    test('越界节次退化为边界值而不抛异常', () {
      expect(Schedule.defaults.slotAt(0).index, 1);
      expect(Schedule.defaults.slotAt(99).index, 12);
    });

    test('考试 5 个场次、每场 100 分钟', () {
      expect(Schedule.defaults.examSlots.length, 5);
      expect(Schedule.defaults.examSlots.first.range, '08:00-09:40');
    });

    test('序列化可往返', () {
      final json = Schedule.defaults.toJson();
      final back = Schedule.fromJson(json);
      expect(back.slots.length, 12);
      expect(back.slotAt(9).timeRange, '19:00-19:45');
    });
  });

  group('周次编码 WeekCodec', () {
    test('连续区间压缩', () {
      expect(WeekCodec.encode({1, 2, 3, 4, 5}), '1-5');
      expect(WeekCodec.encode({1, 2, 3, 5, 7}), '1-3,5,7');
      expect(WeekCodec.encode({3}), '3');
      expect(WeekCodec.encode({}), '');
    });

    test('压缩后可解回原集合', () {
      final set = {1, 2, 6, 7, 8, 9, 12};
      expect(WeekCodec.decode(WeekCodec.encode(set)), set);
    });

    test('解析教务系统的各种周次写法', () {
      expect(WeekCodec.parse('1-16周'), {for (var i = 1; i <= 16; i++) i});
      expect(WeekCodec.parse('1-16'), {for (var i = 1; i <= 16; i++) i});
      expect(WeekCodec.parse('第1-8周'), {1, 2, 3, 4, 5, 6, 7, 8});
      expect(WeekCodec.parse('3,5,7-9'), {3, 5, 7, 8, 9});
      expect(WeekCodec.parse('1-8周(单)'), {1, 3, 5, 7});
      expect(WeekCodec.parse('2-16双周'), {2, 4, 6, 8, 10, 12, 14, 16});
      expect(WeekCodec.parse(''), isEmpty);
    });

    test('parseWeeks 与 WeekCodec.parse 行为一致', () {
      expect(parseWeeks('1-16周'), WeekCodec.parse('1-16周'));
      expect(parseWeeks('1-10单周'), {1, 3, 5, 7, 9});
    });
  });

  group('节次解析 parseSlots', () {
    test('区间写法', () {
      expect(parseSlots('1-2节'), (1, 2));
      expect(parseSlots('3-4'), (3, 4));
      expect(parseSlots('第5-6节'), (5, 6));
      expect(parseSlots('9~10'), (9, 10));
    });

    test('单个节次', () {
      expect(parseSlots('5'), (5, 5));
      expect(parseSlots('第3节'), (3, 3));
    });

    test('中文数字', () {
      expect(parseSlots('第一大节'), (1, 1));
      expect(parseSlots('第三讲'), (3, 3));
    });

    test('无效输入返回 null', () {
      expect(parseSlots(''), isNull);
      expect(parseSlots('abc'), isNull);
    });
  });

  group('学期周次换算', () {
    final sem = Semester(
      id: '2026-2027-1',
      name: '2026-2027学年第一学期',
      startDate: DateTime(2026, 9, 7), // 周一
      totalWeeks: 20,
    );

    test('开学当天是第 1 周', () {
      expect(sem.weekOf(DateTime(2026, 9, 7)), 1);
    });

    test('同一周内任意一天都算第 1 周', () {
      expect(sem.weekOf(DateTime(2026, 9, 9)), 1);
      expect(sem.weekOf(DateTime(2026, 9, 13)), 1);
    });

    test('第 2 周从下一个周一开始', () {
      expect(sem.weekOf(DateTime(2026, 9, 14)), 2);
    });

    test('开学之前返回 0', () {
      expect(sem.weekOf(DateTime(2026, 9, 1)), 0);
    });

    test('日期回推正确', () {
      expect(sem.dateOf(1, 1), DateTime(2026, 9, 7));
      expect(sem.dateOf(1, 7), DateTime(2026, 9, 13));
      expect(sem.dateOf(3, 1), DateTime(2026, 9, 21));
      expect(sem.dateOf(3, 5), DateTime(2026, 9, 25));
    });
  });

  group('课程时段冲突', () {
    CourseSession make(
      int weekday,
      int start,
      int end,
      Set<int> weeks, {
      String course = 'c1',
    }) {
      return CourseSession(
        id: 's${course}_$weekday$start',
        courseId: course,
        semesterId: 'x',
        weekday: weekday,
        startSlot: start,
        endSlot: end,
        weeks: weeks,
      );
    }

    test('同天同节同周冲突', () {
      final a = make(1, 1, 2, {1, 2, 3});
      final b = make(1, 2, 3, {2, 3, 4}, course: 'c2');
      expect(a.conflictsWith(b), isTrue);
    });

    test('不同天不冲突', () {
      final a = make(1, 1, 2, {1});
      final b = make(2, 1, 2, {1}, course: 'c2');
      expect(a.conflictsWith(b), isFalse);
    });

    test('节次不重叠不冲突', () {
      final a = make(1, 1, 2, {1});
      final b = make(1, 3, 4, {1}, course: 'c2');
      expect(a.conflictsWith(b), isFalse);
    });

    test('周次不重叠不冲突', () {
      final a = make(1, 1, 2, {1, 3, 5});
      final b = make(1, 1, 2, {2, 4, 6}, course: 'c2');
      expect(a.conflictsWith(b), isFalse);
    });

    test('签名对相同格子稳定、对周次差异敏感', () {
      final a = make(1, 1, 2, {1, 2});
      final b = make(1, 1, 2, {2, 1});
      final c = make(1, 1, 2, {1, 2, 3});
      expect(a.signature, b.signature);
      expect(a.signature, isNot(c.signature));
    });
  });

  group('数值解析容错', () {
    test('parseDouble 处理空串与破折号', () {
      expect(parseDouble(''), isNull);
      expect(parseDouble('—'), isNull);
      expect(parseDouble('-'), isNull);
      expect(parseDouble('3.5'), 3.5);
      expect(parseDouble('3.5学分'), 3.5);
      expect(parseDouble(4), 4.0);
    });

    test('parseInt 取整', () {
      expect(parseInt('32'), 32);
      expect(parseInt('32.7'), 33);
      expect(parseInt(''), isNull);
    });
  });

  group('稳定 ID', () {
    test('相同输入产生相同 ID', () {
      expect(
        stableId(['2026-2027-1', '高等数学', '张三']),
        stableId(['2026-2027-1', '高等数学', '张三']),
      );
    });

    test('不同输入产生不同 ID', () {
      expect(stableId(['a', 'b']), isNot(stableId(['a', 'c'])));
    });

    test('分隔符避免拼接歧义', () {
      expect(stableId(['ab', 'c']), isNot(stableId(['a', 'bc'])));
    });
  });

  group('校历', () {
    test('内置校历的开学日都是周一', () {
      swustCalendar.forEach((id, v) {
        final d = DateTime(v.year, v.month, v.day);
        expect(
          d.weekday,
          DateTime.monday,
          reason: '$id 的开学日 ${v.year}-${v.month}-${v.day} 不是周一',
        );
      });
    });

    test('2026-2027 第一学期从 8 月 31 日开始，共 20 周', () {
      final v = swustCalendar['2026-2027-1']!;
      expect(DateTime(v.year, v.month, v.day), DateTime(2026, 8, 31));
      expect(v.weeks, 20);
    });

    test('过期学期已从内置校历移除', () {
      // 2025-2026 第二学期 2026 年 7 月就结束了，留着只是噪音。
      // 历史学期的数据仍在保险库里，只是不再提供内置校历。
      expect(swustCalendar.containsKey('2025-2026-2'), isFalse);
    });

    test('周次计算：开学当周是第 1 周', () {
      final v = swustCalendar['2026-2027-1']!;
      final sem = Semester(
        id: '2026-2027-1',
        name: '2026-2027学年第一学期',
        startDate: DateTime(v.year, v.month, v.day),
        totalWeeks: v.weeks,
      );
      expect(sem.weekOf(DateTime(2026, 8, 31)), 1);
      expect(sem.weekOf(DateTime(2026, 9, 6)), 1); // 同周周日
      expect(sem.weekOf(DateTime(2026, 9, 7)), 2); // 下一周周一
      expect(sem.weekOf(DateTime(2026, 12, 4)), 14); // 第 14 周周五
    });
  });

  group('同步结果汇总', () {
    SourceSyncResult fail(String msg, {bool needsLogin = false}) =>
        SourceSyncResult(
          sourceId: 'x',
          sourceLabel: '测试',
          ok: false,
          message: msg,
          needsLogin: needsLogin,
        );

    test('全部因网络不可达失败时，提示指向校园网而非重新登录', () {
      final o = SyncOutcome([
        fail('连不上学校服务器，请确认已连接校园网或开启 atrust'),
        fail('连不上学校服务器，请确认已连接校园网或开启 atrust'),
      ]);
      expect(o.offline, isTrue);
      expect(o.summary, contains('校园网'));
      expect(o.summary, isNot(contains('重新验证手机号')));
    });

    test('会话过期时提示重新验证手机号', () {
      final o = SyncOutcome([fail('登录状态已失效', needsLogin: true)]);
      expect(o.offline, isFalse);
      expect(o.needsLogin, isTrue);
      expect(o.summary, contains('重新验证手机号'));
    });

    test('部分成功时给出比例', () {
      final o = SyncOutcome([
        const SourceSyncResult(
          sourceId: 'a',
          sourceLabel: 'A',
          ok: true,
          recordCount: 10,
        ),
        fail('超时'),
      ]);
      expect(o.offline, isFalse);
      expect(o.summary, contains('1/2'));
    });
  });

  group('学期合并', () {
    test('开学日变早也要更新（校历覆盖推算值）', () {
      // 本地存的是旧推算值 9/1
      final doc = VaultDocument(
        semesters: [
          Semester(
            id: '2026-2027-1',
            name: '2026-2027学年第一学期',
            startDate: DateTime(2026, 9, 1),
            totalWeeks: 20,
          ),
        ],
      );
      final repo = Repository(doc);

      // 校历给出真实值 8/31（更早）
      // 同时给一条 session，否则该学期会被「空学期清理」删掉
      repo.merge(
        FetchBundle(
          sessions: [
            CourseSession(
              id: 's1',
              courseId: 'c1',
              semesterId: '2026-2027-1',
              weekday: 1,
              startSlot: 1,
              endSlot: 2,
              weeks: const {1},
            ),
          ],
          semesters: [
            Semester(
              id: '2026-2027-1',
              name: '2026-2027学年第一学期',
              startDate: DateTime(2026, 8, 31),
              totalWeeks: 20,
            ),
          ],
        ),
      );

      final updated = doc.semesters.firstWhere((s) => s.id == '2026-2027-1');
      expect(
        updated.startDate,
        DateTime(2026, 8, 31),
        reason: '开学日变早时也必须更新，否则校历永远覆盖不了旧推算值',
      );
    });

    test('周数变化也要更新', () {
      final doc = VaultDocument(
        semesters: [
          Semester(
            id: '2025-2026-2',
            name: '2025-2026学年第二学期',
            startDate: DateTime(2026, 3, 2),
            totalWeeks: 20,
          ),
        ],
      );
      final repo = Repository(doc);
      repo.merge(
        FetchBundle(
          sessions: [
            CourseSession(
              id: 's2',
              courseId: 'c2',
              semesterId: '2025-2026-2',
              weekday: 1,
              startSlot: 1,
              endSlot: 2,
              weeks: const {1},
            ),
          ],
          semesters: [
            Semester(
              id: '2025-2026-2',
              name: '2025-2026学年第二学期',
              startDate: DateTime(2026, 3, 2),
              totalWeeks: 19,
            ),
          ],
        ),
      );
      expect(doc.semesters.first.totalWeeks, 19);
    });
  });

  group('空学期清理', () {
    test('没有任何数据的学期会被删掉', () {
      final doc = VaultDocument(
        semesters: [
          Semester(
            id: '2026-2027-1',
            name: '有课',
            startDate: DateTime(2026, 8, 31),
          ),
          Semester(
            id: '2023-2024-1',
            name: '入学前',
            startDate: DateTime(2023, 9, 1),
          ),
        ],
      );
      final repo = Repository(doc);

      // 只有 2026-2027-1 有 session
      repo.merge(
        FetchBundle(
          sessions: [
            CourseSession(
              id: 's1',
              courseId: 'c1',
              semesterId: '2026-2027-1',
              weekday: 1,
              startSlot: 1,
              endSlot: 2,
              weeks: const {1},
            ),
          ],
        ),
      );

      expect(doc.semesters.map((s) => s.id).toList(), [
        '2026-2027-1',
      ], reason: '入学前的空学期应当被清理');
    });

    test('有成绩但没课表的学期要保留', () {
      final doc = VaultDocument(
        semesters: [
          Semester(
            id: '2025-2026-2',
            name: '有成绩',
            startDate: DateTime(2026, 3, 2),
          ),
          Semester(
            id: '2023-2024-1',
            name: '入学前',
            startDate: DateTime(2023, 9, 1),
          ),
        ],
      );
      final repo = Repository(doc);
      repo.merge(
        FetchBundle(
          grades: [
            GradeRecord(id: 'g1', semesterId: '2025-2026-2', courseName: '某课'),
          ],
        ),
      );

      final ids = doc.semesters.map((s) => s.id).toList();
      expect(ids, contains('2025-2026-2'));
      expect(ids, isNot(contains('2023-2024-1')));
    });
  });
}
