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
part 'theme_transitions.dart';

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
class Md3Scheme {
  const Md3Scheme({
    required this.seed,
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.surface,
    required this.surfaceVariant,
    required this.surfaceContainer,
    required this.surfaceContainerHigh,
    required this.outline,
    required this.onSurface,
    required this.onSurfaceVariant,
    required this.dark,
  });

  final Color seed;
  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color surface;
  final Color surfaceVariant;
  final Color surfaceContainer;
  final Color surfaceContainerHigh;
  final Color outline;
  final Color onSurface;
  final Color onSurfaceVariant;
  final bool dark;

  /// 由种子色推导整套色板。
  ///
  /// [tonalNeutral] 控制中性色是否带种子的色相：
  /// MD3 默认带一点（4~6 色度），设成 0 就是纯灰。
  /// 由种子色推导整套色板。
  ///
  /// [neutralChroma]    中性色带多少种子色相（0 = 纯灰）
  /// [primaryChromaScale] 强调色饱和度倍率（0.5 更灰，1.5 更艳）
  /// [darkBias]         明暗偏移（负值更亮，正值更暗）
  static Md3Scheme fromSeed(
    Color seed, {
    required bool dark,
    double neutralChroma = 0.06,
    double primaryChromaScale = 1.0,
    double darkBias = 0.0,
  }) {
    final hsl = HSLColor.fromColor(seed);
    final h = hsl.hue;
    // 强调色饱和度乘上倍率后再夹紧，避免调出荧光色
    final pc = (hsl.saturation * primaryChromaScale).clamp(0.0, 1.0);

    // 背景色度必须比中性色度大得多，否则「换主题」在页面上看不出来。
    //
    // 之前 surface 直接用了 neutralChroma（6%），浅色模式下还乘了 0.5，
    // 只剩 3%——在 HSL 里 3% 饱和度肉眼等同于纯灰，
    // 所以切换主题时除了底栏几乎察觉不到变化。
    //
    // 现在背景用 neutralChroma 的 2.5 倍（默认 15%），
    // 卡片层级再逐级递减，既有明显色调又有清晰层次。
    final bgChroma = (neutralChroma * 2.5).clamp(0.06, 0.30);

    Color tone(double lightness, double chroma) {
      final sat = chroma.clamp(0.0, 1.0);
      final l = (lightness + darkBias).clamp(0.0, 1.0);
      return HSLColor.fromAHSL(1.0, h, sat, l).toColor();
    }

    if (dark) {
      return Md3Scheme(
        seed: seed,
        primary: tone(0.78, pc.clamp(0.35, 0.90)),
        onPrimary: tone(0.16, pc.clamp(0.35, 0.90)),
        primaryContainer: tone(0.34, pc.clamp(0.30, 0.75)),
        onPrimaryContainer: tone(0.92, pc.clamp(0.20, 0.55)),
        // 深色：底色不再压到近黑，否则饱和度再高也看不出色相。
        //
        // 明度阶梯从 0.09/0.14/0.18/0.23 提到 0.12/0.18/0.23/0.29：
        //   - 底色 0.09 → 0.12，让 21% 的色度能显出来
        //   - 层间差从 0.04~0.05 拉到 0.05~0.06，卡片与背景更分明
        surface: tone(0.12, bgChroma),
        surfaceContainer: tone(0.18, bgChroma * 0.88),
        surfaceVariant: tone(0.23, bgChroma * 0.78),
        surfaceContainerHigh: tone(0.29, bgChroma * 0.68),
        outline: tone(0.46, bgChroma * 0.95),
        onSurface: tone(0.95, bgChroma * 0.25),
        onSurfaceVariant: tone(0.76, bgChroma * 0.5),
        dark: true,
      );
    }

    // 浅色：底色带明显色调（不是惨白），卡片逐级加深。
    //
    // 明度阶梯从 0.96/0.93/0.89/0.85 → 0.94/0.90/0.85/0.80 → 现在这版。
    //
    // 第二次调整的原因：关掉液态玻璃之后，卡片只剩「底色 + 细边」，
    // 而 0.94 与 0.90 只差 4%，白底上几乎融成一片——整屏看起来是平的。
    // 玻璃效果盖住了这个问题，一关就露出来了。
    //
    // 现在底色提亮到 0.955、卡片降到 0.875，层间差 8%，翻了一倍。
    // 再配 GlassCard 那层极淡的投影，卡片才是「浮在底上」而不是
    // 「画在底上」。
    return Md3Scheme(
      seed: seed,
      primary: tone(0.40, pc.clamp(0.45, 0.95)),
      onPrimary: tone(0.99, 0.05),
      primaryContainer: tone(0.86, pc.clamp(0.35, 0.75)),
      onPrimaryContainer: tone(0.18, pc.clamp(0.45, 0.90)),
      surface: tone(0.955, bgChroma),
      surfaceContainer: tone(0.875, bgChroma * 0.88),
      surfaceVariant: tone(0.83, bgChroma * 0.72),
      surfaceContainerHigh: tone(0.78, bgChroma * 0.62),
      outline: tone(0.62, bgChroma * 0.85),
      onSurface: tone(0.12, bgChroma * 0.6),
      onSurfaceVariant: tone(0.38, bgChroma * 0.9),
      dark: false,
    );
  }
}

/// 内置的 MD3 主题风格。
///
/// 每套给一颗种子色，亮暗两套色板由 [Md3Scheme.fromSeed] 推导。
enum Md3Theme {
  /// 默认：应用原本的蓝色。
  defaultBlue('默认蓝', Color(0xFF4C8DFF)),

  /// 紫罗兰（MD3 官方默认色系）。
  violet('紫罗兰', Color(0xFF6750A4)),

  /// 青绿。
  teal('青绿', Color(0xFF006A6A)),

  /// 玫红。
  rose('玫红', Color(0xFFB3265E)),

  /// 琥珀。
  amber('琥珀', Color(0xFF8B5000)),

  /// 森绿。
  forest('森绿', Color(0xFF2E6B3E)),

  /// 靛青。
  indigo('靛青', Color(0xFF3F51B5)),

  /// 石墨（低饱和中性）。
  graphite('石墨', Color(0xFF4A5560)),

  /// 珊瑚。
  coral('珊瑚', Color(0xFFBF4A3F)),

  /// 湖蓝。
  lake('湖蓝', Color(0xFF0077B6));

  const Md3Theme(this.label, this.seed);

  final String label;
  final Color seed;

  static Md3Theme fromName(String? name) {
    for (final t in Md3Theme.values) {
      if (t.name == name) return t;
    }
    return Md3Theme.defaultBlue;
  }
}

/// 当前生效的 MD3 主题（自定义种子色优先）。
///
/// 由 AppState 在启动和切换时设置，[AppTheme.apply] 读它。
Md3Theme activeMd3Theme = Md3Theme.defaultBlue;

/// 自定义种子色（null 表示用 [activeMd3Theme] 的种子）。
Color? customSeedColor;

/// 当前生效的自定义样式（非 null 时优先于 [activeMd3Theme]）。
CustomThemeStyle? activeCustomTheme;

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
        );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      pageTransitionsTheme: _transitions(predictiveBack),
      scaffoldBackgroundColor: bg,
      canvasColor: bg,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
        ),
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: outline),
        ),
      ),
      dividerTheme: DividerThemeData(color: outline, thickness: 1, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceHigh,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: s.primary, width: 1.6),
        ),
        labelStyle: TextStyle(color: textSecondary),
        hintStyle: TextStyle(color: textTertiary),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: s.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          side: BorderSide(color: outline),
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: s.primary),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: s.primary.withValues(alpha: 0.16),
        height: 64,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? s.primary : textTertiary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 22,
            color: selected ? s.primary : textTertiary,
          );
        }),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: WidgetStatePropertyAll(showScrollIndicator ? 4.0 : 0.0),
        radius: const Radius.circular(2),
        thumbColor: WidgetStatePropertyAll(outline.withValues(alpha: 0.6)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surfaceHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surfaceHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surfaceHigher,
        contentTextStyle: TextStyle(color: textPrimary, fontSize: 13),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
      listTileTheme: ListTileThemeData(
        iconColor: textSecondary,
        textColor: textPrimary,
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceHigh,
        side: BorderSide(color: outline),
        labelStyle: TextStyle(color: textSecondary, fontSize: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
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
        );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: s.surface,
      canvasColor: s.surface,
      pageTransitionsTheme: _transitions(predictiveBack),
      // 浅色模式下状态栏图标必须是深色，否则白底白字看不见
      appBarTheme: AppBarTheme(
        backgroundColor: s.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
        ),
      ),
      // 滚动条：关闭时把厚度设为 0，视觉上完全消失
      scrollbarTheme: ScrollbarThemeData(
        thickness: WidgetStatePropertyAll(showScrollIndicator ? 4.0 : 0.0),
        radius: const Radius.circular(2),
        thumbColor: WidgetStatePropertyAll(s.outline.withValues(alpha: 0.6)),
      ),
      // 底栏跟随 MD3 容器色，不再用 ColorScheme 的默认值
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: s.surfaceContainer,
        indicatorColor: s.primary.withValues(alpha: 0.18),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      // SnackBar 与深色主题一致：浮动样式 + 底部避开胶囊底栏。
      // 浅色原来没设这个主题，走的是 Material 默认（贴底、直角），
      // 同步完成的提示直接沉到屏幕底，被浮动底栏盖住。
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surfaceHigher,
        contentTextStyle: TextStyle(color: textPrimary, fontSize: 13),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        insetPadding: const EdgeInsets.fromLTRB(
          16,
          0,
          16,
          kBottomNavHeight + 12,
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
