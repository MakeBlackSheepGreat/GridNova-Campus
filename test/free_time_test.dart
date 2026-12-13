import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/free_time.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/data/vault.dart';

void main() {
  test(
    'free-time query counts effective courses, exams and overlapping events',
    () {
      final semester = Semester(
        id: 'fall',
        name: 'Fall',
        startDate: DateTime(2026, 12, 7),
        totalWeeks: 18,
      );
      final repository = Repository(
        VaultDocument(
          semesters: [semester],
          courses: [Course(id: 'c', semesterId: 'fall', name: 'Course')],
          sessions: [
            CourseSession(
              id: 's',
              courseId: 'c',
              semesterId: 'fall',
              weekday: 1,
              startSlot: 1,
              endSlot: 1,
              weeks: const {1},
            ),
          ],
          calendarEvents: [
            CalendarEvent(
              id: 'event',
              title: 'Appointment',
              startAt: DateTime(2026, 12, 6, 23, 30),
              endAt: DateTime(2026, 12, 7, 8, 30),
            ),
            CalendarEvent(
              id: 'overlap',
              title: 'Follow-up',
              startAt: DateTime(2026, 12, 7, 8, 15),
              endAt: DateTime(2026, 12, 7, 9),
            ),
          ],
          exams: [
            ExamRecord(
              id: 'exam',
              semesterId: 'fall',
              courseName: 'Exam',
              examDate: DateTime(2026, 12, 7),
              startTime: '10:00',
              endTime: '12:00',
            ),
          ],
          settings: const AppSettings(activeSemesterId: 'fall'),
        ),
      );

      final result = queryFreeTime(
        repository,
        repository.schedule,
        DateTime(2026, 12, 7),
        minMinutes: 30,
      );

      expect(result.busy.map((item) => item.title), [
        'Course、Appointment、Follow-up',
        'Exam',
      ]);
      expect(result.busy.first.start, DateTime(2026, 12, 7, 8));
      expect(result.busy.first.end, DateTime(2026, 12, 7, 9));
      expect(result.free.first.start, DateTime(2026, 12, 7, 9));
      expect(result.free.first.end, DateTime(2026, 12, 7, 10));
      expect(result.free.any((slot) => slot.start.hour == 12), isTrue);
    },
  );

  test('minimum duration filters short gaps and invalid queries fail fast', () {
    final repository = Repository(VaultDocument());
    final result = queryFreeTime(
      repository,
      repository.schedule,
      DateTime(2026, 12, 13),
      minMinutes: 120,
    );
    expect(result.free, hasLength(1));
    expect(
      () => queryFreeTime(
        repository,
        repository.schedule,
        DateTime.now(),
        minMinutes: 0,
      ),
      throwsArgumentError,
    );
  });
}
