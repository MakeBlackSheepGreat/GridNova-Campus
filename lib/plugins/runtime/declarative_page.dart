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
enum DeclarativeActionSource { user, onLoad, onTick, followUp, autoRun, segment }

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
    this.isBusy,
    this.now,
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

  /// 宿主是否正在执行别的动作；为真时自动自愈动作推迟到下一次数据更新。
  final bool Function()? isBusy;

  /// 取当前时间；测试可注入可控时钟（自愈动作按时间间隔节流）。
  final DateTime Function()? now;

  @override
  State<DeclarativePage> createState() => _DeclarativePageState();
}

class _DeclarativePageState extends State<DeclarativePage> {
  /// 渲染表：nodeType → 渲染器。已迁出的节点族登记在这里；
  /// 渲染器只拿到 V2RenderEnv，不依赖整个 State（64 个分支逐步搬空）。
  late final Map<Type, V2Renderer> _v2Renderers = {
    V2IconSpec: (env, node, row) => renderV2Icon(env, node as V2IconSpec),
    V2BadgeSpec: (env, node, row) =>
        renderV2Badge(env, node as V2BadgeSpec, row),
    V2SpacerSpec: (env, node, row) => renderV2Spacer(env, node as V2SpacerSpec),
    V2DividerSpec: (env, node, row) =>
        renderV2Divider(env, node as V2DividerSpec, row),
    V2PaddingSpec: (env, node, row) =>
        renderV2Padding(env, node as V2PaddingSpec, row),
    V2ColumnSpec: (env, node, row) =>
        renderV2Column(env, node as V2ColumnSpec, row),
    V2RowSpec: (env, node, row) => renderV2Row(env, node as V2RowSpec, row),
    V2TextSpec: (env, node, row) => renderV2Text(env, node as V2TextSpec, row),
    V2TagSpec: (env, node, row) => renderV2Tag(env, node as V2TagSpec, row),
    V2WhenSpec: (env, node, row) => renderV2When(env, node as V2WhenSpec, row),
    V2WrapSpec: (env, node, row) => renderV2Wrap(env, node as V2WrapSpec, row),
    V2ProgressSpec: (env, node, row) =>
        renderV2Progress(env, node as V2ProgressSpec, row),
    V2SegmentBarSpec: (env, node, row) =>
        renderV2SegmentBar(env, node as V2SegmentBarSpec, row),
    V2BarsSpec: (env, node, row) => renderV2Bars(env, node as V2BarsSpec, row),
    V2ParagraphsSpec: (env, node, row) =>
        renderV2Paragraphs(env, node as V2ParagraphsSpec, row),
    V2PanelSpec: (env, node, row) =>
        renderV2Panel(env, node as V2PanelSpec, row),
    V2MetricSpec: (env, node, row) =>
        renderV2Metric(env, node as V2MetricSpec, row),
    V2ChipsSpec: (env, node, row) =>
        renderV2Chips(env, node as V2ChipsSpec, row),
    V2LinkSpec: (env, node, row) => renderV2Link(env, node as V2LinkSpec, row),
    V2SwitchRowSpec: (env, node, row) =>
        renderV2SwitchRow(env, node as V2SwitchRowSpec, row),
    V2ActionRowSpec: (env, node, row) =>
        renderV2ActionRow(env, node as V2ActionRowSpec, row),
    V2ButtonSpec: (env, node, row) =>
        renderV2Button(env, node as V2ButtonSpec, row),
    V2SelectSpec: (env, node, row) =>
        renderV2Select(env, node as V2SelectSpec, row),
    V2ToggleSpec: (env, node, row) =>
        renderV2Toggle(env, node as V2ToggleSpec, row),
    V2DialogSpec: (env, node, row) =>
        renderV2Dialog(env, node as V2DialogSpec, row),
    V2FormSheetSpec: (env, node, row) =>
        renderV2FormSheet(env, node as V2FormSheetSpec, row),
    V2SheetSpec: (env, node, row) =>
        renderV2Sheet(env, node as V2SheetSpec, row),
    V2ManageSpec: (env, node, row) =>
        renderV2Manage(env, node as V2ManageSpec, row),
    V2TapSpec: (env, node, row) => renderV2Tap(env, node as V2TapSpec, row),
    V2SegmentedSpec: (env, node, row) =>
        renderV2Segmented(env, node as V2SegmentedSpec, row),
    V2CalendarSpec: (env, node, row) =>
        renderV2Calendar(env, node as V2CalendarSpec, row),
    V2CollapsibleSpec: (env, node, row) =>
        renderV2Collapsible(env, node as V2CollapsibleSpec, row),
    V2ManagedSectionsSpec: (env, node, row) =>
        renderV2ManagedSections(env, node as V2ManagedSectionsSpec, row),
    V2CollectionSpec: (env, node, row) =>
        renderV2Collection(env, node as V2CollectionSpec, row),
    V2GroupedCollectionSpec: (env, node, row) =>
        renderV2GroupedCollection(env, node as V2GroupedCollectionSpec, row),
  };

  V2RenderEnv _renderEnv(Map<String, Object?> dataMap) => V2RenderEnv(
    context: context,
    data: dataMap,
    pageData: widget.data,
    rootData: _renderData,
    ui: _ui,
    setState: setState,
    isMounted: () => mounted,
    resolve: (raw, row) => _resolve(ValueRef.template(raw), row),
    resolveRef: _resolve,
    resolveBoolField: (field, row, {required bool fallback}) =>
        _resolveBoolField(field, row, fallback: fallback),
    resolveToneField: (field, fallback, row) =>
        _resolveToneField(field, fallback, row),
    toneColor: (tone, {required bool text}) =>
        _toneColor(context, tone, text: text),
    iconData: _v2IconData,
    dividerColor: (node, row) => _dividerColor(context, node, row),
    buildChild: (child, childRow) => _build(child, childRow, dataMap),
    gapColumn: (children, gap, {align = 'stretch'}) =>
        _gapColumn(children, gap, align: align),
    withGaps: _withGaps,
    fixedTextScaling: _withFixedTextScaling,
    hasActionHandler: _hasActionHandler,
    dispatchAction: _dispatchAction,
    segmentAction: _onSegmentSelected,
    seededAction: widget.onSeededAction,
    runSeededControlAction: (action, seed, {debounceMs = 0, debounceKey}) =>
        _runSeededControlAction(
          action,
          seed,
          debounceMs: debounceMs,
          debounceKey: debounceKey,
        ),
    openDialog: _openV2Dialog,
    openFormSheet: _openV2FormSheet,
    openSheet: _openV2Sheet,
    openManage: _openManage,
    openLink: _openLink,
    openActionRowUrl: _openActionRowUrl,
    collectionForCount: _collectionForCount,
    pageRoot: widget.definition.root,
  );

  /// 交互态收进独立对象（见 render/v2_interaction_state.dart）：与不可变的节点
  /// 契约分属两个变化轴。下面的 getter 只是过渡别名，调用点暂时不需要改。
  final V2InteractionState _ui = V2InteractionState();
  Map<String, int> get _segments => _ui.segments;
  Map<String, bool> get _toggles => _ui.toggles;
  Map<String, TextEditingController> get _queryControllers =>
      _ui.queryControllers;
  Map<String, Timer> get _controlDebounceTimers => _ui.controlDebounceTimers;
  Map<String, Object?> get _localVarOverrides => _ui.localVarOverrides;
  final ScrollController _scrollController = ScrollController();
  Map<String, double> get _routeScrollOffsets => _ui.routeScrollOffsets;
  final List<String> _routeStack = [];
  Map<String, Object?> _renderData = const {};
  final ValueNotifier<Map<String, Object?>> _pageData = ValueNotifier(
    const <String, Object?>{},
  );
  Timer? _tickTimer;
  bool _tickerEnabled = false;

  /// 已在本页实例内自动执行过的 `action|whenVar`；条件由真变假时清除。
  final Set<String> _autoRunServed = <String>{};
  final Map<String, DateTime> _autoRunLastAttempt = <String, DateTime>{};

  /// 最近一次动作派发时刻：自愈动作要避开页面自己的 `onLoad`，否则两者
  /// 同帧发起时后一个会被宿主的 busy 护栏丢掉（表现为首屏数据为空）。
  DateTime? _lastActionDispatchAt;

  /// 已派发过的分段切换动作（同一分段同一页实例只触发一次）。
  final Set<String> _segmentActionServed = <String>{};

  DateTime get _now => widget.now?.call() ?? DateTime.now();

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
    _lastActionDispatchAt = _now;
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
    if (enabled) {
      _scheduleOnLoad();
      _scheduleAutoRun();
    }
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
        _evaluateAutoRun();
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
      if (_tickerEnabled) {
        _scheduleOnLoad();
        _scheduleAutoRun();
      }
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

  /// 页面级只读自愈动作：条件成立时自动执行一次，失败静默。
  ///
  /// 判定放在帧后：`_renderData` 在 `build()` 里合成，帧后读到的才是本次
  /// 渲染真正用到的数据。
  /// 分段切换：该分段声明了切换动作就派发一次（只读、失败静默）。
  void _onSegmentSelected(V2SegmentedSpec node, int index) {
    if (!_hasActionHandler) return;
    if (index < 0 || index >= node.options.length) return;
    final action = node.segmentActions[node.options[index]];
    if (action == null || action.isEmpty) return;
    final key = 'segment|${node.id}|$index';
    if (!_segmentActionServed.add(key)) return;
    _dispatchAction(action, DeclarativeActionSource.segment);
  }

  void _scheduleAutoRun() {
    if (widget.definition.autoRun.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // 让页面自己的 onLoad 先跑：自愈动作永远是「补充」，不能抢首屏数据。
      Future<void>.delayed(const Duration(milliseconds: 800), () {
        if (!mounted) return;
        _evaluateAutoRun();
      });
    });
  }

  void _evaluateAutoRun() {
    if (!_tickerEnabled || !_hasActionHandler) return;
    final specs = widget.definition.autoRun;
    if (specs.isEmpty) return;
    final busy = widget.isBusy?.call() ?? false;
    final data = _renderData;
    final now = _now;
    final lastDispatch = _lastActionDispatchAt;
    if (lastDispatch != null &&
        now.difference(lastDispatch).inMilliseconds < 800) {
      return;
    }
    for (final spec in specs) {
      final key = '${spec.action}|${spec.whenVar}';
      if (!_autoRunConditionMet(spec.whenEquals, data[spec.whenVar])) {
        // 条件回到不成立：允许下次再成立时重新自动执行一次。
        _autoRunServed.remove(key);
        continue;
      }
      if (_autoRunServed.contains(key)) continue;
      final last = _autoRunLastAttempt[key];
      if (last != null &&
          now.difference(last).inSeconds < spec.minIntervalSeconds) {
        continue;
      }
      if (busy) continue;
      _autoRunServed.add(key);
      _autoRunLastAttempt[key] = now;
      _dispatchAction(spec.action, DeclarativeActionSource.autoRun);
    }
  }

  /// 条件判定：声明了期望值时按值比较，缺省时按真值语义。
  bool _autoRunConditionMet(Object? expected, Object? actual) {
    if (expected == null) {
      if (actual is bool) return actual;
      if (actual is num) return actual != 0;
      if (actual is String) {
        final text = actual.trim().toLowerCase();
        return text.isNotEmpty && text != '0' && text != 'false';
      }
      return actual != null;
    }
    if (actual == expected) return true;
    return actual?.toString() == expected.toString();
  }

  /// 分段选择键：声明了 `id` 时跨重建稳定，否则按节点实例区分（实现见渲染层）。
  String _segmentKey(V2SegmentedSpec node) => v2SegmentKey(node);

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
          const SizedBox(width: kIconTextGap),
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
    // 渲染表优先：已迁出的节点族在这里命中，未迁的继续走下面的 if 链。
    final tableRenderer = _v2Renderers[node.runtimeType];
    if (tableRenderer != null) {
      return tableRenderer(_renderEnv(dataMap), node, row);
    }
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
    throw StateError('Unsupported view node');
  }

  Color _toneColor(BuildContext context, String tone, {bool text = false}) {
    return _v2ToneColor(context, tone, text: text);
  }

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
  bool _isBlankViewWidget(Widget widget) => v2IsBlankViewWidget(widget);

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

bool _v2Bool(Object? raw, {bool fallback = false}) =>
    v2BoolValue(raw, fallback: fallback);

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
                                const SizedBox(width: kIconTextGap),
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
                                  const SizedBox(width: kIconTextGap),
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
                  if (spec.title != null) const SizedBox(width: kIconTextGap),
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

IconData _v2IconData(String name) => v2IconData(name);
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

List<String> _v2StringList(Object? raw) => v2StringList(raw);

List<String> _v2OrderedIds(List<String> defaultIds, Object? rawOrder) =>
    v2OrderedIds(defaultIds, rawOrder);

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
