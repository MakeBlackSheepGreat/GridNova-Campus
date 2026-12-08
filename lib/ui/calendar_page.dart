/// 校历（二级页）。
///
/// ## 内容
///
///   * 学期列表：起止日期、总周数、当前周
///   * 月历：点开看每天是上课还是放假
///   * 法定节假日：从 `swustHolidays` 读，**放假全校一致**
///
/// ## 为什么不管「上班」日期
///
/// 校历 PDF 里有「X月X日班」这种标注，那是**教职工上班**（调休补班）。
/// 西南科技大学学生不调休——补班日学生照常放假。
///
/// 所以这里只标放假，不标补班。标了反而误导。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/campus_time.dart';
import '../school/school.dart';
import '../data/models.dart';
import 'breakpoints.dart';
import 'state/app_state.dart';
import 'theme.dart';

/// 打开校历页。
Future<void> showCalendarPage(BuildContext context) {
  return Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const CalendarPage()));
}

class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key});

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  /// 当前显示的月份。
  late DateTime _month;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('校历'),
        titleTextStyle: AppTheme.titleLarge.copyWith(fontSize: 19),
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: ContentClamp(
        maxWidth: 760,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            Breakpoint.of(context).pagePadding,
            8,
            Breakpoint.of(context).pagePadding,
            32,
          ),
          children: [
            _SemesterList(
              semesters: state.semesters,
              active: state.semester,
              calendar: state.school.calendar,
              // 点学期 → 月历跳到那个学期的开学月
              onSelect: (start) =>
                  setState(() => _month = DateTime(start.year, start.month)),
            ),
            const SizedBox(height: 20),
            _MonthCalendar(
              month: _month,
              onPrev: () => setState(
                () => _month = DateTime(_month.year, _month.month - 1),
              ),
              onNext: () => setState(
                () => _month = DateTime(_month.year, _month.month + 1),
              ),
            ),
            const SizedBox(height: 20),
            _HolidayList(),
            if (state.calendarEvents.isNotEmpty) ...[
              const SizedBox(height: 20),
              _MyEvents(events: state.calendarEvents),
            ],
          ],
        ),
      ),
    );
  }
}

// ── 学期列表 ────────────────────────────────────────────

/// 学期列表：已同步的学期 + 内置校历，合并成一份、每行可点。
///
/// 之前这里只列 `state.semesters`（同步过的），综合页另有一份
/// `swustCalendar`（内置的、含未来学年）——两份数据互不相干，
/// 而且都不能点，看不出「点一下能跳到那个学期」。
///
/// 现在合成一份：同步过的排在前面并标「当前」，内置的补在后面，
/// 点任意一行把月历跳到那个学期的开学月。
class _SemesterList extends StatelessWidget {
  const _SemesterList({
    required this.semesters,
    this.active,
    required this.onSelect,
    required this.calendar,
  });

  final List<Semester> semesters;
  final Semester? active;
  final ValueChanged<DateTime> onSelect;

  /// 学校档案里的校历（已同步学期之外的补充）。
  final Map<String, TermDate> calendar;

  @override
  Widget build(BuildContext context) {
    // 1) 已同步的学期
    final entries = <_TermEntry>[];
    final seen = <String>{};
    for (final s in semesters) {
      seen.add(s.id);
      entries.add(
        _TermEntry(
          id: s.id,
          name: s.name,
          start: s.startDate,
          weeks: s.totalWeeks,
          synced: true,
        ),
      );
    }
    // 2) 内置校历里还没同步的，补在后面
    calendar.forEach((id, info) {
      if (seen.contains(id)) return;
      entries.add(
        _TermEntry(
          id: id,
          name: _semesterNameOf(id),
          start: DateTime(info.year, info.month, info.day),
          weeks: info.weeks,
          synced: false,
        ),
      );
    });

    if (entries.isEmpty) return const SizedBox.shrink();
    entries.sort((a, b) => b.start.compareTo(a.start));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Label('学期'),
        for (final e in entries)
          _SemesterTile(
            entry: e,
            isActive: e.id == active?.id,
            onTap: () => onSelect(e.start),
          ),
      ],
    );
  }
}

/// 一行学期数据（同步的和内置的统一表示）。
class _TermEntry {
  const _TermEntry({
    required this.id,
    required this.name,
    required this.start,
    required this.weeks,
    required this.synced,
  });

  final String id;
  final String name;
  final DateTime start;
  final int weeks;

  /// 是否已同步（有课表数据）。false 表示只有内置校历日期。
  final bool synced;
}

/// `2026-09-07` → `9/7`
String _fmt(DateTime d) => '${d.month}/${d.day}';

/// `2026-2027-1` → `2026-2027学年第一学期`
String _semesterNameOf(String id) {
  final parts = id.split('-');
  if (parts.length < 3) return id;
  const cn = ['', '一', '二', '三'];
  final seq = int.tryParse(parts[2]) ?? 0;
  final label = seq >= 1 && seq <= 3 ? cn[seq] : parts[2];
  return '${parts[0]}-${parts[1]}学年第$label学期';
}

class _SemesterTile extends StatelessWidget {
  const _SemesterTile({
    required this.entry,
    required this.isActive,
    required this.onTap,
  });

  final _TermEntry entry;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final end = entry.start.add(Duration(days: entry.weeks * 7 - 1));
    final now = DateTime.now();
    final isNow = !now.isBefore(entry.start) && !now.isAfter(end);

    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.fromLTRB(13, 11, 11, 11),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isActive ? AppTheme.accent : AppTheme.outline,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.calendar_month_outlined,
                  size: 17,
                  color: isActive ? AppTheme.accent : AppTheme.textSecondary,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              entry.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.body.copyWith(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (isActive) ...[
                            const SizedBox(width: 7),
                            _Tag(text: '当前', color: AppTheme.accent),
                          ] else if (isNow) ...[
                            const SizedBox(width: 7),
                            _Tag(text: '进行中', color: AppTheme.success),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        // 「未同步」放这儿而不是标题行：学校学期名有 11 个字，
                        // 标题行再塞标签会被截成「2027-2028学年第一...」。
                        '${entry.synced ? '' : '未同步 · '}'
                        '${_fmt(entry.start)} 开学 · '
                        '共 ${entry.weeks} 周 · '
                        '${_fmt(end)} 结束',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.caption.copyWith(
                          fontSize: 10.5,
                          color: AppTheme.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 17,
                  color: AppTheme.textTertiary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: AppTheme.caption.copyWith(
          fontSize: 9,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _MonthCalendar extends StatelessWidget {
  const _MonthCalendar({
    required this.month,
    required this.onPrev,
    required this.onNext,
  });

  final DateTime month;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month, 1);
    // 周一为一周起点
    final lead = (first.weekday - 1) % 7;
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final total = lead + daysInMonth;
    final rows = ((total + 6) / 7).floor();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 月份切换
        Row(
          children: [
            const _Label('月历'),
            const Spacer(),
            _ArrowBtn(icon: Icons.chevron_left_rounded, onTap: onPrev),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                '${month.year} 年 ${month.month} 月',
                style: AppTheme.body.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            _ArrowBtn(icon: Icons.chevron_right_rounded, onTap: onNext),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.outline),
          ),
          child: Column(
            children: [
              // 星期表头
              Row(
                children: [
                  for (final w in const ['一', '二', '三', '四', '五', '六', '日'])
                    Expanded(
                      child: Center(
                        child: Text(
                          w,
                          style: AppTheme.caption.copyWith(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textTertiary,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              for (var r = 0; r < rows; r++)
                Row(
                  children: [
                    for (var c = 0; c < 7; c++)
                      Expanded(
                        child: _DayCell(
                          date: _cellDate(r, c, lead, daysInMonth),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  DateTime? _cellDate(int row, int col, int lead, int daysInMonth) {
    final idx = row * 7 + col - lead + 1;
    if (idx < 1 || idx > daysInMonth) return null;
    return DateTime(month.year, month.month, idx);
  }
}

/// 一天。
class _DayCell extends StatelessWidget {
  const _DayCell({this.date});

  final DateTime? date;

  @override
  Widget build(BuildContext context) {
    if (date == null) {
      return const SizedBox(height: 40);
    }

    final d = date!;
    final holiday = holidayOf(d);
    final isToday = _isToday(d);

    return SizedBox(
      height: 40,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isToday
                  ? AppTheme.accent
                  : holiday != null
                  ? AppTheme.danger.withValues(alpha: 0.13)
                  : Colors.transparent,
              shape: BoxShape.circle,
            ),
            child: Text(
              '${d.day}',
              style: TextStyle(
                fontSize: 11.5,
                height: 1,
                fontWeight: isToday || holiday != null
                    ? FontWeight.w700
                    : FontWeight.w400,
                color: isToday
                    ? Colors.white
                    : holiday != null
                    ? AppTheme.danger
                    : AppTheme.textSecondary,
              ),
            ),
          ),
          if (holiday != null)
            Text(
              '休',
              style: TextStyle(
                fontSize: 8,
                height: 1.2,
                fontWeight: FontWeight.w600,
                color: AppTheme.danger,
              ),
            )
          else
            const SizedBox(height: 10),
        ],
      ),
    );
  }

  static bool _isToday(DateTime d) {
    final n = DateTime.now();
    return d.year == n.year && d.month == n.month && d.day == n.day;
  }
}

// ── 节假日列表 ──────────────────────────────────────────

class _HolidayList extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    // 只显示今天之后（含）的
    final upcoming =
        context
            .watch<AppState>()
            .school
            .holidays
            .where(
              (h) => !h.end.isBefore(DateTime(now.year, now.month, now.day)),
            )
            .toList()
          ..sort((a, b) => a.start.compareTo(b.start));

    if (upcoming.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Label('放假安排'),
        for (final h in upcoming.take(8))
          _HolidayTile(holiday: h, nowYear: now.year),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Text(
            '只列放假，不列补班——学校学生不调休，教职工的补班日学生照常放假。',
            style: AppTheme.caption.copyWith(
              fontSize: 9.5,
              height: 1.5,
              color: AppTheme.textTertiary,
            ),
          ),
        ),
      ],
    );
  }
}

class _HolidayTile extends StatelessWidget {
  const _HolidayTile({required this.holiday, required this.nowYear});

  final SwustHoliday holiday;

  /// 只用来判断要不要在日期前标年份。
  final int nowYear;

  @override
  Widget build(BuildContext context) {
    final days = holiday.end.difference(holiday.start).inDays + 1;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: AppTheme.outline.withValues(alpha: 0.7)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: AppTheme.danger.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                '休',
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.danger,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                holiday.name,
                style: AppTheme.body.copyWith(fontSize: 13),
              ),
            ),
            Text(
              // 跨年的假期标上年份。不标的话 2027 和 2028 的元旦
              // 都显示成「1/1 · 1 天」，看起来像重复了两条。
              '${holiday.start.year != nowYear ? '${holiday.start.year}/' : ''}'
              '${holiday.start.month}/${holiday.start.day}'
              '${days > 1 ? '–${holiday.end.month}/${holiday.end.day}' : ''}'
              ' · $days 天',
              style: AppTheme.caption.copyWith(
                fontSize: 10.5,
                color: AppTheme.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── 我的日程 ────────────────────────────────────────────

class _MyEvents extends StatelessWidget {
  const _MyEvents({required this.events});

  final List<CalendarEvent> events;

  static String _hm(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  /// 标题下面那行：地点 + 提醒。两样都没有就整行不画。
  static String _subLine(CalendarEvent e) {
    final parts = <String>[];
    if (e.location != null && e.location!.isNotEmpty) {
      parts.add('@${e.location!}');
    }
    final m = e.remindBeforeMinutes;
    if (m != null) {
      if (m <= 0) {
        parts.add('准时提醒');
      } else if (m < 60) {
        parts.add('提前 $m 分钟');
      } else if (m % 60 == 0) {
        parts.add('提前 ${m ~/ 60} 小时');
      } else {
        parts.add('提前 ${m ~/ 60}h${m % 60}m');
      }
    }
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final sorted = [...events]..sort((a, b) => a.startAt.compareTo(b.startAt));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Label('我的日程'),
        for (final e in sorted.take(10))
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: AppTheme.accent.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.event_available_rounded,
                    size: 15,
                    color: AppTheme.accent,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.body.copyWith(fontSize: 13),
                        ),
                        if (_subLine(e).isNotEmpty)
                          Row(
                            children: [
                              if (e.remindBeforeMinutes != null) ...[
                                Icon(
                                  Icons.notifications_active_outlined,
                                  size: 10,
                                  color: AppTheme.textTertiary,
                                ),
                                const SizedBox(width: 3),
                              ],
                              Expanded(
                                child: Text(
                                  _subLine(e),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.caption.copyWith(
                                    fontSize: 10.5,
                                    color: AppTheme.textTertiary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  Text(
                    // 带结束时间。原来只有开始时刻，「11:30」看不出
                    // 这条日程持续多久。
                    '${e.startAt.month}/${e.startAt.day} '
                    '${_hm(e.startAt)}–${_hm(e.endAt)}',
                    style: AppTheme.caption.copyWith(
                      fontSize: 10.5,
                      color: AppTheme.textTertiary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ── 小部件 ──────────────────────────────────────────────

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 9),
      child: Text(
        text,
        style: AppTheme.caption.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
          color: AppTheme.textTertiary,
        ),
      ),
    );
  }
}

class _ArrowBtn extends StatelessWidget {
  const _ArrowBtn({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Icon(icon, size: 20, color: AppTheme.textSecondary),
      ),
    );
  }
}
