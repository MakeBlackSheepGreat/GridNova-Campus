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
}
