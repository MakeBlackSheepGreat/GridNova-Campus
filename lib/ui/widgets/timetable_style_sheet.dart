/// 课表样式设置弹窗。
///
/// 从课表页右上角的调节按钮打开。所有改动即时生效并写入保险库，
/// 不需要点「保存」，关掉弹窗就是保存。
///
/// 放在这里而不是设置页，是因为这些参数全部与课表直接相关：
/// 调字号、调间距、开关地点，眼睛都盯着背后的课表，改完立刻看到结果。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme.dart';

/// 打开课表样式弹窗。
Future<void> showTimetableStyleSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _TimetableStyleSheet(),
  );
}

class _TimetableStyleSheet extends StatelessWidget {
  const _TimetableStyleSheet();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.4,
      maxChildSize: 0.94,
      expand: false,
      builder: (context, controller) {
        return Container(
          decoration: BoxDecoration(
            color: AppTheme.surfaceHigh,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
            border: Border.all(color: AppTheme.outline, width: 0.5),
          ),
          child: ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(0, 10, 0, 32),
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.outline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Text('课表样式', style: AppTheme.title.copyWith(fontSize: 18)),
                    const Spacer(),
                    Text(
                      '改动即时生效',
                      style: AppTheme.caption.copyWith(
                        fontSize: 10.5,
                        color: AppTheme.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              const _GroupLabel('布局'),
              _SliderRow(
                icon: Icons.text_fields_rounded,
                title: '课程名字号',
                value: state.courseFontSize,
                min: 8,
                max: 16,
                divisions: 16,
                display: state.courseFontSize.toStringAsFixed(1),
                onChanged: (v) => state.updateAppearance(courseFontSize: v),
              ),
              _SliderRow(
                icon: Icons.place_outlined,
                title: '地点字号',
                value: state.locationFontSize,
                min: 7,
                max: 13,
                divisions: 12,
                display: state.locationFontSize.toStringAsFixed(1),
                onChanged: (v) => state.updateAppearance(locationFontSize: v),
              ),
              _SliderRow(
                icon: Icons.opacity_rounded,
                title: '卡片透明度',
                value: state.cardOpacity,
                min: 0.3,
                max: 1.0,
                divisions: 14,
                display: state.cardOpacity.toStringAsFixed(2),
                onChanged: (v) => state.updateAppearance(cardOpacity: v),
              ),

              const SizedBox(height: 8),
              const _GroupLabel('显示内容'),
              _SwitchRow(
                icon: Icons.location_on_outlined,
                title: '显示上课地点',
                subtitle: '格子里显示教室',
                value: state.showLocation,
                onChanged: (v) => state.updateAppearance(showLocation: v),
              ),
              _SwitchRow(
                icon: Icons.weekend_outlined,
                title: '显示周末',
                subtitle: '多出周六、周日两列',
                value: state.showWeekend,
                onChanged: (v) => state.toggleWeekend(v),
              ),
              _SwitchRow(
                icon: Icons.view_compact_outlined,
                title: '紧凑密度',
                subtitle: '每节占更少高度，一屏看到更多',
                value: state.repository?.document.settings.density == 'compact',
                onChanged: (v) => state.updateSettings(
                  state.repository!.document.settings.copyWith(
                    density: v ? 'compact' : 'standard',
                  ),
                ),
              ),

              const SizedBox(height: 8),
              const _GroupLabel('外观'),
              _ThemeRow(
                current: state.themeMode,
                onChanged: (m) => state.updateAppearance(themeMode: m),
              ),
              _SliderRow(
                icon: Icons.format_size_rounded,
                title: '全局字号',
                value: state.fontScale,
                min: 0.85,
                max: 1.30,
                divisions: 9,
                display: '${(state.fontScale * 100).round()}%',
                onChanged: (v) => state.updateAppearance(fontScale: v),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
      child: Text(
        text,
        style: AppTheme.caption.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: AppTheme.textTertiary,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.display,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String display;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 16, 0),
      child: Column(
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: AppTheme.textSecondary),
              const SizedBox(width: 11),
              Text(title, style: AppTheme.body.copyWith(fontSize: 13.5)),
              const Spacer(),
              Text(
                display,
                style: AppTheme.body.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.accent,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.5),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 13),
            ),
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: divisions,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 16, 10),
        child: Row(
          children: [
            Icon(icon, size: 17, color: AppTheme.textSecondary),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTheme.body.copyWith(fontSize: 13.5)),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AppTheme.caption.copyWith(
                      fontSize: 10.5,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            Switch.adaptive(
              value: value,
              activeThumbColor: AppTheme.accent,
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    );
  }
}

class _ThemeRow extends StatelessWidget {
  const _ThemeRow({required this.current, required this.onChanged});

  final String current;
  final ValueChanged<String> onChanged;

  static const _options = [
    ('dark', '深色', Icons.dark_mode_outlined),
    ('light', '浅色', Icons.light_mode_outlined),
    ('system', '跟随系统', Icons.brightness_auto_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      child: Row(
        children: [
          for (final (value, label, icon) in _options) ...[
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(value),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: current == value
                        ? AppTheme.accent.withValues(alpha: 0.14)
                        : AppTheme.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: current == value ? AppTheme.accent : AppTheme.outline,
                    ),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        icon,
                        size: 16,
                        color: current == value ? AppTheme.accent : AppTheme.textTertiary,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: current == value ? FontWeight.w600 : FontWeight.w400,
                          color: current == value ? AppTheme.accent : AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (value != _options.last.$1) const SizedBox(width: 7),
          ],
        ],
      ),
    );
  }
}
