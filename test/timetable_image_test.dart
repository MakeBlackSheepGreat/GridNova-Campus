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
        schedule: Schedule.defaults,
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

  test('整学期课表周次文案处理范围、单双周与每周', () {
    expect(formatTimetableWeeks({}), '每周');
    expect(formatTimetableWeeks({3}), '3周');
    expect(formatTimetableWeeks({1, 2, 3, 4}), '1-4周');
    expect(formatTimetableWeeks({1, 3, 5, 7}), '1-7单周');
    expect(formatTimetableWeeks({2, 4, 6, 8}), '2-8双周');
    expect(formatTimetableWeeks({1, 3, 5, 8, 9}), '1,3,5,8-9周');
    expect(formatTimetableWeeks({1, 2, 3, 5, 7}), '1-3,5,7周');
  });

  testWidgets('整学期课表汇总单双周课程并生成 PNG', (tester) async {
    final semester = Semester(
      id: 'term',
      name: '秋季学期',
      startDate: DateTime(2026, 9, 7),
      totalWeeks: 16,
    );
    const odd = Course(id: 'odd', semesterId: 'term', name: '单周物理');
    const even = Course(id: 'even', semesterId: 'term', name: '双周化学');
    const oddSession = CourseSession(
      id: 'odd-1',
      courseId: 'odd',
      semesterId: 'term',
      weekday: 1,
      startSlot: 1,
      endSlot: 2,
      weeks: {1, 3, 5, 7, 9, 11, 13, 15},
    );
    const evenSession = CourseSession(
      id: 'even-1',
      courseId: 'even',
      semesterId: 'term',
      weekday: 1,
      startSlot: 1,
      endSlot: 2,
      weeks: {2, 4, 6, 8, 10, 12, 14, 16},
    );
    final images = await tester.runAsync(() async {
      Future<Uint8List> render(List<CourseSession> sessions) =>
          renderSemesterTimetableImage(
            semester: semester,
            schedule: Schedule.defaults,
            courses: {odd.id: odd, even.id: even},
            sessions: sessions,
            showTeacher: false,
            showLocation: false,
          );
      return (
        await render(const [oddSession, evenSession]),
        await render(const [oddSession]),
        await render(const [evenSession]),
      );
    });
    expect(images, isNotNull);
    final (both, oddOnly, evenOnly) = images!;
    expect(both.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
    expect(both, isNot(equals(oddOnly)));
    expect(both, isNot(equals(evenOnly)));
    expect(oddOnly, isNot(equals(evenOnly)));
  });

  testWidgets('整学期课表同格重叠课程分栏绘制不互相覆盖', (tester) async {
    final semester = Semester(
      id: 'term',
      name: '秋季学期',
      startDate: DateTime(2026, 9, 7),
      totalWeeks: 16,
    );
    const course = Course(id: 'course', semesterId: 'term', name: '大学英语');
    const first = CourseSession(
      id: 'session-1',
      courseId: 'course',
      semesterId: 'term',
      weekday: 2,
      startSlot: 3,
      endSlot: 4,
      weeks: {1, 2, 3, 4},
    );
    const second = CourseSession(
      id: 'session-2',
      location: '教室2',
      courseId: 'course',
      semesterId: 'term',
      weekday: 2,
      startSlot: 3,
      endSlot: 4,
      weeks: {1, 2, 3, 4},
    );
    final images = await tester.runAsync(() async {
      Future<Uint8List> render(List<CourseSession> sessions) =>
          renderSemesterTimetableImage(
            semester: semester,
            schedule: Schedule.defaults,
            courses: {course.id: course},
            sessions: sessions,
            showTeacher: false,
            showLocation: false,
          );
      final merged = await render([
        first.copyWith(weeks: {1, 2}),
        second.copyWith(weeks: {3, 4, 19}),
        first.copyWith(weeks: {17}),
      ]);
      final distinct = await renderSemesterTimetableImage(
        semester: semester,
        schedule: Schedule.defaults,
        courses: {course.id: course},
        sessions: [first, second],
        showTeacher: false,
        showLocation: true,
      );
      return (await render(const [first]), merged, distinct);
    });
    expect(images, isNotNull);
    final (single, merged, distinct) = images!;
    expect(single.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
    expect(merged, equals(single));
    expect(distinct, isNot(equals(single)));
  });

  testWidgets('整学期课表隐藏教师地点不泄露，地点使用清洗地址', (tester) async {
    final semester = Semester(
      id: 'term',
      name: '秋季学期',
      startDate: DateTime(2026, 9, 7),
      totalWeeks: 16,
    );
    const course = Course(id: 'lab', semesterId: 'term', name: '大学物理实验');
    const session = CourseSession(
      id: 'aes-1',
      courseId: 'lab',
      semesterId: 'term',
      weekday: 3,
      startSlot: 5,
      endSlot: 6,
      weeks: {1, 2, 3, 4, 5, 6, 7, 8},
      teacher: '张老师',
      location: '东区东九综合楼东九3-10',
    );
    const stripped = CourseSession(
      id: 'aes-1',
      courseId: 'lab',
      semesterId: 'term',
      weekday: 3,
      startSlot: 5,
      endSlot: 6,
      weeks: {1, 2, 3, 4, 5, 6, 7, 8},
    );
    const cleaned = CourseSession(
      id: 'aes-1',
      courseId: 'lab',
      semesterId: 'term',
      weekday: 3,
      startSlot: 5,
      endSlot: 6,
      weeks: {1, 2, 3, 4, 5, 6, 7, 8},
      teacher: '张老师',
      location: '东九3-10',
    );
    final images = await tester.runAsync(() async {
      Future<Uint8List> render(
        CourseSession item, {
        required bool teacher,
        required bool location,
      }) => renderSemesterTimetableImage(
        semester: semester,
        schedule: Schedule.defaults,
        courses: {course.id: course},
        sessions: [item],
        showTeacher: teacher,
        showLocation: location,
      );
      return (
        await render(session, teacher: false, location: false),
        await render(stripped, teacher: false, location: false),
        await render(session, teacher: true, location: false),
        await render(session, teacher: false, location: true),
        await render(session, teacher: true, location: true),
        await render(cleaned, teacher: false, location: true),
      );
    });
    expect(images, isNotNull);
    final (
      hidden,
      strippedHidden,
      teacherOnly,
      locationOnly,
      both,
      cleanedLocation,
    ) = images!;
    expect(hidden, equals(strippedHidden));
    expect(teacherOnly, isNot(equals(hidden)));
    expect(locationOnly, isNot(equals(hidden)));
    expect(both, isNot(equals(teacherOnly)));
    expect(both, isNot(equals(locationOnly)));
    expect(cleanedLocation, equals(locationOnly));
  });
}
