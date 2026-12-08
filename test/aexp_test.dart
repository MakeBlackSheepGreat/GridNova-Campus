import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/fetch/aexp.dart';

/// 用真实抓包内容（HAR 里的 `tablelist` 表格）验证实验课表解析。
///
/// 夹具来自 `sjjx.dean.swust.edu.cn` 的实测响应，不是手工编造的 HTML——
/// 只有这样才能保证解析器对真实结构成立。
void main() {
  late String html;

  setUpAll(() {
    final f = File('test/fixtures/aexp_timetable.html');
    html = f.readAsStringSync();
  });

  group('实验课表解析', () {
    test('能从真实表格里解析出全部 14 条实验安排', () async {
      final adapter = AexpAdapter();
      final result = adapter.parseTimetableForTest(
        html,
        '2026-2027-1',
        Provenance(sourceId: 'aexp', fetchedAt: DateTime(2026, 12, 4)),
      );

      final (courses, sessions) = result;
      expect(sessions.length, 14, reason: '抓包里共 14 条实验安排');
      expect(courses, isNotEmpty);

      // 去重后应该是 4 门实验课。
      final names = courses.map((c) => c.name).toSet();
      expect(names.length, 4);
      expect(names, contains('大学物理实验A1'));
      expect(names, contains('程序设计基础B（C语言）实验'));
      expect(names, contains('模拟电子技术实验'));
      expect(names, contains('软件技术基础A'));
    });

    test('时间解析正确：3周星期三7-8节 → 周三第7-8节第3周', () async {
      final adapter = AexpAdapter();
      final (_, sessions) = adapter.parseTimetableForTest(
        html,
        '2026-2027-1',
        Provenance(sourceId: 'aexp', fetchedAt: DateTime(2026, 12, 4)),
      );

      final first = sessions.first;
      expect(first.weekday, 3, reason: '星期三');
      expect(first.startSlot, 7);
      expect(first.endSlot, 8);
      expect(first.weeks, {3}, reason: '「3周」是单周，不是 1-3 周');
    });

    test('地点与教师被正确带出', () async {
      final adapter = AexpAdapter();
      final (_, sessions) = adapter.parseTimetableForTest(
        html,
        '2026-2027-1',
        Provenance(sourceId: 'aexp', fetchedAt: DateTime(2026, 12, 4)),
      );

      final optics = sessions.first;
      // 地点已清洗成「楼栋 + 房间号」的紧凑形式\n      expect(optics.location, '东6 302');
      expect(optics.teacher, contains('陈喜芳'));
    });

    test('所有 session 都指向存在的课程', () async {
      final adapter = AexpAdapter();
      final (courses, sessions) = adapter.parseTimetableForTest(
        html,
        '2026-2027-1',
        Provenance(sourceId: 'aexp', fetchedAt: DateTime(2026, 12, 4)),
      );

      final ids = courses.map((c) => c.id).toSet();
      for (final s in sessions) {
        expect(
          ids.contains(s.courseId),
          isTrue,
          reason: '${s.courseId} 找不到对应课程',
        );
      }
    });

    test('空页面不会崩，返回空结果', () async {
      final adapter = AexpAdapter();
      final (courses, sessions) = adapter.parseTimetableForTest(
        '<html><body>没有表格</body></html>',
        '2026-2027-1',
        Provenance(sourceId: 'aexp', fetchedAt: DateTime(2026, 12, 4)),
      );
      expect(courses, isEmpty);
      expect(sessions, isEmpty);
    });

    test('越权/超时页面不会产生数据', () async {
      final adapter = AexpAdapter();
      final (courses, sessions) = adapter.parseTimetableForTest(
        "<script>alert('越权访问');self.location='/aexp';</script>",
        '2026-2027-1',
        Provenance(sourceId: 'aexp', fetchedAt: DateTime(2026, 12, 4)),
      );
      expect(courses, isEmpty);
      expect(sessions, isEmpty);
    });
  });

  group('分页', () {
    test('从「第 1 页 / 共 2 页」读出总页数', () {
      final adapter = AexpAdapter();
      expect(adapter.readTotalPagesForTest('<p>第 1 页 / 共 2 页</p>'), 2);
      expect(adapter.readTotalPagesForTest('<p>第 3 页 / 共 7 页</p>'), 7);
    });

    test('没有分页文本时从「末页」链接推断', () {
      final adapter = AexpAdapter();
      const html = '<a href="/x?page.pageNum=2&y=1">末页</a>';
      expect(
        adapter.readTotalPagesForTest(html),
        3,
        reason: 'pageNum 是 0 基，2 表示共 3 页',
      );
    });

    test('两者都没有时按 1 页处理', () {
      final adapter = AexpAdapter();
      expect(adapter.readTotalPagesForTest('<html>无分页</html>'), 1);
    });

    test('第一页 HTML 能读出 2 页（真实抓包）', () {
      final adapter = AexpAdapter();
      final f = File('test/fixtures/aexp_timetable.html');
      // 夹具只截了表格，不含分页块；补一段真实分页 HTML 验证。
      const pager =
          '<div id="myPage"><p>第 1 页 / 共 2 页</p>'
          '<a href="/teachn/teachnAction/index.action?page.pageNum=2&amp;x=1">末页</a></div>';
      final html = '${f.readAsStringSync()}$pager';
      expect(adapter.readTotalPagesForTest(html), 2);
    });
  });

  group('去重', () {
    test('同一门课不同周的实验不会被合并', () {
      final adapter = AexpAdapter();
      final (_, sessions) = adapter.parseTimetableForTest(
        html,
        '2026-2027-1',
        Provenance(sourceId: 'aexp', fetchedAt: DateTime(2026, 12, 4)),
      );

      // 抓包里「大学物理实验A1」出现在第 3、7、8、10 周，共 4 次。
      final weeks = sessions
          .where((s) => s.courseId.startsWith('ae-'))
          .map((s) => s.weeks.first)
          .toSet();

      // 关键：14 条 session 的 id 必须两两不同。
      final ids = sessions.map((s) => s.id).toSet();
      expect(
        ids.length,
        sessions.length,
        reason: '14 条实验应该有 14 个不同的 id，实际 ${ids.length} 个',
      );
      expect(sessions.length, 14);
      expect(weeks.length, greaterThan(5), reason: '涉及多个不同周次');
    });
  });

  group('实验项目名（topic）', () {
    test('每条实验都带上了具体项目名', () {
      final adapter = AexpAdapter();
      final (_, sessions) = adapter.parseTimetableForTest(
        html,
        '2026-2027-1',
        Provenance(sourceId: 'aexp', fetchedAt: DateTime(2026, 12, 4)),
      );

      // 每条都应该有 topic，且是具体实验而非空。
      expect(
        sessions.every((s) => s.topic != null && s.topic!.isNotEmpty),
        isTrue,
      );

      final topics = sessions.map((s) => s.topic!).toList();
      expect(topics, contains('三棱镜折射率的测定'));
      expect(topics, contains('用惠斯通电桥测电阻'));
      expect(topics, contains('示波器的使用'));
      expect(topics, contains('杨氏模量的测定'));
    });

    test('同一门课不同周的项目名不同', () {
      final adapter = AexpAdapter();
      final (_, sessions) = adapter.parseTimetableForTest(
        html,
        '2026-2027-1',
        Provenance(sourceId: 'aexp', fetchedAt: DateTime(2026, 12, 4)),
      );

      final physics = sessions
          .where((s) => s.topic != null && s.weeks.isNotEmpty)
          .toList();
      final physicsTopics = physics
          .where(
            (s) =>
                s.topic!.contains('棱镜') ||
                s.topic!.contains('电桥') ||
                s.topic!.contains('示波器') ||
                s.topic!.contains('杨氏模量'),
          )
          .map((s) => s.topic!)
          .toSet();
      expect(physicsTopics.length, 4, reason: '大学物理实验A1 有 4 个不同项目');
    });

    test('topic 会被序列化进 JSON 并读回', () {
      final adapter = AexpAdapter();
      final (_, sessions) = adapter.parseTimetableForTest(
        html,
        '2026-2027-1',
        Provenance(sourceId: 'aexp', fetchedAt: DateTime(2026, 12, 4)),
      );

      final s = sessions.first;
      final back = CourseSession.fromJson(s.toJson());
      expect(back.topic, s.topic);
    });
  });
  group('实验时间格式', () {
    test('各种写法都能解析', () {
      final adapter = AexpAdapter();
      expect(adapter.parseLabTimeForTest('3周星期三7-8节'), (3, 7, 8, 3));
      expect(adapter.parseLabTimeForTest('第10周星期一5-6节'), (1, 5, 6, 10));
      expect(adapter.parseLabTimeForTest('8周星期二7-8节'), (2, 7, 8, 8));
      expect(adapter.parseLabTimeForTest('14周星期四5-6节'), (4, 5, 6, 14));
      expect(adapter.parseLabTimeForTest('星期日'), isNull);
      expect(adapter.parseLabTimeForTest(''), isNull);
    });
  });

  group('课表分页 URL', () {
    test('第 1 页也必须带 currYearterm', () {
      final a = AexpAdapter();
      final u0 = a.timetableUrlForTest(
        'https://sjjx.dean.swust.edu.cn',
        0,
        '2025-2026-1',
      );
      expect(
        u0,
        contains('currYearterm=2025-2026-1'),
        reason: '第 1 页不带学期参数会导致各学期都返回当前学期的数据（串学期）',
      );
      // 第 1 页不能带 pageNum（pageNum=1 是无效值）
      expect(u0, isNot(contains('page.pageNum')));
    });

    test('第 2 页起带 pageNum 且 pageNum 从 2 开始', () {
      final a = AexpAdapter();
      final u1 = a.timetableUrlForTest(
        'https://sjjx.dean.swust.edu.cn',
        1,
        '2025-2026-1',
      );
      expect(u1, contains('page.pageNum=2'));
      expect(u1, contains('currYearterm=2025-2026-1'));
    });

    test('不同学期生成的 URL 不同', () {
      final a = AexpAdapter();
      final a1 = a.timetableUrlForTest('https://x', 0, '2025-2026-1');
      final a2 = a.timetableUrlForTest('https://x', 0, '2025-2026-2');
      expect(a1, isNot(equals(a2)));
    });
  });
}
