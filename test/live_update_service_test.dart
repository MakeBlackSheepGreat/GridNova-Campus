import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/sync/live_update_service.dart';

void main() {
  final semester = Semester(
    id: 'term',
    name: 'Term',
    startDate: DateTime(2026, 8, 31),
    totalWeeks: 20,
  );

  Repository repository() => Repository(
    VaultDocument(
      semesters: [semester],
      courses: [
        const Course(
          id: 'course',
          semesterId: 'term',
          name: 'Synthetic course',
        ),
      ],
      sessions: [
        const CourseSession(
          id: 'session',
          courseId: 'course',
          semesterId: 'term',
          weekday: 1,
          startSlot: 1,
          endSlot: 2,
          weeks: {1},
          location: 'Room A',
        ),
      ],
    ),
  );

  test('returns the current course and its actual end time', () {
    final active = LiveUpdateService.activeCourse(
      repository(),
      DateTime(2026, 8, 31, 8, 10),
    );

    expect(active?.title, 'Synthetic course');
    expect(active?.subtitle, contains('Room A'));
    expect(active?.startedAt, DateTime(2026, 8, 31, 8));
    expect(active?.endsAt, DateTime(2026, 8, 31, 9, 40));
  });

  test('does not activate before class or after it ends', () {
    final repo = repository();

    expect(
      LiveUpdateService.activeCourse(repo, DateTime(2026, 8, 31, 7, 59)),
      isNull,
    );
    expect(
      LiveUpdateService.activeCourse(repo, DateTime(2026, 8, 31, 9, 40)),
      isNull,
    );
  });

  test('plans a future class window for Android alarm scheduling', () {
    final planned = LiveUpdateService.upcomingCourses(
      repository(),
      DateTime(2026, 8, 31, 7),
    );

    expect(planned, hasLength(1));
    expect(planned.single.startedAt, DateTime(2026, 8, 31, 8));
    expect(planned.single.endsAt, DateTime(2026, 8, 31, 9, 40));
  });
}
