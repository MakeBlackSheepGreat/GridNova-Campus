import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('gridnova_destroy_test_');
  });

  tearDown(() async {
    if (await root.exists()) {
      try {
        await root.delete(recursive: true);
      } on FileSystemException {
        // 测试目录清理失败不影响断言结果。
      }
    }
  });

  test('销毁本地数据同时清除插件状态、商店、会话、后台任务与 Agent 数据', () async {
    final vault = Vault(directory: root, keyStore: InMemoryKeyStore());
    final state = AppState(vault: vault);
    addTearDown(state.dispose);

    expect(await state.createVault(), isTrue);

    Future<void> seed(String relative, String content) async {
      final file = File('${root.path}${Platform.pathSeparator}$relative');
      await file.parent.create(recursive: true);
      await file.writeAsString(content);
    }

    await seed(
      'plugin_state${Platform.pathSeparator}cn.swust.campus'
          '${Platform.pathSeparator}state.json',
      '{"format":"gridnova.plugin-state","formatVersion":1,"values":{}}',
    );
    await seed(
      'plugin_store${Platform.pathSeparator}marketplace'
          '${Platform.pathSeparator}registry.json',
      '{}',
    );
    await seed('plugin_sessions.sbk', 'sessions');
    await seed(
      'plugin_tasks${Platform.pathSeparator}tasks.json',
      '{"tasks":[]}',
    );
    await seed('agent_chats${Platform.pathSeparator}chats.json', '[]');
    await seed('agent_api_key.deepseek.txt', 'secret');
    await seed('open_count', '7');
    final unrelated = File(
      '${root.path}${Platform.pathSeparator}user_notes.txt',
    );
    await unrelated.writeAsString('keep');

    final result = await state.destroyVault();

    expect(result.complete, isTrue, reason: result.failureSummary);
    expect(state.vaultState, VaultState.empty);
    expect(state.repository, isNull);
    expect(state.statusMessage, isNull);
    for (final name in [
      'vault.sbk',
      'plugin_state',
      'plugin_store',
      'plugin_sessions.sbk',
      'plugin_tasks',
      'agent_chats',
      'agent_api_key.deepseek.txt',
      'open_count',
    ]) {
      expect(
        FileSystemEntity.typeSync(
          '${root.path}${Platform.pathSeparator}$name',
          followLinks: false,
        ),
        FileSystemEntityType.notFound,
        reason: '$name 应被清除',
      );
    }
    expect(await unrelated.exists(), isTrue);
    expect(await vault.keyStore.exists(), isFalse);
  });
}
