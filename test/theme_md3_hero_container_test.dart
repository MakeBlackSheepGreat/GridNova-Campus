import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/ui/theme.dart';

double _luminance(Color color) {
  double channel(double value) => value <= 0.03928
      ? value / 12.92
      : ((value + 0.055) / 1.055) * ((value + 0.055) / 1.055);
  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

double _hueDelta(double a, double b) {
  final diff = (a - b).abs() % 360;
  return diff > 180 ? 360 - diff : diff;
}

void main() {
  test('雾蓝浅色 hero 容器保持种子色相与足够色度，文字对比不降级', () {
    final seedHsl = HSLColor.fromColor(Md3Theme.defaultBlue.seed);
    final scheme = Md3Scheme.fromSeed(Md3Theme.defaultBlue.seed, dark: false);
    final container = HSLColor.fromColor(scheme.primaryContainer);

    expect(container.saturation, greaterThanOrEqualTo(0.28));
    expect(
      _hueDelta(container.hue, seedHsl.hue),
      lessThanOrEqualTo(4),
      reason: '容器色相应跟随种子，避免低饱和取整后偏色',
    );
    expect(container.lightness, greaterThanOrEqualTo(0.84));
    expect(container.lightness, lessThan(0.90));
    expect(
      _contrast(scheme.primaryContainer, scheme.onPrimaryContainer),
      greaterThanOrEqualTo(4.5),
    );
  });

  test('所有内置主题的浅色 hero 容器保留自身色相，石墨维持低饱和', () {
    for (final theme in Md3Theme.values) {
      final seedHsl = HSLColor.fromColor(theme.seed);
      final scheme = Md3Scheme.fromSeed(theme.seed, dark: false);
      final container = HSLColor.fromColor(scheme.primaryContainer);

      expect(
        _hueDelta(container.hue, seedHsl.hue),
        lessThanOrEqualTo(5),
        reason: '${theme.label} 容器色相应贴近种子',
      );
      expect(
        container.saturation,
        greaterThanOrEqualTo(0.12),
        reason: '${theme.label} 容器色度不应退化成灰',
      );
      expect(
        _contrast(scheme.primaryContainer, scheme.onPrimaryContainer),
        greaterThanOrEqualTo(3.7),
        reason: '${theme.label} 浅色 hero 文字对比不应低于既有水平',
      );
    }

    final graphite = Md3Scheme.fromSeed(Md3Theme.graphite.seed, dark: false);
    expect(
      HSLColor.fromColor(graphite.primaryContainer).saturation,
      lessThanOrEqualTo(0.16),
      reason: '石墨是低饱和中性主题，不能被统一提饱和',
    );
  });

  test('深色 hero 容器沿用原公式，对比度不下降', () {
    for (final theme in Md3Theme.values) {
      final seedHsl = HSLColor.fromColor(theme.seed);
      final scheme = Md3Scheme.fromSeed(theme.seed, dark: true);
      final expected = HSLColor.fromAHSL(
        1,
        seedHsl.hue,
        seedHsl.saturation.clamp(0.30, 0.75),
        0.34,
      ).toColor();

      expect(
        scheme.primaryContainer,
        expected,
        reason: '${theme.label} 深色容器不应随浅色调整改变',
      );
      expect(
        _contrast(scheme.primaryContainer, scheme.onPrimaryContainer),
        greaterThanOrEqualTo(3.2),
      );
    }

    final warmBlue = Md3Scheme.fromSeed(Md3Theme.defaultBlue.seed, dark: true);
    expect(
      HSLColor.fromColor(warmBlue.primaryContainer).saturation,
      greaterThanOrEqualTo(0.55),
    );
    expect(
      _contrast(warmBlue.primaryContainer, warmBlue.onPrimaryContainer),
      greaterThanOrEqualTo(5.5),
    );
  });

  test('雾蓝默认种子恢复 5.1.1 #4C8DFF 且浅色 token 按 v5.1.1 公式推导', () {
    expect(Md3Theme.defaultBlue.seed, const Color(0xFF4C8DFF));
    final scheme = Md3Scheme.fromSeed(Md3Theme.defaultBlue.seed, dark: false);
    final seedHsl = HSLColor.fromColor(Md3Theme.defaultBlue.seed);
    final expected = Md3Scheme.fromSeed(const Color(0xFF4C8DFF), dark: false);

    expect(scheme.primary, expected.primary);
    expect(scheme.primaryContainer, expected.primaryContainer);
    expect(scheme.surface, const Color(0xFFF2F3F5));
    expect(
      _hueDelta(HSLColor.fromColor(scheme.primaryContainer).hue, seedHsl.hue),
      lessThanOrEqualTo(3),
      reason: '雾蓝容器必须贴近种子色相（蓝 218°），不能偏紫偏靛',
    );
    expect(
      _hueDelta(HSLColor.fromColor(scheme.primary).hue, seedHsl.hue),
      lessThanOrEqualTo(3),
    );
    expect(
      HSLColor.fromColor(scheme.primaryContainer).saturation,
      greaterThanOrEqualTo(0.70),
    );
    expect(
      _contrast(scheme.primaryContainer, scheme.onPrimaryContainer),
      greaterThanOrEqualTo(4.5),
    );
  });

  test('5.1.1 浅色 hero 面板与页面底色精确匹配老版主题公式', () {
    final scheme = Md3Scheme.fromSeed(Md3Theme.defaultBlue.seed, dark: false);
    // 按 v5.1.1 theme.dart: primaryContainer=tone(0.86, 0.75), surface=tone(0.955, 0.15)。
    expect(scheme.primaryContainer, const Color(0xFFC1D4F6));
    expect(scheme.surface, const Color(0xFFF2F3F5));
    expect(scheme.onPrimaryContainer, isNotNull);
  });

  test('AppTheme 浅色 hero 渐变首段取新容器色', () {
    activeMd3Theme = Md3Theme.defaultBlue;
    customSeedColor = null;
    activeCustomTheme = null;
    addTearDown(() => AppTheme.apply(Brightness.dark));
    AppTheme.apply(Brightness.light);

    final scheme = Md3Scheme.fromSeed(Md3Theme.defaultBlue.seed, dark: false);
    expect(AppTheme.heroGradient.first, scheme.primaryContainer);
    expect(
      HSLColor.fromColor(AppTheme.heroGradient.first).saturation,
      greaterThanOrEqualTo(0.28),
    );
    expect(AppTheme.onHero, scheme.onPrimaryContainer);
  });
}
