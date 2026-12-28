/// 主框架：底部导航 + 顶部栏 + 全局同步入口。
library;

import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../plugins/app_plugins.dart';
import '../plugins/marketplace/plugin_store_service.dart';
import '../plugins/plugin_kernel.dart';
import '../plugins/ui_contracts.dart';
import 'settings_page.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'breakpoints.dart';
import 'external_plugin_page.dart';
import 'immersive.dart';
import 'widgets/ambient_background.dart';
import 'widgets/glass.dart';
import 'widgets/home_intent.dart';
import 'widgets/theme_page_kit.dart';

/// 旧版设置页序号（兼容历史调用）；新代码使用 [kSettingsTabId]。
const int kSettingsTab = 3;

/// 宿主保留的设置页稳定 id：由主干提供，不随业务插件停用而消失。
const String kSettingsTabId = 'settings';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  PluginStoreService? _externalStore;
  List<NavTabContribution> _externalTabs = const [];
  int _externalLoadGeneration = 0;

  static final NavTabContribution _settingsTab = NavTabContribution(
    id: kSettingsTabId,
    label: '设置',
    icon: Icons.settings_outlined,
    activeIcon: Icons.settings_rounded,
    order: 1000,
    builder: (_) => const SettingsPage(),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    appPlugins.addListener(_onPluginsChanged);
    // 不再弹「首次使用说明」弹窗：那份内容已经合并进 WelcomePage，
    // 用户在创建本地数据之前就滚完了。这里什么都不用做。
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bindExternalStore();
  }

  void _bindExternalStore() {
    final next = context.read<AppState>().pluginStore;
    if (identical(next, _externalStore)) return;
    _externalStore?.revision.removeListener(_onExternalPluginsChanged);
    _externalStore = next;
    _externalStore?.revision.addListener(_onExternalPluginsChanged);
    _refreshExternalTabs();
  }

  void _onExternalPluginsChanged() {
    if (mounted) _refreshExternalTabs();
  }

  Future<void> _refreshExternalTabs() async {
    final store = _externalStore;
    final generation = ++_externalLoadGeneration;
    if (store == null) {
      if (mounted) setState(() => _externalTabs = const []);
      return;
    }
    final storeRevision = store.revision.value;
    final tabs = <NavTabContribution>[];
    try {
      final installed = await store.listInstalled();
      for (final item in installed.where((item) => item.enabled)) {
        try {
          final plugin = await store.describeInstalled(item.pluginId);
          for (final c in plugin.manifest.contributes) {
            if (c.slot != 'ui.navTab' || c.id == null || c.label == null) {
              continue;
            }
            tabs.add(
              NavTabContribution(
                id: c.id!,
                label: c.label!,
                icon: _externalNavIcon(c.icon, false),
                activeIcon: _externalNavIcon(c.icon, true),
                order: c.order ?? 100,
                showAppBar: false,
                useTopSafeArea: true,
                builder: (_) => ExternalPluginPage(
                  // 商店热更新/回滚/重装后必须重建页面 State，避免缓存旧插件实例与旧权限清单。
                  key: ValueKey(
                    'external-plugin-${item.pluginId}-${item.activeVersion}-${c.view}-$storeRevision',
                  ),
                  pluginId: item.pluginId,
                  viewId: c.view,
                  store: store,
                ),
              ),
            );
          }
        } catch (_) {
          // 单个损坏/不兼容插件不阻塞其他外部导航贡献。
        }
      }
    } catch (_) {
      // 插件存储不可用时只隐藏外部标签。
    }
    if (!mounted || generation != _externalLoadGeneration) return;
    setState(() => _externalTabs = List.unmodifiable(tabs));
  }

  IconData _externalNavIcon(String? token, bool active) => switch (token) {
    'school' => active ? Icons.school_rounded : Icons.school_outlined,
    'grid' || 'apps' => active ? Icons.widgets_rounded : Icons.widgets_outlined,
    'chart' ||
    'insights' => active ? Icons.insights_rounded : Icons.insights_outlined,
    'calendar' =>
      active ? Icons.calendar_month_rounded : Icons.calendar_month_outlined,
    'sync' => Icons.sync_rounded,
    'star' => active ? Icons.star_rounded : Icons.star_outline_rounded,
    'home' => active ? Icons.home_rounded : Icons.home_outlined,
    _ => active ? Icons.extension_rounded : Icons.extension_outlined,
  };

  @override
  void dispose() {
    _externalStore?.revision.removeListener(_onExternalPluginsChanged);
    appPlugins.removeListener(_onPluginsChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onPluginsChanged() {
    if (mounted) setState(() {});
  }

  /// 业务页面完全由导航槽位决定；宿主仅保留设置壳并置于末位。
  List<NavTabContribution> _availableTabs() {
    final builtins = appPlugins.slot<NavTabContribution>(Slots.navTab);
    final contributed = <NavTabContribution>[...builtins, ..._externalTabs]
      ..sort((a, b) {
        final byOrder = a.order.compareTo(b.order);
        return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
      });
    final tabs = <NavTabContribution>[];
    final seen = <String>{kSettingsTabId};
    for (final tab in contributed) {
      if (seen.add(tab.id)) tabs.add(tab);
    }
    tabs.add(_settingsTab);
    return tabs;
  }

  int _resolveTabIndex(List<NavTabContribution> tabs, BrowsingState browsing) {
    final explicit = browsing.tabId;
    if (explicit != null) {
      final index = tabs.indexWhere((tab) => tab.id == explicit);
      if (index >= 0) return index;
      return 0; // 当前插件被停用：回到首个可用业务页或宿主设置。
    }
    const legacyIds = <int, String>{0: 'timetable', 3: kSettingsTabId};
    final legacy = browsing.tab;
    final legacyId = legacyIds[legacy];
    if (legacyId != null) {
      final index = tabs.indexWhere((tab) => tab.id == legacyId);
      if (index >= 0) return index;
    }
    return 0;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 切到后台时立即锁定，避免他人拿到手机直接看到课表与成绩。
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      context.read<AppState>().lock();
    }
  }

  void _goToTab(int index) {
    final tabs = _availableTabs();
    if (index < 0 || index >= tabs.length) return;
    // 切页就退出沉浸——用户换了页面，不该还看不到底栏。
    final s = context.read<AppState>();
    if (s.immersive) {
      s.exitImmersive();
      applyImmersiveSystemUi(false);
    }
    s.browsing.tab = index;
    s.browsing.tabId = tabs[index].id;
    setState(() {});
  }

  void _goToTabId(String id) {
    final index = _availableTabs().indexWhere((tab) => tab.id == id);
    if (index >= 0) _goToTab(index);
  }

  /// 底栏的一个普通格子。
  Widget _navItem(int index, List<NavTabContribution> tabs, int activeIndex) {
    final t = tabs[index];
    final active = activeIndex == index;
    return GestureDetector(
      onTap: () => _goToTab(index),
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            active ? t.activeIcon : t.icon,
            size: 22,
            color: active ? AppTheme.accent : AppTheme.textSecondary,
          ),
          const SizedBox(height: 3),
          Semantics(
            label: t.label,
            selected: active,
            button: true,
            child: Text(
              t.label,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.1,
                fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                color: active ? AppTheme.accent : AppTheme.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 侧边导航栏（平板横屏 / 桌面）。
  ///
  /// 展开模式显示图标 + 文字，紧凑模式只显示图标。
  /// 宽度按断点决定：expanded 用 NavigationRail 默认宽，
  /// large 以上展开成带文字的宽栏。
  Widget _buildRail(
    AppState state,
    Breakpoint bp,
    List<NavTabContribution> tabs,
    int activeIndex,
  ) {
    return GlassContainer(
      enabled: state.glassEffect,
      blur: state.glassBlur,
      opacity: state.glassOpacity,
      // 圆角与卡片、弹窗统一到主题页的 24：之前这里没传，玻璃侧栏是直角，
      // 和同屏的 24 圆角卡片并排看着像两个体系。
      borderRadius: BorderRadius.circular(kCardRadius),
      child: NavigationRail(
        selectedIndex: activeIndex,
        onDestinationSelected: _goToTab,
        extended: bp.railExtended,
        labelType: bp.railExtended
            ? NavigationRailLabelType.none
            : NavigationRailLabelType.all,
        backgroundColor: state.glassEffect ? Colors.transparent : null,
        leading: bp.railExtended
            ? Padding(
                // 上下等距：之前 20/8 让侧栏标题看起来偏上。
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Text(
                  '格新校园',
                  style: AppTheme.title.copyWith(fontSize: 16),
                ),
              )
            : const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Icon(Icons.school_rounded, size: 22),
              ),
        destinations: [
          for (final t in tabs)
            NavigationRailDestination(
              icon: Icon(t.icon),
              selectedIcon: Icon(t.activeIcon),
              label: Text(t.label),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    context.select(
      (AppState s) => (
        s.glassEffect,
        s.glassBlur,
        s.glassOpacity,
        s.immersive,
        s.browsing.segment,
        s.browsing.tab,
        s.animationSpeed,
        s.profile.name,
        s.profile.className,
        s.profile.major,
      ),
    );
    final tabs = _availableTabs();
    final activeIndex = _resolveTabIndex(tabs, state.browsing);
    final activeTab = tabs[activeIndex];
    final browsing = state.browsing;
    if (browsing.tab != activeIndex || browsing.tabId != activeTab.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final current = context.read<AppState>();
        current.browsing.tab = activeIndex;
        current.browsing.tabId = activeTab.id;
      });
    }
    final bp = Breakpoint.of(context);

    // 内容区（不含底栏）
    final content = SafeArea(
      // 沉浸时**仍然**保留顶部安全区。
      //
      // 之前沉浸把 top 置 false，课表第一个节次顶到前置摄像头开孔和
      // 屏幕圆角下面，被切掉一截——用户反馈「沉浸后反而信息被遮挡」
      // 就是这个。摄像头和圆角是物理限制，藏状态栏解决不了。
      top: activeTab.useTopSafeArea,
      bottom: false,
      child: Row(
        children: [
          if (bp.useSideRail) _buildRail(state, bp, tabs, activeIndex),
          Expanded(
            child: Stack(
              children: [
                IndexedStack(
                  index: activeIndex,
                  children: [
                    for (var i = 0; i < tabs.length; i++)
                      KeyedSubtree(
                        key: ValueKey('plugin-tab-${tabs[i].id}'),
                        child: TickerMode(
                          enabled: i == activeIndex,
                          child: tabs[i].builder(context),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );

    // 浮动底栏。
    //
    // 不再放 bottomNavigationBar 槽位：那个槽位把 body 压缩到
    // 「屏幕 - 底栏」，内容永远到不了底栏下面，玻璃层下面是空背景，
    // 模糊纯色等于没效果。用 Stack 浮上去，内容就能透出来。
    // 悬浮胶囊底栏。
    //
    // 不是「贴着屏幕底边的浮动」——那样看起来仍是普通底栏。
    // 真正悬浮是：左右留边、底部抬起、四角圆角、投影浮起，
    // 能透出下面的课表内容。
    final navBar = bp.useSideRail
        ? null
        : Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              MediaQuery.paddingOf(context).bottom + kBottomNavGap,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(kCardRadius),
                // 投影要够重才有「浮起来」的感觉。
                // 之前 alpha 0.10 / blur 20 在浅色背景上几乎看不出，
                // 配合圆角一起被用户形容成「完全看不出来」。
                boxShadow: [
                  BoxShadow(
                    color: Theme.of(
                      context,
                    ).colorScheme.shadow.withValues(alpha: 0.16),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: GlassContainer(
                enabled: state.glassEffect,
                blur: state.glassBlur,
                opacity: state.glassOpacity,
                borderRadius: BorderRadius.circular(kCardRadius),
                // 不再套第二层 ClipRRect：GlassContainer 已经按同一个
                // 圆角裁剪，双层裁剪在圆角处会叠出半像素锯齿。
                child: SizedBox(
                  height: 66,
                  child: Row(
                    children: [
                      // 导航完全由 NavTabContribution 决定；AI 助手与其他
                      // 原生/第三方页面一样是普通入口，不再有悬浮球特例。
                      for (var i = 0; i < tabs.length; i++)
                        Expanded(child: _navItem(i, tabs, activeIndex)),
                    ],
                  ),
                ),
              ),
            ),
          );

    // 页面骨架：内容 + 浮动底栏叠在一起，底色由外面按玻璃开关选择。
    final shell = Stack(
      children: [
        content,
        if (navBar != null)
          // 沉浸模式下底栏向下滑出屏幕。
          //
          // AnimatedSlide 而不是直接移除：滑出有过渡，用户能看出
          // 是「隐藏」而不是「消失」。
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              ignoring: state.immersive,
              child: AnimatedSlide(
                duration: scaleDuration(const Duration(milliseconds: 200)),
                curve: Curves.easeOutCubic,
                offset: state.immersive ? const Offset(0, 1.4) : Offset.zero,
                child: navBar,
              ),
            ),
          ),
      ],
    );

    return HomePageIntent(
      goToTab: _goToTab,
      goToTabId: _goToTabId,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        // 键盘弹出时不压缩 body。
        //
        // 课表是按「可用高度 ÷ 12 节」算格子高度的，body 一被压缩，
        // 格子高度骤减、课程名放不下，整片课表报 OVERFLOWED。
        // AI 面板自己用 viewInsets 避让键盘，不需要 Scaffold 帮忙。
        resizeToAvoidBottomInset: false,
        // 让 body 延伸到顶栏后面。
        //
        // 这是顶栏能做出「渐变模糊」的前提：BackdropFilter 模糊的是
        // 它背后的东西，而顶栏背后原本什么也没有（body 从顶栏下方开始），
        // 模糊出来就是一片灰黑——用户看到的「黑乎乎」正是这么来的。
        // 背景铺到顶栏后面，模糊才有内容可采。
        extendBodyBehindAppBar: true,
        appBar: activeTab.showAppBar
            ? _GlassTopBar(
                state: state,
                title:
                    activeTab.headerBuilder?.call(context) ??
                    Text(activeTab.label),
              )
            : null,
        body: state.glassEffect
            // 开玻璃：底色由 AmbientBackground 的色斑提供——玻璃必须
            // 背后有内容可透，铺一层实渐变会把光斑盖掉，玻璃退化成白板。
            ? AmbientBackground(child: shell)
            // 关玻璃：用主题页同款渐变，一级 tab 与二级页底色一致。
            // 之前这里是纯 scaffoldBackgroundColor，两个层级看着不是一套。
            : ThemePageBackdrop(child: shell),
      ),
    );
  }
}

/// 顶栏玻璃层。
///
/// ## 为什么不用 ShaderMask 做渐变遮罩
///
/// 第一版是 `ShaderMask(dstIn) + BackdropFilter` —— 模糊强度按竖直渐变
/// 减弱，理论上是标准做法。真机上一测：**遮罩完全没生效**，列表滚上来
/// 时卡片标题和「设置」叠在一起。
///
/// 设备用的是 Impeller（Vulkan）后端，这个组合在 Impeller 上不可靠。
///
/// 改用「模糊 + 渐变底色」：模糊是均匀的（顶栏只有 76px，均匀模糊看不出
/// 边界），底色从顶部实色渐变到透明，负责做出「内容逐渐消失」的观感。
/// 这也是 Material 自己的 AppBar 在滚动时的做法。
class _ProgressiveGlass extends StatelessWidget {
  const _ProgressiveGlass({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;

    // 顶栏的底色比普通玻璃更实。
    //
    // 直接用 glassTint（0.32~0.46 不透明度）的后果是：列表滚上来时
    // 卡片标题透过顶栏和「设置」两个字叠在一起，看着像渲染错位。
    // 浮动卡片可以透，标题栏不行——它上面永远压着必须看清的文字。
    final base = dark
        ? Theme.of(context).colorScheme.surfaceContainer
        : Theme.of(context).colorScheme.surface;
    final tint = base.withValues(
      // 用户把不透明度拉高时跟着变实，但底噪不低于 0.82。
      alpha: (0.82 + state.glassOpacity * 0.14).clamp(0.0, 1.0),
    );

    // 渐变色层：顶部实、底部透。
    final veil = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [tint, tint, tint.withValues(alpha: 0)],
          // 上 62% 完全不透——这一段盖住状态栏和标题，内容滚到这里
          // 必须被彻底遮住；之后 38% 淡出，底边不留硬边。
          stops: const [0.0, 0.62, 1.0],
        ),
      ),
    );

    if (!GlassContainer.blurSupported) return veil;

    final sigma = state.glassBlur.clamp(0.0, 40.0);
    // ClipRect 不能省。
    //
    // BackdropFilter 会把模糊应用到「从自己往上直到最近的裁剪边界」
    // 的所有已绘制内容。不裁剪的话，它会把整屏都糊掉——实测就是这样，
    // 打开后整页变成一片模糊，内容全看不见。
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: veil,
      ),
    );
  }
}

/// 玻璃顶栏。
///
/// ## 为什么不用 GlassContainer 包 AppBar
///
/// [GlassContainer] 是给**浮动层**设计的：圆角、四边描边、均匀着色。
/// 套在顶栏上有三个问题：
///
///   1. 四边描边在屏幕上只剩底边那条线——用户看到的就是「边界一条线」；
///   2. 均匀模糊在顶栏底部是硬切，列表滚上来时内容突然被切开；
///   3. 均匀色调让顶栏整块发灰。
///
/// 顶栏要的是另一种东西：**上浓下淡的渐进模糊**——顶部完全不透明保证
/// 文字可读，越往下越透，直到和内容自然融合。这就是 iOS 导航栏的做法。
class _GlassTopBar extends StatelessWidget implements PreferredSizeWidget {
  const _GlassTopBar({required this.state, required this.title});

  final AppState state;
  final Widget title;

  /// 比标准工具栏高 20px。
  ///
  /// 多出来的部分是给渐变用的：模糊和底色在最后 44px 里淡出，
  /// 内容滚上来是「慢慢化掉」而不是「被一刀切」。高度就是
  /// kToolbarHeight 的话过渡区只有 26px，肉眼几乎看不出渐变。
  static const double _toolbarHeight = 48;
  static const double _extraFadeHeight = kTopBarExtraFade;

  @override
  Size get preferredSize =>
      const Size.fromHeight(_toolbarHeight + _extraFadeHeight);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final appBar = AppBar(
      toolbarHeight: _toolbarHeight,
      // 与二级页 ThemePageScaffold 对齐：居中、20/w700、onSurface 标题色。
      // 之前没居中也没约束字重，一级 tab 和二级页的标题看起来是两个体系。
      centerTitle: true,
      titleSpacing: 18,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: AppTheme.titleLarge.copyWith(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
      ),
      // 玻璃模式下 AppBar 自己完全透明，底色和模糊由下面那层画；
      // 非玻璃模式取主题页渐变的第一个色，和 body 的渐变底连成一片。
      backgroundColor: state.glassEffect
          ? Colors.transparent
          : themePageBackdropColors(context).first,
      surfaceTintColor: Colors.transparent,
      title: title,
      // 同步入口统一收在「设置 → 数据源」，各页标题栏不再放重复按钮。
      actions: const [SizedBox(width: 8)],
    );

    if (!state.glassEffect) return appBar;

    return Stack(
      children: [
        Positioned.fill(child: _ProgressiveGlass(state: state)),
        appBar,
      ],
    );
  }
}

/// 上浓下淡的玻璃层。
///
/// 用 [ShaderMask] + `BlendMode.dstIn` 把模糊层按竖直渐变裁掉：
/// 顶部 alpha 1（完整模糊 + 底色），底部 alpha 0（完全透）。
/// 这样顶栏底边没有硬边界，列表滚上去是慢慢化掉的。
