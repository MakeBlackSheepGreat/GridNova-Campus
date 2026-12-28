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
