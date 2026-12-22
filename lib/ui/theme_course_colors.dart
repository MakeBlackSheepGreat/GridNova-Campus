part of 'theme.dart';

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
/// 命名取自通用自然色彩意象，不绑定具体学校。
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
    Color(0xFF856FB8),
    Color(0xFF56B3A4),
    Color(0xFFC78E75),
    Color(0xFF576CA8),
    Color(0xFFC482B3),
    Color(0xFF5B9D4D),
    Color(0xFFD4B991),
    Color(0xFF4E83A6),
    Color(0xFFD39CB6),
    Color(0xFF698D49),
    Color(0xFFB24D4D),
    Color(0xFF545298),
  ]),

  /// 涪江：蓝青系，取自江水与雾气的冷色调。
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

  /// 银杏：秋日银杏的黄绿系。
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

/// 全局动画速度倍率。1.0 = 标准，0.5 = 快一倍。
///
/// 用一个全局变量而不是 ThemeExtension，理由同 AppTheme 的颜色字段：
/// 全项目有几十处 Duration 写死，改造成本太高。
double animationSpeed = 1.0;

/// 全局变量的别名 setter。
///
/// AppState 里有同名 getter（animationSpeed / hapticIntensity），
/// 直接赋值会解析成 getter 而报「no setter」。用这两个名字写入全局。
set globalAnimationSpeed(double v) => animationSpeed = v;
set globalHapticIntensity(double v) => hapticIntensity = v;

/// 按当前速度倍率缩放一个时长。
Duration scaleDuration(Duration d) =>
    Duration(microseconds: (d.inMicroseconds / animationSpeed).round());

/// 当前震动强度，0.0 ~ 1.0。
double hapticIntensity = 0.5;

/// 当前页面转场：slide / fade / scale / none。
String pageTransition = 'slide';

/// 是否显示滚动条。
bool showScrollIndicator = true;

/// 是否开启边界回弹。
bool bounceEffect = true;

/// 按当前强度触发一次点击反馈。
///
/// Flutter 的 HapticFeedback 只有三档，中间值表达不了。
/// 这里按强度分三段映射到最接近的档位——
/// 真正无级的震动在 Android 侧由 VibrationEffect 的 amplitude 实现。
void hapticClick() {
  // 优先走平台的无级震动；平台不支持时退回三档。
  PlatformBridge.hapticBuzz(hapticIntensity);
  // 同时给一个系统级轻反馈做兜底——平台调用是异步的，
  // 这个同步触发能保证低延迟的手感。
  if (hapticIntensity < 0.34) {
    HapticFeedback.selectionClick();
  } else if (hapticIntensity >= 0.67) {
    HapticFeedback.mediumImpact();
  }
}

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
  ///
  /// 浅色从 0.10 提到 0.15：原来是纯白混 10% 课程色，在白底课表上
  /// 几乎看不出颜色，只有边框是有色的，整片显得「发灰」。0.15 仍然
  /// 很淡（不是糖果色），但已经能让「这门课是紫的还是黄的」一眼分明。
  Color get soft => Color.alphaBlend(
    base.withValues(alpha: AppTheme.isDark ? 0.13 : 0.15),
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
          base.withValues(alpha: 0.75),
          const Color(0xFF0E1014),
        );
      case 'light':
        return Color.alphaBlend(base.withValues(alpha: 0.35), Colors.white);
      default:
        return AppTheme.isDark
            ? Color.alphaBlend(base.withValues(alpha: 0.62), Colors.white)
            : Color.alphaBlend(
                base.withValues(alpha: 0.53),
                const Color(0xFF0E1014),
              );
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
  Color get outline => const Color(0xFF383D47);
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
  Color get outline => const Color(0xFFCBD1DB);
  Color get textPrimary => const Color(0xFF14161A);
  Color get textSecondary => const Color(0xFF5C636E);
  Color get textTertiary => const Color(0xFF8B929E);
  Color get accent => const Color(0xFF2C6BE8);
  Color get danger => const Color(0xFFD93A55);
  Color get success => const Color(0xFF1F9D62);
  Color get warning => const Color(0xFFC77B00);
}
