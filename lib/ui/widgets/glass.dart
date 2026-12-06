/// 液态玻璃效果（按 Material 3 Expressive 规范）。
///
/// ## 规范要点
///
/// 1. **只用于浮动层**：底栏、弹窗、悬浮工具栏。
///    正文卡片用实色 tonal surface——这是规范明确要求的，
///    玻璃铺满列表会「压平」层级，反而看不出效果。
///
/// 2. **动态着色**：从语义 token（`surfaceContainerHigh`）混出，
///    不能用 rgba(255,255,255,0.5) 这类硬编码。
///
/// 3. **参数区间**：模糊 16~24，色调不透明度 72%~86%。
///
/// 4. **对比度保证**：前景文字在玻璃上仍要 ≥4.5:1。
///
/// 5. **背景必须有内容**：模糊纯色等于没效果，所以配合
///    [AmbientBackground] 的渐变光斑一起用。
library;

import 'dart:io' show Platform;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme.dart';
import 'ambient_background.dart';

/// 玻璃容器。
class GlassContainer extends StatelessWidget {
  const GlassContainer({
    super.key,
    required this.child,
    required this.enabled,
    this.blur = 20,
    this.opacity = 0.78,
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

  /// 是否画边缘高光。
  final bool highlight;

  /// 桌面平台是否可用 BackdropFilter。
  static bool get _blurSupported {
    if (kIsWeb) return false;
    return Platform.isAndroid || Platform.isIOS || Platform.isMacOS;
  }

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? BorderRadius.zero;

    if (!enabled) {
      // 关闭玻璃时的实色卡片。
      //
      // ## 为什么必须有默认边框
      //
      // 之前这里直接透传 `border`——而多数调用方不传，于是卡片完全
      // 没有边框。背景用的 surfaceContainer 和页面背景（surface）
      // 只差一档明度，浅色主题下几乎同色，整块卡片糊在背景里，
      // 用户反馈「不开玻璃很多组件看不清边界」就是这个原因。
      //
      // 现在：没传 border 就用 onSurface 的低透明度描边，比主题里的
      // outline（浅色是 #DDE1E8，白底上基本看不见）明显得多。
      return DecoratedBox(
        decoration: BoxDecoration(
          // 用 surfaceContainerLowest 而不是 High：浅色主题下它是纯白，
          // 和页面背景（浅灰）拉开明显明度差，胶囊才「浮」得出来。
          // 之前用 High，两者只差 39 个色阶，实测几乎看不出边界。
          color: Theme.of(context).colorScheme.surfaceContainerLowest,
          borderRadius: radius,
          border: border ?? Border.all(color: nonGlassBorderColor(context)),
        ),
        child: child,
      );
    }

    final tint = glassTint(context, opacity);
    final edge = border ?? Border.all(color: glassBorderColor(context));

    // 桌面端：只做半透明 + 高光，不做模糊
    if (!_blurSupported) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: tint,
          borderRadius: radius,
          border: edge,
        ),
        child: highlight
            ? CustomPaint(
                foregroundPainter: _GlassEdgePainter(
                  radius: radius,
                  dark: Theme.of(context).brightness == Brightness.dark,
                ),
                child: child,
              )
            : child,
      );
    }

    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        // 规范：blur(20px) saturate(1.4)
        // Flutter 的 ImageFilter 没有 saturate，用 blur 单参数；
        // 饱和度增强由下面的 tint 色层补偿。
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tint,
            borderRadius: radius,
            border: edge,
          ),
          child: highlight
              ? CustomPaint(
                  foregroundPainter: _GlassEdgePainter(
                    radius: radius,
                    dark: Theme.of(context).brightness == Brightness.dark,
                  ),
                  child: child,
                )
              : child,
        ),
      ),
    );
  }
}

/// 玻璃边缘：外侧高光 + 内侧阴影。
///
/// 这两笔是「玻璃有厚度」的关键——只有模糊看起来像磨砂塑料。
class _GlassEdgePainter extends CustomPainter {
  const _GlassEdgePainter({required this.radius, required this.dark});

  final BorderRadius radius;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius.topLeft.x),
    );

    // 外圈高光：上边最亮，往下渐弱（光从上方打下来）
    final hiStrength = dark ? 0.34 : 0.55;
    canvas.drawRRect(
      rrect.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: hiStrength),
            Colors.white.withValues(alpha: hiStrength * 0.15),
          ],
        ).createShader(Offset.zero & size),
    );

    // 内阴影：下边更深，制造厚度
    final loStrength = dark ? 0.30 : 0.14;
    canvas.drawRRect(
      rrect.deflate(1.8),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Colors.black.withValues(alpha: loStrength),
          ],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_GlassEdgePainter old) =>
      old.radius != radius || old.dark != dark;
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
      blur: state.glassBlur.clamp(16.0, 32.0),
      opacity: state.glassOpacity,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// 玻璃卡片：列表里的每一张卡片。
///
/// 开启液态玻璃时用毛玻璃材质，关闭时退化成普通卡片。
/// 两者视觉差异明显，开关的效果一眼能看出来。
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.radius = 14,
    this.border,
    this.color,
  });

  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final Border? border;

  /// 关闭玻璃时用的底色（默认 surfaceContainer）。
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final base = color ?? Theme.of(context).colorScheme.surfaceContainer;

    if (!state.glassEffect) {
      return Container(
        padding: padding,
        decoration: BoxDecoration(
          color: base,
          borderRadius: BorderRadius.circular(radius),
          border: border ?? Border.all(color: AppTheme.outline),
        ),
        child: child,
      );
    }

    // 卡片比底栏小，模糊强度按 0.6 缩放——
    // 小面积上过度模糊会让内容看不清。
    return GlassContainer(
      enabled: true,
      blur: (state.glassBlur * 0.6).clamp(8.0, 20.0),
      opacity: state.glassOpacity,
      borderRadius: BorderRadius.circular(radius),
      border: border ??
          Border.all(color: AppTheme.outline.withValues(alpha: 0.5)),
      child: Padding(padding: padding, child: child),
    );
  }
}
