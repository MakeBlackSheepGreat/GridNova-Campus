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
import 'ambient_background.dart';
import 'theme_page_kit.dart';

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
  static bool get blurSupported {
    if (kIsWeb) return false;
    return Platform.isAndroid || Platform.isIOS || Platform.isMacOS;
  }

  /// 背景饱和度增强。
  ///
  /// 真实玻璃会把透过它的光「聚色」——背后的彩色光斑过一遍玻璃，
  /// 颜色反而更饱和。这是液态玻璃和普通毛玻璃最容易被忽略的区别：
  /// 只做模糊的话，背景会被糊成灰蒙蒙一片，看起来像磨砂塑料。
  ///
  /// 参考实现（liquid_glass_widgets）把 saturation 定在 1.2；我们用
  /// 1.28，因为项目自带的光斑本身比较淡，1.2 调出来肉眼看不出来。
  ///
  /// 标准饱和度矩阵：out = gray + (in - gray) * s，亮度权重用
  /// Rec.709（0.2126 / 0.7152 / 0.0722）。
  static ColorFilter get _saturate {
    const s = 1.28;
    const lr = 0.2126, lg = 0.7152, lb = 0.0722;
    final ir = (1 - s) * lr, ig = (1 - s) * lg, ib = (1 - s) * lb;
    return ColorFilter.matrix(<double>[
      ir + s, ig, ib, 0, 0, //
      ir, ig + s, ib, 0, 0, //
      ir, ig, ib + s, 0, 0, //
      0, 0, 0, 1, 0, //
    ]);
  }

  /// 把 1px 描边压到路径内侧。
  ///
  /// 居中描边有一半落在路径外侧：在 1x / 1.5x 屏幕上就是一道半像素线，
  /// 圆弧段尤其明显——用户反馈的「圆角锯齿」有一半来自这里。
  static Border insideAlignedBorder(Border border) {
    if (!border.isUniform) return border;
    return Border.fromBorderSide(
      border.top.copyWith(strokeAlign: BorderSide.strokeAlignInside),
    );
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
      //
      // 裁剪只有这一层（ClipRRect），下面的 BoxDecoration 用**同一个**
      // 圆角并且不再裁一次；描边压到内侧，圆周上不会出现半像素缝。
      return ClipRRect(
        borderRadius: radius,
        child: DecoratedBox(
          decoration: BoxDecoration(
            // 用 surfaceContainerLowest 而不是 High：浅色主题下它是纯白，
            // 和页面背景（浅灰）拉开明显明度差，胶囊才「浮」得出来。
            // 之前用 High，两者只差 39 个色阶，实测几乎看不出边界。
            color: Theme.of(context).colorScheme.surfaceContainerLowest,
            borderRadius: radius,
            border: insideAlignedBorder(
              border ?? Border.all(color: nonGlassBorderColor(context)),
            ),
          ),
          child: child,
        ),
      );
    }

    final tint = glassTint(context, opacity);
    final edge = insideAlignedBorder(
      border ?? Border.all(color: glassBorderColor(context)),
    );

    // 桌面端：只做半透明 + 高光，不做模糊
    if (!blurSupported) {
      return ClipRRect(
        borderRadius: radius,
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
      );
    }

    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        // 两层过滤串联：先提饱和，再模糊。
        //
        // 规范写的是 blur(20px) saturate(1.4)，但 Flutter 的
        // ImageFilter 没有 saturate，之前用 tint 色层「补偿」——
        // 补偿不出来，tint 只是叠一层半透明色，背景该灰还是灰。
        //
        // 现在用 ColorFilter.matrix 真正做饱和度，外面套一层
        // BackdropFilter 串起来。顺序：先提饱和再模糊，颜色差异
        // 被保留；反过来先糊成一片再提饱和，提的是一片灰，没用。
        // 两层串联：饱和度 → 模糊。
        //
        // 色散（chromatic aberration）在纯 Dart/Flutter 里做不了——
        // ImageFilter 没有分通道采样，要做只能上 fragment shader。
        // 试过用 ImageFilter.matrix 套恒等矩阵假做一层，结果是纯浪费
        // 一次 GPU 绘制、画面一点没变，所以拿掉了。
        //
        // 真要色散得写 GLSL（参考实现是用 shader 的）。但色散在
        // 480dpi 以上的屏幕上位移量要小于 0.5px 才好看，收益远低于
        // 一次额外 shader 渲染的开销，这里跳过。
        filter: ImageFilter.compose(
          outer: _saturate,
          inner: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tint,
            borderRadius: radius,
            border: edge,
          ),
          // 镜面高光叠在色调之上、内容之下：它属于玻璃本身，
          // 不该盖住文字。
          child: DecoratedBox(
            decoration: highlight
                ? getGlassSheen(context)
                : const BoxDecoration(),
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
      ),
    );
  }
}

/// 玻璃边缘：方向光 + 折射亮边 + 内阴影。
///
/// 三层叠出「厚度」：
///
///   1. **方向光边缘**——左上最亮、右下最暗。参考实现里 lightAngle 45°
///      就是这个意思：光从左上方来，玻璃片的迎光边反光最强。
///      之前的实现只做了「上亮下暗」，垂直渐变在圆角处会突然断开，
///      看起来像贴了张纸而不是一块玻璃。
///
///   2. **折射亮边**——细一圈的白色高光紧贴内侧。真实玻璃的边缘会把
///      光折进来，在边框内侧形成一道亮线，这是液态玻璃最标志性的一笔。
///
///   3. **内阴影**——只在右下，模拟玻璃厚度投下的自身阴影。
class _GlassEdgePainter extends CustomPainter {
  const _GlassEdgePainter({required this.radius, required this.dark});

  final BorderRadius radius;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    /// 与外层同心的内圆角：内半径 = 外半径 − 内缩。
    ///
    /// 之前三层都用同一个半径去画缩进后的矩形，圆弧圆心随之后移，
    /// 转角处两条弧线不平行——放大看就是「里外圆角对不上」的锯齿。
    Radius inner(double deflate) {
      final value = radius.topLeft.x - deflate;
      return Radius.circular(value < 0 ? 0 : value);
    }

    // ── 1. 方向光边缘（对角渐变）──────────────────────────
    // 描边压在内侧：1.2px 的线中心落在 0.6 处，不会有一半溢出路径。
    final hiStrength = dark ? 0.30 : 0.52;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(0.6), inner(0.6)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = LinearGradient(
          // 左上 → 右下，45°
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: hiStrength),
            Colors.white.withValues(alpha: hiStrength * 0.55),
            Colors.white.withValues(alpha: hiStrength * 0.10),
            Colors.white.withValues(alpha: hiStrength * 0.30),
          ],
          stops: const [0.0, 0.35, 0.75, 1.0],
        ).createShader(rect),
    );

    // ── 2. 折射亮边（内侧一圈细高光）─────────────────────
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(1.6), inner(1.6)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: dark ? 0.16 : 0.28),
            Colors.white.withValues(alpha: 0.02),
          ],
        ).createShader(rect),
    );

    // ── 3. 内阴影（右下，制造厚度）───────────────────────
    final loStrength = dark ? 0.26 : 0.11;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(2.2), inner(2.2)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.transparent,
            Colors.black.withValues(alpha: loStrength),
          ],
          stops: const [0.55, 1.0],
        ).createShader(rect),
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
    // 上下左右等距：之前的 10/28 是「上留给拖拽条、下留给手势条」的
    // 手动补偿，结果标题上近下远。手势条已由 viewPadding 统一避让。
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
    this.maxHeight,
  });

  final Widget child;
  final EdgeInsets padding;

  /// 弹窗高度上限（不含键盘避让）。
  ///
  /// ## 为什么需要它
  ///
  /// GlassContainer 是「内容多高就多高」，没有任何高度约束。键盘弹起
  /// 时如果内容比可用空间高，整个弹窗会往上溢出：标题被顶到状态栏
  /// 底下、和状态栏文字叠在一起，底部按钮又被键盘盖住——两头都看
  /// 不见。
  ///
  /// 传了上限之后内部会包一层 ConstrainedBox，超出部分由调用方的
  /// 滚动容器消化。
  final double? maxHeight;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final mq = MediaQuery.of(context);

    // 底部避让系统手势条 / 导航栏。
    //
    // showModalBottomSheet 会把弹窗贴到屏幕最底，而手势条就压在那儿——
    // 调课表单的「保存」按钮紧贴手势条，看起来像被底栏盖住了。
    final bottomInset = mq.viewPadding.bottom;

    // ## 内容底衬
    //
    // 玻璃的色调层 alpha 只有 0.16~0.52（见 glassAlphaFor），对底栏那种
    // 「图标 + 短标签」够用，但弹窗里是大段正文和表单标签，背后的课表
    // 又是彩色块——透上来的颜色直接把浅灰文字吃掉，「影响范围」「节次」
    // 「地点」这些标签几乎看不见。
    //
    // 所以在玻璃之上、内容之下补一层实色底衬：既保住玻璃的边缘质感和
    // 模糊，又把文字所在的区域压稳。0.72 是试出来的——再低标签仍然发虚，
    // 再高整块弹窗就退化成实色板，玻璃白开了。
    Widget content = GlassContainer(
      enabled: state.glassEffect,
      blur: state.glassBlur.clamp(16.0, 32.0),
      opacity: state.glassOpacity,
      // 与卡片、bottomSheetTheme 统一到 24：之前这里是 28，弹窗比卡片
      // 更圆，同类圆角在系统里出现两种值。
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(kCardRadius),
      ),
      child: ColoredBox(
        color: state.glassEffect
            ? Theme.of(context).colorScheme.surface.withValues(alpha: 0.72)
            : Colors.transparent,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            padding.left,
            padding.top,
            padding.right,
            padding.bottom + bottomInset,
          ),
          child: child,
        ),
      ),
    );

    if (maxHeight != null) {
      content = ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight!),
        child: content,
      );
    }

    // 键盘避让统一在这里做：调用方只要给出上限，不用自己算 insets。
    //
    // 之前两个表单各自把键盘高度加进 GlassSheet 的 padding，等于把
    // 「可用高度」和「内容高度」混在一起算，反而更容易溢出。
    // 始终保留同一层 Padding。键盘出现时插入新父节点会卸载输入框并丢失焦点。
    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: content,
    );
  }
}

/// 玻璃卡片：列表里的每一张卡片。
///
/// 开启液态玻璃时用毛玻璃材质，关闭时退化成普通卡片。
/// 两者视觉差异明显，开关的效果一眼能看出来。
///
/// 圆角默认 [kCardRadius]（G20），与主题页 [ThemePageCard] 同值。
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.radius = kCardRadius,
    this.border,
    this.color,
  });

  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final Border? border;

  /// 关闭玻璃时用的底色（默认 surfaceContainerHigh / 白色）。
  /// 开启玻璃时作为叠在玻璃之上的额外色层，null 表示不加。
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final scheme = Theme.of(context).colorScheme;
    // 明暗判定统一走 Theme：AppTheme.isDark 是静态字段，系统深色切换或
    // 主题动画的那一帧仍是旧值，卡片会短暂取错分支（底色忽然变白/变灰）。
    final dark = Theme.of(context).brightness == Brightness.dark;
    final radiusValue = BorderRadius.circular(radius);
    final base =
        color ??
        (dark
            ? scheme.surfaceContainerHigh.withValues(alpha: 0.92)
            : Colors.white.withValues(alpha: 0.86));

    if (!state.glassEffect) {
      // 关掉玻璃之后，卡片只剩「surfaceContainer 底色 + 一圈细边」。
      // 而 surfaceContainer 和页面底色只差 4% 明度，白底上几乎融成
      // 一片——整屏看起来是平的，没有层次。
      //
      // 加一层极淡的投影把卡片「抬」起来（投影色取 scheme.primary，
      // 换种子色时不再是突兀的蓝）。
      //
      // 底色、描边、裁剪全部交给**同一个** Material：描边由 shape 的
      // RoundedRectangleBorder 画且压到内侧，水波由 clipBehavior 裁到
      // 同一圆角。之前是 ClipRRect + 同层 BoxDecoration 两层裁剪，转角
      // 会叠出两道抗锯齿边缘——这就是用户看到的「圆角锯齿」。
      final edge =
          (border ??
                  Border.all(
                    color: dark
                        ? scheme.outline.withValues(alpha: 0.55)
                        : Colors.white.withValues(alpha: 0.72),
                  ))
              .top;
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radiusValue,
          boxShadow: dark
              ? null
              : [
                  BoxShadow(
                    color: scheme.primary.withValues(alpha: 0.08),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
        ),
        child: Material(
          color: base,
          shape: RoundedRectangleBorder(
            borderRadius: radiusValue,
            side: edge.copyWith(strokeAlign: BorderSide.strokeAlignInside),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(padding: padding, child: child),
        ),
      );
    }

    // 卡片比底栏小，模糊强度按 0.6 缩放——
    // 小面积上过度模糊会让内容看不清。
    //
    // 裁剪由 [GlassContainer] 自己做（两条分支各一层 ClipRRect），这里
    // 不再补 ClipRRect：嵌套同圆角裁剪会在转角留下细白缝。
    return GlassContainer(
      enabled: true,
      blur: (state.glassBlur * 0.6).clamp(8.0, 20.0),
      opacity: state.glassOpacity,
      borderRadius: radiusValue,
      border:
          border ?? Border.all(color: scheme.outline.withValues(alpha: 0.5)),
      child: ColoredBox(
        color: color ?? Colors.transparent,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}
