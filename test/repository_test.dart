import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/fetch/adapter.dart';

Provenance _p(String source, DateTime at) =>
    Provenance(sourceId: source, fetchedAt: at);

CourseSession _session({
  required String courseId,
  required int weekday,
  required int start,
  required int end,
  required Set<int> weeks,
  String? location,
  String? teacher,
  Provenance? provenance,
}) {
  return CourseSession(
    id: 's-$courseId-$weekday-$start-${weeks.length}',
    courseId: courseId,
    semesterId: '2026-2027-1',
    weekday: weekday,
    startSlot: start,
    endSlot: end,
    weeks: weeks,
    location: location,
    teacher: teacher,
    provenance: provenance,
  );
}

void main() {
  late VaultDocument doc;
  late Repository repo;

  setUp(() {
    doc = VaultDocument(
      semesters: [
        Semester(
          id: '2026-2027-1',
          name: '2026-2027学年第一学期',
          startDate: DateTime(2026, 9, 7),
          totalWeeks: 20,
        ),
      ],
      settings: const AppSettings(activeSemesterId: '2026-2027-1'),
    );
    repo = Repository(doc);
  });

  group('课程与时段合并', () {
    test('首次同步写入课程与时段', () {
      final bundle = FetchBundle(
        courses: [
          const Course(
            id: 'c1',
            semesterId: '2026-2027-1',
            name: '高等数学',
            teacher: '张三',
          ),
        ],
        sessions: [
          _session(
            courseId: 'c1',
            weekday: 1,
            start: 1,
            end: 2,
            weeks: {1, 2, 3},
            location: '东1-101',
          ),
        ],
      );

      final report = repo.merge(bundle);
      expect(report.addedCourses, 1);
      expect(report.addedSessions, 1);
      expect(doc.courses.length, 1);
      expect(doc.sessions.length, 1);
    });

    test('重复同步同样数据不会产生重复条目', () {
      final bundle = FetchBundle(
        courses: [
          const Course(id: 'c1', semesterId: '2026-2027-1', name: '高等数学'),
        ],
        sessions: [
          _session(
            courseId: 'c1',
            weekday: 1,
            start: 1,
            end: 2,
            weeks: {1, 2, 3},
          ),
        ],
      );

      repo.merge(bundle);
      final second = repo.merge(bundle);

      expect(second.addedCourses, 0);
      expect(second.addedSessions, 0);
      expect(doc.sessions.length, 1);
    });

    test('同一格子不同来源只保留一份', () {
      final a = FetchBundle(
        courses: [
          const Course(id: 'c1', semesterId: '2026-2027-1', name: '高等数学'),
        ],
        sessions: [
          _session(
            courseId: 'c1',
            weekday: 1,
            start: 1,
            end: 2,
            weeks: {1},
            location: '东1-101',
            provenance: _p('jwglxt', DateTime(2026, 12, 1)),
          ),
        ],
      );
      final b = FetchBundle(
        courses: [
          const Course(id: 'c1', semesterId: '2026-2027-1', name: '高等数学'),
        ],
        sessions: [
          _session(
            courseId: 'c1',
            weekday: 1,
            start: 1,
            end: 2,
            weeks: {1},
            location: '东1-102',
            provenance: _p('matrix', DateTime(2026, 12, 2)),
          ),
        ],
      );

      repo.merge(a);
      repo.merge(b);

      expect(doc.sessions.length, 1);
      // 较新的抓取覆盖地点。
      expect(doc.sessions.first.location, '东1-102');
    });

    test('周次不同的同位置课程视为两条时段', () {
      repo.merge(
        FetchBundle(
          courses: [
            const Course(id: 'c1', semesterId: '2026-2027-1', name: '高等数学'),
          ],
          sessions: [
            _session(
              courseId: 'c1',
              weekday: 1,
              start: 1,
              end: 2,
              weeks: {1, 2},
            ),
            _session(
              courseId: 'c1',
              weekday: 1,
              start: 1,
              end: 2,
              weeks: {3, 4},
            ),
          ],
        ),
      );
      expect(doc.sessions.length, 2);
    });

    test('课程字段补全：已有值不被空值覆盖', () {
      repo.merge(
        FetchBundle(
          courses: [
            const Course(
              id: 'c1',
              semesterId: '2026-2027-1',
              name: '高等数学',
              teacher: '张三',
              credit: 4,
            ),
          ],
        ),
      );
      repo.merge(
        FetchBundle(
          courses: [
            const Course(id: 'c1', semesterId: '2026-2027-1', name: '高等数学'),
          ],
        ),
      );

      expect(doc.courses.first.teacher, '张三');
      expect(doc.courses.first.credit, 4.0);
    });
  });

  group('成绩合并', () {
    test('同一门课成绩被新数据覆盖', () {
      repo.merge(
        FetchBundle(
          grades: [
            GradeRecord(
              id: 'g1',
              semesterId: '2026-2027-1',
              courseName: '高等数学',
              score: 0,
              scoreText: '0',
              provenance: _p('jwglxt', DateTime(2026, 12, 1)),
            ),
          ],
        ),
      );
      repo.merge(
        FetchBundle(
          grades: [
            GradeRecord(
              id: 'g1',
              semesterId: '2026-2027-1',
              courseName: '高等数学',
              score: 88,
              scoreText: '88',
              provenance: _p('jwglxt', DateTime(2026, 12, 5)),
            ),
          ],
        ),
      );

      expect(doc.grades.length, 1);
      expect(doc.grades.first.score, 88);
    });

    test('更旧的成绩不会覆盖新成绩', () {
      repo.merge(
        FetchBundle(
          grades: [
            GradeRecord(
              id: 'g1',
              semesterId: '2026-2027-1',
              courseName: '高等数学',
              score: 88,
              provenance: _p('jwglxt', DateTime(2026, 12, 5)),
            ),
          ],
        ),
      );
      repo.merge(
        FetchBundle(
          grades: [
            GradeRecord(
              id: 'g1',
              semesterId: '2026-2027-1',
              courseName: '高等数学',
              score: 60,
              provenance: _p('jwglxt', DateTime(2026, 12, 1)),
            ),
          ],
        ),
      );

      expect(doc.grades.first.score, 88);
    });
  });

  group('学业统计', () {
    test('GPA 按学分加权', () {
      repo.merge(
        FetchBundle(
          grades: [
            GradeRecord(
              id: 'g1',
              semesterId: '2026-2027-1',
              courseName: 'A',
              credit: 4,
              score: 90,
              gradePoint: 4.0,
            ),
            GradeRecord(
              id: 'g2',
              semesterId: '2026-2027-1',
              courseName: 'B',
              credit: 2,
              score: 80,
              gradePoint: 3.0,
            ),
          ],
        ),
      );

      final stats = repo.statsOf('2026-2027-1');
      expect(stats.totalCredit, 6);
      expect(stats.earnedCredit, 6);
      expect(stats.gpa, closeTo((4.0 * 4 + 3.0 * 2) / 6, 0.001));
      expect(stats.failedCount, 0);
    });

    test('挂科不计学分但计入总学分', () {
      repo.merge(
        FetchBundle(
          grades: [
            GradeRecord(
              id: 'g1',
              semesterId: '2026-2027-1',
              courseName: 'A',
              credit: 4,
              score: 90,
              gradePoint: 4.0,
            ),
            GradeRecord(
              id: 'g2',
              semesterId: '2026-2027-1',
              courseName: 'B',
              credit: 3,
              score: 50,
              gradePoint: 0,
            ),
          ],
        ),
      );

      final stats = repo.statsOf('2026-2027-1');
      expect(stats.totalCredit, 7);
      expect(stats.earnedCredit, 4);
      expect(stats.failedCount, 1);
    });

    test('等级制成绩按文本判定通过', () {
      repo.merge(
        FetchBundle(
          grades: [
            GradeRecord(
              id: 'g1',
              semesterId: '2026-2027-1',
              courseName: '通识',
              credit: 2,
              scoreText: '优秀',
              gradePoint: 4.5,
            ),
          ],
        ),
      );
      expect(repo.statsOf('2026-2027-1').earnedCredit, 2);
    });
  });

  group('课表查询', () {
    setUp(() {
      repo.merge(
        FetchBundle(
          courses: [
            const Course(id: 'c1', semesterId: '2026-2027-1', name: '高等数学'),
            const Course(id: 'c2', semesterId: '2026-2027-1', name: '大学物理'),
          ],
          sessions: [
            _session(
              courseId: 'c1',
              weekday: 1,
              start: 1,
              end: 2,
              weeks: {1, 2, 3},
            ),
            _session(
              courseId: 'c2',
              weekday: 1,
              start: 3,
              end: 4,
              weeks: {2, 4},
            ),
          ],
        ),
      );
    });

    test('按周与星期查课，返回该周有课的时段', () {
      final week1 = repo.sessionsAt('2026-2027-1', 1, 1);
      expect(week1.length, 1);
      expect(week1.first.courseId, 'c1');

      final week2 = repo.sessionsAt('2026-2027-1', 2, 1);
      expect(week2.length, 2);
    });

    test('单双周课在对应周才出现', () {
      // c1 在 1,2,3 周；c2 在 2,4 周。
      expect(repo.sessionsAt('2026-2027-1', 1, 1).length, 1);
      expect(repo.sessionsAt('2026-2027-1', 2, 1).length, 2);
      expect(repo.sessionsAt('2026-2027-1', 3, 1).length, 1);
      expect(repo.sessionsAt('2026-2027-1', 4, 1).length, 1);
      expect(repo.sessionsAt('2026-2027-1', 5, 1).length, 0);
    });

    test('能检出重叠冲突', () {
      repo.merge(
        FetchBundle(
          courses: [
            const Course(id: 'c3', semesterId: '2026-2027-1', name: '冲突课'),
          ],
          sessions: [
            _session(courseId: 'c3', weekday: 1, start: 2, end: 4, weeks: {2}),
          ],
        ),
      );

      final conflicts = repo.conflictsOf('2026-2027-1');
      expect(conflicts.isNotEmpty, isTrue);
      expect(conflicts.first.weeks, contains(2));
    });
  });

  group('当前周推算', () {
    test('按开学日期计算', () {
      expect(repo.currentWeek(now: DateTime(2026, 9, 7)), 1);
      expect(repo.currentWeek(now: DateTime(2026, 9, 14)), 2);
      expect(repo.currentWeek(now: DateTime(2026, 9, 13)), 1);
    });

    test('开学前钳到第 1 周、超出总周数钳到末周', () {
      expect(repo.currentWeek(now: DateTime(2026, 1, 1)), 1);
      expect(repo.currentWeek(now: DateTime(2028, 1, 1)), 20);
    });

    test('手动设置周次优先于日期推算', () {
      repo.updateSettings(
        const AppSettings(activeSemesterId: '2026-2027-1', manualWeek: 8),
      );
      expect(repo.currentWeek(now: DateTime(2026, 9, 7)), 8);
    });
  });

  group('数据源操作', () {
    test('新增与更新数据源', () {
      repo.upsertSource(
        const SourceAccount(
          id: 'jwglxt',
          kind: SourceKind.jwglxt,
          label: '新教务',
          baseUrl: 'http://jwxt.swust.edu.cn',
        ),
      );
      repo.upsertSource(
        const SourceAccount(
          id: 'jwglxt',
          kind: SourceKind.jwglxt,
          label: '新教务（改）',
          baseUrl: 'http://jwxt.swust.edu.cn',
        ),
      );

      expect(doc.sources.length, 1);
      expect(doc.sources.first.label, '新教务（改）');
    });

    test('删除数据源会连带清除其课程与时段', () {
      repo.upsertSource(
        const SourceAccount(
          id: 'src1',
          kind: SourceKind.jwglxt,
          label: 'x',
          baseUrl: 'http://a',
        ),
      );
      repo.merge(
        FetchBundle(
          courses: [
            Course(
              id: 'c1',
              semesterId: '2026-2027-1',
              name: '高等数学',
              provenance: _p('src1', DateTime(2026, 12, 1)),
            ),
          ],
          sessions: [
            _session(
              courseId: 'c1',
              weekday: 1,
              start: 1,
              end: 2,
              weeks: {1},
              provenance: _p('src1', DateTime(2026, 12, 1)),
            ),
          ],
        ),
      );

      expect(doc.courses.length, 1);
      repo.removeSource('src1');
      expect(doc.courses, isEmpty);
      expect(doc.sessions, isEmpty);
    });
  });

  group('模型序列化往返', () {
    test('CourseSession 的周次能完整还原', () {
      final s = _session(
        courseId: 'c1',
        weekday: 3,
        start: 5,
        end: 6,
        weeks: {1, 2, 5, 6, 9},
      );
      final back = CourseSession.fromJson(s.toJson());
      expect(back.weeks, s.weeks);
      expect(back.weekday, 3);
      expect(back.startSlot, 5);
    });

    test('VaultDocument 整体往返不丢字段', () {
      doc.courses.add(
        const Course(
          id: 'c1',
          semesterId: '2026-2027-1',
          name: '高等数学',
          credit: 4.5,
        ),
      );
      doc.sources.add(
        const SourceAccount(
          id: 's1',
          kind: SourceKind.matrix,
          label: '老教务',
          baseUrl: 'https://matrix.dean.swust.edu.cn/acadmicManager/',
        ),
      );

      final back = VaultDocument.fromJson(doc.toJson());
      expect(back.courses.length, 1);
      expect(back.courses.first.credit, 4.5);
      expect(back.sources.first.kind, SourceKind.matrix);
      expect(back.sources.first.kind, SourceKind.matrix);
      expect(back.semesters.first.startDate, DateTime(2026, 9, 7));
    });

    test('clone 产生独立副本', () {
      doc.courses.add(
        const Course(id: 'c1', semesterId: '2026-2027-1', name: 'A'),
      );
      final copy = doc.clone();
      copy.courses.add(
        const Course(id: 'c2', semesterId: '2026-2027-1', name: 'B'),
      );
      expect(doc.courses.length, 1);
      expect(copy.courses.length, 2);
    });
  });

  group('索引缓存', () {
    CourseSession sess(String id, String sem, int weekday, int start) =>
        CourseSession(
          id: id,
          courseId: 'c1',
          semesterId: sem,
          weekday: weekday,
          startSlot: start,
          endSlot: start + 1,
          weeks: const {1, 2, 3},
        );

    test('sessionsAt 只返回该学期该天的课', () {
      final doc = VaultDocument(
        sessions: [
          sess('a', '2026-2027-1', 1, 1),
          sess('b', '2026-2027-1', 2, 1),
          sess('c', '2025-2026-1', 1, 1),
        ],
      );
      final repo = Repository(doc);

      final r = repo.sessionsAt('2026-2027-1', 1, 1);
      expect(r.map((s) => s.id), ['a']);
    });

    test('sessionsAt 结果按起始节次排序', () {
      final doc = VaultDocument(
        sessions: [
          sess('late', '2026-2027-1', 1, 5),
          sess('early', '2026-2027-1', 1, 1),
        ],
      );
      final repo = Repository(doc);
      final r = repo.sessionsAt('2026-2027-1', 1, 1);
      expect(r.map((s) => s.id), ['early', 'late']);
    });

    test('不在该周的课不返回', () {
      final doc = VaultDocument(
        sessions: [
          CourseSession(
            id: 'x',
            courseId: 'c1',
            semesterId: '2026-2027-1',
            weekday: 1,
            startSlot: 1,
            endSlot: 2,
            weeks: const {5, 6},
          ),
        ],
      );
      final repo = Repository(doc);
      expect(repo.sessionsAt('2026-2027-1', 1, 1), isEmpty);
      expect(repo.sessionsAt('2026-2027-1', 5, 1), hasLength(1));
    });

    test('merge 之后索引自动失效，能读到新数据', () {
      final doc = VaultDocument(sessions: [sess('old', '2026-2027-1', 1, 1)]);
      final repo = Repository(doc);

      // 先读一次，让索引建立
      expect(repo.sessionsAt('2026-2027-1', 1, 1), hasLength(1));

      // 合并一条新数据
      repo.merge(
        FetchBundle(sessions: [sess('new', '2026-2027-1', 1, 3)]),
        sourceId: 'src1',
      );

      final after = repo.sessionsAt('2026-2027-1', 1, 1);
      expect(
        after.map((s) => s.id),
        contains('new'),
        reason: 'merge 后索引必须失效，否则读到陈旧缓存',
      );
    });

    test('courseById 是 O(1) 且结果正确', () {
      final doc = VaultDocument(
        courses: [
          const Course(id: 'c1', semesterId: '2026-2027-1', name: '高数'),
          const Course(id: 'c2', semesterId: '2026-2027-1', name: '英语'),
        ],
      );
      final repo = Repository(doc);
      expect(repo.courseById('c1')?.name, '高数');
      expect(repo.courseById('c2')?.name, '英语');
      expect(repo.courseById('missing'), isNull);
    });

    test('coursesOf 按学期隔离', () {
      final doc = VaultDocument(
        courses: [
          const Course(id: 'c1', semesterId: '2026-2027-1', name: 'A'),
          const Course(id: 'c2', semesterId: '2025-2026-1', name: 'B'),
        ],
      );
      final repo = Repository(doc);
      expect(repo.coursesOf('2026-2027-1').map((c) => c.id), ['c1']);
      expect(repo.coursesOf('2025-2026-1').map((c) => c.id), ['c2']);
      expect(repo.coursesOf('不存在'), isEmpty);
    });
  });
}
