/// 课表上下文摘要：只向模型提供回答当前问题所需的最小本地排程信息。
library;

import '../../ui/state/app_state.dart';

String buildTimetableContext(AppState state) {
  final sem = state.semester;
  if (sem == null) return '';
  final week = state.selectedWeek.clamp(1, sem.totalWeeks);
  final day = state.selectedTimetableDay.clamp(1, 7);
  final dayName = '一二三四五六日'[day - 1];
  final sessions = state.sessionsAtWeek(week, day);
  final buffer = StringBuffer();
  buffer.writeln('当前学期：${sem.name}（共 ${sem.totalWeeks} 周）');
  buffer.writeln('当前选中：第 $week 周，星期$dayName');
  if (sessions.isEmpty) {
    buffer.writeln('该日课程：无');
  } else {
    buffer.writeln('该日课程（${sessions.length} 节）：');
    for (final s in sessions.take(20)) {
      final course =
          state.repository?.courseById(s.courseId)?.name ?? s.courseId;
      buffer.writeln(
        '- $course：第${s.startSlot}-${s.endSlot}节${s.location == null ? '' : ' · ${s.location}'}',
      );
    }
  }
  final today = state.todaySessions;
  buffer.writeln(
    '今天课程：${today.isEmpty ? '无' : today.map((s) => state.repository?.courseById(s.courseId)?.name ?? s.courseId).join('、')}',
  );
  return buffer.toString().trim();
}
