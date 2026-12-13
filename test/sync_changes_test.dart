import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/fetch/adapter.dart';
import 'package:gridnova_campus/sync/sync_changes.dart';
import 'package:gridnova_campus/sync/document_checkpoint.dart';

const source = 'source-a';
const currentTerm = '2026-2027-1';
const previousTerm = '2025-2026-2';

Provenance _origin(String id, [int day = 1]) =>
    Provenance(sourceId: id, fetchedAt: DateTime(2026, 12, day));

CourseSession _lesson({
  required String id,
  required String courseId,
  required String semesterId,
  required String sourceId,
  String? location,
  Set<int> weeks = const {1, 3},
  int weekday = 2,
}) => CourseSession(
  id: id,
  courseId: courseId,
  semesterId: semesterId,
  weekday: weekday,
  startSlot: 3,
  endSlot: 4,
  weeks: weeks,
  location: location,
  provenance: _origin(sourceId),
);

VaultDocument _document() => VaultDocument(
  semesters: [
    Semester(
      id: currentTerm,
      name: '当前学期',
      startDate: DateTime(2026, 9, 7),
      totalWeeks: 20,
    ),
    Semester(
      id: previousTerm,
      name: '历史学期',
      startDate: DateTime(2026, 2, 23),
      totalWeeks: 18,
    ),
  ],
  settings: const AppSettings(activeSemesterId: currentTerm),
);

void main() {
  test('同步写盘失败回滚完整数据且保持文档与列表引用', () {
    final doc = _document()
      ..courses.add(
        Course(
          id: 'original',
          semesterId: currentTerm,
          name: '原课程',
          provenance: _origin(source),
        ),
      )
      ..planCourses.add(const PlanCourse(courseName: '培养方案课程'));
    final repository = Repository(doc);
    final courseList = doc.courses;
    final checkpoint = SyncDocumentCheckpoint.capture(doc);

    repository.merge(
      FetchBundle(
        courses: [
          Course(
            id: 'incoming',
            semesterId: currentTerm,
            name: '新课程',
            provenance: _origin(source),
          ),
        ],
        profile: const StudentProfile(name: '临时变更'),
      ),
      sourceId: source,
    );
    doc.settings = const AppSettings(activeSemesterId: previousTerm);

    checkpoint.restore(doc);
    repository.invalidateIndex();

    expect(repository.document, same(doc));
    expect(doc.courses, same(courseList));
    expect(doc.courses.map((course) => course.id), ['original']);
    expect(doc.profile.name, isNull);
    expect(doc.settings.activeSemesterId, currentTerm);
    expect(doc.planCourses.single.courseName, '培养方案课程');
  });

  group('同步变更摘要', () {
    test('忽略抓取时间和同课程时段的返回顺序', () {
      final first = _document()
        ..courses.addAll([
          Course(
            id: 'c1',
            semesterId: currentTerm,
            name: '数学',
            teacher: '李老师',
            provenance: _origin(source),
          ),
        ])
        ..sessions.addAll([
          _lesson(
            id: 's1',
            courseId: 'c1',
            semesterId: currentTerm,
            sourceId: source,
            location: '东一教室',
          ),
          _lesson(
            id: 's2',
            courseId: 'c1',
            semesterId: currentTerm,
            sourceId: source,
            location: '西二教室',
            weekday: 4,
          ),
        ]);
      final second = _document()
        ..courses.addAll([
          Course(
            id: 'c1',
            semesterId: currentTerm,
            name: '数学',
            teacher: '李老师',
            provenance: _origin(source, 9),
          ),
        ])
        ..sessions.addAll([
          _lesson(
            id: 's2-different-id',
            courseId: 'c1',
            semesterId: currentTerm,
            sourceId: source,
            location: '西二教室',
            weekday: 4,
          ),
          _lesson(
            id: 's1-different-id',
            courseId: 'c1',
            semesterId: currentTerm,
            sourceId: source,
            location: '东一教室',
          ),
        ]);

      expect(
        SyncSnapshot.capture(
          first,
          source,
        ).changesTo(SyncSnapshot.capture(second, source)),
        isEmpty,
      );
    });

    test('报告地点周次成绩和考试的实际变化', () {
      final before = _document()
        ..courses.add(
          Course(
            id: 'c1',
            semesterId: currentTerm,
            name: '数学',
            provenance: _origin(source),
          ),
        )
        ..sessions.add(
          _lesson(
            id: 's1',
            courseId: 'c1',
            semesterId: currentTerm,
            sourceId: source,
            location: '东一教室',
          ),
        )
        ..grades.add(
          GradeRecord(
            id: 'g1',
            semesterId: currentTerm,
            courseName: '数学',
            score: 80,
            provenance: _origin(source),
          ),
        )
        ..exams.add(
          ExamRecord(
            id: 'e1',
            semesterId: currentTerm,
            courseName: '数学',
            examDate: DateTime(2027, 1, 4),
            location: 'A101',
            provenance: _origin(source),
          ),
        );
      final after = _document()
        ..courses.add(
          Course(
            id: 'c1',
            semesterId: currentTerm,
            name: '数学',
            provenance: _origin(source, 2),
          ),
        )
        ..sessions.add(
          _lesson(
            id: 's1-new',
            courseId: 'c1',
            semesterId: currentTerm,
            sourceId: source,
            location: '东二教室',
            weeks: const {1, 5},
          ),
        )
        ..grades.add(
          GradeRecord(
            id: 'g1',
            semesterId: currentTerm,
            courseName: '数学',
            score: 90,
            provenance: _origin(source, 2),
          ),
        )
        ..exams.add(
          ExamRecord(
            id: 'e1-rescheduled',
            semesterId: currentTerm,
            courseName: '数学',
            examDate: DateTime(2027, 1, 5),
            location: 'A102',
            provenance: _origin(source, 2),
          ),
        );

      final changes = SyncSnapshot.capture(
        before,
        source,
      ).changesTo(SyncSnapshot.capture(after, source));

      expect(
        changes.map((change) => change.category),
        containsAll(['上课安排', '成绩', '考试']),
      );
      final lesson = changes.singleWhere((change) => change.category == '上课安排');
      final exam = changes.singleWhere((c) => c.category == '考试');
      expect(exam.before, contains('2027-01-04'));
      expect(exam.after, contains('2027-01-05'));
      expect(lesson.before, contains('东一教室'));
      expect(lesson.after, contains('东二教室'));
      expect(lesson.before, contains('1,3'));
      expect(lesson.after, contains('1,5'));
    });

    test('新增和移除可见，仅包含所选来源的教务记录', () {
      final before = _document()
        ..courses.addAll([
          Course(
            id: 'old',
            semesterId: currentTerm,
            name: '旧课程',
            provenance: _origin(source),
          ),
          Course(
            id: 'other',
            semesterId: currentTerm,
            name: '其他来源',
            provenance: _origin('source-b'),
          ),
          Course(id: 'local', semesterId: currentTerm, name: '本地课程'),
        ]);
      final after = _document()
        ..courses.addAll([
          Course(
            id: 'new',
            semesterId: currentTerm,
            name: '新课程',
            provenance: _origin(source),
          ),
          Course(
            id: 'other',
            semesterId: currentTerm,
            name: '其他来源',
            provenance: _origin('source-b', 2),
          ),
          Course(id: 'local', semesterId: currentTerm, name: '本地课程'),
        ]);

      final changes = SyncSnapshot.capture(
        before,
        source,
      ).changesTo(SyncSnapshot.capture(after, source));

      expect(changes, hasLength(2));
      expect(changes.any((change) => change.before == '旧课程'), isTrue);
      expect(changes.any((change) => change.after == '新课程'), isTrue);
    });
  });

  test('轻量合并保留其他学期、其他来源及本地调课', () {
    final doc = _document()
      ..courses.addAll([
        Course(
          id: 'current-course',
          semesterId: currentTerm,
          name: '当前课程',
          provenance: _origin(source),
        ),
        Course(
          id: 'history-course',
          semesterId: previousTerm,
          name: '历史课程',
          provenance: _origin(source),
        ),
        Course(
          id: 'other-course',
          semesterId: currentTerm,
          name: '其他来源课程',
          provenance: _origin('source-b'),
        ),
      ])
      ..sessions.addAll([
        _lesson(
          id: 'current-session',
          courseId: 'current-course',
          semesterId: currentTerm,
          sourceId: source,
        ),
        _lesson(
          id: 'historical-session',
          courseId: 'history-course',
          semesterId: previousTerm,
          sourceId: source,
        ),
        _lesson(
          id: 'other-session',
          courseId: 'other-course',
          semesterId: currentTerm,
          sourceId: 'source-b',
        ),
        CourseSession(
          id: 'adjusted-session',
          courseId: 'current-course',
          semesterId: currentTerm,
          weekday: 5,
          startSlot: 5,
          endSlot: 6,
          weeks: const {1},
          provenance: _origin(Repository.customSourceId),
          adjustedFrom: 'current-course|2|3|4#1',
        ),
      ]);
    for (final term in [previousTerm, currentTerm]) {
      doc.grades.add(
        GradeRecord(
          id: 'g-$term',
          semesterId: term,
          courseName: '数学',
          score: 78,
          provenance: _origin(source),
        ),
      );
      doc.exams.add(
        ExamRecord(
          id: 'e-$term',
          semesterId: term,
          courseName: '数学',
          provenance: _origin(source),
        ),
      );
    }
    doc.exams.add(
      ExamRecord(
        id: 'custom',
        semesterId: currentTerm,
        courseName: '小测',
        isCustom: true,
        provenance: _origin(source),
      ),
    );
    final repository = Repository(doc);
    final incoming = CourseSession(
      id: 'fresh-session',
      courseId: 'current-course',
      semesterId: currentTerm,
      weekday: 3,
      startSlot: 1,
      endSlot: 2,
      weeks: const {1},
      provenance: _origin(source, 3),
    );

    repository.merge(
      FetchBundle(
        courses: [
          Course(
            id: 'current-course',
            semesterId: currentTerm,
            name: '当前课程',
            provenance: _origin(source, 3),
          ),
        ],
        sessions: [incoming],
        grades: [
          GradeRecord(
            id: 'g-$currentTerm',
            semesterId: currentTerm,
            courseName: '数学',
            score: 90,
            provenance: _origin(source, 3),
          ),
        ],
        exams: [
          ExamRecord(
            id: 'fresh-exam',
            semesterId: currentTerm,
            courseName: '数学',
            provenance: _origin(source, 3),
          ),
        ],
      ),
      sourceId: source,
    );

    expect(repository.gradesOf(previousTerm).single.score, 78);
    expect(repository.gradesOf(currentTerm).single.score, 90);
    expect(
      doc.exams.map((e) => e.id),
      unorderedEquals(['custom', 'e-$previousTerm', 'fresh-exam']),
    );
    expect(
      doc.sessions.map((session) => session.id),
      containsAll([
        'fresh-session',
        'historical-session',
        'other-session',
        'adjusted-session',
      ]),
    );
    expect(
      doc.courses.map((course) => course.id),
      containsAll(['history-course', 'other-course', 'current-course']),
    );
    expect(
      doc.sessions.any((session) => session.id == 'current-session'),
      isFalse,
    );
  });

  test('FetchBundle 合并保留学籍与两类培养方案数据', () {
    final first = FetchBundle(
      profile: const StudentProfile(name: '学生'),
      planCourses: const [PlanCourse(courseName: '计划课程')],
    );
    final second = FetchBundle(
      profile: const StudentProfile(major: '软件工程'),
      planRequirements: const [PlanRequirement(id: 'r1', name: '专业必修')],
    );

    first.merge(second);

    expect(first.profile?.name, '学生');
    expect(first.profile?.major, '软件工程');
    expect(first.planCourses.single.courseName, '计划课程');
    expect(first.planRequirements.single.name, '专业必修');
    expect(first.isEmpty, isFalse);
  });
}
