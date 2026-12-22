import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/agent/campus_agent_actions.dart';
import 'package:gridnova_campus/plugins/app_plugins.dart';
import 'package:gridnova_campus/plugins/modules/swust_legacy/swust_agent_actions.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

void main() {
  late Directory directory;
  late AppState state;
  late CampusAgentActionBridge bridge;

  setUp(() async {
    await appPlugins.detachStore();
    directory = await Directory.systemTemp.createTemp('swust_agent_');
    state = AppState(
      vault: Vault(
        directory: directory,
        keyStore: InMemoryKeyStore(),
        crypto: CryptoService(),
      ),
    );
    await state.init();
    expect(await state.createVault(), isTrue);
    bridge = CampusAgentActionBridge(
      state: state,
      extraExecutors: swustLegacyAgentActionExecutors(state),
    );
  });

  tearDown(() async {
    state.dispose();
    await appPlugins.detachStore();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('临时内置西南科大插件的只读 Agent 动作经启用插件声明并自动撤下', () async {
    final registry = bridge.buildRegistry();
    expect(registry.contains('swust.grade_summary'), isTrue);
    expect(registry.contains('swust.credit_summary'), isTrue);
    expect(registry.contains('swust.exam_schedule'), isTrue);
    expect(registry.contains('swust.campus_services'), isTrue);
    expect(registry.contains('swust.calendar_lookup'), isTrue);
    final summary = await registry['swust.grade_summary']!.call({}) as Map;
    expect(summary['ok'], isTrue);
    expect(summary['recordCount'], 0);
    expect(summary['gpa'], 0.0);
    final credit = await registry['swust.credit_summary']!.call({}) as Map;
    expect(credit['ok'], isTrue);
    expect(credit['requiredTotal'], 0.0);
    final exams = await registry['swust.exam_schedule']!.call({}) as Map;
    expect(exams['ok'], isTrue);
    expect(exams['exams'], isEmpty);
    final services = await registry['swust.campus_services']!.call({}) as Map;
    expect(services['links'] as List, hasLength(4));
    expect(services['contacts'] as List, hasLength(4));
    final holiday =
        await registry['swust.calendar_lookup']!.call({
              'date': '2026-10-01',
              'semesterId': '2026-2027-1',
            })
            as Map;
    expect((holiday['holiday']! as Map)['name'], '国庆节');
    expect((holiday['term']! as Map)['weeks'], 20);
    await appPlugins.setEnabled('swustLegacy', false);
    final after = bridge.buildRegistry();
    expect(after.contains('swust.grade_summary'), isFalse);
    expect(after.contains('swust.credit_summary'), isFalse);
    expect(after.contains('swust.exam_schedule'), isFalse);
    expect(after.contains('swust.campus_services'), isFalse);
    expect(after.contains('swust.calendar_lookup'), isFalse);
  });
}
