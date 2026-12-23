/// 设置页与已迁移大插件共用的设置行、卡片和控件。
library;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'glass.dart';

class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      radius: 22,
      padding: EdgeInsets.zero,
      child: Column(children: children),
    );
  }
}

class SettingsDivider extends StatelessWidget {
  const SettingsDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      indent: 68,
      endIndent: 18,
      color: AppTheme.outline.withValues(alpha: 0.55),
    );
  }
}

/// 设置项前的柔和彩色圆形图标座，对齐 DSH Go 的浅色圆角设置卡片。
class SettingsIconBadge extends StatelessWidget {
  const SettingsIconBadge({super.key, required this.icon, this.danger = false});
  final IconData icon;
  final bool danger;

  static const List<(Color, Color)> _tones = [
    (Color(0xFF3F67C4), Color(0xFFE2ECFF)), // 雾蓝
    (Color(0xFFA0611F), Color(0xFFFFE9D2)), // 琥珀
    (Color(0xFF6B58B0), Color(0xFFECE4FF)), // 暮紫
    (Color(0xFF2B7D58), Color(0xFFDDF4E8)), // 松石绿
    (Color(0xFF23777E), Color(0xFFDDF2F2)), // 青
  ];

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark;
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
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Icon(icon, size: 20, color: fg),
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
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            SettingsIconBadge(icon: icon, danger: danger),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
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
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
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
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            ),
            child: Slider(
              value: value.clamp(0.85, 1.30),
              min: 0.85,
              max: 1.30,
              divisions: 9,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}
