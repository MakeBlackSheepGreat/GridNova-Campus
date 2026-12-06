/// 主框架：底部导航 + 顶部栏 + 全局同步入口。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../sync/sync_engine.dart';
import 'exams_page.dart';
import 'grades_page.dart';
import 'settings_page.dart';
import 'campus_hub_page.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'timetable_page.dart';
import 'widgets/captcha_dialog.dart';
import 'breakpoints.dart';
import 'widgets/ambient_background.dart';
import 'widgets/glass.dart';
import 'widgets/home_intent.dart';

/// 「设置」页的索引——数据源、账号登录都在这一页。
///
/// 抽成顶层常量是因为之前有多处硬编码 `goToTab(3)`，
/// 而 3 是「综合」页，点「手机号登录」会跳到错误的地方。
///
/// tab 顺序：0 课表 / 1 成绩 / 2 考试 / 3 综合 / 4 设置
const int kSettingsTab = 4;

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  int _tab = 0;

  static const _tabs = [
    (label: '课表', icon: Icons.calendar_view_week_outlined, active: Icons.calendar_view_week_rounded),
    (label: '成绩', icon: Icons.insights_outlined, active: Icons.insights_rounded),
    (label: '考试', icon: Icons.event_note_outlined, active: Icons.event_note_rounded),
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
    setState(() => _tab = index);
  }

  Future<void> _sync() async {
    final state = context.read<AppState>();

    // 学校所有系统共用统一身份认证，没有会话就先引导登录。
    if (!state.isAuthenticated) {
      _snack('请先验证手机号登录统一身份认证');
      _goToTab(kSettingsTab);
      return;
    }

    final enabled = state.sources.where((s) => s.enabled).toList();
    if (enabled.isEmpty) {
      _snack('还没有启用的数据源，请先到「数据源」打开要同步的系统');
      _goToTab(kSettingsTab);
      return;
    }

    final outcome = await state.sync(
      onCaptcha: (challenge) => showCaptchaDialog(context, challenge),
    );
    if (!mounted) return;
    if (outcome != null) {
      _snack(outcome.summary);
      if (outcome.needsLogin) {
        // 会话过期，直接把用户带到登录入口。
        Future<void>.delayed(const Duration(milliseconds: 600), () {
          if (mounted) _goToTab(kSettingsTab);
        });
      }
    } else if (state.statusMessage != null) {
      _snack(state.statusMessage!);
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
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
    final progress = state.syncProgress;
    final syncing = progress != null;
    final bp = Breakpoint.of(context);

    // 内容区（不含底栏）
    final content = SafeArea(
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
                    TimetablePage(onSync: _sync),
                    GradesPage(),
                    ExamsPage(),
                    CampusHubPage(),
                    SettingsPage(),
                  ],
                ),
                if (syncing) _SyncBar(progress: progress),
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
    final navBar = bp.useSideRail
        ? null
        : GlassContainer(
            enabled: state.glassEffect,
            blur: state.glassBlur,
            opacity: state.glassOpacity,
            child: NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: _goToTab,
              backgroundColor: state.glassEffect ? Colors.transparent : null,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              destinations: [
                for (final t in _tabs)
                  NavigationDestination(
                    icon: Icon(t.icon),
                    selectedIcon: Icon(t.active),
                    label: t.label,
                  ),
              ],
            ),
          );

    return HomePageIntent(
      goToTab: _goToTab,
      child: Scaffold(
        backgroundColor: Colors.transparent,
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
                actions: [
                  if (_tab == 1 || _tab == 2)
                    IconButton(
                      tooltip: '同步教务系统',
                      onPressed: syncing ? null : _sync,
                      icon: syncing
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: AppTheme.accent),
                            )
                          : Icon(Icons.sync_rounded,
                              size: 21, color: AppTheme.textSecondary),
                    ),
                  const SizedBox(width: 4),
                ],
              ),
                ),
              ),
        body: AmbientBackground(
          child: Stack(
            children: [
              content,
              if (navBar != null)
                Positioned(left: 0, right: 0, bottom: 0, child: navBar),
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
    return Text(['', '成绩', '考试安排', '综合', '设置'][tab]);
  }
}

class _SyncBar extends StatelessWidget {
  const _SyncBar({required this.progress});

  final SyncProgress progress;

  @override
  Widget build(BuildContext context) {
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
