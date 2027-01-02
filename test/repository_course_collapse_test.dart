import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/fetch/adapter.dart';

/// 同一门课的课程行被写过两次（id 不同）时，合并后必须只剩一条。
///
/// 真机现象（2027-01-02，插件 0.5.28）：课程列表「共 32 门课」里 7 对同名——
/// 教务课程号当 id 的历史行、按「学期 + 课程名」派生的新行各留一条，
/// 时段还各挂各的。这里钉住收敛行为：保留挂时段最多的一条，其余删除，
/// 时段改挂到保留行，且改挂后同签名时段不再重复。
void main() {
  const sourceId = 'cn.swust.campus-v2';
  final semesterId = '2026-2027-1';

  VaultDocument docWithDuplicates() => VaultDocument(
    semesters: [
      Semester(
        id: semesterId,
        name: '2026-2027学年第一学期',
        startDate: DateTime(2026, 9, 1),
        totalWeeks: 20,
      ),
    ],
    courses: [
      // 旧规则留下的行：id 是教务课程号，挂着两个时段。
      Course(
        id: 'KCH0001',
        semesterId: semesterId,
        name: '复变函数与积分变换',
        provenance: Provenance(sourceId: sourceId, fetchedAt: DateTime(2026, 12, 1)),
      ),
      // 新规则派生出来的行：没有时段。
      Course(
        id: 'plugin-course-derived',
        semesterId: semesterId,
        name: '复变函数与积分变换',
        provenance: Provenance(sourceId: sourceId, fetchedAt: DateTime(2027, 1, 2)),
      ),
    ],
    sessions: [
      CourseSession(
        id: 's1',
        courseId: 'KCH0001',
        semesterId: semesterId,
        weekday: 1,
        startSlot: 9,
        endSlot: 10,
        weeks: const {1, 2},
      ),
      CourseSession(
        id: 's2',
        courseId: 'KCH0001',
        semesterId: semesterId,
        weekday: 3,
        startSlot: 1,
        endSlot: 2,
        weeks: const {1, 2},
      ),
    ],
  );

  test('同名课程合并成一条，时段改挂到保留的那条', () {
    final doc = docWithDuplicates();
    final repo = Repository(doc);

    // 触发一次带课程数据的合并（内容本身不重要，关键是有课程写回）。
    repo.merge(
      FetchBundle(
        courses: [
          Course(
            id: 'plugin-course-derived',
            semesterId: semesterId,
            name: '复变函数与积分变换',
          ),
        ],
      ),
      sourceId: sourceId,
    );

    final courses = repo.coursesOf(semesterId);
    expect(courses, hasLength(1), reason: '同一门课不能留两条');
    expect(courses.single.name, '复变函数与积分变换');

    final sessions = repo.sessionsOf(semesterId);
    expect(sessions, hasLength(2), reason: '两个不同节次的时段都要保留');
    for (final session in sessions) {
      expect(
        session.courseId,
        courses.single.id,
        reason: '时段必须挂到保留下来的课程行，否则课表上又是一格空课',
      );
    }
  });

  test('改挂后签名相同的时段只留一条', () {
    final doc = docWithDuplicates();
    doc.sessions.add(
      CourseSession(
        id: 's3',
        courseId: 'plugin-course-derived',
        semesterId: semesterId,
        weekday: 1,
        startSlot: 9,
        endSlot: 10,
        weeks: const {1, 2},
      ),
    );
    final repo = Repository(doc);
    repo.merge(
      FetchBundle(
        courses: [
          Course(
            id: 'plugin-course-derived',
            semesterId: semesterId,
            name: '复变函数与积分变换',
          ),
        ],
      ),
      sourceId: sourceId,
    );
    expect(
      repo.sessionsOf(semesterId),
      hasLength(2),
      reason: '同一门课同星期同节次同周次的时段不能因为改挂变成两条',
    );
  });

  test('自定义课程不参与同名合并', () {
    final doc = docWithDuplicates();
    doc.courses.add(
      Course(
        id: 'custom-1',
        semesterId: semesterId,
        name: '复变函数与积分变换',
        provenance: Provenance(
          sourceId: 'custom',
          fetchedAt: DateTime(2027, 1, 2),
        ),
      ),
    );
    final repo = Repository(doc);
    repo.merge(
      FetchBundle(
        courses: [
          Course(
            id: 'plugin-course-derived',
            semesterId: semesterId,
            name: '复变函数与积分变换',
          ),
        ],
      ),
      sourceId: sourceId,
    );
    expect(
      repo.coursesOf(semesterId),
      hasLength(2),
      reason: '用户自建的同名课程是正当记录，不能被同步合并掉',
    );
  });

  test('同名但教师不同的课程不合并', () {
    final doc = VaultDocument(
      semesters: [
        Semester(
          id: semesterId,
          name: '2026-2027学年第一学期',
          startDate: DateTime(2026, 9, 1),
          totalWeeks: 20,
        ),
      ],
      courses: [
        Course(
          id: 'KCH0002',
          semesterId: semesterId,
          name: '形势与政策3(四年制)',
          teacher: '杨慧',
          provenance: Provenance(sourceId: sourceId, fetchedAt: DateTime(2026, 12, 1)),
        ),
        Course(
          id: 'plugin-course-other',
          semesterId: semesterId,
          name: '形势与政策3(四年制)',
          teacher: '李四',
          provenance: Provenance(sourceId: sourceId, fetchedAt: DateTime(2027, 1, 2)),
        ),
      ],
      sessions: [
        CourseSession(
          id: 's10',
          courseId: 'KCH0002',
          semesterId: semesterId,
          weekday: 4,
          startSlot: 7,
          endSlot: 8,
          weeks: const {1},
        ),
      ],
    );
    final repo = Repository(doc);
    repo.merge(
      FetchBundle(
        courses: [
          Course(
            id: 'KCH0002',
            semesterId: semesterId,
            name: '形势与政策3(四年制)',
            teacher: '杨慧',
          ),
        ],
      ),
      sourceId: sourceId,
    );
    expect(
      repo.coursesOf(semesterId),
      hasLength(2),
      reason: '同名不同教师是两个教学班，合并会抹掉其中一个班的课表',
    );
  });
}