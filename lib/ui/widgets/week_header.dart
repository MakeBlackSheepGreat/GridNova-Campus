/// 课表页顶部：周次导航。
///
/// 设计目标是**尽量不占垂直空间**——手机上一屏能看到的课越多越好。
/// 所以压成两行：
///   1. 「第 14 周 [本周]」+ 左右箭头（高度 40）
///   2. 细周次选择条（高度 34，可横滑）
///
/// 学期名不再单独占一行，挪到周次条右侧的小字里。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/models.dart';
import '../theme.dart';

class WeekHeader extends StatefulWidget {
  const WeekHeader({
    super.key,
    required this.semester,
    required this.week,
    required this.currentWeek,
    required this.totalWeeks,
    required this.onWeekSelected,
    required this.onPrev,
    required this.onNext,
    required this.onToday,
    this.semesters = const [],
    this.onSemesterSelected,
    this.onOpenStyle,
    this.onSync,
    this.syncing = false,
  });

  final Semester? semester;
  final int week;
  final int currentWeek;
  final int totalWeeks;
  final ValueChanged<int> onWeekSelected;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onToday;
  /// 可选的历史学期列表。
  final List<Semester> semesters;
  final ValueChanged<String>? onSemesterSelected;
  /// 打开课表样式弹窗。
  final VoidCallback? onOpenStyle;
  /// 同步教务系统。
  final VoidCallback? onSync;
  final bool syncing;

  @override
  State<WeekHeader> createState() => _WeekHeaderState();
}

class _WeekHeaderState extends State<WeekHeader> {
  final ScrollController _chips = ScrollController();

  @override
  void didUpdateWidget(WeekHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.week != widget.week) _scrollToSelected();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToSelected());
  }

  void _scrollToSelected() {
    if (!_chips.hasClients) return;
    const itemExtent = 38.0;
    final target = (widget.week - 1) * itemExtent - 100;
    _chips.animateTo(
      target.clamp(0.0, _chips.position.maxScrollExtent),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _chips.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sem = widget.semester;
    final isCurrent = widget.week == widget.currentWeek;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 第一行：周次 + 本周 + 箭头
        SizedBox(
          height: 38,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  '第 ${widget.week} 周',
                  style: AppTheme.titleLarge.copyWith(fontSize: 20, height: 1.1),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: isCurrent
                      ? null
                      : () {
                          HapticFeedback.selectionClick();
                          widget.onToday();
                        },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: isCurrent
                          ? AppTheme.accent.withValues(alpha: 0.14)
                          : AppTheme.surfaceHigh,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: isCurrent ? AppTheme.accent.withValues(alpha: 0.5) : AppTheme.outline,
                      ),
                    ),
                    child: Text(
                      isCurrent ? '本周' : '回本周',
                      style: AppTheme.caption.copyWith(
                        fontSize: 9.5,
                        fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w400,
                        color: isCurrent ? AppTheme.accent : AppTheme.textSecondary,
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                if (sem != null)
                  Flexible(
                    child: _SemesterPicker(
                      current: sem,
                      semesters: widget.semesters,
                      onSelected: widget.onSemesterSelected,
                    ),
                  ),
                const SizedBox(width: 6),
                // 课表页没有 AppBar，样式与同步按钮放在这一行，
                // 不再单独占一条 56px 的顶栏。
                if (widget.onOpenStyle != null)
                  _HeaderIconButton(icon: Icons.tune_rounded, onTap: widget.onOpenStyle),
                const SizedBox(width: 2),
                if (widget.onSync != null)
                  _HeaderIconButton(
                    icon: Icons.sync_rounded,
                    onTap: widget.syncing ? null : widget.onSync,
                    busy: widget.syncing,
                  ),
              ],
            ),
          ),
        ),

        // 第二行：细周次条
        SizedBox(
          height: 32,
          child: ListView.builder(
            controller: _chips,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: widget.totalWeeks,
            itemBuilder: (context, index) {
              final w = index + 1;
              final selected = w == widget.week;
              final current = w == widget.currentWeek;
              return GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  widget.onWeekSelected(w);
                },
                child: Container(
                  width: 34,
                  margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected
                        ? AppTheme.accent
                        : (current
                            ? AppTheme.accent.withValues(alpha: 0.1)
                            : Colors.transparent),
                    borderRadius: BorderRadius.circular(7),
                    border: current && !selected
                        ? Border.all(color: AppTheme.accent.withValues(alpha: 0.4))
                        : null,
                  ),
                  child: Text(
                    '$w',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected
                          ? Colors.white
                          : (current ? AppTheme.accent : AppTheme.textTertiary),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 2),
      ],
    );
  }
}

/// 学期下拉选择器：可在历史学期之间切换。
///
/// 同步不会删除旧学期的数据，所以这里列出所有抓过的学期，
/// 用户能回看以前的课表。
class _SemesterPicker extends StatelessWidget {
  const _SemesterPicker({
    required this.current,
    required this.semesters,
    this.onSelected,
  });

  final Semester current;
  final List<Semester> semesters;
  final ValueChanged<String>? onSelected;

  @override
  Widget build(BuildContext context) {
    // 只有一个学期时不做成下拉，避免出现点了没反应的控件
    if (semesters.length <= 1 || onSelected == null) {
      return Text(
        current.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.right,
        style: AppTheme.caption.copyWith(fontSize: 10, color: AppTheme.textTertiary),
      );
    }

    return PopupMenuButton<String>(
      tooltip: '切换学期',
      initialValue: current.id,
      onSelected: onSelected,
      offset: const Offset(0, 28),
      color: AppTheme.surfaceHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: AppTheme.outline),
      ),
      itemBuilder: (context) => [
        for (final s in semesters)
          PopupMenuItem<String>(
            value: s.id,
            height: 40,
            child: Row(
              children: [
                Icon(
                  s.id == current.id ? Icons.check_rounded : Icons.circle_outlined,
                  size: 14,
                  color: s.id == current.id ? AppTheme.accent : AppTheme.textTertiary,
                ),
                const SizedBox(width: 9),
                Flexible(
                  child: Text(
                    s.name,
                    style: AppTheme.body.copyWith(
                      fontSize: 12.5,
                      fontWeight: s.id == current.id ? FontWeight.w600 : FontWeight.w400,
                      color: s.id == current.id ? AppTheme.accent : AppTheme.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              current.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.caption.copyWith(fontSize: 10, color: AppTheme.textTertiary),
            ),
          ),
          const SizedBox(width: 3),
          Icon(Icons.expand_more_rounded, size: 14, color: AppTheme.textTertiary),
        ],
      ),
    );
  }
}

/// 周次头里的小图标按钮（替代原 AppBar 的动作）。
class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({required this.icon, this.onTap, this.busy = false});

  final IconData icon;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 30,
        height: 30,
        child: Center(
          child: busy
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(
                  icon,
                  size: 19,
                  color: onTap == null
                      ? AppTheme.textTertiary.withValues(alpha: 0.4)
                      : AppTheme.textSecondary,
                ),
        ),
      ),
    );
  }
}