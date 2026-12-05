/// 视觉系统。
///
/// 名字里的 "Black" 不是噱头：整套 UI 以近黑为底，让课程色块成为唯一的彩色信息，
/// 在弱光教室和夜间查看课表时对比度更舒服。浅色主题作为可选。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 课程色板。按课程名散列取值，同名课程永远同色。
const List<Color> coursePalette = [
  Color(0xFF4C8DFF), // 蓝
  Color(0xFF3FCF8E), // 绿
  Color(0xFFFFB020), // 橙
  Color(0xFFE5556E), // 红
  Color(0xFF9B6BFF), // 紫
  Color(0xFF2BC7C7), // 青
  Color(0xFFFF7A45), // 朱
  Color(0xFF7BBE3F), // 草绿
  Color(0xFFD96BD4), // 洋红
  Color(0xFF5C7CFA), // 靛
  Color(0xFFC4A63C), // 土黄
  Color(0xFF4FB3E8), // 天蓝
];

/// 配色方案。
///
/// 每套是一组 12 色的课程色板。切换后课表里所有课程的颜色
/// 按同样的散列规则重新取值，观感整体改变但不打乱课程区分度。
///
/// 命名刻意避开常见课程表 App 的叫法，用西科大校园里的意象。
enum CoursePalette {
  /// 默认：明亮、区分度高。
  standard('标准', [
    Color(0xFF4C8DFF),
    Color(0xFF3FCF8E),
    Color(0xFFFFB020),
    Color(0xFFE5556E),
    Color(0xFF9B6BFF),
    Color(0xFF2BC7C7),
    Color(0xFFFF7A45),
    Color(0xFF7BBE3F),
    Color(0xFFD96BD4),
    Color(0xFF5C7CFA),
    Color(0xFFC4A63C),
    Color(0xFF4FB3E8),
  ]),

  /// 晨雾：低饱和莫兰迪灰调，长时间看不刺眼。
  mist('晨雾', [
    Color(0xFF9B8FB4),
    Color(0xFF7FA8A0),
    Color(0xFFC49A8A),
    Color(0xFF8E9AB8),
    Color(0xFFB08FA8),
    Color(0xFF8FA88B),
    Color(0xFFC4A882),
    Color(0xFF7E92A8),
    Color(0xFFA88F9B),
    Color(0xFF9AA88F),
    Color(0xFFB89A9A),
    Color(0xFF8B9AA8),
  ]),

  /// 涪江：蓝青系，取自流经学校的涪江。
  fujiang('涪江', [
    Color(0xFF3A7CA8),
    Color(0xFF4A9EB8),
    Color(0xFF2F6B8B),
    Color(0xFF5CB8C8),
    Color(0xFF3A8BA8),
    Color(0xFF2F5F7A),
    Color(0xFF6BC8D9),
    Color(0xFF4A8BB8),
    Color(0xFF7AD9E0),
    Color(0xFF3A6B9E),
    Color(0xFF5CA8B8),
    Color(0xFF2F7A9E),
  ]),

  /// 银杏：秋日银杏的黄绿系，学校主干道两侧都是。
  ginkgo('银杏', [
    Color(0xFFD9B84A),
    Color(0xFFC89B3C),
    Color(0xFFE0C86B),
    Color(0xFFB8A83C),
    Color(0xFF8FA84A),
    Color(0xFFD9A84A),
    Color(0xFFA8B84A),
    Color(0xFFC8B86B),
    Color(0xFF9BA83C),
    Color(0xFFE0B85C),
    Color(0xFFB8C86B),
    Color(0xFFC8A84A),
  ]),

  /// 青山：绿系，深浅错落。
  qingshan('青山', [
    Color(0xFF4A9E5C),
    Color(0xFF6BB86B),
    Color(0xFF3D8B4F),
    Color(0xFF8BC88A),
    Color(0xFF5CA878),
    Color(0xFF2F7A45),
    Color(0xFF7AC89B),
    Color(0xFF4D9E7A),
    Color(0xFF9AD9A8),
    Color(0xFF3F8B6B),
    Color(0xFF6BA87A),
    Color(0xFF55A88B),
  ]),

  /// 晚霞：橙红紫渐变，暖调。
  sunset('晚霞', [
    Color(0xFFE0784A),
    Color(0xFFD95C6B),
    Color(0xFFE09A5C),
    Color(0xFFC86B8B),
    Color(0xFFE0A84A),
    Color(0xFFD96B5C),
    Color(0xFFB87A9B),
    Color(0xFFE08B6B),
    Color(0xFFC85C7A),
    Color(0xFFD9A87A),
    Color(0xFFB86B8B),
    Color(0xFFE0966B),
  ]),

  /// 紫藤：紫调，安静。
  wisteria('紫藤', [
    Color(0xFF8B6BB8),
    Color(0xFF9B7AC8),
    Color(0xFF7A5CA8),
    Color(0xFFA88BD9),
    Color(0xFF8B7AC8),
    Color(0xFF6B5CA8),
    Color(0xFFB89AE0),
    Color(0xFF9B8BD9),
    Color(0xFFA87AC8),
    Color(0xFF7A6BB8),
    Color(0xFF8B5CA8),
    Color(0xFF9B9BD9),
  ]),

  /// 素纸：近乎单色的灰阶，靠明度区分，极简。
  plain('素纸', [
    Color(0xFF5C6470),
    Color(0xFF78808C),
    Color(0xFF4A5260),
    Color(0xFF8C94A0),
    Color(0xFF646C78),
    Color(0xFF3C4450),
    Color(0xFFA0A8B4),
    Color(0xFF707884),
    Color(0xFF586070),
    Color(0xFF848C98),
    Color(0xFF444C58),
    Color(0xFF687080),
  ]),

  /// 靛蓝：深蓝到青的冷调，对比强。
  indigo('靛蓝', [
    Color(0xFF3C4A9E),
    Color(0xFF4A5CB8),
    Color(0xFF2F3C8B),
    Color(0xFF5C6BC8),
    Color(0xFF3C5CA8),
    Color(0xFF2F4A7A),
    Color(0xFF6B7AD9),
    Color(0xFF4A6BB8),
    Color(0xFF7A8BE0),
    Color(0xFF3C3C9E),
    Color(0xFF5C5CB8),
    Color(0xFF2F5C9E),
  ]),

  /// 木纹：棕褐系，暖而稳。
  wood('木纹', [
    Color(0xFF9B6B4A),
    Color(0xFFB8845C),
    Color(0xFF8B5C3C),
    Color(0xFFC89B6B),
    Color(0xFFA87A5C),
    Color(0xFF7A4A2F),
    Color(0xFFD9B88B),
    Color(0xFFB88B6B),
    Color(0xFF9B7A5C),
    Color(0xFF8B6B4A),
    Color(0xFFC8A87A),
    Color(0xFFA88B6B),
  ]);

  const CoursePalette(this.label, this.colors);

  final String label;
  final List<Color> colors;

  static CoursePalette fromName(String? name) {
    for (final p in CoursePalette.values) {
      if (p.name == name) return p;
    }
    return CoursePalette.standard;
  }
}

/// 当前生效的配色方案。由 AppState 在启动和切换时设置。
CoursePalette activePalette = CoursePalette.standard;

/// 当前卡片文字颜色模式（auto / dark / light）。
String cardTextMode = 'auto';

Color colorForSeed(int seed) {
  final list = activePalette.colors;
  return list[seed.abs() % list.length];
}

/// 课程色块的深浅变体。
class CourseColors {
  const CourseColors(this.base);

  final Color base;

  /// 卡片底色。
  ///
  /// 参考成熟课表 App：底色饱和度很低（接近中性），让**边框**承担
  /// 区分课程的职责。整片课表不会花，但每门课边界依然清楚。
  Color get soft => Color.alphaBlend(
        base.withValues(alpha: AppTheme.isDark ? 0.13 : 0.10),
        AppTheme.isDark ? const Color(0xFF14161C) : Colors.white,
      );

  /// 边框：饱和度拉满，作为主要识别特征。
  Color get border => base.withValues(alpha: AppTheme.isDark ? 0.55 : 0.60);

  /// 卡片上的文字颜色。
  ///
  /// auto（默认）：暗色提亮、亮色压深，两边都读得清。
  /// dark / light：强制深色或浅色文字，供个别配色对比度不足时手动指定。
  Color get text {
    switch (cardTextMode) {
      case 'dark':
        return Color.alphaBlend(
            base.withValues(alpha: 0.75), const Color(0xFF0E1014));
      case 'light':
        return Color.alphaBlend(base.withValues(alpha: 0.35), Colors.white);
      default:
        return AppTheme.isDark
            ? Color.alphaBlend(base.withValues(alpha: 0.62), Colors.white)
            : Color.alphaBlend(
                base.withValues(alpha: 0.82), const Color(0xFF0E1014));
    }
  }
}

/// 暗色调色板：以近黑为底，让课程色块成为唯一的彩色信息。
class _DarkPalette {
  const _DarkPalette();
  Color get bg => const Color(0xFF0A0B0D);
  Color get surface => const Color(0xFF121317);
  Color get surfaceHigh => const Color(0xFF1A1C21);
  Color get surfaceHigher => const Color(0xFF22252B);
  Color get outline => const Color(0xFF2A2D34);
  Color get textPrimary => const Color(0xFFF2F3F5);
  Color get textSecondary => const Color(0xFF9BA1AC);
  Color get textTertiary => const Color(0xFF646A76);
  Color get accent => const Color(0xFF4C8DFF);
  Color get danger => const Color(0xFFE5556E);
  Color get success => const Color(0xFF3FCF8E);
  Color get warning => const Color(0xFFFFB020);
}

/// 亮色调色板：白底、灰阶文字，课程色块相应加深以保证可读性。
class _LightPalette {
  const _LightPalette();
  Color get bg => const Color(0xFFF6F7F9);
  Color get surface => const Color(0xFFFFFFFF);
  Color get surfaceHigh => const Color(0xFFF0F2F5);
  Color get surfaceHigher => const Color(0xFFE6E9EE);
  Color get outline => const Color(0xFFDDE1E8);
  Color get textPrimary => const Color(0xFF14161A);
  Color get textSecondary => const Color(0xFF5C636E);
  Color get textTertiary => const Color(0xFF8B929E);
  Color get accent => const Color(0xFF2C6BE8);
  Color get danger => const Color(0xFFD93A55);
  Color get success => const Color(0xFF1F9D62);
  Color get warning => const Color(0xFFC77B00);
}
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
  static List<Color> get heroGradient => isDark
      ? const [Color(0xFF1B2A4A), Color(0xFF141821)]
      : const [Color(0xFFEEF3FB), Color(0xFFE2EAF6)];

  /// 强调卡片上的文字色。
  ///
  /// 深色主题是浅字压深底；浅色主题反过来，用深字压浅底。
  static Color get onHero =>
      isDark ? const Color(0xFFE8EFFA) : const Color(0xFF1A2332);
  static Color get onHeroSecondary =>
      isDark ? const Color(0xFFA9BEDC) : const Color(0xFF4A5568);
  static Color get onHeroTertiary =>
      isDark ? const Color(0xFF8FA8CE) : const Color(0xFF6B7A90);

  /// 强调卡片的边框。
  static Color get heroBorder =>
      isDark ? const Color(0xFF2C3A56) : const Color(0xFFC8D6EA);
  /// 当前是否暗色。
  static bool isDark = true;

  /// 按主题应用调色板。切换主题后必须调用一次。
  static void apply(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final Color pBg = dark ? _dark.bg : _light.bg;
    final Color pSurface = dark ? _dark.surface : _light.surface;
    final Color pSurfaceHigh = dark ? _dark.surfaceHigh : _light.surfaceHigh;
    final Color pSurfaceHigher = dark ? _dark.surfaceHigher : _light.surfaceHigher;
    final Color pOutline = dark ? _dark.outline : _light.outline;
    final Color pTextPrimary = dark ? _dark.textPrimary : _light.textPrimary;
    final Color pTextSecondary = dark ? _dark.textSecondary : _light.textSecondary;
    final Color pTextTertiary = dark ? _dark.textTertiary : _light.textTertiary;
    final Color pAccent = dark ? _dark.accent : _light.accent;
    final Color pDanger = dark ? _dark.danger : _light.danger;
    final Color pSuccess = dark ? _dark.success : _light.success;
    final Color pWarning = dark ? _dark.warning : _light.warning;
    isDark = brightness == Brightness.dark;
    bg = pBg;
    surface = pSurface;
    surfaceHigh = pSurfaceHigh;
    surfaceHigher = pSurfaceHigher;
    outline = pOutline;
    textPrimary = pTextPrimary;
    textSecondary = pTextSecondary;
    textTertiary = pTextTertiary;
    accent = pAccent;
    danger = pDanger;
    success = pSuccess;
    warning = pWarning;
  }

  static ThemeData dark({Color? accentColor}) {
    final seed = accentColor ?? accent;
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Brightness.dark,
    ).copyWith(
      surface: surface,
      primary: seed,
      error: danger,
      outline: outline,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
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
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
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
          borderSide: BorderSide(color: seed, width: 1.6),
        ),
        labelStyle: TextStyle(color: textSecondary),
        hintStyle: TextStyle(color: textTertiary),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: seed,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 50),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          side: BorderSide(color: outline),
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: seed),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: seed.withValues(alpha: 0.16),
        height: 64,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? seed : textTertiary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 22,
            color: selected ? seed : textTertiary,
          );
        }),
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

  static ThemeData light({Color? accentColor}) {
    final seed = accentColor ?? accent;
    final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.light);
    return ThemeData(useMaterial3: true, colorScheme: scheme);
  }

  /// 通用文本样式。
  // 文字样式必须用 getter：静态字段只在类加载时求值一次，
  // 主题切换后仍然指向旧颜色（浅色主题下标题会白到看不见）。
  static TextStyle get titleLarge => TextStyle(
      fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.5, color: textPrimary);
  static TextStyle get title =>
      TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: textPrimary);
  static TextStyle get body => TextStyle(fontSize: 14, color: textPrimary, height: 1.4);
  static TextStyle get caption => TextStyle(fontSize: 12, color: textSecondary, height: 1.3);
  static TextStyle get mono => TextStyle(
      fontSize: 13, fontFeatures: const [FontFeature.tabularFigures()], color: textPrimary);
}

