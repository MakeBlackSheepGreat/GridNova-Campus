/// 视觉系统。
///
/// 名字里的 "Black" 不是噱头：整套 UI 以近黑为底，让课程色块成为唯一的彩色信息，
/// 在弱光教室和夜间查看课表时对比度更舒服。浅色主题作为可选。
library;

import 'package:flutter/material.dart';

import '../data/vault.dart';
import 'package:flutter/services.dart';

import '../platform/platform_bridge.dart';
import 'breakpoints.dart';

part 'theme_course_colors.dart';
part 'theme_md3.dart';
part 'theme_transitions.dart';

/// 全站唯一圆角（G20）。
///
/// 卡片、弹窗、面板、输入框、按钮、chip 一律用它；嵌在容器里的子块用
/// `concentricRadius(inset)`（见 `widgets/theme_page_kit.dart`）保持同心。
const double kRadius = 20;

/// 小件档圆角：chip、图标座、色卡、缩略图这类 28～48 的装饰件。
///
/// 它们用 G20 在 40 高上会被压成药丸，用同心公式又只剩 6～7 显得硬，
/// 所以单独一档 10。`widgets/theme_page_kit.dart` 里的 `kDecorRadius` 是它的别名。
const double kSmallRadius = 10;

/// Material Design 3 主题色板。
///
/// 按 MD3 规范，从一颗种子色（seed）推导出一整套角色色：
/// primary / onPrimary / primaryContainer / surface / surfaceVariant /
/// outline / onSurface / onSurfaceVariant 等。
///
/// 这里的推导是 MD3 的简化版（基于 HCT 的色相-色度-明度思路）：
/// 保留种子的色相，按固定明度阶梯生成，再按亮暗两套映射到具体角色。
/// 完整 HCT 需要引入 material_color_utilities，本应用只需要
/// 「换个种子色整站配色就变」的效果，简化版足够且没有额外依赖。
class AppTheme {
  const AppTheme._();

  // ── 调色板 ────────────────────────────────────────────────
  //
  // 这些值随主题切换而变。为了不改动全项目 200 多处 `AppTheme.xxx`
  // 的写法，这里用「可变的静态字段」而不是 ThemeExtension：
  // 切换主题时先调用 [apply]，再重建整棵树，读到的就是新值。
  static const _DarkPalette _dark = _DarkPalette();
  static const _LightPalette _light = _LightPalette();

  static Color bg = _dark.bg;
  static Color surface = _dark.surface;
  static Color surfaceHigh = _dark.surfaceHigh;
  static Color surfaceHigher = _dark.surfaceHigher;
  static Color outline = _dark.outline;
  static Color textPrimary = _dark.textPrimary;
  static Color textSecondary = _dark.textSecondary;
  static Color textTertiary = _dark.textTertiary;
  static Color accent = _dark.accent;
  static Color danger = _dark.danger;
  static Color success = _dark.success;
  static Color warning = _dark.warning;

  /// 强调卡片（成绩统计、校园身份）的渐变底色。
  ///
  /// 浅色主题必须用浅色渐变。之前这里写了 0xFF2F4C86→0xFF1E3563，
  /// 那是深蓝，在浅色页面上就是一块突兀的黑板，和周围完全不搭。
  /// 浅色下改成极浅的蓝灰渐变，靠边框和文字层级体现「强调」。
  static List<Color> get heroGradient {
    final s = _heroSeed;
    if (s != null) {
      // 用 MD3 的 container 色做渐变，和 primary 同色相但更柔和。
      return isDark
          ? [
              Color.alphaBlend(
                s.primaryContainer.withValues(alpha: 0.55),
                s.surface,
              ),
              s.surfaceContainer,
            ]
          : [
              s.primaryContainer,
              Color.alphaBlend(
                s.primaryContainer.withValues(alpha: 0.65),
                s.surface,
              ),
            ];
    }
    return isDark
        ? const [Color(0xFF1B2A4A), Color(0xFF141821)]
        : const [Color(0xFFEEF3FB), Color(0xFFE2EAF6)];
  }

  /// 强调卡片上的文字色。
  ///
  /// 深色主题是浅字压深底；浅色主题反过来，用深字压浅底。
  static Color get onHero {
    final s = _heroSeed;
    if (s != null) return s.onPrimaryContainer;
    return isDark ? const Color(0xFFE8EFFA) : const Color(0xFF1A2332);
  }

  static Color get onHeroSecondary {
    final s = _heroSeed;
    if (s != null) {
      return Color.alphaBlend(
        s.onPrimaryContainer.withValues(alpha: 0.72),
        s.primaryContainer,
      );
    }
    return isDark ? const Color(0xFFA9BEDC) : const Color(0xFF4A5568);
  }

  static Color get onHeroTertiary {
    final s = _heroSeed;
    if (s != null) {
      return Color.alphaBlend(
        s.onPrimaryContainer.withValues(alpha: 0.55),
        s.primaryContainer,
      );
    }
    return isDark ? const Color(0xFF8FA8CE) : const Color(0xFF6B7A90);
  }

  /// 强调卡片的边框。
  static Color get heroBorder {
    final s = _heroSeed;
    if (s != null) {
      return Color.alphaBlend(
        s.primary.withValues(alpha: 0.35),
        s.primaryContainer,
      );
    }
    return isDark ? const Color(0xFF2C3A56) : const Color(0xFFC8D6EA);
  }

  /// 当前是否暗色。
  static bool isDark = true;

  /// 按主题应用调色板。切换主题后必须调用一次。
  ///
  /// 现在走 MD3：从种子色推导整套角色色。
  /// 原来的 _DarkPalette / _LightPalette 保留作为兜底默认值
  /// （推导出的色板在极端种子色下可能偏灰，默认值更稳）。
  static void apply(Brightness brightness) {
    final dark = brightness == Brightness.dark;

    isDark = dark;

    final ct = activeCustomTheme;
    final seed = ct != null
        ? Color(ct.seed)
        : (customSeedColor ?? activeMd3Theme.seed);
    final s = Md3Scheme.fromSeed(
      seed,
      dark: dark,
      neutralChroma: ct?.neutralChroma ?? 0.06,
      primaryChromaScale: ct?.primaryChromaScale ?? 1.0,
      darkBias: ct?.darkBias ?? 0.0,
    );

    bg = s.surface;
    surface = s.surfaceContainer;
    surfaceHigh = s.surfaceVariant;
    surfaceHigher = s.surfaceContainerHigh;
    outline = s.outline;
    textPrimary = s.onSurface;
    textSecondary = s.onSurfaceVariant;
    textTertiary = dark
        ? Color.alphaBlend(s.onSurfaceVariant.withValues(alpha: 0.7), s.surface)
        : Color.alphaBlend(
            s.onSurfaceVariant.withValues(alpha: 0.92),
            s.surface,
          );
    accent = s.primary;

    // 语义色不跟随种子色——红绿橙的含义必须稳定，
    // 否则「危险」变成紫色就没人认得出来了。
    danger = dark ? _dark.danger : _light.danger;
    success = dark ? _dark.success : _light.success;
    warning = dark ? _dark.warning : _light.warning;

    _heroSeed = s;
  }

  static Md3Scheme? _heroSeed;

  /// 当前 MD3 色板（供强调卡片取 primaryContainer 等角色色）。
  static Md3Scheme? get scheme => _heroSeed;

  static ThemeData dark({bool predictiveBack = true}) {
    // 同 light：按 dark 独立推导，不读 _heroSeed。
    final s = Md3Scheme.fromSeed(
      customSeedColor ?? activeMd3Theme.seed,
      dark: true,
      neutralChroma: activeCustomTheme?.neutralChroma ?? 0.06,
      primaryChromaScale: activeCustomTheme?.primaryChromaScale ?? 1.0,
      darkBias: activeCustomTheme?.darkBias ?? 0.0,
    );
    // 语义色用固定的调色板值，不跟随种子色；同时写进 colorScheme.error，
    // 让「危险/错误」在 AppTheme.danger 与 colorScheme.error 两条路径上同色。
    final danger = _dark.danger;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: s.seed,
          brightness: Brightness.dark,
        ).copyWith(
          primary: s.primary,
          onPrimary: s.onPrimary,
          primaryContainer: s.primaryContainer,
          onPrimaryContainer: s.onPrimaryContainer,
          surface: s.surface,
          onSurface: s.onSurface,
          surfaceContainerHighest: s.surfaceVariant,
          surfaceContainerHigh: s.surfaceContainerHigh,
          surfaceContainer: s.surfaceContainer,
          outline: s.outline,
          onSurfaceVariant: s.onSurfaceVariant,
          error: danger,
          errorContainer: Color.alphaBlend(
            danger.withValues(alpha: 0.24),
            s.surface,
          ),
          onErrorContainer: Color.alphaBlend(
            Colors.white.withValues(alpha: 0.90),
            danger,
          ),
        );

    return _consistentComponentThemes(
      ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: scheme,
        pageTransitionsTheme: _transitions(predictiveBack),
        // 保留原行为：读 apply() 写好的静态底色，而不是重新推导。
        scaffoldBackgroundColor: bg,
        canvasColor: bg,
        splashFactory: InkSparkle.splashFactory,
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: s.surfaceContainer,
          surfaceTintColor: Colors.transparent,
          indicatorColor: s.primary.withValues(alpha: 0.16),
          height: 64,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          labelTextStyle: WidgetStateProperty.resolveWith((states) {
            final selected = states.contains(WidgetState.selected);
            return TextStyle(
              fontSize: 11,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected
                  ? s.primary
                  : s.onSurfaceVariant.withValues(alpha: 0.7),
            );
          }),
          iconTheme: WidgetStateProperty.resolveWith((states) {
            final selected = states.contains(WidgetState.selected);
            return IconThemeData(
              size: 22,
              color: selected
                  ? s.primary
                  : s.onSurfaceVariant.withValues(alpha: 0.7),
            );
          }),
        ),
      ),
    );
  }

  static ThemeData light({bool predictiveBack = true}) {
    // 用 MD3 推导出的色板。
    // 自己按 light 推导，不读 _heroSeed。
    //
    // _heroSeed 是 apply() 最后一次写入的色板，只对应「当前生效的亮度」。
    // 但 MaterialApp 在主题切换动画期间会同时渲染 theme 和 darkTheme
    // 两棵树，如果两边都读同一个 _heroSeed，过渡期就会一深一浅错配——
    // 这就是「切换浅色/深色时出现奇怪的错色，必须重进才好」的原因。
    //
    // 现在两棵树各自按自己的亮度推导，互不干扰。
    final s = Md3Scheme.fromSeed(
      customSeedColor ?? activeMd3Theme.seed,
      dark: false,
      neutralChroma: activeCustomTheme?.neutralChroma ?? 0.06,
      primaryChromaScale: activeCustomTheme?.primaryChromaScale ?? 1.0,
      darkBias: activeCustomTheme?.darkBias ?? 0.0,
    );
    final danger = _light.danger;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: s.seed,
          brightness: Brightness.light,
        ).copyWith(
          primary: s.primary,
          onPrimary: s.onPrimary,
          primaryContainer: s.primaryContainer,
          onPrimaryContainer: s.onPrimaryContainer,
          surface: s.surface,
          onSurface: s.onSurface,
          surfaceContainerHighest: s.surfaceVariant,
          surfaceContainerHigh: s.surfaceContainerHigh,
          surfaceContainer: s.surfaceContainer,
          outline: s.outline,
          onSurfaceVariant: s.onSurfaceVariant,
          // 浅色之前漏了这一组：colorScheme.error 还是种子推导出的粉红，
          // 而各处组件用的是 AppTheme.danger，同页出现两种红。
          error: danger,
          errorContainer: Color.alphaBlend(
            danger.withValues(alpha: 0.12),
            s.surface,
          ),
          onErrorContainer: danger,
        );

    return _consistentComponentThemes(
      ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: s.surface,
        canvasColor: s.surface,
        pageTransitionsTheme: _transitions(predictiveBack),
        // 底栏跟随 MD3 容器色，不再用 ColorScheme 的默认值
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: s.surfaceContainer,
          indicatorColor: s.primary.withValues(alpha: 0.18),
          // 底栏标签同徽标：1.0 + even，避免中文标签看起来比图标低半格。
          labelTextStyle: WidgetStatePropertyAll(
            TextStyle(
              fontSize: 12,
              height: 1.0,
              leadingDistribution: TextLeadingDistribution.even,
              fontWeight: FontWeight.w500,
            ),
          ),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
        ),
      ),
    );
  }

  /// 亮暗两套共用的组件主题。
  ///
  /// 之前这些主题只写在 [dark] 里，浅色主题整片走 Flutter 默认值：浅色下
  /// FilledButton 是 MD3 默认药丸（深色是 12 圆角）、卡片没有描边、输入框
  /// 没有填充、分隔线是默认灰——同一个组件在两种主题下长相完全不同。
  /// 现在两套都套这一份，只有真正需要随明暗变化的（导航栏、splash、转场）
  /// 留在各自分支。
  ///
  /// 颜色全部取 [ThemeData.colorScheme]：不再读 AppTheme 静态字段，
  /// 避免主题切换动画期间拿到上一帧的值。
  /// 让所有文本行盒的上下留白按等分分配。
  ///
  /// Flutter 默认按字体自身的 ascent/descent 比例分配行高（`proportional`），
  /// 而中文字体的 ascent 明显大于 descent：一旦给 `TextStyle` 设了 `height`，
  /// 行盒里就会出现「上多下少」的留白，胶囊、按钮、徽标里的文字看着整体偏低，
  /// 也就是「字不在框的正中」。改成 `even` 后上下留白各占一半，与字体无关。
  static TextTheme _evenLeading(TextTheme base) {
    TextStyle? fix(TextStyle? style) =>
        style?.copyWith(leadingDistribution: TextLeadingDistribution.even);
    return base.copyWith(
      displayLarge: fix(base.displayLarge),
      displayMedium: fix(base.displayMedium),
      displaySmall: fix(base.displaySmall),
      headlineLarge: fix(base.headlineLarge),
      headlineMedium: fix(base.headlineMedium),
      headlineSmall: fix(base.headlineSmall),
      titleLarge: fix(base.titleLarge),
      titleMedium: fix(base.titleMedium),
      titleSmall: fix(base.titleSmall),
      bodyLarge: fix(base.bodyLarge),
      bodyMedium: fix(base.bodyMedium),
      bodySmall: fix(base.bodySmall),
      labelLarge: fix(base.labelLarge),
      labelMedium: fix(base.labelMedium),
      labelSmall: fix(base.labelSmall),
    );
  }

  static ThemeData _consistentComponentThemes(ThemeData base) {
    final scheme = base.colorScheme;
    final dark = base.brightness == Brightness.dark;
    return base.copyWith(
      textTheme: _evenLeading(base.textTheme),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        // 标题统一居中（20/w700）：首页各 tab 之前是左对齐、二级页居中，
        // 同一个 App 里两种顶栏。
        centerTitle: true,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
          statusBarBrightness: dark ? Brightness.dark : Brightness.light,
        ),
        titleTextStyle: TextStyle(
          color: scheme.onSurface,
          fontSize: 20,
          height: 1.0,
          leadingDistribution: TextLeadingDistribution.even,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainer,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kRadius),
          side: BorderSide(color: scheme.outline),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outline,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(kRadius),
          borderSide: BorderSide(color: scheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(kRadius),
          borderSide: BorderSide(color: scheme.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(kRadius),
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
        labelStyle: TextStyle(color: scheme.onSurfaceVariant),
        hintStyle: TextStyle(
          color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: scheme.primary,
          // 深色主题的 primary 是高明度色，写死白字会糊；统一用 onPrimary。
          foregroundColor: scheme.onPrimary,
          minimumSize: const Size(0, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(kRadius),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.onSurface,
          side: BorderSide(color: scheme.outline),
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(kRadius),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: scheme.primary),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: scheme.surfaceContainerHighest,
        side: BorderSide(color: scheme.outline),
        labelStyle: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
        shape: RoundedRectangleBorder(
          // chip 属小件档：G20 在 40 高上会被压成药丸。
          borderRadius: BorderRadius.circular(kSmallRadius),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.onSurfaceVariant,
        textColor: scheme.onSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerHighest,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerHighest,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          // 与 kRadius / GlassSheet 同值（G20）。
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(kRadius),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        contentTextStyle: TextStyle(color: scheme.onSurface, fontSize: 13),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kRadius),
        ),
        // 底部避开浮动底栏。
        //
        // HomePage 的胶囊底栏是 Stack 浮上去的，不占 Scaffold 的
        // bottomNavigationBar 槽位（那个槽位会把 body 压短，玻璃层
        // 下面就没东西可透了）。代价是 SnackBar 不知道它存在——
        // floating 默认只离屏幕底 16，正好被胶囊盖住。
        //
        // 同步完成、复制地点这类提示全都长这样，所以统一在主题里让位。
        insetPadding: const EdgeInsets.fromLTRB(
          16,
          0,
          16,
          kBottomNavHeight + 12,
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: WidgetStatePropertyAll(showScrollIndicator ? 4.0 : 0.0),
        radius: const Radius.circular(2),
        thumbColor: WidgetStatePropertyAll(
          scheme.outline.withValues(alpha: 0.6),
        ),
      ),
    );
  }

  /// 页面转场。
  ///
  /// 开启预测性返回时返回 null（用平台默认，Android 13+ 带跟手预览）；
  /// 关闭时退回淡入上移，避免部分国产 ROM 上侧滑手势与返回冲突。
  /// 按「交互 → 页面转场」构造转场主题。
  ///
  /// **转场选择优先于预测性返回**。
  ///
  /// 之前的逻辑是「开了预测性返回就返回 null 走平台默认」，
  /// 而预测性返回默认就是开启的——于是用户无论选滑动/淡入/缩放，
  /// 全都被忽略，看到的永远是平台默认动画。这就是
  /// 「转场看起来很不明显、看不出是哪种动画」的原因。
  ///
  /// 现在：选了具体转场就用它；只有选「平台默认」才返回 null。
  /// 预测性返回是否可用由系统决定，与转场样式无关。
  static PageTransitionsTheme? _transitions(bool predictiveBack) {
    // 显式选了「平台默认」才交回系统
    if (pageTransition == 'default') return null;

    final builder = switch (pageTransition) {
      'fade' => const _FadeThroughBuilder(),
      'scale' => const _ScaleFadeBuilder(),
      'none' => const _NoTransitionsBuilder(),
      _ => const _SlideRightBuilder(),
    };

    // 预测性返回只支持平台默认转场。
    //
    // Android 的预测性返回（Predictive Back）是系统级手势：
    // 它需要在返回手势进行中实时拿到路由的「预览」，这个预览
    // 由平台默认的 PredictiveBackPageTransitionsBuilder 提供。
    // 一旦换成自定义 builder，系统就接管不到，手势直接失效。
    //
    // 所以：开了预测性返回 → Android 用平台默认，其它平台仍用自定义。
    // 没开 → 全平台都用自定义。
    return PageTransitionsTheme(
      builders: {
        TargetPlatform.android: predictiveBack
            ? const PredictiveBackPageTransitionsBuilder()
            : builder,
        TargetPlatform.iOS: builder,
        TargetPlatform.windows: builder,
        TargetPlatform.macOS: builder,
        TargetPlatform.linux: builder,
      },
    );
  }

  /// 通用文本样式。
  // 文字样式必须用 getter：静态字段只在类加载时求值一次，
  // 主题切换后仍然指向旧颜色（浅色主题下标题会白到看不见）。
  static TextStyle get titleLarge => TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.5,
    color: textPrimary,
  );
  static TextStyle get title =>
      TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: textPrimary);
  static TextStyle get body =>
      TextStyle(fontSize: 14, color: textPrimary, height: 1.4);
  static TextStyle get caption =>
      TextStyle(fontSize: 12, color: textSecondary, height: 1.3);
  static TextStyle get mono => TextStyle(
    fontSize: 13,
    fontFeatures: const [FontFeature.tabularFigures()],
    color: textPrimary,
  );
}
