/// 响应式断点。
///
/// 按 Material Design 3 的窗口尺寸分类：
///
///   compact      < 600    手机竖屏
///   medium       600~840  手机横屏 / 小平板
///   expanded     840~1240 平板横屏 / 小窗口桌面
///   large        1240~1600 桌面
///   extraLarge   >= 1600  大屏桌面
///
/// 每一档对应不同的布局策略，而不是简单缩放——
/// 手机上底部导航栏，桌面上应该是侧边栏。
library;

import 'package:flutter/material.dart';

enum Breakpoint {
  compact,
  medium,
  expanded,
  large,
  extraLarge;

  /// 当前窗口属于哪一档。
  static Breakpoint of(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    if (w < 600) return Breakpoint.compact;
    if (w < 840) return Breakpoint.medium;
    if (w < 1240) return Breakpoint.expanded;
    if (w < 1600) return Breakpoint.large;
    return Breakpoint.extraLarge;
  }

  static Breakpoint fromWidth(double w) {
    if (w < 600) return Breakpoint.compact;
    if (w < 840) return Breakpoint.medium;
    if (w < 1240) return Breakpoint.expanded;
    if (w < 1600) return Breakpoint.large;
    return Breakpoint.extraLarge;
  }

  /// 是否应该用侧边导航栏（而不是底部导航栏）。
  ///
  /// 平板横屏和桌面用侧栏：横向空间充裕，侧栏能同时展示
  /// 图标和文字，比底部栏更省垂直空间。
  bool get useSideRail =>
      this == Breakpoint.expanded ||
      this == Breakpoint.large ||
      this == Breakpoint.extraLarge;

  /// 侧栏是否展开显示文字（否则只显示图标）。
  bool get railExtended =>
      this == Breakpoint.large || this == Breakpoint.extraLarge;

  /// 内容区最大宽度。
  ///
  /// 大屏上正文不能无限拉宽——一行 200 个字符没人读得下去。
  /// 超过这个宽度就居中留白。
  double? get contentMaxWidth => switch (this) {
    Breakpoint.compact => null,
    Breakpoint.medium => 720,
    Breakpoint.expanded => 960,
    Breakpoint.large => 1100,
    Breakpoint.extraLarge => 1280,
  };

  /// 页面水平内边距。
  double get pagePadding => switch (this) {
    Breakpoint.compact => 16,
    Breakpoint.medium => 20,
    Breakpoint.expanded => 24,
    Breakpoint.large => 32,
    Breakpoint.extraLarge => 40,
  };

  /// 课表是否显示周末（大屏空间够，默认显示）。
  bool get preferWeekend => this != Breakpoint.compact;

  /// 描述文字（给设置页展示）。
  String get label => switch (this) {
    Breakpoint.compact => '手机',
    Breakpoint.medium => '小平板 / 横屏',
    Breakpoint.expanded => '平板',
    Breakpoint.large => '桌面',
    Breakpoint.extraLarge => '大屏桌面',
  };
}

/// 把内容限制在最大宽度内并居中。
///
/// 大屏上直接铺满会显得空洞、行宽过长。
class ContentClamp extends StatelessWidget {
  const ContentClamp({
    super.key,
    required this.child,
    this.maxWidth,
    this.padding,
  });

  final Widget child;

  /// 不传则按当前断点自动取。
  final double? maxWidth;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final bp = Breakpoint.of(context);
    final w = maxWidth ?? bp.contentMaxWidth;
    final p = padding ?? EdgeInsets.symmetric(horizontal: bp.pagePadding);

    if (w == null) {
      return Padding(padding: p, child: child);
    }
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: w),
        child: Padding(padding: p, child: child),
      ),
    );
  }
}

/// 浮动底栏占的垂直空间。
///
/// 底栏用 Stack + Positioned 浮在内容上，不在 Scaffold 的
/// bottomNavigationBar 槽位里——所以它**不参与布局**，页面必须
/// 自己留出这块高度，否则列表最后一项会被盖住。
///
/// 悬浮胶囊底栏占的垂直空间（**含**手势条安全区）。
///
/// 实测：在 720×1612 @320dpi 设备上，胶囊顶边在 y=1356 物理
/// = 678 逻辑，屏幕高 806，所以它占了 128 逻辑像素。
///
/// 组成：NavigationBar 66 + 底部抬起 12 + 手势条 24 + 投影余量 26。
/// 这里给 128，调用方不要再额外加 safeBottom。
const double kBottomNavHeight = 128;

/// 列表底部应该留的 padding：底栏高度 + 系统手势条 + 视觉余量。
///
/// 直接用在 `ListView(padding: EdgeInsets.only(bottom: ...))` 里。
double bottomNavPadding(BuildContext context) => kBottomNavHeight + 8;

/// 顶栏额外让出的高度（不含状态栏）。
///
/// 和 [kToolbarHeight] 不同：玻璃顶栏比标准工具栏高 20px，
/// 多出来的是渐变淡出区。改这里要同步改 `_GlassTopBar._extraFadeHeight`。
const double kTopBarExtraFade = 20;

/// 内容需要从顶部让开的距离。
///
/// 顶栏开了 `extendBodyBehindAppBar`，body 从屏幕最顶上开始画——
/// 好处是内容滚上去会被顶栏的模糊采到；代价是首项会压到标题上，
/// 所以每个滚动列表要自己往下让这么多。
double topBarInset(BuildContext context) {
  // 只取 MediaQuery 的 padding.top，**不要**再自己加顶栏高度。
  //
  // Scaffold 在 extendBodyBehindAppBar 下会把 body 的
  // MediaQuery.padding.top 设成「顶栏高度 + 状态栏」。之前这里又加了
  // 一遍 kToolbarHeight + kTopBarExtraFade + 状态栏，等于算两次——
  // 首屏内容被推到两倍顶栏之下，看起来就是顶部一大片空白。
  return MediaQuery.maybePaddingOf(context)?.top ?? 0;
}
