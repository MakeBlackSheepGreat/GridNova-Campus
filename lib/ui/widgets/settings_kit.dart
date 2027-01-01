/// 设置页与已迁移大插件共用的设置行、卡片和控件。
///
/// 卡片与分隔线已并入主题页 kit（[ThemePageCard] / [ThemePageDivider]），
/// 这里只保留设置页语义的薄壳与行项，避免两套圆角（22/24）继续分叉。
library;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'theme_page_kit.dart';

// ── 滑杆统一参数 ────────────────────────────────────────────

/// 滑杆轨道高度。
const double kSliderTrackHeight = 3;

/// 滑杆拇指半径。
///
/// 之前 8 份滑块行各写一套参数，拇指半径漂成 6.5 / 7 / 8 三档、按压半径
/// 漂成 13 / 14 两档。这里统一取 7 + 14（占多数的基准值）；色相条是另一种
/// 视觉（渐变轨道 + 白色拇指 8），不套这套参数。
const double kSliderThumbRadius = 7;

/// 滑杆按压半径，与 [kSliderThumbRadius] 配对。
const double kSliderOverlayRadius = 14;

/// 滑块行统一使用的 [SliderTheme]：只补轨道、拇指与按压三档，其余继承当前主题。
SliderThemeData settingsSliderTheme(BuildContext context) {
  return SliderTheme.of(context).copyWith(
    trackHeight: kSliderTrackHeight,
    thumbShape: const RoundSliderThumbShape(
      enabledThumbRadius: kSliderThumbRadius,
    ),
    overlayShape: const RoundSliderOverlayShape(
      overlayRadius: kSliderOverlayRadius,
    ),
  );
}

/// 设置分组卡片：主题页同款 G20 卡片，禁止再单独定义一套圆角。
class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ThemePageCard(children: children);
}

/// 设置分组内的分隔线：左侧缩进到标题文字（68），与行项图标座对齐。
class SettingsDivider extends StatelessWidget {
  const SettingsDivider({super.key});

  @override
  Widget build(BuildContext context) =>
      const ThemePageDivider(indent: kDividerIndentWithIcon);
}

/// 设置项前的柔和彩色圆形图标座，对齐 DSH Go 的浅色圆角设置卡片。
class SettingsIconBadge extends StatelessWidget {
  const SettingsIconBadge({
    super.key,
    required this.icon,
    this.danger = false,
    this.size = kIconBadgeSize,
  });
  final IconData icon;
  final bool danger;

  /// 图标座直径，默认 [kIconBadgeSize]；图标按直径的一半绘制。
  final double size;

  static const List<(Color, Color)> _tones = [
    (Color(0xFF3F67C4), Color(0xFFE2ECFF)), // 雾蓝
    (Color(0xFFA0611F), Color(0xFFFFE9D2)), // 琥珀
    (Color(0xFF6B58B0), Color(0xFFECE4FF)), // 暮紫
    (Color(0xFF2B7D58), Color(0xFFDDF4E8)), // 松石绿
    (Color(0xFF23777E), Color(0xFFDDF2F2)), // 青
  ];

  @override
  Widget build(BuildContext context) {
    // 明暗判定统一走 Theme：静态字段在系统深色切换、主题动画期间是旧值。
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tone = _tones[icon.codePoint % _tones.length];
    final fg = danger
        ? AppTheme.danger
        : dark
        ? HSLColor.fromColor(tone.$1).withLightness(0.74).toColor()
        : tone.$1;
    final bg = danger
        ? AppTheme.danger.withValues(alpha: dark ? 0.20 : 0.12)
        : dark
        ? tone.$1.withValues(alpha: 0.24)
        : tone.$2;
    // 用 DecoratedBox 单独画圆，再让图标在固定尺寸盒里居中：Container 把
    // 「背景 + alignment」混在一起，圆边与外层裁剪叠加时就容易出现毛边。
    // 圆形不用 ClipOval（多一层裁剪只会更毛），交给 BoxDecoration 自己
    // 抗锯齿绘制。
    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
        child: Center(
          child: Icon(icon, size: size / 2, color: fg),
        ),
      ),
    );
  }
}

class SettingsTile extends StatelessWidget {
  const SettingsTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.trailing,
    this.danger = false,
    this.padding = kTilePadding,
    // 多行标题（如插件功能清单）时把图标座对齐到首行，避免看起来「浮在中间」。
    this.alignTop = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool danger;

  /// 行内边距，默认 [kTilePadding]（16/14）。
  final EdgeInsets padding;

  /// 多行标题（例如插件功能清单）时把图标座对齐到首行。
  final bool alignTop;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: padding,
        child: Row(
          // 图标座与两行文字整体垂直居中：之前 Row 默认挤在顶部，
          // 46 高的图标座配 40 高的文字列时会显得「字偏上」。
          crossAxisAlignment: alignTop
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          children: [
            SettingsIconBadge(icon: icon, danger: danger),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    softWrap: true,
                    style: AppTheme.body.copyWith(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      height: 1.35,
                      color: danger ? AppTheme.danger : AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    softWrap: true,
                    style: AppTheme.caption.copyWith(
                      fontSize: 12.5,
                      height: 1.45,
                      color: AppTheme.textSecondary.withValues(alpha: 0.78),
                    ),
                  ),
                ],
              ),
            ),
            ?trailing,
            if (onTap != null && trailing == null)
              Icon(
                Icons.chevron_right_rounded,
                size: 24,
                color: AppTheme.textTertiary,
              ),
          ],
        ),
      ),
    );
  }
}

/// 全局字号滑块，窄屏与大字号下保留可换行的弹性标签布局。
class SettingsFontScaleRow extends StatelessWidget {
  const SettingsFontScaleRow({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      // 上下等距 12，左右等距 16；原来 12/8 会让标题看着偏上。
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SettingsIconBadge(icon: Icons.format_size_rounded),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  '全局字号',
                  softWrap: true,
                  style: AppTheme.body.copyWith(fontSize: 14, height: 1.35),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${(value * 100).round()}%',
                style: AppTheme.body.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.accent,
                ),
              ),
            ],
          ),
          SliderTheme(
            data: settingsSliderTheme(context),
            child: Slider(
              value: value.clamp(0.85, 1.30),
              min: 0.85,
              max: 1.30,
              divisions: 9,
              onChanged: onChanged,
            ),
          ),
          // 量程是 85%~130%，所以 100% 落在轨道 1/3 处。不标端点的话，
          // 右上角写着 100%、滑块却在左边三分之一，看着像没对齐。
          // 左右各让出 24：Slider 的轨道两端本来就被拇指半径 + 内边距收进去。
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '85%',
                  style: AppTheme.caption.copyWith(
                    fontSize: 10.5,
                    color: AppTheme.textTertiary,
                  ),
                ),
                Text(
                  '130%',
                  style: AppTheme.caption.copyWith(
                    fontSize: 10.5,
                    color: AppTheme.textTertiary,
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

/// 通用滑块行：[SettingsTile] 行头（图标座 + 标题 + 副标题 + 右侧当前值）
/// 下面接一条滑杆。
///
/// 玻璃质感、手势与触感、动效、通知四页原来各抄了一份逐字节相同的
/// `_sliderRow`，参数、内距、字号、滑杆参数全一样；这里收成唯一实现，
/// 新增滑块行直接复用，不要再复制。
class SettingsSliderRow extends StatelessWidget {
  const SettingsSliderRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.display,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  /// 行头右侧的当前值文案（如 `80%`）。
  final String display;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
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
          SliderTheme(
            data: settingsSliderTheme(context),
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

/// 紧凑设置行：13.5 标题 + 10.5 副标题 + 18 号前置图标，用于弹窗与密集列表。
///
/// 与页面级 [SettingsTile] 分成两档是刻意的：弹窗一屏要放 6~10 行，40 的
/// 图标座会把每行撑到 68 高。原来这第二档字号被抄了 8 份（课表样式 5 行、
/// 课表导入 2 行、课程列表 1 行），图标尺寸还在 17/18 之间漂移；这里收成
/// 唯一实现，新增弹窗行项直接复用。
class SettingsCompactTile extends StatelessWidget {
  const SettingsCompactTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.iconSize = kCompactIconSize,
    this.iconColor,
    this.titleColor,
    this.titleWeight,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final double iconSize;
  final Color? iconColor;
  final Color? titleColor;
  final FontWeight? titleWeight;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            icon,
            size: iconSize,
            color: iconColor ?? AppTheme.textSecondary,
          ),
          const SizedBox(width: kCompactIconGap),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTheme.body.copyWith(
                    fontSize: kCompactTitleSize,
                    fontWeight: titleWeight,
                    color: titleColor,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: AppTheme.caption.copyWith(
                      fontSize: kCompactSubtitleSize,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
    if (onTap == null) return row;
    return InkWell(onTap: onTap, child: row);
  }
}

/// 紧凑设置行的标题字号。第二档字号只在这里定义一次。
const double kCompactTitleSize = 13.5;

/// 紧凑设置行的副标题字号。
const double kCompactSubtitleSize = 10.5;

/// 紧凑设置行的前置图标尺寸（原 17/18 两档，统一取占多数的 18）。
const double kCompactIconSize = 18;

/// 紧凑设置行图标与文字的间距。
const double kCompactIconGap = 11;
