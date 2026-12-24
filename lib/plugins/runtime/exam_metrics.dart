/// 通用考试状态与展示字段：按 v5.1.1 `ExamPhase` / `_ExamCard` / `_NextExamCard` 口径。
///
/// 纯函数、无 IO，供 flow v2 的 `exam_overview` 调用。
library;

DateTime? _dateOf(Object? raw) {
  if (raw is DateTime) return raw;
  if (raw is String) return DateTime.tryParse(raw);
  return null;
}

DateTime? _combine(DateTime? date, Object? time) {
  if (date == null) return null;
  final match = RegExp(
    r'^(\d{1,2}):(\d{2})(?::\d{2})?$',
  ).firstMatch((time ?? '').toString().trim());
  if (match == null) return null;
  final hour = int.parse(match[1]!);
  final minute = int.parse(match[2]!);
  if (hour > 23 || minute > 59) return null;
  return DateTime(date.year, date.month, date.day, hour, minute);
}

String _phaseOf(
  Map<String, Object?> exam,
  DateTime now,
  DateTime? startsAt,
  DateTime? endsAt,
) {
  final date = _dateOf(exam['examDate']);
  if (date == null) return 'pending';
  if (date.isBefore(DateTime(now.year, now.month, now.day))) {
    return 'finished';
  }
  if (startsAt == null) return 'pending';
  if (now.isBefore(startsAt)) return 'upcoming';
  if (endsAt == null || !endsAt.isAfter(startsAt)) return 'pending';
  return now.isBefore(endsAt) ? 'ongoing' : 'finished';
}

int _weekOf(DateTime startDate, DateTime date) {
  final base = DateTime.utc(startDate.year, startDate.month, startDate.day);
  final day = DateTime.utc(date.year, date.month, date.day);
  final diff = day.difference(base).inDays;
  if (diff < 0) return 0;
  return (diff + base.weekday - 1) ~/ 7 + 1;
}

String _countdown(DateTime? start, DateTime now) {
  if (start == null) return '时间待确认';
  final minutes = start.difference(now).inMinutes;
  if (minutes < 60) return '还有 $minutes 分钟';
  if (minutes < 1440) return '还有 ${minutes ~/ 60} 小时';
  final days = DateTime(
    start.year,
    start.month,
    start.day,
  ).difference(DateTime(now.year, now.month, now.day)).inDays;
  return '还有 $days 天';
}

String _weekdayName(int weekday) =>
    const ['周一', '周二', '周三', '周四', '周五', '周六', '周日'][weekday - 1];

class _ExamRow {
  _ExamRow(this.map, this.date, this.startsAt, this.endsAt);
  final Map<String, Object?> map;
  final DateTime? date;
  final DateTime? startsAt;
  final DateTime? endsAt;

  DateTime? get sortKey => startsAt ?? date;
}

int _compareAsc(_ExamRow a, _ExamRow b) {
  final x = a.sortKey;
  final y = b.sortKey;
  if (x == null && y == null) {
    return (a.map['courseName'] ?? '').toString().compareTo(
      (b.map['courseName'] ?? '').toString(),
    );
  }
  if (x == null) return 1;
  if (y == null) return -1;
  return x.compareTo(y);
}

int _compareDesc(_ExamRow a, _ExamRow b) {
  final x = a.sortKey;
  final y = b.sortKey;
  if (x == null && y == null) {
    return (a.map['courseName'] ?? '').toString().compareTo(
      (b.map['courseName'] ?? '').toString(),
    );
  }
  if (x == null) return 1;
  if (y == null) return -1;
  return y.compareTo(x);
}

const Map<String, String> _phaseLabels = {
  'ongoing': '进行中',
  'upcoming': '即将开始',
  'pending': '时间待确认',
  'finished': '已结束',
};

/// 返回字段：all（列表）、next（Map?）、hasNext、ongoing/upcoming/pending/finished
/// 四个分组列表与对应 *Count。
///
/// 每条考试记录保留原字段并追加：phase、phaseLabel、isNext、dateShort、
/// dateFull、weekdayName、weekText、semesterName、timeRange、locationLine、
/// nextDetail、dayText、countdownText、nextSemesterLine。
Map<String, Object?> computeExamOverview({
  required List<Map<String, Object?>> exams,
  List<Map<String, Object?>> semesters = const [],
  DateTime? now,
  String semesterScope = '',
}) {
  final clock = now ?? DateTime.now();
  final semesterById = <String, Map<String, Object?>>{
    for (final semester in semesters)
      (semester['id'] ?? '').toString(): semester,
  };
  final examSemesterIds = {
    for (final exam in exams) (exam['semesterId'] ?? '').toString(),
  }..remove('');
  final examSemesters =
      semesters
          .where(
            (semester) =>
                examSemesterIds.contains((semester['id'] ?? '').toString()),
          )
          .toList()
        ..sort((a, b) {
          final ad = DateTime.tryParse((a['startDate'] ?? '').toString());
          final bd = DateTime.tryParse((b['startDate'] ?? '').toString());
          return (bd ?? DateTime(0)).compareTo(ad ?? DateTime(0));
        });
  final semesterOptions = <Map<String, Object?>>[
    {'value': '', 'label': '全部考试'},
    for (final semester in examSemesters)
      {
        'value': (semester['id'] ?? '').toString(),
        'label': (semester['name'] ?? semester['id'] ?? '').toString(),
      },
  ];
  var resolvedScope = semesterScope.trim();
  if (resolvedScope.isNotEmpty &&
      !examSemesters.any((s) => (s['id'] ?? '').toString() == resolvedScope)) {
    resolvedScope = '';
  }
  final visibleExams = resolvedScope.isEmpty
      ? exams
      : exams
            .where(
              (exam) => (exam['semesterId'] ?? '').toString() == resolvedScope,
            )
            .toList();
  final rows = <_ExamRow>[];
  for (final exam in visibleExams) {
    final date = _dateOf(exam['examDate']);
    rows.add(
      _ExamRow(
        exam,
        date,
        _combine(date, exam['startTime']),
        _combine(date, exam['endTime']),
      ),
    );
  }
  final phaseByRow = <_ExamRow, String>{
    for (final row in rows)
      row: _phaseOf(row.map, clock, row.startsAt, row.endsAt),
  };
  final upcomingAll =
      rows.where((row) => phaseByRow[row] == 'upcoming').toList()
        ..sort(_compareAsc);
  final _ExamRow? next = upcomingAll.isEmpty ? null : upcomingAll.first;

  final groups = <String, List<Map<String, Object?>>>{
    'ongoing': [],
    'upcoming': [],
    'pending': [],
    'finished': [],
  };

  Map<String, Object?> enrich(_ExamRow row) {
    final exam = row.map;
    final phase = phaseByRow[row]!;
    final date = row.date;
    final semester = semesterById[(exam['semesterId'] ?? '').toString()];
    final semesterName = (semester?['name'] ?? '').toString();
    final startDate = _dateOf(semester?['startDate']);
    var week = 0;
    if (semester != null && date != null && startDate != null) {
      week = _weekOf(startDate, date);
    }
    final startTime = (exam['startTime'] ?? '').toString();
    final endTime = (exam['endTime'] ?? '').toString();
    final location = (exam['location'] ?? '').toString();
    final seatNo = (exam['seatNo'] ?? '').toString();
    final dateShort = date == null ? '' : '${date.month}/${date.day}';
    final dateFull = date == null ? '' : '${date.month}月${date.day}日';
    final timeRange = startTime.isNotEmpty && endTime.isNotEmpty
        ? '$startTime - $endTime'
        : startTime;
    final locationLine = [
      if (location.isNotEmpty) location,
      if (seatNo.isNotEmpty) '座位 $seatNo',
    ].join(' · ');
    final nextDetail = [
      if (dateFull.isNotEmpty) dateFull,
      if (startTime.isNotEmpty) startTime,
      if (location.isNotEmpty) location,
      if (seatNo.isNotEmpty) '座位 $seatNo',
    ].join(' · ');
    String dayText = '';
    if ((phase == 'ongoing' || phase == 'upcoming') && date != null) {
      if (phase == 'ongoing') {
        dayText = '进行中';
      } else {
        final days = DateTime(
          date.year,
          date.month,
          date.day,
        ).difference(DateTime(clock.year, clock.month, clock.day)).inDays;
        dayText = days == 0 ? '今天' : '$days 天后';
      }
    }
    return {
      ...exam,
      'phase': phase,
      'phaseLabel': _phaseLabels[phase]!,
      'isNext': identical(row, next),
      'dateShort': dateShort,
      'dateFull': dateFull,
      'dateIso': date == null
          ? ''
          : '${date.year.toString().padLeft(4, '0')}-'
                '${date.month.toString().padLeft(2, '0')}-'
                '${date.day.toString().padLeft(2, '0')}',
      'weekdayName': date == null ? '' : _weekdayName(date.weekday),
      'weekText': week > 0 ? '第$week周' : '',
      'semesterName': semesterName,
      'timeRange': timeRange,
      'locationLine': locationLine,
      'nextDetail': nextDetail,
      'dayText': dayText,
      'countdownText': identical(row, next)
          ? _countdown(row.startsAt, clock)
          : '',
      'startsAtIso': row.startsAt?.toIso8601String() ?? '',
      'nextSemesterLine': semesterName.isNotEmpty && week > 0
          ? '$semesterName · 第 $week 周'
          : '',
    };
  }

  for (final phase in const ['ongoing', 'upcoming', 'pending', 'finished']) {
    final members = rows.where((row) => phaseByRow[row] == phase).toList();
    members.sort(phase == 'finished' ? _compareDesc : _compareAsc);
    for (final row in members) {
      if (phase == 'upcoming' && identical(row, next)) continue;
      groups[phase]!.add(enrich(row));
    }
  }
  final all = [
    for (final phase in const ['ongoing', 'upcoming', 'pending', 'finished'])
      ...groups[phase]!,
    if (next != null) enrich(next),
  ];
  return {
    'semesterOptions': semesterOptions,
    'semesterScope': resolvedScope,
    'hasAnyExam': exams.isNotEmpty,
    'all': all,
    'next': next == null ? null : enrich(next),
    'hasNext': next != null,
    'ongoing': groups['ongoing'],
    'upcoming': groups['upcoming'],
    'pending': groups['pending'],
    'finished': groups['finished'],
    'ongoingCount': groups['ongoing']!.length,
    'upcomingCount': groups['upcoming']!.length,
    'pendingCount': groups['pending']!.length,
    'finishedCount': groups['finished']!.length,
  };
}
