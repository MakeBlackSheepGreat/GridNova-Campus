/// 二级页视觉体系：与主题页一致的渐变背景、透明顶栏和圆角卡片。
///
/// 这里是二级页与设置页族**共用的唯一实现**：页面骨架、分组标题、
/// 卡片、分隔线和一组视觉常量。其它页面不要再自己写裸数字或另起一套
/// 卡片/标题，否则同类元素会再次出现 22/24 两种圆角这类分裂。
library;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'glass.dart';

// ── 统一视觉常量 ────────────────────────────────────────────

/// 页面左右边距。
const double kPagePadding = 16;

/// 二级页滚动内容区的统一内边距（底部 40 是滚动余量）。
const EdgeInsets kPageListPadding = EdgeInsets.fromLTRB(16, 10, 16, 40);

/// 图标与其右侧标签之间的水平间距。
///
/// 此前各处手写 4/6/7/8/9/10/11/12/13/14 十种值，同一列相邻两行会差 2px，
/// 看起来就是「图标与文字没对齐」。新增图标行一律引用这两个常量。
const double kIconTextGap = 8;

/// 紧凑元素（带图标的小胶囊、状态行）用这一档。
const double kIconTextGapTight = 6;

/// 全站唯一圆角：卡片、弹窗、面板、输入框、按钮、chip 一律 G20。
///
/// 之前同类元素散落 8/10/11/12/14/16/18/22/24/26/28 十一个值，视觉上
/// 一眼就能看出「随手写的」。新增圆角一律引用本常量。
const double kCardRadius = kRadius;

/// 同心内圆角：嵌在 kCardRadius 容器里、距外沿 [inset] 的内层块用它。
///
/// 内外圆角必须同心（内 = 外 − 内缩），否则转角处两条弧线不平行，
/// 放大看就是「里外圆角对不上」的锯齿感。
double concentricRadius(double inset) {
  final value = kCardRadius - inset;
  // 下限 6：内缩很大时严格同心会算出 0～4，太小反而像「没画圆角」，
  // 6 是「看得出是同族圆角、又不刺眼」的折中。
  return value < 6 ? 6 : value;
}

/// 装饰性小件（图标座、色卡、预览块、缩略图、chip）的独立圆角。
///
/// 这些小件尺寸只有 28～48，用 G20 会被压成胶囊、用同心公式又算出 6～7
/// 显得很硬，所以单独一档 10：既不是胶囊，也不至于像方角。
/// 值定义在 `lib/ui/theme.dart` 的 `kSmallRadius`（主题层不能反向依赖本文件）。
const double kDecorRadius = kSmallRadius;

/// 微型徽标的专用圆角。
///
/// ≤16px 高的徽标（8.5px 文字 + 1px 上下内边距）用 G20 会被引擎压成
/// 胶囊，跟基准的方角小标完全不是一回事；4 是能看出圆角、又不至于
/// 变成药丸的最小档。只用于这类微型徽标，不要拿去当卡片圆角。
const double kBadgeRadius = 4;

/// 选择器 chip 的标准高度。
///
/// 36 高配 G20 会被引擎压成胶囊（半径 ≥ 半高），看起来跟卡片圆角对不上；
/// 40 高时半径正好等于半高，视觉上是「圆角方块」，与卡片同族。
const double kChipHeight = 40;

/// 装饰档内部的同心圆角：装饰件里再嵌一层、距外沿 [inset] 时用它。
double decorConcentricRadius(double inset) {
  final value = kDecorRadius - inset;
  return value < 3 ? 3 : value;
}

/// 卡片内行项的统一内边距。
const EdgeInsets kTilePadding = EdgeInsets.symmetric(
  horizontal: 16,
  vertical: 14,
);

/// 行项前圆形图标座的直径。
const double kIconBadgeSize = 40;

/// 带图标行的分隔线左侧缩进（16 边距 + 40 图标座 + 14 间距）。
const double kDividerIndentWithIcon = 68;

/// 无图标行的分隔线左侧缩进。
const double kDividerIndentPlain = 18;

List<Color> _backdropColorsFromScheme(ColorScheme scheme) {
  final dark = scheme.brightness == Brightness.dark;
  final base = scheme.surface;
  if (dark) {
    return [
      Color.alphaBlend(scheme.primaryContainer.withValues(alpha: 0.30), base),
      Color.alphaBlend(scheme.primary.withValues(alpha: 0.12), base),
      Color.alphaBlend(scheme.primaryContainer.withValues(alpha: 0.20), base),
    ];
  }
  return [
    Color.alphaBlend(scheme.primary.withValues(alpha: 0.08), base),
    Color.alphaBlend(scheme.primaryContainer.withValues(alpha: 0.32), base),
    Color.alphaBlend(scheme.primary.withValues(alpha: 0.05), base),
  ];
}

/// 主题页同款渐变底的三段色。
///
/// 从当前 [ThemeData.colorScheme] 的种子色角色派生，随浅色/深色、
/// 内置主题与自定义种子色同步变化。透明度压得较低，保持页面底色
/// 接近原始 surface，避免着色后降低文字对比度。
List<Color> themePageBackdropColors(BuildContext context) =>
    _backdropColorsFromScheme(Theme.of(context).colorScheme);

/// 兼容直接读取调色板的调用方；值仍跟随当前主题参数动态计算。
List<Color> get kThemePageBackdropLight =>
    _backdropColorsFromScheme(AppTheme.light().colorScheme);

List<Color> get kThemePageBackdropDark =>
    _backdropColorsFromScheme(AppTheme.dark().colorScheme);

/// 主题页同款渐变底，跟随当前配色与明暗主题切换。
class ThemePageBackdrop extends StatelessWidget {
  const ThemePageBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: themePageBackdropColors(context),
        ),
      ),
      child: child,
    );
  }
}

/// 二级页骨架：透明居中顶栏、渐变背景与安全区内容。
class ThemePageScaffold extends StatelessWidget {
  const ThemePageScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions,
  });

  final String title;
  final Widget body;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: themePageBackdropColors(context).first,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(title),
        centerTitle: true,
        titleTextStyle: AppTheme.titleLarge.copyWith(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        actions: actions,
      ),
      body: ThemePageBackdrop(child: SafeArea(child: body)),
    );
  }
}

/// 主题页同款分组标题。
class ThemePageSectionLabel extends StatelessWidget {
  const ThemePageSectionLabel(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      // 左右等距 6；上 24 / 下 12 是分组之间的呼吸，不是行内留白。
      padding: const EdgeInsets.fromLTRB(6, 24, 6, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.1,
                height: 1.3,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.78),
              ),
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ],
      ),
    );
  }
}

/// 主题页同款 G20 圆角卡片，全站唯一的列表卡片实现。
///
/// 这里只提供 [Material]（水波要它）而**不再**附加 `Clip.antiAlias`：
/// 裁剪已经在 [GlassCard] 内部做成唯一一层。两层同圆角裁剪会在转角画出
/// 两道抗锯齿边缘，放大看就是用户说的「锯齿/白边」。空分组直接不渲染，
/// 避免「0 高空卡片」在设置页留下一道描边细线。
class ThemePageCard extends StatelessWidget {
  const ThemePageCard({
    super.key,
    required this.children,
    this.padding = EdgeInsets.zero,
  });

  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return GlassCard(
      radius: kCardRadius,
      padding: padding,
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(kCardRadius),
        child: Column(children: children),
      ),
    );
  }
}

/// 二级页脚注卡：G20 卡片 + 一枚语义图标 + 一段说明文字。
///
/// 玻璃质感、手势触感、动效、通知、更新、课表设置等页原来各抄一份
/// 「卡片包一行图标 + 说明」：卡片内距、图标尺寸、字号 11/11.5/12/12.5、
/// 行高 1.45/1.6/1.65 逐份漂移。这里收成唯一实现，差异项参数化：
/// 默认 12.5 / 1.45 与多数页一致，个别页按原值显式传入，视觉不变。
class ThemePageNoteCard extends StatelessWidget {
  const ThemePageNoteCard({
    super.key,
    required this.text,
    this.title,
    this.icon = Icons.info_outline_rounded,
    this.iconColor,
    this.tone,
    this.fontSize = 12.5,
    this.height = 1.45,
    this.alignTop = false,
  });

  /// 说明正文。
  final String text;

  /// 可选的加粗小标题（如「Android 16 实时活动」），渲染在正文上方。
  final String? title;
  final IconData icon;

  /// 图标色；不给时取 [tone]，再不给取 [AppTheme.textSecondary]。
  final Color? iconColor;

  /// 图标与正文的统一语义色；不给时正文取 [AppTheme.textSecondary] 的 78%。
  final Color? tone;

  /// 正文字号与行高，默认 12.5 / 1.45。
  final double fontSize;
  final double height;

  /// 图标是否与首行文字顶对齐（长说明块用 true，单行说明用默认的居中）。
  final bool alignTop;

  @override
  Widget build(BuildContext context) {
    final iconTone = iconColor ?? tone ?? AppTheme.textSecondary;
    final textTone = tone ?? AppTheme.textSecondary.withValues(alpha: 0.78);
    final body = Text(
      text,
      style: AppTheme.caption.copyWith(
        fontSize: fontSize,
        height: height,
        color: textTone,
      ),
    );
    return ThemePageCard(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          crossAxisAlignment: alignTop
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: iconTone),
            const SizedBox(width: kIconTextGap),
            Expanded(
              child: title == null
                  ? body
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title!,
                          style: AppTheme.body.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 8),
                        body,
                      ],
                    ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 主题页同款分隔线。
///
/// [indent] 分两档：带图标行用 [kDividerIndentWithIcon]（对齐标题文字），
/// 无图标行用 [kDividerIndentPlain]。之前各页内联写 Divider，缩进在
/// 18 / 68 之间随机，还有一处默认 20 高的裸 Divider。
class ThemePageDivider extends StatelessWidget {
  const ThemePageDivider({super.key, this.indent = kDividerIndentPlain});

  final double indent;

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      indent: indent,
      endIndent: 18,
      color: AppTheme.outline.withValues(alpha: 0.55),
    );
  }
}

/// 主题页同款滚动内容区与统一页面边距。
class ThemePageListView extends StatelessWidget {
  const ThemePageListView({
    super.key,
    required this.children,
    this.controller,
    this.padding = kPageListPadding,
    this.physics,
  });

  final List<Widget> children;
  final ScrollController? controller;
  final EdgeInsets padding;
  final ScrollPhysics? physics;

  @override
  Widget build(BuildContext context) {
    return ListView(
      controller: controller,
      padding: padding,
      physics: physics,
      children: children,
    );
  }
}

/// 选择器 chip（分段项、更新源、时长等）：高 [kChipHeight]、圆角 [kDecorRadius]、
/// 文字严格双轴居中，左右 14 / 上下 8 的视觉留白。
///
/// 之前动效/检查更新/通知三页各写了一份 `_selectChip`，参数一致而内距各有微差；
/// 这里收成一份，后续新增选择器直接复用，不要再复制。
class ThemePageSelectChip extends StatelessWidget {
  const ThemePageSelectChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.width,
    this.height = kChipHeight,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    this.textHeight = 1.2,
    this.tabularFigures = false,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// 固定宽度。不给时按 [padding] 与文字宽度自适应（二级页选择器都用这一档）；
  /// 弹窗里的日期 / 节次 / 周次格子给固定宽度，与外部 Wrap 的间距对齐。
  final double? width;

  /// chip 高度，默认 [kChipHeight]。
  final double height;

  /// 内距。定宽格子传 [EdgeInsets.zero]，由 [width] 与 Center 负责居中。
  final EdgeInsets padding;

  /// 文字行高。二级页选择器 1.2；定宽格子为 null，走字体自身行高。
  final double? textHeight;

  /// 数字格子（节次、周次）用等宽数字，避免 1 与 11 的宽度跳动。
  final bool tabularFigures;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: width,
        height: height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: selected ? scheme.primary : scheme.surfaceContainer,
            // chip 与图标座/色卡同属小件：G20 在 40 高上会被压成药丸，这里落 10。
            borderRadius: BorderRadius.circular(kDecorRadius),
            border: Border.fromBorderSide(
              BorderSide(
                color: selected ? scheme.primary : scheme.outline,
                strokeAlign: BorderSide.strokeAlignInside,
              ),
            ),
          ),
          child: Padding(
            padding: padding,
            // widthFactor/heightFactor 1 是关键：Wrap 给子项的约束是「0..最大宽度」，
            // 普通 Center 会把自身撑满整行，4 个 chip 就会变成 4 条通栏按钮。
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: MediaQuery.withNoTextScaling(
                child: Text(
                  label,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: textHeight,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    color: selected
                        ? scheme.onPrimary
                        : scheme.onSurfaceVariant,
                    fontFeatures: tabularFigures
                        ? const [FontFeature.tabularFigures()]
                        : null,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
