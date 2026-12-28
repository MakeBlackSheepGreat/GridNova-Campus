part of 'notification_page.dart';

/// 统一滑块行：标签、图标与字号全部来自 [SettingsTile]，只在其下补一条滑杆。
Widget _sliderRow({
  required IconData icon,
  required String title,
  required String subtitle,
  required String display,
  required double value,
  required double min,
  required double max,
  required int divisions,
  required ValueChanged<double> onChanged,
}) {
  return Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SettingsTile(
          icon: icon,
          title: title,
          subtitle: subtitle,
          padding: EdgeInsets.zero,
          trailing: Text(
            display,
            style: AppTheme.caption.copyWith(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppTheme.accent,
            ),
          ),
        ),
        Builder(
          builder: (context) => SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            ),
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: divisions,
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    ),
  );
}

/// 权限行的状态胶囊：已授权 / 去授权。
class _PermissionBadge extends StatelessWidget {
  const _PermissionBadge({required this.granted});

  final bool granted;

  @override
  Widget build(BuildContext context) {
    final color = granted ? AppTheme.success : AppTheme.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(kCardRadius),
      ),
      child: Text(
        granted ? '已授权' : '去授权',
        style: AppTheme.caption.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

/// 可点击行动行的右侧：忙碌时换成进度圈，否则给一个箭头。
class _ActionTrailing extends StatelessWidget {
  const _ActionTrailing({required this.busy});

  final bool busy;

  @override
  Widget build(BuildContext context) {
    if (busy) {
      return const SizedBox(
        width: 16,
        height: 16,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    return Icon(
      Icons.chevron_right_rounded,
      size: 24,
      color: AppTheme.textTertiary,
    );
  }
}

/// 提醒预览：候选排程按渠道筛选，展开后才占高度。
class _PreviewSection extends StatelessWidget {
  const _PreviewSection({
    required this.items,
    required this.previewType,
    required this.onTypeChanged,
  });

  final List<ReminderSpec> items;
  final String previewType;
  final ValueChanged<String> onTypeChanged;

  static const List<(String, String)> _types = [
    ('all', '全部'),
    ('class', '课程'),
    ('exam', '考试'),
    ('event', '日程'),
  ];

  @override
  Widget build(BuildContext context) {
    final plan = previewType == 'all'
        ? items
        : items.where((item) => item.channel == previewType).toList();
    final captionStyle = AppTheme.caption.copyWith(
      fontSize: 12.5,
      height: 1.45,
      color: AppTheme.textSecondary.withValues(alpha: 0.78),
    );
    return ExpansionTile(
      title: Text(
        '提醒预览',
        style: AppTheme.body.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.w500,
          height: 1.35,
        ),
      ),
      subtitle: Text('候选排程。系统登记数与实际送达状态分开展示', style: captionStyle),
      childrenPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (items.isEmpty)
          Text('暂无待提醒事项', style: captionStyle)
        else ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in _types)
                ChoiceChip(
                  label: Text(entry.$2, style: const TextStyle(fontSize: 12)),
                  selected: previewType == entry.$1,
                  onSelected: (_) => onTypeChanged(entry.$1),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text('当前分类 ${plan.length} 条候选提醒', style: captionStyle),
          if (plan.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('该分类没有待提醒事项', style: captionStyle),
            ),
          for (final item in plan)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: AppTheme.body.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${item.triggerAt.toString().substring(0, 16)}  ${item.body}',
                    style: captionStyle,
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

/// 免打扰时段：小时步进，与行项同一套图标座与间距。
class _HourRange extends StatelessWidget {
  const _HourRange({
    required this.start,
    required this.end,
    required this.onStart,
    required this.onEnd,
  });

  final int start;
  final int end;
  final ValueChanged<int> onStart;
  final ValueChanged<int> onEnd;

  @override
  Widget build(BuildContext context) {
    final labelStyle = AppTheme.caption.copyWith(fontSize: 12.5, height: 1.45);
    return Padding(
      padding: kTilePadding,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const SettingsIconBadge(icon: Icons.bedtime_outlined),
          Text('从', style: labelStyle),
          _HourChip(value: start, onChanged: onStart),
          Text('到', style: labelStyle),
          _HourChip(value: end, onChanged: onEnd),
        ],
      ),
    );
  }
}

class _HourChip extends StatelessWidget {
  const _HourChip({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(kCardRadius / 2),
        border: Border.all(
          color: AppTheme.outline,
          strokeAlign: BorderSide.strokeAlignInside,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.remove_rounded, size: 15),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            onPressed: () => onChanged((value - 1 + 24) % 24),
          ),
          Text(
            '${value.toString().padLeft(2, '0')}:00',
            style: AppTheme.body.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add_rounded, size: 15),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            onPressed: () => onChanged((value + 1) % 24),
          ),
        ],
      ),
    );
  }
}
