import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/ui/exams_page.dart';

void main() {
  test(
    'nearest upcoming exam is selected once and pending exams are excluded',
    () {
      final now = DateTime(2026, 12, 13, 10);
      final exams = [
        ExamRecord(
          id: 'later',
          semesterId: 's',
          courseName: 'Later',
          examDate: DateTime(2026, 12, 15),
          startTime: '09:00',
        ),
        ExamRecord(
          id: 'pending',
          semesterId: 's',
          courseName: 'Pending',
          examDate: DateTime(2026, 12, 14),
        ),
        ExamRecord(
          id: 'nearest',
          semesterId: 's',
          courseName: 'Nearest',
          examDate: DateTime(2026, 12, 14),
          startTime: '08:00',
        ),
      ];
      expect(nearestUpcomingExam(exams, now)?.id, 'nearest');
      expect(nearestUpcomingExam(const [], now), isNull);
    },
  );

  test('exam-linked review metadata survives serialization', () {
    final event = CalendarEvent(
      id: 'review',
      title: 'Calculus review',
      startAt: DateTime(2026, 12, 13, 19),
      endAt: DateTime(2026, 12, 13, 20, 30),
      relatedExamId: 'exam-1',
      relatedExamAt: DateTime(2026, 12, 15, 9),
      completed: true,
    );
    final restored = CalendarEvent.fromJson(event.toJson());
    expect(restored.relatedExamId, 'exam-1');
    expect(restored.relatedExamAt, DateTime(2026, 12, 15, 9));
    expect(restored.completed, isTrue);
    expect(
      reviewExamDateChanged(
        restored,
        ExamRecord(
          id: 'exam-1',
          semesterId: 's',
          courseName: 'Calculus',
          examDate: DateTime(2026, 12, 16),
          startTime: '09:00',
        ),
      ),
      isTrue,
    );
    expect(
      reviewExamDateChanged(
        restored,
        ExamRecord(
          id: 'exam-1',
          semesterId: 's',
          courseName: 'Calculus',
          examDate: DateTime(2026, 12, 15),
          startTime: '14:00',
        ),
      ),
      isFalse,
    );
  });
}
