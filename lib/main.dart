/// SWUST Black 入口。
///
/// 完全本地运行：不注册任何网络监听、不上报任何遥测。
/// 唯一的外联发生在用户主动点击「同步」时，且只发往用户自己配置的教务系统域名。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'data/vault.dart';
import 'debug/debug_recorder.dart';
import 'ui/home_page.dart';
import 'ui/state/app_state.dart';
import 'ui/theme.dart';
import 'ui/welcome_page.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: AppTheme.surface,
    systemNavigationBarIconBrightness: Brightness.light,
  ));

  // 仅 debug 版：初始化真机调试记录目录。
  await DebugRecorder.init();

  final state = AppState();
  runApp(
    ChangeNotifierProvider<AppState>.value(
      value: state,
      child: const SwustBlackApp(),
    ),
  );
  // 初始化放到首帧之后，避免启动白屏。
  await state.init();
}

class SwustBlackApp extends StatelessWidget {
  const SwustBlackApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AppState>(
      builder: (context, state, _) {
        final mode = switch (state.themeMode) {
          'light' => ThemeMode.light,
          'system' => ThemeMode.system,
          _ => ThemeMode.dark,
        };

        // 调色板必须在这里同步：AppTheme 的颜色是可变静态字段，
        // 切换主题时先按实际生效的亮度写进去，再让下面的 builder 重建。
        final effective = mode == ThemeMode.system
            ? MediaQuery.platformBrightnessOf(context)
            : (mode == ThemeMode.light ? Brightness.light : Brightness.dark);
        AppTheme.apply(effective);

        // 不再传 accentColor：颜色由 MD3 色板统一决定，
        // 传旧字段会把角色色覆盖掉，导致 Scaffold 走 MD3、
        // 底栏却还是旧蓝色，两套配色并存。
        return MaterialApp(
          // key 绑定主题与配色方案。
          //
          // 全项目有 24 处直接读 AppTheme.bg / surface 这类静态字段
          //（Scaffold 背景、卡片底色等），它们不经过 Theme.of(context)，
          // 所以主题切换时 Flutter 的重建机制覆盖不到。
          //
          // 之前的表现：切到深色后卡片变深了，但页面背景还是浅的——
          // 因为 Scaffold 是在旧主题下渲染的，setState 只重建了子组件。
          //
          // 换 key 会让整棵树重新挂载，所有静态字段都读到新值。
          // 代价是丢失滚动位置，但主题切换本身是低频操作，可以接受。
          key: ValueKey('${AppTheme.isDark}_${activeMd3Theme.name}'
              '_${activeCustomTheme?.id ?? ''}'),
          title: 'SWUST Black',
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
      },
    );
  }
}

class _Root extends StatefulWidget {
  const _Root();

  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  /// 已经自动重开过一次就不再重试，避免设备密钥缺失时无限循环。
  bool _autoReopenTried = false;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    if (!state.initialized) {
      return Scaffold(
        backgroundColor: AppTheme.bg,
        body: Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(strokeWidth: 2.4, color: AppTheme.accent),
          ),
        ),
      );
    }

    if (state.vaultState == VaultState.unlocked) {
      _autoReopenTried = false;
      // 不能加 const：const 会让 Flutter 跳过这棵子树的重建，
      // 主题切换时 HomePage 内部的 NavigationBar 不会重新读 Theme，
      // 于是底栏还停留在旧配色——就是「切换明暗后错色」的表现。
      return HomePage();
    }

    // 设备绑定模式下没有密码：锁定只是清掉内存，
    // 从后台切回来应该自动重新打开，而不是让用户看到"打不开"。
    if (state.vaultState == VaultState.locked && !_autoReopenTried && !state.busy) {
      _autoReopenTried = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) state.openVault();
      });
      return Scaffold(
        backgroundColor: AppTheme.bg,
        body: Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(strokeWidth: 2.4, color: AppTheme.accent),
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
