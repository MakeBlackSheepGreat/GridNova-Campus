import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/ui/theme.dart';

const String _viewsPath =
    'third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2/0.1.77/views.json';

/// 版本夹具来自本地嵌入式插件仓；CI 检出没有该目录时整组跳过。
final bool _pluginRepoReady = Directory(
  'third_party/swust_plugins_repo/plugins-v2',
).existsSync();

Map<String, Object?> _loadViews() {
  return jsonDecode(File(_viewsPath).readAsStringSync())
      as Map<String, Object?>;
}

PageDefinition _page(Map<String, Object?> views, String id) {
  final pages = views['pages']! as Map<String, Object?>;
  return DeclarativeViews.parse({
    'schemaVersion': 2,
    'pages': {id: pages[id]},
  }).page(id)!;
}

ThemeData _mistBlueLightTheme() {
  final s = Md3Scheme.fromSeed(const Color(0xFF5D78D6), dark: false);
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: s.seed).copyWith(
      primary: s.primary,
      onPrimary: s.onPrimary,
      primaryContainer: s.primaryContainer,
      onPrimaryContainer: s.onPrimaryContainer,
      surface: s.surface,
      onSurface: s.onSurface,
      surfaceContainer: s.surfaceContainer,
      surfaceContainerHighest: s.surfaceVariant,
      outline: s.outline,
      onSurfaceVariant: s.onSurfaceVariant,
    ),
  );
}

Future<void> _pumpPage(
  WidgetTester tester,
  PageDefinition definition,
  Map<String, Object?> data, {
  double width = 360,
  double height = 800,
  double textScale = 1.0,
  bool floatingBottomBar = false,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final theme = _mistBlueLightTheme();
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, height),
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(
          body: Stack(
            children: [
              DeclarativePage(definition: definition, data: data),
              if (floatingBottomBar)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 12,
                  height: 66,
                  child: const ColoredBox(
                    key: ValueKey('synthetic-floating-nav'),
                    color: Color(0xFFFFFFFF),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

List<Map<String, Object?>> _syntheticClasses() {
  return [
    for (var i = 0; i < 12; i++)
      {
        'name': '合成创新实践班第${i + 1}号名称较长测试',
        'host': i < 5 ? '合成学院甲' : '合成学院乙',
        'summary': '这是一段用于验证两行摘要省略的合成介绍文本，包含中文与 IoTApplicationTechnology 混合内容。',
        'paragraphs': [
          {'title': '一、负责人介绍', 'text': '合成负责人简介正文，用于测试多行节奏与底栏留白。'},
          {'title': '二、班级简介', 'text': '合成班级简介正文。' * 12},
          {'title': '三、培养模式', 'text': '合成培养模式正文末段，应该完整出现在底栏上方。'},
        ],
      },
  ];
}

Map<String, Object?> _authData(String state) {
  return {
    'authState': state,
    'authPhoneMasked': '138****1234',
    'authLastAtText': '2 小时前',
    'lastSuccessfulSyncText': '上次成功同步 2026-12-20 08:30',
    'sourceCountText': '2',
    'jwglxtEnabled': true,
    'aexpEnabled': true,
    'matrixEnabled': false,
    'jwglxtStatusLabel': '未同步',
    'aexpStatusLabel': '未同步',
    'matrixStatusLabel': '未同步',
    'jwglxtStatusDetail': '正方教务 · 尚未同步',
    'aexpStatusDetail': '正方 AEXP · 尚未同步',
    'matrixStatusDetail': '矩阵教务 · 尚未同步',
    'jwglxtIconTone': 'accent',
    'aexpIconTone': 'success',
    'matrixIconTone': 'accent',
    'jwglxtStatusTone': 'neutral',
    'aexpStatusTone': 'neutral',
    'matrixStatusTone': 'neutral',
    'jwglxtBorderTone': 'card',
    'aexpBorderTone': 'card',
    'matrixBorderTone': 'card',
    'jwglxtEffectiveCode': 'idle',
    'aexpEffectiveCode': 'idle',
    'matrixEffectiveCode': 'idle',
    'recommendedFull': false,
    'syncBusy': false,
    'hasSyncResult': false,
  };
}

void main() {
  if (!_pluginRepoReady) {
    test(
      '插件仓夹具缺失时跳过校本页面对齐用例',
      () {},
      skip: '需要本地 third_party/swust_plugins_repo 插件仓',
    );
    return;
  }

  late Map<String, Object?> views;

  setUpAll(() {
    views = _loadViews();
  });

  testWidgets('H-03/H-20 实测差距：雾蓝下 hub 横幅为 primaryContainer 蓝卡且普通卡呈灰底', (
    tester,
  ) async {
    await _pumpPage(tester, _page(views, 'hub'), {
      'hubOrder': [
        'calendar',
        'jw',
        'innovation',
        'shuttle',
        'contacts',
        'facilities',
      ],
      'hubPinned': <String>[],
      'hubHidden': <String>[],
    });
    final scheme = _mistBlueLightTheme().colorScheme;

    final bannerContainer = tester.widget<Container>(
      find
          .ancestor(of: find.text('入口访问说明'), matching: find.byType(Container))
          .first,
    );
    final bannerBox = bannerContainer.decoration as BoxDecoration;
    expect(bannerBox.color, scheme.primaryContainer);
    expect(bannerBox.color, isNot(scheme.surfaceContainer));

    final linkCardContainer = tester.widget<Container>(
      find
          .ancestor(
            of: find.textContaining('教学管理信息服务平台'),
            matching: find.byType(Container),
          )
          .first,
    );
    final cardBox = linkCardContainer.decoration as BoxDecoration;
    final expectedCardFill = Color.alphaBlend(
      scheme.onSurface.withValues(alpha: 0.08),
      scheme.surface,
    );
    expect(cardBox.color, expectedCardFill);
    expect(cardBox.color, isNot(scheme.surfaceContainer));
  });

  testWidgets('H-11 实测差距：hub 统一认证入口副标题在 360/320dp 下折行且无溢出', (tester) async {
    for (final width in [360.0, 320.0]) {
      for (final scale in [1.0, 1.3]) {
        await _pumpPage(
          tester,
          _page(views, 'hub'),
          {
            'hubOrder': [
              'jw',
              'calendar',
              'innovation',
              'shuttle',
              'contacts',
              'facilities',
            ],
            'hubPinned': <String>[],
            'hubHidden': <String>[],
          },
          width: width,
          textScale: scale,
        );
        expect(
          tester.takeException(),
          isNull,
          reason: '$width/$scale hub overflow',
        );

        final target = find.text('短信登录遇图形验证码 / 交互验证时手动完成；不读取或保存输入');
        await tester.scrollUntilVisible(
          target,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        final paragraph = tester.renderObject<RenderParagraph>(target);
        final textStyle = tester.widget<Text>(target).style!;
        final oneLine =
            (textStyle.fontSize! * (textStyle.height ?? 1.35)) * scale;
        expect(
          paragraph.size.height,
          greaterThan(oneLine * 1.2),
          reason: '统一认证入口副标题在 $width/$scale 折成多行',
        );
      }
    }
  });

  testWidgets('I-04 实测差距：创新班页内无招生简章卡（被移至 hub 分组）', (tester) async {
    await _pumpPage(tester, _page(views, 'innovation'), {
      'innovationClasses': _syntheticClasses(),
    });
    expect(find.text('12 个班 · 2 个依托单位'), findsOneWidget);
    expect(find.text('招生简章'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('I-13/底栏避让 实测差距：innovationDetail bottomNav=false 且 bottom=24', (
    tester,
  ) async {
    await _pumpPage(
      tester,
      _page(views, 'innovationDetail'),
      {
        'className': '合成创新实践班第1号名称较长测试',
        'classParagraphs': _syntheticClasses().first['paragraphs'],
      },
      height: 700,
      floatingBottomBar: true,
    );
    final navRect = tester.getRect(
      find.byKey(const ValueKey('synthetic-floating-nav')),
    );
    // 详情页多出顶部 hero 卡使总内容略超一屏；将 hero 卡与首段放大以构造确定性滚到底场景。
    final detailDef = _page(views, 'innovationDetail');
    expect(detailDef.listPadding!.bottomNav, isFalse);
    final paddingBottom = detailDef.listPadding!.bottom;
    expect(paddingBottom, 24);
    expect(
      paddingBottom,
      lessThan(112),
      reason:
          '宿主 HomePage 悬浮胶囊底栏高约 94dp（66+12+16），bottomNav=false 时 bottom=$paddingBottom 无法避让',
    );
    expect(navRect.top, lessThan(700));
  });

  testWidgets('A-08/A-11/A-10 实测差距：计数偏左、按钮高 48(非46)且无旧系统分组', (tester) async {
    await _pumpPage(tester, _page(views, 'auth'), _authData('signedOut'));
    expect(tester.takeException(), isNull);

    final trailingText = tester.widget<Text>(find.text('2 / 3 已启用'));
    final trailingRender = tester.renderObject<RenderParagraph>(
      find.text('2 / 3 已启用'),
    );
    final origin = trailingRender.localToGlobal(Offset.zero).dx;
    final boxes = trailingRender.getBoxesForSelection(
      const TextSelection(baseOffset: 0, extentOffset: 20),
    );
    final visualRight =
        origin + boxes.map((b) => b.right).reduce((a, b) => a > b ? a : b);
    expect(
      (344.0 - visualRight).abs(),
      greaterThan(30),
      reason:
          'A-08 row 默认 flex=[1,1] 将两栏 50/50 均分，右侧计数文字右缘=$visualRight 距视口右缘 344 还差 ${(344.0 - visualRight).toStringAsFixed(1)}dp',
    );
    expect(trailingText.textAlign, TextAlign.start);

    for (final label in ['轻量同步', '全量']) {
      final textFinder = find.text(label, skipOffstage: false);
      await tester.scrollUntilVisible(
        textFinder,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      final visibleText = find.text(label);
      final buttonType = label == '轻量同步' ? FilledButton : OutlinedButton;
      final buttonFinder = find.ancestor(
        of: visibleText,
        matching: find.byType(buttonType),
      );
      if (buttonFinder.evaluate().isEmpty) {
        await tester.ensureVisible(visibleText);
        await tester.pumpAndSettle();
      }
      final resolvedButton = find.ancestor(
        of: find.text(label),
        matching: find.byType(buttonType),
      );
      expect(resolvedButton, findsOneWidget);
      final buttonHeight = tester.getSize(resolvedButton.first).height;
      expect(
        buttonHeight,
        48,
        reason:
            'A-11 视图声明 height:44，宿主 ThemeData Filled/OutlinedButton minimumSize=48 覆盖为 48（基准为 46）',
      );
    }

    expect(
      find.text('旧系统'),
      findsNothing,
      reason: 'A-10 矩阵教务当前与主力源平铺，无「旧系统」分组',
    );
  });

  testWidgets('A-20 实测差距：登录 sheet 发送按钮整行宽 316 独占一行', (tester) async {
    await _pumpPage(
      tester,
      _page(views, 'auth'),
      _authData('signedOut'),
      height: 900,
    );
    await tester.tap(find.text('手机号登录'));
    await tester.pumpAndSettle();

    final sendText = find.text('获取动态码');
    expect(sendText, findsOneWidget);
    final outlined = find.ancestor(
      of: sendText,
      matching: find.byType(OutlinedButton),
    );
    final filled = find.ancestor(
      of: sendText,
      matching: find.byType(FilledButton),
    );
    final btnFinder = outlined.evaluate().isNotEmpty ? outlined : filled;
    expect(btnFinder, findsOneWidget);
    final sendRect = tester.getRect(btnFinder);
    expect(sendRect.width, closeTo(316, 1));
    expect(
      sendRect.width,
      greaterThan(136),
      reason: 'A-20 发送按钮目标宽约 116，实测宽=${sendRect.width}（整行独占）',
    );
    expect(tester.takeException(), isNull);
  });
}
