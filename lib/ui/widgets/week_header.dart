/// 课表页顶部：学期、周次导航。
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
  });

  final Semester? semester;
  final int week;
  final int currentWeek;
  final int totalWeeks;
  final ValueChanged<int> onWeekSelected;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onToday;

  @override
  State<WeekHeader> createState() => _WeekHeaderState();
}

class _WeekHeaderState extends State<WeekHeader> {
  final ScrollController _chips = ScrollController();

  @override
  void didUpdateWidget(WeekHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.week != widget.week) {
      _scrollToSelected();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToSelected());
  }

  void _scrollToSelected() {
    if (!_chips.hasClients) return;
    const itemExtent = 44.0;
    final target = (widget.week - 1) * itemExtent - 80;
    _chips.animateTo(
      target.clamp(0.0, _chips.position.maxScrollExtent),
      duration: const Duration(milliseconds: 260),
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

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      sem?.name ?? '尚未设置学期',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.caption.copyWith(
                        color: AppTheme.textSecondary,
                        fontWeight: FontWeight.w500,
                        fontSize: 11.5,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          '第 ${widget.week} 周',
                          style: AppTheme.titleLarge.copyWith(fontSize: 22),
                        ),
                        const SizedBox(width: 8),
                        if (isCurrent)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppTheme.accent.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              '本周',
                              style: AppTheme.caption.copyWith(
                                color: AppTheme.accent,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          )
                        else
                          GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              widget.onToday();
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppTheme.surfaceHigh,
                                borderRadius: BorderRadius.circular(5),
                                border: Border.all(color: AppTheme.outline),
                              ),
                              child: Text(
                                '回到本周',
                                style: AppTheme.caption.copyWith(fontSize: 10),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              _RoundIconButton(icon: Icons.chevron_left_rounded, onTap: widget.week > 1 ? widget.onPrev : null),
              const SizedBox(width: 6),
              _RoundIconButton(
                icon: Icons.chevron_right_rounded,
                onTap: widget.week < widget.totalWeeks ? widget.onNext : null,
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 30,
            child: ListView.separated(
              controller: _chips,
              scrollDirection: Axis.horizontal,
              itemCount: widget.totalWeeks,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (context, index) {
                final w = index + 1;
                final selected = w == widget.week;
                final isCurrentWeek = w == widget.currentWeek;
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    widget.onWeekSelected(w);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected
                          ? AppTheme.accent
                          : (isCurrentWeek ? AppTheme.accent.withValues(alpha: 0.12) : AppTheme.surfaceHigh),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: selected
                            ? AppTheme.accent
                            : (isCurrentWeek ? AppTheme.accent.withValues(alpha: 0.4) : AppTheme.outline),
                      ),
                    ),
                    child: Text(
                      '$w',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected ? Colors.white : (isCurrentWeek ? AppTheme.accent : AppTheme.textSecondary),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({required this.icon, this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Material(
      color: AppTheme.surfaceHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: AppTheme.outline),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 36,
          height: 36,
          child: Icon(
            icon,
            size: 20,
            color: enabled ? AppTheme.textPrimary : AppTheme.textTertiary.withValues(alpha: 0.5),
          ),
        ),
      ),
    );
  }
}
