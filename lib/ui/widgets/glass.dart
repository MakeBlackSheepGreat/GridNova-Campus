/// 液态玻璃效果。
///
/// ## 视觉构成（参考 Kyant0/AndroidLiquidGlass）
///
/// 真正的「液态玻璃」不是单纯的模糊，而是四层叠加：
///
///   1. **背景模糊** — BackdropFilter 把下层内容模糊
///   2. **边缘高光** — 边框内侧一圈亮线，模拟玻璃边缘的折射
///   3. **内阴影** — 边缘内侧的暗部，让玻璃有厚度感
///   4. **色调叠加** — 半透明的表面色
///
/// 参考库用 RuntimeShader 做真实的光线折射（屏幕空间扭曲），
/// Flutter 侧没有等价的稳定 API，所以这里用「模糊 + 高光 + 内阴影」
/// 近似——视觉上接近，性能可控。
///
/// ## 平台差异
///
/// Windows / Linux 的 BackdropFilter 走 CPU 路径，底栏常驻时开销会
/// 累积成持续掉帧。桌面端自动降级为「半透明无模糊」。
library;

import 'dart:io' show Platform;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme.dart';

/// 玻璃容器。
class GlassContainer extends StatelessWidget {
  const GlassContainer({
    super.key,
    required this.child,
    required this.enabled,
    this.blur = 18,
    this.opacity = 0.72,
    this.borderRadius,
    this.border,
    this.highlight = true,
  });

  final Widget child;
  final bool enabled;
  final double blur;
  final double opacity;
  final BorderRadius? borderRadius;
  final Border? border;

  /// 是否画边缘高光。关闭后只有模糊 + 色调。
  final bool highlight;

  /// 桌面平台是否可用 BackdropFilter。
  static bool get _blurSupported {
    if (kIsWeb) return false;
    return Platform.isAndroid || Platform.isIOS || Platform.isMacOS;
  }

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? BorderRadius.zero;
    final tint = AppTheme.surface.withValues(alpha: opacity);

    if (!enabled) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: radius,
          border: border,
        ),
        child: child,
      );
    }

    // 桌面端：只做半透明，不做模糊
    if (!_blurSupported) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: tint,
          borderRadius: radius,
          border: border,
        ),
        child: child,
      );
    }

    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tint,
            borderRadius: radius,
          ),
          child: highlight
              ? CustomPaint(
                  foregroundPainter: _GlassEdgePainter(
                    radius: radius,
                    color: AppTheme.textPrimary,
                    border: border,
                  ),
                  child: child,
                )
              : child,
        ),
      ),
    );
  }
}

/// 玻璃边缘的绘制：外侧一圈亮线 + 内侧一道暗影。
///
/// 这两笔是「玻璃有厚度」的关键——只有模糊的话看起来像磨砂塑料。
class _GlassEdgePainter extends CustomPainter {
  const _GlassEdgePainter({
    required this.radius,
    required this.color,
    this.border,
  });

  final BorderRadius radius;
  final Color color;
  final Border? border;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius.topLeft.x),
    );

    // 外圈亮线：上边最亮，往下渐弱——模拟光从上方打下来
    final highlightPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          color.withValues(alpha: 0.28),
          color.withValues(alpha: 0.04),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRRect(rrect.deflate(0.6), highlightPaint);

    // 内阴影：右下方向偏移，制造厚度
    final innerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.transparent,
          color.withValues(alpha: 0.10),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRRect(rrect.deflate(1.6), innerPaint);

    // 用户自定义边框
    if (border != null && border!.top.width > 0) {
      canvas.drawRRect(
        rrect.deflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = border!.top.width
          ..color = border!.top.color,
      );
    }
  }

  @override
  bool shouldRepaint(_GlassEdgePainter old) =>
      old.radius != radius || old.color != color || old.border != border;
}

/// 底部弹窗的玻璃外壳。
class GlassSheet extends StatelessWidget {
  const GlassSheet({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(20, 10, 20, 28),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return GlassContainer(
      enabled: state.glassEffect,
      blur: state.glassBlur,
      opacity: state.glassOpacity,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      child: Padding(padding: padding, child: child),
    );
  }
}
