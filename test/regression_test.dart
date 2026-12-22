/// 真实场景回归测试。
///
/// 这里的每一条都对应一个**实际发生过的线上问题**，
/// 不是为凑覆盖率写的。命名里带上现象，方便日后对号入座。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/core/campus_time.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/auth/user_agents.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/fetch/adapter.dart';
import 'package:gridnova_campus/fetch/parsers.dart';

void main() {
  group('课表解析：真实教务返回的边界情况', () {
    test('同一门课多个周次不能被去重掉', () {
      // 实验课每周都有一条记录，id 必须含周次，否则 14 条只剩 1 条
      final ids = <String>{};
      for (final week in [3, 4, 7, 8, 9, 10, 11, 12, 13, 14]) {
        ids.add('aes-${stableId(['c1', '$week', '3', '7', '8', '东9 3-48'])}');
      }
      expect(ids.length, 10, reason: '每条周次必须生成不同 id');
    });

    test('节次文本 "1-2节" 解析为 (1, 2)', () {
      expect(parseSlots('1-2节'), (1, 2));
      expect(parseSlots('9~10'), (9, 10));
      expect(parseSlots('3'), (3, 3));
    });

    test('周次文本支持单周、范围、单双周', () {
      expect(parseWeeks('5'), {5});
      expect(parseWeeks('3-6'), {3, 4, 5, 6});
      expect(parseWeeks('1-10单周'), {1, 3, 5, 7, 9});
      expect(parseWeeks('2-16双周'), {2, 4, 6, 8, 10, 12, 14, 16});
    });

    test('越界节次被钳制到有效范围，不抛异常', () {
      // 教务偶尔返回 0 或 99，不能让整个同步崩掉
      final s = Schedule.defaults;
      expect(s.slotAt(0).index, 1);
      expect(s.slotAt(999).index, s.slotCount);
    });
  });

  group('学期：周次计算', () {
    test('开学日当天算第 1 周', () {
      final sem = Semester(
        id: '2026-2027-1',
        name: '测试',
        startDate: DateTime(2026, 8, 31),
        totalWeeks: 20,
      );
      expect(sem.weekOf(DateTime(2026, 8, 31)), 1);
      expect(sem.weekOf(DateTime(2026, 9, 6)), 1, reason: '同一周的周日仍是第 1 周');
      expect(sem.weekOf(DateTime(2026, 9, 7)), 2);
    });

    test('开学前的日期返回 0，不返回负数', () {
      final sem = Semester(
        id: 'x',
        name: '测试',
        startDate: DateTime(2026, 8, 31),
        totalWeeks: 20,
      );
      expect(sem.weekOf(DateTime(2026, 8, 1)), 0);
      expect(sem.weekOf(DateTime(2025, 1, 1)), 0);
    });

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
  });

  group('合并：不能丢数据', () {
    test('空 bundle 不会清空已有课表', () {
      // 一次网络抖动返回空数据，不能把上次的课表删掉
      final doc = VaultDocument(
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
      );
      final repo = Repository(doc);

      repo.merge(FetchBundle(), sourceId: 'src1');

      expect(doc.sessions, hasLength(1), reason: '空 bundle 不该删任何东西');
    });

    test('只提供成绩的数据源不会清空课表', () {
      final doc = VaultDocument(
        courses: [const Course(id: 'c1', semesterId: '2026-2027-1', name: 'A')],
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
      );
      final repo = Repository(doc);

      // 老教务只给成绩
      repo.merge(
        FetchBundle(
          grades: [
            const GradeRecord(
              id: 'g1',
              semesterId: '2026-2027-1',
              courseName: 'A',
            ),
          ],
        ),
        sourceId: 'matrix',
      );

      expect(doc.sessions, hasLength(1), reason: '只抓成绩的同步不能清掉课表');
    });

    test('同一数据源重复同步不产生重复课程', () {
      final doc = VaultDocument();
      final repo = Repository(doc);
      final bundle = FetchBundle(
        courses: [
          const Course(id: 'c1', semesterId: '2026-2027-1', name: '高数'),
        ],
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
      );

      repo.merge(bundle, sourceId: 'jwglxt');
      repo.merge(bundle, sourceId: 'jwglxt');

      expect(doc.courses.where((c) => c.id == 'c1'), hasLength(1));
      expect(doc.sessions.where((s) => s.id == 's1'), hasLength(1));
    });
  });

  group('学期元数据：不被错误覆盖', () {
    test('校历给出的开学日比旧值早时也要更新', () {
      // 旧版推算 9/1，校历是 8/31——更早，必须能覆盖
      final doc = VaultDocument(
        semesters: [
          Semester(
            id: '2026-2027-1',
            name: 'A',
            startDate: DateTime(2026, 9, 1),
          ),
        ],
      );
      final repo = Repository(doc);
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
              name: 'A',
              startDate: DateTime(2026, 8, 31),
            ),
          ],
        ),
      );

      expect(doc.semesters.first.startDate, DateTime(2026, 8, 31));
    });

    test('入学前的空学期会被清理', () {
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

      expect(doc.semesters.map((s) => s.id), ['2026-2027-1']);
    });
  });

  group('设置：向后兼容', () {
    test('旧版本设置缺字段时用默认值，不抛异常', () {
      // 老用户的 vault 里没有新加的字段
      final settings = AppSettings.fromJson({
        'activeSemesterId': '2026-2027-1',
        'themeMode': 'dark',
      });
      expect(settings.themeMode, 'dark');
      expect(settings.courseFontSize, greaterThan(0));
      expect(settings.fontScale, greaterThan(0));
      expect(settings.onboardingSeen, isFalse);
    });

    test('默认主题是浅色', () {
      expect(const AppSettings().themeMode, 'light');
    });

    test('设置序列化往返一致', () {
      const original = AppSettings(
        activeSemesterId: '2026-2027-1',
        themeMode: 'light',
        courseFontSize: 12.5,
        showLocation: false,
      );
      final back = AppSettings.fromJson(original.toJson());
      expect(back.themeMode, original.themeMode);
      expect(back.courseFontSize, original.courseFontSize);
      expect(back.showLocation, original.showLocation);
    });

    test('综合页顺序、隐藏和固定偏好可保存，旧数据补默认项', () {
      const original = AppSettings(
        hubItemOrder: [
          'contacts',
          'calendar',
          'innovation',
          'shuttle',
          'facilities',
        ],
        hubHiddenItems: ['shuttle'],
        hubPinnedItems: ['contacts'],
      );
      final restored = AppSettings.fromJson(original.toJson());
      expect(restored.hubItemOrder, original.hubItemOrder);
      expect(restored.hubHiddenItems, ['shuttle']);
      expect(restored.hubPinnedItems, ['contacts']);
      expect(AppSettings.fromJson({}).hubItemOrder, contains('calendar'));
      expect(AppSettings.fromJson({}).hubHiddenItems, isEmpty);
    });
  });

  group('成绩：通过判定', () {
    test('百分制 60 分及以上算通过', () {
      expect(
        const GradeRecord(
          id: '1',
          semesterId: 'x',
          courseName: 'A',
          score: 60,
        ).passed,
        isTrue,
      );
      expect(
        const GradeRecord(
          id: '2',
          semesterId: 'x',
          courseName: 'B',
          score: 59.9,
        ).passed,
        isFalse,
      );
    });

    test('等级制成绩按文本判定', () {
      for (final t in ['优秀', '良好', '中等', '及格', '通过', '合格']) {
        expect(
          GradeRecord(
            id: t,
            semesterId: 'x',
            courseName: 'A',
            scoreText: t,
          ).passed,
          isTrue,
          reason: '「$t」应判为通过',
        );
      }
      for (final t in ['不及格', '未通过', '不合格']) {
        expect(
          GradeRecord(
            id: t,
            semesterId: 'x',
            courseName: 'A',
            scoreText: t,
          ).passed,
          isFalse,
          reason: '「$t」应判为未通过',
        );
      }
    });
  });

  group('自定义课程', () {
    test('添加后能查到，且标记为自定义来源', () {
      final doc = VaultDocument();
      final repo = Repository(doc);

      final id = repo.addCustomCourse(
        semesterId: '2026-2027-1',
        name: '补课',
        teacher: '张老师',
        location: '东9 3-48',
        weekday: 3,
        startSlot: 5,
        endSlot: 6,
      );

      final c = repo.courseById(id);
      expect(c, isNotNull);
      expect(c!.name, '补课');
      expect(c.provenance?.sourceId, Repository.customSourceId);

      final s = repo
          .sessionsOf('2026-2027-1')
          .firstWhere((x) => x.courseId == id);
      expect(s.weekday, 3);
      expect(s.startSlot, 5);
      expect(s.endSlot, 6);
    });

    test('同步不会删掉自定义课程', () {
      final doc = VaultDocument();
      final repo = Repository(doc);
      final id = repo.addCustomCourse(
        semesterId: '2026-2027-1',
        name: '补课',
        weekday: 1,
        startSlot: 1,
        endSlot: 2,
      );

      // 模拟一次教务同步（sourceId 是真实系统，不是 custom）
      repo.merge(
        FetchBundle(
          courses: [
            const Course(id: 'c1', semesterId: '2026-2027-1', name: '高数'),
          ],
          sessions: [
            CourseSession(
              id: 's1',
              courseId: 'c1',
              semesterId: '2026-2027-1',
              weekday: 2,
              startSlot: 1,
              endSlot: 2,
              weeks: const {1},
            ),
          ],
        ),
        sourceId: 'jwglxt',
      );

      expect(repo.courseById(id), isNotNull, reason: '自定义课程不该被同步清掉');
    });

    test('可以删除自定义课程', () {
      final doc = VaultDocument();
      final repo = Repository(doc);
      final id = repo.addCustomCourse(
        semesterId: '2026-2027-1',
        name: '补课',
        weekday: 1,
        startSlot: 1,
        endSlot: 2,
      );
      expect(repo.removeCustomCourse(id), isTrue);
      expect(repo.courseById(id), isNull);
      expect(repo.sessionsOf('2026-2027-1'), isEmpty);
    });

    test('不能删除教务同步来的课程', () {
      final doc = VaultDocument(
        courses: [
          const Course(id: 'c1', semesterId: '2026-2027-1', name: '高数'),
        ],
      );
      final repo = Repository(doc);
      expect(
        repo.removeCustomCourse('c1'),
        isFalse,
        reason: '教务课程删了下次同步还会回来，不如不让删',
      );
    });

    test('customCoursesOf 只返回自定义的', () {
      final doc = VaultDocument(
        courses: [
          const Course(id: 'c1', semesterId: '2026-2027-1', name: '教务课'),
        ],
      );
      final repo = Repository(doc);
      repo.addCustomCourse(
        semesterId: '2026-2027-1',
        name: '自定义课',
        weekday: 1,
        startSlot: 1,
        endSlot: 2,
      );
      final customs = repo.customCoursesOf('2026-2027-1');
      expect(customs, hasLength(1));
      expect(customs.first.name, '自定义课');
    });
  });

  group('自定义课程周次', () {
    test('空 weeks 表示每周都有', () {
      // 之前 inWeek 直接 weeks.contains(week)，空集合永远 false，
      // 导致自定义课程一周都显示不出来
      const s = CourseSession(
        id: 'x',
        courseId: 'c',
        semesterId: '2026-2027-1',
        weekday: 1,
        startSlot: 1,
        endSlot: 2,
        weeks: {},
      );
      for (var w = 1; w <= 20; w++) {
        expect(s.inWeek(w), isTrue, reason: '空 weeks 应在第 $w 周生效');
      }
    });

    test('非空 weeks 只在该周生效', () {
      const s = CourseSession(
        id: 'x',
        courseId: 'c',
        semesterId: '2026-2027-1',
        weekday: 1,
        startSlot: 1,
        endSlot: 2,
        weeks: {3, 4, 5},
      );
      expect(s.inWeek(2), isFalse);
      expect(s.inWeek(3), isTrue);
      expect(s.inWeek(5), isTrue);
      expect(s.inWeek(6), isFalse);
    });

    test('自定义课程按周次正确出现在课表上', () {
      final doc = VaultDocument();
      final repo = Repository(doc);
      final id = repo.addCustomCourse(
        semesterId: '2026-2027-1',
        name: '补课',
        weekday: 3,
        startSlot: 5,
        endSlot: 6,
        weeks: {3, 4},
      );

      expect(repo.sessionsAt('2026-2027-1', 2, 3), isEmpty);
      expect(repo.sessionsAt('2026-2027-1', 3, 3), hasLength(1));
      expect(repo.sessionsAt('2026-2027-1', 4, 3).first.courseId, id);
      expect(repo.sessionsAt('2026-2027-1', 5, 3), isEmpty);
    });
  });

  group('考试倒计时', () {
    /// 复刻 ExamsPage 里的算法，便于单测。
    int? daysUntil(DateTime? target, DateTime now) {
      if (target == null) return null;
      final a = DateTime(target.year, target.month, target.day);
      final b = DateTime(now.year, now.month, now.day);
      return a.difference(b).inDays;
    }

    test('周六下午看周日上午的考试，应显示 1 天后而不是今天', () {
      // 这正是用户截图里的情况：周六 13:35，考试周日 10:00。
      // 用 difference().inDays 只有 20 小时，截断成 0 → 错误显示「今天」。
      final now = DateTime(2026, 12, 5, 13, 35); // 周六
      final exam = DateTime(2026, 12, 6, 10, 0); // 周日
      expect(daysUntil(exam, now), 1);
    });

    test('同一天不同时刻显示 0（今天）', () {
      final now = DateTime(2026, 12, 6, 8, 0);
      final exam = DateTime(2026, 12, 6, 16, 0);
      expect(daysUntil(exam, now), 0);
    });

    test('刚过零点也算新的一天', () {
      final now = DateTime(2026, 12, 6, 23, 59);
      final exam = DateTime(2026, 12, 7, 0, 30);
      expect(daysUntil(exam, now), 1);
    });

    test('跨月正确', () {
      final now = DateTime(2026, 11, 30, 20, 0);
      final exam = DateTime(2026, 12, 2, 9, 0);
      expect(daysUntil(exam, now), 2);
    });

    test('已过去的日期返回负数', () {
      final now = DateTime(2026, 12, 10);
      final exam = DateTime(2026, 12, 6);
      expect(daysUntil(exam, now), -4);
    });
  });

  group('设置迁移', () {
    test('老保险库里的 accentColor 字段被安全忽略', () {
      // v2.0 之前的设置里有 accentColor，现在字段已删除。
      // 反序列化时读到这个 key 必须不报错，其余字段照常读出。
      final json = {
        'activeSemesterId': '2026-2027-1',
        'themeMode': 'dark',
        'accentColor': 0xFF0A84FF, // 已废弃的字段
        'courseFontSize': 13.0,
      };
      final s = AppSettings.fromJson(json);
      expect(s.themeMode, 'dark');
      expect(s.courseFontSize, 13.0);
    });

    test('缺 accentColor 也能正常反序列化', () {
      final s = AppSettings.fromJson({'themeMode': 'light'});
      expect(s.themeMode, 'light');
    });

    test('序列化不再写入 accentColor', () {
      final s = AppSettings.fromJson({'themeMode': 'light'});
      expect(
        s.toJson().containsKey('accentColor'),
        isFalse,
        reason: '废弃字段不应再写进保险库',
      );
    });
  });

  group('浏览器标识伪装', () {
    test('移动端 UA 池足够多样', () {
      expect(
        SyncUserAgents.mobileCount,
        greaterThanOrEqualTo(10),
        reason: '太少容易被识别成固定指纹',
      );
    });

    test('桌面端 UA 池足够多样', () {
      expect(SyncUserAgents.desktopCount, greaterThanOrEqualTo(8));
    });

    test('随机取值落在池子里且会变化', () {
      final seen = <String>{};
      for (var i = 0; i < 200; i++) {
        final ua = randomMobileUserAgent();
        expect(ua, contains('Mozilla/5.0'));
        seen.add(ua);
      }
      // 200 次采样应该覆盖到多种，而不是永远同一个
      expect(seen.length, greaterThan(1));
    });

    test('移动端 UA 都带 Mobile 标识', () {
      for (var i = 0; i < 100; i++) {
        final ua = randomMobileUserAgent();
        expect(
          ua.contains('Mobile') || ua.contains('iPhone'),
          isTrue,
          reason: '移动端 UA 必须能被 CAS 识别成手机，否则不出短信登录表单',
        );
      }
    });

    test('桌面端 UA 不带 Mobile 标识', () {
      for (var i = 0; i < 100; i++) {
        final ua = randomDesktopUserAgent();
        expect(
          ua.contains('Mobile'),
          isFalse,
          reason: '桌面端 UA 带了 Mobile 会让业务系统返回移动版页面',
        );
      }
    });

    test('roll 出来的组合两端都非空', () {
      final ua = SyncUserAgents.roll();
      expect(ua.mobile, isNotEmpty);
      expect(ua.desktop, isNotEmpty);
    });
  });
}
