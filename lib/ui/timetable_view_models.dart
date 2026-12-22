/// TimetablePage 的纯展示辅助：无状态、可单独测试。
library;

import '../data/models.dart';
import 'state/app_state.dart';

class TimetableSlotGroup {
  TimetableSlotGroup(this.sessions);
  final List<CourseSession> sessions;
  int get startSlot => sessions.first.startSlot;
}

List<TimetableSlotGroup> groupSessionsBySlot(List<CourseSession> sessions) {
  final map = <String, List<CourseSession>>{};
  for (final s in sessions) {
    final key = '${s.startSlot}-${s.endSlot}';
    map.putIfAbsent(key, () => []).add(s);
  }
  final groups = <TimetableSlotGroup>[];
  for (final entry in map.entries) {
    final list = entry.value
      ..sort((a, b) => a.startSlot.compareTo(b.startSlot));
    groups.add(TimetableSlotGroup(list));
  }
  groups.sort((a, b) => a.startSlot.compareTo(b.startSlot));
  return groups;
}

/// 「这节是从哪调来的」文案。普通格子返回 null。
String? originHintFor(AppState state, CourseSession session) {
  final origin = state.originOfAdjusted(session);
  if (origin == null) return null;
  final (weekday, startSlot, endSlot, from, open) = origin;
  const names = ['一', '二', '三', '四', '五', '六', '日'];
  final slotText = endSlot > startSlot
      ? '第 $startSlot-$endSlot 节'
      : '第 $startSlot 节';
  final rangeText = open ? '第 $from 周起' : '第 $from 周';
  return '这节是调课来的：原为周${names[weekday - 1]} $slotText，$rangeText 那次改到了这里';
}
