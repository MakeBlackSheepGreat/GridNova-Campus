import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:gridnova_campus/ui/theme.dart';
import 'package:gridnova_campus/ui/theme_page.dart';
import 'package:provider/provider.dart';

class _ThemeTestState extends AppState {
  String _mode = 'light';
  @override
  String get themeMode => _mode;
  @override
  Future<void> setThemeMode(String mode) async {
    _mode = mode;
    notifyStateChanged();
  }
}

Future<void> _reveal(WidgetTester tester, String text) async {
  for (var i = 0; i < 12 && find.text(text).evaluate().isEmpty; i++) {
    await tester.drag(find.byType(ListView).first, const Offset(0, -340));
    await tester.pumpAndSettle();
  }
  expect(find.text(text), findsWidgets, reason: '主题页应展示 $text');
}

void main() {
  testWidgets('主题页对齐晨雾玻璃设计：明暗预览、精选雾蓝等配色、晨雾玻璃、壁纸与主题包', (tester) async {
    final original = AppTheme.isDark ? Brightness.dark : Brightness.light;
    addTearDown(() => AppTheme.apply(original));
    AppTheme.apply(Brightness.light);
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final state = _ThemeTestState();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(theme: AppTheme.light(), home: const ThemePage()),
      ),
    );
    await tester.pumpAndSettle();
    for (final text in [
      '主题',
      '明暗',
      '浅色',
      '深色',
      '跟随系统',
      '配色',
      '雾蓝',
      '黛青',
      '暮紫',
      '松石',
      '琥珀',
      '石墨',
      '晨雾玻璃',
    ]) {
      expect(find.text(text), findsWidgets, reason: '主题页应展示 $text');
    }
    expect(Md3Theme.featured.map((e) => e.label), [
      '雾蓝',
      '黛青',
      '暮紫',
      '松石',
      '琥珀',
      '石墨',
    ]);
    expect(tester.takeException(), isNull);
    for (final text in ['壁纸', '主题包与自定义', '自定义样式', '保存样式']) {
      await _reveal(tester, text);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('主题页窄屏大字号无布局溢出，可切换深色预览', (tester) async {
    final original = AppTheme.isDark ? Brightness.dark : Brightness.light;
    addTearDown(() => AppTheme.apply(original));
    AppTheme.apply(Brightness.light);
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final state = _ThemeTestState();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          theme: AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.25)),
            child: child!,
          ),
          home: const ThemePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('深色'));
    await tester.pumpAndSettle();
    expect(state.themeMode, 'dark');
    expect(tester.takeException(), isNull);
  });
}
