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
import 'custom_course_sheet.dart';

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

              const _GroupLabel('配色'),
              _PaletteRow(
                current: state.coursePalette,
                onSelect: (p) => state.setCoursePalette(p),
              ),

              _TextModeRow(
                current: state.cardTextModeValue,
                onSelect: (m) => state.setCardTextMode(m),
              ),

              _BackgroundImageRow(state: state),
              if (state.backgroundImagePath != null) ...[
                _SliderRow(
                  icon: Icons.opacity_rounded,
                  title: '背景图强度',
                  value: state.backgroundImageOpacity,
                  min: 0.05,
                  max: 0.5,
                  divisions: 45,
                  display: state.backgroundImageOpacity.toStringAsFixed(2),
                  onChanged: (v) =>
                      state.updateBackgroundImage(opacity: v),
                ),
                _SliderRow(
                  icon: Icons.blur_on_rounded,
                  title: '背景图模糊',
                  value: state.backgroundImageBlur,
                  min: 0,
                  max: 20,
                  divisions: 20,
                  display: state.backgroundImageBlur.toStringAsFixed(0),
                  onChanged: (v) => state.updateBackgroundImage(blur: v),
                ),
              ],

              const _GroupLabel('布局'),
              const _GroupLabel('布局'),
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
              const SizedBox(height: 8),
              const _GroupLabel('自定义'),
              _ActionRow(
                icon: Icons.add_circle_outline_rounded,
                title: '添加自定义课程',
                subtitle: '教务系统里没有的课，手动加进课表',
                onTap: () async {
                  final ok = await showCustomCourseSheet(context);
                  if (ok == true && context.mounted) {
                    Navigator.of(context).pop();
                  }
                },
              ),
              _ActionRow(
                icon: Icons.list_alt_rounded,
                title: '管理自定义课程',
                subtitle: '查看并删除已添加的课程',
                onTap: () {
                  Navigator.of(context).pop();
                  showCustomCourseManager(context);
                },
              ),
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

              // ── 课程卡片 ─────────────────────────────
              const _GroupLabel('课程卡片'),
              _SwitchRow(
                icon: Icons.vertical_align_center_rounded,
                title: '课程卡片内容居中',
                subtitle: '关闭后课程名和地点贴着顶部显示',
                value: state.centerCardContent,
                onChanged: (v) => state.updateAppearance(centerCardContent: v),
              ),
              _SwitchRow(
                icon: Icons.wrap_text_rounded,
                title: '上课地点单独占一行',
                subtitle: '关闭后地点并入课程名，课程名很长时可能看不到地点',
                value: state.locationOnOwnLine,
                onChanged: (v) => state.updateAppearance(locationOnOwnLine: v),
              ),
              _SliderRow(
                icon: Icons.crop_square_rounded,
                title: '外边框宽度',
                value: state.cardBorderWidth,
                min: 0,
                max: 3,
                divisions: 30,
                display: state.cardBorderWidth.toStringAsFixed(1),
                onChanged: (v) => state.updateAppearance(cardBorderWidth: v),
              ),

              // ── 网格 ────────────────────────────────
              const _GroupLabel('网格与间距'),
              _SliderRow(
                icon: Icons.space_bar_rounded,
                title: '列间距',
                value: state.columnGap,
                min: 0,
                max: 8,
                divisions: 16,
                display: state.columnGap.toStringAsFixed(1),
                onChanged: (v) => state.updateAppearance(columnGap: v),
              ),
              _SwitchRow(
                icon: Icons.access_time_rounded,
                title: '时间列显示具体时间',
                subtitle: '关闭后只显示节次号',
                value: state.showTimeInGutter,
                onChanged: (v) => state.updateAppearance(showTimeInGutter: v),
              ),
              _SwitchRow(
                icon: Icons.event_outlined,
                title: '周次行显示具体日期',
                subtitle: '关闭后只显示星期几',
                value: state.showDateInWeekRow,
                onChanged: (v) => state.updateAppearance(showDateInWeekRow: v),
              ),

              // ── 展示内容 ────────────────────────────
              const _GroupLabel('展示内容'),
              _SwitchRow(
                icon: Icons.assignment_outlined,
                title: '课表内展示考试',
                subtitle: '把考试放在对应周次的格子里',
                value: state.showExamInTimetable,
                onChanged: (v) =>
                    state.updateAppearance(showExamInTimetable: v),
              ),
              _SwitchRow(
                icon: Icons.filter_alt_outlined,
                title: '只显示自定义课程',
                subtitle: '暂时隐藏教务同步来的课程，便于核对手动添加的安排',
                value: state.showCustomCoursesOnly,
                onChanged: (v) =>
                    state.updateAppearance(showCustomCoursesOnly: v),
              ),

            ],
          ),
        );
      },
    );
  }
}

/// 一行可点击的动作项（图标 + 标题 + 说明 + 箭头）。
class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 11, 16, 11),
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppTheme.textSecondary),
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
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: AppTheme.textTertiary.withValues(alpha: 0.6),
            ),
          ],
        ),
      ),
    );
  }
}
/// 课表背景图：选择 / 移除。
class _BackgroundImageRow extends StatelessWidget {
  const _BackgroundImageRow({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final has = state.backgroundImagePath != null;
    return InkWell(
      onTap: () async {
        if (has) {
          await state.clearBackgroundImage();
          return;
        }
        final ok = await state.pickBackgroundImage();
        if (!ok && context.mounted) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(const SnackBar(content: Text('没有选择图片')));
        }
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
        child: Row(
          children: [
            Icon(Icons.image_outlined, size: 18, color: AppTheme.textSecondary),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('课表背景图',
                      style: AppTheme.body.copyWith(fontSize: 13.5)),
                  const SizedBox(height: 2),
                  Text(
                    has ? '已设置，点击移除' : '从相册选一张图铺在课表底层',
                    style: AppTheme.caption.copyWith(
                      fontSize: 10.5,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              has ? Icons.delete_outline_rounded : Icons.add_photo_alternate_outlined,
              size: 19,
              color: has ? AppTheme.danger : AppTheme.textTertiary,
            ),
          ],
        ),
      ),
    );
  }
}
/// 卡片文字颜色模式选择。
class _TextModeRow extends StatelessWidget {
  const _TextModeRow({required this.current, required this.onSelect});

  final String current;
  final ValueChanged<String> onSelect;

  static const _modes = [
    (key: 'auto', label: '自动', desc: '跟随配色明暗'),
    (key: 'dark', label: '深色', desc: '统一用深色文字'),
    (key: 'light', label: '浅色', desc: '统一用浅色文字'),
  ];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
      child: Row(
        children: [
          Icon(Icons.text_fields_rounded,
              size: 18, color: AppTheme.textSecondary),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('卡片文字颜色',
                    style: AppTheme.body.copyWith(fontSize: 13.5)),
                const SizedBox(height: 2),
                Text(
                  '个别配色对比度不够时可以手动指定',
                  style: AppTheme.caption.copyWith(
                    fontSize: 10.5,
                    color: AppTheme.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // 三段式切换
          Container(
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppTheme.outline),
            ),
            child: Row(
              children: [
                for (final m in _modes)
                  GestureDetector(
                    onTap: () => onSelect(m.key),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: current == m.key
                            ? AppTheme.accent
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        m.label,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: current == m.key
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: current == m.key
                              ? Colors.white
                              : AppTheme.textSecondary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
/// 配色方案选择：一行显示当前方案的色板，点击弹出全部方案。
class _PaletteRow extends StatelessWidget {
  const _PaletteRow({required this.current, required this.onSelect});

  final CoursePalette current;
  final ValueChanged<CoursePalette> onSelect;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => _pick(context),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
        child: Row(
          children: [
            Icon(Icons.palette_outlined, size: 18, color: AppTheme.textSecondary),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('配色方案', style: AppTheme.body.copyWith(fontSize: 13.5)),
                  const SizedBox(height: 2),
                  Text(
                    '切换后课表颜色立刻变化',
                    style: AppTheme.caption.copyWith(
                      fontSize: 10.5,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            // 当前方案的色板预览
            Row(
              children: [
                for (var i = 0; i < 4; i++)
                  Container(
                    width: 13,
                    height: 13,
                    margin: const EdgeInsets.only(left: 2),
                    decoration: BoxDecoration(
                      color: current.colors[i * 3 % current.colors.length],
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 6),
            Text(
              current.label,
              style: AppTheme.caption.copyWith(fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pick(BuildContext context) async {
    final picked = await showModalBottomSheet<CoursePalette>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        decoration: BoxDecoration(
          color: AppTheme.surfaceHigh,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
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
            const SizedBox(height: 16),
            Text('选择配色方案',
                style: AppTheme.title.copyWith(fontSize: 18)),
            const SizedBox(height: 12),
            for (final p in CoursePalette.values)
              InkWell(
                onTap: () => Navigator.of(context).pop(p),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  child: Row(
                    children: [
                      for (var i = 0; i < 5; i++)
                        Container(
                          width: 18,
                          height: 18,
                          margin: const EdgeInsets.only(right: 3),
                          decoration: BoxDecoration(
                            color: p.colors[i * 2 % p.colors.length],
                            shape: BoxShape.circle,
                          ),
                        ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          p.label,
                          style: AppTheme.body.copyWith(fontSize: 14),
                        ),
                      ),
                      if (p == current)
                        Icon(Icons.check_rounded,
                            size: 19, color: AppTheme.accent),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    if (picked != null) onSelect(picked);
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

