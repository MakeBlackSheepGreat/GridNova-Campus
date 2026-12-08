/// 让课表内的空状态能把用户送到「数据源」页，而不必让子页面持有 Navigator 细节。
library;

import 'package:flutter/widgets.dart';

class HomePageIntent extends InheritedWidget {
  const HomePageIntent({
    super.key,
    required this.goToTab,
    required super.child,
  });

  /// 切换底部导航：0 课表 / 1 成绩 / 2 考试 / 3 数据源 / 4 设置。
  final void Function(int index) goToTab;

  static HomePageIntent? of(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<HomePageIntent>();
  }

  @override
  bool updateShouldNotify(HomePageIntent oldWidget) =>
      goToTab != oldWidget.goToTab;
}
