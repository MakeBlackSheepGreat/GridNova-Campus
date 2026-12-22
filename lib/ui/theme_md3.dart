part of 'theme.dart';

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
