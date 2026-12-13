import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/core/campus_time.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/timetable_image.dart';

void main() {
  testWidgets('课表图片能生成 PNG，默认隐藏教师与地点', (tester) async {
    final semester = Semester(
      id: 'term',
      name: '秋季学期',
      startDate: DateTime(2026, 9, 7),
      totalWeeks: 20,
    );
    const course = Course(id: 'course', semesterId: 'term', name: '高等数学');
    const session = CourseSession(
      id: 'session',
      courseId: 'course',
      semesterId: 'term',
      weekday: 1,
      startSlot: 1,
      endSlot: 2,
      weeks: {1},
      teacher: '张老师',
      location: '东三教学楼',
    );
    final images = await tester.runAsync(() async {
      Future<Uint8List> render({
        required bool teacher,
        required bool location,
      }) => renderTimetableImage(
        semester: semester,
        schedule: Schedule.swust,
        week: 1,
        courses: {course.id: course},
        sessions: const [session],
        showTeacher: teacher,
        showLocation: location,
      );
      return (
        await render(teacher: false, location: false),
        await render(teacher: true, location: false),
        await render(teacher: false, location: true),
        await render(teacher: true, location: true),
      );
    });
    expect(images, isNotNull);
    final (hidden, teacherOnly, locationOnly, both) = images!;
    expect(hidden, isA<Uint8List>());
    expect(hidden.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
    expect(teacherOnly, isNot(equals(hidden)));
    expect(locationOnly, isNot(equals(hidden)));
    expect(both, isNot(equals(teacherOnly)));
    expect(both, isNot(equals(locationOnly)));
  });
}
