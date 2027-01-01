part of 'course_detail_sheet.dart';

class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      // 装饰小件：左右 10 / 上下 4，kDecorRadius(10)。
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(kDecorRadius),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _DateHint extends StatelessWidget {
  const _DateHint({
    required this.semester,
    required this.session,
    required this.week,
    required this.nextWeek,
    required this.onJump,
  });

  final Semester semester;
  final CourseSession session;
  final int week;
  final int? nextWeek;
  final ValueChanged<int> onJump;

  @override
  Widget build(BuildContext context) {
    if (!session.inWeek(week)) {
      if (nextWeek == null) {
        return const SizedBox.shrink();
      }
      final date = semester.dateOf(nextWeek!, session.weekday);
      return _Banner(
        icon: Icons.info_outline_rounded,
        color: AppTheme.warning,
        text:
            '本周（第 $week 周）没有这节课，下次上课在第 $nextWeek 周 ${date.month}月${date.day}日',
        action: '跳到第 $nextWeek 周',
        onAction: () => onJump(nextWeek!),
      );
    }
    final date = semester.dateOf(week, session.weekday);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(
        '本节课日期：${date.year}年${date.month}月${date.day}日',
        style: AppTheme.caption.copyWith(
          color: AppTheme.textTertiary,
          fontSize: 11,
        ),
      ),
    );
  }
}

/// 语义色提示条（警告/来源说明）。圆角统一 12，与 SheetHint 一致。
class _Banner extends StatelessWidget {
  const _Banner({
    required this.icon,
    required this.color,
    required this.text,
    this.action,
    this.onAction,
  });

  final IconData icon;
  final Color color;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(kCardRadius),
        border: Border.all(color: color.withValues(alpha: 0.24)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: kIconTextGap),
          Expanded(
            child: Text(
              text,
              style: AppTheme.caption.copyWith(color: color, height: 1.5),
            ),
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                action!,
                style: TextStyle(fontSize: 11, color: color),
              ),
            ),
        ],
      ),
    );
  }
}

class _OtherSessionRow extends StatelessWidget {
  const _OtherSessionRow({
    required this.session,
    required this.schedule,
    required this.color,
    required this.active,
  });

  final CourseSession session;
  final Schedule schedule;
  final Color color;
  final bool active;

  static const _names = ['一', '二', '三', '四', '五', '六', '日'];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(kCardRadius),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 26,
            decoration: BoxDecoration(
              color: active ? color : color.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '周${_names[session.weekday - 1]} · 第 ${session.startSlot}'
                  '${session.endSlot > session.startSlot ? "-${session.endSlot}" : ""} 节',
                  style: AppTheme.body.copyWith(fontSize: 13),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    schedule.rangeOf(session.startSlot, session.endSlot),
                    if (session.displayLocation != null &&
                        session.displayLocation!.isNotEmpty)
                      session.displayLocation!,
                    if (session.teacher != null && session.teacher!.isNotEmpty)
                      session.teacher!,
                  ].join(' · '),
                  style: AppTheme.caption.copyWith(fontSize: 11),
                ),
              ],
            ),
          ),
          if (active)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(kDecorRadius),
              ),
              child: Text(
                '本周',
                style: TextStyle(
                  fontSize: 9.5,
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
