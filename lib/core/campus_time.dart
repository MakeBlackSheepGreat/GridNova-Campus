/// 西南科技大学作息时间（数据来源：教务处 https://jwc.swust.edu.cn/zxsj/ 实测抓取）
///
/// 学校作息分两类：
///   * 课表时间：全天 5 个讲次，每讲次 2 节，每节 45 分钟（共 10 节）
///   * 考试时间：全天 5 个场次，每场 100 分钟
///
/// 这是课表网格的时间坐标基准，任何适配器解析出的节次都必须落到 1..10 的区间内。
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
    if (version < currentVersion) return swust;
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

  /// 西南科技大学默认作息（教务处公示）。
  /// 作息表版本号。
  ///
  /// 作息表会随保险库持久化，所以学校作息变化（或我们补了漏掉的节次）后，
  /// 老用户的本地副本不会自动更新。加载时比对版本，低于当前值就重置为内置表。
  ///
  /// 版本历史：
  ///   1 → 10 节（1-5 讲）
  ///   2 → 12 节（补第六讲，部分专业含实验/重修会排到 21:00 后）
  static const int currentVersion = 2;
  static const Schedule swust = Schedule(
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

/// 讲次分组（用于课表网格的上午/下午/晚上分带）。
class PeriodBand {
  const PeriodBand({
    required this.label,
    required this.startSlot,
    required this.endSlot,
  });

  final String label;
  final int startSlot;
  final int endSlot;
}

const List<PeriodBand> swustBands = [
  PeriodBand(label: '上午', startSlot: 1, endSlot: 4),
  PeriodBand(label: '下午', startSlot: 5, endSlot: 8),
  PeriodBand(label: '晚上', startSlot: 9, endSlot: 12),
];

/// 西南科技大学校历（各学期第 1 周周一与总周数）。
///
/// 数据来源：学校官网「校历」栏目
///   https://www.swust.edu.cn/11130/list.htm
/// 页面里嵌的是 PDF（pdfjs 渲染），文字用 CID 编码，运行时解析成本高，
/// 所以把已核实的学期写成常量。更新时打开上面的链接，
/// 看 PDF 里「周次 1」那一行的周一日期，替换/新增到这里。
///
/// key 形如 `2026-2027-1`（学年-学期序号）。
/// 内置校历查表：按学期 id 取官方开学日与周数。
///
/// 抓取层（jwglxt / aexp）不应该直接引用 [swustCalendar]——
/// 那样换学校还得改抓取器。统一走这个函数，将来换成
/// 学校档案驱动的查表只需改这一处。
({int year, int month, int day, int weeks})? builtinTermOf(String semesterId) =>
    swustCalendar[semesterId];

const Map<String, ({int year, int month, int day, int weeks})> swustCalendar = {
  // 2025-2026 学年第二学期：2026 年 3 月 2 日（周一）正式上课，共 19 周
  '2025-2026-2': (year: 2026, month: 3, day: 2, weeks: 19),
  // 2026-2027 学年第一学期：2026 年 8 月 31 日（周一）开学，共 20 周
  '2026-2027-1': (year: 2026, month: 8, day: 31, weeks: 20),
  // 2026-2027 学年第二学期：2027 年 2 月 22 日（周一）正式上课，共 20 周
  // 来源：2027年春季、秋季学期校历 PDF，2 月第 1 周 22 日「正式上课」
  '2026-2027-2': (year: 2027, month: 2, day: 22, weeks: 20),
  // 2027-2028 学年第一学期：2027 年 8 月 30 日（周一）正式上课，共 20 周
  // 来源：同上 PDF，8 月第 1 周 30 日「正式上课」
  '2027-2028-1': (year: 2027, month: 8, day: 30, weeks: 20),
};

/// 一个法定节假日（放假区间）。
class SwustHoliday {
  const SwustHoliday({
    required this.name,
    required this.start,
    required this.end,
  });

  final String name;

  /// 放假第一天（含）。
  final DateTime start;

  /// 放假最后一天（含）。
  final DateTime end;
}

/// 校历里的法定节假日。
///
/// 来源：教务处《2027年春季、秋季学期校历》PDF。
///
/// ## 只记放假，不记补班
///
/// PDF 里有「X月X日班」的标注，那是**教职工补班**。学校学生不调休——
/// 补班日学生照常放假，所以这里不收录。
final List<SwustHoliday> swustHolidays = [
  // ── 2026 秋 ──
  SwustHoliday(
    name: '中秋节',
    start: DateTime(2026, 9, 15),
    end: DateTime(2026, 9, 15),
  ),
  SwustHoliday(
    name: '国庆节',
    start: DateTime(2026, 10, 1),
    end: DateTime(2026, 10, 7),
  ),
  SwustHoliday(
    name: '元旦',
    start: DateTime(2027, 1, 1),
    end: DateTime(2027, 1, 1),
  ),
  // ── 2027 春 ──
  SwustHoliday(
    name: '清明节',
    start: DateTime(2027, 4, 3),
    end: DateTime(2027, 4, 5),
  ),
  SwustHoliday(
    name: '劳动节',
    start: DateTime(2027, 5, 1),
    end: DateTime(2027, 5, 5),
  ),
  SwustHoliday(
    name: '端午节',
    start: DateTime(2027, 6, 9),
    end: DateTime(2027, 6, 9),
  ),
  // ── 2027 秋 ──
  SwustHoliday(
    name: '中秋节',
    start: DateTime(2027, 9, 15),
    end: DateTime(2027, 9, 15),
  ),
  SwustHoliday(
    name: '国庆节',
    start: DateTime(2027, 10, 1),
    end: DateTime(2027, 10, 7),
  ),
  SwustHoliday(
    name: '元旦',
    start: DateTime(2028, 1, 1),
    end: DateTime(2028, 1, 1),
  ),
];

/// 某天是不是法定节假日。是则返回该假期，否则 null。
SwustHoliday? holidayOf(DateTime day) {
  final d = DateTime(day.year, day.month, day.day);
  for (final h in swustHolidays) {
    if (!d.isBefore(h.start) && !d.isAfter(h.end)) return h;
  }
  return null;
}
