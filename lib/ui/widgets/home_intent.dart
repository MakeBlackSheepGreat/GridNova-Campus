/// 让课表内的空状态能把用户送到「数据源」页，而不必让子页面持有 Navigator 细节。
library;

import 'package:flutter/widgets.dart';

class HomePageIntent extends InheritedWidget {
  const HomePageIntent({
    super.key,
    required this.goToTab,
    required this.goToTabId,
    required super.child,
  });

  /// 兼容旧调用方的可见页序号；新代码优先按稳定 id 导航。
  final void Function(int index) goToTab;

  /// 按插件导航贡献的稳定 id 切换，隐藏/重排其他标签页不影响目标。
  final void Function(String id) goToTabId;

  static HomePageIntent? of(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<HomePageIntent>();
  }

  @override
  bool updateShouldNotify(HomePageIntent oldWidget) =>
      goToTab != oldWidget.goToTab || goToTabId != oldWidget.goToTabId;
}
