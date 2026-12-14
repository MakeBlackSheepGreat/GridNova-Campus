/// 考试安排页。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import 'state/app_state.dart';
import '../fetch/adapter.dart' show SyncScope;
import 'breakpoints.dart';
import 'theme.dart';
import 'widgets/glass.dart';
import 'widgets/captcha_dialog.dart';
import 'widgets/empty_state.dart';
import 'home_page.dart';
import 'widgets/home_intent.dart';

ExamRecord? nearestUpcomingExam(Iterable<ExamRecord> exams, DateTime now) {
  final upcoming =
      exams.where((exam) => exam.phaseAt(now) == ExamPhase.upcoming).toList()
        ..sort((a, b) => a.startsAt!.compareTo(b.startsAt!));
  return upcoming.firstOrNull;
}

bool reviewExamDateChanged(CalendarEvent event, ExamRecord exam) {
  final planned = event.relatedExamAt;
  final current = exam.startsAt ?? exam.examDate;
  return planned != null &&
      current != null &&
      (planned.year != current.year ||
          planned.month != current.month ||
          planned.day != current.day);
}

/// 考试安排（独立页面）。
///
/// 已经并入成绩页的「考试」分段，这个类保留给外部直接跳转用
/// （比如通知点击、首页快捷入口）。
class ExamsPage extends StatelessWidget {
  const ExamsPage({super.key});

  @override
  Widget build(BuildContext context) => const ExamsBody();
}

/// 考试安排的正文。
///
/// 抽成独立 Widget 是为了嵌进成绩页——两个页面用同一份实现，
/// 不重复维护。
class ExamsBody extends StatefulWidget {
  const ExamsBody({super.key, this.bottomPad});

  /// 底部留白。null 时用 bottomNavPadding(context)。
  final double? bottomPad;

  @override
  State<ExamsBody> createState() => _ExamsBodyState();
}

class _ExamsBodyState extends State<ExamsBody> {
  double get bottomPad => widget.bottomPad ?? bottomNavPadding(context);

  /// 找到某场考试所属的学期（用于算「第几周」）。
  Semester? _semOf(AppState state, ExamRecord e) {
    for (final s in state.semesters) {
      if (s.id == e.semesterId) return s;
    }
    return null;
  }

  Timer? _clock;

  Future<void> _planReview(AppState state, ExamRecord exam) async {
    final examDate = exam.examDate;
    if (examDate == null) return;
    final initial = examDate.subtract(const Duration(days: 3));
    final today = DateTime.now();
    final first = DateTime(today.year, today.month, today.day);
    final last = DateTime(examDate.year, examDate.month, examDate.day);
    if (first.isAfter(last)) return;
    final date = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(first) ? first : initial,
      firstDate: first,
      lastDate: last,
      helpText: '选择复习日期',
    );
    if (date == null || !mounted) return;
    final duplicate = state.calendarEvents.any((event) {
      final sameDate =
          event.startAt.year == date.year &&
          event.startAt.month == date.month &&
          event.startAt.day == date.day;
      return event.relatedExamId == exam.id && sameDate && !event.completed;
    });
    if (duplicate) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('这场考试当天已有待完成的复习任务')));
      return;
    }
    final startTime = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 19, minute: 0),
    );
    if (startTime == null || !mounted) return;
    final start = DateTime(
      date.year,
      date.month,
      date.day,
      startTime.hour,
      startTime.minute,
    );
    if (start.isBefore(DateTime.now())) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('请选择当前时间之后的复习时段')));
      return;
    }
    final saved = await state.addCalendarEvent(
      title: '${exam.courseName}复习',
      startAt: start,
      endAt: start.add(const Duration(minutes: 90)),
      relatedExamId: exam.id,
      relatedExamAt: exam.startsAt ?? exam.examDate,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(saved ? '复习任务已添加' : '保存失败，请检查所选时间')));
  }

  Future<void> _rescheduleReview(
    AppState state,
    ExamRecord exam,
    CalendarEvent event,
  ) async {
    final examDate = exam.examDate;
    if (examDate == null) return;
    final now = DateTime.now();
    final first = DateTime(now.year, now.month, now.day);
    final last = DateTime(examDate.year, examDate.month, examDate.day);
    if (first.isAfter(last)) return;
    final date = await showDatePicker(
      context: context,
      initialDate: event.startAt.isBefore(first)
          ? first
          : event.startAt.isAfter(last)
          ? last
          : event.startAt,
      firstDate: first,
      lastDate: last,
      helpText: '重新安排复习日期',
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(event.startAt),
    );
    if (time == null || !mounted) return;
    final start = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (start.isBefore(DateTime.now())) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('请选择当前时间之后的复习时段')));
      return;
    }
    final saved = await state.addCalendarEvent(
      existingId: event.id,
      title: event.title,
      startAt: start,
      endAt: start.add(event.endAt.difference(event.startAt)),
      location: event.location,
      remindBeforeMinutes: event.remindBeforeMinutes,
      relatedExamId: exam.id,
      relatedExamAt: exam.startsAt ?? examDate,
      completed: event.completed,
    );
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(saved ? '复习安排已更新' : '保存失败，请重试')));
    }
  }

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    context.select(
      (AppState s) => (s.browsing.examScope, s.pullToRefresh, s.repository),
    );
    // 列表在原文档中原地更新，保留快照供 Provider 逐项比较。
    context.select((AppState s) => s.semesters.toList(growable: false));
    context.select(
      (AppState s) => s.repository?.document.exams.toList(growable: false),
    );
    context.select((AppState s) => s.calendarEvents.toList(growable: false));
    final all = state.repository?.document.exams ?? const <ExamRecord>[];

    if (all.isEmpty) {
      return EmptyState(
        icon: Icons.event_note_outlined,
        title: '还没有考试安排',
        message: '教务系统公布考试安排后，同步一次就会显示在这里，\n并自动计算倒计时与考场信息。',
        actionLabel: '手机号登录 / 同步',
        onAction: () => HomePageIntent.of(context)?.goToTab(kSettingsTab),
      );
    }

    // 学期下拉：全部 + 所有真的有考试的学期。
    final semesters = state.semestersWithExams;
    final scopes = <({String? id, String label})>[
      (id: null, label: '全部考试'),
      ...semesters.map((s) => (id: s.id, label: s.name)),
    ];

    var scope = state.browsing.examScope;
    if (scope != null && !semesters.any((s) => s.id == scope)) {
      scope = null;
    }

    final exams = state.examsFor(scope);
    final scopeLabel = scopes
        .firstWhere((s) => s.id == scope, orElse: () => scopes.first)
        .label;

    final now = DateTime.now();
    final groups = {
      for (final phase in ExamPhase.values) phase: <ExamRecord>[],
    };
    for (final exam in exams) {
      groups[exam.phaseAt(now)]!.add(exam);
    }
    for (final entry in groups.entries) {
      entry.value.sort((a, b) {
        final x = a.startsAt ?? a.examDate, y = b.startsAt ?? b.examDate;
        if (x == null) {
          return y == null ? a.courseName.compareTo(b.courseName) : 1;
        }
        if (y == null) {
          return -1;
        }
        return entry.key == ExamPhase.finished
            ? y.compareTo(x)
            : x.compareTo(y);
      });
    }
    final nextExam = nearestUpcomingExam(exams, now);
    if (nextExam != null) groups[ExamPhase.upcoming]!.remove(nextExam);
    const labels = {
      ExamPhase.ongoing: '进行中',
      ExamPhase.upcoming: '即将开始',
      ExamPhase.pending: '时间待确认',
      ExamPhase.finished: '已结束',
    };

    return RefreshIndicator(
      // 下拉刷新：由「交互 → 下拉刷新」控制，关闭时退化成普通列表
      onRefresh: () async {
        if (!state.pullToRefresh) return;
        await state.sync(
          scope: SyncScope.exams,
          onCaptcha: (c) => showCaptchaDialog(context, c),
        );
      },
      child: ListView(
        key: const PageStorageKey('exams'),
        // 底部避让由宿主页面决定（嵌在成绩页时下面没有底栏）
        padding: EdgeInsets.fromLTRB(
          Breakpoint.of(context).pagePadding,
          8,
          Breakpoint.of(context).pagePadding,
          bottomPad,
        ),
        children: [
          _ScopeSelector(
            label: scopeLabel,
            scopes: scopes,
            selected: scope,
            onSelect: (id) => setState(() => state.browsing.examScope = id),
          ),
          const SizedBox(height: 8),
          for (final task in state.calendarEvents.where(
            (event) =>
                event.relatedExamId != null &&
                !all.any((exam) => exam.id == event.relatedExamId),
          ))
            Card(
              child: ListTile(
                leading: const Icon(Icons.event_busy_outlined),
                title: Text('${task.title} · 考试安排已取消或已移除'),
                subtitle: const Text('请确认是否还需要这项复习任务。'),
                trailing: IconButton(
                  tooltip: '删除复习任务',
                  onPressed: () => state.removeCalendarEvent(task.id),
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ),
            ),
          if (nextExam != null) ...[
            _NextExamCard(
              exam: nextExam,
              now: now,
              semester: _semOf(state, nextExam),
              reviewTasks: state.calendarEvents
                  .where((event) => event.relatedExamId == nextExam.id)
                  .toList(),
              onAddReview: () => _planReview(state, nextExam),
              onRescheduleReview: (event) =>
                  _rescheduleReview(state, nextExam, event),
              onRemoveReview: state.removeCalendarEvent,
            ),
            const SizedBox(height: 8),
          ],
          for (final entry in groups.entries)
            if (entry.value.isNotEmpty) ...[
              SectionLabel('${labels[entry.key]} · ${entry.value.length}'),
              for (final e in entry.value)
                _ExamCard(
                  exam: e,
                  now: now,
                  semester: _semOf(state, e),
                  muted: entry.key == ExamPhase.finished,
                ),
            ],
        ],
      ),
    );
  }
}

class _NextExamCard extends StatelessWidget {
  const _NextExamCard({
    required this.exam,
    required this.now,
    required this.reviewTasks,
    required this.onAddReview,
    required this.onRescheduleReview,
    required this.onRemoveReview,
    this.semester,
  });

  final ExamRecord exam;
  final DateTime now;
  final Semester? semester;
  final List<CalendarEvent> reviewTasks;
  final VoidCallback onAddReview;
  final ValueChanged<CalendarEvent> onRescheduleReview;
  final ValueChanged<String> onRemoveReview;

  @override
  Widget build(BuildContext context) => Card(
    color: Theme.of(context).colorScheme.primaryContainer,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.push_pin_outlined, size: 17),
              const SizedBox(width: 7),
              Text(
                '最近一场考试',
                style: AppTheme.body.copyWith(fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              Text(
                _countdown(exam.startsAt, now),
                style: AppTheme.body.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Text(exam.courseName, style: AppTheme.title.copyWith(fontSize: 17)),
          const SizedBox(height: 4),
          Text(
            [
              if (exam.examDate != null) _date(exam.examDate!),
              if (exam.startTime != null) exam.startTime!,
              if (exam.location?.isNotEmpty == true) exam.location!,
              if (exam.seatNo?.isNotEmpty == true) '座位 ${exam.seatNo}',
            ].join(' · '),
          ),
          if (semester != null && exam.examDate != null)
            Text(
              '${semester!.name} · 第 ${semester!.weekOf(exam.examDate!)} 周',
              style: AppTheme.caption,
            ),
          const SizedBox(height: 8),
          for (final task in reviewTasks)
            Row(
              children: [
                Icon(
                  task.completed
                      ? Icons.check_circle
                      : Icons.menu_book_outlined,
                  size: 16,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    '${task.title} · ${task.startAt.month}/${task.startAt.day} '
                    '${task.startAt.hour.toString().padLeft(2, '0')}:'
                    '${task.startAt.minute.toString().padLeft(2, '0')}',
                  ),
                ),
                if (!task.completed)
                  const Text('待完成', style: TextStyle(fontSize: 11)),
                if (reviewExamDateChanged(task, exam))
                  TextButton(
                    onPressed: () => onRescheduleReview(task),
                    child: const Text('改期'),
                  ),
                IconButton(
                  tooltip: '删除复习任务',
                  onPressed: () => onRemoveReview(task.id),
                  icon: const Icon(Icons.close_rounded, size: 17),
                ),
              ],
            ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: onAddReview,
              icon: const Icon(Icons.add_task_rounded, size: 17),
              label: Text(reviewTasks.isEmpty ? '安排复习' : '再加一项'),
            ),
          ),
        ],
      ),
    ),
  );

  String _countdown(DateTime? start, DateTime now) {
    if (start == null) return '时间待确认';
    final minutes = start.difference(now).inMinutes;
    if (minutes < 60) return '还有 $minutes 分钟';
    if (minutes < 1440) return '还有 ${minutes ~/ 60} 小时';
    return '还有 ${(DateTime(start.year, start.month, start.day).difference(DateTime(now.year, now.month, now.day)).inDays)} 天';
  }

  String _date(DateTime date) => '${date.month}月${date.day}日';
}

/// 学期下拉选择器（与成绩页同一套外观）。
/// 「全部」这一项在 PopupMenuButton 里用的哨兵值。
///
/// PopupMenuItem 的 value 不能是 null——PopupMenuButton 会把 null
/// 当作「未选中」，导致点击不触发 onSelected。
const String _kScopeAll = '__all__';

class _ScopeSelector extends StatelessWidget {
  const _ScopeSelector({
    required this.label,
    required this.scopes,
    required this.selected,
    required this.onSelect,
  });

  final String label;
  final List<({String? id, String label})> scopes;
  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      // 同成绩页：value 不能是 null，否则点击不触发 onSelected。
      child: PopupMenuButton<String>(
        tooltip: '切换学期',
        initialValue: selected ?? _kScopeAll,
        onSelected: (v) => onSelect(v == _kScopeAll ? null : v),
        offset: const Offset(0, 44),
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
          side: BorderSide(color: AppTheme.outline),
        ),
        itemBuilder: (context) => [
          for (final s in scopes)
            PopupMenuItem<String>(
              value: s.id ?? _kScopeAll,
              height: 44,
              child: Row(
                children: [
                  Icon(
                    s.id == selected
                        ? Icons.check_rounded
                        : Icons.circle_outlined,
                    size: 15,
                    color: s.id == selected
                        ? AppTheme.accent
                        : AppTheme.textTertiary,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    s.label,
                    style: AppTheme.body.copyWith(
                      fontSize: 13,
                      fontWeight: s.id == selected
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: s.id == selected
                          ? AppTheme.accent
                          : AppTheme.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
        ],
        child: Container(
          padding: const EdgeInsets.fromLTRB(13, 9, 11, 9),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: AppTheme.outline),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.calendar_month_rounded,
                size: 15,
                color: AppTheme.textSecondary,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: AppTheme.body.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 5),
              Icon(
                Icons.expand_more_rounded,
                size: 17,
                color: AppTheme.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExamCard extends StatelessWidget {
  const _ExamCard({
    required this.exam,
    required this.now,
    this.semester,
    this.muted = false,
  });

  final ExamRecord exam;
  final DateTime now;
  final Semester? semester;
  final bool muted;

  /// 距考试还有几天（按自然日算）。
  ///
  /// 不能用 `start.difference(now).inDays`：那是截断取整。
  /// 周六 13:35 距周日 10:00 实际相差 20 小时，inDays 会得到 0，
  /// 于是明天的考试显示成「今天」。
  /// 这里只比较日期部分，跨过零点就算一天。
  static int? _daysUntil(DateTime? target, DateTime now) {
    if (target == null) return null;
    final a = DateTime(target.year, target.month, target.day);
    final b = DateTime(now.year, now.month, now.day);
    return a.difference(b).inDays;
  }

  @override
  Widget build(BuildContext context) {
    final start = exam.startsAt ?? exam.examDate;
    final days = _daysUntil(start, now);

    // 没有考试日期的走紧凑样式。
    //
    // 之前它们和正常考试用同一张卡片：120px 高、只有一个「时间待定」，
    // 7 条这样的记录白占了近一屏。紧凑样式一行放得下，同样的空间
    // 能多显示 4 倍。
    if (start == null) {
      return _buildCompact(context);
    }
    final isSoon = days != null && days >= 0 && days <= 3;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        radius: 15,
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        border: Border.all(
          color: isSoon && !muted
              ? AppTheme.warning.withValues(alpha: 0.4)
              : AppTheme.outline,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 日期块
            Container(
              width: 46,
              padding: const EdgeInsets.symmetric(vertical: 7),
              decoration: BoxDecoration(
                color: muted
                    ? AppTheme.surfaceHigh
                    : AppTheme.accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                children: [
                  Text(
                    '${start.month}/${start.day}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: muted ? AppTheme.textTertiary : AppTheme.accent,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _weekdayName(start.weekday),
                    style: AppTheme.caption.copyWith(
                      fontSize: 9.5,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                  // 第几周：直接给出周次，比换算日期直观。
                  if (semester != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      '第${semester!.weekOf(start)}周',
                      style: AppTheme.caption.copyWith(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w600,
                        color: muted
                            ? AppTheme.textTertiary
                            : AppTheme.accent.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    exam.courseName,
                    style: AppTheme.body.copyWith(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: muted
                          ? AppTheme.textSecondary
                          : AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 3,
                    children: [
                      Text(
                        exam.startsAt == null
                            ? '时间待定'
                            : exam.endsAt != null &&
                                  exam.endsAt!.isAfter(exam.startsAt!)
                            ? '${exam.startTime} - ${exam.endTime}'
                            : '${exam.startTime} 开始 · 结束待定',
                        style: AppTheme.caption.copyWith(fontSize: 12),
                      ),
                      if (exam.examBatch?.isNotEmpty == true)
                        Text(exam.examBatch!, style: AppTheme.caption),
                    ],
                  ),
                  if (exam.location != null && exam.location!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          Icons.place_outlined,
                          size: 12,
                          color: AppTheme.textTertiary,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            [
                              exam.location!,
                              if (exam.seatNo != null &&
                                  exam.seatNo!.isNotEmpty)
                                '座位 ${exam.seatNo}',
                            ].join(' · '),
                            style: AppTheme.caption.copyWith(fontSize: 11),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (!muted && days != null && days >= 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: (isSoon ? AppTheme.warning : AppTheme.textTertiary)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  exam.phaseAt(now) == ExamPhase.ongoing
                      ? '进行中'
                      : days == 0
                      ? '今天'
                      : '$days 天后',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: isSoon ? AppTheme.warning : AppTheme.textSecondary,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// 无日期考试的紧凑行。
  Widget _buildCompact(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: GlassCard(
        radius: 11,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        border: Border.all(color: AppTheme.outline.withValues(alpha: 0.7)),
        child: Row(
          children: [
            Icon(
              Icons.schedule_rounded,
              size: 14,
              color: AppTheme.textTertiary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                exam.courseName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.body.copyWith(fontSize: 13),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '时间待定',
              style: AppTheme.caption.copyWith(
                fontSize: 10,
                color: AppTheme.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _weekdayName(int weekday) {
    const names = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    return names[(weekday - 1).clamp(0, 6)];
  }
}
