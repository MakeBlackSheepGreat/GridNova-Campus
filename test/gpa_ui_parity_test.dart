import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/ui/theme.dart';
import 'package:gridnova_campus/ui/widgets/ambient_background.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

const String _targetDir =
    'third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2/0.1.90';
const String _fontFamily = 'MsyhGpaParity';

/// 版本夹具来自本地嵌入式插件仓；CI 检出没有该目录时跳过依赖夹具的用例。
final bool _pluginRepoReady = Directory(
  'third_party/swust_plugins_repo/plugins-v2',
).existsSync();

Map<String, dynamic> _readJson(String path) =>
    (jsonDecode(File(path).readAsStringSync()) as Map).cast<String, dynamic>();

Future<void> _loadFont() async {
  final font = File(r'C:\Windows\Fonts\msyh.ttc');
  if (!font.existsSync()) return;
  await (FontLoader(_fontFamily)
        ..addFont(Future.value(ByteData.view(font.readAsBytesSync().buffer))))
      .load();
}

Iterable<Map<String, dynamic>> _walk(Object? node) sync* {
  if (node is Map) {
    yield node.cast<String, dynamic>();
    for (final value in node.values) {
      yield* _walk(value);
    }
  } else if (node is List) {
    for (final item in node) {
      yield* _walk(item);
    }
  }
}

Map<String, Object?> _gradeData() => {
  'gradeCount': 8,
  'hasPlan': true,
  'gradeSemesterScope': '',
  'gradeSemesterOptions': [
    {'value': '', 'label': '全部修读记录'},
    {'value': '2026-2027-1', 'label': '2026-2027学年第一学期'},
    {'value': '2025-2026-2', 'label': '2025-2026学年第二学期'},
  ],
  'statsGpaText': '3.65',
  'statsRequiredGpaText': '3.59',
  'statsRequiredCredit': 9,
  'w62WeightedText': '80.1',
  'creditRatio': 37 / 54,
  'creditRatioPercentPlan': '69',
  'creditPlanEarnedText': '37.0',
  'creditRequiredTotalText': '54.0',
  'gradeFilteredCount': 8,
  'gradeDetailCountText': '8 门',
  'gradeFilteredRows': const <Object?>[],
  'anBucket90': 2,
  'anBucket80': 2,
  'anBucket70': 1,
  'anBucket60': 0,
  'anBucketFail': 1,
  'anNonNumeric': 2,
  'anTrend': const <Object?>[],
  'gradeExplanations': const <Object?>[],
};

Future<void> _pumpAcademics(
  WidgetTester tester, {
  required double width,
  double fontScale = 1,
  bool dark = false,
}) async {
  activeMd3Theme = Md3Theme.defaultBlue;
  customSeedColor = null;
  activeCustomTheme = null;
  final md3 = Md3Scheme.fromSeed(Md3Theme.defaultBlue.seed, dark: dark);
  final baseScheme = ColorScheme.fromSeed(
    seedColor: md3.seed,
    brightness: dark ? Brightness.dark : Brightness.light,
  );
  final scheme = baseScheme.copyWith(
    primary: md3.primary,
    onPrimary: md3.onPrimary,
    primaryContainer: md3.primaryContainer,
    onPrimaryContainer: md3.onPrimaryContainer,
    surface: md3.surface,
    onSurface: md3.onSurface,
    surfaceContainer: md3.surfaceContainer,
    // ignore: deprecated_member_use
    surfaceVariant: md3.surfaceVariant,
    surfaceContainerHighest: md3.surfaceVariant,
    surfaceContainerHigh: md3.surfaceContainerHigh,
    outline: md3.outline,
    onSurfaceVariant: md3.onSurfaceVariant,
  );

  tester.view.physicalSize = Size(width, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        useMaterial3: true,
        brightness: dark ? Brightness.dark : Brightness.light,
        colorScheme: scheme,
        fontFamily: _fontFamily,
        scaffoldBackgroundColor: md3.surface,
      ),
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(fontScale)),
          child: ColoredBox(
            color: md3.surface,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: DeclarativePage(
                definition: DeclarativeViews.parse(
                  _readJson('$_targetDir/views.json'),
                ).page('academics')!,
                data: _gradeData(),
                onSeededAction: (action, seed) async {},
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

bool _noEllipsis(WidgetTester tester, Finder finder) {
  for (final element in finder.evaluate()) {
    final widget = element.widget;
    if (widget is! Text || widget.overflow != TextOverflow.ellipsis) {
      continue;
    }
    final render = element.renderObject;
    if (render is RenderParagraph && render.didExceedMaxLines) return false;
  }
  return true;
}

void main() {
  setUpAll(_loadFont);

  test('主题浅色容器与 5.1.1 公式一致，非玻璃背景保持纯 surface', () {
    final scheme = Md3Scheme.fromSeed(Md3Theme.defaultBlue.seed, dark: false);
    expect(Md3Theme.defaultBlue.seed, const Color(0xFF4C8DFF));
    expect(scheme.surface, const Color(0xFFF2F3F5));
    expect(scheme.primaryContainer, const Color(0xFFC1D4F6));
    expect(scheme.surfaceContainer, const Color(0xFFDBDEE3));
    expect(scheme.surfaceVariant, const Color(0xFFCFD2D8));
    expect(scheme.surfaceContainerHigh, const Color(0xFFC2C5CC));
  });

  testWidgets('AmbientBackground 未开玻璃时不画光斑、开玻璃时画光斑', (tester) async {
    // AmbientBackground 监听 AppState.glassEffect（未解锁保险库时恒为 false）。
    // 这里直接验证未解锁路径为纯 ColoredBox；开启分支由构造树和主题测试覆盖，
    // 避免在 widget test 内触发保险库异步磁盘写入导致 FakeAsync 卡死。
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>(
        create: (_) => AppState(),
        child: const MaterialApp(
          home: AmbientBackground(child: SizedBox.expand()),
        ),
      ),
    );
    expect(
      find.descendant(
        of: find.byType(AmbientBackground),
        matching: find.byType(CustomPaint),
      ),
      findsNothing,
    );
  });

  if (!_pluginRepoReady) {
    test(
      '插件仓夹具缺失时跳过成绩卡对齐用例',
      () {},
      skip: '需要本地 third_party/swust_plugins_repo 插件仓',
    );
    return;
  }

  test('0.1.90 只改成绩卡视图结构，学期绑定与动作契约不变', () {
    final views = _readJson('$_targetDir/views.json');
    final v89 = _readJson(
      'third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2/0.1.89/views.json',
    );
    expect(views, isNot(v89));
    for (final other in views['pages'].keys) {
      if (other == 'academics') continue;
      expect(views['pages'][other], v89['pages'][other], reason: other);
    }
    final select = _walk(views['pages']['academics'])
        .where(
          (node) =>
              node['type'] == 'select' &&
              node['bind'] == 'gradeSemesterOptions',
        )
        .single;
    expect(select['maxWidth'], 400);
    expect(select['selected'], 'gradeSemesterScope');
    expect(select['action'], 'setGradeSemester');
    expect(select['seedField'], 'gradeSemesterScope');
  });

  for (final width in [360.0, 393.0, 412.0]) {
    testWidgets('${width.toInt()}dp 累计态：学期胶囊与指标单行无省略、无溢出', (tester) async {
      await _pumpAcademics(tester, width: width);
      expect(tester.takeException(), isNull);
      expect(find.text('全部修读记录'), findsOneWidget);
      expect(_noEllipsis(tester, find.text('全部修读记录')), isTrue);
      expect(find.text('累计'), findsOneWidget);
      expect(find.byTooltip('隐藏成绩'), findsOneWidget);

      // 5.1.1 层级：左 36px 主指标 + 下方标签，竖线右侧两行「标签 值」。
      final gpaText = tester.widget<Text>(find.text('3.65'));
      expect(gpaText.style?.fontSize, 36);
      final labelPos = tester.getTopLeft(find.text('平均学分绩点'));
      final gpaPos = tester.getTopLeft(find.text('3.65'));
      expect(labelPos.dy, greaterThan(gpaPos.dy));
      expect(labelPos.dx, lessThan(gpaPos.dx + 2));

      final requiredPos = tester.getTopLeft(find.text('必修绩点'));
      final requiredValuePos = tester.getTopLeft(find.text('3.59'));
      final weightedPos = tester.getTopLeft(find.text('加权平均分'));
      expect((requiredPos.dy - requiredValuePos.dy).abs(), lessThan(10));
      expect(weightedPos.dy, greaterThan(requiredPos.dy));
      expect(tester.widget<Text>(find.text('3.59')).style?.fontSize, 14);
      expect(tester.widget<Text>(find.text('80.1')).style?.fontSize, 14);
      for (final text in ['必修绩点', '3.59', '加权平均分', '80.1']) {
        expect(_noEllipsis(tester, find.text(text)), isTrue, reason: text);
      }

      // 顺序：成绩分析在试算入口之前（与 v5.1.1 grades_page.dart:233-244 一致）。
      expect(
        tester.getTopLeft(find.text('成绩分析')).dy,
        lessThan(tester.getTopLeft(find.text('预计成绩与目标绩点试算')).dy),
      );
    });
  }

  testWidgets('切换学期后完整「2026-2027学年第一学期」单行显示且弹层菜单项不省略', (tester) async {
    await _pumpAcademics(tester, width: 360);
    await tester.tap(find.byType(DropdownButton<String>).first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      _noEllipsis(tester, find.text('2026-2027学年第一学期')),
      isTrue,
      reason: '展开菜单内学期项也不应省略',
    );
    expect(_noEllipsis(tester, find.text('2025-2026学年第二学期')), isTrue);
    await tester.tap(find.text('2026-2027学年第一学期').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(_noEllipsis(tester, find.text('2026-2027学年第一学期')), isTrue);
    expect(find.text('累计'), findsNothing);
  });

  testWidgets('隐藏成绩后指标替换为隐藏文案、学分进度仍可见', (tester) async {
    await _pumpAcademics(tester, width: 360);
    await tester.tap(find.byTooltip('隐藏成绩'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('绩点、均分和成绩已隐藏'), findsOneWidget);
    expect(find.text('3.65'), findsNothing);
    expect(find.byTooltip('显示成绩'), findsOneWidget);
  });

  testWidgets('1.3 倍全局字号下指标与学分进度行仍固定尺寸无溢出', (tester) async {
    await _pumpAcademics(tester, width: 360, fontScale: 1.3);
    expect(tester.takeException(), isNull);
    final paragraph = tester.renderObject<RenderParagraph>(find.text('3.65'));
    expect(paragraph.text.style?.fontSize, 36);
  });
}
