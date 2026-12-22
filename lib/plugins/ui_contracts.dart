/// 宿主与内置大插件之间的声明式 UI 贡献协议。
///
/// 插件只贡献有类型的内容构建器；设置页按槽位、分区与顺序渲染，
/// 不直接依赖具体业务插件或其页面。
library;

import 'package:flutter/widgets.dart';

/// 设置卡片内的一条入口/控件贡献。
///
/// [section] 由宿主定义，例如 appearance、about；[order] 决定同区顺序。
class SettingsEntryContribution {
  const SettingsEntryContribution({
    required this.id,
    required this.section,
    required this.order,
    required this.builder,
  });

  final String id;
  final String section;
  final int order;
  final WidgetBuilder builder;
}

/// 主导航与页面贡献。
///
/// [id] 稳定用于深链与跨页导航；[order] 控制显示顺序。宿主保留 settings。
class NavTabContribution {
  const NavTabContribution({
    required this.id,
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.order,
    required this.builder,
    this.showAppBar = true,
    this.useTopSafeArea = false,
    this.headerBuilder,
  });

  final String id;
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final int order;
  final WidgetBuilder builder;
  final bool showAppBar;
  final bool useTopSafeArea;
  final WidgetBuilder? headerBuilder;
}

/// 一个完整设置分组（分组标题 + 卡片等），用于独立的大插件页面入口。
class SettingsSectionContribution {
  const SettingsSectionContribution({
    required this.id,
    required this.order,
    required this.builder,
  });

  final String id;
  final int order;
  final WidgetBuilder builder;
}
