part of 'motion_page.dart';

/// 选择器 chip：转发共用实现 [ThemePageSelectChip]（高 kChipHeight、圆角 kDecorRadius、
/// 文字双轴居中、左右 14 / 上下 8）。保留这个薄封装是为了不动调用点。
Widget _selectChip(
  BuildContext context, {
  required String label,
  required bool selected,
  required VoidCallback onTap,
}) => ThemePageSelectChip(label: label, selected: selected, onTap: onTap);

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
