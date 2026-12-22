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

/// 编辑历史的纯内存状态与栈操作，不依赖 AppState。
class ScheduleEditHistoryStore {
  static const int maxEntries = 50;
  final List<ScheduleEditEntry> _undo = [];
  final List<ScheduleEditEntry> _redo = [];

  List<ScheduleEditEntry> get recentEdits => List.unmodifiable(_undo.reversed);
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  void record({
    required ScheduleEditKind kind,
    required String title,
    required String detail,
    required ScheduleEditSnapshot before,
    required ScheduleEditSnapshot after,
  }) {
    _undo.add(
      ScheduleEditEntry(
        id: 'edit-${DateTime.now().microsecondsSinceEpoch}',
        kind: kind,
        title: title,
        detail: detail,
        timestamp: DateTime.now(),
        before: before,
        after: after,
      ),
    );
    if (_undo.length > maxEntries) _undo.removeAt(0);
    _redo.clear();
  }

  ScheduleEditEntry? takeUndo() => _undo.isEmpty ? null : _undo.removeLast();
  ScheduleEditEntry? takeRedo() => _redo.isEmpty ? null : _redo.removeLast();
  void restoreUndo(ScheduleEditEntry entry) => _undo.add(entry);
  void restoreRedo(ScheduleEditEntry entry) => _redo.add(entry);
  void pushRedo(ScheduleEditEntry entry) => _redo.add(entry);
  void pushUndo(ScheduleEditEntry entry) => _undo.add(entry);
}
