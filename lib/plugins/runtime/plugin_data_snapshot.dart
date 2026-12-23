/// 外部插件 v2 的只读课表数据快照：只有声明 data.read 权限的已启用插件可读取。
library;

import '../../data/models.dart';
import '../../ui/state/app_state.dart';

Map<String, Object?> buildPluginDataSnapshot(AppState state) {
  final grades = state.grades;
  final exams = state.exams;
  final courses = state.courses;
  final sessions = state.sessions;
  final stats = state.currentStats;
  return {
    'gradeCount': grades.length,
    'examCount': exams.length,
    'courseCount': courses.length,
    'sessionCount': sessions.length,
    'gpa': stats.gpa,
    'weightedAverage': stats.weightedAverage,
    'totalCredit': stats.totalCredit,
    'earnedCredit': stats.earnedCredit,
    'failedCount': stats.failedCount,
    'planTotalCredit': state.planTotalCredit,
    'planEarnedCredit': state.earnedCredit,
    'remainingCredit': state.remainingCredit,
    'creditRate': state.planTotalCredit <= 0
        ? 0.0
        : (state.earnedCredit / state.planTotalCredit)
              .clamp(0.0, 1.0)
              .toDouble(),
    'creditProgressText':
        '${state.earnedCredit.toStringAsFixed(1)} / ${state.planTotalCredit.toStringAsFixed(1)}',
    'hasPlan': state.hasPlan,
    'grades': [for (final g in grades) _grade(g)],
    'exams': [for (final e in exams) _exam(e)],
    'courses': [for (final c in courses) _course(c)],
    'sessions': [for (final s in sessions) _session(s)],
  };
}

Map<String, Object?> _grade(GradeRecord g) => {
  'id': g.id,
  'courseName': g.courseName,
  'semesterId': g.semesterId,
  'score': g.score,
  'scoreText': g.scoreText,
  'credit': g.credit,
  'gradePoint': g.gradePoint,
  'courseType': g.courseType,
  'passed': g.passed,
};

Map<String, Object?> _exam(ExamRecord e) => {
  'id': e.id,
  'courseName': e.courseName,
  'semesterId': e.semesterId,
  'examDate': e.examDate?.toIso8601String(),
  'startTime': e.startTime,
  'endTime': e.endTime,
  'location': e.location,
  'seatNo': e.seatNo,
  'examBatch': e.examBatch,
  'examType': e.examType,
};

Map<String, Object?> _course(Course c) => {
  'id': c.id,
  'name': c.name,
  'teacher': c.teacher,
  'credit': c.credit,
  'courseType': c.courseType,
  'semesterId': c.semesterId,
};

Map<String, Object?> _session(CourseSession s) => {
  'id': s.id,
  'courseId': s.courseId,
  'semesterId': s.semesterId,
  'weekday': s.weekday,
  'startSlot': s.startSlot,
  'endSlot': s.endSlot,
  'weeks': s.weeks,
  'location': s.location,
  'teacher': s.teacher,
};
