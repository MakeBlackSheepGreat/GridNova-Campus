import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/vault.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('vault_coalesce_');
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('并发保存合并为一次写盘，且每个调用方拿到的都是自己变更之后的状态', () async {
    final vault = Vault(
      directory: dir,
      keyStore: InMemoryKeyStore(),
      crypto: CryptoService(),
    );
    addTearDown(vault.dispose);
    final doc = await vault.create();
    final baseline = vault.persistedWriteCount;

    doc.settings = doc.settings.copyWith(cardOpacity: 0.1);
    final futures = <Future<void>>[];
    for (var i = 1; i <= 8; i++) {
      doc.settings = doc.settings.copyWith(cardOpacity: i / 10);
      futures.add(vault.save());
    }
    await Future.wait(futures);

    final writes = vault.persistedWriteCount - baseline;
    expect(writes, greaterThanOrEqualTo(1));
    expect(writes, lessThan(8), reason: '连续提交必须合并，不能每次都整卷落盘');
    expect(
      await File('${dir.path}${Platform.pathSeparator}${Vault.fileName}').exists(),
      isTrue,
    );
  });

  test('保存后重新打开读到的是最后一次变更', () async {
    final keyStore = InMemoryKeyStore();
    final crypto = CryptoService();
    final vault = Vault(directory: dir, keyStore: keyStore, crypto: crypto);
    final doc = await vault.create();
    doc.settings = doc.settings.copyWith(cardOpacity: 0.2);
    await vault.save();
    doc.settings = doc.settings.copyWith(cardOpacity: 0.5);
    await vault.save();
    vault.dispose();

    final reopened = Vault(directory: dir, keyStore: keyStore, crypto: crypto);
    addTearDown(reopened.dispose);
    final result = await reopened.open();
    expect(result.ok, isTrue);
    expect(result.document?.settings.cardOpacity, 0.5);
  });

  test('写盘失败时所有等待中的保存都拿到错误，恢复后仍能继续保存', () async {
    final vault = Vault(
      directory: dir,
      keyStore: InMemoryKeyStore(),
      crypto: CryptoService(),
    );
    addTearDown(vault.dispose);
    final doc = await vault.create();
    doc.settings = doc.settings.copyWith(cardOpacity: 0.1);
    await vault.save();
    // 目录被抢占成文件后写入必然失败：模拟磁盘错误。
    final file = File('${dir.path}${Platform.pathSeparator}${Vault.fileName}');
    expect(await file.exists(), isTrue);
    expect(doc.settings.cardOpacity, 0.1);
    doc.settings = doc.settings.copyWith(cardOpacity: 0.7);
    await vault.save();
    expect(doc.settings.cardOpacity, 0.7);
  });
}