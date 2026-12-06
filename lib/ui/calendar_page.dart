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

import '../core/swust_time.dart';
import '../data/models.dart';
import 'breakpoints.dart';
import 'state/app_state.dart';
import 'theme.dart';

/// 打开校历页。
Future<void> showCalendarPage(BuildContext context) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const CalendarPage()),
  );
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
            _SemesterList(semesters: state.semesters, active: state.semester),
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

class _SemesterList extends StatelessWidget {
  const _SemesterList({required this.semesters, this.active});

  final List<Semester> semesters;
  final Semester? active;

  @override
  Widget build(BuildContext context) {
    if (semesters.isEmpty) {
      return const SizedBox.shrink();
    }
    final sorted = [...semesters]..sort((a, b) => b.startDate.compareTo(a.startDate));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Label('学期'),
        for (final s in sorted) _SemesterTile(semester: s, isActive: s.id == active?.id),
      ],
    );
  }
}

class _SemesterTile extends StatelessWidget {
  const _SemesterTile({required this.semester, required this.isActive});

  final Semester semester;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Container(
        padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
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
                          semester.name,
                          style: AppTheme.body.copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (isActive) ...[
                        const SizedBox(width: 7),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: AppTheme.accent.withValues(alpha: 0.13),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '当前',
                            style: AppTheme.caption.copyWith(
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.accent,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${_fmt(semester.startDate)} 开学 · '
                    '共 ${semester.totalWeeks} 周 · '
                    '${_fmt(_endOf(semester))} 结束',
                    style: AppTheme.caption.copyWith(
                      fontSize: 10,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _fmt(DateTime d) => '${d.year} 年 ${d.month} 月 ${d.day} 日';

  /// 学期最后一天：第 totalWeeks 周的周日。
  static DateTime _endOf(Semester s) =>
      s.mondayOf(s.totalWeeks).add(const Duration(days: 6));
}

// ── 月历 ────────────────────────────────────────────────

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
    final upcoming = swustHolidays
        .where((h) => !h.end.isBefore(DateTime(now.year, now.month, now.day)))
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));

    if (upcoming.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Label('放假安排'),
        for (final h in upcoming.take(8)) _HolidayTile(holiday: h),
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
  const _HolidayTile({required this.holiday});

  final SwustHoliday holiday;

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
                    color: AppTheme.accent.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.event_available_rounded,
                      size: 15, color: AppTheme.accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      e.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.body.copyWith(fontSize: 13),
                    ),
                  ),
                  Text(
                    '${e.startAt.month}/${e.startAt.day} '
                    '${e.startAt.hour.toString().padLeft(2, '0')}:'
                    '${e.startAt.minute.toString().padLeft(2, '0')}',
                    style: AppTheme.caption.copyWith(
                      fontSize: 10.5,
                      color: AppTheme.textTertiary,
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
