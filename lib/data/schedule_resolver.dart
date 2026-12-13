import 'models.dart';

typedef Adjustment = ({
  String source,
  int week,
  bool recurring,
  int? untilWeek,
});

Adjustment? parseAdjustment(String? key) {
  if (key == null) return null;
  final i = key.lastIndexOf('#');
  if (i <= 0) return null;
  final suffix = key.substring(i + 1);
  final openEnded = suffix.endsWith('+');
  final range = openEnded
      ? [suffix.substring(0, suffix.length - 1)]
      : suffix.split('-');
  final recurring = openEnded || range.length == 2;
  final week = int.tryParse(range.first);
  final untilWeek = range.length == 2 ? int.tryParse(range[1]) : null;
  if (week == null || week < 1) return null;
  if (range.length == 2 && (untilWeek == null || untilWeek < week)) {
    return null;
  }
  return (
    source: key.substring(0, i),
    week: week,
    recurring: recurring,
    untilWeek: untilWeek,
  );
}

/// Keep the original records intact so a sync or undo can restore them.
/// Resolve each original occurrence once, then group occurrences for export.
List<CourseSession> resolveSchedule(
  List<CourseSession> raw,
  int totalWeeks,
  Course? Function(String) courseById,
) {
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
  // Pair equivalent school records per week before applying adjustments. A
  // locally moved copy takes precedence over its unmodified counterpart.
  final originals =
      <(int, String, int, int, int, String, String, String), CourseSession>{};
  final occurrences = <CourseSession, Set<int>>{};
  for (final row in raw) {
    if (row.adjustedFrom != null) continue;
    final course = courseById(row.courseId);
    final source = row.provenance?.sourceId ?? course?.provenance?.sourceId;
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
                  ? week >= pair.$2.week &&
                        (pair.$2.untilWeek == null ||
                            week <= pair.$2.untilWeek!)
                  : week == pair.$2.week,
            )
            .firstOrNull;
        if (choice == null) break;
        effective = choice.$1;
      }
      if (course != null && source != null && source != 'custom') {
        final key = (
          week,
          course.name.trim(),
          row.weekday,
          row.startSlot,
          row.endSlot,
          row.location?.trim() ?? '',
          (row.teacher ?? course.teacher)?.trim() ?? '',
          row.topic?.trim() ?? '',
        );
        final previous = originals[key];
        if (previous != null) {
          if (effective.adjustedFrom == null) continue;
          if (previous.adjustedFrom == null) {
            occurrences[previous]?.remove(week);
          }
        }
        originals[key] = effective;
      }
      (occurrences[effective] ??= <int>{}).add(week);
    }
  }
  // A recurring adjustment may intentionally add a session in weeks where
  // the source timetable has no occurrence. Such weeks have no original row
  // to drive the occurrence loop above, so retain the explicitly stored
  // adjustment occurrence here.
  for (final row in raw) {
    final rule = parseAdjustment(row.adjustedFrom);
    if (rule == null || !rule.recurring) continue;
    final originalWeeks = <int>{
      for (final source in raw)
        if (source.adjustedFrom == null && source.slotKey == rule.source)
          for (var week = 1; week <= totalWeeks; week++)
            if (source.inWeek(week)) week,
    };
    for (var week = 1; week <= totalWeeks; week++) {
      if (row.inWeek(week) && !originalWeeks.contains(week)) {
        (occurrences[row] ??= <int>{}).add(week);
      }
    }
  }
  final result = [
    for (final e in occurrences.entries)
      if (e.value.isNotEmpty) e.key.copyWith(weeks: e.value),
  ];
  result.sort(
    (a, b) => a.weekday == b.weekday
        ? a.startSlot.compareTo(b.startSlot)
        : a.weekday.compareTo(b.weekday),
  );
  return List.unmodifiable(result);
}
