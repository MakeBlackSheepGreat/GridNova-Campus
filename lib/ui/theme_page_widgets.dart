part of 'theme_page.dart';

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
    final accent = Theme.of(context).colorScheme.primary;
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
                    // 预览块属装饰小件：圆角走 kDecorRadius(10)；
                    // 内屏按「外 − 3」= 7 保持同心，不再用 G20 同心公式。
                    borderRadius: BorderRadius.circular(kDecorRadius),
                    border: Border.fromBorderSide(
                      BorderSide(
                        color: selected
                            ? accent
                            : AppTheme.outline.withValues(alpha: 0.55),
                        width: selected ? 2.2 : 1,
                        strokeAlign: BorderSide.strokeAlignInside,
                      ),
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(kDecorRadius - 3),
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
                  color: selected
                      ? accent
                      : Theme.of(context).colorScheme.onSurfaceVariant,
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
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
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
    final accent = Theme.of(context).colorScheme.primary;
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
              color: selected
                  ? accent
                  : Theme.of(context).colorScheme.onSurfaceVariant,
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
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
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
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurfaceVariant.withValues(alpha: 0.78),
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: Theme.of(
                context,
              ).colorScheme.primary.withValues(alpha: 0.55),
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
          const ThemePageDivider(),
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
          const ThemePageDivider(),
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
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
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
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            desc,
            style: AppTheme.caption.copyWith(
              fontSize: 12,
              color: Theme.of(
                context,
              ).colorScheme.onSurfaceVariant.withValues(alpha: 0.76),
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
        ThemePageCard(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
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
            const ThemePageDivider(),
            InkWell(
              onTap: () => _pick(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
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
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant
                                  .withValues(alpha: 0.78),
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
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Text(
            '用于首页背景。图片只在本机读取，透明度与模糊可在课表样式面板中调整。',
            style: TextStyle(
              fontSize: 12.5,
              height: 1.55,
              color: Theme.of(
                context,
              ).colorScheme.onSurfaceVariant.withValues(alpha: 0.78),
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
    final scheme = Theme.of(context).colorScheme;
    final accent = scheme.primary;
    final dark = Theme.of(context).brightness == Brightness.dark;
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
                            ? scheme.surfaceContainerHigh
                            : scheme.primaryContainer.withValues(alpha: 0.35))
                      : scheme.surfaceContainerHigh,
                  // 壁纸预览块属装饰小件：10 圆角，描边仍压内侧。
                  borderRadius: BorderRadius.circular(kDecorRadius),
                  border: Border.fromBorderSide(
                    BorderSide(
                      color: selected
                          ? accent
                          : AppTheme.outline.withValues(alpha: 0.55),
                      width: selected ? 2.4 : 1,
                      strokeAlign: BorderSide.strokeAlignInside,
                    ),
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
                color: selected
                    ? accent
                    : Theme.of(context).colorScheme.onSurfaceVariant,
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
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: s.primaryContainer,
              // 42 图标座属装饰小件：独立一档 10，不再吃同心公式。
              borderRadius: BorderRadius.circular(kDecorRadius),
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
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurfaceVariant.withValues(alpha: 0.78),
                  ),
                ),
              ],
            ),
          ),
          Icon(
            Icons.check_rounded,
            size: 22,
            color: Theme.of(context).colorScheme.primary,
          ),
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
                color: Theme.of(context).colorScheme.primary,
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
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 42,
              height: 42,
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: s.primaryContainer.withValues(alpha: 0.75),
                // 42 图标座属装饰小件：10 圆角。
                borderRadius: BorderRadius.circular(kDecorRadius),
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
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurfaceVariant.withValues(alpha: 0.78),
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              Icon(
                Icons.check_rounded,
                size: 22,
                color: Theme.of(context).colorScheme.primary,
              ),
            IconButton(
              tooltip: '删除主题',
              // 图标之前是「更多」（more_horiz），点一下却直接删除，语义和
              // 行为对不上；删除又是不可撤销的（派生样式一并清掉）。现在
              // 换成删除图标并先弹确认。
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 22,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              onPressed: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: const Text('删除这套样式？'),
                    content: Text(
                      '「${style.name}」会从本机移除，已应用的效果立即回到默认配色。',
                      style: AppTheme.caption.copyWith(height: 1.6),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(dialogContext).pop(false),
                        child: const Text('取消'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(dialogContext).pop(true),
                        child: Text(
                          '删除',
                          style: TextStyle(color: AppTheme.danger),
                        ),
                      ),
                    ],
                  ),
                );
                if (confirmed == true) onDelete();
              },
            ),
          ],
        ),
      ),
    );
  }
}
