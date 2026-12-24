import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/app_plugins.dart';
import 'package:gridnova_campus/plugins/contracts/update_contracts.dart';
import 'package:gridnova_campus/plugins/modules/study_organizer_plugin.dart';
import 'package:gridnova_campus/plugins/plugin_kernel.dart';
import 'package:gridnova_campus/plugins/ui_contracts.dart';
import 'package:gridnova_campus/ui/settings_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:gridnova_campus/ui/widgets/glass.dart';
import 'package:provider/provider.dart';

Widget _host(AppState state) => ChangeNotifierProvider<AppState>.value(
  value: state,
  child: const MaterialApp(home: Scaffold(body: SettingsPage())),
);

void main() {
  setUp(() async {
    await appPlugins.detachStore();
  });

  tearDown(() async {
    await appPlugins.detachStore();
  });

  test('生产树通过槽位暴露外观/更新贡献，调试贡献随默认关闭隐藏', () async {
    final entries = appPlugins.slot<SettingsEntryContribution>(
      Slots.settingsEntry,
    );
    expect(
      entries.where((e) => e.section == 'appearance').map((e) => e.id),
      unorderedEquals([
        'appearance.theme',
        'appearance.motion',
        'appearance.interaction',
      ]),
    );
    expect(entries.where((e) => e.section == 'about').map((e) => e.id), [
      'update.entry',
    ]);
    expect(
      entries.where((e) => e.section == 'assistantTools').map((e) => e.id),
      <String>[],
    );
    expect(
      entries.where((e) => e.section == 'studyOrganizer').map((e) => e.id),
      [studyReminderPluginId],
    );
    expect(
      appPlugins
          .slot<SettingsSectionContribution>(Slots.settingsSection)
          .whereType<SettingsSectionContribution>()
          .map((e) => e.id),
      ['browser.settings.section'],
    );

    await appPlugins.setEnabled('appearance.glass', false);
    expect(appPlugins.isEnabled('appearance.glass'), isFalse);
    expect(
      appPlugins
          .slot<SettingsEntryContribution>(Slots.settingsEntry)
          .map((e) => e.id),
      isNot(contains('appearance.glass')),
      reason: '玻璃设置已迁入主题页，不再占用设置首页槽位',
    );
    expect(
      appPlugins
          .slot<SettingsEntryContribution>(Slots.settingsEntry)
          .map((e) => e.id),
      containsAll(['appearance.theme', 'appearance.motion', 'update.entry']),
    );

    await appPlugins.setEnabled('appearance', false);
    final afterRootOff = appPlugins
        .slot<SettingsEntryContribution>(Slots.settingsEntry)
        .map((e) => e.id);
    expect(afterRootOff.any((id) => id.startsWith('appearance.')), isFalse);
    expect(afterRootOff, contains('update.entry'));

    await appPlugins.setEnabled(fetchCapturePluginId, true);
    expect(
      appPlugins
          .slot<SettingsSectionContribution>(Slots.settingsSection)
          .whereType<SettingsSectionContribution>()
          .map((e) => e.id),
      unorderedEquals([
        'debug.fetchCapture.section',
        'browser.settings.section',
      ]),
    );
    await appPlugins.setEnabled(fetchCapturePluginId, false);
    await appPlugins.setEnabled('update', false);
    expect(
      appPlugins
          .slot<SettingsEntryContribution>(Slots.settingsEntry)
          .map((e) => e.id),
      isNot(contains('update.entry')),
    );
  });

  testWidgets('设置页实际渲染三类插件入口，关闭插件后对应 UI 即时消失并保持分组', (tester) async {
    tester.view.physicalSize = const Size(1080, 9600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(_host(state));
    await tester.pump();

    expect(find.text('主题'), findsOneWidget);
    expect(find.text('玻璃质感'), findsNothing, reason: '玻璃控制已迁入主题页');
    expect(find.text('动效'), findsOneWidget);
    expect(find.text('全局字号'), findsNothing, reason: '字号控制已迁入主题页');
    expect(find.text('数据与备份'), findsOneWidget);
    expect(find.text('导出备份'), findsNothing, reason: '数据管理长列表已收拢到二级页');
    expect(find.text('检查更新'), findsNothing, reason: '更新入口已折叠进关于二级页');
    expect(find.text('格新校园'), findsOneWidget);
    expect(find.text('AI 助手（实验）'), findsOneWidget);
    expect(find.textContaining(RegExp(r'校本工具$')), findsNothing);
    expect(find.text('调试面板'), findsNothing);
    expect(find.text('调试目录'), findsNothing);

    Finder card(String label) =>
        find.ancestor(of: find.text(label), matching: find.byType(GlassCard));
    expect(card('主题').evaluate().single, same(card('动效').evaluate().single));
    expect(card('手势与触感').evaluate().single, same(card('主题').evaluate().single));
    expect(card('数据与备份'), findsOneWidget);
    expect(card('格新校园'), findsOneWidget);

    await tester.runAsync(
      () => appPlugins.setEnabled('appearance.glass', false),
    );
    await tester.pump();
    expect(find.text('玻璃质感'), findsNothing);
    expect(find.text('主题'), findsOneWidget);
    expect(find.text('动效'), findsOneWidget);
    expect(find.text('检查更新'), findsNothing);
    expect(find.text('格新校园'), findsOneWidget);

    await tester.runAsync(
      () => appPlugins.setEnabled('appearance.interaction', false),
    );
    await tester.pump();
    expect(find.text('手势与触感'), findsNothing);
    expect(find.text('全局字号'), findsNothing);
    expect(find.text('主题'), findsOneWidget);

    await tester.runAsync(() => appPlugins.setEnabled('update', false));
    await tester.pump();
    expect(find.text('检查更新'), findsNothing);
    expect(find.text('格新校园'), findsOneWidget);
    expect(find.text('主题'), findsOneWidget);

    await tester.runAsync(
      () => appPlugins.setEnabled(fetchCapturePluginId, true),
    );
    await tester.pump();
    expect(find.text('调试工具'), findsOneWidget);
    expect(find.text('调试面板'), findsOneWidget);
    expect(find.text('调试目录'), findsOneWidget);
    expect(
      card('调试面板').evaluate().single,
      same(card('调试目录').evaluate().single),
    );

    await tester.runAsync(
      () => appPlugins.setEnabled(fetchCapturePluginId, false),
    );
    await tester.pump();
    expect(find.text('调试面板'), findsNothing);
    expect(find.text('调试工具'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('插件设置贡献在紧凑与三折叠展开大屏宽度均无溢出且更新入口可滚动达', (tester) async {
    addTearDown(tester.view.reset);
    for (final size in const [
      Size(360, 800),
      Size(744, 1061),
      Size(1062, 677),
    ]) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      final state = AppState();
      addTearDown(state.dispose);
      await tester.pumpWidget(_host(state));
      await tester.pump();
      expect(find.text('主题'), findsOneWidget, reason: '$size 主题入口');
      expect(find.text('玻璃质感'), findsNothing, reason: '$size 玻璃在主题页内');
      expect(find.text('动效'), findsOneWidget, reason: '$size 动效入口');
      await tester.dragUntilVisible(
        find.text('格新校园'),
        find.byType(ListView),
        const Offset(0, -260),
      );
      await tester.pump();
      expect(find.text('格新校园'), findsOneWidget, reason: '$size 关于入口');
      await tester.tap(find.text('格新校园'));
      await tester.pumpAndSettle();
      expect(find.text('关于格新校园'), findsOneWidget);
      expect(find.text('检查更新'), findsOneWidget, reason: '$size 关于页更新入口');
      expect(find.text('自动检查更新'), findsOneWidget);
      expect(find.text('开源许可'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '$size 不应溢出或抛异常');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  test('更新插件通过命令决定自动检查，停用或关闭选项时宿主得到明确策略', () async {
    expect(
      await appPlugins.invokeCommand<bool>(
        UpdatePluginContract.autoCheckAllowed,
      ),
      isTrue,
    );
    await appPlugins.setOption('update', 'autoCheck', false);
    expect(
      await appPlugins.invokeCommand<bool>(
        UpdatePluginContract.autoCheckAllowed,
      ),
      isFalse,
    );
    await appPlugins.setEnabled('update', false);
    await expectLater(
      appPlugins.invokeCommand<bool>(UpdatePluginContract.autoCheckAllowed),
      throwsStateError,
    );
    await appPlugins.setEnabled('update', true);
    expect(
      await appPlugins.invokeCommand<bool>(
        UpdatePluginContract.autoCheckAllowed,
      ),
      isFalse,
      reason: '选项覆盖已保留',
    );
    final stateSource = File('lib/ui/state/app_state.dart').readAsStringSync();
    expect(stateSource.contains("isEnabled('update')"), isFalse);
    expect(stateSource.contains("option('update', 'autoCheck')"), isFalse);
    expect(stateSource, contains('UpdatePluginContract.autoCheckAllowed'));
  });

  testWidgets('培育方案已外置，仅通用提醒由学习组织贡献，停用子项或根只撤提醒', (tester) async {
    tester.view.physicalSize = const Size(1080, 9600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(_host(state));
    await tester.pump();
    expect(find.text('培养方案'), findsNothing);
    expect(find.text('提醒'), findsOneWidget);

    await tester.runAsync(
      () => appPlugins.setEnabled(studyReminderPluginId, false),
    );
    await tester.pump();
    expect(find.text('提醒'), findsNothing);

    await tester.runAsync(() => appPlugins.setEnabled('studyOrganizer', false));
    await tester.pump();
    expect(find.text('提醒'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('设置页只消费槽位，不直接引用已迁出的外观、更新、调试页面', () {
    final source = File('lib/ui/settings_page.dart').readAsStringSync();
    for (final legacy in [
      'appearance.theme',
      'appearance.glass',
      'appearance.motion',
      'appearance.fontScale',
      'showInteractionPage',
      'interaction_page.dart',
      'showThemePage',
      'showGlassPage',
      'showMotionPage',
      'showUpdatePage',
      'UpdateSettingsTile',
      'DebugPage',
      'DebugRecorder',
      'fetchCaptureEnabled',
      'AiSettingsPage',
      'ai_settings_page.dart',
      'showMcpPage',
      'McpHost',
      'mcp_page.dart',
      'PlanPage',
      'plan_page.dart',
      'showNotificationPage',
      'notification_page.dart',
      '_planSubtitle',
    ]) {
      expect(
        source.contains(legacy),
        isFalse,
        reason: 'settings_page 仍直接引用 $legacy',
      );
    }
    expect(source, contains('PluginSettingsEntries'));
    expect(source, contains('PluginSettingsSections'));
    expect(source, isNot(contains('assistantTools')));
    expect(source, contains('studyOrganizer'));
  });
}
