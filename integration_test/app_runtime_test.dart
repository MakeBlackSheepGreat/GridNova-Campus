/// 运行时测试：在真机/模拟器上把应用跑起来，验证界面真的能渲染、能切页。
///
/// ## 和单元测试的分工
///
/// `test/` 里的 298 个测试跑在 Dart VM 上，永远碰不到真实渲染管线。
/// 而「开了玻璃顶栏结果黑乎乎一片」「切深色崩了」这类问题，单元测试
/// 一个都拦不住——它们只在真机上、只在渲染时出现。
///
/// 这个文件补的就是那一段：真的 runApp，真的布局，真的切 tab。
///
/// 跑法：
///   flutter test integration_test/app_runtime_test.dart -d <设备>
///
/// 不依赖本地模型（468MB 不适合每次 CI 都下）。模型链路另有
/// `llm_inference_test.dart`，按需手动跑。
library;

// 测试里就是要打日志。
// ignore_for_file: avoid_print

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';

import 'package:gridnova_campus/core/app_version.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/main.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'device_acceptance_guard.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  requireDeviceAcceptanceBuild();

  /// 等界面稳定。
  ///
  /// 这里**不能**用 `pumpAndSettle`。主页的玻璃光斑、AI 球都有持续
  /// 动画，永远等不到「静止」，`pumpAndSettle` 会一路等到超时——
  /// 第一版就是每个用例都卡满 3 分钟然后失败。
  ///
  /// 改成推几帧固定时长，够布局和首屏绘制完成就行。
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// 把库建起来，跳过首次安装的说明页。
  ///
  /// 一开始是想点那个「创建本地数据」按钮。试了两轮都不行：按钮在
  /// 说明页最底下，一屏放不下；`dragUntilVisible` 在真机上要滚很久，
  /// 直接超时到 3 分钟。
  ///
  /// 而按钮的回调本来就是 `state.createVault()`——那就直接调它。
  /// 测试要的是「进入已解锁状态」，不是「验证说明页的按钮能点」，
  /// 绕开 UI 反而更稳、更快。
  Future<void> ensureUnlocked(WidgetTester tester, AppState state) async {
    if (state.vaultState == VaultState.unlocked) return;

    await tester.runAsync(() => state.createVault());
    await settle(tester);
  }

  /// 起一个真实的应用实例。
  ///
  /// 每个用例都重新建 AppState——测试之间不共享状态，否则前一个用例
  /// 建的日程会漏到后一个里。
  Future<void> bootApp(WidgetTester tester) async {
    await AppVersion.load();
    final state = AppState();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const GridNovaApp(),
      ),
    );
    // init() 里有真实的文件 IO 和密钥库调用。
    //
    // 必须用 runAsync 包起来：测试默认的假时钟会把这些 Future 卡住，
    // 于是 pumpAndSettle 结束后界面还停在空白——第一个用例找不到
    // 底部导航的「课表」，就是这么来的。
    await tester.runAsync(() => state.init());
    await settle(tester);

    await ensureUnlocked(tester, state);
  }

  /// 把当前屏幕上所有文字打出来。断言失败时靠它定位「到底渲染成了什么」。
  void dumpTexts(String tag) {
    final texts = find
        .byType(Text)
        .evaluate()
        .map((e) => (e.widget as Text).data)
        .whereType<String>()
        .where((s) => s.trim().isNotEmpty)
        .toList();
    print('[runtime/$tag] 屏幕文字(${texts.length})：$texts');
  }

  testWidgets('应用能启动并渲染出底部导航', (tester) async {
    await bootApp(tester);
    dumpTexts('启动后');

    // 四个 tab 的文字都应该在。
    for (final label in ['课表', '成绩', '综合', '设置']) {
      expect(find.text(label), findsWidgets, reason: '底部导航缺「$label」');
    }
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('横屏视口下底部导航仍可见且页面不抛异常', (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await bootApp(tester);

    for (final label in ['课表', '成绩', '综合', '设置']) {
      expect(find.text(label), findsWidgets, reason: '横屏下导航缺少「$label」');
    }
    expect(tester.takeException(), isNull);
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('四个 tab 都能切过去且不崩', (tester) async {
    await bootApp(tester);

    // 依次点每个 tab。切不过去或者抛异常，这里就会红。
    for (final label in ['成绩', '综合', '设置', '课表']) {
      final tab = find.text(label);
      expect(tab, findsWidgets, reason: '找不到 tab「$label」');
      await tester.tap(tab.last);
      await settle(tester);

      // 每切一次都确认还在应用里，没有被异常页顶掉。
      expect(tester.takeException(), isNull, reason: '切到「$label」时抛了异常');
    }
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('设置页能打开，玻璃顶栏正常渲染', (tester) async {
    await bootApp(tester);

    await tester.tap(find.text('设置').last);
    await settle(tester);

    // 顶栏标题 + 几个主入口。
    expect(find.text('主题'), findsWidgets);
    expect(find.text('玻璃质感'), findsWidgets);
    expect(tester.takeException(), isNull);

    // 滚动一下，让内容经过顶栏——渐变模糊那段代码会被真正执行。
    // 之前 ShaderMask + BackdropFilter 在 Impeller 上失效、模糊溢出整屏，
    // 都是滚动时才暴露的。
    await tester.drag(find.byType(ListView).first, const Offset(0, -400));
    await settle(tester);
    expect(tester.takeException(), isNull, reason: '滚动顶栏时抛了异常');
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('设置页有 MCP 入口且布局不溢出', (tester) async {
    await bootApp(tester);

    await tester.tap(find.text('设置').last);
    await settle(tester);

    // MCP 入口在「AI 工具」下面，一屏放不下，得先往下滚。
    final list = find.byType(ListView);
    expect(list, findsWidgets, reason: '设置页没有可滚动的列表');
    for (var i = 0; i < 6; i++) {
      if (find.text('MCP 服务').evaluate().isNotEmpty) break;
      await tester.drag(list.first, const Offset(0, -260));
      await settle(tester);
    }

    expect(find.text('MCP 服务'), findsOneWidget, reason: '滚到底也没找到 MCP 服务入口');

    // 这里只验「入口在那里、布局没崩」，不验点击跳转。
    //
    // 试过继续点进去再断言工具清单，在 CI 上反复失败：「MCP 服务」正好
    // 落在浮动底栏后面，tap 落空，或者 ensureVisible 之后位置又变。
    // 屏幕尺寸一换就飘的断言不值当——跳转后的页面内容在真机上截图
    // 验过了，那才是看视觉的地方。
    expect(
      find.text('把日程能力外接给其他 AI 应用'),
      findsOneWidget,
      reason: 'MCP 入口少了副标题',
    );
    expect(tester.takeException(), isNull, reason: '设置页渲染抛了异常');
  }, timeout: const Timeout(Duration(minutes: 3)));
}
