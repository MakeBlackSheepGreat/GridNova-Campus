/// 通用校历算子：学期总览与节假日标记（v5.1.1 校历口径）。纯函数，无 IO。
library;

DateTime? _parseDate(Object? raw) {
  if (raw is DateTime) return raw;
  if (raw is String) return DateTime.tryParse(raw);
  return null;
}

String _monthKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}';

String _short(DateTime date) => '${date.month}/${date.day}';

String _termNameFromId(String id) {
  final parts = id.split('-');
  if (parts.length < 3) return id;
  const cn = ['', '一', '二', '三'];
  final seq = int.tryParse(parts[2]) ?? 0;
  final label = seq >= 1 && seq <= 3 ? cn[seq] : parts[2];
  return '${parts[0]}-${parts[1]}学年第$label学期';
}

/// 学期总览：当前/进行中学期置顶，其余按开始日期倒序；内置校历补充未同步学期。
///
/// 返回 `list`（每项 id/name/startDate/startShort/endShort/totalWeeks/synced/
/// isActive/isNow/tagText/subtitle/startMonth）与 `month`（沿用 monthIn 的
/// YYYY-MM，无效或缺失时取 now 所在月份）。
Map<String, Object> computeSemesterOverview({
  required List<Map<String, Object?>> semesters,
  List<Map<String, Object?>> builtin = const [],
  String activeId = '',
  DateTime? now,
  String? monthIn,
}) {
  final clock = now ?? DateTime.now();
  final entries = <Map<String, Object?>>[];
  final seen = <String>{};
  void add(Map<String, Object?> raw, {required bool synced}) {
    final id = (raw['id'] ?? '').toString();
    if (id.isEmpty || !seen.add(id)) return;
    final start = _parseDate(raw['startDate']);
    if (start == null) return;
    final rawWeeks = raw['totalWeeks'];
    final weeks = rawWeeks is num ? rawWeeks.toInt() : 20;
    final rawName = (raw['name'] ?? '').toString();
    final name = rawName.isNotEmpty ? rawName : _termNameFromId(id);
    final startDay = DateTime(start.year, start.month, start.day);
    final end = startDay.add(Duration(days: weeks * 7 - 1));
    final isActive = activeId.isNotEmpty && id == activeId;
    final isNow = !clock.isBefore(startDay) && !clock.isAfter(end);
    entries.add({
      'id': id,
      'name': name,
      'startDate': startDay.toIso8601String(),
      'startShort': _short(startDay),
      'endShort': _short(end),
      'totalWeeks': weeks,
      'synced': synced,
      'isActive': isActive,
      'isNow': isNow,
      'tagText': isActive ? '当前' : (isNow ? '进行中' : ''),
      'subtitle':
          // 「未同步」会让人以为日期不可信，但这里日期来自内置校历、是确定的；
        // 差别只在有没有跟教务对过，所以写清来源。
        '${synced ? '' : '内置校历 · '}${_short(startDay)} 开学 · '
          '共 $weeks 周 · ${_short(end)} 结束',
      'startMonth': _monthKey(startDay),
    });
  }

  for (final semester in semesters) {
    add(semester, synced: true);
  }
  for (final term in builtin) {
    add(term, synced: false);
  }
  // 当前学期置顶：学生打开校历第一眼要看的是当前学期，
  // 而不是列表里最晚开始的那个（纯倒序会把未来学期排到最前）。
  int rank(Map<String, Object?> entry) =>
      entry['isActive'] == true || entry['isNow'] == true ? 0 : 1;
  entries.sort((a, b) {
    final byRank = rank(a).compareTo(rank(b));
    if (byRank != 0) return byRank;
    return (b['startDate'] as String).compareTo(a['startDate'] as String);
  });
  final incoming = (monthIn ?? '').trim();
  final month = RegExp(r'^\d{4}-\d{2}$').hasMatch(incoming)
      ? incoming
      : _monthKey(clock);
  return {'list': entries, 'month': month};
}

/// 节假日总览：`marks` 为指定月份内放假日期的标记列表（tone danger），
/// `upcoming` 为今天（含）之后未结束的假期，最多 8 条。
Map<String, Object> computeHolidayOverview({
  required List<Map<String, Object?>> holidays,
  required String month,
  DateTime? now,
}) {
  final clock = now ?? DateTime.now();
  final today = DateTime(clock.year, clock.month, clock.day);
  final parsed = <({String name, DateTime start, DateTime end})>[];
  for (final holiday in holidays) {
    final start = _parseDate(holiday['start']);
    final end = _parseDate(holiday['end']);
    if (start == null || end == null) continue;
    parsed.add((
      name: (holiday['name'] ?? '').toString(),
      start: DateTime(start.year, start.month, start.day),
      end: DateTime(end.year, end.month, end.day),
    ));
  }
  final marks = <Map<String, Object>>[];
  final monthDate = DateTime.tryParse('$month-01');
  if (monthDate != null) {
    final daysInMonth = DateTime(monthDate.year, monthDate.month + 1, 0).day;
    for (var day = 1; day <= daysInMonth; day++) {
      final date = DateTime(monthDate.year, monthDate.month, day);
      final hit = parsed.any(
        (holiday) =>
            !date.isBefore(holiday.start) && !date.isAfter(holiday.end),
      );
      if (hit) {
        marks.add({
          'date':
              '${monthDate.year.toString().padLeft(4, '0')}-'
              '${monthDate.month.toString().padLeft(2, '0')}-'
              '${day.toString().padLeft(2, '0')}',
          'tone': 'danger',
        });
      }
    }
  }
  final upcoming =
      parsed.where((holiday) => !holiday.end.isBefore(today)).toList()
        ..sort((a, b) => a.start.compareTo(b.start));
  final items = <Map<String, Object>>[];
  for (final holiday in upcoming.take(8)) {
    final days = holiday.end.difference(holiday.start).inDays + 1;
    final startLabel =
        '${holiday.start.year != clock.year ? '${holiday.start.year}/' : ''}'
        '${holiday.start.month}/${holiday.start.day}';
    items.add({
      'name': holiday.name,
      'start': holiday.start.toIso8601String(),
      'rangeText':
          '$startLabel${days > 1 ? '–${holiday.end.month}/${holiday.end.day}' : ''}',
      'daysText': '$days 天',
    });
  }
  return {'marks': marks, 'upcoming': items};
}
