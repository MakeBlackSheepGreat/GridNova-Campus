/// 边界条件与鲁棒性测试。
///
/// 只测「看起来简单但容易写错」的地方——跨月、空集合、超范围周次。
/// 这类逻辑出错时不会崩，只会静默算错一天，最难发现。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/core/campus_time.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/school/school.dart';
import 'package:gridnova_campus/school/swust_school.dart';
import 'package:gridnova_campus/ui/credit_model.dart';
import 'package:gridnova_campus/ui/timetable_grid.dart';
import 'package:gridnova_campus/ui/widgets/ambient_background.dart';

void main() {
  // 2026-08-31 是周一。
  final start = DateTime(2026, 8, 31);
  final sem = Semester(
    id: '2026-2027-1',
    name: '2026-2027学年第一学期',
    startDate: start,
    totalWeeks: 20,
  );

  group('weekOf 不 clamp（跨学期回本周的地基）', () {
    // 这条钉住 #15 的根因：past 学期里 weekOf 会返回远超 totalWeeks 的数，
    // 而 currentWeek 把它 clamp 成 totalWeeks——看起来像「本周」，
    // 实际是该学期最后一周。
    test('学期结束后 weekOf 超出 totalWeeks，不自动压到边界', () {
      final w = sem.weekOf(DateTime(2027, 3, 1));
      expect(w, greaterThan(sem.totalWeeks));
    });

    test('学期开始前 weekOf 返回 0', () {
      expect(sem.weekOf(DateTime(2026, 8, 1)), 0);
    });

    test('学期进行中 weekOf 正常返回', () {
      expect(sem.weekOf(DateTime(2026, 12, 7)), 15);
    });
  });

  group('semesterOf：今天属于哪个学期（#15 的地基）', () {
    // 两个学期，中间隔着寒假
    final spring = Semester(
      id: '2026-2027-2',
      name: '2026-2027学年第二学期',
      startDate: DateTime(2027, 2, 22),
      totalWeeks: 20,
    );
    late Repository repo;

    setUp(() {
      repo = Repository(
        VaultDocument(
          semesters: [sem, spring],
          // 故意把「过去的学期」设为 active，模拟用户正在看历史学期
          settings: const AppSettings(activeSemesterId: '2026-2027-1'),
        ),
      );
    });

    test('日期落在第一学期内，返回第一学期', () {
      expect(repo.semesterOf(DateTime(2026, 12, 7))?.id, '2026-2027-1');
    });

    test('日期落在第二学期内，返回第二学期', () {
      expect(repo.semesterOf(DateTime(2027, 4, 1))?.id, '2026-2027-2');
    });

    test('寒暑假期间没有学期，返回 null', () {
      expect(repo.semesterOf(DateTime(2027, 1, 20)), isNull);
      expect(repo.semesterOf(DateTime(2027, 8, 1)), isNull);
    });

    test('过去的学期里 currentWeek 会被压到 totalWeeks（这就是 bug）', () {
      // 2027-04 时，第一学期早已结束，weekOf 远超 20
      final w = repo.currentWeek(now: DateTime(2027, 4, 1));
      expect(w, sem.totalWeeks);
      // 而 weekOn 会说「不在这个学期」
      expect(repo.weekOn(sem, now: DateTime(2027, 4, 1)), isNull);
    });

    test('重叠时取开学日更晚的学期', () {
      final overlap = Semester(
        id: 'x',
        name: '重叠学期',
        startDate: DateTime(2026, 12, 1),
        totalWeeks: 20,
      );
      final r = Repository(
        VaultDocument(
          semesters: [sem, overlap],
          settings: const AppSettings(activeSemesterId: '2026-2027-1'),
        ),
      );
      // 2026-12-07 同时在 sem（第 15 周）和 overlap（第 2 周）里
      expect(r.semesterOf(DateTime(2026, 12, 7))?.id, 'x');
    });
  });

  group('Semester 周次换算', () {
    test('第 1 周周一是开学日', () {
      expect(sem.dateOf(1, 1), DateTime(2026, 8, 31));
    });

    test('第 1 周周日是开学后第 6 天', () {
      expect(sem.dateOf(1, 7), DateTime(2026, 9, 6));
    });

    test('跨月：第 2 周周一是 9 月 7 日', () {
      expect(sem.dateOf(2, 1), DateTime(2026, 9, 7));
    });

    test('第 15 周周一是 12 月 7 日', () {
      // 这个日期在应用里反复出现（课表默认周），钉住它。
      expect(sem.dateOf(15, 1), DateTime(2026, 12, 7));
    });

    test('最后一周仍能算出日期，不越界', () {
      final last = sem.dateOf(20, 1);
      expect(last.isAfter(DateTime(2026, 12, 1)), isTrue);
    });
  });

  group('CourseSession.inWeek', () {
    CourseSession make(Set<int> weeks) => CourseSession(
      id: 's',
      courseId: 'c',
      semesterId: 'sem',
      weekday: 1,
      startSlot: 1,
      endSlot: 2,
      weeks: weeks,
    );

    test('空周次集合表示每周都有', () {
      // 自定义课程不选周次时就是这个语义。
      // 之前写成 weeks.contains(week) 会让自定义课程一周都显示不出来。
      final s = make({});
      expect(s.inWeek(1), isTrue);
      expect(s.inWeek(99), isTrue);
    });

    test('指定周次时只在该周出现', () {
      final s = make({3, 4, 5});
      expect(s.inWeek(2), isFalse);
      expect(s.inWeek(3), isTrue);
      expect(s.inWeek(5), isTrue);
      expect(s.inWeek(6), isFalse);
    });
  });

  group('放假查询', () {
    test('假期当天命中', () {
      final h = holidayOf(DateTime(2026, 10, 1));
      expect(h, isNotNull);
      expect(h!.name, contains('国庆'));
    });

    test('假期中间那天也命中', () {
      expect(holidayOf(DateTime(2026, 10, 4)), isNotNull);
    });

    test('假期前一天不命中', () {
      expect(holidayOf(DateTime(2026, 9, 30)), isNull);
    });

    test('假期后一天不命中', () {
      expect(holidayOf(DateTime(2026, 10, 8)), isNull);
    });

    test('带时间的 DateTime 也能命中（只比日期）', () {
      // 用户点格子传 0 点，别处可能传带时间的，两种都要对。
      expect(holidayOf(DateTime(2026, 10, 2, 14, 30)), isNotNull);
    });

    test('单日假期两端都命中', () {
      // 中秋节 2026-09-15 只有一天。
      expect(holidayOf(DateTime(2026, 9, 14)), isNull);
      expect(holidayOf(DateTime(2026, 9, 15)), isNotNull);
      expect(holidayOf(DateTime(2026, 9, 16)), isNull);
    });
  });

  group('课程块高度一致性（#16）', () {
    // 用户报的「5、6 讲课的格子小于上下课程的格子」，
    // 根因是分带间隙让跨带课程多了 8px。现在 bandGap = 0，
    // 所有 2 节的课程块必须严格等高。
    const h = 60.0;
    const gap = 0.0;

    test('所有两节课的高度完全相等', () {
      final heights = <double>[];
      for (var start = 1; start + 1 <= 12; start++) {
        heights.add(slotHeightOf(start, start + 1, h, gap));
      }
      expect(heights.toSet().length, 1, reason: '两节课高度不一致：$heights');
      expect(heights.first, closeTo(h * 2, 0.001));
    });

    test('跨带（3-4、4-5、7-8）与同带高度相同', () {
      final sameBand = slotHeightOf(1, 2, h, gap);
      for (final pair in [
        [3, 4],
        [4, 5],
        [7, 8],
        [8, 9],
      ]) {
        expect(
          slotHeightOf(pair[0], pair[1], h, gap),
          closeTo(sameBand, 0.001),
        );
      }
    });

    test('所有单节课高度相等', () {
      for (var s = 1; s <= 12; s++) {
        expect(slotHeightOf(s, s, h, gap), closeTo(h, 0.001));
      }
    });

    test('总高 = 节数 × 节高 + 两个分带间隙', () {
      expect(slotOffset(13, h, gap), closeTo(12 * h + 2 * gap, 0.001));
    });
  });

  group('通识选修学分认定（#13）', () {
    // 这组测试盯的是「界面从来没展示过通识 5 学分」这个历史缺陷。
    // 两份同名 GeneralRequirement 并存两个月，谁都没接进 UI。
    PlanCourse completed(String name, double credit, String? category) =>
        PlanCourse(
          courseName: name,
          credit: credit,
          category: category,
          status: '4',
        );

    PlanCourse ongoing(String name, double credit) =>
        PlanCourse(courseName: name, credit: credit, status: '1');

    final reqs = const SwustSchool().generalRequirements;

    test('要求项合计 5 学分，三项构成不变', () {
      expect(reqs.length, 3);
      expect(reqs.fold<double>(0, (s, r) => s + r.credit), 5);
    });

    test('已修的国家安全教育计入 1 学分', () {
      final st = evaluateGeneralRequirements(reqs, [
        completed('国家安全教育', 1, '通识必修'),
      ]);
      final nat = st.firstWhere((e) => e.name == '国家安全教育');
      expect(nat.earned, 1);
      expect(nat.satisfied, isTrue);
      expect(nat.matchedCourses, contains('国家安全教育'));
    });

    test('美育类课程名命中关键词', () {
      final st = evaluateGeneralRequirements(reqs, [
        completed('音乐鉴赏', 2, '通识选修'),
      ]);
      final art = st.firstWhere((e) => e.name == '美育通识课');
      expect(art.earned, 2);
      expect(art.satisfied, isTrue);
    });

    test('在修课程不算已修学分', () {
      final st = evaluateGeneralRequirements(reqs, [ongoing('国家安全教育', 1)]);
      final nat = st.firstWhere((e) => e.name == '国家安全教育');
      expect(nat.earned, 0);
      expect(nat.satisfied, isFalse);
      expect(nat.remaining, 1);
    });

    test('没有相关课程时全部未满足，不凭空算分', () {
      final st = evaluateGeneralRequirements(reqs, [
        completed('高等数学', 5, '专业必修'),
      ]);
      expect(st.every((e) => e.earned == 0), isTrue);
      expect(st.every((e) => !e.satisfied), isTrue);
      expect(st.fold<double>(0, (s, e) => s + e.remaining), 5);
    });

    test('matchedCourses 记录命中的课程名，供界面显示依据', () {
      final st = evaluateGeneralRequirements(reqs, [
        completed('国家安全教育', 1, '通识必修'),
        completed('大学美育', 1, '通识选修'),
        completed('音乐鉴赏', 1, '通识选修'),
      ]);
      expect(st.firstWhere((e) => e.name == '国家安全教育').matchedCourses, [
        '国家安全教育',
      ]);
      expect(st.firstWhere((e) => e.name == '美育通识课').matchedCourses, [
        '大学美育',
        '音乐鉴赏',
      ]);
    });

    test('matchers 为空的要求项永远不命中（不会误算）', () {
      const r = GeneralRequirement(name: '未配置', credit: 3);
      final st = GeneralRequirementStatus.from(r, [
        completed('任意课程', 4, '任意类别'),
      ]);
      expect(st.earned, 0);
      expect(r.matches('任意课程', '任意类别'), isFalse);
    });
  });

  group('玻璃不透明度映射', () {
    // 这里锁的是「滑杆必须全程有效」这条约定。
    // 之前直接 clamp(0.30, 0.38)，滑杆 40% 以上整段被压成 38%，
    // 用户拖到 100% 画面毫无变化。

    test('滑杆全程单调递增，没有平台期', () {
      var prev = -1.0;
      for (var v = 0.30; v <= 1.0001; v += 0.05) {
        final a = glassAlphaFor(v, dark: false);
        expect(a, greaterThan(prev), reason: '在 $v 处没有增长');
        prev = a;
      }
    });

    test('相邻 10% 之间的差距足够明显（肉眼可辨）', () {
      for (var v = 0.30; v < 0.95; v += 0.10) {
        final a = glassAlphaFor(v, dark: false);
        final b = glassAlphaFor(v + 0.10, dark: false);
        // 0.05 的 alpha 差在浅色底上约等于 8~12 个色阶，可辨。
        expect(b - a, greaterThan(0.04), reason: '$v → ${v + 0.10} 差距过小');
      }
    });

    test('浅色主题上限不超过 0.52（否则光斑透不出来）', () {
      expect(glassAlphaFor(1.0, dark: false), closeTo(0.52, 0.001));
    });

    test('浅色主题下限 0.16，玻璃仍有一点厚度', () {
      expect(glassAlphaFor(0.30, dark: false), closeTo(0.16, 0.001));
    });

    test('深色主题区间是 0.20~0.56', () {
      expect(glassAlphaFor(0.30, dark: true), closeTo(0.20, 0.001));
      expect(glassAlphaFor(1.00, dark: true), closeTo(0.56, 0.001));
    });

    test('超出范围的输入被安全夹住，不抛异常', () {
      expect(glassAlphaFor(0.0, dark: false), closeTo(0.16, 0.001));
      expect(glassAlphaFor(-1.0, dark: false), closeTo(0.16, 0.001));
      expect(glassAlphaFor(5.0, dark: false), closeTo(0.52, 0.001));
    });
  });

  group('课程配色稳定性', () {
    test('同名课程每次算出同一个颜色种子', () {
      const a = Course(id: '1', semesterId: 's', name: '高等数学');
      const b = Course(id: '2', semesterId: 's', name: '高等数学');
      // 种子只由课名决定，和 id 无关——这样同一门课在不同学期
      // 也是同一个颜色，视觉上能认出来。
      expect(a.colorSeed, b.colorSeed);
    });

    test('不同课名算出不同种子', () {
      const a = Course(id: '1', semesterId: 's', name: '高等数学');
      const b = Course(id: '2', semesterId: 's', name: '线性代数');
      expect(a.colorSeed, isNot(b.colorSeed));
    });

    test('空课名不崩', () {
      const c = Course(id: '1', semesterId: 's', name: '');
      expect(c.colorSeed, isA<int>());
    });
  });
}
