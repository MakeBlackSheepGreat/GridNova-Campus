/// 主框架：底部导航 + 顶部栏 + 全局同步入口。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../sync/sync_engine.dart';
import 'grades_page.dart';
import 'settings_page.dart';
import 'campus_hub_page.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'timetable_page.dart';
import 'breakpoints.dart';
import 'immersive.dart';
import 'widgets/ambient_background.dart';
import 'widgets/ai_orb.dart';
import 'widgets/glass.dart';
import 'widgets/home_intent.dart';

/// 「设置」页的索引——数据源、账号登录都在这一页。
///
/// 抽成顶层常量是因为之前有多处硬编码 `goToTab(3)`，
/// 而 3 是「综合」页，点「手机号登录」会跳到错误的地方。
///
/// tab 顺序：0 课表 / 1 成绩 / 2 考试 / 3 综合 / 4 设置
const int kSettingsTab = 3;

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  int _tab = 0;

  /// 底栏 4 格。
  ///
  /// 考试页并进了成绩页（用分段切换），腾出的位置给 AI 精灵球。
  /// 顺序：课表 / 成绩 / [AI] / 综合 / 设置，AI 插在中间。
  static const _tabs = [
    (label: '课表', icon: Icons.calendar_view_week_outlined, active: Icons.calendar_view_week_rounded),
    (label: '成绩', icon: Icons.insights_outlined, active: Icons.insights_rounded),
    (label: '综合', icon: Icons.apps_outlined, active: Icons.apps_rounded),
    (label: '设置', icon: Icons.settings_outlined, active: Icons.settings_rounded),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // 不再弹「首次使用说明」弹窗：那份内容已经合并进 WelcomePage，
    // 用户在创建本地数据之前就滚完了。这里什么都不用做。
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 切到后台时立即锁定，避免他人拿到手机直接看到课表与成绩。
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      context.read<AppState>().lock();
    }
  }

  void _goToTab(int index) {
    if (index < 0 || index >= _tabs.length) return;
    // 切页就退出沉浸——用户换了页面，不该还看不到底栏。
    final s = context.read<AppState>();
    if (s.immersive) {
      s.exitImmersive();
      applyImmersiveSystemUi(false);
    }
    setState(() => _tab = index);
  }

  /// 打开 AI 精灵球面板。
  Future<void> _openAi() async {
    await showAiOrbSheet(context);
  }

  /// 底栏的一个普通格子。
  Widget _navItem(int index) {
    final t = _tabs[index];
    final active = _tab == index;
    return GestureDetector(
      onTap: () => _goToTab(index),
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            active ? t.active : t.icon,
            size: 22,
            color: active ? AppTheme.accent : AppTheme.textSecondary,
          ),
          const SizedBox(height: 3),
          Text(
            t.label,
            style: TextStyle(
              fontSize: 10.5,
              height: 1.1,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              color: active ? AppTheme.accent : AppTheme.textSecondary,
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
  Widget _buildRail(AppState state, Breakpoint bp) {
    return GlassContainer(
      enabled: state.glassEffect,
      blur: state.glassBlur,
      opacity: state.glassOpacity,
      child: NavigationRail(
        selectedIndex: _tab,
        onDestinationSelected: _goToTab,
        extended: bp.railExtended,
        labelType: bp.railExtended
            ? NavigationRailLabelType.none
            : NavigationRailLabelType.all,
        backgroundColor:
            state.glassEffect ? Colors.transparent : null,
        leading: bp.railExtended
            ? Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                child: Text(
                  '西科小格子',
                  style: AppTheme.title.copyWith(fontSize: 16),
                ),
              )
            : const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Icon(Icons.school_rounded, size: 22),
              ),
        destinations: [
          for (final t in _tabs)
            NavigationRailDestination(
              icon: Icon(t.icon),
              selectedIcon: Icon(t.active),
              label: Text(t.label),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final bp = Breakpoint.of(context);

    // 内容区（不含底栏）
    final content = SafeArea(
      // 沉浸时**仍然**保留顶部安全区。
      //
      // 之前沉浸把 top 置 false，课表第一个节次顶到前置摄像头开孔和
      // 屏幕圆角下面，被切掉一截——用户反馈「沉浸后反而信息被遮挡」
      // 就是这个。摄像头和圆角是物理限制，藏状态栏解决不了。
      top: _tab == 0,
      bottom: false,
      child: Row(
        children: [
          if (bp.useSideRail) _buildRail(state, bp),
          Expanded(
            child: Stack(
              children: [
                IndexedStack(
                  index: _tab,
                  children: [
                    const TimetablePage(),
                    GradesPage(),
                    CampusHubPage(),
                    SettingsPage(),
                  ],
                ),
                // 有没有进度由它自己判断，这里无条件放进去。
                const _SyncBar(),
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
              // 底部抬起：手势条高度 + 6，留一点悬浮感但不浪费空间
              MediaQuery.paddingOf(context).bottom + 6,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                // 投影要够重才有「浮起来」的感觉。
                // 之前 alpha 0.10 / blur 20 在浅色背景上几乎看不出，
                // 配合圆角一起被用户形容成「完全看不出来」。
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.16),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: GlassContainer(
                enabled: state.glassEffect,
                blur: state.glassBlur,
                opacity: state.glassOpacity,
                borderRadius: BorderRadius.circular(26),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(26),
                  child: SizedBox(
                    height: 66,
                    child: Row(
                      children: [
                        // 前两格：课表 / 成绩
                        for (var i = 0; i < 2; i++)
                          Expanded(child: _navItem(i)),
                        // 中间：AI 精灵球
                        Expanded(
                          child: AiOrb(
                            onTap: _openAi,
                            // 长按说完话，把识别结果带进面板并直接解析。
                            onVoiceResult: (text) =>
                                showAiOrbSheet(context, initialText: text),
                          ),
                        ),
                        // 后两格：综合 / 设置
                        for (var i = 2; i < _tabs.length; i++)
                          Expanded(child: _navItem(i)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );

    return HomePageIntent(
      goToTab: _goToTab,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        // 键盘弹出时不压缩 body。
        //
        // 课表是按「可用高度 ÷ 12 节」算格子高度的，body 一被压缩，
        // 格子高度骤减、课程名放不下，整片课表报 OVERFLOWED。
        // AI 面板自己用 viewInsets 避让键盘，不需要 Scaffold 帮忙。
        resizeToAvoidBottomInset: false,
        appBar: _tab == 0
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(kToolbarHeight),
                child: GlassContainer(
                  enabled: state.glassEffect,
                  blur: state.glassBlur,
                  opacity: state.glassOpacity,
                  child: AppBar(
                titleSpacing: 18,
                elevation: 0,
                scrolledUnderElevation: 0,
                // 玻璃模式：AppBar 自身透明，外层包 GlassContainer，
                // 让列表内容从下面透上来。
                backgroundColor: state.glassEffect
                    ? Colors.transparent
                    : AppTheme.bg,
                title: _HeaderTitle(tab: _tab, state: state),
                // 同步入口统一收在「设置 → 数据源」，
                // 各页标题栏不再放重复按钮——数据源页有轻量/全量两个
                // 明确选项，比这里的单个图标更清楚。
                actions: const [SizedBox(width: 8)],
              ),
                ),
              ),
        body: AmbientBackground(
          child: Stack(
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
                    offset:
                        state.immersive ? const Offset(0, 1.4) : Offset.zero,
                    child: navBar,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderTitle extends StatelessWidget {
  const _HeaderTitle({required this.tab, required this.state});

  final int tab;
  final AppState state;

  @override
  Widget build(BuildContext context) {
    if (tab == 0) {
      final profile = state.profile;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            profile.name?.isNotEmpty == true ? profile.name! : '课程表',
            style: AppTheme.titleLarge.copyWith(fontSize: 21),
          ),
          if (profile.className?.isNotEmpty == true || profile.major?.isNotEmpty == true)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                [profile.className, profile.major].where((e) => e != null && e.isNotEmpty).join(' · '),
                style: AppTheme.caption.copyWith(fontSize: 11, color: AppTheme.textTertiary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      );
    }
    // 4 格：课表(0) 无 AppBar，其余按顺序。
    // 考试已并入成绩页，不再有独立标题。
    return Text(['', '成绩', '综合', '设置'][tab]);
  }
}

/// 同步进度条。
///
/// **自己订阅**进度，而不是从外面把 `progress` 传进来。
///
/// 同步时 `syncProgress` 每秒更新十几次，之前它在 `HomePage.build` 里读，
/// 于是整个 home（含课表、成绩、综合、设置四个页面壳）跟着重建——这是
/// 同步时最明显的卡顿来源。现在进度变化只重建这个小条。
class _SyncBar extends StatelessWidget {
  const _SyncBar();

  @override
  Widget build(BuildContext context) {
    final progress =
        context.select<AppState, SyncProgress?>((s) => s.syncProgress);
    if (progress == null) return const SizedBox.shrink();
    return Positioned(
      left: 12,
      right: 12,
      bottom: 12,
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
        elevation: 6,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.outline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 13,
                    height: 13,
                    child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accent),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      progress.sourceLabel.isEmpty ? '正在同步' : progress.sourceLabel,
                      style: AppTheme.body.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (progress.total > 1)
                    Text(
                      '${progress.index + 1}/${progress.total}',
                      style: AppTheme.caption.copyWith(color: AppTheme.textTertiary),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                progress.message,
                style: AppTheme.caption.copyWith(fontSize: 11.5),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: progress.overall,
                  minHeight: 2.5,
                  backgroundColor: AppTheme.surface,
                  color: AppTheme.accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
