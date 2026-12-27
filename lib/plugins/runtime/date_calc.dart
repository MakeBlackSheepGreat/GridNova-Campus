/// 通用日期与学期周次计算。
///
/// 只做无 IO 的日期归一化、星期、自然日差与周次换算，不包含学校、
/// 课程或校历规则。调用方以学期第 1 周周一作为 [start]。
library;

DateTime _dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

/// `date_calc.offsetMinutes` 的单向上限，等价于 3650 天。
const int kDateCalcMaxOffsetMinutes = 3650 * 24 * 60;

String _isoDate(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

Map<String, Object?> computeDateCalc({
  required DateTime value,
  DateTime? start,
  int offsetMinutes = 0,
}) {
  final local = value.toLocal().add(Duration(minutes: offsetMinutes));
  final date = _dateOnly(local);
  final weekStart = DateTime(
    date.year,
    date.month,
    date.day - date.weekday + 1,
  );
  final weekEnd = DateTime(weekStart.year, weekStart.month, weekStart.day + 6);
  int? dayOffset;
  int? week;
  String? termStart;
  if (start != null) {
    final startDate = _dateOnly(start.toLocal());
    dayOffset = DateTime.utc(date.year, date.month, date.day)
        .difference(
          DateTime.utc(startDate.year, startDate.month, startDate.day),
        )
        .inDays;
    week = dayOffset < 0 ? 0 : (dayOffset + startDate.weekday - 1) ~/ 7 + 1;
    termStart = _isoDate(startDate);
  }
  return {
    'date': _isoDate(date),
    'dateTime': local.toIso8601String(),
    'weekday': date.weekday,
    'weekdayName': const [
      '周一',
      '周二',
      '周三',
      '周四',
      '周五',
      '周六',
      '周日',
    ][date.weekday - 1],
    'dayOffset': dayOffset,
    'week': week,
    'termStart': termStart,
    'weekStart': _isoDate(weekStart),
    'weekEnd': _isoDate(weekEnd),
  };
}
