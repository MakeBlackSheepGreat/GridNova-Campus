import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';

void main() {
  final examDate = DateTime(2026, 12, 12);
  ExamRecord exam({String? start, String? end, DateTime? date}) => ExamRecord(
    id: 'exam',
    semesterId: 'fall',
    courseName: '物理',
    examDate: date ?? examDate,
    startTime: start,
    endTime: end,
  );

  test('classifies future, ongoing and finished exams by their times', () {
    final record = exam(start: '10:00', end: '11:30');
    expect(record.phaseAt(DateTime(2026, 12, 12, 9, 59)), ExamPhase.upcoming);
    expect(record.phaseAt(DateTime(2026, 12, 12, 10, 45)), ExamPhase.ongoing);
    expect(record.phaseAt(DateTime(2026, 12, 12, 11, 30)), ExamPhase.finished);
  });

  test('keeps missing and malformed times in the pending group', () {
    expect(exam().phaseAt(DateTime(2026, 12, 12, 14)), ExamPhase.pending);
    expect(exam(start: '25:70').startsAt, isNull);
    expect(
      exam(start: '25:70').phaseAt(DateTime(2026, 12, 12)),
      ExamPhase.pending,
    );
    expect(exam(date: null).phaseAt(DateTime(2026, 12, 12)), ExamPhase.pending);
  });

  test(
    'an examination without a valid end time stays identifiable as pending after start',
    () {
      expect(
        exam(start: '09:00').phaseAt(DateTime(2026, 12, 12, 10)),
        ExamPhase.pending,
      );
    },
  );

  test('past exam dates are finished, even when their time is pending', () {
    expect(
      exam(date: DateTime(2026, 12, 11)).phaseAt(DateTime(2026, 12, 12)),
      ExamPhase.finished,
    );
  });
}
