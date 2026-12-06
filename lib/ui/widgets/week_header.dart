/// 课表页顶部：周次导航 + 学期切换 + 页面动作。
///
/// 布局只有两行，尽量不占垂直空间：
///   1. 「第 14 周」+ 学期下拉 + 样式/同步按钮（38）
///   2. 细周次选择条（32）
///
/// 课表页没有 AppBar，所以样式与同步按钮放在第一行右侧。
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // ── 第一行 ──────────────────────────────────────────
        SizedBox(
          height: 38,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Text(
                  '第 ${widget.week} 周',
                  style: AppTheme.titleLarge.copyWith(fontSize: 19, height: 1.1),
                ),
                const SizedBox(width: 8),

                // 学期名占中间剩余宽度。
                //
                // 这里必须用 Expanded（参与弹性分配），不能用
                // Spacer + Flexible 组合——那样文字会拿到无界宽度，
                // 被渲染成一条竖线。
                Expanded(
                  child: sem == null
                      ? const SizedBox.shrink()
                      : Align(
                          alignment: Alignment.centerRight,
                          child: _SemesterPicker(
                            current: sem,
                            semesters: widget.semesters,
                            onSelected: widget.onSemesterSelected,
                          ),
                        ),
                ),

                const SizedBox(width: 4),
                // 一键回到本周：当前周不在视野内时显示。
                //
                // onToday 之前定义了、也传进来了，但从来没在这里用过——
                // 所以用户反馈「希望有个一键本周按钮」。
                if (widget.week != widget.currentWeek)
                  _HeaderIconButton(
                    icon: Icons.today_rounded,
                    onTap: widget.onToday,
                  ),
                if (widget.onOpenStyle != null)
                  _HeaderIconButton(
                    icon: Icons.tune_rounded,
                    onTap: widget.onOpenStyle,
                  ),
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

        // ── 第二行：细周次条 ────────────────────────────────
        SizedBox(
          height: 32,
          child: ListView.builder(
            controller: _chips,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10),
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
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$w',
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.05,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                          color: selected
                              ? Colors.white
                              : (current ? AppTheme.accent : AppTheme.textTertiary),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      // 当前周加个小圆点，没选中也能一眼找到
                      if (current)
                        Container(
                          width: 3,
                          height: 3,
                          margin: const EdgeInsets.only(top: 1),
                          decoration: BoxDecoration(
                            color: selected ? Colors.white : AppTheme.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// 学期下拉选择器。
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
    // 只有一个学期时不做成下拉，避免点了没反应的控件
    if (semesters.length <= 1 || onSelected == null) {
      return Text(
        current.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.right,
        style: AppTheme.caption.copyWith(fontSize: 10.5, color: AppTheme.textTertiary),
      );
    }

    return PopupMenuButton<String>(
      tooltip: '切换学期',
      initialValue: current.id,
      onSelected: onSelected,
      offset: const Offset(-120, 28),
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      // 菜单宽度不能跟着触发按钮走，否则学期名会被截断
      constraints: const BoxConstraints(minWidth: 240, maxWidth: 300),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: AppTheme.outline),
      ),
      itemBuilder: (context) => [
        for (final s in semesters)
          PopupMenuItem<String>(
            value: s.id,
            height: 42,
            child: Row(
              children: [
                Icon(
                  s.id == current.id ? Icons.check_rounded : Icons.circle_outlined,
                  size: 14,
                  color: s.id == current.id ? AppTheme.accent : AppTheme.textTertiary,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    s.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
          // Flexible 在这里是安全的：外层 Expanded 已经给了确定宽度
          Flexible(
            child: Text(
              current.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.caption.copyWith(
                fontSize: 10.5,
                color: AppTheme.textTertiary,
              ),
            ),
          ),
          const SizedBox(width: 2),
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
