import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/vault.dart';

void main() {
  test('旧版 v1 加密保险库由新版本读取、保存并重新打开，课程/设置保留且缺失的新增字段取安全默认值', () async {
    final directory = await Directory.systemTemp.createTemp(
      'gridnova_upgrade_v1_',
    );
    addTearDown(() async {
      if (await directory.exists()) await directory.delete(recursive: true);
    });
    final keyStore = InMemoryKeyStore();
    final crypto = CryptoService();
    final raw = await keyStore.ensure();
    final master = crypto.keyFromRaw(raw);

    // 模拟旧版写出的 v1 明文：没有 pluginFlags / independentReminders / updateSource / autoCheckUpdates 等新字段。
    final legacy = VaultDocument().toJson();
    legacy['schemaVersion'] = 1;
    legacy.remove('lastSuccessfulSyncAt');
    legacy['courses'] = [
      Course(
        id: 'legacy-course',
        semesterId: 'legacy-term',
        name: '高等数学',
      ).toJson(),
    ];
    final legacySettings = Map<String, dynamic>.from(legacy['settings'] as Map);
    legacySettings['manualWeek'] = 3;
    legacySettings['showWeekend'] = false;
    for (final addedLater in [
      'pluginFlags',
      'independentReminders',
      'autoCheckUpdates',
      'updateSource',
    ]) {
      legacySettings.remove(addedLater);
    }
    legacy['settings'] = legacySettings;

    final sealed = await crypto.seal(utf8.encode(jsonEncode(legacy)), master);
    final vaultFile = File('${directory.path}/${Vault.fileName}');
    await vaultFile.writeAsBytes(VaultFormat.encode(sealed), flush: true);
    final originalBytes = await vaultFile.readAsBytes();

    final vault = Vault(
      directory: directory,
      keyStore: keyStore,
      crypto: crypto,
    );
    final opened = await vault.open();
    expect(opened.ok, isTrue, reason: opened.failure?.name);
    expect(opened.document!.schemaVersion, 1);
    expect(opened.document!.courses.single.name, '高等数学');
    expect(opened.document!.settings.manualWeek, 3);
    expect(opened.document!.settings.showWeekend, isFalse);
    expect(opened.document!.settings.pluginFlags, isEmpty);
    expect(opened.document!.settings.toJson()['independentReminders'], isTrue);
    expect(opened.document!.settings.autoCheckUpdates, isTrue);
    expect(opened.document!.settings.updateSource, 'auto');

    // 新版本在旧文档上保存新增的插件开关；不得改变密钥、课程或已有设置。
    final upgraded = vault.document!.settings.copyWith(
      pluginFlags: {'plugin.appearance.glass.enabled': false},
    );
    vault.document!.settings = upgraded;
    await vault.save();
    expect(await vaultFile.readAsBytes(), isNot(originalBytes));

    final reopened = Vault(
      directory: directory,
      keyStore: keyStore,
      crypto: crypto,
    );
    final again = await reopened.open();
    expect(again.ok, isTrue, reason: again.failure?.name);
    expect(again.document!.courses.single.id, 'legacy-course');
    expect(again.document!.courses.single.name, '高等数学');
    expect(again.document!.settings.manualWeek, 3);
    expect(again.document!.settings.showWeekend, isFalse);
    expect(again.document!.settings.pluginFlags, {
      'plugin.appearance.glass.enabled': false,
    });
    expect(again.document!.settings.toJson()['independentReminders'], isTrue);
    final plain = reopened.exportPlaintextText();
    expect(plain, isNotEmpty);
    final parsed = VaultDocument.parseBackup(plain!);
    expect(parsed.courses.single.id, 'legacy-course');
    expect(parsed.settings.manualWeek, 3);
    expect(parsed.settings.pluginFlags, {
      'plugin.appearance.glass.enabled': false,
    });
  });
}
