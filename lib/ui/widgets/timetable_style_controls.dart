part of 'timetable_style_sheet.dart';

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
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(Icons.image_outlined, size: 18, color: AppTheme.textSecondary),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('课表背景图', style: AppTheme.body.copyWith(fontSize: 13.5)),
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
              has
                  ? Icons.delete_outline_rounded
                  : Icons.add_photo_alternate_outlined,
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
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.text_fields_rounded,
                size: 18,
                color: AppTheme.textSecondary,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  '卡片文字颜色',
                  style: AppTheme.body.copyWith(fontSize: 13.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          // 描述与分段条分两行：并排时窄屏上描述只剩约 90dp，
          // 「可以手动指定」会被挤成两行，看着像标题被折断。
          Padding(
            padding: const EdgeInsets.only(left: 29),
            child: Text(
              '个别配色对比度不够时可以手动指定',
              style: AppTheme.caption.copyWith(
                fontSize: 10.5,
                color: AppTheme.textTertiary,
              ),
            ),
          ),
          const SizedBox(height: 10),
          // 三段式切换：整体高度 kChipHeight(40)，与星期/周次 chip 同高。
          Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              height: kChipHeight,
              child: Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainer,
                  // 分段条属小件档：kDecorRadius(10)。
                  borderRadius: BorderRadius.circular(kDecorRadius),
                  border: Border.all(
                    color: AppTheme.outline,
                    strokeAlign: BorderSide.strokeAlignInside,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final m in _modes)
                      GestureDetector(
                        onTap: () => onSelect(m.key),
                        child: Container(
                          // 左右 12 / 上下撑满（交给 Center 做垂直居中，
                          // 不用 padding 硬推，避免文字偏上偏下）。
                          width: 52,
                          height: kChipHeight - 2,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: current == m.key
                                ? AppTheme.accent
                                : Colors.transparent,
                            // 内块与外框弧线平行：10 − 1px 描边内缩 = 9，
                            // 退回去用 10 的话 1px 环宽下内外弧不平行，会显毛边。
                            borderRadius: BorderRadius.circular(
                              kDecorRadius - 1,
                            ),
                          ),
                          child: Text(
                            m.label,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11,
                              height: 1.1,
                              fontWeight: current == m.key
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: current == m.key
                                  ? Theme.of(context).colorScheme.onPrimary
                                  : AppTheme.textSecondary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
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
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(
              Icons.palette_outlined,
              size: 18,
              color: AppTheme.textSecondary,
            ),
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
            Text(current.label, style: AppTheme.caption.copyWith(fontSize: 11)),
          ],
        ),
      ),
    );
  }

  Future<void> _pick(BuildContext context) async {
    final picked = await showModalBottomSheet<CoursePalette>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => GlassSheet(
        maxHeight: sheetMaxHeight(context),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SheetHandle(),
              const SizedBox(height: 16),
              const SheetTitle(text: '选择配色方案'),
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
                          Icon(
                            Icons.check_rounded,
                            size: 19,
                            color: AppTheme.accent,
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null) onSelect(picked);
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
      // 上下等距：之前 6/0 让滑杆贴着下一行文字。
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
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

/// 样式预览：一小块课表格子，实时反映当前设置。
class _StylePreview extends StatelessWidget {
  const _StylePreview();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    // 三行两列的示意网格
    final nameSize = state.courseFontSize;
    final locSize = state.locationFontSize;

    return Container(
      height: 132,
      // 外层 ListView 已经留了 16 的页面边距，这里不再叠一层。
      decoration: BoxDecoration(
        color: AppTheme.bg,
        borderRadius: BorderRadius.circular(kCardRadius),
        border: Border.all(
          color: AppTheme.outline,
          strokeAlign: BorderSide.strokeAlignInside,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          // 时间列
          Container(
            width: 26,
            decoration: BoxDecoration(
              border: Border(
                right: BorderSide(
                  color: AppTheme.outline.withValues(alpha: 0.4),
                ),
              ),
            ),
            child: Column(
              children: [
                for (var i = 1; i <= 4; i++)
                  Expanded(
                    child: Center(
                      child: Text(
                        '$i',
                        style: TextStyle(
                          fontSize: 8,
                          color: AppTheme.textTertiary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          // 课程格子
          Expanded(
            child: Padding(
              padding: EdgeInsets.all(state.columnGap),
              child: Row(
                children: [
                  Expanded(
                    child: _PreviewCard(
                      name: '高等数学',
                      location: '@东2406',
                      seed: 0,
                      nameSize: nameSize,
                      locSize: locSize,
                      showLocation: state.showLocation,
                      opacity: state.cardOpacity,
                      borderWidth: state.cardBorderWidth,
                      center: state.centerCardContent,
                      ownLine: state.locationOnOwnLine,
                    ),
                  ),
                  SizedBox(width: state.columnGap),
                  Expanded(
                    child: Column(
                      children: [
                        Expanded(
                          child: _PreviewCard(
                            name: '大学物理',
                            location: '@东3110',
                            seed: 2,
                            nameSize: nameSize,
                            locSize: locSize,
                            showLocation: state.showLocation,
                            opacity: state.cardOpacity,
                            borderWidth: state.cardBorderWidth,
                            center: state.centerCardContent,
                            ownLine: state.locationOnOwnLine,
                          ),
                        ),
                        SizedBox(height: state.columnGap),
                        Expanded(
                          child: _PreviewCard(
                            name: '考试',
                            location: '@东2604',
                            seed: 3,
                            nameSize: nameSize,
                            locSize: locSize,
                            showLocation: state.showLocation,
                            opacity: state.cardOpacity,
                            borderWidth: state.cardBorderWidth,
                            center: state.centerCardContent,
                            ownLine: state.locationOnOwnLine,
                            isExam: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({
    required this.name,
    required this.location,
    required this.seed,
    required this.nameSize,
    required this.locSize,
    required this.showLocation,
    required this.opacity,
    required this.borderWidth,
    required this.center,
    required this.ownLine,
    this.isExam = false,
  });

  final String name;
  final String location;
  final int seed;
  final double nameSize;
  final double locSize;
  final bool showLocation;
  final double opacity;
  final double borderWidth;
  final bool center;
  final bool ownLine;
  final bool isExam;

  @override
  Widget build(BuildContext context) {
    final colors = CourseColors(colorForSeed(seed));
    final bg = opacity >= 1.0
        ? colors.soft
        : colors.soft.withValues(alpha: opacity);

    final content = Column(
      crossAxisAlignment: center
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // 角标始终左右居中，与真实课表一致
        if (isExam)
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: colors.border,
                borderRadius: BorderRadius.circular(kDecorRadius),
              ),
              child: const Text(
                '考试',
                style: TextStyle(
                  fontSize: 6,
                  // 与课表里一致：行高留够，否则中文字形下缘被胶囊裁掉。
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        Text(
          name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: center ? TextAlign.center : TextAlign.start,
          style: TextStyle(
            fontSize: nameSize,
            height: 1.2,
            fontWeight: FontWeight.w600,
            color: colors.text,
          ),
        ),
        if (showLocation) ...[
          const SizedBox(height: 1),
          Text(
            location,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: locSize,
              height: 1.2,
              color: colors.text.withValues(alpha: 0.72),
            ),
          ),
        ],
      ],
    );

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(kCardRadius),
        border: borderWidth > 0
            ? Border.all(
                color: colors.border,
                width: borderWidth,
                strokeAlign: BorderSide.strokeAlignInside,
              )
            : null,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 3),
      clipBehavior: Clip.antiAlias,
      child: center ? Center(child: content) : content,
    );
  }
}
