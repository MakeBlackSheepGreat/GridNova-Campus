part of 'theme_page.dart';

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Text(
        text,
        style: AppTheme.caption.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
          color: AppTheme.textTertiary,
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Column(children: children),
    );
  }
}

class _ModeTile extends StatelessWidget {
  const _ModeTile({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
        child: Row(
          children: [
            Icon(icon, size: 19, color: AppTheme.textSecondary),
            const SizedBox(width: 13),
            Expanded(
              child: Text(label, style: AppTheme.body.copyWith(fontSize: 14)),
            ),
            if (selected)
              Icon(Icons.check_rounded, size: 19, color: AppTheme.accent),
          ],
        ),
      ),
    );
  }
}

/// 一个主题色卡：显示该种子色推导出的三色预览。
class _ThemeSwatch extends StatelessWidget {
  const _ThemeSwatch({
    required this.theme,
    required this.selected,
    required this.onTap,
  });

  final Md3Theme theme;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark;
    final s = Md3Scheme.fromSeed(theme.seed, dark: dark);

    // 色卡在 GridView 里是固定尺寸（childAspectRatio 1.55），
    // 高度写死。字号跟着「全局字号」放大后，三色条 + 文字行 + 选中
    // 图标的合计高度超过卡片，底部报 BOTTOM OVERFLOWED——真机上
    // 130% 字号时「默认蓝」那张卡就露出红色的溢出警告。
    //
    // 网格类布局一律关闭缩放，和课表、成绩卡同一套处理。
    return MediaQuery.withNoTextScaling(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: s.surfaceContainer,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: selected ? s.primary : AppTheme.outline,
              width: selected ? 2 : 1,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // 三色条：primary / container / surface
              Row(
                children: [
                  _dot(s.primary),
                  const SizedBox(width: 3),
                  _dot(s.primaryContainer),
                  const SizedBox(width: 3),
                  _dot(s.surfaceVariant),
                ],
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      theme.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        height: 1.2,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: s.onSurface,
                      ),
                    ),
                  ),
                  if (selected)
                    Icon(
                      Icons.check_circle_rounded,
                      size: 11,
                      color: s.primary,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dot(Color c) => Container(
    width: 13,
    height: 13,
    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
  );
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
        padding: const EdgeInsets.fromLTRB(15, 11, 8, 11),
        child: Row(
          children: [
            // 三色预览
            Row(
              children: [
                _dot(s.primary),
                const SizedBox(width: 3),
                _dot(s.primaryContainer),
                const SizedBox(width: 3),
                _dot(s.surfaceVariant),
              ],
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Text(
                style.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.body.copyWith(
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            if (selected)
              Icon(Icons.check_rounded, size: 17, color: AppTheme.accent),
            IconButton(
              icon: Icon(
                Icons.close_rounded,
                size: 16,
                color: AppTheme.textTertiary,
              ),
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }

  Widget _dot(Color c) => Container(
    width: 11,
    height: 11,
    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
  );
}
