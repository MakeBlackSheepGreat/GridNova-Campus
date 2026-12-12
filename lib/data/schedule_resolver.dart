import 'models.dart';

typedef Adjustment = ({String source, int week, bool recurring});

Adjustment? parseAdjustment(String? key) {
  if (key == null) return null;
  final i = key.lastIndexOf('#');
  if (i <= 0) return null;
  final recurring = key.endsWith('+');
  final week = int.tryParse(
    key.substring(i + 1, key.length - (recurring ? 1 : 0)),
  );
  if (week == null || week < 1) return null;
  return (source: key.substring(0, i), week: week, recurring: recurring);
}

/// Keep the original records intact so a sync or undo can restore them.
/// Resolve each original occurrence once, then group occurrences for export.
List<CourseSession> resolveSchedule(List<CourseSession> raw, int totalWeeks) {
  final rules = <String, List<(CourseSession, Adjustment)>>{};
  for (final row in raw) {
    final rule = parseAdjustment(row.adjustedFrom);
    if (rule != null) (rules[rule.source] ??= []).add((row, rule));
  }
  for (final list in rules.values) {
    list.sort((a, b) {
      if (a.$2.recurring != b.$2.recurring) return a.$2.recurring ? 1 : -1;
      return b.$2.week.compareTo(a.$2.week);
    });
  }
  final occurrences = <CourseSession, Set<int>>{};
  for (final row in raw) {
    if (row.adjustedFrom != null) continue;
    for (var week = 1; week <= totalWeeks; week++) {
      if (!row.inWeek(week)) continue;
      var effective = row;
      // Older versions could create a chain when moving an adjusted class.
      final visited = <String>{};
      while (visited.add(effective.slotKey)) {
        final options = rules[effective.slotKey];
        if (options == null) break;
        final choice = options
            .where(
              (pair) => pair.$2.recurring
                  ? week >= pair.$2.week
                  : week == pair.$2.week,
            )
            .firstOrNull;
        if (choice == null) break;
        effective = choice.$1;
      }
      (occurrences[effective] ??= <int>{}).add(week);
    }
  }
  final result = [
    for (final e in occurrences.entries) e.key.copyWith(weeks: e.value),
  ];
  result.sort(
    (a, b) => a.weekday == b.weekday
        ? a.startSlot.compareTo(b.startSlot)
        : a.weekday.compareTo(b.weekday),
  );
  return List.unmodifiable(result);
}
