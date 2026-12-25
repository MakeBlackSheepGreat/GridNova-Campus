/// 本地规则与共享只读工具的桥接：不联网、不调用模型。
/// 识别高频课表问句后，直接调用 CampusAgentActionBridge 注册的同一工具。
library;

import 'agent_types.dart';

const _weekdayChars = '一二三四五六日天';

int? _weekdayIndex(String ch) {
  final i = _weekdayChars.indexOf(ch);
  return i < 0 ? null : (i == 7 ? 7 : i + 1);
}

Future<String?> _tryLocalAdjust(String text, AgentToolRegistry registry) async {
  String? marker;
  for (final m in const ['调到', '改到', '移到']) {
    if (text.contains(m)) {
      marker = m;
      break;
    }
  }
  if (marker == null) return null;
  final idx = text.indexOf(marker);
  var left = text
      .substring(0, idx)
      .trim()
      .replaceFirst(RegExp('^把'), '')
      .trim();
  final right = text.substring(idx + marker.length).trim();
  final target = RegExp(
    r'(?:周|星期)([一二三四五六日天]).*?第?\s*(\d+)(?:\s*[-—~到至]\s*(\d+))?\s*节',
  ).firstMatch(right);
  if (target == null) return null;
  final newDay = _weekdayIndex(target.group(1)!);
  final start = int.tryParse(target.group(2)!);
  final end = int.tryParse(target.group(3) ?? target.group(2)!);
  if (newDay == null || start == null || end == null || start > end) {
    return null;
  }
  int? oldDay;
  final oldMatch = RegExp('(?:周|星期)([一二三四五六日天])').firstMatch(left);
  if (oldMatch != null) oldDay = _weekdayIndex(oldMatch.group(1)!);
  left = left
      .replaceAll(RegExp('(?:周|星期)[一二三四五六日天]'), '')
      .replaceAll('的', '')
      .trim();
  final query = left.trim();
  final listing = await registry['timetable.list_sessions']?.call({});
  if (listing is! Map) return null;
  final week = listing['currentWeek'] as int? ?? 1;
  final rows = (listing['sessions'] as List? ?? const []).cast<Map>();
  final candidates = rows.where((r) {
    final name = r['courseName']?.toString() ?? '';
    return (oldDay == null || r['weekday'] == oldDay) &&
        (query.isEmpty || name.contains(query) || query.contains(name));
  }).toList();
  if (candidates.isEmpty) return '没有找到「$query」的可调课程。';
  if (candidates.length > 1) {
    final names = candidates
        .map(
          (r) =>
              '${r['courseName']}（周${_weekdayChars[(r['weekday'] as int) - 1]} 第${r['startSlot']}-${r['endSlot']}节）',
        )
        .join('、');
    return '找到多节可调课程，请说得更具体：$names';
  }
  final c = candidates.single;
  final result = await registry['timetable.adjust_session']!.call({
    'sessionId': c['sessionId'],
    'week': week,
    'weekday': newDay,
    'startSlot': start,
    'endSlot': end,
    'onlyThisWeek': !text.contains('每周') && !text.contains('以后都'),
  });
  if (result is! Map) return '调课未完成。';
  return '调课已提交：${c['courseName']} → 周${_weekdayChars[newDay - 1]} 第$start-$end节（第$week周）。可在「课表 → 课表外观 → 最近操作」撤销。';
}

Future<String?> tryLocalRulesCopilot(
  String input,
  AgentToolRegistry registry, {
  DateTime? now,
}) async {
  final text = input.trim();
  if (text.isEmpty) return null;
  final at = now ?? DateTime.now();
  final dateWord = text.contains('后天')
      ? '后天'
      : (text.contains('明天') ? '明天' : '今天');
  final target = at.add(
    Duration(days: dateWord == '后天' ? 2 : (dateWord == '明天' ? 1 : 0)),
  );
  bool has(List<String> words) => words.any(text.contains);
  bool hasDateWord() => has(const ['今天', '今日', '明天', '后天']);
  try {
    final adjustReply = await _tryLocalAdjust(text, registry);
    if (adjustReply != null) return adjustReply;
    if (has(const ['冲突', '重课'])) {
      final result = await registry['timetable.list_conflicts']?.call({});
      if (result is! Map) return null;
      final rows = (result['conflicts'] as List? ?? const []).cast<Map>();
      if (rows.isEmpty) return '当前学期没有检测到课表冲突。';
      final lines = rows
          .map((row) {
            final a = row['a'] as Map;
            final b = row['b'] as Map;
            return '- 第${(row['weeks'] as List).join('、')}周：${a['courseName']} 与 ${b['courseName']} 时间重叠';
          })
          .join('\n');
      return '发现 ${rows.length} 处课表冲突：\n$lines';
    }
    if (has(const ['空档', '空闲', '有空']) && hasDateWord()) {
      final date =
          '${target.year.toString().padLeft(4, '0')}-${target.month.toString().padLeft(2, '0')}-${target.day.toString().padLeft(2, '0')}';
      final result = await registry['timetable.find_free_slots']?.call({
        'date': date,
        'minMinutes': 30,
        'fromHour': 8,
        'toHour': 22,
      });
      if (result is! Map) return null;
      final rows = (result['free'] as List? ?? const []).cast<Map>();
      String hm(Object? iso) {
        final d = DateTime.tryParse(iso.toString());
        return d == null
            ? iso.toString()
            : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
      }

      if (rows.isEmpty) return '$dateWord 08:00-22:00 没有至少 30 分钟的空档。';
      final spans = rows
          .map((row) => '${hm(row['start'])}-${hm(row['end'])}')
          .join('、');
      return '$dateWord 08:00-22:00 的空档：$spans（每段至少 30 分钟）。';
    }
    if (has(const ['考试']) &&
        has(const ['最近', '近期', '未来', '安排']) &&
        !has(const ['复习'])) {
      final result = await registry['studyOrganizer.list_upcoming_exams']?.call(
        {'days': 21},
      );
      if (result is! Map) return null;
      final rows = (result['exams'] as List? ?? const []).cast<Map>();
      if (rows.isEmpty) return '未来 21 天没有考试安排。';
      final lines = rows
          .take(8)
          .map(
            (row) =>
                '- ${row['date']} ${row['startTime'] ?? ''} ${row['courseName']}${row['location'] == null ? '' : ' · ${row['location']}'}',
          )
          .join('\n');
      return '未来 21 天的考试：\n$lines';
    }
    if (has(const ['复习']) && has(const ['计划', '安排', '建议', '怎么'])) {
      final result = await registry['studyOrganizer.suggest_review_plan']?.call(
        {'days': 21, 'sessionMinutes': 60},
      );
      if (result is! Map) return null;
      final rows = (result['plans'] as List? ?? const []).cast<Map>();
      if (rows.isEmpty) return '未来 21 天没有需要安排复习的考试。';
      final lines = <String>[];
      for (final row in rows) {
        final suggestions = (row['suggestions'] as List? ?? const [])
            .cast<Map>();
        if (suggestions.isEmpty) {
          lines.add('- ${row['courseName']}：考试前没有至少 60 分钟空档');
        } else {
          final spans = suggestions
              .take(3)
              .map((s) {
                final start = DateTime.tryParse(s['start'].toString());
                final end = DateTime.tryParse(s['end'].toString());
                String hm(DateTime? d) => d == null
                    ? '?'
                    : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
                return '${s['date']} ${hm(start)}-${hm(end)}';
              })
              .join('、');
          lines.add('- ${row['courseName']}：$spans');
        }
      }
      return '考试复习建议（只读，不创建日程）：\n${lines.join('\n')}';
    }
    if (hasDateWord() && has(const ['课', '上什么'])) {
      final result = await registry['timetable.list_sessions']?.call({});
      if (result is! Map) return null;
      final rows = (result['sessions'] as List? ?? const []).cast<Map>();
      final todayRows = rows
          .where((row) => row['weekday'] == target.weekday)
          .toList();
      final dayName = '一二三四五六日'[target.weekday - 1];
      if (todayRows.isEmpty) return '$dateWord（星期$dayName）没有课。';
      final lines = todayRows
          .map(
            (row) =>
                '- ${row['courseName']}｜第${row['startSlot']}-${row['endSlot']}节 ${row['time'] ?? ''}${row['location'] == null ? '' : ' · ${row['location']}'}',
          )
          .join('\n');
      return '$dateWord（星期$dayName）共有 ${todayRows.length} 节课：\n$lines';
    }
  } catch (_) {
    return null;
  }
  return null;
}
