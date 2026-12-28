part of 'glass_page.dart';

/// 玻璃效果预览：外层是 G20 卡片，内层预览块属于装饰小件，走 kDecorRadius。
///
/// 背景用**柔和光斑 + 网格**，不是硬边圆点：
///
///   * 硬边圆点看不出模糊强度——边缘本来就是硬的，调 0 和调 40 几乎一样；
///   * 网格线在模糊后会从清晰变发虚，这才是判断模糊强弱的标尺。
class _GlassPreview extends StatelessWidget {
  const _GlassPreview();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return ThemePageCard(
      padding: const EdgeInsets.all(8),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(kDecorRadius),
          child: SizedBox(
            height: 104,
            child: Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainer,
                  ),
                  child: CustomPaint(painter: _PreviewBgPainter()),
                ),
                // 内屏相对外框内缩 3，圆角取 kDecorRadius - 3 让内外弧线平行，
                // 否则 3px 环宽下两条弧不平行，放大看就是一圈毛边。
                Positioned(
                  left: 3,
                  right: 3,
                  top: 3,
                  bottom: 3,
                  child: GlassContainer(
                    enabled: true,
                    blur: state.glassBlur,
                    opacity: state.glassOpacity,
                    borderRadius: BorderRadius.circular(kDecorRadius - 3),
                    child: Center(
                      child: Text(
                        '玻璃预览',
                        style: AppTheme.caption.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _PreviewBgPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // 网格：22px 一格。作为「模糊到什么程度」的参照物。
    final grid = Paint()
      ..color = AppTheme.textPrimary.withValues(alpha: 0.09)
      ..strokeWidth = 1;
    const step = 22.0;
    for (var x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (var y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    // 光斑：半径 34~46，径向渐变从实色淡出到透明。
    //
    // 位置刻意错开四个象限的边角，避免上一版那种「右上橙 + 右下粉
    // 挤在一起」的糊团。半径放大后单个光斑就占掉大半预览区，
    // 玻璃盖上去才有东西可透。
    final blobs = <(double, double, double, Color)>[
      (0.08, 0.30, 44.0, AppTheme.accent),
      (0.36, 0.88, 38.0, AppTheme.success),
      (0.64, 0.14, 40.0, AppTheme.warning),
      (0.94, 0.80, 46.0, AppTheme.danger),
    ];
    for (final (dx, dy, r, c) in blobs) {
      final center = Offset(size.width * dx, size.height * dy);
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [c.withValues(alpha: 0.52), c.withValues(alpha: 0.0)],
          ).createShader(Rect.fromCircle(center: center, radius: r)),
      );
    }
  }

  @override
  bool shouldRepaint(_PreviewBgPainter old) => false;
}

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
