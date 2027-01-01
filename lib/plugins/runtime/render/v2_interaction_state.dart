part of '../declarative_views.dart';

/// v2 页面的交互态：搜索词、筛选/排序、开关、折叠、本地变量覆盖与滚动位置。
///
/// 这些是**运行期可变**的界面状态，与不可变的节点契约（页面声明树）分属两个
/// 变化轴。原先它们散落在 _DeclarativePageState 的 14 个字段里，与渲染逻辑混在
/// 同一个类；收进这里后可以脱离 State 单独构造与测试，热刷新也不必重建整棵树。
class V2InteractionState {
  final Map<String, int> segments = {};
  final Map<String, bool> toggles = {};
  final Map<V2CollapsibleSpec, bool> expanded = {};
  final Map<String, String> queries = {};
  final Map<String, TextEditingController> queryControllers = {};
  final Map<String, Timer> controlDebounceTimers = {};
  final Map<String, Object?> localVarOverrides = {};
  final Map<String, int> collectionFilters = {};
  final Map<String, int> collectionSorts = {};
  final Map<String, int> groupedDimensions = {};
  final Map<String, String?> groupedFilters = {};
  final Map<String, bool> groupedExpanded = {};
  final Map<String, double> routeScrollOffsets = {};

  /// 页面切换或数据重载时清空所有交互态（滚动位置保留）。
  void clearSelections() {
    segments.clear();
    toggles.clear();
    expanded.clear();
    queries.clear();
    localVarOverrides.clear();
    collectionFilters.clear();
    collectionSorts.clear();
    groupedDimensions.clear();
    groupedFilters.clear();
    groupedExpanded.clear();
  }

  /// 释放搜索框控制器与防抖计时器。
  void dispose() {
    for (final controller in queryControllers.values) {
      controller.dispose();
    }
    queryControllers.clear();
    for (final timer in controlDebounceTimers.values) {
      timer.cancel();
    }
    controlDebounceTimers.clear();
  }
}
