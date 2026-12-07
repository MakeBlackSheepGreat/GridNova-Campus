/// 边界条件与鲁棒性测试。
///
/// 只测「看起来简单但容易写错」的地方——跨月、空集合、超范围周次。
/// 这类逻辑出错时不会崩，只会静默算错一天，最难发现。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/core/campus_time.dart';
import 'package:gridnova_campus/data/models.dart';

void main() {
  // 2026-08-31 是周一。
  final start = DateTime(2026, 8, 31);
  final sem = Semester(
    id: '2026-2027-1',
    name: '2026-2027学年第一学期',
    startDate: start,
    totalWeeks: 20,
  );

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
