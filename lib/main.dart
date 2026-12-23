/// GridNova Campus 入口。
///
/// 完全本地运行：不注册任何网络监听、不上报任何遥测。
/// 默认应用只管理本地个人数据；扩展数据由用户安装并授权的第三方插件提供。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'data/vault.dart';
import 'core/app_version.dart';
import 'debug/debug_recorder.dart';
import 'ui/home_page.dart';
import 'ui/state/app_state.dart';
import 'ui/theme.dart';
import 'ui/welcome_page.dart';
import 'platform/platform_bridge.dart';
import 'update/update_runtime.dart';
import 'update/update_controller.dart';
import 'update/update_models.dart';
import 'ui/update_page.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppTheme.surface,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  // 仅 debug 版：初始化真机调试记录目录。
  // 版本号：从 pubspec.yaml 读，全项目唯一来源
  await AppVersion.load();
  await DebugRecorder.init();

  final updates = createLiveUpdateController();
  final state = AppState(updates: updates);
  final initialRoute =
      WidgetsBinding.instance.platformDispatcher.defaultRouteName;
  if (initialRoute == '/campus') {
    state.browsing.tab = 2;
    state.browsing.tabId = 'hub';
  }
  if (initialRoute == '/timetable') {
    state.browsing.tab = 0;
    state.browsing.tabId = 'timetable';
  }
  PlatformBridge.listenForWidgetNavigation((route) {
    if (route == '/campus') {
      state.browsing.tab = 2;
      state.browsing.tabId = 'hub';
    }
    if (route == '/timetable') {
      state.browsing.tab = 0;
      state.browsing.tabId = 'timetable';
    }
    state.refreshUi();
  });
  state.addListener(state.refreshHomeWidgets);
  runApp(
    ChangeNotifierProvider<AppState>.value(
      value: state,
      child: const GridNovaApp(),
    ),
  );
  // 初始化放到首帧之后，避免启动白屏。
  await state.init();
  state.startPluginBackgroundTasks();
}

class GridNovaApp extends StatelessWidget {
  const GridNovaApp({super.key});

  @override
  Widget build(BuildContext context) {
    context.select(
      (AppState s) => (
        s.themeMode,
        s.md3Theme,
        s.customSeedColorValue,
        s.currentCustomTheme,
        s.predictiveBack,
        s.bounceEffect,
        s.fontScale,
        s.pageTransition,
        s.animationSpeed,
        s.showScrollIndicator,
      ),
    );
    final state = context.read<AppState>();
    final mode = switch (state.themeMode) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    };

    // 调色板必须在这里同步：AppTheme 的颜色是可变静态字段，
    // 切换主题时先按实际生效的亮度写进去，再让下面的 builder 重建。
    //
    // 除了亮度，还得把「用哪个种子色」也同步过来。这三个是顶层变量，
    // 之前只在「打开防护库」那一条路径里写过一次：
    //
    //     app_state.dart  activeMd3Theme = Md3Theme.fromName(...)
    //
    // 设备绑定解锁走的是另一条路径，没执行那段，于是冷启动时
    // activeMd3Theme 一直是默认的蓝色——用户看到的就是「清后台后
    // 颜色回归默认蓝，要再点一下主题才恢复」（收集表 #17）。
    //
    // 这里每次重建都同步一次，写的是同一个值，代价可以忽略。
    activeMd3Theme = state.md3Theme;
    final seedValue = state.customSeedColorValue;
    customSeedColor = seedValue;
    activeCustomTheme = state.currentCustomTheme;

    final effective = mode == ThemeMode.system
        ? MediaQuery.platformBrightnessOf(context)
        : (mode == ThemeMode.light ? Brightness.light : Brightness.dark);
    AppTheme.apply(effective);

    // 不再传 accentColor：颜色由 MD3 色板统一决定，
    // 传旧字段会把角色色覆盖掉，导致 Scaffold 走 MD3、
    // 底栏却还是旧蓝色，两套配色并存。
    return MaterialApp(
      // 这里曾经用 key 绑定主题状态来强制整棵树重建，
      // 但换 key 会把 Navigator 的路由栈一起重置——
      // 用户在设置页切换主题，会被弹回课表页。
      //
      // 现在改成让页面读 Theme.of(context)（见各页 Scaffold），
      // Flutter 的 InheritedWidget 机制会自动重建，
      // 既不用重置路由，也能拿到新配色。
      title: 'GridNova Campus',
      debugShowCheckedModeBanner: false,
      themeMode: mode,
      darkTheme: AppTheme.dark(predictiveBack: state.predictiveBack),
      theme: AppTheme.light(predictiveBack: state.predictiveBack),
      home: const _Root(),
      // 边界回弹：关闭时用 ClampingScrollPhysics，
      // 滚到头就停住，没有 iOS 那种橡皮筋效果。
      scrollBehavior: state.bounceEffect
          ? null
          : const _ClampingScrollBehavior(),
      builder: (context, child) {
        // 字号缩放：用户设置值 × 系统无障碍缩放，相乘后再夹紧，
        // 避免超大字号撕裂课表网格。
        final mq = MediaQuery.of(context);
        final system = mq.textScaler.scale(14) / 14;
        final factor = (state.fontScale * system).clamp(0.85, 1.4);
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(factor)),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}

class _Root extends StatefulWidget {
  const _Root();

  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> with WidgetsBindingObserver {
  bool _background = false;
  AppUpdateController? _updates;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = context.read<AppState>().updates;
    if (identical(next, _updates)) return;
    _updates?.removeListener(_onUpdateChanged);
    _updates = next;
    _updates?.addListener(_onUpdateChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onUpdateChanged());
  }

  void _onUpdateChanged() {
    if (!mounted) return;
    final updates = _updates;
    if (updates == null || !updates.shouldPromptUpdate) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showUpdatePrompt();
    });
  }

  Future<void> _showUpdatePrompt() async {
    if (!mounted) return;
    final updates = _updates;
    final prompt = updates?.takePrompt();
    if (prompt == null || !mounted) return;
    final view = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTheme.surfaceHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: AppTheme.outline),
        ),
        title: Row(
          children: [
            Icon(Icons.new_releases_rounded, color: AppTheme.accent, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '发现新版本 v${prompt.release.version}',
                style: AppTheme.title.copyWith(fontSize: 17),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 330,
          child: Text(
            '当前版本 v${prompt.currentVersion}。\n'
            '已从 ${prompt.release.source.label} 检测到新版本，可以查看更新说明并下载。\n\n'
            '升级不会清除本机的课表、成绩和加密保险库。',
            style: AppTheme.body.copyWith(fontSize: 13, height: 1.65),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('稍后'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('查看更新'),
          ),
        ],
      ),
    );
    if (view == true && mounted) {
      await showUpdatePage(context);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _background = true;
    } else if (state == AppLifecycleState.resumed && _background) {
      _background = false;
      context.read<AppState>().onForeground();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _updates?.removeListener(_onUpdateChanged);
    super.dispose();
  }

  /// 已经自动重开过一次就不再重试，避免设备密钥缺失时无限循环。
  bool _autoReopenTried = false;

  @override
  Widget build(BuildContext context) {
    context.select(
      (AppState s) => (
        s.initialized,
        s.vaultState,
        s.browsing,
        s.vaultState == VaultState.locked && s.busy,
        s.vaultState == VaultState.locked ? s.statusMessage : null,
      ),
    );
    final state = context.read<AppState>();

    if (!state.initialized) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: AppTheme.accent,
            ),
          ),
        ),
      );
    }

    if (state.vaultState == VaultState.unlocked) {
      _autoReopenTried = false;
      // 不能加 const：const 会让 Flutter 跳过这棵子树的重建，
      // 主题切换时 HomePage 内部的 NavigationBar 不会重新读 Theme，
      // 于是底栏还停留在旧配色——就是「切换明暗后错色」的表现。
      return PageStorage(
        key: ObjectKey(state.browsing),
        bucket: state.browsing.bucket,
        child: HomePage(),
      );
    }

    // 设备绑定模式下没有密码：锁定只是清掉内存，
    // 从后台切回来应该自动重新打开，而不是让用户看到"打不开"。
    if (state.vaultState == VaultState.locked &&
        !_autoReopenTried &&
        !state.busy) {
      _autoReopenTried = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || state.vaultState != VaultState.locked) return;
        state.openVault().whenComplete(() {
          // 同一帧内失败时 busy 可能已恢复初值，仍需离开加载界面。
          if (mounted && state.vaultState == VaultState.locked) setState(() {});
        });
      });
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: AppTheme.accent,
            ),
          ),
        ),
      );
    }

    return const WelcomePage();
  }
}

/// 无回弹的滚动行为。
///
/// 默认的 MaterialScrollBehavior 在 Android 上已经是 Clamping，
/// 但在 iOS / macOS 上会带橡皮筋回弹。这个类强制所有平台都用 Clamping。
class _ClampingScrollBehavior extends MaterialScrollBehavior {
  const _ClampingScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const ClampingScrollPhysics();
}
