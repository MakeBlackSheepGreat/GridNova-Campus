import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/ui/timetable_view_models.dart';

CourseSession s(String id, int weekday, int start, int end) => CourseSession(
  id: id,
  courseId: 'c',
  semesterId: 'sem',
  weekday: weekday,
  startSlot: start,
  endSlot: end,
  weeks: const {1},
);

void main() {
  test('课表时段分组按起止节次合并并按起始节次排序', () {
    final groups = groupSessionsBySlot([
      s('b', 1, 3, 4),
      s('a', 2, 1, 2),
      s('c', 3, 3, 4),
    ]);
    expect(groups.map((g) => g.startSlot), [1, 3]);
    expect(groups.first.sessions.single.id, 'a');
    expect(groups.last.sessions.map((e) => e.id), ['b', 'c']);
  });
}
