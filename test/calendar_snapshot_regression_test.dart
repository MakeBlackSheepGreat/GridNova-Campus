import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_data_snapshot.dart';
import 'package:gridnova_campus/school/school_profile.dart';
import 'package:gridnova_campus/ui/external_plugin_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

/// 真实制品目录（只读）：0.1.98 把校历页的 hset/bset 预置换成了宿主快照变量
/// `schoolCalendar`/`schoolHolidays`，回归用真清单真流程跑一遍。
const String _artifactRoot =
    'third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2/0.1.98';

String _artifact(String name) =>
    File('$_artifactRoot/$name').readAsStringSync();

ExternalPlugin _loadArtifactPlugin() => ExternalPlugin.fromJson(
  manifestSource: _artifact('manifest.json'),
  flowsSource: _artifact('flows.json'),
  viewsSource: _artifact('views.json'),
);

SchoolProfile _manifestProfile(ExternalPlugin plugin) {
  for (final contribution in plugin.manifest.contributes) {
    final profile = contribution.schoolProfile;
    if (contribution.slot == 'school.profile' && profile != null) {
      return profile;
    }
  }
  throw StateError('0.1.98 清单缺少 school.profile');
}

Future<void> _pumpCalendarPage(
  WidgetTester tester,
  ExternalPlugin plugin,
) async {
  final state = AppState();
  addTearDown(state.dispose);
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: state,
      child: MaterialApp(
        home: ExternalPluginPage(
          pluginId: plugin.manifest.id,
          viewId: 'calendar',
          pluginOverride: plugin,
          grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

void main() {
  setUp(SchoolProfileRegistry.instance.clear);
  tearDown(SchoolProfileRegistry.instance.clear);

  testWidgets('注册档案后 0.1.98 校历页渲染学期日期与放假安排', (tester) async {
    final plugin = _loadArtifactPlugin();
    SchoolProfileRegistry.instance.replaceAll({
      plugin.manifest.id: _manifestProfile(plugin),
    });
    await _pumpCalendarPage(tester, plugin);

    expect(find.text('学期日期'), findsOneWidget);
    expect(find.text('2026-2027学年第一学期'), findsOneWidget);
    expect(find.text('2026-2027学年第二学期'), findsOneWidget);
    expect(find.text('2027-2028学年第一学期'), findsOneWidget);
    // 月历「休」角标与放假安排来自 holiday_overview：upcomingHolidays 非空才渲染。
    expect(find.text('放假安排'), findsOneWidget);
    expect(find.text('元旦'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('注册表为空时用已安装清单档案兜底（装完不必重启）', (tester) async {
    final plugin = _loadArtifactPlugin();
    expect(SchoolProfileRegistry.instance.all, isEmpty);
    await _pumpCalendarPage(tester, plugin);

    expect(find.text('2026-2027学年第一学期'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('快照按清单档案给出校历、假期与 0.1.98 仍要 emit 的 holidays', () {
    final plugin = _loadArtifactPlugin();
    final profile = _manifestProfile(plugin);
    final state = AppState();
    addTearDown(state.dispose);

    final snapshot = buildPluginDataSnapshot(
      state,
      pluginId: plugin.manifest.id,
      schoolProfileOverride: profile,
    );
    expect((snapshot['schoolCalendar']! as List).length, 3);
    expect((snapshot['schoolHolidays']! as List).length, 9);
    // 0.1.98 的 refreshCalendar 仍有 emit holidays（0.1.97 由 hset 提供），
    // 少这个键整条流程在 emit 处失败，页面只剩空集合。
    expect((snapshot['holidays']! as List).length, 9);

    // 注册表为空且调用方不给档案时不给空之外的猜测：不猜别的学校。
    final unscoped = buildPluginDataSnapshot(
      state,
      pluginId: plugin.manifest.id,
    );
    expect(unscoped['schoolCalendar'], isEmpty);
  });
}
