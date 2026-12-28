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

/// 选择器 chip：转发共用实现 [ThemePageSelectChip]（高 kChipHeight、圆角 kDecorRadius、
/// 文字双轴居中、左右 14 / 上下 8）。保留这个薄封装是为了不动调用点。
Widget _selectChip(
  BuildContext context, {
  required String label,
  required bool selected,
  required VoidCallback onTap,
}) => ThemePageSelectChip(label: label, selected: selected, onTap: onTap);

/// 权限行的状态胶囊：已授权 / 去授权。
class _PermissionBadge extends StatelessWidget {
  const _PermissionBadge({required this.granted});

  final bool granted;

  @override
  Widget build(BuildContext context) {
    final color = granted ? AppTheme.success : AppTheme.warning;
    // 状态小徽标属于装饰小件：底板走 kDecorRadius，文字用 Center + height 1.2 双轴居中。
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(kDecorRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: MediaQuery.withNoTextScaling(
          child: Text(
            granted ? '已授权' : '去授权',
            style: AppTheme.caption.copyWith(
              fontSize: 11,
              height: 1.2,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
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
                _selectChip(
                  context,
                  label: entry.$2,
                  selected: previewType == entry.$1,
                  onTap: () => onTypeChanged(entry.$1),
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
    return SizedBox(
      height: kChipHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          // 步进器属于装饰小件（尺寸 ≤ 48），走 kDecorRadius 一档。
          borderRadius: BorderRadius.circular(kDecorRadius),
          border: Border.all(
            color: AppTheme.outline,
            strokeAlign: BorderSide.strokeAlignInside,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _StepButton(
              icon: Icons.remove_rounded,
              onTap: () => onChanged((value - 1 + 24) % 24),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Center(
                child: MediaQuery.withNoTextScaling(
                  child: Text(
                    '${value.toString().padLeft(2, '0')}:00',
                    style: AppTheme.body.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),
            _StepButton(
              icon: Icons.add_rounded,
              onTap: () => onChanged((value + 1) % 24),
            ),
          ],
        ),
      ),
    );
  }
}

/// 步进按钮：36×40 的点击区，图标固定居中，不靠 padding 硬推。
class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 36,
      height: kChipHeight,
      child: InkWell(
        onTap: onTap,
        child: Center(
          child: Icon(icon, size: 18, color: AppTheme.textSecondary),
        ),
      ),
    );
  }
}
