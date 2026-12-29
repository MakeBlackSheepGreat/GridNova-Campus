import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../ui/breakpoints.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/theme_page_kit.dart';
import '../browser/link_opener.dart';
import 'declarative_views.dart';
import '../contracts/plugin_manifest.dart';

/// 动作的真实触发来源；由宿主调用点决定，不从插件页面数据或 seed 读取。
enum DeclarativeActionSource { user, onLoad, onTick, followUp }

/// 面板动作执行期间的实时进度总线。
///
/// 流程在宿主页（`external_plugin_page.dart`）侧执行，面板在这里渲染，两边
/// 共享同一个控制器实例：流程每走完一步就往这里发布一次进度变量，页面把它
/// 合并进 `_pageData`（只改 ValueNotifier，不 setState 整页），动作结束后清空。
/// 面板只要声明了 `progressField`/`progressTextField` 就能读到实时值。
class DeclarativePageProgressController {
  /// 当前动作要写入的实时变量；空表表示没有动作在跑。
  final ValueNotifier<Map<String, Object?>> overlay = ValueNotifier(
    const <String, Object?>{},
  );

  String? _activeAction;

  /// 正在发布进度的动作 id；没有时为 null。
  String? get activeAction => _activeAction;

  /// 开始一轮动作：清掉上一轮残留，并锁定这一轮发布者的身份。
  void begin(String action) {
    _activeAction = action;
    if (overlay.value.isNotEmpty) overlay.value = const <String, Object?>{};
  }

  /// 发布一次实时变量。只认 [begin] 声明过的动作，迟到的步骤不会写进下一轮。
  void publish(String action, Map<String, Object?> fields) {
    if (_activeAction != action) return;
    overlay.value = Map<String, Object?>.unmodifiable(fields);
  }

  /// 结束一轮动作并清空实时变量，面板回到流程输出/页面数据的原值。
  void end(String action) {
    if (_activeAction != action) return;
    _activeAction = null;
    if (overlay.value.isNotEmpty) overlay.value = const <String, Object?>{};
  }

  void dispose() => overlay.dispose();
}

/// P1/P9 宿主声明式视图渲染器。v1 保持原有节点，v2 增加布局、总览指标、
/// 进度、徽标、分段栏、折叠区与动作按钮；不执行任何插件脚本。
class DeclarativePage extends StatefulWidget {
  const DeclarativePage({
    super.key,
    required this.definition,
    required this.data,
    this.onAction,
    this.onActionWithSource,
    this.onSeededAction,
    this.onSeededActionChecked,
    this.onBeforeAction,
    this.onPullRefresh,
    this.progressController,
  });

  final PageDefinition definition;
  final Map<String, Object?> data;

  /// 旧调用方的无来源动作回调。
  final void Function(String action)? onAction;

  /// 带真实触发来源的动作回调；提供时优先于 [onAction]。
  final void Function(String action, DeclarativeActionSource source)?
  onActionWithSource;

  /// 对话框动作：携带字段输入值运行流程（如试算），完成后页面数据刷新。
  final Future<void> Function(String action, Map<String, Object?> seed)?
  onSeededAction;

  /// 对话框动作的带结果版本；返回 false 时阻止 closeOnConfirm 关闭弹窗。
  final Future<bool> Function(String action, Map<String, Object?> seed)?
  onSeededActionChecked;

  /// 打开动作表单前先核对宿主授权，避免权限确认叠在表单之上。
  final Future<bool> Function(String action)? onBeforeAction;

  /// 下拉刷新回调：入参为页面 `pullRefreshAction` 声明的动作 id。
  final Future<void> Function(String action)? onPullRefresh;

  /// 面板动作执行期间的实时进度总线；提供时页面把它的实时变量合并进面板
  /// 数据。未提供时面板只显示流程输出，行为与此前一致。
  final DeclarativePageProgressController? progressController;

  @override
  State<DeclarativePage> createState() => _DeclarativePageState();
}

class _DeclarativePageState extends State<DeclarativePage> {
  final Map<String, int> _segments = {};
  final Map<String, bool> _toggles = {};
  final Map<V2CollapsibleSpec, bool> _expanded = {};
  final Map<String, String> _queries = {};
  final Map<String, TextEditingController> _queryControllers = {};
  final Map<String, Timer> _controlDebounceTimers = {};
  final Map<String, Object?> _localVarOverrides = {};
  final Map<String, int> _collectionFilters = {};
  final Map<String, int> _collectionSorts = {};
  final Map<String, int> _groupedDimensions = {};
  final Map<String, String?> _groupedFilters = {};
  final Map<String, bool> _groupedExpanded = {};
  final ScrollController _scrollController = ScrollController();
  final Map<String, double> _routeScrollOffsets = {};
  final List<String> _routeStack = [];
  Map<String, Object?> _renderData = const {};
  final ValueNotifier<Map<String, Object?>> _pageData = ValueNotifier(
    const <String, Object?>{},
  );
  Timer? _tickTimer;
  bool _tickerEnabled = false;

  /// 面板动作执行期间的实时变量（来自 [DeclarativePage.progressController]）；
  /// 只并入 `_pageData`，不参与 `setState` 与 `_renderData`。
  final Map<String, Object?> _progressOverlay = {};

  Map<String, Object?> _pageDataSnapshot() => <String, Object?>{
    ...widget.data,
    ..._localVarOverrides,
    ..._progressOverlay,
  };

  /// 只刷新面板数据总线（ValueNotifier），不重建整页。
  void _publishPageData() {
    _pageData.value = _pageDataSnapshot();
  }

  void _syncProgressOverlay() {
    final controller = widget.progressController;
    final next = controller?.overlay.value ?? const <String, Object?>{};
    _progressOverlay
      ..clear()
      ..addAll(next);
    if (!mounted) return;
    _publishPageData();
  }

  void _attachProgressController() {
    widget.progressController?.overlay.addListener(_syncProgressOverlay);
  }

  void _detachProgressController() {
    widget.progressController?.overlay.removeListener(_syncProgressOverlay);
  }

  bool get _hasActionHandler =>
      widget.onAction != null || widget.onActionWithSource != null;

  void _dispatchAction(
    String action, [
    DeclarativeActionSource source = DeclarativeActionSource.user,
  ]) {
    final withSource = widget.onActionWithSource;
    if (withSource != null) {
      withSource(action, source);
    } else {
      widget.onAction?.call(action);
    }
  }

  void Function(String)? get _userActionHandler => _hasActionHandler
      ? (action) => _dispatchAction(action, DeclarativeActionSource.user)
      : null;

  TextEditingController _queryController(String key) =>
      _queryControllers.putIfAbsent(key, () => TextEditingController());

  void _runSeededControlAction(
    String action,
    Map<String, Object?> seed, {
    int debounceMs = 0,
    String? debounceKey,
  }) {
    if (action.isEmpty ||
        (!_hasActionHandler && widget.onSeededAction == null)) {
      return;
    }
    void invoke() {
      if (!mounted) return;
      final seeded = widget.onSeededAction;
      if (seeded != null) {
        unawaited(seeded(action, seed));
      } else {
        _dispatchAction(action);
      }
    }

    if (debounceMs > 0 && debounceKey != null) {
      _controlDebounceTimers.remove(debounceKey)?.cancel();
      _controlDebounceTimers[debounceKey] = Timer(
        Duration(milliseconds: debounceMs),
        invoke,
      );
    } else {
      invoke();
    }
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    _detachProgressController();
    for (final timer in _controlDebounceTimers.values) {
      timer.cancel();
    }
    _controlDebounceTimers.clear();
    _scrollController.dispose();
    for (final controller in _queryControllers.values) {
      controller.dispose();
    }
    _pageData.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _attachProgressController();
    _syncProgressOverlay();
    _routeStack.add(widget.definition.id);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled = TickerMode.valuesOf(context).enabled;
    if (enabled == _tickerEnabled) return;
    _tickerEnabled = enabled;
    _resetTickTimer();
    if (enabled) _scheduleOnLoad();
  }

  @override
  void didUpdateWidget(covariant DeclarativePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldPageId = oldWidget.definition.id;
    final newPageId = widget.definition.id;
    if (oldPageId != newPageId) {
      if (_scrollController.hasClients) {
        _routeScrollOffsets[oldPageId] = _scrollController.offset;
      }
      double targetOffset = 0;
      final existingIndex = _routeStack.lastIndexOf(newPageId);
      if (existingIndex >= 0) {
        _routeStack.removeRange(existingIndex + 1, _routeStack.length);
        targetOffset = _routeScrollOffsets[newPageId] ?? 0;
        _routeScrollOffsets.remove(newPageId);
      } else {
        _routeStack.add(newPageId);
        _routeScrollOffsets.remove(newPageId);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.hasClients) return;
        _scrollController.jumpTo(
          targetOffset.clamp(0.0, _scrollController.position.maxScrollExtent),
        );
      });
    }
    if (!identical(oldWidget.data, widget.data)) {
      _localVarOverrides.clear();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _publishPageData();
      });
    }
    if (oldWidget.progressController != widget.progressController) {
      oldWidget.progressController?.overlay.removeListener(
        _syncProgressOverlay,
      );
      _attachProgressController();
      _syncProgressOverlay();
    }
    if (oldWidget.definition != widget.definition) {
      if (_tickerEnabled) _scheduleOnLoad();
      _resetTickTimer();
    }
  }

  void _rememberScrollPosition() {
    if (_scrollController.hasClients) {
      _routeScrollOffsets[widget.definition.id] = _scrollController.offset;
    }
  }

  void _resetTickTimer() {
    _tickTimer?.cancel();
    if (!_tickerEnabled) return;
    final action = widget.definition.onTick;
    final seconds = widget.definition.tickSeconds;
    if (action == null || action.isEmpty || seconds == null) return;
    _tickTimer = Timer.periodic(Duration(seconds: seconds), (_) {
      if (mounted) _dispatchAction(action, DeclarativeActionSource.onTick);
    });
  }

  void _scheduleOnLoad() {
    final action = widget.definition.onLoad;
    if (action == null || action.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _dispatchAction(action, DeclarativeActionSource.onLoad);
    });
  }

  /// 分段选择键：声明了 `id` 时跨重建稳定，否则按节点实例区分。
  String _segmentKey(V2SegmentedSpec node) =>
      node.id.isEmpty ? 'node:${identityHashCode(node)}' : 'id:${node.id}';

  String _segmentLabel(V2SegmentedSpec node) {
    final selected = (_segments[_segmentKey(node)] ?? node.selected).clamp(
      0,
      node.options.length - 1,
    );
    return node.options[selected];
  }

  /// 静默跳过：变量为 false/0/'false' 时下拉不做任何事——不执行动作、不弹错误、
  /// 也不装 RefreshIndicator。变量未出现在页面数据里时按「不跳过」处理。
  bool _pullRefreshSkipped(String? field) {
    if (field == null) return false;
    final value = _renderData[field];
    if (value == null) return false;
    if (value is bool) return !value;
    final text = value.toString().trim().toLowerCase();
    return text == 'false' || text == '0';
  }

  /// 当前生效的下拉刷新声明：分段声明了 `pullRefreshActions` 时按当前分段取，
  /// 否则回落到页面级 `pullRefreshAction`；跳过条件成立时整体停用（返回 null）。
  ({String action, String? skipField})? _resolvePullRefresh() {
    for (final node in viewNodesOf(widget.definition.root)) {
      if (node is! V2SegmentedSpec || node.pullRefreshActions.isEmpty) {
        continue;
      }
      final spec = node.pullRefreshActions[_segmentLabel(node)];
      if (spec == null) continue;
      if (_pullRefreshSkipped(spec.skipField)) return null;
      return (action: spec.action, skipField: spec.skipField);
    }
    final pageAction = widget.definition.pullRefreshAction;
    if (pageAction == null || pageAction.isEmpty) return null;
    final skipField = widget.definition.pullRefreshSkipField;
    if (_pullRefreshSkipped(skipField)) return null;
    return (action: pageAction, skipField: skipField);
  }

  /// 登录态失效时「重新登录」按钮要派发的动作 id。
  ///
  /// 页面级 `needsLoginAction` 优先；未声明时取 `sourceSyncDatasetResults` 里
  /// 标记了 needsLogin 且带源级 `needsLoginAction` 的那一项（多数据源各自有
  /// 登录入口时用源级声明）。两者都未声明、或宿主没有动作处理器时返回 null，
  /// 页面渲染与声明前完全一致。
  String? _needsLoginAction() {
    if (!_hasActionHandler) return null;
    final data = _renderData;
    if (data['syncResultNeedsLogin'] != true && data['needsLogin'] != true) {
      return null;
    }
    final pageAction = widget.definition.needsLoginAction;
    if (pageAction != null && pageAction.isNotEmpty) return pageAction;
    final rows = data['sourceSyncDatasetResults'];
    if (rows is! List) return null;
    for (final row in rows) {
      if (row is! Map || row['needsLogin'] != true) continue;
      final sourceId = row['sourceId']?.toString() ?? '';
      if (sourceId.isEmpty) continue;
      for (final entries in widget.definition.sourceSync.values) {
        for (final entry in entries) {
          if (entry.sourceId == sourceId && entry.needsLoginAction != null) {
            return entry.needsLoginAction;
          }
        }
      }
    }
    return null;
  }

  /// 登录态失效条：左侧说明、右侧「重新登录」直接派发声明的动作。
  Widget _needsLoginBanner(String action) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Row(
        children: [
          Icon(Icons.lock_outline_rounded, size: 18, color: scheme.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '登录状态已失效，需要重新登录',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.3,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: () => _dispatchAction(action),
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              minimumSize: const Size(0, 32),
            ),
            child: const Text('重新登录'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _renderData = <String, Object?>{...widget.data, ..._localVarOverrides};
    // 旧版 `background: warm` 是固定暖米色纸张底，切主题后不再跟随种子色；
    // 现在所有插件页面外壳统一走主题页骨架：渐变底 + 透明居中顶栏。
    final scheme = Theme.of(context).colorScheme;
    final root = widget.definition.root;
    final extracted = root is V2ColumnSpec
        ? _extractLeadingManage(root)
        : (manage: null, bodyRoot: root);
    final pullHandler = widget.onPullRefresh;
    final pullEnabled =
        pullHandler != null && extracted.bodyRoot is V2ColumnSpec;
    // 下拉动作按「当前分段 -> 页面级」的顺序解析；跳过条件成立时 pullReady 为
    // false，手势不装 RefreshIndicator：不执行动作、不弹错误、界面无反应。
    final pullSpec = pullEnabled ? _resolvePullRefresh() : null;
    final pullReady = pullEnabled && pullSpec != null;
    final Widget body;
    if (extracted.bodyRoot is V2ColumnSpec) {
      final listPadding = widget.definition.listPadding;
      final extraBottom = listPadding?.bottom ?? 0;
      final bottomPadding = listPadding == null || listPadding.bottomNav
          ? bottomNavPadding(context) + extraBottom
          // 无悬浮底栏时也至少留出主题页统一的 40 滚动余量。
          : (extraBottom < kPageListPadding.bottom
                ? kPageListPadding.bottom
                : extraBottom);
      final Widget scroll = SingleChildScrollView(
        controller: _scrollController,
        physics: pullReady ? const AlwaysScrollableScrollPhysics() : null,
        padding: EdgeInsets.fromLTRB(
          listPadding?.left ?? kPagePadding,
          listPadding?.top ?? kPageListPadding.top,
          listPadding?.right ?? kPagePadding,
          bottomPadding,
        ),
        // 限宽放在滚动体内部而不是外层：外层加 padding 会在手机上多挤一道，
        // 内层只在大屏才起作用——可用宽度小于 760 时 ConstrainedBox 不生效，
        // 窄屏布局与底栏避让（bottomPadding）完全不变。
        child: ContentClamp(
          maxWidth: kDeclarativeContentMaxWidth,
          padding: EdgeInsets.zero,
          child: _build(extracted.bodyRoot, null),
        ),
      );
      body = pullReady
          ? RefreshIndicator(
              onRefresh: () => pullHandler(pullSpec.action),
              child: scroll,
            )
          : scroll;
    } else {
      body = _build(extracted.bodyRoot, null);
    }
    return Scaffold(
      backgroundColor: themePageBackdropColors(context).first,
      extendBodyBehindAppBar: true,
      // 页面声明 needsLoginAction 且当前数据是「登录态失效」时，在正文上方
      // 插一条带「重新登录」按钮的提示带；否则 body 子树与既有一致。
      body: ThemePageBackdrop(
        child: SafeArea(
          child: switch (_needsLoginAction()) {
            final String action => Column(
              children: [
                _needsLoginBanner(action),
                Expanded(child: body),
              ],
            ),
            _ => body,
          },
        ),
      ),
      appBar: AppBar(
        title: Text(
          widget.definition.titleRef == null
              ? widget.definition.title
              : _resolve(widget.definition.titleRef!, null),
        ),
        centerTitle: true,
        // 插件给定的 titleSize 只能影响字号，不能把字重与颜色压回默认。
        titleTextStyle: AppTheme.titleLarge.copyWith(
          fontSize: widget.definition.titleSize ?? 20,
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
        leading: widget.definition.routes['back'] == null || !_hasActionHandler
            ? null
            : BackButton(
                onPressed: () {
                  _rememberScrollPosition();
                  _dispatchAction('back');
                },
              ),
        actions: [
          if (extracted.manage != null)
            _AppBarManageButton(
              spec: extracted.manage!,
              onPressed: () => _openManage(extracted.manage!),
            ),
        ],
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
    );
  }

  ({V2ManageSpec? manage, ViewNode bodyRoot}) _extractLeadingManage(
    V2ColumnSpec root,
  ) {
    if (root.children.isEmpty) return (manage: null, bodyRoot: root);
    final first = root.children.first;
    final isBareManage = first is V2ManageSpec;
    final isZeroPaddingManage =
        first is V2PaddingSpec &&
        first.left == 0 &&
        first.top == 0 &&
        first.right == 0 &&
        first.bottom == 0 &&
        first.children.length == 1 &&
        first.children.single is V2ManageSpec;
    if (!isBareManage && !isZeroPaddingManage) {
      return (manage: null, bodyRoot: root);
    }
    final V2ManageSpec manage;
    if (first case V2ManageSpec()) {
      manage = first;
    } else if (first case V2PaddingSpec(children: [final V2ManageSpec m])) {
      manage = m;
    } else {
      return (manage: null, bodyRoot: root);
    }
    return (
      manage: manage,
      bodyRoot: V2ColumnSpec(
        children: List.unmodifiable(root.children.sublist(1)),
        gap: root.gap,
      ),
    );
  }

  String _resolve(ValueRef ref, Map<String, Object?>? row) {
    final field = ref.field;
    if (field != null) {
      if (row != null && row.containsKey(field)) {
        final value = row[field];
        if (value != null) return value.toString();
      }
      final pageValue = _renderData[field];
      if (pageValue != null) return pageValue.toString();
    }
    final template = ref.template;
    if (template != null) {
      return template.replaceAllMapped(
        RegExp(r'\{\{([a-zA-Z][a-zA-Z0-9_]*)\}\}'),
        (match) {
          final name = match[1]!;
          final rowValue = row?[name];
          if (rowValue is String || rowValue is num || rowValue is bool) {
            return rowValue.toString();
          }
          final pageValue = _renderData[name];
          return pageValue == null ? '' : pageValue.toString();
        },
      );
    }
    return ref.resolve(row);
  }

  bool _resolveBoolField(
    String? field,
    Map<String, Object?>? row, {
    required bool fallback,
  }) {
    if (field == null) return fallback;
    final raw = row != null && row[field] != null
        ? row[field]
        : _renderData[field];
    return _v2Bool(raw, fallback: fallback);
  }

  String _resolveToneField(
    String? field,
    String fallback,
    Map<String, Object?>? row,
  ) {
    if (field == null) return fallback;
    final raw = row != null && row[field] != null
        ? row[field]
        : _renderData[field];
    final value = raw?.toString() ?? '';
    return _v2ValidTones.contains(value) ? value : fallback;
  }

  /// 集合的本地搜索/筛选/排序结果，供集合自身与折叠标题计数共用。
  ({
    String key,
    String query,
    int filterIndex,
    int sortIndex,
    List<Map<String, Object?>> rows,
    List<String> groupKeys,
    Map<String, List<Map<String, Object?>>> groups,
  })
  _collectionView(V2CollectionSpec node, Map<String, Object?> dataMap) {
    final key = node.id.isEmpty
        ? 'node:${identityHashCode(node)}'
        : 'id:${node.id}';
    final queryRaw = (_queries[key] ?? '').trim();
    final query = queryRaw.toLowerCase();
    final filterIndex = _collectionFilters[key] ?? -1;
    final sortIndex = _collectionSorts[key] ?? -1;
    final raw = dataMap[node.bind];
    var rows = raw is List
        ? raw.whereType<Map>().map((e) => e.cast<String, Object?>()).toList()
        : <Map<String, Object?>>[];
    if (node.localFilterSort && query.isNotEmpty) {
      final searchFields = node.searchFields.isEmpty
          ? [node.titleField]
          : node.searchFields;
      rows = rows
          .where(
            (row) => searchFields.any(
              (field) =>
                  (row[field] ?? '').toString().toLowerCase().contains(query),
            ),
          )
          .toList();
    }
    if (node.localFilterSort &&
        filterIndex >= 0 &&
        filterIndex < node.filters.length) {
      final filter = node.filters[filterIndex];
      rows = rows
          .where(
            (row) =>
                row[filter.field] == filter.value ||
                row[filter.field]?.toString() == filter.value.toString(),
          )
          .toList();
    }
    if (node.localFilterSort &&
        sortIndex >= 0 &&
        sortIndex < node.sorts.length) {
      final sort = node.sorts[sortIndex];
      rows.sort((a, b) {
        int c;
        if (sort.numeric) {
          c = (num.tryParse(a[sort.field]?.toString() ?? '') ?? 0).compareTo(
            num.tryParse(b[sort.field]?.toString() ?? '') ?? 0,
          );
        } else {
          c = (a[sort.field]?.toString() ?? '').compareTo(
            b[sort.field]?.toString() ?? '',
          );
        }
        return sort.descending ? -c : c;
      });
    }
    final groups = <String, List<Map<String, Object?>>>{};
    if (node.groupField != null) {
      for (final row in rows) {
        final group = (row[node.groupField!] ?? '').toString();
        (groups[group] ??= []).add(row);
      }
    }
    final groupKeys = groups.keys.toList()
      ..sort((a, b) {
        final byCount = groups[b]!.length.compareTo(groups[a]!.length);
        return byCount != 0 ? byCount : a.compareTo(b);
      });
    return (
      key: key,
      query: queryRaw,
      filterIndex: filterIndex,
      sortIndex: sortIndex,
      rows: rows,
      groupKeys: groupKeys,
      groups: groups,
    );
  }

  /// 折叠标题计数用：优先按 id 找集合，其次按 bind 匹配，都找不到时回退第一个后代集合。
  V2CollectionSpec? _collectionForCount(ViewNode root, String id) {
    V2CollectionSpec? hit;
    V2CollectionSpec? bindHit;
    void walk(ViewNode node) {
      if (hit != null) return;
      if (node is V2CollectionSpec) {
        if (id.isEmpty || node.id == id) hit = node;
        if (bindHit == null && node.bind == id) bindHit = node;
        return;
      }
      for (final child in _containerChildren(node)) {
        walk(child);
        if (hit != null) return;
      }
    }

    walk(root);
    return hit ?? bindHit;
  }

  Iterable<ViewNode> _containerChildren(ViewNode node) {
    if (node is V2ColumnSpec) return node.children;
    if (node is V2RowSpec) return node.children;
    if (node is V2PanelSpec) return node.children;
    if (node is V2PaddingSpec) return node.children;
    if (node is V2WrapSpec) return node.children;
    if (node is V2TapSpec) return node.children;
    if (node is V2WhenSpec) return node.children;
    if (node is V2CollapsibleSpec) {
      return [...node.trailing, ...node.children];
    }
    if (node is V2CollectionSpec) {
      return [...node.header, ...node.searchTrailing];
    }
    if (node is V2ManagedSectionsSpec) {
      return [for (final item in node.items) ...item.children];
    }
    return const <ViewNode>[];
  }

  Set<String> _dialogResultKeys(V2DialogSpec spec, Map<String, Object?>? row) {
    final names = <String>{};
    final fieldNames = {for (final field in spec.fields) field.name};
    final templatePattern = RegExp(r'\{\{([a-zA-Z][a-zA-Z0-9_]*)\}\}');
    void collectRefs(ValueRef ref) {
      if (ref.field != null) names.add(ref.field!);
      final template = ref.template;
      if (template != null) {
        for (final match in templatePattern.allMatches(template)) {
          names.add(match.group(1)!);
        }
      }
    }

    void walk(ViewNode node) {
      if (node is V2TextSpec) collectRefs(node.value);
      if (node is V2TagSpec) collectRefs(node.label);
      if (node is V2BadgeSpec) collectRefs(node.label);
      if (node is V2ButtonSpec) collectRefs(node.label);
      if (node is V2MetricSpec) {
        collectRefs(node.label);
        collectRefs(node.value);
      }
      for (final child in _dialogChildNodes(node)) {
        walk(child);
      }
    }

    for (final child in spec.children) {
      walk(child);
    }
    names.removeAll(fieldNames);
    names.removeAll(row?.keys ?? const Iterable<String>.empty());
    return names;
  }

  bool _dialogNodeReferencesKeys(ViewNode node, Set<String> keys) {
    bool refHas(ValueRef ref) {
      if (ref.field != null && keys.contains(ref.field)) return true;
      final template = ref.template;
      if (template != null) {
        for (final match in RegExp(
          r'\{\{([a-zA-Z][a-zA-Z0-9_]*)\}\}',
        ).allMatches(template)) {
          if (keys.contains(match.group(1))) return true;
        }
      }
      return false;
    }

    if (node is V2TextSpec && refHas(node.value)) return true;
    if (node is V2TagSpec && refHas(node.label)) return true;
    if (node is V2BadgeSpec && refHas(node.label)) return true;
    if (node is V2ButtonSpec && refHas(node.label)) return true;
    if (node is V2MetricSpec && (refHas(node.label) || refHas(node.value))) {
      return true;
    }
    for (final child in _dialogChildNodes(node)) {
      if (_dialogNodeReferencesKeys(child, keys)) return true;
    }
    return false;
  }

  Set<String> _dialogResultGateVars(V2DialogSpec spec, Set<String> resultKeys) {
    final gates = <String>{};
    void walk(ViewNode node) {
      if (node is V2WhenSpec &&
          node.varName != null &&
          _dialogNodeReferencesKeys(node, resultKeys)) {
        gates.add(node.varName!);
      }
      for (final child in _dialogChildNodes(node)) {
        walk(child);
      }
    }

    for (final child in spec.children) {
      walk(child);
    }
    gates.removeAll(resultKeys);
    return gates;
  }

  List<ViewNode> _dialogChildNodes(ViewNode node) {
    if (node is V2ColumnSpec) return node.children;
    if (node is V2RowSpec) return node.children;
    if (node is V2WrapSpec) return node.children;
    if (node is V2PanelSpec) return node.children;
    if (node is V2PaddingSpec) return node.children;
    if (node is V2CollapsibleSpec) {
      return [...node.trailing, ...node.children];
    }
    if (node is V2CollectionSpec) {
      return [...node.header, ...node.searchTrailing];
    }
    if (node is V2WhenSpec) return node.children;
    return const [];
  }

  String _resolveCollectionEmptyText(
    V2CollectionSpec node,
    Map<String, Object?> dataMap,
  ) {
    for (final variant in node.emptyVariants) {
      if (variant.varName == null) continue;
      final value = dataMap[variant.varName];
      if (variant.nonEmpty) {
        if ((value ?? '').toString().trim().isNotEmpty) return variant.text;
      } else if (value == variant.equals ||
          (value?.toString() == variant.equals?.toString())) {
        return variant.text;
      }
    }
    return node.emptyText;
  }

  Widget _buildCollectionSortMenu(V2CollectionSpec node) {
    final key = node.id.isEmpty
        ? 'node:${identityHashCode(node)}'
        : 'id:${node.id}';
    final rawSortIndex = _collectionSorts[key] ?? -1;
    final sortIndex = rawSortIndex >= 0 && rawSortIndex < node.sorts.length
        ? rawSortIndex
        : -1;
    final sortActive = sortIndex >= 0;
    final accentColor = _toneColor(context, 'accent', text: true);
    final label = node.sortInactiveText != null
        ? (sortActive ? node.sorts[sortIndex].label : node.sortInactiveText!)
        : '${node.sortActivePrefix}${sortActive ? node.sorts[sortIndex].label : node.sortDefaultLabel}';
    final compactSort = node.sortAccentActive;
    final scheme = Theme.of(context).colorScheme;
    final menuChild = Container(
      padding: compactSort
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
          : const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      // chip 统一 40 高；装饰底板用 kDecorRadius，文字垂直居中。
      constraints: compactSort
          ? const BoxConstraints(minHeight: kChipHeight)
          : null,
      alignment: Alignment.center,
      decoration: compactSort
          ? BoxDecoration(
              color: sortActive
                  ? accentColor.withValues(alpha: 0.12)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(kDecorRadius),
              border: Border.all(
                color: sortActive ? accentColor : scheme.outline,
              ),
            )
          : null,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            node.sortMenuIcon == 'swapVert'
                ? Icons.swap_vert_rounded
                : Icons.sort_rounded,
            size: compactSort ? 14 : 18,
            color: compactSort
                ? (sortActive ? accentColor : scheme.onSurfaceVariant)
                : scheme.onSurfaceVariant,
          ),
          SizedBox(width: compactSort ? 3 : 6),
          Text(
            label,
            style: TextStyle(
              fontSize: compactSort ? 11.5 : null,
              fontWeight: compactSort && sortActive
                  ? FontWeight.w600
                  : FontWeight.w400,
              color: compactSort
                  ? (sortActive ? accentColor : scheme.onSurfaceVariant)
                  : null,
            ),
          ),
        ],
      ),
    );
    return PopupMenuButton<int>(
      tooltip: node.sortTooltip,
      initialValue: sortIndex,
      onSelected: (value) {
        setState(() {
          _collectionSorts[key] = value;
          if (node.sortVar.isNotEmpty) {
            _localVarOverrides[node.sortVar] = value < 0
                ? node.sortDefaultValue
                : (node.sorts[value].value ?? node.sorts[value].field);
          }
        });
        if (node.sortVar.isNotEmpty) {
          _runSeededControlAction(node.sortAction, {
            node.sortVar: value < 0
                ? node.sortDefaultValue
                : (node.sorts[value].value ?? node.sorts[value].field),
          });
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem<int>(
          value: -1,
          height: node.sortItemHeight ?? kMinInteractiveDimension,
          child: Text(
            node.sortDefaultLabel,
            style: node.sortShowCheck ? const TextStyle(fontSize: 13) : null,
          ),
        ),
        for (var i = 0; i < node.sorts.length; i++)
          PopupMenuItem<int>(
            value: i,
            height: node.sortItemHeight ?? kMinInteractiveDimension,
            child: node.sortShowCheck
                ? Row(
                    children: [
                      Expanded(
                        child: Text(
                          node.sorts[i].label,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      if (sortIndex == i)
                        Icon(Icons.check_rounded, size: 15, color: accentColor),
                    ],
                  )
                : Text(node.sorts[i].label),
          ),
      ],
      child: menuChild,
    );
  }

  Future<void> _openV2Dialog(
    V2DialogSpec spec, [
    Map<String, Object?>? row,
  ]) async {
    if (spec.action.isNotEmpty && widget.onBeforeAction != null) {
      final allowed = await widget.onBeforeAction!(spec.action);
      if (!allowed || !mounted) return;
    }
    final extraSeed = <String, Object?>{
      for (final entry in spec.seed.entries)
        entry.key: row?[entry.value] ?? widget.data[entry.value],
    };
    final resultKeys = _dialogResultKeys(spec, row);
    final resultGateVars = _dialogResultGateVars(spec, resultKeys);
    var revealResults = false;
    return showDialog<void>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          return ValueListenableBuilder<Map<String, Object?>>(
            valueListenable: _pageData,
            builder: (_, pageData, _) {
              final dialogRow = <String, Object?>{...?row};
              return _V2DialogHost(
                spec: spec,
                extraSeed: Map.unmodifiable(extraSeed),
                resolveText: (ref) =>
                    _resolveValueWith(ref, null, dialogRow, pageData),
                buildNode: (node, childRow) => _buildDialogChild(
                  node,
                  <String, Object?>{...dialogRow, ...?childRow},
                  pageData,
                  resultKeys,
                  resultGateVars: resultGateVars,
                  revealResults: revealResults,
                ),
                onResultVisibilityChanged: (visible) {
                  setDialogState(() => revealResults = visible);
                },
                onAction: _userActionHandler,
                onSeededAction: widget.onSeededAction,
                onSeededActionChecked: widget.onSeededActionChecked,
              );
            },
          );
        },
      ),
    );
  }

  String _resolveValueWith(
    ValueRef ref,
    Map<String, Object?>? fieldRow,
    Map<String, Object?> dialogRow,
    Map<String, Object?> pageData,
  ) {
    final field = ref.field;
    if (field != null) {
      final raw = fieldRow != null && fieldRow[field] != null
          ? fieldRow[field]
          : (dialogRow[field] ?? pageData[field]);
      if (raw != null) return raw.toString();
      return '';
    }
    final template = ref.template;
    if (template != null) {
      return template.replaceAllMapped(
        RegExp(r'\{\{([a-zA-Z][a-zA-Z0-9_]*)\}\}'),
        (match) {
          final name = match[1]!;
          final raw = fieldRow != null && fieldRow[name] != null
              ? fieldRow[name]
              : (dialogRow[name] ?? pageData[name]);
          if (raw is String || raw is num || raw is bool) return raw.toString();
          return raw == null ? '' : raw.toString();
        },
      );
    }
    return ref.resolve(fieldRow ?? dialogRow);
  }

  Widget _buildDialogChild(
    ViewNode node,
    Map<String, Object?> dialogRow,
    Map<String, Object?> pageData,
    Set<String> resultKeys, {
    required Set<String> resultGateVars,
    required bool revealResults,
  }) {
    final effectiveRow = <String, Object?>{...dialogRow};
    if (!revealResults) {
      for (final key in resultKeys) {
        effectiveRow[key] = '';
      }
    }
    if (node is V2WhenSpec) {
      final bool matches;
      if (node.toggleId != null) {
        final effectiveToggle = _toggles.containsKey(node.toggleId!)
            ? _toggles[node.toggleId!]!
            : _v2Bool(_renderData[node.toggleId!], fallback: false);
        matches = effectiveToggle == node.toggleEquals;
      } else if (node.varName != null) {
        final name = node.varName!;
        if (!revealResults && resultGateVars.contains(name)) {
          return const SizedBox.shrink();
        }
        final resolved = effectiveRow[name] ?? pageData[name];
        bool eq(Object? expected) =>
            resolved == expected ||
            (resolved != null &&
                expected != null &&
                resolved.toString() == expected.toString());
        matches = node.varNotEquals != null
            ? !eq(node.varNotEquals)
            : eq(node.varEquals);
      } else {
        final selected = _segments['id:${node.segment}'] ?? 0;
        matches = selected == node.equals;
      }
      if (!matches) return const SizedBox.shrink();
      return _gapColumn([
        for (final child in node.children)
          _buildDialogChild(
            child,
            effectiveRow,
            pageData,
            resultKeys,
            resultGateVars: resultGateVars,
            revealResults: revealResults,
          ),
      ], node.children.length > 1 ? 12 : 0);
    }
    if (node is V2TextSpec) {
      if (!revealResults && _dialogNodeReferencesKeys(node, resultKeys)) {
        return const SizedBox.shrink();
      }
      return _withFixedTextScaling(
        node.disableTextScaling,
        Text(
          _resolveValueWith(node.value, effectiveRow, effectiveRow, pageData),
          textAlign: switch (node.align) {
            'center' => TextAlign.center,
            'end' => TextAlign.end,
            _ => TextAlign.start,
          },
          style: TextStyle(
            fontSize:
                node.fontSize ??
                switch (node.style) {
                  'display' => 34.0,
                  'headline' => 26.0,
                  'title' => 20.0,
                  'subtitle' => 16.0,
                  'cardTitle' => 13.5,
                  'caption' => 12.5,
                  'label' => 13.5,
                  'meta' => 11.0,
                  'tiny' => 10.5,
                  _ => 14.0,
                },
            color: _toneColor(context, node.color, text: true),
          ),
          maxLines: node.maxLines,
          overflow: node.maxLines == null ? null : TextOverflow.ellipsis,
        ),
      );
    }
    return _build(node, dialogRow, {...pageData, ...dialogRow});
  }

  Future<void> _openManage(V2ManageSpec spec) async {
    if (spec.action.isNotEmpty && widget.onBeforeAction != null) {
      final allowed = await widget.onBeforeAction!(spec.action);
      if (!allowed || !mounted) return;
    }
    final defaultIds = [for (final item in spec.items) item.id];
    final labels = {for (final item in spec.items) item.id: item.label};
    final seed = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (_) => _V2ManageDialog(
        spec: spec,
        initialOrder: _v2OrderedIds(defaultIds, widget.data[spec.orderField]),
        initialPinned: _v2StringList(widget.data[spec.pinnedField]).toSet(),
        initialHidden: _v2StringList(widget.data[spec.hiddenField]).toSet(),
        labels: labels,
      ),
    );
    if (seed == null || !mounted) return;
    var saved = true;
    final checked = widget.onSeededActionChecked;
    final seeded = widget.onSeededAction;
    if (checked != null) {
      saved = await checked(spec.action, seed);
    } else if (seeded != null) {
      await seeded(spec.action, seed);
    } else {
      _dispatchAction(spec.action);
    }
    // H-26：动作报告保存失败时，制品声明的逐字文案优先于宿主通用文案。
    if (!saved && mounted) _showManageSaveFailure(spec.failureText);
  }

  /// 管理弹窗保存失败的兜底展示：只认制品声明的 [failureText]，未声明时保持静默，
  /// 由宿主现有文案链路（错误码 → 可读说明）负责，避免两句话叠在一起。
  void _showManageSaveFailure(String? failureText) {
    if (failureText == null || failureText.isEmpty) return;
    // 与宿主 `_showMessage` 同一口径：立刻换掉当前提示，不只排队，保证用户先看到的
    // 是制品声明的那句逐字文案，而不是被上一句通用文案挡在前面。
    ScaffoldMessenger.maybeOf(context)
      ?..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(failureText)));
  }

  Future<void> _openV2Sheet(V2SheetSpec spec) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final scheme = Theme.of(sheetContext).colorScheme;
        return Container(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLowest,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(kCardRadius),
            ),
          ),
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            MediaQuery.viewInsetsOf(sheetContext).bottom + 28,
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: scheme.outline,
                        borderRadius: BorderRadius.circular(kCardRadius),
                      ),
                    ),
                  ),
                  if (spec.title != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _resolve(spec.title!, null),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 14),
                  ] else
                    const SizedBox(height: 14),
                  _gapColumn([
                    for (final child in spec.children) _build(child, null),
                  ], 12),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _openV2FormSheet(
    V2FormSheetSpec spec, [
    Map<String, Object?>? row,
  ]) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _V2FormSheetHost(
        spec: spec,
        row: row,
        dataNotifier: _pageData,
        onAction: _userActionHandler,
        onSeededAction: widget.onSeededAction,
        onSeededActionChecked: widget.onSeededActionChecked,
      ),
    );
  }

  Future<void> _openLink(
    String rawUrl, {
    bool reportFailure = true,
    bool builtIn = false,
  }) async {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      if (reportFailure && mounted) {
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(const SnackBar(content: Text('链接地址无效')));
      }
      return;
    }
    final ok = await BrowserLinkLauncher.open(
      context,
      uri,
      target: builtIn ? LinkOpenTarget.builtIn : null,
    );
    if (!ok && reportFailure && mounted) {
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(const SnackBar(content: Text('无法打开链接')));
    }
  }

  Widget _buildGroupedCollection(V2GroupedCollectionSpec node) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final muted = scheme.onSurfaceVariant.withValues(alpha: 0.72);
    final cardFill = dark
        ? scheme.surfaceContainerHighest
        : Color.alphaBlend(
            scheme.onSurface.withValues(alpha: 0.08),
            scheme.surface,
          );
    final border = scheme.outline.withValues(alpha: dark ? 0.55 : 0.34);
    final key = 'grouped:${node.id}';
    final dimIndex = node.showControls
        ? (_groupedDimensions[key] ?? node.defaultDimension).clamp(
            0,
            node.dimensions.length - 1,
          )
        : node.defaultDimension;
    final dimension = node.dimensions[dimIndex];
    final raw = widget.data[node.bind];
    final rows = raw is List
        ? raw.whereType<Map>().map((e) => e.cast<String, Object?>()).toList()
        : <Map<String, Object?>>[];

    int rank(String value) {
      final index = dimension.order.indexOf(value);
      return index >= 0 ? index : dimension.order.length;
    }

    List<String> sortedGroups(Iterable<String> keys) {
      final result = keys.toList();
      result.sort((a, b) {
        final byOrder = rank(a).compareTo(rank(b));
        return byOrder != 0 ? byOrder : a.compareTo(b);
      });
      return result;
    }

    final allGroups = <String, List<Map<String, Object?>>>{};
    for (final row in rows) {
      final group = (row[dimension.field] ?? '').toString();
      (allGroups[group] ??= []).add(row);
    }
    final allKeys = sortedGroups(allGroups.keys);
    final filter = node.showControls ? _groupedFilters[key] : null;
    final shownRows = filter == null
        ? rows
        : rows
              .where((row) => (row[dimension.field] ?? '').toString() == filter)
              .toList();
    final groups = <String, List<Map<String, Object?>>>{};
    for (final row in shownRows) {
      final group = (row[dimension.field] ?? '').toString();
      (groups[group] ??= []).add(row);
    }
    final groupKeys = sortedGroups(groups.keys);

    final segmented = Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: cardFill,
        borderRadius: BorderRadius.circular(kCardRadius),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          for (var i = 0; i < node.dimensions.length; i++)
            Expanded(
              child: Semantics(
                container: true,
                button: true,
                inMutuallyExclusiveGroup: true,
                selected: i == dimIndex,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (i == dimIndex) return;
                    setState(() {
                      _groupedDimensions[key] = i;
                      _groupedFilters[key] = null;
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: i == dimIndex
                          ? scheme.primary
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(kCardRadius),
                    ),
                    child: Text(
                      node.dimensions[i].label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: i == dimIndex
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: i == dimIndex
                            ? scheme.onPrimary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    Widget chip(String label, String? value) {
      final selected = filter == value;
      final color = selected ? scheme.primary : scheme.onSurfaceVariant;
      return Padding(
        padding: const EdgeInsets.only(right: 7),
        child: Semantics(
          container: true,
          button: true,
          inMutuallyExclusiveGroup: true,
          selected: selected,
          child: GestureDetector(
            onTap: () => setState(() => _groupedFilters[key] = value),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              constraints: const BoxConstraints(minHeight: kChipHeight),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected
                    ? scheme.primary.withValues(alpha: 0.14)
                    : cardFill,
                borderRadius: BorderRadius.circular(kDecorRadius),
                border: Border.all(
                  color: selected ? scheme.primary : scheme.outline,
                ),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: color,
                ),
              ),
            ),
          ),
        ),
      );
    }

    final sections = <Widget>[];
    for (final group in groupKeys) {
      final groupRows = groups[group]!;
      final expandedKey = '$key|$dimIndex|$group';
      final expanded = _groupedExpanded.putIfAbsent(
        expandedKey,
        () => node.initialExpanded.contains(group),
      );
      var sum = 0.0;
      for (final row in groupRows) {
        final value = row[node.sumField];
        sum += value is num
            ? value.toDouble()
            : double.tryParse(value?.toString() ?? '') ?? 0;
      }
      final countText = node.countTemplate
          .replaceAll('{{count}}', groupRows.length.toString())
          .replaceAll('{{group}}', group);
      final sumText = node.sumTemplate
          .replaceAll(
            '{{sum}}',
            _formatGroupSum(
              sum,
              decimals: node.sumDecimals,
              trimZeros: node.sumTrimZeros,
            ),
          )
          .replaceAll('{{count}}', groupRows.length.toString());
      final summaryText = node.summaryTemplate
          ?.replaceAll('{{count}}', groupRows.length.toString())
          .replaceAll('{{group}}', group)
          .replaceAllMapped(
            RegExp(r'\{\{sumOf\.([A-Za-z_][A-Za-z0-9_]{0,63})\}\}'),
            (match) => _formatGroupSum(
              _groupFieldSum(groupRows, match.group(1)!),
              decimals: node.sumDecimals,
              trimZeros: node.sumTrimZeros,
            ),
          )
          .replaceAll(
            '{{sum}}',
            _formatGroupSum(
              sum,
              decimals: node.sumDecimals,
              trimZeros: node.sumTrimZeros,
            ),
          );
      final dotColor = _toneColor(
        context,
        dimension.tones[group] ?? 'neutral',
        text: true,
      );
      sections.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(
            children: [
              Semantics(
                container: true,
                button: true,
                expanded: expanded,
                child: InkWell(
                  borderRadius: BorderRadius.circular(kCardRadius),
                  onTap: () =>
                      setState(() => _groupedExpanded[expandedKey] = !expanded),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: cardFill,
                      borderRadius: BorderRadius.circular(kCardRadius),
                      border: Border.all(color: border),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: dotColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                flex: summaryText == null ? 1 : 3,
                                child: Text(
                                  group,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 7),
                              if (summaryText == null)
                                Text(
                                  countText,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: muted,
                                  ),
                                )
                              else
                                Flexible(
                                  flex: 2,
                                  child: Text(
                                    summaryText,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w500,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (summaryText == null)
                          Text(
                            sumText,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        const SizedBox(width: 3),
                        Icon(
                          expanded
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          size: 18,
                          color: muted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (expanded) ...[
                const SizedBox(height: 6),
                for (final row in groupRows)
                  Padding(
                    padding: const EdgeInsets.only(left: 6, bottom: 5),
                    child: _build(node.item, row),
                  ),
              ],
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (node.showControls) ...[
          segmented,
          if (allKeys.length > 1) ...[
            const SizedBox(height: 9),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              child: Row(
                children: [
                  chip(node.filterAllLabel, null),
                  for (final group in allKeys)
                    chip('$group · ${allGroups[group]!.length}', group),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
        ],
        if (shownRows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Center(child: Text(node.emptyText)),
          )
        else
          ...sections,
      ],
    );
  }

  // 插件没声明 `builtIn` 时不再强行 external：交给用户偏好（默认内置浏览器）。
  // 之前这里写死 external，导致综合页「教务服务」这类入口一律跳出应用，
  // 与设置里「内置浏览器（默认）」的约定相反。
  Future<void> _openActionRowUrl(String rawUrl, {bool builtIn = false}) async {
    final url = rawUrl.trim();
    final uri = Uri.tryParse(url);
    final isTel = uri?.scheme == 'tel';
    if (uri == null ||
        (!isTel && uri.scheme != 'http' && uri.scheme != 'https')) {
      _showActionRowFailure(url, isTel, error: true);
      return;
    }
    var ok = false;
    if (isTel) {
      try {
        ok = await launchUrl(uri, mode: LaunchMode.platformDefault);
      } catch (_) {
        ok = false;
      }
    } else {
      ok = await BrowserLinkLauncher.open(
        context,
        uri,
        target: builtIn ? LinkOpenTarget.builtIn : null,
      );
    }
    if (!ok) _showActionRowFailure(url, isTel, error: false);
  }

  void _showActionRowFailure(String url, bool isTel, {required bool error}) {
    if (!mounted) return;
    final value = isTel && url.startsWith('tel:') ? url.substring(4) : url;
    final text = isTel
        ? (error ? '号码：$value' : '拨号失败，号码：$value')
        : (error ? '链接：$url' : '打不开浏览器，链接：$url');
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Widget _withFixedTextScaling(bool disabled, Widget child) {
    if (!disabled) return child;
    final media = MediaQuery.maybeOf(context);
    if (media == null) return child;
    return MediaQuery(
      data: media.copyWith(textScaler: TextScaler.noScaling),
      child: child,
    );
  }

  Widget _build(
    ViewNode node, [
    Map<String, Object?>? row,
    Map<String, Object?>? data,
  ]) {
    final dataMap = data ?? _renderData;
    if (node is ListViewSpec) {
      final value = dataMap[node.bind];
      final rows = value is List ? value : const [];
      if (rows.isEmpty) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(node.emptyText),
          ),
        );
      }
      return ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: rows.length,
        itemBuilder: (context, index) => _build(
          node.item,
          rows[index] is Map
              ? (rows[index] as Map).cast<String, Object?>()
              : null,
        ),
      );
    }
    if (node is CardSpec) {
      return Card(
        child: ListTile(
          title: Text(_resolve(node.title, row)),
          subtitle: node.subtitle == null
              ? null
              : Text(_resolve(node.subtitle!, row)),
          trailing: node.trailing == null
              ? null
              : Text(_resolve(node.trailing!, row)),
        ),
      );
    }
    if (node is TextSpec) return Text(_resolve(node.value, row));
    if (node is MenuSpec) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (node.title.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                node.title,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          for (final group in node.groups)
            ExpansionTile(
              title: Text(group.title),
              children: [
                for (final item in group.items)
                  ListTile(
                    leading: const Icon(Icons.chevron_right),
                    title: Text(item),
                  ),
              ],
            ),
        ],
      );
    }
    if (node is V2ColumnSpec) {
      return _gapColumn(
        [for (final child in node.children) _build(child, row, dataMap)],
        node.gap,
        align: node.align,
      );
    }
    if (node is V2RowSpec) {
      // flex 为 0 的槽位按内容取自然宽度，不参与剩余空间的等分。
      // 一行里的「折叠标签 + 开关」类控件按比例分宽会被压到
      // 只剩几十 dp，中文标签立刻折成两行；自然宽度能保证
      // 控件按 5.1.1 的紧凑单行排布，主字段吃掉剩余宽度。
      final children = [
        for (var i = 0; i < node.children.length; i++)
          if (node.children[i] is V2IconSpec ||
              (node.children[i] is V2DividerSpec &&
                  (node.children[i] as V2DividerSpec).orientation ==
                      'vertical'))
            _build(node.children[i], row, dataMap)
          else if (i < node.flex.length && node.flex[i] == 0)
            IntrinsicWidth(child: _build(node.children[i], row, dataMap))
          else
            Expanded(
              flex: i < node.flex.length ? node.flex[i] : 1,
              child: _build(node.children[i], row, dataMap),
            ),
      ];
      return _withFixedTextScaling(
        node.disableTextScaling,
        Row(
          mainAxisAlignment: switch (node.mainAxisAlignment) {
            'center' => MainAxisAlignment.center,
            'end' => MainAxisAlignment.end,
            _ => MainAxisAlignment.start,
          },
          crossAxisAlignment: switch (node.alignment) {
            'center' => CrossAxisAlignment.center,
            'end' => CrossAxisAlignment.end,
            _ => CrossAxisAlignment.start,
          },
          children: _withGaps(children, node.gap),
        ),
      );
    }
    if (node is V2PanelSpec) {
      final scheme = Theme.of(context).colorScheme;
      final dark = Theme.of(context).brightness == Brightness.dark;
      final tone = _resolveToneField(node.toneField, node.tone, row);
      final (Color fill, Color border) = switch (tone) {
        // 旧版 warm 是固定暖米色，不跟随主题种子色；用户切到雾蓝后
        // 页面底色与卡片会留下琥珀色，和主题直接冲突。
        // 现在 warm 走主题容器色，弱于 hero 一档，保留「提示卡」层级。
        'warm' => (
          Color.alphaBlend(
            scheme.primaryContainer.withValues(alpha: dark ? 0.75 : 0.85),
            scheme.surface,
          ),
          Color.alphaBlend(
            scheme.primary.withValues(alpha: 0.28),
            scheme.primaryContainer,
          ),
        ),
        'hero' => (
          scheme.primaryContainer,
          Color.alphaBlend(
            scheme.primary.withValues(alpha: 0.35),
            scheme.primaryContainer,
          ),
        ),
        'card' => (
          dark
              ? scheme.surfaceContainerHighest
              : Color.alphaBlend(
                  scheme.onSurface.withValues(alpha: 0.08),
                  scheme.surface,
                ),
          scheme.outline.withValues(alpha: dark ? 0.55 : 0.34),
        ),
        'primary' || 'accent' => (
          scheme.primaryContainer.withValues(alpha: dark ? 0.55 : 0.72),
          scheme.primary.withValues(alpha: 0.35),
        ),
        'success' => (
          const Color(0xFF2E8B57).withValues(alpha: dark ? 0.18 : 0.12),
          const Color(0xFF2E8B57).withValues(alpha: 0.35),
        ),
        'warning' => (
          const Color(0xFFD58A1F).withValues(alpha: dark ? 0.18 : 0.14),
          const Color(0xFFD58A1F).withValues(alpha: 0.4),
        ),
        'danger' => (
          scheme.error.withValues(alpha: 0.12),
          scheme.error.withValues(alpha: 0.35),
        ),
        'neutral' => (
          scheme.surfaceContainerHighest.withValues(alpha: dark ? 0.75 : 0.65),
          scheme.outline.withValues(alpha: 0.25),
        ),
        // 基准口径：`surface`（默认 tone）用不透明的 `surfaceContainer`，
        // 与基准版本一致；旧实现落成 surfaceContainerLowest + 0.92 alpha，
        // 半透明底叠在渐变背景上会发灰、和基准差一档。
        // `card` 仍走上面的 onSurface 8% 混合，不改，避免影响其它插件。
        _ => (scheme.surfaceContainer, scheme.outline.withValues(alpha: 0.22)),
      };
      final gradient = node.gradient
          ? LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: _v2PanelGradient(scheme, dark, tone),
            )
          : null;
      final borderTone = _resolveToneField(node.borderToneField, '', row);
      final borderColor =
          borderTone.isEmpty ||
              borderTone == 'card' ||
              borderTone == 'surface' ||
              borderTone == 'neutral'
          ? border
          : _v2ToneColor(context, borderTone, text: true).withValues(
              // 声明了 borderAlpha 就深浅色一律按声明值走；未声明时沿用
              // 宿主按主题写死的两级（深色 0.45 / 浅色 0.26）。基准「成绩行卡」
              // 的 0.4 是深浅色同一个值，只能靠插件声明拿到。
              alpha: node.borderAlpha ?? (dark ? 0.45 : 0.26),
            );
      // 空内容不渲染空框：子节点全是「未命中分支」这类空占位时，整块面板连同
      // 边框和底色一起不画；否则 partial / success 这类没有正文的状态会留下
      // 一块只有底色、没有任何文字的空白卡。
      final content = <Widget>[];
      for (final child in node.children) {
        final built = _build(child, row, dataMap);
        if (!_isBlankViewWidget(built)) content.add(built);
      }
      if (content.isEmpty) return const SizedBox.shrink();
      return Container(
        padding: EdgeInsets.fromLTRB(
          node.paddingLeft ?? node.padding,
          node.padding,
          // 右侧同理：基准有「左 14 / 右 12」这类不对称内距，未声明时回落 padding。
          node.paddingRight ?? node.padding,
          node.padding,
        ),
        decoration: BoxDecoration(
          color: gradient == null ? fill : null,
          gradient: gradient,
          borderRadius: BorderRadius.circular(_v2DeclaredRadius(node.radius)),
          border: Border.all(color: borderColor),
        ),
        child: _gapColumn(content, node.gap),
      );
    }
    if (node is V2TextSpec) {
      final scheme = Theme.of(context).colorScheme;
      var colorName = node.color;
      final colorField = node.colorField;
      if (colorField != null) {
        final rawValue = row != null && row[colorField] != null
            ? row[colorField]
            : dataMap[colorField];
        final value = (rawValue ?? '').toString().trim();
        if (value.isNotEmpty) colorName = value;
      }
      final color = _toneColor(context, colorName, text: true);
      final size = switch (node.style) {
        'display' => 34.0,
        'headline' => 26.0,
        'title' => 20.0,
        'subtitle' => 16.0,
        'cardTitle' => 13.5,
        'caption' => 12.5,
        'label' => 13.5,
        'meta' => 11.0,
        'tiny' => 10.5,
        'small' => 11.0,
        'bannerTitle' => 12.0,
        'tileTitle' => 12.5,
        'micro' => 9.5,
        _ => 14.0,
      };
      final weight = switch (node.style) {
        'display' || 'headline' || 'title' => FontWeight.w700,
        'subtitle' || 'cardTitle' || 'meta' || 'bannerTitle' => FontWeight.w600,
        'tileTitle' => FontWeight.w500,
        _ => FontWeight.w400,
      };
      return _withFixedTextScaling(
        node.disableTextScaling,
        Text(
          _resolve(node.value, row),
          textAlign: switch (node.align) {
            'center' => TextAlign.center,
            'end' => TextAlign.end,
            _ => TextAlign.start,
          },
          style: TextStyle(
            fontSize: node.fontSize ?? size,
            fontWeight: weight,
            // 声明了 lineHeight 就用声明值（基准 36px 主绩点要 height:1），
            // 未声明仍走各样式原有的固定行高，旧插件渲染不变。
            height:
                node.lineHeight ??
                switch (node.style) {
                  'cardTitle' => 1.35,
                  'tiny' => 1.5,
                  'small' => 1.65,
                  'bannerTitle' => 1.35,
                  'tileTitle' => 1.35,
                  'micro' => 1.35,
                  _ => 1.35,
                },
            letterSpacing: node.letterSpacing,
            fontFeatures: node.tabularFigures
                ? const [FontFeature.tabularFigures()]
                : null,
            color: color == scheme.onSurface ? null : color,
          ),
          maxLines: node.maxLines,
          overflow: node.maxLines == null ? null : TextOverflow.ellipsis,
        ),
      );
    }
    if (node is V2MetricSpec) {
      final scheme = Theme.of(context).colorScheme;
      return _withFixedTextScaling(
        node.disableTextScaling,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _resolve(node.label, row),
              style: TextStyle(
                fontSize: 12.5,
                color: _toneColor(
                  context,
                  'onSurface',
                  text: true,
                ).withValues(alpha: 0.72),
              ),
            ),
            const SizedBox(height: 2),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text(
                    _resolve(node.value, row),
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      height: 1.1,
                      color: _toneColor(context, node.tone, text: true),
                    ),
                  ),
                ),
                if (node.trailing != null)
                  Text(
                    _resolve(node.trailing!, row),
                    style: TextStyle(
                      fontSize: 12,
                      color: _toneColor(context, node.tone, text: true),
                    ),
                  ),
              ],
            ),
            if (node.caption != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  _resolve(node.caption!, row),
                  style: TextStyle(
                    fontSize: 12.5,
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.78),
                  ),
                ),
              ),
          ],
        ),
      );
    }
    if (node is V2WhenSpec) {
      final bool matches;
      if (node.toggleId != null) {
        final value = _toggles[node.toggleId!] ?? false;
        matches = value == node.toggleEquals;
      } else if (node.varName != null) {
        final value = row != null && row[node.varName!] != null
            ? row[node.varName!]
            : dataMap[node.varName!];
        bool equalsExpected(Object? expected) =>
            value == expected ||
            (value != null &&
                expected != null &&
                value.toString() == expected.toString());
        final notExpected = node.varNotEquals;
        matches = notExpected != null
            ? !equalsExpected(notExpected)
            : equalsExpected(node.varEquals);
      } else {
        final selected = _segments['id:${node.segment}'] ?? 0;
        matches = selected == node.equals;
      }
      if (!matches) return const SizedBox.shrink();
      return _gapColumn([
        for (final child in node.children) _build(child, row, dataMap),
      ], node.children.length > 1 ? 12 : 0);
    }
    if (node is V2TagSpec) {
      final label = _resolve(node.label, row).trim();
      if (label.isEmpty) return const SizedBox.shrink();
      var tone = node.tone;
      final toneField = node.toneField;
      if (toneField != null) {
        final raw = row != null && row[toneField] != null
            ? row[toneField]
            : dataMap[toneField];
        final value = (raw ?? '').toString().trim();
        if (value.isNotEmpty) tone = value;
      }
      final fillTone = _toneColor(context, tone);
      final textTone = _toneColor(context, tone, text: true);
      return Align(
        alignment: Alignment.centerLeft,
        widthFactor: 1,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: node.paddingHorizontal,
            vertical: node.paddingVertical,
          ),
          decoration: BoxDecoration(
            color: fillTone.withValues(alpha: node.backgroundAlpha),
            // 插件声明的 tag.radius 按原值生效（缺省 3），下限 0、上限 G20；
            // 曾一律画 kCardRadius，导致声明 4/5 的徽标全部被顶到 20。
            borderRadius: BorderRadius.circular(_v2DeclaredRadius(node.radius)),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: node.fontSize,
              height: 1.3,
              fontWeight: switch (node.fontWeight) {
                'w400' => FontWeight.w400,
                'w500' => FontWeight.w500,
                'w700' => FontWeight.w700,
                _ => FontWeight.w600,
              },
              color: textTone,
            ),
          ),
        ),
      );
    }
    if (node is V2WrapSpec) {
      return Wrap(
        spacing: node.spacing,
        runSpacing: node.runSpacing,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final child in node.children) _build(child, row, dataMap),
        ],
      );
    }
    if (node is V2GroupedCollectionSpec) {
      return _buildGroupedCollection(node);
    }
    if (node is V2CollectionSpec) {
      final view = _collectionView(node, dataMap);
      final key = view.key;
      final queryRaw = view.query;
      final filterIndex = view.filterIndex;
      final rows = view.rows;
      final groupKeys = view.groupKeys;
      final groups = view.groups;
      final statsRow = <String, Object?>{
        'count': view.rows.length,
        'filteredCount': view.rows.length,
        'groups': view.groupKeys.length,
        'query': view.query,
      };
      if (rows.isEmpty && node.hideWhenEmpty) {
        return const SizedBox.shrink();
      }
      final controller = _queryController(key);
      final scheme = Theme.of(context).colorScheme;
      final searchField = SizedBox(
        height: node.searchHeight,
        child: TextField(
          controller: controller,
          style: const TextStyle(fontSize: 13),
          decoration: InputDecoration(
            isDense: true,
            hintText: node.searchHint,
            hintStyle: TextStyle(
              fontSize: 12,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.65),
            ),
            prefixIcon: Icon(
              Icons.search_rounded,
              size: 17,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.65),
            ),
            prefixIconConstraints: const BoxConstraints(minWidth: 34),
            suffixIcon: queryRaw.isEmpty
                ? null
                : IconButton(
                    tooltip: '清空搜索',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 34),
                    icon: Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.65),
                    ),
                    onPressed: () {
                      controller.clear();
                      setState(() {
                        _queries[key] = '';
                        _localVarOverrides[node.searchVar] = '';
                      });
                      _runSeededControlAction(
                        node.searchAction,
                        {node.searchVar: ''},
                        debounceMs: node.debounceMs,
                        debounceKey: key,
                      );
                    },
                  ),
            filled: true,
            fillColor: Color.alphaBlend(
              scheme.onSurface.withValues(alpha: 0.08),
              scheme.surface,
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 6,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(
                _v2DeclaredRadius(node.searchRadius),
              ),
              borderSide: BorderSide(color: scheme.outline),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(
                _v2DeclaredRadius(node.searchRadius),
              ),
              borderSide: BorderSide(color: scheme.outline),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(
                _v2DeclaredRadius(node.searchRadius),
              ),
              borderSide: BorderSide(color: scheme.primary),
            ),
          ),
          onChanged: (value) {
            setState(() {
              _queries[key] = value;
              _localVarOverrides[node.searchVar] = value;
            });
            _runSeededControlAction(
              node.searchAction,
              {node.searchVar: value},
              debounceMs: node.debounceMs,
              debounceKey: key,
            );
          },
        ),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (node.searchHint != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: node.searchTrailing.isEmpty
                  ? searchField
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(child: searchField),
                        for (final child in node.searchTrailing) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            fit: FlexFit.loose,
                            child: _build(child, statsRow),
                          ),
                        ],
                      ],
                    ),
            ),
          if (node.filters.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: const Text('全部'),
                      selected: filterIndex < 0,
                      onSelected: (_) {
                        setState(() {
                          _collectionFilters[key] = -1;
                          if (node.filterVar.isNotEmpty) {
                            _localVarOverrides[node.filterVar] =
                                node.filterAllValue;
                          }
                        });
                        if (node.filterVar.isNotEmpty) {
                          _runSeededControlAction(node.filterAction, {
                            node.filterVar: node.filterAllValue,
                          });
                        }
                      },
                    ),
                    for (var i = 0; i < node.filters.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: ChoiceChip(
                          label: Text(node.filters[i].label),
                          selected: filterIndex == i,
                          onSelected: (_) {
                            final next = filterIndex == i ? -1 : i;
                            setState(() {
                              _collectionFilters[key] = next;
                              if (node.filterVar.isNotEmpty) {
                                _localVarOverrides[node.filterVar] = next < 0
                                    ? node.filterAllValue
                                    : node.filters[i].value;
                              }
                            });
                            if (node.filterVar.isNotEmpty) {
                              _runSeededControlAction(node.filterAction, {
                                node.filterVar: next < 0
                                    ? node.filterAllValue
                                    : node.filters[i].value,
                              });
                            }
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          if (node.sorts.isNotEmpty && !node.hideSortMenu)
            Align(
              alignment: Alignment.centerLeft,
              child: _buildCollectionSortMenu(node),
            ),
          if (node.searchTrailing.isNotEmpty && node.searchHint == null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final child in node.searchTrailing)
                  _build(child, statsRow),
              ],
            ),
          if (node.header.isNotEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final child in node.header) _build(child, statsRow),
              ],
            ),
          if (node.sorts.isNotEmpty ||
              node.header.isNotEmpty ||
              node.searchTrailing.isNotEmpty ||
              node.searchHint != null)
            const SizedBox(height: 6),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: Text(
                  _resolveCollectionEmptyText(node, dataMap)
                      .replaceAll('{{query}}', queryRaw)
                      .replaceAll('{{count}}', rows.length.toString()),
                ),
              ),
            )
          else if (node.groupField != null)
            for (final groupKey in groupKeys) ...[
              _V2CollectionGroupHeader(
                label: groupKey,
                countText: _resolve(node.groupCountTemplate!, {
                  'value': groupKey,
                  'count': groups[groupKey]!.length,
                }),
              ),
              for (final row in groups[groupKey]!)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _build(node.item, row, dataMap),
                ),
              const SizedBox(height: 6),
            ]
          else
            Padding(
              padding: EdgeInsets.fromLTRB(
                node.listPaddingLeft,
                node.listPaddingTop,
                node.listPaddingRight,
                node.listPaddingBottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final row in rows)
                    Padding(
                      padding: EdgeInsets.only(bottom: node.itemBottomPadding),
                      child: _build(node.item, row, dataMap),
                    ),
                ],
              ),
            ),
        ],
      );
    }
    if (node is V2ToggleSpec) {
      final on = node.valueVar.isEmpty
          ? (_toggles[node.id] ?? false)
          : _v2Bool(_renderData[node.valueVar], fallback: false);
      final label = _resolve(
        on ? (node.altLabel ?? node.label) : node.label,
        row,
      );
      void toggle() {
        final next = !on;
        setState(() {
          _toggles[node.id] = next;
          if (node.valueVar.isNotEmpty) {
            _localVarOverrides[node.valueVar] = next;
          }
        });
        if (node.valueVar.isNotEmpty) {
          _runSeededControlAction(node.action, {node.valueVar: next});
        }
      }

      if (node.iconOnly) {
        if (node.icon != null) {
          final scheme = Theme.of(context).colorScheme;
          return Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              onPressed: toggle,
              tooltip: label,
              visualDensity: VisualDensity.compact,
              iconSize: 20,
              color: on ? scheme.error : scheme.onSurfaceVariant,
              icon: Icon(
                _v2IconData(on ? (node.activeIcon ?? node.icon!) : node.icon!),
              ),
            ),
          );
        }
        return Align(
          alignment: Alignment.centerLeft,
          child: IconButton(
            onPressed: toggle,
            tooltip: label,
            visualDensity: VisualDensity.compact,
            iconSize: 20,
            icon: Icon(
              on ? Icons.visibility_off_outlined : Icons.visibility_outlined,
            ),
          ),
        );
      }
      if (node.icon != null) {
        final scheme = Theme.of(context).colorScheme;
        return Align(
          alignment: Alignment.centerLeft,
          child: Tooltip(
            message: label,
            child: InkWell(
              onTap: toggle,
              borderRadius: BorderRadius.circular(kCardRadius),
              child: Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: on
                      ? scheme.error.withValues(alpha: 0.12)
                      : scheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(kCardRadius),
                  border: Border.all(color: on ? scheme.error : scheme.outline),
                ),
                child: Icon(
                  _v2IconData(
                    on ? (node.activeIcon ?? node.icon!) : node.icon!,
                  ),
                  size: 17,
                  color: on ? scheme.error : scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        );
      }
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: toggle,
          icon: Icon(
            on ? Icons.visibility_off_outlined : Icons.visibility_outlined,
            size: 18,
          ),
          label: Text(
            label,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.fade,
          ),
        ),
      );
    }
    if (node is V2DialogSpec) {
      final useAlt =
          node.altLabel != null &&
          node.altWhen != null &&
          (row?.containsKey(node.altWhen!) == true
                  ? row![node.altWhen!]
                  : dataMap[node.altWhen!]) ==
              true;
      final label = _resolve(useAlt ? node.altLabel! : node.label, row);
      final triggerIcon = node.triggerIcon;
      return Align(
        alignment: Alignment.centerLeft,
        // 声明 triggerIcon 时用 OutlinedButton.icon（基准的触发器形态：前置图标
        // + 文案）；未声明时仍是纯文字按钮，布局与既有页面完全一致。
        child: triggerIcon == null
            ? OutlinedButton(
                onPressed: () => _openV2Dialog(node, row),
                child: Text(label),
              )
            : OutlinedButton.icon(
                onPressed: () => _openV2Dialog(node, row),
                icon: Icon(_v2IconData(triggerIcon), size: 17),
                label: Text(label),
              ),
      );
    }
    if (node is V2FormSheetSpec) {
      final scheme = Theme.of(context).colorScheme;
      final label = _resolve(node.label, row);
      var iconName = node.icon;
      if (node.iconField != null) {
        final raw = row != null && row[node.iconField!] != null
            ? row[node.iconField!]
            : dataMap[node.iconField!];
        final value = raw?.toString().trim() ?? '';
        if (value.isNotEmpty) iconName = value;
      }
      void onTap() => _openV2FormSheet(node, row);
      final outlined = node.tone == 'surface' || node.tone == 'neutral';
      if (outlined) {
        final style = OutlinedButton.styleFrom(minimumSize: const Size(0, 44));
        if (iconName == null) {
          return OutlinedButton(
            onPressed: onTap,
            style: style,
            child: Text(label),
          );
        }
        return OutlinedButton.icon(
          onPressed: onTap,
          style: style,
          icon: Icon(_v2IconData(iconName), size: 17),
          label: Text(label),
        );
      }
      final color = _toneColor(context, node.tone, text: true);
      final foreground = node.tone == 'accent' || node.tone == 'primary'
          ? scheme.onPrimary
          : Colors.white;
      final style = FilledButton.styleFrom(
        backgroundColor: color,
        foregroundColor: foreground,
        minimumSize: const Size(0, 44),
      );
      if (iconName == null) {
        return FilledButton(onPressed: onTap, style: style, child: Text(label));
      }
      return FilledButton.icon(
        onPressed: onTap,
        style: style,
        icon: Icon(_v2IconData(iconName), size: 17),
        label: Text(label),
      );
    }
    if (node is V2SheetSpec) {
      if (node.variant == 'row') {
        final scheme = Theme.of(context).colorScheme;
        final muted = scheme.onSurfaceVariant.withValues(alpha: 0.72);
        final subtitle = node.subtitle == null
            ? ''
            : _resolve(node.subtitle!, row);
        return InkWell(
          onTap: () => _openV2Sheet(node),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
            child: Row(
              children: [
                Icon(
                  _v2IconData(node.icon),
                  size: 19,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _resolve(node.label, row),
                        maxLines: node.maxLines,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5, height: 1.3),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          style: TextStyle(fontSize: 10.5, color: muted),
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(_v2IconData(node.trailingIcon), size: 18, color: muted),
              ],
            ),
          ),
        );
      }
      return Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton(
          onPressed: () => _openV2Sheet(node),
          child: Text(_resolve(node.label, row)),
        ),
      );
    }
    if (node is V2ActionRowSpec) {
      final scheme = Theme.of(context).colorScheme;
      final muted = scheme.onSurfaceVariant.withValues(alpha: 0.72);
      final label = _resolve(node.label, row);
      final subtitle = node.subtitle == null
          ? ''
          : _resolve(node.subtitle!, row);
      final badge = node.badge == null ? '' : _resolve(node.badge!, row);
      final trailingText = node.trailingText == null
          ? ''
          : _resolve(node.trailingText!, row);
      final iconColor = node.iconTone == 'neutral'
          ? scheme.onSurfaceVariant
          : _toneColor(context, node.iconTone, text: true);
      final trailingColor = _toneColor(context, node.trailingTone, text: true);
      void onTap() {
        final rawUrl = node.url == null ? '' : _resolve(node.url!, row).trim();
        if (rawUrl.isNotEmpty) {
          _openActionRowUrl(rawUrl, builtIn: node.target == 'builtIn');
          return;
        }
        if (node.action.isNotEmpty) _dispatchAction(node.action);
      }

      return _withTooltip(
        node.tooltip,
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
            child: Row(
              children: [
                Icon(_v2IconData(node.icon), size: 19, color: iconColor),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                height: 1.35,
                              ),
                            ),
                          ),
                          if (badge.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            _V2InlineBadge(
                              label: badge,
                              color: _toneColor(
                                context,
                                node.badgeTone,
                                text: true,
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: TextStyle(fontSize: 10.5, color: muted),
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailingText.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Text(
                    trailingText,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: trailingColor,
                    ),
                  ),
                ],
                if (node.trailingIcon != null) ...[
                  const SizedBox(width: 6),
                  Icon(
                    _v2IconData(node.trailingIcon!),
                    size: node.trailingIcon == 'openInNew' ? 15 : 18,
                    color: muted.withValues(
                      alpha: node.trailingIcon == 'openInNew' ? 0.6 : 0.72,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }
    if (node is V2SwitchRowSpec) {
      final scheme = Theme.of(context).colorScheme;
      final muted = scheme.onSurfaceVariant.withValues(alpha: 0.72);
      final label = _resolve(node.label, row);
      final subtitle = node.subtitle == null
          ? ''
          : _resolve(node.subtitle!, row);
      final badge = node.badge == null ? '' : _resolve(node.badge!, row);
      final value = node.valueField == null
          ? node.value
          : _resolveBoolField(node.valueField, row, fallback: node.value);
      final enabled =
          node.enabled &&
          _resolveBoolField(node.enabledField, row, fallback: true);
      final iconTone = _resolveToneField(
        node.iconToneField,
        node.iconTone,
        row,
      );
      final badgeTone = _resolveToneField(
        node.badgeToneField,
        node.badgeTone,
        row,
      );
      final iconColor = _toneColor(context, iconTone, text: true);
      final badgeColor = _toneColor(context, badgeTone, text: true);
      var iconName = node.icon;
      if (node.iconField != null) {
        final raw = row != null && row[node.iconField!] != null
            ? row[node.iconField!]
            : dataMap[node.iconField!];
        final value = raw?.toString().trim() ?? '';
        if (value.isNotEmpty) iconName = value;
      }
      final canAct =
          node.action.isNotEmpty &&
          (_hasActionHandler || widget.onSeededAction != null);
      void onChanged(bool next) {
        final seed = <String, Object?>{
          for (final entry in node.seed.entries)
            entry.key: row != null && row[entry.value] != null
                ? row[entry.value]
                : dataMap[entry.value],
          node.valueKey: next,
        };
        final seeded = widget.onSeededAction;
        if (seeded != null) {
          unawaited(seeded(node.action, seed));
        } else {
          _dispatchAction(node.action);
        }
      }

      return Row(
        children: [
          if (iconName != null) ...[
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(kCardRadius),
                border: Border.all(color: iconColor.withValues(alpha: 0.28)),
              ),
              alignment: Alignment.center,
              child: Icon(_v2IconData(iconName), size: 18, color: iconColor),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 7,
                  runSpacing: 3,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                      ),
                    ),
                    if (badge.isNotEmpty)
                      _V2InlineBadge(label: badge, color: badgeColor),
                  ],
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.5, color: muted),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Switch.adaptive(
            value: value,
            onChanged: enabled && canAct ? onChanged : null,
          ),
        ],
      );
    }
    if (node is V2ChipsSpec) {
      final color = _toneColor(context, node.tone, text: true);
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final item in node.items)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              constraints: const BoxConstraints(minHeight: kChipHeight),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.10),
                // 刻意不接声明圆角：chips 节点在协议里没有 radius 字段
                // （解析期 `_keys` 只接受 type/items/tone，多写即 VIEW_INVALID），
                // 底板统一恒为 kDecorRadius(10)。它是 40 高的装饰件，套 G20
                // 会被压成药丸。要自定义圆角请用 `tag.radius`/`tap.radius`/
                // `panel.radius`（解析期 0..32，渲染期钳到 G20），
                // 不要在这里加隐式兜底。
                borderRadius: BorderRadius.circular(kDecorRadius),
                border: Border.all(color: color.withValues(alpha: 0.28)),
              ),
              child: Text(
                item,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ),
        ],
      );
    }
    if (node is V2LinkSpec) {
      if (node.variant == 'card') {
        final scheme = Theme.of(context).colorScheme;
        final accent = _toneColor(context, node.tone, text: true);
        return InkWell(
          borderRadius: BorderRadius.circular(kCardRadius),
          onTap: () => _openLink(
            _resolve(node.url, row),
            reportFailure: node.reportFailure,
            builtIn: node.target == 'builtIn',
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(kCardRadius),
              border: Border.all(color: accent.withValues(alpha: 0.30)),
            ),
            child: Row(
              children: [
                Icon(_v2IconData(node.icon), size: 18, color: accent),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _resolve(node.label, row),
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: accent,
                        ),
                      ),
                      if (node.subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          _resolve(node.subtitle!, row),
                          style: TextStyle(
                            fontSize: 10,
                            color: scheme.onSurfaceVariant.withValues(
                              alpha: 0.65,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(
                  Icons.open_in_new_rounded,
                  size: 16,
                  color: accent.withValues(alpha: 0.7),
                ),
              ],
            ),
          ),
        );
      }
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => _openLink(
            _resolve(node.url, row),
            reportFailure: node.reportFailure,
            builtIn: node.target == 'builtIn',
          ),
          icon: const Icon(Icons.open_in_new_rounded, size: 16),
          label: Text(_resolve(node.label, row)),
        ),
      );
    }
    if (node is V2IconSpec) {
      final color = _toneColor(context, node.tone, text: true);
      final icon = Icon(_v2IconData(node.name), size: node.size, color: color);
      if (!node.boxed) return icon;
      return Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(kCardRadius),
          border: Border.all(color: color.withValues(alpha: 0.28)),
        ),
        alignment: Alignment.center,
        child: icon,
      );
    }
    if (node is V2ParagraphsSpec) {
      final scheme = Theme.of(context).colorScheme;
      final raw = dataMap[node.bind];
      final items = raw is List
          ? raw.whereType<Map>().map((e) => e.cast<String, Object?>()).toList()
          : <Map<String, Object?>>[];
      if (items.isEmpty) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Center(child: Text(node.emptyText)),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final item in items)
            if ((item['title'] ?? '').toString().trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 18, 2, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 3,
                          height: 13,
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            borderRadius: BorderRadius.circular(kCardRadius),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            item['title'].toString(),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if ((item['text'] ?? '').toString().trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        item['text'].toString(),
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.75,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 0, 2, 10),
                child: Text(
                  (item['text'] ?? '').toString(),
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.75,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
        ],
      );
    }
    if (node is V2CalendarSpec) {
      final rawMarks = node.marks.isEmpty ? null : dataMap[node.marks];
      final marks = <Map<String, Object?>>[
        if (rawMarks is List)
          for (final item in rawMarks)
            if (item is Map)
              {
                for (final entry in item.entries)
                  entry.key.toString(): entry.value,
              },
      ];
      return _V2CalendarView(
        key: ValueKey('calendar-${node.id}'),
        month: _resolve(node.month, row),
        marks: marks,
        markLabels: node.markLabels,
      );
    }
    if (node is V2BarsSpec) {
      final scheme = Theme.of(context).colorScheme;
      final values = <double>[
        for (final item in node.items)
          double.tryParse(_resolve(item.value, row)) ?? 0.0,
      ];
      var autoMax = 0.0;
      for (final value in values) {
        if (value > autoMax) autoMax = value;
      }
      if (autoMax <= 0) autoMax = 1;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < node.items.length; index++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  SizedBox(
                    width: 92,
                    child: Text(
                      _resolve(node.items[index].label, row),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Stack(
                      children: [
                        Container(
                          height: 8,
                          decoration: BoxDecoration(
                            color: scheme.onSurface.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(kCardRadius),
                          ),
                        ),
                        FractionallySizedBox(
                          widthFactor: _barRatio(
                            values[index],
                            node.items[index].max == null
                                ? autoMax
                                : double.tryParse(
                                        _resolve(node.items[index].max!, row),
                                      ) ??
                                      autoMax,
                          ),
                          child: Container(
                            height: 8,
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              borderRadius: BorderRadius.circular(kCardRadius),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 28,
                    child: Text(
                      _resolve(node.items[index].value, row),
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    }
    if (node is V2ProgressSpec) {
      final color = _toneColor(context, node.tone, text: true);
      final scheme = Theme.of(context).colorScheme;
      final raw = node.valueRef == null
          ? node.value
          : double.tryParse(_resolve(node.valueRef!, row)) ?? node.value;
      final progressValue = raw.clamp(0.0, 1.0).toDouble();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (node.label != null || node.trailing != null)
            Row(
              children: [
                if (node.label != null)
                  Expanded(
                    child: Text(
                      _resolve(node.label!, row),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                    ),
                  ),
                if (node.trailing != null)
                  Text(
                    _resolve(node.trailing!, row),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
              ],
            ),
          if (node.label != null || node.trailing != null)
            const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(
              node.height == 8 ? 6 : node.height / 2,
            ),
            child: LinearProgressIndicator(
              value: progressValue,
              minHeight: node.height,
              backgroundColor: scheme.onSurface.withValues(alpha: 0.10),
              color: color,
            ),
          ),
        ],
      );
    }
    if (node is V2SegmentBarSpec) {
      final scheme = Theme.of(context).colorScheme;
      final flexes = <int>[];
      var totalFlex = 0;
      for (final item in node.items) {
        final raw = double.tryParse(_resolve(item.value, row).trim()) ?? 0.0;
        final safe = raw.isFinite ? raw.clamp(0.0, 1.0) : 0.0;
        // 原来是 *10 取整，段宽只有 10% 一档：学分进度那种 56.5/24.1/12.0/7.4
        // 的比例会被渲成 60/20/10/10，看着和旁边的图例数字对不上。改成 *1000 后
        // 分辨率是 0.1%，8 段最多 8000 flex，不会有溢出风险。
        final flex = (safe * 1000).round();
        flexes.add(flex);
        totalFlex += flex;
      }
      final radius = BorderRadius.circular(node.height / 2);
      // 段色：声明 alpha 时取 tone 的透明变体（基准四段进度条用 0.2 表示
      // 「未得」段，v5.1.1 `credit_page.dart:582-590`）；未声明时保持原色不变。
      Color segmentColor(int index) {
        final base = _toneColor(context, node.items[index].tone, text: false);
        final alpha = node.items[index].alpha;
        return alpha == null ? base : base.withValues(alpha: alpha);
      }

      final Widget track;
      if (totalFlex <= 0) {
        track = Container(
          key: const ValueKey('segmentBar-empty'),
          height: node.height,
          decoration: BoxDecoration(
            color: scheme.onSurface.withValues(alpha: 0.10),
            borderRadius: radius,
          ),
        );
      } else {
        track = ClipRRect(
          borderRadius: radius,
          child: Row(
            children: [
              for (var index = 0; index < node.items.length; index++)
                if (flexes[index] > 0)
                  Expanded(
                    flex: flexes[index],
                    child: Container(
                      key: ValueKey('segmentBar-$index'),
                      height: node.height,
                      color: segmentColor(index),
                    ),
                  ),
            ],
          ),
        );
      }
      if (node.label == null && node.trailing == null) return track;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (node.label != null)
                Expanded(
                  child: Text(
                    _resolve(node.label!, row),
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              if (node.trailing != null)
                Text(
                  _resolve(node.trailing!, row),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          track,
        ],
      );
    }
    if (node is V2BadgeSpec) {
      final tone = _resolveToneField(node.toneField, node.tone, row);
      final color = _toneColor(context, tone, text: true);
      return Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(kCardRadius),
            border: Border.all(color: color.withValues(alpha: 0.28)),
          ),
          child: Text(
            _resolve(node.label, row),
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      );
    }
    if (node is V2DividerSpec) {
      final color = _dividerColor(context, node, row);
      if (node.orientation == 'vertical') {
        return SizedBox(
          width: node.thickness,
          height: node.height,
          child: ColoredBox(color: color),
        );
      }
      return Divider(
        height: node.height ?? node.thickness,
        thickness: node.thickness,
        indent: node.indent,
        endIndent: node.endIndent,
        color: color,
      );
    }
    if (node is V2SpacerSpec) return SizedBox(height: node.height);
    if (node is V2PaddingSpec) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          node.left,
          node.top,
          node.right,
          node.bottom,
        ),
        child: _gapColumn([
          for (final child in node.children) _build(child, row, dataMap),
        ], 0),
      );
    }
    if (node is V2CollapsibleSpec) {
      final expanded = _expanded[node] ?? node.initiallyExpanded;
      final scheme = Theme.of(context).colorScheme;
      final dark = Theme.of(context).brightness == Brightness.dark;
      final countNode = _collectionForCount(
        node.collectionSortFor.isNotEmpty ? widget.definition.root : node,
        node.collectionSortFor.isNotEmpty
            ? node.collectionSortFor
            : node.countFrom,
      );
      final countView = countNode == null
          ? null
          : _collectionView(countNode, _renderData);
      final scope = countView == null
          ? row
          : <String, Object?>{
              ...?row,
              'count': countView.rows.length,
              'filteredCount': countView.rows.length,
              'groups': countView.groupKeys.length,
              'query': countView.query,
            };
      if (node.flat) {
        return Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _expanded[node] = !expanded),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                _resolve(node.title, scope),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (node.subtitle != null) ...[
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  _resolve(node.subtitle!, scope),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: scheme.onSurfaceVariant.withValues(
                                      alpha: 0.85,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(width: 4),
                            Icon(
                              expanded
                                  ? Icons.expand_less_rounded
                                  : Icons.expand_more_rounded,
                              size: 18,
                              color: scheme.onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (countNode != null && countNode.sorts.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    _buildCollectionSortMenu(countNode),
                  ],
                ],
              ),
              if (expanded)
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 4),
                  child: _gapColumn([
                    for (final child in node.children)
                      _build(child, row, dataMap),
                  ], 8),
                ),
            ],
          ),
        );
      }
      // 折叠卡片与标题热区共用同一圆角：声明值按原值生效，
      // 缺省回落 kCardRadius（与声明该字段之前的硬编码一致）。
      final collapsedRadius = _v2DeclaredRadius(node.radius);
      return Container(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLowest.withValues(
            alpha: dark ? 0.82 : 0.92,
          ),
          borderRadius: BorderRadius.circular(collapsedRadius),
          border: Border.all(color: scheme.outline.withValues(alpha: 0.24)),
        ),
        child: Column(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(collapsedRadius),
              onTap: () => setState(() => _expanded[node] = !expanded),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 15, 14, 15),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _resolve(node.title, scope),
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (node.subtitle != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(
                                _resolve(node.subtitle!, scope),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: scheme.onSurfaceVariant.withValues(
                                    alpha: 0.8,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Icon(
                      expanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
            if (expanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: _gapColumn([
                  for (final child in node.children)
                    _build(child, row, dataMap),
                ], 12),
              ),
          ],
        ),
      );
    }
    if (node is V2SegmentedSpec) {
      final key = _segmentKey(node);
      final selected = (_segments[key] ?? node.selected).clamp(
        0,
        node.options.length - 1,
      );
      final scheme = Theme.of(context).colorScheme;
      final active = scheme.primary;
      final segmentedCard = Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.75),
          borderRadius: BorderRadius.circular(kCardRadius),
          border: Border.all(color: scheme.outline.withValues(alpha: 0.24)),
        ),
        child: Row(
          children: [
            for (var i = 0; i < node.options.length; i++)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _segments[key] = i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected == i ? active : Colors.transparent,
                      borderRadius: BorderRadius.circular(kCardRadius),
                    ),
                    child: Text(
                      node.options[i],
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: selected == i
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: selected == i
                            ? scheme.onPrimary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
      if (node.topInset <= 0) return segmentedCard;
      return Padding(
        padding: EdgeInsets.only(top: topBarInset(context) + node.topInset),
        child: segmentedCard,
      );
    }
    if (node is V2ManageSpec) {
      return Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          onPressed: () => _openManage(node),
          icon: const Icon(Icons.tune_rounded, size: 17),
          label: Text(node.label),
        ),
      );
    }
    if (node is V2ManagedSectionsSpec) {
      final defaultIds = [for (final item in node.items) item.id];
      final ordered = _v2VisibleSectionOrder(
        defaultIds,
        dataMap[node.orderField],
        dataMap[node.pinnedField],
      );
      final hidden = _v2StringList(dataMap[node.hiddenField]).toSet();
      final byId = {for (final item in node.items) item.id: item};
      final visible = <Widget>[];
      for (final id in ordered) {
        if (hidden.contains(id)) continue;
        final section = byId[id];
        if (section == null) continue;
        final children = <Widget>[
          for (final child in section.children) _build(child, row, dataMap),
        ];
        visible.add(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _V2ManagedSectionHeader(title: section.title, icon: section.icon),
              if (children.isNotEmpty) _gapColumn(children, 12),
            ],
          ),
        );
      }
      return _gapColumn(visible, 8);
    }
    if (node is V2SelectSpec) {
      final options = <({String value, String label})>[];
      final rawOptions = dataMap[node.bind];
      if (node.options.isNotEmpty) {
        for (final option in node.options) {
          options.add((value: option, label: option));
        }
      } else if (rawOptions is List) {
        for (final raw in rawOptions) {
          if (raw is! Map) continue;
          final value = raw[node.valueField]?.toString() ?? '';
          final label = raw[node.labelField]?.toString() ?? '';
          if (label.isEmpty) continue;
          options.add((value: value, label: label));
        }
      }
      final rawSelected = (dataMap[node.selected] ?? '').toString();
      final selected = options.any((option) => option.value == rawSelected)
          ? rawSelected
          : options.isEmpty
          ? ''
          : options.first.value;
      final seeded = widget.onSeededAction;
      void onSelected(String? value) {
        if (value == null) return;
        setState(() => _localVarOverrides[node.seedField] = value);
        if (node.action.isNotEmpty && seeded != null) {
          void invoke() {
            if (!mounted) return;
            seeded(node.action, {node.seedField: value});
          }

          if (node.debounceMs > 0) {
            final timerKey = 'select:${node.seedField}';
            _controlDebounceTimers.remove(timerKey)?.cancel();
            _controlDebounceTimers[timerKey] = Timer(
              Duration(milliseconds: node.debounceMs),
              invoke,
            );
          } else {
            invoke();
          }
        } else if (node.action.isNotEmpty && _hasActionHandler) {
          _dispatchAction(node.action);
        }
      }

      // select 的形态参数（tooltip / 圆角 / 菜单偏移 / 勾选加粗）在紧凑与
      // 输入框两种形态下共用，这里统一算一次再各自套用。
      final scheme = Theme.of(context).colorScheme;
      final menuRadius = _v2DeclaredRadius(node.menuRadius);
      final menuOffset = Offset(node.menuOffsetX ?? 0, node.menuOffsetY ?? 0);

      // 本 SDK fork 的 DropdownButton 没有 offset 参数（菜单只能贴着触发器），
      // 而基准要「菜单落在触发器下方 44」（Offset(0,44)）。所以只在声明了
      // menuOffsetX/Y 时改走带 offset/shape 的 PopupMenuButton；未声明仍走
      // 原 DropdownButton，既有插件与既有断言的渲染路径完全不变。
      final hasMenuOffset =
          node.menuOffsetX != null || node.menuOffsetY != null;
      final selectedLabel = options.isEmpty
          ? ''
          : options
                .firstWhere(
                  (option) => option.value == selected,
                  orElse: () => options.first,
                )
                .label;

      Widget menuItem(String value, String label) {
        if (!node.checkBold) {
          return Text(label, maxLines: 1, overflow: TextOverflow.ellipsis);
        }
        final picked = value == selected;
        return Row(
          children: [
            Icon(
              Icons.check_rounded,
              size: 16,
              // 未选中项留同宽透明位，避免勾选出现时整列文案左右跳。
              color: picked ? scheme.primary : Colors.transparent,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: picked ? FontWeight.w600 : FontWeight.w400,
                  color: picked ? scheme.primary : null,
                ),
              ),
            ),
          ],
        );
      }

      if (node.compact) {
        final active =
            node.label != null &&
            node.label!.isNotEmpty &&
            rawSelected.isNotEmpty &&
            rawSelected != '全部' &&
            rawSelected != '全部修读记录';
        final trigger = Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: 34,
              maxHeight: 40,
              maxWidth: node.maxWidth ?? (node.icon != null ? 188 : 118),
            ),
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: node.icon != null ? 11 : 9,
                vertical: 3,
              ),
              decoration: BoxDecoration(
                color: node.icon != null
                    ? scheme.surfaceContainer
                    : (active
                          ? scheme.primary.withValues(alpha: 0.12)
                          : scheme.surfaceContainerLowest),
                borderRadius: BorderRadius.circular(
                  // 外层分段容器圆角 G20、内距 3 → 内块取同心角。
                  // 声明 triggerRadius 时按上限 G20 钳制后生效（基准 11）。
                  node.triggerRadius == null
                      ? concentricRadius(3)
                      : _v2DeclaredRadius(node.triggerRadius),
                ),
                border: Border.all(
                  color: active
                      ? scheme.primary.withValues(alpha: 0.45)
                      : scheme.outline,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (node.icon != null) ...[
                    Icon(
                      _v2IconData(node.icon!),
                      size: 15,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: hasMenuOffset
                        ? PopupMenuButton<String>(
                            offset: menuOffset,
                            padding: EdgeInsets.zero,
                            // tooltip 由外层统一包，避免与胶囊级提示叠成两层。
                            tooltip: '',
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(menuRadius),
                            ),
                            itemBuilder: (menuContext) => [
                              for (final option in options)
                                PopupMenuItem<String>(
                                  key: ValueKey<String>(
                                    'v2-select-menu-item-${option.value}',
                                  ),
                                  value: option.value,
                                  child: menuItem(option.value, option.label),
                                ),
                            ],
                            onSelected: onSelected,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    selectedLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: node.icon != null ? 13 : 12,
                                      fontWeight: FontWeight.w600,
                                      color: node.icon != null
                                          ? scheme.onSurface
                                          : (active
                                                ? scheme.primary
                                                : scheme.onSurfaceVariant),
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.arrow_drop_down_rounded,
                                  size: 18,
                                  color: active
                                      ? scheme.primary
                                      : scheme.onSurfaceVariant,
                                ),
                              ],
                            ),
                          )
                        : DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: options.isEmpty ? null : selected,
                              isDense: true,
                              isExpanded: true,
                              // 菜单宽度默认等于按钮宽，学期胶囊在紧凑行里会把菜单项也挤成省略。
                              menuWidth: 272,
                              borderRadius: BorderRadius.circular(menuRadius),
                              icon: Icon(
                                Icons.arrow_drop_down_rounded,
                                size: 18,
                                color: active
                                    ? scheme.primary
                                    : scheme.onSurfaceVariant,
                              ),
                              items: [
                                for (final option in options)
                                  DropdownMenuItem<String>(
                                    value: option.value,
                                    child: menuItem(option.value, option.label),
                                  ),
                              ],
                              selectedItemBuilder: (context) => [
                                for (final option in options)
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      option.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: node.icon != null ? 13 : 12,
                                        fontWeight: FontWeight.w600,
                                        color: node.icon != null
                                            ? scheme.onSurface
                                            : (active
                                                  ? scheme.primary
                                                  : scheme.onSurfaceVariant),
                                      ),
                                    ),
                                  ),
                              ],
                              onChanged: onSelected,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        );
        // tooltip 包住整个触发胶囊：长按/hover 提示「切换学期」这类语义。
        return node.tooltip == null
            ? trigger
            : Tooltip(message: node.tooltip!, child: trigger);
      }
      final field = InputDecorator(
        decoration: InputDecoration(
          // 声明 tooltip 后 label 只作提示文案，不再渲染成输入框浮动标签。
          labelText: node.tooltip == null ? node.label : null,
          border: OutlineInputBorder(
            borderRadius: node.triggerRadius == null
                ? const BorderRadius.all(Radius.circular(4))
                : BorderRadius.circular(_v2DeclaredRadius(node.triggerRadius)),
          ),
          isDense: true,
          contentPadding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
        ),
        child: hasMenuOffset
            ? PopupMenuButton<String>(
                offset: menuOffset,
                padding: EdgeInsets.zero,
                tooltip: '',
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(menuRadius),
                ),
                itemBuilder: (menuContext) => [
                  for (final option in options)
                    PopupMenuItem<String>(
                      key: ValueKey<String>(
                        'v2-select-menu-item-${option.value}',
                      ),
                      value: option.value,
                      child: menuItem(option.value, option.label),
                    ),
                ],
                onSelected: onSelected,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        selectedLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Icon(Icons.arrow_drop_down_rounded, size: 20),
                  ],
                ),
              )
            : DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: options.isEmpty ? null : selected,
                  isExpanded: true,
                  borderRadius: BorderRadius.circular(menuRadius),
                  items: [
                    for (final option in options)
                      DropdownMenuItem(
                        value: option.value,
                        child: menuItem(option.value, option.label),
                      ),
                  ],
                  // 勾选加粗只作用于展开菜单；闭合态保持原样纯文案，不把勾带进按钮。
                  selectedItemBuilder: node.checkBold
                      ? (context) => [
                          for (final option in options)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                option.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ]
                      : null,
                  onChanged: options.isEmpty
                      ? null
                      : (value) {
                          if (value == null) return;
                          setState(
                            () => _localVarOverrides[node.seedField] = value,
                          );
                          if (node.action.isNotEmpty && seeded != null) {
                            void invoke() {
                              if (!mounted) return;
                              seeded(node.action, {node.seedField: value});
                            }

                            if (node.debounceMs > 0) {
                              final timerKey = 'select:${node.seedField}';
                              _controlDebounceTimers.remove(timerKey)?.cancel();
                              _controlDebounceTimers[timerKey] = Timer(
                                Duration(milliseconds: node.debounceMs),
                                invoke,
                              );
                            } else {
                              invoke();
                            }
                          } else if (node.action.isNotEmpty &&
                              _hasActionHandler) {
                            _dispatchAction(node.action);
                          }
                        },
                ),
              ),
      );
      final triggerField = node.tooltip == null
          ? field
          : Tooltip(message: node.tooltip!, child: field);
      if (node.maxWidth == null) return triggerField;
      return Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: node.maxWidth!),
          child: triggerField,
        ),
      );
    }
    if (node is V2TapSpec) {
      final seeded = widget.onSeededAction;
      final onTap = seeded != null
          ? () {
              final seedValues = <String, Object?>{
                for (final entry in node.seed.entries)
                  entry.key: (row != null && row[entry.value] != null)
                      ? row[entry.value]
                      : dataMap[entry.value],
              };
              seeded(node.action, seedValues);
            }
          : !_hasActionHandler
          ? null
          : () => _dispatchAction(node.action);
      return InkWell(
        // tap.radius 缺省 0（直角热区）；声明值走统一口径：下限 0、上限 G20。
        borderRadius: BorderRadius.circular(_v2DeclaredRadius(node.radius)),
        onTap: onTap,
        child: _gapColumn([
          for (final child in node.children) _build(child, row, dataMap),
        ], 0),
      );
    }
    if (node is V2ButtonSpec) {
      final seeded = widget.onSeededAction;
      final canSeed = node.seed.isNotEmpty && seeded != null;
      final loading =
          node.loading ||
          _resolveBoolField(node.loadingField, row, fallback: false);
      final enabled =
          node.enabled &&
          _resolveBoolField(node.enabledField, row, fallback: true) &&
          !_resolveBoolField(node.disabledField, row, fallback: false) &&
          !loading &&
          node.action.isNotEmpty &&
          (_hasActionHandler || seeded != null);
      final scheme = Theme.of(context).colorScheme;
      final color = _toneColor(context, node.tone, text: true);
      final outlined = node.tone == 'surface' || node.tone == 'neutral';
      final foreground = node.tone == 'accent' || node.tone == 'primary'
          ? scheme.onPrimary
          : Colors.white;
      final label = _resolve(node.label, row);
      final leading = loading
          ? SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: outlined ? scheme.onSurfaceVariant : foreground,
              ),
            )
          : node.icon == null
          ? null
          : Icon(_v2IconData(node.icon!), size: 17);
      final onTap = !enabled
          ? null
          : canSeed
          ? () {
              final seedValues = <String, Object?>{
                for (final entry in node.seed.entries)
                  entry.key: (row != null && row[entry.value] != null)
                      ? row[entry.value]
                      : dataMap[entry.value],
              };
              seeded(node.action, seedValues);
            }
          : () {
              if (_hasActionHandler) {
                _dispatchAction(node.action);
              } else {
                seeded?.call(node.action, const {});
              }
            };
      final minimumSize = node.height == null ? null : Size(0, node.height!);
      if (outlined) {
        final style = OutlinedButton.styleFrom(minimumSize: minimumSize);
        if (leading == null) {
          return _withTooltip(
            node.tooltip,
            OutlinedButton(onPressed: onTap, style: style, child: Text(label)),
          );
        }
        return _withTooltip(
          node.tooltip,
          OutlinedButton.icon(
            onPressed: onTap,
            style: style,
            icon: leading,
            label: Text(label),
          ),
        );
      }
      final style = FilledButton.styleFrom(
        backgroundColor: color,
        foregroundColor: foreground,
        minimumSize: minimumSize,
      );
      if (leading == null) {
        return _withTooltip(
          node.tooltip,
          FilledButton(onPressed: onTap, style: style, child: Text(label)),
        );
      }
      return _withTooltip(
        node.tooltip,
        FilledButton.icon(
          onPressed: onTap,
          style: style,
          icon: leading,
          label: Text(label),
        ),
      );
    }
    throw StateError('Unsupported view node');
  }

  Color _toneColor(BuildContext context, String tone, {bool text = false}) {
    return _v2ToneColor(context, tone, text: text);
  }

  /// 可选的按钮/行提示：未声明时原样返回子树，渲染树与声明前一致；
  /// 声明后由 Flutter 在移动端按长按、桌面端按 hover 显示。
  Widget _withTooltip(String? message, Widget child) =>
      message == null ? child : Tooltip(message: message, child: child);

  Color _dividerColor(
    BuildContext context,
    V2DividerSpec node,
    Map<String, Object?>? row,
  ) {
    final outline = Theme.of(context).colorScheme.outline;
    final tone = _resolveToneField(node.toneField, node.tone ?? '', row);
    final alpha = node.alpha;
    if (tone.isEmpty) {
      return outline.withValues(alpha: alpha ?? 0.35);
    }
    final base = _toneColor(context, tone);
    return alpha == null ? base : base.withValues(alpha: alpha);
  }

  /// 节点是否渲染成零尺寸占位：未命中的 `when`、被过滤掉的空分支以及内容全空的
  /// panel 都用 [SizedBox.shrink] 表示「这里什么都没有」，布局时一律当空内容处理。
  bool _isBlankViewWidget(Widget widget) =>
      widget is SizedBox &&
      widget.width == 0 &&
      widget.height == 0 &&
      widget.child == null;

  Widget _gapColumn(
    List<Widget> children,
    double gap, {
    String align = 'stretch',
  }) {
    // 空内容不占位：未命中的 `when`（以及内容全空的 panel）返回零尺寸占位，
    // 它们既不画也不吃间隙。此前每个空分支仍会领到一份 `gap`，卡片正文全空
    // 时（例如数据源卡的 partial 状态）就攒出一段没有任何节点的空白。
    final visible = <Widget>[
      for (final child in children)
        if (!_isBlankViewWidget(child)) child,
    ];
    if (visible.isEmpty) return const SizedBox.shrink();
    final out = <Widget>[];
    for (var i = 0; i < visible.length; i++) {
      if (i > 0) out.add(SizedBox(height: gap));
      out.add(
        align == 'stretch'
            ? visible[i]
            : Align(
                alignment: switch (align) {
                  'start' => Alignment.centerLeft,
                  'center' => Alignment.center,
                  'end' => Alignment.centerRight,
                  _ => Alignment.center,
                },
                child: visible[i],
              ),
      );
    }
    return Column(
      crossAxisAlignment: switch (align) {
        'start' => CrossAxisAlignment.start,
        'center' => CrossAxisAlignment.center,
        'end' => CrossAxisAlignment.end,
        _ => CrossAxisAlignment.stretch,
      },
      mainAxisSize: MainAxisSize.min,
      children: out,
    );
  }

  List<Widget> _withGaps(List<Widget> children, double gap) {
    final out = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) out.add(SizedBox(width: gap));
      out.add(children[i]);
    }
    return out;
  }
}

bool _v2Bool(Object? raw, {bool fallback = false}) {
  if (raw is bool) return raw;
  if (raw is num) return raw != 0;
  if (raw is String) {
    final value = raw.trim().toLowerCase();
    if (value == 'true' || value == '1') return true;
    if (value == 'false' || value == '0' || value.isEmpty) return false;
  }
  return fallback;
}

const Set<String> _v2ValidTones = {
  'surface',
  'card',
  'warm',
  'hero',
  'heroSecondary',
  'heroTertiary',
  'primary',
  'accent',
  'success',
  'warning',
  'danger',
  'neutral',
  'muted',
};

/// 声明式页滚动内容的最大行宽。
///
/// 手机竖屏可用宽度都小于它，限宽不生效；平板/桌面下把行宽收在
/// 760 以内，避免一行文字横跨整屏。与 `ContentClamp` 的自动断点值
/// 分开写死，是为了让插件页在任意断点下都有同一行宽，不随断点跳变。
const double kDeclarativeContentMaxWidth = 760;

/// 插件声明的圆角值在渲染期的落地规则：**上限 G20、下限 0**。
///
/// 所有声明式圆角都走这里，不允许各自写死常量：
/// `panel.radius`、`collection.searchRadius`、`select.triggerRadius`/
/// `menuRadius`、`tag.radius`、`tap.radius`、`collapsible.radius`。
/// 声明值按原值生效，但用 `min(声明值, kCardRadius)` 钳住上限，不突破
/// 全站 G20；未声明（null）时回落 `kCardRadius`，旧插件不写该字段仍是 G20
/// （`tag`/`tap` 的缺省由各自的 spec 给 3/0，因此永远不是 null）。
/// 声明 0 是合法的直角请求，负值按解析期已拒绝，这里再兜一次底。
double _v2DeclaredRadius(double? declared) {
  if (declared == null) return kCardRadius;
  if (declared <= 0) return 0;
  return declared > kCardRadius ? kCardRadius : declared;
}

Color _v2HeroOn(ColorScheme scheme, double alpha) {
  return Color.alphaBlend(
    scheme.onPrimaryContainer.withValues(alpha: alpha),
    scheme.primaryContainer,
  );
}

Color _v2ToneColor(BuildContext context, String tone, {bool text = false}) {
  final scheme = Theme.of(context).colorScheme;
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch (tone) {
    'warm' => scheme.onPrimaryContainer,
    'hero' => scheme.onPrimaryContainer,
    'heroSecondary' =>
      text ? _v2HeroOn(scheme, 0.72) : scheme.onPrimaryContainer,
    'heroTertiary' =>
      text ? _v2HeroOn(scheme, 0.55) : scheme.onPrimaryContainer,
    'primary' || 'accent' => scheme.primary,
    'success' => dark ? const Color(0xFF7ADFA8) : const Color(0xFF237A52),
    'warning' => dark ? const Color(0xFFFFC46B) : const Color(0xFF9A6400),
    'danger' => scheme.error,
    'neutral' => scheme.onSurfaceVariant,
    'muted' => scheme.onSurfaceVariant.withValues(alpha: 0.72),
    _ => scheme.onSurface,
  };
}

List<Color> _v2PanelGradient(ColorScheme scheme, bool dark, String tone) {
  if (tone == 'hero') {
    return dark
        ? [
            Color.alphaBlend(
              scheme.primaryContainer.withValues(alpha: 0.55),
              scheme.surface,
            ),
            scheme.surfaceContainer,
          ]
        : [
            scheme.primaryContainer,
            Color.alphaBlend(
              scheme.primaryContainer.withValues(alpha: 0.65),
              scheme.surface,
            ),
          ];
  }
  if (tone == 'accent' || tone == 'primary') {
    return [
      Color.alphaBlend(
        scheme.primaryContainer.withValues(alpha: dark ? 0.55 : 0.72),
        scheme.surface,
      ),
      scheme.surfaceContainer,
    ];
  }
  return [
    Color.alphaBlend(
      scheme.onSurface.withValues(alpha: dark ? 0.10 : 0.06),
      scheme.surfaceContainerHighest,
    ),
    scheme.surfaceContainerLowest,
  ];
}

double _barRatio(double value, double max) {
  if (max <= 0) return 0;
  final ratio = value / max;
  if (ratio.isNaN || ratio.isInfinite || ratio < 0) return 0;
  if (ratio > 1) return 1;
  return ratio;
}

class _V2CalendarView extends StatefulWidget {
  const _V2CalendarView({
    super.key,
    required this.month,
    required this.marks,
    this.markLabels = false,
  });

  final String month;
  final List<Map<String, Object?>> marks;
  final bool markLabels;

  @override
  State<_V2CalendarView> createState() => _V2CalendarViewState();
}

class _V2CalendarViewState extends State<_V2CalendarView> {
  late int _year;
  late int _month;
  String? _selected;

  @override
  void initState() {
    super.initState();
    _applyMonth(widget.month);
  }

  @override
  void didUpdateWidget(covariant _V2CalendarView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.month != widget.month) _applyMonth(widget.month);
  }

  void _applyMonth(String value) {
    final parsed = DateTime.tryParse('${value.trim()}-01');
    final now = DateTime.now();
    _year = parsed?.year ?? now.year;
    _month = parsed?.month ?? now.month;
  }

  void _shift(int delta) {
    final next = DateTime(_year, _month + delta, 1);
    setState(() {
      _year = next.year;
      _month = next.month;
      _selected = null;
    });
  }

  Color _markColor(ColorScheme scheme, String tone) {
    switch (tone) {
      case 'success':
        return const Color(0xFF2E7D32);
      case 'warning':
        return const Color(0xFFED6C02);
      case 'danger':
        return scheme.error;
      case 'neutral':
        return scheme.outline;
      default:
        return scheme.primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final firstDay = DateTime(_year, _month, 1);
    final daysInMonth = DateTime(_year, _month + 1, 0).day;
    final leading = firstDay.weekday - 1;
    final now = DateTime.now();
    final todayKey =
        '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    final markByDate = <String, Map<String, Object?>>{};
    for (final mark in widget.marks) {
      final date = (mark['date'] ?? '').toString();
      if (date.isEmpty) continue;
      markByDate[date] = mark;
    }
    final cells = <Widget>[];
    for (var i = 0; i < leading; i++) {
      cells.add(const SizedBox.shrink());
    }
    for (var day = 1; day <= daysInMonth; day++) {
      final dateKey =
          '${_year.toString().padLeft(4, '0')}-'
          '${_month.toString().padLeft(2, '0')}-'
          '${day.toString().padLeft(2, '0')}';
      final mark = markByDate[dateKey];
      final tone = mark == null ? null : (mark['tone'] ?? 'accent').toString();
      final markLabel = widget.markLabels
          ? (mark?['label'] ?? '').toString().trim()
          : '';
      final selected = _selected == dateKey;
      final isToday = dateKey == todayKey;
      final markColor = tone == null
          ? scheme.primary
          : _markColor(scheme, tone);
      cells.add(
        InkWell(
          borderRadius: BorderRadius.circular(kCardRadius),
          onTap: () => setState(() => _selected = dateKey),
          child: Container(
            margin: widget.markLabels
                ? EdgeInsets.zero
                : const EdgeInsets.all(2),
            decoration: widget.markLabels
                ? null
                : BoxDecoration(
                    color: selected
                        ? scheme.primaryContainer
                        : isToday
                        ? scheme.primary.withValues(alpha: 0.12)
                        : null,
                    border: isToday ? Border.all(color: scheme.primary) : null,
                    borderRadius: BorderRadius.circular(kCardRadius),
                  ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.markLabels)
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isToday
                          ? scheme.primary
                          : markLabel.isNotEmpty
                          ? markColor.withValues(alpha: 0.13)
                          : Colors.transparent,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '$day',
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1,
                        fontWeight: isToday || markLabel.isNotEmpty
                            ? FontWeight.w700
                            : FontWeight.w400,
                        color: isToday
                            ? Colors.white
                            : markLabel.isNotEmpty
                            ? markColor
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  Text(
                    '$day',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: tone == null
                          ? FontWeight.w400
                          : FontWeight.w700,
                      color: tone == null
                          ? (isToday ? scheme.primary : scheme.onSurface)
                          : markColor,
                    ),
                  ),
                if (widget.markLabels)
                  SizedBox(
                    height: 10,
                    child: markLabel.isNotEmpty
                        ? Center(
                            child: Text(
                              markLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 8,
                                height: 1.2,
                                fontWeight: FontWeight.w600,
                                color: markColor,
                              ),
                            ),
                          )
                        : tone != null
                        ? Center(
                            child: Container(
                              width: 5,
                              height: 5,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: markColor,
                              ),
                            ),
                          )
                        : null,
                  )
                else ...[
                  const SizedBox(height: 3),
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tone == null ? Colors.transparent : markColor,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: '上一月',
              onPressed: () => _shift(-1),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Text(
                '$_year 年 $_month 月',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              tooltip: '下一月',
              onPressed: () => _shift(1),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        Row(
          children: [
            for (final weekday in const ['一', '二', '三', '四', '五', '六', '日'])
              Expanded(
                child: Text(
                  weekday,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        GridView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisExtent: widget.markLabels ? 40 : 44,
          ),
          children: cells,
        ),
      ],
    );
  }
}

class _V2FormSheetHost extends StatefulWidget {
  const _V2FormSheetHost({
    required this.spec,
    required this.dataNotifier,
    this.row,
    this.onAction,
    this.onSeededAction,
    this.onSeededActionChecked,
  });

  final V2FormSheetSpec spec;
  final Map<String, Object?>? row;
  final ValueNotifier<Map<String, Object?>> dataNotifier;
  final void Function(String action)? onAction;
  final Future<void> Function(String action, Map<String, Object?> seed)?
  onSeededAction;
  final Future<bool> Function(String action, Map<String, Object?> seed)?
  onSeededActionChecked;

  @override
  State<_V2FormSheetHost> createState() => _V2FormSheetHostState();
}

class _V2FormSheetHostState extends State<_V2FormSheetHost> {
  late final Map<String, TextEditingController> _controllers;
  final Map<String, Timer> _countdownTimers = {};
  final Map<String, int> _countdownRemaining = {};
  String? _runningAction;

  @override
  void initState() {
    super.initState();
    final pageData = widget.dataNotifier.value;
    _controllers = {
      for (final field in widget.spec.fields)
        field.name: TextEditingController(
          text: _resolveText(field.defaultValue, pageData),
        ),
    };
  }

  @override
  void dispose() {
    for (final timer in _countdownTimers.values) {
      timer.cancel();
    }
    _countdownTimers.clear();
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _startCountdown(V2FormActionSpec action) {
    final seconds = action.countdownSeconds;
    if (seconds == null || seconds <= 0) return;
    _countdownTimers.remove(action.action)?.cancel();
    setState(() => _countdownRemaining[action.action] = seconds);
    _countdownTimers[action.action] = Timer.periodic(
      const Duration(seconds: 1),
      (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        final remaining = (_countdownRemaining[action.action] ?? 1) - 1;
        if (remaining <= 0) {
          timer.cancel();
          _countdownTimers.remove(action.action);
          setState(() => _countdownRemaining.remove(action.action));
        } else {
          setState(() => _countdownRemaining[action.action] = remaining);
        }
      },
    );
  }

  String _resolveText(ValueRef ref, Map<String, Object?> pageData) {
    if (ref.literal != null) return ref.literal!;
    if (ref.template != null) {
      return ref.template!.replaceAllMapped(
        RegExp(r'\{\{([a-zA-Z][a-zA-Z0-9_]*)\}\}'),
        (match) {
          final name = match[1]!;
          final rowValue = widget.row?[name];
          if (rowValue is String || rowValue is num || rowValue is bool) {
            return rowValue.toString();
          }
          final pageValue = pageData[name];
          return pageValue == null ? '' : pageValue.toString();
        },
      );
    }
    final field = ref.field;
    if (field != null) {
      if (widget.row != null && widget.row!.containsKey(field)) {
        final value = widget.row![field];
        if (value != null) return value.toString();
      }
      final pageValue = pageData[field];
      if (pageValue != null) return pageValue.toString();
    }
    return '';
  }

  Object? _rawFor(String? field, Map<String, Object?> pageData) {
    if (field == null) return null;
    if (widget.row != null &&
        widget.row!.containsKey(field) &&
        widget.row![field] != null) {
      return widget.row![field];
    }
    return pageData[field];
  }

  String _stringFor(String? field, Map<String, Object?> pageData) {
    final value = _rawFor(field, pageData);
    return value == null ? '' : value.toString();
  }

  bool _boolFor(
    String? field,
    Map<String, Object?> pageData, {
    bool fallback = false,
  }) {
    if (field == null) return fallback;
    return _v2Bool(_rawFor(field, pageData), fallback: fallback);
  }

  Map<String, Object?> _seedFor(
    V2FormActionSpec action,
    Map<String, Object?> pageData,
  ) {
    final seed = <String, Object?>{};
    if (action.seedFields.isEmpty) {
      for (final entry in _controllers.entries) {
        seed[entry.key] = entry.value.text;
      }
      return seed;
    }
    for (final entry in action.seedFields.entries) {
      final controller = _controllers[entry.value];
      seed[entry.key] = controller == null
          ? _rawFor(entry.value, pageData)
          : controller.text;
    }
    return seed;
  }

  Future<void> _run(
    V2FormActionSpec action,
    Map<String, Object?> pageData,
  ) async {
    if (_runningAction != null) return;
    final checked = widget.onSeededActionChecked;
    final seeded = widget.onSeededAction;
    final onAction = widget.onAction;
    if (checked == null && seeded == null && onAction == null) return;
    setState(() => _runningAction = action.action);
    var ok = true;
    try {
      final seed = _seedFor(action, pageData);
      if (checked != null) {
        ok = await checked(action.action, seed);
      } else if (seeded != null) {
        await seeded(action.action, seed);
      } else {
        onAction?.call(action.action);
      }
    } catch (_) {
      ok = false;
    } finally {
      if (mounted) setState(() => _runningAction = null);
    }
    if (!ok || !mounted) return;
    _startCountdown(action);
    if (action.closeOnSuccess) {
      Navigator.of(context).pop();
      return;
    }
    final closeField = action.closeOnSuccessField;
    if (closeField != null) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      if (_boolFor(closeField, widget.dataNotifier.value)) {
        Navigator.of(context).pop();
      }
    }
  }

  Widget _buildField(
    V2FormFieldSpec field,
    Map<String, Object?> pageData,
    ColorScheme scheme,
    Color muted,
  ) {
    final controller = _controllers[field.name]!;
    final letterSpacing = switch (field.keyboard) {
      'phone' => 1.5,
      'otp' => 3.0,
      _ => 0.0,
    };
    final textField = TextField(
      controller: controller,
      enabled: _runningAction == null,
      obscureText: field.secret,
      keyboardType: switch (field.keyboard) {
        'phone' => TextInputType.phone,
        'number' || 'otp' => TextInputType.number,
        _ => TextInputType.text,
      },
      maxLength: field.maxLength,
      style: TextStyle(fontSize: 16, letterSpacing: letterSpacing),
      decoration: InputDecoration(
        hintText: field.hint.isEmpty ? null : field.hint,
        counterText: '',
        prefixIcon: field.prefixIcon == null
            ? null
            : Icon(_v2IconData(field.prefixIcon!), size: 18, color: muted),
      ),
    );
    // 内联动作：该字段变成「Expanded(输入框) + 右侧固定尺寸描边按钮」，其余
    // 字段仍独占整行。按钮与整行动作共用同一套启用/加载/倒计时判定。
    final inline = _inlineActionFor(field.action);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            field.label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: muted,
            ),
          ),
          const SizedBox(height: 7),
          if (inline == null)
            textField
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: textField),
                const SizedBox(width: 10),
                _buildInlineAction(inline, pageData, scheme),
              ],
            ),
        ],
      ),
    );
  }

  /// 面板里被某个字段内联的动作；未声明内联时返回 null。
  ///
  /// 内联动作仍完整声明在 `actions` 里（文案、启用/加载条件、倒计时都在那边），
  /// 只是不再渲染成整行按钮，避免同一个动作出现两次。
  V2FormActionSpec? _inlineActionFor(String actionId) {
    if (actionId.isEmpty) return null;
    for (final action in widget.spec.actions) {
      if (action.action == actionId) return action;
    }
    return null;
  }

  bool get _hasActionHandler =>
      widget.onAction != null ||
      widget.onSeededAction != null ||
      widget.onSeededActionChecked != null;

  /// 动作的实时呈现状态：整行按钮与内联按钮共用同一套判定，口径只此一处。
  ({bool enabled, bool loading, bool counting, String label}) _actionState(
    V2FormActionSpec action,
    Map<String, Object?> pageData,
  ) {
    final countdown = _countdownRemaining[action.action];
    final counting = countdown != null && countdown > 0;
    final loading =
        _runningAction == action.action ||
        _boolFor(action.loadingField, pageData);
    final enabled =
        _hasActionHandler &&
        _runningAction == null &&
        _boolFor(action.enabledField, pageData, fallback: true) &&
        !loading &&
        !counting;
    var label = '';
    if (counting) {
      label = (action.countdownLabel ?? '重新发送({{seconds}}s)').replaceAll(
        '{{seconds}}',
        countdown.toString(),
      );
    } else {
      final rawLabelField = _rawFor(action.labelField, pageData);
      label = rawLabelField == null ? '' : rawLabelField.toString().trim();
      if (label.isEmpty && action.label != null) {
        label = _resolveText(action.label!, pageData);
      }
    }
    return (
      enabled: enabled,
      loading: loading,
      counting: counting,
      label: label,
    );
  }

  /// 与输入框同排的描边按钮：宽高取动作声明的 `width`/`height`（默认 116×52），
  /// 执行期间按 `loadingText` 显示 spinner + 文案，倒计时期间显示倒计时文案。
  Widget _buildInlineAction(
    V2FormActionSpec action,
    Map<String, Object?> pageData,
    ColorScheme scheme,
  ) {
    final state = _actionState(action, pageData);
    final color = _v2ToneColor(context, action.tone, text: true);
    final width = action.width ?? 116;
    final height = action.height ?? 52;
    final loadingText = action.loadingText?.trim() ?? '';
    final Widget child;
    if (state.loading) {
      final spinner = SizedBox(
        width: 16,
        height: 16,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: state.enabled ? color : color.withValues(alpha: 0.5),
        ),
      );
      child = loadingText.isEmpty
          ? spinner
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                spinner,
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    loadingText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              ],
            );
    } else {
      child = Text(
        state.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      );
    }
    return SizedBox(
      width: width,
      height: height,
      child: OutlinedButton(
        onPressed: state.enabled ? () => _run(action, pageData) : null,
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          foregroundColor: color,
          minimumSize: Size(0, height),
          side: BorderSide(
            color: color.withValues(alpha: state.enabled ? 0.62 : 0.26),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(kCardRadius),
          ),
        ),
        child: child,
      ),
    );
  }

  Widget _buildAction(
    V2FormActionSpec action,
    Map<String, Object?> pageData,
    ColorScheme scheme,
    Color muted,
  ) {
    final state = _actionState(action, pageData);
    final loading = state.loading;
    final enabled = state.enabled;
    final label = state.label;
    final outlined = action.tone == 'surface' || action.tone == 'neutral';
    final color = _v2ToneColor(context, action.tone, text: true);
    final foreground = action.tone == 'accent' || action.tone == 'primary'
        ? scheme.onPrimary
        : Colors.white;
    final leading = loading
        ? SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: outlined ? scheme.onSurfaceVariant : foreground,
            ),
          )
        : action.icon == null
        ? null
        : Icon(_v2IconData(action.icon!), size: 17);
    final onPressed = enabled ? () => _run(action, pageData) : null;
    if (outlined) {
      final style = OutlinedButton.styleFrom(minimumSize: const Size(0, 48));
      if (leading == null) {
        return OutlinedButton(
          onPressed: onPressed,
          style: style,
          child: Text(label),
        );
      }
      return OutlinedButton.icon(
        onPressed: onPressed,
        style: style,
        icon: leading,
        label: Text(label),
      );
    }
    final style = FilledButton.styleFrom(
      backgroundColor: color,
      foregroundColor: foreground,
      minimumSize: const Size(0, 48),
    );
    if (leading == null) {
      return FilledButton(
        onPressed: onPressed,
        style: style,
        child: Text(label),
      );
    }
    return FilledButton.icon(
      onPressed: onPressed,
      style: style,
      icon: leading,
      label: Text(label),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, Object?>>(
      valueListenable: widget.dataNotifier,
      builder: (context, pageData, _) {
        final spec = widget.spec;
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final muted = scheme.onSurfaceVariant.withValues(alpha: 0.72);
        final info = _stringFor(spec.infoTextField, pageData).trim();
        final error = _stringFor(spec.errorTextField, pageData).trim();
        final infoColor = _v2ToneColor(context, spec.infoTone, text: true);
        final errorColor = _v2ToneColor(context, spec.errorTone, text: true);
        final progressRaw = _rawFor(spec.progressField, pageData);
        var showProgress = false;
        double? progressValue;
        final parsedProgress = progressRaw is num
            ? progressRaw.toDouble()
            : progressRaw is String
            ? double.tryParse(progressRaw.trim())
            : null;
        if (parsedProgress != null && parsedProgress.isFinite) {
          showProgress = true;
          progressValue = parsedProgress <= 0
              ? null
              : parsedProgress.clamp(0, 1).toDouble();
        }
        final progressText = _stringFor(
          spec.progressTextField,
          pageData,
        ).trim();
        final footer = spec.footerText == null
            ? ''
            : _resolveText(spec.footerText!, pageData).trim();
        // 内联到字段里的动作不再进整行动作区，否则同一个动作会出现两次。
        final inlined = {
          for (final field in spec.fields)
            if (field.action.isNotEmpty) field.action,
        };
        final rowActions = [
          for (final action in spec.actions)
            if (!inlined.contains(action.action)) action,
        ];
        final media = MediaQuery.of(context);
        final maxHeight =
            (media.size.height -
                    media.padding.top -
                    media.viewInsets.bottom -
                    24)
                .clamp(160.0, double.infinity)
                .toDouble();
        return Padding(
          padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: Container(
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(kCardRadius),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(22, 14, 22, 28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 36,
                            height: 4,
                            decoration: BoxDecoration(
                              color: scheme.outline,
                              borderRadius: BorderRadius.circular(kCardRadius),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          _resolveText(spec.title, pageData),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (spec.subtitle != null) ...[
                          const SizedBox(height: 5),
                          Text(
                            _resolveText(spec.subtitle!, pageData),
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.6,
                              color: muted,
                            ),
                          ),
                        ],
                        const SizedBox(height: 22),
                        for (final field in spec.fields)
                          _buildField(field, pageData, scheme, muted),
                        if (info.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.check_circle_outline_rounded,
                                  size: 14,
                                  color: infoColor,
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    info,
                                    style: TextStyle(
                                      color: infoColor,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (error.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: errorColor.withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(
                                  kCardRadius,
                                ),
                                border: Border.all(
                                  color: errorColor.withValues(alpha: 0.26),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.error_outline_rounded,
                                    size: 14,
                                    color: errorColor,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      error,
                                      style: TextStyle(
                                        color: errorColor,
                                        fontSize: 12,
                                        height: 1.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (showProgress)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    kCardRadius,
                                  ),
                                  child: LinearProgressIndicator(
                                    value: progressValue,
                                    minHeight: 3,
                                    backgroundColor: scheme.surface,
                                    color: _v2ToneColor(
                                      context,
                                      'accent',
                                      text: true,
                                    ),
                                  ),
                                ),
                                if (progressText.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    progressText,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: muted,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        for (var i = 0; i < rowActions.length; i++) ...[
                          if (i > 0) const SizedBox(height: 10),
                          _buildAction(rowActions[i], pageData, scheme, muted),
                        ],
                        if (footer.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(
                            footer,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: muted,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _V2DialogHost extends StatefulWidget {
  const _V2DialogHost({
    required this.spec,
    required this.extraSeed,
    required this.resolveText,
    required this.buildNode,
    this.onResultVisibilityChanged,
    this.onAction,
    this.onSeededAction,
    this.onSeededActionChecked,
  });

  final V2DialogSpec spec;
  final Map<String, Object?> extraSeed;
  final String Function(ValueRef ref) resolveText;
  final Widget Function(ViewNode node, Map<String, Object?>? row) buildNode;
  final void Function(bool visible)? onResultVisibilityChanged;
  final void Function(String action)? onAction;
  final Future<void> Function(String action, Map<String, Object?> seed)?
  onSeededAction;
  final Future<bool> Function(String action, Map<String, Object?> seed)?
  onSeededActionChecked;

  @override
  State<_V2DialogHost> createState() => _V2DialogHostState();
}

class _V2DialogHostState extends State<_V2DialogHost> {
  late final Map<String, TextEditingController> _controllers;
  bool _busy = false;
  String? _fieldError;

  @override
  void initState() {
    super.initState();
    _controllers = {
      for (final field in widget.spec.fields)
        field.name: TextEditingController(
          text: widget.resolveText(field.defaultValue),
        ),
    };
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _run() async {
    final spec = widget.spec;
    if (spec.action.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    widget.onResultVisibilityChanged?.call(false);
    final fieldError = _validateFields();
    if (fieldError != null) {
      setState(() => _fieldError = fieldError);
      return;
    }
    final seed = <String, Object?>{
      ...widget.extraSeed,
      for (final entry in _controllers.entries) entry.key: entry.value.text,
    };
    setState(() => _busy = true);
    try {
      var ok = true;
      final checked = widget.onSeededActionChecked;
      final seeded = widget.onSeededAction;
      if (checked != null) {
        ok = await checked(spec.action, seed);
      } else if (seeded != null) {
        await seeded(spec.action, seed);
      } else {
        widget.onAction?.call(spec.action);
      }
      if (ok && spec.closeOnConfirm && mounted) {
        if (spec.successMessage != null) {
          ScaffoldMessenger.maybeOf(
            context,
          )?.showSnackBar(SnackBar(content: Text(spec.successMessage!)));
        }
        Navigator.of(context).pop();
        return;
      }
      if (mounted) {
        if (ok) {
          widget.onResultVisibilityChanged?.call(true);
        } else {
          final fallback = _firstRangeOrFieldError();
          setState(() => _fieldError ??= fallback);
        }
      }
    } catch (error) {
      if (mounted) {
        widget.onResultVisibilityChanged?.call(false);
        setState(() {
          _fieldError =
              error is PluginFailure && error.code == 'FLOW_INPUT_INVALID'
              ? _firstRangeError() ?? _firstFieldError() ?? '操作失败，请检查输入后重试'
              : _firstFieldError() ?? '操作失败，请检查输入后重试';
        });
      }
    } finally {
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _busy = false);
        });
      }
    }
  }

  String? _firstFieldError() {
    for (final field in widget.spec.fields) {
      if (field.errorText != null) return field.errorText;
    }
    return null;
  }

  String? _firstRangeError() {
    for (final field in widget.spec.fields) {
      if (field.rangeErrorText != null) return field.rangeErrorText;
    }
    return null;
  }

  String? _firstRangeOrFieldError() {
    final fieldError = _firstFieldError();
    if (fieldError != null) return fieldError;
    for (final field in widget.spec.fields) {
      if (field.rangeErrorText != null) return field.rangeErrorText;
    }
    return null;
  }

  String? _validateFields() {
    for (final field in widget.spec.fields) {
      final value = _controllers[field.name]?.text.trim() ?? '';
      if (field.keyboard == 'number' || field.keyboard == 'decimal') {
        final enabled =
            field.errorText != null ||
            field.rangeErrorText != null ||
            field.min != null ||
            field.max != null;
        if (enabled) {
          final pattern = field.keyboard == 'number'
              ? RegExp(r'^[+-]?\d+$')
              : RegExp(r'^[+-]?(\d+(\.\d*)?|\.\d+)$');
          final number = pattern.hasMatch(value)
              ? double.tryParse(value)
              : null;
          if (number == null || !number.isFinite) {
            return field.errorText ?? '请输入有效数字';
          }
          final min = _resolveNumber(field.min);
          final max = _resolveNumber(field.max);
          final belowMin =
              min != null &&
              (field.exclusiveMin ? number <= min : number < min);
          final aboveMax = max != null && number > max;
          if ((min != null && max != null && min > max) ||
              belowMin ||
              aboveMax) {
            return field.rangeErrorText ?? field.errorText ?? '数值超出允许范围';
          }
        }
      }
      if (field.keyboard == 'date') {
        final date = _parseIsoDate(value);
        if (date == null) return '请选择有效日期';
        final min = _resolveDate(field.min);
        final max = _resolveDate(field.max);
        if ((min != null && date.isBefore(min)) ||
            (max != null && date.isAfter(max))) {
          return '日期超出允许范围';
        }
      } else if (field.keyboard == 'time' &&
          !RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(value)) {
        return '请选择有效时间';
      }
    }
    return null;
  }

  DateTime? _resolveDate(ValueRef? ref) =>
      ref == null ? null : _parseIsoDate(widget.resolveText(ref));

  double? _resolveNumber(ValueRef? ref) {
    if (ref == null) return null;
    final parsed = double.tryParse(widget.resolveText(ref).trim());
    if (parsed == null || !parsed.isFinite) return null;
    return parsed;
  }

  DateTime? _parseIsoDate(String raw) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(raw);
    if (match == null) return null;
    final year = int.parse(match[1]!);
    final month = int.parse(match[2]!);
    final day = int.parse(match[3]!);
    final value = DateTime(year, month, day);
    if (value.year != year || value.month != month || value.day != day) {
      return null;
    }
    return value;
  }

  String _formatDate(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  TimeOfDay? _parseTime(String raw) {
    final match = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').firstMatch(raw);
    if (match == null) return null;
    return TimeOfDay(hour: int.parse(match[1]!), minute: int.parse(match[2]!));
  }

  String _formatTime(TimeOfDay value) =>
      '${value.hour.toString().padLeft(2, '0')}:'
      '${value.minute.toString().padLeft(2, '0')}';

  Future<void> _pickDate(V2DialogFieldSpec field) async {
    final controller = _controllers[field.name]!;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    var firstDate = _resolveDate(field.min) ?? DateTime(2000);
    var lastDate = _resolveDate(field.max) ?? DateTime(2100, 12, 31);
    if (lastDate.isBefore(firstDate)) {
      setState(() => _fieldError = '日期范围无效');
      return;
    }
    var initialDate = _parseIsoDate(controller.text.trim()) ?? today;
    if (initialDate.isBefore(firstDate)) initialDate = firstDate;
    if (initialDate.isAfter(lastDate)) initialDate = lastDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: field.help == null
          ? field.label
          : widget.resolveText(field.help!),
    );
    if (picked == null || !mounted) return;
    setState(() {
      controller.text = _formatDate(picked);
      _fieldError = null;
    });
  }

  Future<void> _pickTime(V2DialogFieldSpec field) async {
    final controller = _controllers[field.name]!;
    final picked = await showTimePicker(
      context: context,
      initialTime: _parseTime(controller.text.trim()) ?? TimeOfDay.now(),
      helpText: field.help == null
          ? field.label
          : widget.resolveText(field.help!),
      builder: (pickerContext, child) {
        final media = MediaQuery.of(pickerContext);
        return MediaQuery(
          data: media.copyWith(alwaysUse24HourFormat: true),
          child: child!,
        );
      },
    );
    if (picked == null || !mounted) return;
    setState(() {
      controller.text = _formatTime(picked);
      _fieldError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final spec = widget.spec;
    final fieldRow = <String, Object?>{
      for (final entry in _controllers.entries) entry.key: entry.value.text,
    };
    return AlertDialog(
      backgroundColor: _v2DialogBackground(context),
      // 声明 icon 时头部渲染「图标 + 标题」；未声明时仍是纯标题文本，
      // 布局与既有对话框完全一致。
      title: spec.title == null && spec.icon == null
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (spec.icon != null) ...[
                  Icon(
                    _v2IconData(spec.icon!),
                    size: 20,
                    color: _v2ToneColor(context, spec.iconTone, text: true),
                  ),
                  if (spec.title != null) const SizedBox(width: 8),
                ],
                if (spec.title != null)
                  Flexible(child: Text(widget.resolveText(spec.title!))),
              ],
            ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final field in spec.fields)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Builder(
                  builder: (fieldContext) {
                    final pickerField =
                        field.keyboard == 'date' || field.keyboard == 'time';
                    return TextField(
                      controller: _controllers[field.name],
                      readOnly: pickerField,
                      onTap: switch (field.keyboard) {
                        'date' => () => _pickDate(field),
                        'time' => () => _pickTime(field),
                        _ => null,
                      },
                      onChanged: (_) {
                        setState(() => _fieldError = null);
                        widget.onResultVisibilityChanged?.call(false);
                      },
                      keyboardType: switch (field.keyboard) {
                        'number' => TextInputType.number,
                        'decimal' => const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        'date' || 'time' => TextInputType.datetime,
                        _ => TextInputType.text,
                      },
                      decoration: InputDecoration(
                        labelText: field.label,
                        suffixIcon: switch (field.keyboard) {
                          'date' => IconButton(
                            tooltip: '选择日期',
                            onPressed: () => _pickDate(field),
                            icon: const Icon(Icons.calendar_today_outlined),
                          ),
                          'time' => IconButton(
                            tooltip: '选择时间',
                            onPressed: () => _pickTime(field),
                            icon: const Icon(Icons.schedule_rounded),
                          ),
                          _ => null,
                        },
                      ),
                    );
                  },
                ),
              ),
            if (_fieldError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _fieldError!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 12,
                  ),
                ),
              ),
            for (final child in spec.children)
              widget.buildNode(child, fieldRow),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(spec.cancelLabel),
        ),
        FilledButton(
          onPressed: _busy ? null : _run,
          style: spec.tone == 'danger'
              ? FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                  foregroundColor: Theme.of(context).colorScheme.onError,
                )
              : null,
          child: Text(spec.confirmLabel),
        ),
      ],
    );
  }
}

IconData _v2IconData(String name) => kV2IconData[name] ?? Icons.circle_outlined;
Color _v2DialogBackground(BuildContext context) {
  final theme = Theme.of(context);
  if (theme.brightness == Brightness.dark) {
    return theme.colorScheme.surfaceContainerHighest;
  }
  return Color.alphaBlend(
    theme.colorScheme.onSurface.withValues(alpha: 0.22),
    theme.colorScheme.surface,
  );
}

List<String> _v2StringList(Object? raw) {
  if (raw is List) {
    return [
      for (final item in raw)
        if (item != null && item.toString().trim().isNotEmpty)
          item.toString().trim(),
    ];
  }
  if (raw is String) {
    return [
      for (final item in raw.split(','))
        if (item.trim().isNotEmpty) item.trim(),
    ];
  }
  return const [];
}

List<String> _v2OrderedIds(List<String> defaultIds, Object? rawOrder) {
  final known = defaultIds.toSet();
  final ordered = <String>[];
  for (final id in _v2StringList(rawOrder)) {
    if (known.contains(id) && !ordered.contains(id)) ordered.add(id);
  }
  for (final id in defaultIds) {
    if (!ordered.contains(id)) ordered.add(id);
  }
  return ordered;
}

List<String> _v2VisibleSectionOrder(
  List<String> defaultIds,
  Object? rawOrder,
  Object? rawPinned,
) {
  final ordered = _v2OrderedIds(defaultIds, rawOrder);
  final pinned = _v2StringList(rawPinned).toSet();
  return [
    ...ordered.where(pinned.contains),
    ...ordered.where((id) => !pinned.contains(id)),
  ];
}

class _V2ManagedSectionHeader extends StatelessWidget {
  const _V2ManagedSectionHeader({required this.title, required this.icon});
  final String title;
  final String icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = scheme.onSurfaceVariant.withValues(alpha: 0.72);
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Row(
        children: [
          Icon(_v2IconData(icon), size: 14, color: muted),
          const SizedBox(width: 6),
          Text(
            title,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
              color: muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _V2InlineBadge extends StatelessWidget {
  const _V2InlineBadge({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(kBadgeRadius),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 8.5,
          height: 1.3,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _AppBarManageButton extends StatelessWidget {
  const _AppBarManageButton({required this.spec, required this.onPressed});

  final V2ManageSpec spec;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final compact = Breakpoint.of(context) == Breakpoint.compact;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final shortLabel = spec.label.length <= 2 ? spec.label : '管理';
    if (compact || scale >= 1.25) {
      return IconButton(
        tooltip: spec.label,
        onPressed: onPressed,
        icon: const Icon(Icons.tune_rounded, size: 20),
      );
    }
    return TextButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.tune_rounded, size: 17),
      label: Text(shortLabel),
    );
  }
}

class _V2ManageDialog extends StatefulWidget {
  const _V2ManageDialog({
    required this.spec,
    required this.initialOrder,
    required this.initialPinned,
    required this.initialHidden,
    required this.labels,
  });

  final V2ManageSpec spec;
  final List<String> initialOrder;
  final Set<String> initialPinned;
  final Set<String> initialHidden;
  final Map<String, String> labels;

  @override
  State<_V2ManageDialog> createState() => _V2ManageDialogState();
}

class _V2ManageDialogState extends State<_V2ManageDialog> {
  late List<String> _order;
  late Set<String> _pinned;
  late Set<String> _hidden;

  @override
  void initState() {
    super.initState();
    _order = List.of(widget.initialOrder);
    _pinned = Set.of(widget.initialPinned);
    _hidden = Set.of(widget.initialHidden);
  }

  void _reset() {
    setState(() {
      _order = [for (final item in widget.spec.items) item.id];
      _pinned = <String>{};
      _hidden = <String>{};
    });
  }

  void _save() {
    Navigator.of(context).pop(<String, Object?>{
      widget.spec.orderField: List<String>.from(_order),
      widget.spec.pinnedField: [
        for (final id in _order)
          if (_pinned.contains(id)) id,
      ],
      widget.spec.hiddenField: [
        for (final id in _order)
          if (_hidden.contains(id)) id,
      ],
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = scheme.onSurfaceVariant.withValues(alpha: 0.72);
    return AlertDialog(
      backgroundColor: _v2DialogBackground(context),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      title: Text(widget.spec.title),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      actionsPadding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
      content: SizedBox(
        width: 420,
        height: 310,
        child: ReorderableListView.builder(
          header: Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
            child: Text(
              widget.spec.hint,
              style: TextStyle(fontSize: 12.5, color: muted),
            ),
          ),
          buildDefaultDragHandles: false,
          padding: EdgeInsets.zero,
          itemCount: _order.length,
          onReorderItem: (oldIndex, newIndex) {
            setState(() {
              final item = _order.removeAt(oldIndex);
              _order.insert(newIndex, item);
            });
          },
          itemBuilder: (context, index) {
            final id = _order[index];
            final label = widget.labels[id] ?? id;
            final isPinned = _pinned.contains(id);
            final isHidden = _hidden.contains(id);
            return Column(
              key: ValueKey('manage-$id'),
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Semantics(
                      button: true,
                      label: '拖动排序 $label',
                      child: ReorderableDragStartListener(
                        index: index,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 12,
                          ),
                          child: Icon(
                            Icons.drag_handle_rounded,
                            size: 20,
                            color: muted,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        label,
                        softWrap: true,
                        style: const TextStyle(fontSize: 14, height: 1.35),
                      ),
                    ),
                    IconButton(
                      iconSize: 20,
                      tooltip: isPinned ? '取消固定' : '固定',
                      onPressed: () => setState(() {
                        if (!_pinned.add(id)) _pinned.remove(id);
                      }),
                      icon: Icon(
                        isPinned ? Icons.push_pin : Icons.push_pin_outlined,
                        color: isPinned ? scheme.primary : muted,
                      ),
                    ),
                    IconButton(
                      iconSize: 20,
                      tooltip: isHidden ? '显示入口' : '隐藏入口',
                      onPressed: () => setState(() {
                        if (!_hidden.add(id)) _hidden.remove(id);
                      }),
                      icon: Icon(
                        isHidden
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: isHidden ? muted : scheme.primary,
                      ),
                    ),
                  ],
                ),
                if (index < _order.length - 1)
                  Divider(height: 1, thickness: 0.5, color: scheme.outline),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(onPressed: _reset, child: const Text('恢复默认')),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _save, child: const Text('保存')),
      ],
    );
  }
}

class _V2CollectionGroupHeader extends StatelessWidget {
  const _V2CollectionGroupHeader({
    required this.label,
    required this.countText,
  });

  final String label;
  final String countText;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 12,
            decoration: BoxDecoration(
              color: scheme.primary,
              borderRadius: BorderRadius.circular(kCardRadius),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          Text(
            countText,
            style: TextStyle(
              fontSize: 10.5,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.72),
            ),
          ),
        ],
      ),
    );
  }
}

double _groupFieldSum(List<Map<String, Object?>> rows, String field) {
  var sum = 0.0;
  for (final row in rows) {
    final value = row[field];
    sum += value is num
        ? value.toDouble()
        : double.tryParse(value?.toString() ?? '') ?? 0;
  }
  return sum;
}

String _formatGroupSum(
  double value, {
  required int decimals,
  required bool trimZeros,
}) {
  final safe = value.isFinite ? value : 0.0;
  var text = safe.toStringAsFixed(decimals);
  if (trimZeros && text.contains('.')) {
    text = text.replaceFirst(RegExp(r'\.?0+$'), '');
  }
  if (text == '-0') return '0';
  return text;
}
