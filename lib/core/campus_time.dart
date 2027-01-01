/// 通用课表时间模型与中性默认作息。
///
/// 默认表为常见的 12 节安排；学校或用户可以在插件/设置中覆盖，
/// 课表网格、提醒与导入解析都只依赖这里的通用类型。
library;

import 'package:flutter/material.dart';

/// 单个小节（一节课 45 分钟）。
class ClassSlot {
  const ClassSlot({
    required this.index,
    required this.period,
    required this.session,
    required this.start,
    required this.end,
  });

  /// 全年级节次编号，1..10。
  final int index;

  /// 讲次名称：第一讲 .. 第五讲。
  final String period;

  /// 讲次内的小节序号（1 或 2）。
  final int session;

  /// 开始时刻，格式 HH:mm。
  final String start;

  /// 结束时刻，格式 HH:mm。
  final String end;

  /// 展示用的短标签，例如 "1"。
  String get shortLabel => '$index';

  /// 展示用的完整时间，例如 "08:00-08:45"。
  String get timeRange => '$start-$end';

  TimeOfDay get startTime => _parse(start);
  TimeOfDay get endTime => _parse(end);

  /// 该小节包含的分钟数。
  int get durationMinutes => _toMinutes(end) - _toMinutes(start);

  static TimeOfDay _parse(String hhmm) {
    final parts = hhmm.split(':');
    return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
  }

  static int _toMinutes(String hhmm) {
    final parts = hhmm.split(':');
    return int.parse(parts[0]) * 60 + int.parse(parts[1]);
  }

  Map<String, dynamic> toJson() => {
    'index': index,
    'period': period,
    'session': session,
    'start': start,
    'end': end,
  };

  factory ClassSlot.fromJson(Map<String, dynamic> json) => ClassSlot(
    index: json['index'] as int,
    period: json['period'] as String,
    session: json['session'] as int,
    start: json['start'] as String,
    end: json['end'] as String,
  );
}

/// 考试场次。
class ExamSlot {
  const ExamSlot({
    required this.index,
    required this.label,
    required this.range,
  });

  final int index;
  final String label;
  final String range;

  Map<String, dynamic> toJson() => {
    'index': index,
    'label': label,
    'range': range,
  };

  factory ExamSlot.fromJson(Map<String, dynamic> json) => ExamSlot(
    index: json['index'] as int,
    label: json['label'] as String,
    range: json['range'] as String,
  );
}

/// 作息时间表。可被用户自定义覆盖（不同校区/调整周可能变化）。
class Schedule {
  const Schedule({
    required this.slots,
    required this.examSlots,
    this.nightStudy,
  });

  final List<ClassSlot> slots;
  final List<ExamSlot> examSlots;

  /// 晚自习时段，例如 "20:40-22:00"。
  final String? nightStudy;

  /// 全年级节次总数。
  int get slotCount => slots.length;

  /// 取第 index 节（1 基）。
  ClassSlot slotAt(int index) {
    final i = index - 1;
    if (i < 0 || i >= slots.length) {
      // 超出范围时退化为最接近的边界，避免解析脏数据导致崩溃。
      return slots[i < 0 ? 0 : slots.length - 1];
    }
    return slots[i];
  }

  /// 连续节次区间的起止时间。
  String rangeOf(int startSlot, int endSlot) {
    final s = slotAt(startSlot);
    final e = slotAt(endSlot);
    return '${s.start}-${e.end}';
  }

  /// 把 "HH:mm" 拆成 (时, 分)；格式或范围不合法返回 null。
  static (int, int)? clockOf(String clock) {
    final parts = clock.split(':');
    if (parts.length != 2) return null;
    final h = int.tryParse(parts.first);
    final m = int.tryParse(parts.last);
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
      return null;
    }
    return (h, m);
  }

  /// 把 "HH:mm" 解析成当天时刻；格式不合法返回 null。
  ///
  /// 节次时刻解析此前在 repository.startOfSession、calendar_sync 与
  /// live_update_service 各写一份，校验条件也各不相同；统一到这里。
  static DateTime? atClock(DateTime day, String clock) {
    final hm = clockOf(clock);
    if (hm == null) return null;
    return DateTime(day.year, day.month, day.day, hm.$1, hm.$2);
  }

  /// 第 [slot] 节的开始时刻；越界节次返回 null。
  DateTime? startOf(int slot, DateTime day) {
    if (slot < 1 || slot > slotCount) return null;
    return atClock(day, slotAt(slot).start);
  }

  /// 第 [slot] 节的结束时刻；越界节次返回 null。
  DateTime? endOf(int slot, DateTime day) {
    if (slot < 1 || slot > slotCount) return null;
    return atClock(day, slotAt(slot).end);
  }

  Map<String, dynamic> toJson() => {
    'version': currentVersion,
    'slots': slots.map((e) => e.toJson()).toList(),
    'examSlots': examSlots.map((e) => e.toJson()).toList(),
    'nightStudy': nightStudy,
  };

  /// 反序列化。
  ///
  /// 版本低于当前值时直接返回内置表——老用户本地的 10 节作息会在这里
  /// 被升级成 12 节，不需要他们手动重置或重新同步。
  factory Schedule.fromJson(Map<String, dynamic> json) {
    final version = (json['version'] as num?)?.toInt() ?? 1;
    if (version < currentVersion) return defaults;
    return Schedule(
      slots: (json['slots'] as List)
          .map((e) => ClassSlot.fromJson(e as Map<String, dynamic>))
          .toList(),
      examSlots: (json['examSlots'] as List)
          .map((e) => ExamSlot.fromJson(e as Map<String, dynamic>))
          .toList(),
      nightStudy: json['nightStudy'] as String?,
    );
  }

  /// 通用默认作息。
  /// 作息表版本号。
  ///
  /// 作息表会随保险库持久化，所以学校作息变化（或我们补了漏掉的节次）后，
  /// 老用户的本地副本不会自动更新。加载时比对版本，低于当前值就重置为内置表。
  ///
  /// 版本历史：
  ///   1 → 10 节（1-5 讲）
  ///   2 → 12 节（补第六讲，部分专业含实验/重修会排到 21:00 后）
  static const int currentVersion = 2;
  static const Schedule defaults = Schedule(
    slots: [
      ClassSlot(
        index: 1,
        period: '第一讲',
        session: 1,
        start: '08:00',
        end: '08:45',
      ),
      ClassSlot(
        index: 2,
        period: '第一讲',
        session: 2,
        start: '08:55',
        end: '09:40',
      ),
      ClassSlot(
        index: 3,
        period: '第二讲',
        session: 1,
        start: '10:00',
        end: '10:45',
      ),
      ClassSlot(
        index: 4,
        period: '第二讲',
        session: 2,
        start: '10:55',
        end: '11:40',
      ),
      ClassSlot(
        index: 5,
        period: '第三讲',
        session: 1,
        start: '14:00',
        end: '14:45',
      ),
      ClassSlot(
        index: 6,
        period: '第三讲',
        session: 2,
        start: '14:55',
        end: '15:40',
      ),
      ClassSlot(
        index: 7,
        period: '第四讲',
        session: 1,
        start: '16:00',
        end: '16:45',
      ),
      ClassSlot(
        index: 8,
        period: '第四讲',
        session: 2,
        start: '16:55',
        end: '17:40',
      ),
      ClassSlot(
        index: 9,
        period: '第五讲',
        session: 1,
        start: '19:00',
        end: '19:45',
      ),
      ClassSlot(
        index: 10,
        period: '第五讲',
        session: 2,
        start: '19:55',
        end: '20:40',
      ),
      // 部分专业（含实验、重修、辅修）会排到第六讲，即 21:00 之后两节。
      // 教务处公开作息只列到第五讲，但实际排课存在，缺了这两节
      // 那些课会被解析器丢掉。
      ClassSlot(
        index: 11,
        period: '第六讲',
        session: 1,
        start: '20:50',
        end: '21:35',
      ),
      ClassSlot(
        index: 12,
        period: '第六讲',
        session: 2,
        start: '21:45',
        end: '22:30',
      ),
    ],
    examSlots: [
      ExamSlot(index: 1, label: '第一场', range: '08:00-09:40'),
      ExamSlot(index: 2, label: '第二场', range: '10:00-11:40'),
      ExamSlot(index: 3, label: '第三场', range: '14:00-15:40'),
      ExamSlot(index: 4, label: '第四场', range: '16:00-17:40'),
      ExamSlot(index: 5, label: '第五场', range: '19:00-20:40'),
    ],
    nightStudy: '20:40-22:00',
  );
}
