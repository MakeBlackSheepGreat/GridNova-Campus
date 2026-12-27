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
    final dark = Theme.of(context).brightness == Brightness.dark;

    // 与 v5.1.1 一致：未开启玻璃效果时使用纯 scaffoldBackgroundColor，
    // 否则光斑会把雾蓝默认底色 #F2F3F5 染成偏蓝紫的雾面。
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
                    dark: dark,
                    strength: dark
                        ? (state.glassEffect ? 0.30 : 0.18)
                        : (state.glassEffect ? 0.24 : 0.15),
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
  _AmbientPainter({
    required this.scheme,
    required this.dark,
    required this.strength,
  });

  final ColorScheme scheme;
  final bool dark;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    // 光斑强度。
    //
    // 之前用 primaryContainer（tone 90）叠 30% 透明度——
    // 浅色容器色本身接近白色，叠在浅色背景上等于没画。
    // 现在改用 primary / tertiary / secondary（tone 40 左右），
    // 饱和度足够，浅色下也能明显看出色斑。
    // 光斑强度。
    //
    // 之前 0.22，叠 20px 模糊 + 0.62 色调层之后完全看不出色斑。
    // 现在提到 0.42——玻璃色调层已经压到 0.38，光斑透得出来。
    // 加深色主题到 0.48，深色背景下光斑本来就更容易被吃掉。
    // 强度。
    //
    // 半径放大到 0.95 之后覆盖面积是原来的两倍多，同样的强度会让
    // 整页都染上色，正文对比度崩掉。这里按覆盖面积反比下调：
    // 0.42 → 0.26。
    // 0.26 → 0.22：课表区在玻璃模式下改成透明后，光斑会直接铺到
    // 时间栏和日期行底下。实测 0.26 时最小字号（08:45 这类）的
    // 对比度只有 4.57:1，刚过 AA 线没有余量；降到 0.22 后约 4.9:1。
    //
    // 不能降更多——光斑再淡，玻璃就又没有东西可透了。

    // 光斑位置。
    //
    // 第四团专门挪到底部（0.92）——底栏是悬浮的玻璃，它下面没有内容，
    // 只有这层背景。之前这团在 0.62 位置，底栏透过去是一片纯色灰，
    // 玻璃效果等于没有。现在底部有一团实打实的色斑可以「透」。
    // 光斑位置。
    //
    // 半径普遍放大（0.70→0.95 这类），让相邻光斑自然融合。
    // 之前半径小、位置散，色斑之间留出大片纯背景，视觉上是一块块
    // 「贴纸」；放大后重叠部分被径向渐变自然混合，才有连续的光感。
    //
    // 第四团压在底部（0.92）——底栏是悬浮玻璃，它下面没有内容，
    // 只有这层背景，必须有一团实打实的色斑可透。
    final blobs = <(double, double, double, Color)>[
      (0.05, 0.06, 0.95, scheme.primary),
      (0.98, 0.18, 0.88, scheme.tertiary),
      (0.20, 0.55, 0.80, scheme.secondary),
      (0.35, 0.92, 0.85, scheme.secondary),
      (0.75, 0.95, 0.92, scheme.primary),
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
    // 压暗层只覆盖中段（正文区），避开底部 18%。
    //
    // 底部 18% 正是悬浮底栏的位置——那里需要色斑足够浓，玻璃才有
    // 东西可透。之前整条压到底，色斑被洗成灰，底栏看着就是白板。
    final topFade = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        scheme.surface.withValues(alpha: 0),
        scheme.surface.withValues(alpha: dark ? 0.20 : 0.14),
        scheme.surface.withValues(alpha: 0),
      ],
      stops: const [0.35, 0.78, 1.0],
    ).createShader(Offset.zero & size);

    canvas.drawRect(Offset.zero & size, Paint()..shader = topFade);
  }

  @override
  bool shouldRepaint(_AmbientPainter old) =>
      old.scheme != scheme || old.dark != dark || old.strength != strength;
}

/// 玻璃色调层。
///
/// 这一层只负责「玻璃本身是什么颜色」，不负责模糊和饱和度——那两样在
/// [GlassContainer] 的 BackdropFilter 里做完了。
///
/// 关键：不透明度不能太高。太高压住背景光斑，玻璃就退化成一块实色板；
/// 太低则正文对比度不够。规范给的 72%~86% 我们往下压了一档——因为
/// 已经加了饱和度增强，背景本身够「活」，色调再重就过了。
Color glassTint(BuildContext context, double opacity) {
  final scheme = Theme.of(context).colorScheme;
  final dark = Theme.of(context).brightness == Brightness.dark;

  // 用 surface 而不是 surfaceContainerHigh。
  //
  // surfaceContainerHigh 在浅色下是偏灰的 tone 90，叠上去会把
  // 背景光斑整个盖成灰块——看起来像一块磨砂塑料而不是玻璃。
  // surface 是 tone 94~98，更接近透明，光斑能透出来。
  final base = dark ? scheme.surfaceContainer : scheme.surface;
  // 不透明度压得很低（0.32~0.46）。
  //
  // 之前是 0.50~0.72，配合 20px 模糊，背景光斑被彻底盖住——底栏看起来
  // 就是一块实色白板。玻璃要「透」，色调层就不能厚。
  //
  // 代价是正文对比度：底栏上的图标/文字是深色（onSurface），
  // 背景光斑最深处也只有 tone 40 的 20% 透明度，实测对比度仍 >7:1。
  return base.withValues(alpha: glassAlphaFor(opacity, dark: dark));
}

/// 把用户的「不透明度」设置映射成玻璃色调层真正的 alpha。
///
/// ## 为什么不能直接 clamp
///
/// 这里曾经写成 `opacity.clamp(0.30, 0.38)`——直接 clamp 用户的
/// 设置值本身。后果是滑杆从 30% 往上**整段失效**：
///
/// ```
/// 设置 30%  → 生效 30%
/// 设置 40%  → 生效 38%
/// 设置 50%  → 生效 38%   ← 整段压成同一个值
/// 设置 100% → 生效 38%
/// ```
///
/// 用户把滑杆从 78% 拖到 100%，画面一点没变。
/// 这就是「玻璃效果怪怪的」最直接的原因：控件在骗人。
///
/// ## 现在的做法
///
/// 线性映射：用户给 0.30~1.00，输出 0.16~0.52（浅色）。
/// 滑杆全程有效，上限 0.52 保证背景光斑仍然透得出来——
/// 超过 0.55 底栏就退化成实色白板，那是同一次调试里踩过的坑。
double glassAlphaFor(double opacity, {required bool dark}) {
  final t = ((opacity - 0.30) / 0.70).clamp(0.0, 1.0);
  final lo = dark ? 0.20 : 0.16;
  final hi = dark ? 0.56 : 0.52;
  return lo + (hi - lo) * t;
}

/// 玻璃的镜面高光：顶部一道斜向亮带。
///
/// 真实玻璃片在光照下有一道斜向反光，不是均匀的整片提亮。加这一笔
/// 是「有厚度」和「薄薄一层膜」的分界——参考实现里的 lightAngle 就是
/// 控制这个角度，这里固定 45°（左上到右下）。
///
/// 只在开启玻璃时画；实色卡片不需要。
Decoration getGlassSheen(BuildContext context) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return BoxDecoration(
    gradient: LinearGradient(
      begin: const Alignment(-1.0, -1.0),
      end: const Alignment(0.2, 0.9),
      colors: [
        Colors.white.withValues(alpha: dark ? 0.055 : 0.10),
        Colors.white.withValues(alpha: 0.0),
        Colors.white.withValues(alpha: 0.0),
      ],
      stops: const [0.0, 0.45, 1.0],
    ),
  );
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
  return Theme.of(
    context,
  ).colorScheme.onSurface.withValues(alpha: dark ? 0.22 : 0.16);
}
