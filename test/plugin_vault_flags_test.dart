import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/app_plugins.dart';
import 'package:gridnova_campus/plugins/plugin_kernel.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

class _ToggleSaveVault extends Vault {
  _ToggleSaveVault({
    required super.directory,
    required super.keyStore,
    required super.crypto,
  });

  bool failNext = false;

  @override
  Future<void> save() async {
    if (failNext) {
      failNext = false;
      throw const FileSystemException('synthetic vault save failure');
    }
    await super.save();
  }
}

void main() {
  setUp(() async {
    await appPlugins.detachStore();
  });

  tearDown(() async {
    await appPlugins.detachStore();
  });

  test('插件开关覆盖写入保险库，重新打开后恢复且默认调试开关保持关闭', () async {
    final directory = await Directory.systemTemp.createTemp('plugin_flags_');
    final keyStore = InMemoryKeyStore();
    addTearDown(() async {
      if (await directory.exists()) await directory.delete(recursive: true);
    });

    final first = AppState(
      vault: Vault(
        directory: directory,
        keyStore: keyStore,
        crypto: CryptoService(),
      ),
    );
    await first.init();
    expect(await first.createVault(), isTrue);
    expect(appPlugins.isEnabled(fetchCapturePluginId), isFalse);
    expect(appPlugins.isEnabled('appearance.glass'), isTrue);
    expect(first.repository!.document.settings.pluginFlags, isEmpty);

    await appPlugins.setEnabled(fetchCapturePluginId, true);
    await appPlugins.setEnabled('appearance.glass', false);
    final saved = first.repository!.document.settings.pluginFlags;
    expect(saved[FlagKeys.enabled(fetchCapturePluginId)], isTrue);
    expect(saved[FlagKeys.enabled('appearance.glass')], isFalse);
    expect(appPlugins.flagOverrides, saved);
    first.dispose();

    final reopened = AppState(
      vault: Vault(
        directory: directory,
        keyStore: keyStore,
        crypto: CryptoService(),
      ),
    );
    await reopened.init();
    expect(reopened.repository!.document.settings.pluginFlags, saved);
    expect(appPlugins.isEnabled(fetchCapturePluginId), isTrue);
    expect(appPlugins.isEnabled('appearance.glass'), isFalse);
    expect(appPlugins.isEnabled('appearance.theme'), isTrue);
    expect(appPlugins.isEnabled('update'), isTrue);
    expect(appPlugins.option('update', 'autoCheck'), isTrue);
    reopened.dispose();
  });

  test('保险库保存失败时插件开关保留内存与旧文档，恢复后持久化', () async {
    final directory = await Directory.systemTemp.createTemp(
      'plugin_flags_fail_',
    );
    final keyStore = InMemoryKeyStore();
    addTearDown(() async {
      if (await directory.exists()) await directory.delete(recursive: true);
    });
    final vault = _ToggleSaveVault(
      directory: directory,
      keyStore: keyStore,
      crypto: CryptoService(),
    );
    final state = AppState(vault: vault);
    await state.init();
    expect(await state.createVault(), isTrue);
    expect(appPlugins.isEnabled(fetchCapturePluginId), isFalse);

    vault.failNext = true;
    await expectLater(
      appPlugins.setEnabled(fetchCapturePluginId, true),
      throwsA(isA<StateError>()),
    );
    expect(appPlugins.isEnabled(fetchCapturePluginId), isFalse);
    expect(appPlugins.flagOverrides, isEmpty);
    expect(state.repository!.document.settings.pluginFlags, isEmpty);
    expect(vault.document?.settings.pluginFlags, isEmpty);

    await appPlugins.setEnabled(fetchCapturePluginId, true);
    expect(appPlugins.isEnabled(fetchCapturePluginId), isTrue);
    expect(
      state.repository!.document.settings.pluginFlags[FlagKeys.enabled(
        fetchCapturePluginId,
      )],
      isTrue,
    );
    state.dispose();
  });
}
