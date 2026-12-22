/// 课表/日程编辑历史的不可变快照。仅保存与排程相关的四个列表，
/// 不携带账号、Cookie 或保险库密钥。
library;

import '../../data/models.dart';
import '../../data/vault.dart';

enum ScheduleEditKind {
  sessionAdjust,
  calendarAdd,
  calendarUpdate,
  calendarRemove,
  calendarBatchAdd,
  customCourseAdd,
  customCourseRemove,
}

class CalendarEventDraft {
  const CalendarEventDraft({
    required this.title,
    required this.startAt,
    required this.endAt,
    this.location,
    this.remindBeforeMinutes,
  });
  final String title;
  final DateTime startAt;
  final DateTime endAt;
  final String? location;
  final int? remindBeforeMinutes;
}

class ScheduleEditSnapshot {
  ScheduleEditSnapshot._({
    required this.courses,
    required this.sessions,
    required this.adjustmentHistory,
    required this.calendarEvents,
  });
  factory ScheduleEditSnapshot.capture(VaultDocument doc) =>
      ScheduleEditSnapshot._(
        courses: List.unmodifiable(doc.courses),
        sessions: List.unmodifiable(doc.sessions),
        adjustmentHistory: List.unmodifiable(doc.adjustmentHistory),
        calendarEvents: List.unmodifiable(doc.calendarEvents),
      );
  final List<Course> courses;
  final List<CourseSession> sessions;
  final List<AdjustmentHistoryEntry> adjustmentHistory;
  final List<CalendarEvent> calendarEvents;
}

class ScheduleEditEntry {
  const ScheduleEditEntry({
    required this.id,
    required this.kind,
    required this.title,
    required this.detail,
    required this.timestamp,
    required this.before,
    required this.after,
  });
  final String id;
  final ScheduleEditKind kind;
  final String title;
  final String detail;
  final DateTime timestamp;
  final ScheduleEditSnapshot before;
  final ScheduleEditSnapshot after;
}
