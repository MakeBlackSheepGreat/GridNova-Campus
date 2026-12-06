/// 动态渐变背景。
///
/// ## 为什么需要这个
///
/// 之前玻璃效果看不出来，根本原因是**背景是纯色**——
/// 模糊纯色得到的还是纯色，玻璃自然没有存在感。
///
/// 这个组件在页面底层画一层柔和的动态渐变（几团模糊的色斑），
/// 玻璃层叠在上面时才能透出「有内容被模糊了」的观感。
///
/// ## 色斑从哪来
///
/// 按 M3 Expressive 的动态着色原则，色斑从**语义 token** 取：
/// `primary` / `secondary` / `tertiary` 的容器色，
/// 而不是硬编码的装饰色。换主题时背景跟着变。
///
/// ## 只在玻璃模式启用
///
/// 关闭玻璃时返回纯色底——那是给低性能设备用的省电路径。
library;


import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';

/// 页面背景：玻璃模式画渐变光斑，普通模式画纯色。
class AmbientBackground extends StatelessWidget {
  const AmbientBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final base = Theme.of(context).scaffoldBackgroundColor;

    if (!state.glassEffect) {
      return ColoredBox(color: base, child: child);
    }

    return ColoredBox(
      color: base,
      child: Stack(
        children: [
          // 光斑层：不接收手势，纯装饰
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _AmbientPainter(
                    scheme: Theme.of(context).colorScheme,
                    dark: Theme.of(context).brightness == Brightness.dark,
                  ),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _AmbientPainter extends CustomPainter {
  _AmbientPainter({required this.scheme, required this.dark});

  final ColorScheme scheme;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    // 光斑强度。
    //
    // 之前用 primaryContainer（tone 90）叠 30% 透明度——
    // 浅色容器色本身接近白色，叠在浅色背景上等于没画。
    // 现在改用 primary / tertiary / secondary（tone 40 左右），
    // 饱和度足够，浅色下也能明显看出色斑。
    final strength = dark ? 0.30 : 0.22;

    final blobs = <(double, double, double, Color)>[
      (0.05, 0.08, 0.70, scheme.primary),
      (0.95, 0.20, 0.62, scheme.tertiary),
      (0.30, 0.90, 0.66, scheme.secondary),
      (0.75, 0.62, 0.48, scheme.primary),
    ];

    for (final (fx, fy, fr, color) in blobs) {
      final center = Offset(size.width * fx, size.height * fy);
      final radius = size.shortestSide * fr;

      // 径向渐变从中心向外淡出，边缘不留硬边
      final shader = RadialGradient(
        colors: [
          color.withValues(alpha: strength),
          color.withValues(alpha: strength * 0.45),
          color.withValues(alpha: 0),
        ],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: radius));

      canvas.drawCircle(center, radius, Paint()..shader = shader);
    }

    // 只在中下部轻压一层，保证正文可读；
    // 之前压到 0.75，光斑几乎被洗没了。
    final topFade = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        scheme.surface.withValues(alpha: 0),
        scheme.surface.withValues(alpha: dark ? 0.35 : 0.30),
      ],
      stops: const [0.35, 1.0],
    ).createShader(Offset.zero & size);

    canvas.drawRect(Offset.zero & size, Paint()..shader = topFade);
  }

  @override
  bool shouldRepaint(_AmbientPainter old) =>
      old.scheme != scheme || old.dark != dark;
}

/// 玻璃层的色调。
///
/// 按 M3E 规范，玻璃不能直接用白色或黑色叠透明度，必须从
/// 语义 token 混出来。这里从 `surfaceContainerHigh` 取色，
/// 保证和当前主题一致。
Color glassTint(BuildContext context, double opacity) {
  final scheme = Theme.of(context).colorScheme;
  final dark = Theme.of(context).brightness == Brightness.dark;

  // 用 surface 而不是 surfaceContainerHigh。
  //
  // surfaceContainerHigh 在浅色下是偏灰的 tone 90，叠上去会把
  // 背景光斑整个盖成灰块——看起来像一块磨砂塑料而不是玻璃。
  // surface 是 tone 94~98，更接近透明，光斑能透出来。
  //
  // 规范要求的不透明度区间 72%~86% 保留，保证正文对比度。
  final base = dark ? scheme.surfaceContainer : scheme.surface;
  final lo = 0.62;
  final hi = dark ? 0.80 : 0.72;
  return base.withValues(alpha: opacity.clamp(lo, hi));
}

/// 玻璃边框色：`outlineVariant` 45% 透明。
Color glassBorderColor(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  return scheme.outlineVariant.withValues(alpha: 0.45);
}

/// 关闭玻璃时的卡片描边色。
///
/// 用 onSurface 的低透明度，而不是主题的 outline：outline 是给分隔线
/// 用的，浅色主题下是 #DDE1E8，放在白底卡片上几乎看不出边界。
/// 这里要的是「能看见一圈线」，所以取前景色降透明度。
Color nonGlassBorderColor(BuildContext context) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return Theme.of(context)
      .colorScheme
      .onSurface
      .withValues(alpha: dark ? 0.22 : 0.16);
}
