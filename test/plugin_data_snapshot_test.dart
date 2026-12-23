import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_data_snapshot.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

void main() {
  test('data.read 快照提供中性只读课表数据聚合与列表', () {
    final state = AppState();
    addTearDown(state.dispose);
    final snapshot = buildPluginDataSnapshot(state);
    expect(snapshot['gradeCount'], 0);
    expect(snapshot['examCount'], 0);
    expect(snapshot['courseCount'], 0);
    expect(snapshot['sessionCount'], 0);
    expect(snapshot['gpa'], isA<double>());
    expect(snapshot['weightedAverage'], isA<double>());
    expect(snapshot['grades'], isA<List<Object?>>());
    expect(snapshot['exams'], isA<List<Object?>>());
    expect(snapshot['courses'], isA<List<Object?>>());
    expect(snapshot['sessions'], isA<List<Object?>>());
    expect(snapshot['creditRate'], isA<double>());
    expect(snapshot['creditProgressText'], isA<String>());
    expect(snapshot['hasPlan'], isA<bool>());
    expect(snapshot['calendarEventCount'], 0);
    expect(snapshot['calendarEvents'], isA<List<Object?>>());
    expect(snapshot['planCourseCount'], 0);
    expect(snapshot['completedPlanCourseCount'], 0);
    expect(snapshot['planCourses'], isA<List<Object?>>());
    expect(snapshot['requiredGpa'], isA<double>());
    expect(snapshot['requiredGpaText'], isA<String>());
    expect(snapshot['numericGradeCount'], 0);
    expect(snapshot['analysisSummary'], isA<String>());
    expect(snapshot['bucket90Text'], contains('0'));
    expect(snapshot['semesterCount'], 0);
    expect(snapshot['semesters'], isA<List<Object?>>());
    expect(snapshot['planRequirementCount'], 0);
    expect(snapshot['planRequirements'], isA<List<Object?>>());
  });
}
