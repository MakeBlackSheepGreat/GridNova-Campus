/// 本地规则与共享只读工具的桥接：不联网、不调用模型。
/// 识别高频课表问句后，直接调用 CampusAgentActionBridge 注册的同一工具。
library;

import 'agent_types.dart';

Future<String?> tryLocalRulesCopilot(
  String input,
  AgentToolRegistry registry, {
  DateTime? now,
}) async {
  final text = input.trim();
  if (text.isEmpty) return null;
  final at = now ?? DateTime.now();
  bool has(List<String> words) => words.any(text.contains);
  try {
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
    if (has(const ['空档', '空闲', '有空']) && has(const ['今天', '今日'])) {
      final date =
          '${at.year.toString().padLeft(4, '0')}-${at.month.toString().padLeft(2, '0')}-${at.day.toString().padLeft(2, '0')}';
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

      if (rows.isEmpty) return '今天 08:00-22:00 没有至少 30 分钟的空档。';
      final spans = rows
          .map((row) => '${hm(row['start'])}-${hm(row['end'])}')
          .join('、');
      return '今天 08:00-22:00 的空档：$spans（每段至少 30 分钟）。';
    }
    if (has(const ['考试']) && has(const ['最近', '近期', '未来', '安排'])) {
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
    if (has(const ['今天', '今日']) && has(const ['课', '上什么'])) {
      final result = await registry['timetable.list_sessions']?.call({});
      if (result is! Map) return null;
      final rows = (result['sessions'] as List? ?? const []).cast<Map>();
      final todayRows = rows
          .where((row) => row['weekday'] == at.weekday)
          .toList();
      final dayName = '一二三四五六日'[at.weekday - 1];
      if (todayRows.isEmpty) return '今天（星期$dayName）没有课。';
      final lines = todayRows
          .map(
            (row) =>
                '- ${row['courseName']}｜第${row['startSlot']}-${row['endSlot']}节 ${row['time'] ?? ''}${row['location'] == null ? '' : ' · ${row['location']}'}',
          )
          .join('\n');
      return '今天（星期$dayName）共有 ${todayRows.length} 节课：\n$lines';
    }
  } catch (_) {
    return null;
  }
  return null;
}
