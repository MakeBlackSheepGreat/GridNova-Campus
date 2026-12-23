part of 'theme_page.dart';

const List<Color> _kThemeBackdropLight = [
  Color(0xFFEAF0FF),
  Color(0xFFF2EFFF),
  Color(0xFFEAF4FF),
];
const List<Color> _kThemeBackdropDark = [
  Color(0xFF0D1220),
  Color(0xFF141629),
  Color(0xFF0F1828),
];

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 24, 6, 12),
      child: Text(
        text,
        style: AppTheme.caption.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: AppTheme.textSecondary.withValues(alpha: 0.78),
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => GlassCard(
    radius: 24,
    padding: EdgeInsets.zero,
    child: Column(children: children),
  );
}

class _ModePreviewCard extends StatelessWidget {
  const _ModePreviewCard({
    required this.mode,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String mode;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent;
    Widget surface() {
      if (mode == 'system') {
        return Row(
          children: [
            Expanded(child: _PhonePreview(dark: false)),
            Expanded(child: _PhonePreview(dark: true)),
          ],
        );
      }
      return _PhonePreview(dark: mode == 'dark');
    }

    return Expanded(
      child: MediaQuery.withNoTextScaling(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(
            children: [
              AspectRatio(
                aspectRatio: 0.67,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: selected
                          ? accent
                          : AppTheme.outline.withValues(alpha: 0.55),
                      width: selected ? 2.2 : 1,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: surface(),
                  ),
                ),
              ),
              const SizedBox(height: 9),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? accent : AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PhonePreview extends StatelessWidget {
  const _PhonePreview({required this.dark});
  final bool dark;
  @override
  Widget build(BuildContext context) {
    final accent = dark ? const Color(0xFFAFC0FF) : const Color(0xFF5D78D6);
    final bar = dark
        ? Colors.white.withValues(alpha: 0.22)
        : const Color(0xFF8C9BB8).withValues(alpha: 0.38);
    final bg = dark ? const Color(0xFF1A2030) : const Color(0xFFF1F4FF);
    return Container(
      color: dark ? const Color(0xFF111522) : const Color(0xFFE3EAFF),
      padding: const EdgeInsets.fromLTRB(7, 9, 7, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Container(
                  height: 5,
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FractionallySizedBox(
            widthFactor: 0.58,
            alignment: Alignment.centerRight,
            child: Container(
              height: 8,
              decoration: BoxDecoration(
                color: bar.withValues(alpha: 0.50),
                borderRadius: BorderRadius.circular(5),
              ),
            ),
          ),
          const SizedBox(height: 9),
          for (final w in const [0.84, 0.68, 0.76, 0.52])
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: FractionallySizedBox(
                widthFactor: w,
                child: Container(
                  height: 3.5,
                  decoration: BoxDecoration(
                    color: bar,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
          const Spacer(),
          Container(
            height: 12,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(7),
            ),
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 3),
            child: Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
            ),
          ),
        ],
      ),
    );
  }
}

class _PaletteChooser extends StatelessWidget {
  const _PaletteChooser({
    required this.themes,
    required this.selected,
    required this.customSelected,
    required this.onSelect,
    required this.onCustom,
  });
  final List<Md3Theme> themes;
  final Md3Theme selected;
  final bool customSelected;
  final ValueChanged<Md3Theme> onSelect;
  final VoidCallback onCustom;

  @override
  Widget build(BuildContext context) {
    return MediaQuery.withNoTextScaling(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final t in themes)
            Expanded(
              child: _PaletteOption(
                label: t.label,
                selected: !customSelected && selected == t,
                colorSeed: t.seed,
                onTap: () => onSelect(t),
              ),
            ),
          Expanded(
            child: _PaletteOption(
              label: '自定义',
              selected: customSelected,
              onTap: onCustom,
            ),
          ),
        ],
      ),
    );
  }
}

class _PaletteOption extends StatelessWidget {
  const _PaletteOption({
    required this.label,
    required this.selected,
    required this.onTap,
    this.colorSeed,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? colorSeed;
  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 38,
            height: 38,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? accent : Colors.transparent,
                width: 2,
              ),
            ),
            child: colorSeed != null
                ? DecoratedBox(
                    decoration: BoxDecoration(
                      color: colorSeed,
                      shape: BoxShape.circle,
                    ),
                  )
                : Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: SweepGradient(
                            colors: [
                              Color(0xFFFF6B6B),
                              Color(0xFFFFC857),
                              Color(0xFF52D681),
                              Color(0xFF57B5FF),
                              Color(0xFF8B6BFF),
                              Color(0xFFFF6BD5),
                              Color(0xFFFF6B6B),
                            ],
                          ),
                        ),
                      ),
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.clip,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? accent : AppTheme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _GlassToggleRow extends StatelessWidget {
  const _GlassToggleRow({required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 10, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '晨雾玻璃',
                  style: AppTheme.body.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '让卡片透出背景的柔和光晕',
                  style: AppTheme.caption.copyWith(
                    fontSize: 12.5,
                    color: AppTheme.textSecondary.withValues(alpha: 0.78),
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: AppTheme.accent.withValues(alpha: 0.55),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Switch.adaptive(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _GlassControls extends StatelessWidget {
  const _GlassControls({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _GlassToggleRow(
          value: state.glassEffect,
          onChanged: (value) => state.updateInteraction(glassEffect: value),
        ),
        if (state.glassEffect) ...[
          Divider(
            height: 1,
            indent: 18,
            endIndent: 18,
            color: AppTheme.outline.withValues(alpha: 0.5),
          ),
          _GlassSlider(
            title: '模糊强度',
            desc: '数值越大越朦胧',
            value: state.glassBlur,
            min: 4,
            max: 40,
            divisions: 18,
            display: state.glassBlur.toStringAsFixed(0),
            onChanged: (v) => state.updateInteraction(glassBlur: v),
          ),
          Divider(
            height: 1,
            indent: 18,
            endIndent: 18,
            color: AppTheme.outline.withValues(alpha: 0.5),
          ),
          _GlassSlider(
            title: '不透明度',
            desc: '越低越透，能看见更多背景',
            value: state.glassOpacity,
            min: 0.3,
            max: 1.0,
            divisions: 14,
            display: '${(state.glassOpacity * 100).toStringAsFixed(0)}%',
            onChanged: (v) => state.updateInteraction(glassOpacity: v),
          ),
        ],
      ],
    );
  }
}

class _GlassSlider extends StatelessWidget {
  const _GlassSlider({
    required this.title,
    required this.desc,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.display,
    required this.onChanged,
  });
  final String title;
  final String desc;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String display;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 13, 18, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: AppTheme.body.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Text(
                display,
                style: AppTheme.body.copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            desc,
            style: AppTheme.caption.copyWith(
              fontSize: 12,
              color: AppTheme.textSecondary.withValues(alpha: 0.76),
            ),
          ),
          SliderTheme(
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
        ],
      ),
    );
  }
}

class _WallpaperCard extends StatelessWidget {
  const _WallpaperCard({required this.state});
  final AppState state;
  Future<void> _pick(BuildContext context) async {
    final ok = await state.pickBackgroundImage();
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('未选择背景图片')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final custom = state.backgroundImagePath != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Card(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _WallpaperOption(
                      label: '默认',
                      selected: !custom,
                      icon: null,
                      onTap: () => state.clearBackgroundImage(),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _WallpaperOption(
                      label: '自定义',
                      selected: custom,
                      icon: Icons.image_outlined,
                      onTap: () => _pick(context),
                    ),
                  ),
                ],
              ),
            ),
            Divider(
              height: 1,
              indent: 18,
              endIndent: 18,
              color: AppTheme.outline.withValues(alpha: 0.5),
            ),
            InkWell(
              onTap: () => _pick(context),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '选择自定义壁纸',
                            style: AppTheme.body.copyWith(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            custom ? '已设置 · 点按更换图片' : '用自己的图片替换默认渐变背景',
                            style: AppTheme.caption.copyWith(
                              fontSize: 12.5,
                              color: AppTheme.textSecondary.withValues(
                                alpha: 0.78,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 24,
                      color: AppTheme.textTertiary,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(10, 10, 10, 0),
          child: Text(
            '用于首页背景。图片只在本机读取，透明度与模糊可在课表样式面板中调整。',
            style: TextStyle(
              fontSize: 12.5,
              height: 1.55,
              color: Color(0xFF748099),
            ),
          ),
        ),
      ],
    );
  }
}

class _WallpaperOption extends StatelessWidget {
  const _WallpaperOption({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent;
    final dark = AppTheme.isDark;
    return MediaQuery.withNoTextScaling(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          children: [
            AspectRatio(
              aspectRatio: 0.69,
              child: Container(
                decoration: BoxDecoration(
                  color: icon == null
                      ? (dark
                            ? const Color(0xFF1C2335)
                            : const Color(0xFFF0F4FF))
                      : AppTheme.surfaceHigh,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: selected
                        ? accent
                        : AppTheme.outline.withValues(alpha: 0.55),
                    width: selected ? 2.4 : 1,
                  ),
                ),
                alignment: Alignment.center,
                child: icon != null
                    ? Icon(icon, size: 32, color: AppTheme.textTertiary)
                    : Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              height: 8,
                              width: 42,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(
                                  alpha: dark ? 0.20 : 0.85,
                                ),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            const SizedBox(height: 12),
                            for (final w in const [0.8, 0.62, 0.72])
                              Padding(
                                padding: const EdgeInsets.only(bottom: 5),
                                child: FractionallySizedBox(
                                  widthFactor: w,
                                  child: Container(
                                    height: 5,
                                    decoration: BoxDecoration(
                                      color: accent.withValues(alpha: 0.28),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                ),
                              ),
                            const SizedBox(height: 18),
                            Container(
                              height: 10,
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 9),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? accent : AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CurrentThemeRow extends StatelessWidget {
  const _CurrentThemeRow({required this.state});
  final AppState state;
  @override
  Widget build(BuildContext context) {
    final custom = state.currentCustomTheme != null;
    final title = custom
        ? state.currentCustomTheme!.name
        : state.md3Theme.label;
    final s = Md3Scheme.fromSeed(state.md3Theme.seed, dark: AppTheme.isDark);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: s.primaryContainer,
              borderRadius: BorderRadius.circular(13),
            ),
            alignment: Alignment.center,
            child: Icon(Icons.palette_outlined, size: 23, color: s.primary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  custom ? title : '$title（默认）',
                  style: AppTheme.body.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  custom ? '自定义主题包 · 已生效' : '晨雾玻璃 · 半透明卡片与柔和背景光晕',
                  style: AppTheme.caption.copyWith(
                    fontSize: 12.5,
                    color: AppTheme.textSecondary.withValues(alpha: 0.78),
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.check_rounded, size: 22, color: AppTheme.accent),
        ],
      ),
    );
  }
}

/// 带渐变底条的滑杆，直观显示当前调的是哪一段。
class _HslSlider extends StatelessWidget {
  const _HslSlider({
    required this.label,
    required this.value,
    required this.max,
    required this.display,
    required this.gradient,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double max;
  final String display;
  final List<Color> gradient;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(label, style: AppTheme.caption.copyWith(fontSize: 11.5)),
            const Spacer(),
            Text(
              display,
              style: AppTheme.caption.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppTheme.accent,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Stack(
          alignment: Alignment.center,
          children: [
            // 渐变底条
            Container(
              height: 6,
              margin: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                gradient: LinearGradient(colors: gradient),
              ),
            ),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 6,
                activeTrackColor: Colors.transparent,
                inactiveTrackColor: Colors.transparent,
                thumbColor: Colors.white,
                overlayShape: SliderComponentShape.noOverlay,
                thumbShape: const RoundSliderThumbShape(
                  enabledThumbRadius: 8,
                  elevation: 2,
                ),
              ),
              child: Slider(
                value: value.clamp(0, max),
                max: max,
                onChanged: onChanged,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 已保存的自定义样式行。
class _SavedThemeRow extends StatelessWidget {
  const _SavedThemeRow({
    required this.style,
    required this.selected,
    required this.onTap,
    required this.onDelete,
  });
  final CustomThemeStyle style;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final s = Md3Scheme.fromSeed(
      Color(style.seed),
      dark: AppTheme.isDark,
      neutralChroma: style.neutralChroma,
      primaryChromaScale: style.primaryChromaScale,
      darkBias: style.darkBias,
    );
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 6, 13),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: s.primaryContainer.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 5,
                    width: 22,
                    decoration: BoxDecoration(
                      color: s.surface,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: s.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 3),
                      Container(
                        width: 13,
                        height: 4,
                        decoration: BoxDecoration(
                          color: s.onPrimaryContainer.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    style.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.body.copyWith(
                      fontSize: 16,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '自定义配色 · 主色 #${Color(style.seed).toARGB32().toRadixString(16).substring(2).toUpperCase()}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.caption.copyWith(
                      fontSize: 12.5,
                      color: AppTheme.textSecondary.withValues(alpha: 0.78),
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check_rounded, size: 22, color: AppTheme.accent),
            IconButton(
              tooltip: '删除主题',
              icon: Icon(
                Icons.more_horiz_rounded,
                size: 22,
                color: AppTheme.textSecondary,
              ),
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}
