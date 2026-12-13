import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/ui/timetable_grid.dart';

void main() {
  testWidgets('hiding dates retains weekday names on a compact screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final semester = Semester(
      id: 'fall',
      name: 'Fall',
      startDate: DateTime(2026, 9, 1),
      totalWeeks: 20,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WeekdayBar(
            week: 6,
            semester: semester,
            days: 7,
            today: DateTime(2026, 10, 12),
            gutterWidth: 34,
            showDate: false,
          ),
        ),
      ),
    );
    expect(find.byType(DayCell), findsNWidgets(7));
    expect(find.text('--'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('单日视图日期栏显示所选的周末日期', (tester) async {
    final semester = Semester(
      id: 'fall',
      name: 'Fall',
      startDate: DateTime(2026, 9, 7),
      totalWeeks: 20,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WeekdayBar(
            week: 1,
            semester: semester,
            days: 1,
            startWeekday: 6,
            today: DateTime(2026, 9, 7),
            gutterWidth: 0,
          ),
        ),
      ),
    );
    expect(find.byType(DayCell), findsOneWidget);
    expect(find.text('六'), findsOneWidget);
    expect(find.text('9/12'), findsOneWidget);
  });
}
