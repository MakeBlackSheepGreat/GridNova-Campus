/// 端到端 UI 冒烟测试：从「首次启动」到「进入课表主界面」。
///
/// 关键点：`testWidgets` 运行在 FakeAsync 时钟里，保险库的文件读写与 PBKDF2
/// 是真实异步操作，必须放进 `tester.runAsync` 才会真正完成——否则 await 永远挂起。
/// 应用里有 indeterminate 进度条，因此也不使用 `pumpAndSettle`，改为有限帧推进。
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/main.dart';
import 'package:gridnova_campus/ui/sources_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:gridnova_campus/ui/theme.dart';
import 'package:gridnova_campus/ui/widgets/restore_backup.dart';

/// 有限帧推进：避免 indeterminate 进度条让 pumpAndSettle 永远等不到静止。
Future<void> settle(WidgetTester tester, {int frames = 12}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 80));
  }
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('gridnova_campus_ui_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  AppState buildState() => AppState(
    vault: Vault(
      directory: tempDir,
      // 测试环境没有系统密钥库，用内存实现代替。
      keyStore: InMemoryKeyStore(),
      crypto: CryptoService(),
    ),
  );

  void sizePhone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
  }

  Future<void> mount(WidgetTester tester, AppState state) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const GridNovaApp(),
      ),
    );
    await settle(tester);
  }

  testWidgets('无关通知不重建应用与主导航，主题仍然更新且已外置学业不复活', (tester) async {
    sizePhone(tester);
    final state = buildState();
    await tester.runAsync(() async {
      await state.init();
      await state.createVault();
    });
    await mount(tester, state);
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    final tabs = tester.widget<IndexedStack>(find.byType(IndexedStack).first);
    state.refreshUi();
    await tester.pump();
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)), same(app));
    expect(
      tester.widget<IndexedStack>(find.byType(IndexedStack).first),
      same(tabs),
    );
    // 旧数值 tab=1 指向已外置的学业页：回落到课表，不重新挂回成绩/考试。
    state.browsing.tab = 1;
    await settle(tester);
    expect(
      tester.widget<IndexedStack>(find.byType(IndexedStack).first).index,
      0,
    );
    expect(find.text('考试'), findsNothing);
    await tester.runAsync(() => state.setThemeMode('dark'));
    await settle(tester);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
  });

  testWidgets('首次启动展示精简欢迎页并可开始使用或恢复备份', (tester) async {
    sizePhone(tester);
    final state = buildState();
    await tester.runAsync(() => state.init());

    await mount(tester, state);

    // 首次使用页只保留「是什么 + 两条关键说明 + 开始或恢复」。
    expect(find.text('欢迎使用格新校园'), findsOneWidget);
    expect(find.text('无需登录也能用'), findsOneWidget);
    expect(find.text('数据只存本机'), findsOneWidget);
    expect(find.textContaining('课表、成绩、考试与日程'), findsOneWidget);
    expect(
      find.textContaining(
        RegExp(r'西南科技大学|西南科大|西科大|SWUST', caseSensitive: false),
        findRichText: true,
      ),
      findsNothing,
    );
    final start = find.widgetWithText(FilledButton, '开始使用');
    expect(tester.widget<FilledButton>(start).enabled, isTrue);
    final restore = find.widgetWithText(TextButton, '从备份恢复');
    expect(tester.widget<TextButton>(restore).enabled, isTrue);
  });

  testWidgets('自动打开失败后显示恢复操作，避免一直加载', (tester) async {
    sizePhone(tester);
    final state = buildState();
    await tester.runAsync(() async {
      await File('${tempDir.path}/${Vault.fileName}').writeAsBytes([1, 2, 3]);
      await state.init();
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: state,
          child: const GridNovaApp(),
        ),
      );
      for (var i = 0; i < 100 && state.busy; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await settle(tester);
    expect(find.text('打不开本地数据'), findsOneWidget);
    expect(find.text('导入明文备份'), findsOneWidget);
    expect(find.text('重新尝试打开'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('恢复前显示记录数量，取消不会确认覆盖', (tester) async {
    sizePhone(tester);
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    final result = confirmRestore(
      tester.element(find.byType(Scaffold)),
      VaultDocument(
        courses: [Course(id: 'c', semesterId: 's', name: '数学')],
      ),
    );
    await settle(tester);
    expect(find.textContaining('1 门课程'), findsOneWidget);
    expect(find.textContaining('覆盖本机当前数据'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await settle(tester);
    expect(await result, isFalse);
  });

  testWidgets('创建保险库后进入课表主界面，底部导航齐全', (tester) async {
    sizePhone(tester);
    final state = buildState();
    await tester.runAsync(() => state.init());

    await mount(tester, state);
    expect(find.text('欢迎使用格新校园'), findsOneWidget);

    // 直接走 AppState（真实 IO 放在 runAsync 里），再验证 UI 反应。
    await tester.runAsync(() => state.createVault());
    await settle(tester);

    // 综合页与学业页校本模块已撤出默认应用；默认底栏只保留课表与设置。
    expect(find.text('课表'), findsOneWidget);
    expect(find.text('成绩'), findsNothing);
    expect(find.text('综合'), findsNothing);
    expect(find.text('设置'), findsOneWidget);
    // AI 球默认不显示——见 Settings.showAiOrb。
    //
    // 之前这里断言它存在，但产品上改成了默认关闭：球占着底栏
    // 最显眼的位置，而大部分用户只是看课表。想开的人在设置里开。
    expect(find.byIcon(Icons.auto_awesome_rounded), findsNothing);

    // 无数据时应显示引导，而不是空白页。
    expect(find.text('自定义课表'), findsOneWidget);
    expect(find.textContaining('还没有课程。'), findsOneWidget);
  });

  testWidgets('横屏下未登录操作可滚动到悬浮底栏上方', (tester) async {
    tester.view.physicalSize = const Size(1600, 720);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final state = buildState();
    await tester.runAsync(() async {
      await state.init();
      await state.createVault();
    });
    await mount(tester, state);
    await settle(tester);

    final action = find.widgetWithText(FilledButton, '添加自定义课程');
    await tester.ensureVisible(action);
    await settle(tester);

    final actionRect = tester.getRect(action);
    final tab = find
        .ancestor(
          of: find.text('课表').last,
          matching: find.byType(GestureDetector),
        )
        .first;
    final tabRect = tester.getRect(tab);
    expect(actionRect.bottom, lessThanOrEqualTo(tabRect.top));
  });

  testWidgets('重启后能读到已保存的数据（回归：init 必须接上 repository）', (tester) async {
    sizePhone(tester);
    final store = InMemoryKeyStore();
    final dir = tempDir;

    // 第一次：创建保险库并写入一份会话
    final vaultA = Vault(
      directory: dir,
      keyStore: store,
      crypto: CryptoService(),
    );
    final first = AppState(vault: vaultA);
    await tester.runAsync(() async {
      await first.init();
      await first.createVault();
      first.repository!.document.settings = first.repository!.document.settings
          .copyWith(onboardingSeen: true);
      // 测试里跳过首次启动的强制阅读弹窗
      first.repository!.document.settings = first.repository!.document.settings
          .copyWith(onboardingSeen: true);
      await first.vault?.save();
      vaultA.document!.campus = CampusAccount(
        phone: '13800138000',
        cookies: const [
          {
            'name': 'CASTGC',
            'value': 'x',
            'domain': 'cas.swust.edu.cn',
            'path': '/',
          },
        ],
      );
      await vaultA.save();
    });
    expect(first.repository, isNotNull);

    // 第二次：全新 AppState，同一台设备、同一把密钥，模拟应用重启
    final second = AppState(
      vault: Vault(directory: dir, keyStore: store, crypto: CryptoService()),
    );
    await tester.runAsync(() => second.init());

    // 这几条断言正是曾经失败的点：数据在磁盘上，但状态层没接上。
    expect(second.repository, isNotNull, reason: 'init 后必须把文档接进 repository');
    expect(second.isAuthenticated, isTrue, reason: '会话 Cookie 应该被读出来');
    expect(second.sources, isNotEmpty, reason: '数据源应该被读出来');
    expect(second.semester, isNotNull, reason: '学期应该被读出来');
  });
  testWidgets('锁定后重新打开不需要密码', (tester) async {
    sizePhone(tester);
    final state = buildState();
    await tester.runAsync(() async {
      await state.init();
      await state.createVault();
      state.repository!.document.settings = state.repository!.document.settings
          .copyWith(onboardingSeen: true);
    });

    await mount(tester, state);
    expect(find.text('课表'), findsOneWidget);

    state.lock();
    await settle(tester);
    expect(state.repository, isNull);

    // 设备密钥还在，直接重开即可，没有任何密码输入环节。
    await tester.runAsync(() => state.openVault());
    await settle(tester);

    expect(find.text('课表'), findsOneWidget);
  });

  testWidgets('数据源页预置四类教务系统里的三类', (tester) async {
    sizePhone(tester);
    final state = buildState();
    await tester.runAsync(() async {
      await state.init();
      await state.createVault();
      state.repository!.document.settings = state.repository!.document.settings
          .copyWith(onboardingSeen: true);
    });

    await mount(tester, state);

    // 数据源已移到设置页的二级页面。直接渲染内容组件，
    // 避免依赖导航层级（那是 UI 细节，不是这条测试要验的）。
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ChangeNotifierProvider<AppState>.value(
          value: state,
          child: const Scaffold(body: SourcesBody()),
        ),
      ),
    );
    await settle(tester);

    expect(find.text('新教务系统'), findsWidgets);
    expect(find.text('老教务系统'), findsWidgets);
    expect(find.text('实验教务系统'), findsWidgets);
  });

  test('深色主题的对比度基线', () {
    final theme = AppTheme.dark();
    expect(theme.brightness, Brightness.dark);
    expect(theme.scaffoldBackgroundColor, AppTheme.bg);
    final bg = AppTheme.bg.computeLuminance();
    final fg = AppTheme.textPrimary.computeLuminance();
    expect((fg - bg).abs(), greaterThan(0.5));
  });
}
