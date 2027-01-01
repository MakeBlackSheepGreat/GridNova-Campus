part of '../declarative_views.dart';

/// v2 渲染器的运行环境：渲染器只依赖这些回调，不持有整个页面 State。
///
/// 迁移原则：分支里需要什么，就往这里加一个回调，在 `_renderEnv()` 里接到
/// State 现有的方法或字段上。渲染器自身不 import 页面库、不碰 State 成员，
/// 因此可以脱离 4150 行的 `_DeclarativePageState` 单独构造与测试。
class V2RenderEnv {
  const V2RenderEnv({
    required this.context,
    required this.data,
    required this.pageData,
    required this.rootData,
    required this.ui,
    required this.setState,
    required this.isMounted,
    required this.resolve,
    required this.resolveRef,
    required this.resolveBoolField,
    required this.resolveToneField,
    required this.toneColor,
    required this.iconData,
    required this.dividerColor,
    required this.buildChild,
    required this.gapColumn,
    required this.withGaps,
    required this.fixedTextScaling,
    required this.hasActionHandler,
    required this.dispatchAction,
    required this.segmentAction,
    required this.seededAction,
    required this.runSeededControlAction,
    required this.openDialog,
    required this.openFormSheet,
    required this.openSheet,
    required this.openManage,
    required this.openLink,
    required this.openActionRowUrl,
    required this.collectionForCount,
    required this.pageRoot,
  });

  final BuildContext context;

  /// 当前渲染数据（原先 `_build` 里的 `dataMap`）：行内变量优先，缺省回落页面数据。
  final Map<String, Object?> data;

  /// 页面级数据（原 `widget.data`）：分组集合取它，不看行内覆盖。
  final Map<String, Object?> pageData;

  /// 页面渲染数据（原 `_renderData`，页面数据合并本地变量覆盖）：
  /// 开关与折叠计数按它取页面级变量，不看行内覆盖。
  final Map<String, Object?> rootData;

  /// 交互态：搜索词、筛选/排序、开关、折叠、本地变量覆盖。
  final V2InteractionState ui;

  /// 通知宿主重建（原 `setState`）。
  final void Function(VoidCallback fn) setState;

  /// 宿主是否仍然挂载：异步回调（防抖计时器）落地前先问一次。
  final bool Function() isMounted;

  /// 模板字符串解析：`{{var}}` 走行内变量，缺省回落页面数据。
  final String Function(String raw, Map<String, Object?>? row) resolve;

  /// `ValueRef` 解析：literal / field / template 三分支，field 缺省回落页面数据。
  final String Function(ValueRef ref, Map<String, Object?>? row) resolveRef;

  /// 布尔字段解析：字段为 null 时取声明兜底值。
  final bool Function(
    String? field,
    Map<String, Object?>? row, {
    required bool fallback,
  })
  resolveBoolField;

  final String Function(
    String? toneField,
    String tone,
    Map<String, Object?>? row,
  )
  resolveToneField;
  final Color Function(String tone, {required bool text}) toneColor;
  final IconData Function(String name) iconData;

  /// 分隔线颜色：toneField/tone 优先，空则取 outline 的 35% 透明度。
  final Color Function(V2DividerSpec node, Map<String, Object?>? row)
  dividerColor;

  /// 递归渲染子节点。
  final Widget Function(ViewNode node, Map<String, Object?>? row) buildChild;

  /// 纵向堆叠（间隔 0 时等价于直接 Column；空内容不占位）。
  final Widget Function(List<Widget> children, double gap, {String align})
  gapColumn;

  /// 横向插入固定间隔（返回插好间隔的列表）。
  final List<Widget> Function(List<Widget> children, double gap) withGaps;

  /// 关闭子树的全局字号缩放。
  final Widget Function(bool disabled, Widget child) fixedTextScaling;

  /// 宿主是否接了下发动作（决定按钮/开关是否可点）。
  final bool hasActionHandler;

  /// 下发动作（来源固定为用户操作）。
  final void Function(String action) dispatchAction;

  /// 分段切换时回调：由页面决定是否派发该分段声明的动作。
  final void Function(V2SegmentedSpec node, int index) segmentAction;

  /// 带种子的动作下发；宿主未提供时为 null。
  final Future<void> Function(String action, Map<String, Object?> seed)?
  seededAction;

  /// 控件动作下发：带防抖，未接动作时静默跳过。
  final void Function(
    String action,
    Map<String, Object?> seed, {
    int debounceMs,
    String? debounceKey,
  })
  runSeededControlAction;

  /// 弹层宿主：对话框、表单弹层、底部面板、管理弹层。
  final Future<void> Function(V2DialogSpec spec, Map<String, Object?>? row)
  openDialog;
  final Future<void> Function(V2FormSheetSpec spec, Map<String, Object?>? row)
  openFormSheet;
  final Future<void> Function(V2SheetSpec spec) openSheet;
  final Future<void> Function(V2ManageSpec spec) openManage;

  /// 外链打开：`reportFailure` 决定失败时是否弹提示，`builtIn` 走应用内浏览器。
  final Future<void> Function(String url, {bool reportFailure, bool builtIn})
  openLink;

  /// 行级链接打开：tel 走系统拨号，其余走浏览器并回报失败。
  final Future<void> Function(String url, {bool builtIn}) openActionRowUrl;

  /// 折叠标题计数用：按 id/bind 在页面树里找集合（契约遍历留在 State）。
  final V2CollectionSpec? Function(ViewNode root, String id) collectionForCount;

  /// 页面根节点：折叠节点的 `collectionSortFor` 要从整页里找集合。
  final ViewNode pageRoot;
}

/// 渲染表条目：把节点渲染成 Widget。
typedef V2Renderer =
    Widget Function(V2RenderEnv env, ViewNode node, Map<String, Object?>? row);
