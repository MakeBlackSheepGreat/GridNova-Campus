import '../core/campus_time.dart';
import 'timetable_grid.dart' show slotOffset;

/// Maps wall-clock time during a teaching period to the matching grid height.
/// The line is hidden during breaks and outside teaching hours.
double? timetableClockOffset(
  Schedule schedule,
  double slotHeight,
  DateTime now,
) {
  final minute = now.hour * 60 + now.minute + now.second / 60;
  for (var slot = 1; slot <= schedule.slotCount; slot++) {
    final period = schedule.slotAt(slot);
    final start = period.startTime.hour * 60 + period.startTime.minute;
    final end = period.endTime.hour * 60 + period.endTime.minute;
    if (minute < start || minute > end || end <= start) continue;
    final fraction = (minute - start) / (end - start);
    return slotOffset(slot, slotHeight, 0) + fraction * slotHeight;
  }
  return null;
}
