import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

class _Fixture extends AppState {
  _Fixture(this.repo);
  final Repository repo;

  @override
  Repository get repository => repo;

  @override
  Semester get semester => repo.document.semesters.first;

  @override
  int get selectedWeek => 1;

  @override
  bool get showWeekend => false;

  @override
  bool get smartWeekend => true;
}

void main() {
  late VaultDocument document;
  late Repository repository;
  late Semester semester;
  late _Fixture state;

  setUp(() {
    semester = Semester(
      id: 'term',
      name: '学期',
      startDate: DateTime(2026, 9, 7),
      totalWeeks: 18,
    );
    document = VaultDocument(semesters: [semester]);
    repository = Repository(document);
    state = _Fixture(repository);
  });

  test('周末有课程时智能展开，没有周末内容时保持折叠', () {
    expect(state.showWeekendInGrid, isFalse);
    document.courses.add(Course(id: 'c', semesterId: 'term', name: '实验课'));
    document.sessions.add(
      CourseSession(
        id: 's',
        courseId: 'c',
        semesterId: 'term',
        weekday: 6,
        startSlot: 1,
        endSlot: 2,
        weeks: const {1},
      ),
    );
    repository.invalidateIndex();
    expect(state.showWeekendInGrid, isTrue);
  });

  test('周末考试或自建日程也会智能展开', () {
    final saturday = semester.dateOf(1, 6);
    document.exams.add(
      ExamRecord(
        id: 'exam',
        semesterId: 'term',
        courseName: '考试',
        examDate: saturday,
      ),
    );
    expect(state.showWeekendInGrid, isTrue);
    document.exams.clear();
    document.calendarEvents.add(
      CalendarEvent(
        id: 'event',
        title: '活动',
        startAt: saturday.add(const Duration(hours: 10)),
        endAt: saturday.add(const Duration(hours: 11)),
      ),
    );
    expect(state.showWeekendInGrid, isTrue);
  });
}
