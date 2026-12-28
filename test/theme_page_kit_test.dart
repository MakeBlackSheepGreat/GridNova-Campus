import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/app_plugins.dart';
import 'package:gridnova_campus/ui/about_page.dart';
import 'package:gridnova_campus/ui/data_management_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:gridnova_campus/ui/theme.dart';
import 'package:gridnova_campus/ui/theme_page.dart';
import 'package:gridnova_campus/ui/widgets/glass.dart';
import 'package:gridnova_campus/ui/widgets/theme_page_kit.dart';
import 'package:provider/provider.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  setUp(() async => appPlugins.detachStore());
  tearDown(() async => appPlugins.detachStore());

  testWidgets('主题背景随明暗、内置种子和自定义种子动态计算并保持可读性', (tester) async {
    final originalBrightness = AppTheme.isDark
        ? Brightness.dark
        : Brightness.light;
    final originalTheme = activeMd3Theme;
    final originalSeed = customSeedColor;
    final originalCustom = activeCustomTheme;
    addTearDown(() {
      activeMd3Theme = originalTheme;
      customSeedColor = originalSeed;
      activeCustomTheme = originalCustom;
      AppTheme.apply(originalBrightness);
    });

    Future<({List<Color> colors, ColorScheme scheme})> capture({
      required Md3Theme theme,
      required bool dark,
      Color? customSeed,
    }) async {
      activeMd3Theme = theme;
      customSeedColor = customSeed;
      activeCustomTheme = null;
      AppTheme.apply(dark ? Brightness.dark : Brightness.light);
      late List<Color> colors;
      late ColorScheme scheme;
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: dark ? AppTheme.dark() : AppTheme.light(),
          home: Builder(
            builder: (context) {
              scheme = Theme.of(context).colorScheme;
              colors = themePageBackdropColors(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      await tester.pump();
      return (colors: colors, scheme: scheme);
    }

    final blueLight = await capture(theme: Md3Theme.defaultBlue, dark: false);
    final blueDark = await capture(theme: Md3Theme.defaultBlue, dark: true);
    final violetLight = await capture(theme: Md3Theme.violet, dark: false);
    final amberLight = await capture(theme: Md3Theme.amber, dark: false);
    final customLight = await capture(
      theme: Md3Theme.defaultBlue,
      dark: false,
      customSeed: const Color(0xFFD81B60),
    );

    expect(blueLight.colors, isNot(equals(blueDark.colors)));
    expect(blueLight.colors, isNot(equals(violetLight.colors)));
    expect(violetLight.colors, isNot(equals(amberLight.colors)));
    expect(blueLight.colors, isNot(equals(customLight.colors)));

    for (final theme in Md3Theme.values) {
      final light = await capture(theme: theme, dark: false);
      final dark = await capture(theme: theme, dark: true);
      for (final color in light.colors) {
        expect(
          color.computeLuminance(),
          greaterThan(0.5),
          reason: '${theme.label} 浅色背景应保持明亮',
        );
        expect(
          _contrast(color, light.scheme.onSurface),
          greaterThanOrEqualTo(4.5),
          reason: '${theme.label} 浅色背景正文对比度不足',
        );
      }
      for (final color in dark.colors) {
        expect(
          color.computeLuminance(),
          lessThan(0.20),
          reason: '${theme.label} 深色背景应保持深色',
        );
        expect(
          _contrast(color, dark.scheme.onSurface),
          greaterThanOrEqualTo(4.5),
          reason: '${theme.label} 深色背景正文对比度不足',
        );
      }
    }
  });

  testWidgets('共享二级页骨架、分组标题和 24 圆角卡片符合主题页规范', (tester) async {
    final originalBrightness = AppTheme.isDark
        ? Brightness.dark
        : Brightness.light;
    addTearDown(() => AppTheme.apply(originalBrightness));
    AppTheme.apply(Brightness.light);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final state = AppState();
    addTearDown(state.dispose);
    late List<Color> expectedColors;

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: ThemePageScaffold(
            title: '共享基础测试',
            body: Builder(
              builder: (context) {
                expectedColors = themePageBackdropColors(context);
                return ThemePageListView(
                  children: const [
                    ThemePageSectionLabel('分组标题'),
                    ThemePageCard(
                      children: [
                        Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('卡片内容'),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final appBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(appBar.centerTitle, isTrue);
    expect(appBar.backgroundColor, Colors.transparent);
    expect(appBar.elevation, 0);
    expect(appBar.scrolledUnderElevation, 0);
    expect(appBar.titleTextStyle?.fontSize, 20);
    expect(appBar.titleTextStyle?.fontWeight, FontWeight.w700);
    expect(find.byType(ThemePageBackdrop), findsOneWidget);
    expect(
      tester.widget<ThemePageBackdrop>(find.byType(ThemePageBackdrop)).child,
      isA<SafeArea>(),
    );
    final backdrop = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(ThemePageBackdrop),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    final gradient =
        (backdrop.decoration as BoxDecoration).gradient! as LinearGradient;
    expect(gradient.colors, expectedColors);

    final label = tester.widget<Text>(find.text('分组标题'));
    expect(label.style?.fontSize, 15);
    expect(label.style?.fontWeight, FontWeight.w700);
    final card = tester.widget<GlassCard>(find.byType(GlassCard));
    expect(card.radius, kCardRadius);
    expect(find.text('卡片内容'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('主题页、数据管理与关于页在明暗主题和窄屏大字号下无溢出', (tester) async {
    final originalBrightness = AppTheme.isDark
        ? Brightness.dark
        : Brightness.light;
    final originalTheme = activeMd3Theme;
    final originalSeed = customSeedColor;
    final originalCustom = activeCustomTheme;
    addTearDown(() {
      activeMd3Theme = originalTheme;
      customSeedColor = originalSeed;
      activeCustomTheme = originalCustom;
      AppTheme.apply(originalBrightness);
    });
    tester.view.physicalSize = const Size(1080, 2160);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final state = AppState();
    addTearDown(state.dispose);

    final cases = <({Widget page, String title, Md3Theme theme, bool dark})>[
      (
        page: const ThemePage(),
        title: '主题',
        theme: Md3Theme.defaultBlue,
        dark: false,
      ),
      (
        page: const ThemePage(),
        title: '主题',
        theme: Md3Theme.violet,
        dark: true,
      ),
      (
        page: const DataManagementPage(),
        title: '数据管理',
        theme: Md3Theme.amber,
        dark: false,
      ),
      (
        page: const DataManagementPage(),
        title: '数据管理',
        theme: Md3Theme.defaultBlue,
        dark: true,
      ),
      (
        page: const AboutPage(),
        title: '关于格新校园',
        theme: Md3Theme.teal,
        dark: false,
      ),
      (
        page: const AboutPage(),
        title: '关于格新校园',
        theme: Md3Theme.defaultBlue,
        dark: true,
      ),
    ];

    for (final entry in cases) {
      activeMd3Theme = entry.theme;
      customSeedColor = null;
      activeCustomTheme = null;
      AppTheme.apply(entry.dark ? Brightness.dark : Brightness.light);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: state,
          child: MaterialApp(
            key: UniqueKey(),
            theme: entry.dark ? AppTheme.dark() : AppTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.15)),
              child: child!,
            ),
            home: entry.page,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(AppBar, entry.title),
        findsOneWidget,
        reason: '${entry.title} 应使用共享透明顶栏',
      );
      expect(find.byType(ThemePageScaffold), findsOneWidget);
      expect(find.byType(ThemePageListView), findsOneWidget);
      expect(find.byType(ThemePageCard), findsWidgets);
      expect(tester.takeException(), isNull, reason: '${entry.title} 初始布局不应溢出');

      final scrollable = find.byType(Scrollable);
      if (scrollable.evaluate().isNotEmpty) {
        await tester.drag(scrollable.first, const Offset(0, -500));
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: '${entry.title} 滚动后布局不应溢出',
        );
      }
    }
  });
}
