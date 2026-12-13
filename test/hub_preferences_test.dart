import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

void main() {
  test('综合页固定、排序和隐藏偏好在重新打开保险库后保留', () async {
    final directory = await Directory.systemTemp.createTemp('hub_prefs_');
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
    await first.createVault();
    final settings = first.repository!.document.settings.copyWith(
      hubItemOrder: const [
        'contacts',
        'calendar',
        'innovation',
        'shuttle',
        'facilities',
      ],
      hubHiddenItems: const ['shuttle'],
      hubPinnedItems: const ['contacts'],
    );
    expect(await first.updateSettings(settings), isTrue);
    first.dispose();

    final reopened = AppState(
      vault: Vault(
        directory: directory,
        keyStore: keyStore,
        crypto: CryptoService(),
      ),
    );
    await reopened.init();
    final restored = reopened.repository!.document.settings;
    expect(restored.hubItemOrder.first, 'contacts');
    expect(restored.hubHiddenItems, contains('shuttle'));
    expect(restored.hubPinnedItems, contains('contacts'));
    reopened.dispose();
  });
}
