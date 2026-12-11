/// 保险库的容错：主文件丢了要能从备份恢复。
///
/// 2026-12-12 真机上真的丢过一次数据：`vault.sbk` 不见了，只剩
/// `vault.sbk.bak`，启动直接显示「创建本地数据」。
///
/// 两个原因：
///
/// 1. `_persist()` 用 rename 把主文件搬成备份，再 rename tmp 成主文件。
///    这个两段式操作整体不原子——第二步完成前主文件是不存在的。
/// 2. `init()` 只检查主文件，不存在就判 empty 去显示引导页，而备份
///    恢复写在 `open()` 里，那条路径根本走不到。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/vault.dart';

void main() {
  late Directory dir;
  late InMemoryKeyStore keyStore;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('gridnova_vault_');
    // 必须共用同一个 keyStore：它代表本机系统密钥库。
    // 每次新建等于换了台设备，备份恢复出来也解不开。
    keyStore = InMemoryKeyStore();
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Vault make() => Vault(
    directory: dir,
    keyStore: keyStore,
    crypto: CryptoService(),
  );

  File master() => File('${dir.path}${Platform.pathSeparator}vault.sbk');
  File backup() => File(
    '${dir.path}${Platform.pathSeparator}${Vault.backupName}',
  );

  test('写完一次之后主文件和备份都在', () async {
    final v = make();
    await v.create();
    v.document!.courses.add(
      Course(id: 'c1', semesterId: 's1', name: '高等数学'),
    );
    await v.save();

    expect(await master().exists(), isTrue, reason: '主文件必须存在');
    // 第一次保存时旧文件还不存在，备份要第二次才产生。
    await v.save();
    expect(await backup().exists(), isTrue, reason: '第二次保存后有备份');
  });

  test('主文件被删、只剩备份，init 要能从备份恢复', () async {
    final v = make();
    await v.create();
    v.document!.courses.add(
      Course(id: 'c1', semesterId: 's1', name: '高等数学'),
    );
    await v.save();
    await v.save();
    expect(await master().exists(), isTrue);
    expect(await backup().exists(), isTrue);

    // 模拟 _persist 窗口期被杀：主文件消失。
    await master().delete();

    // 换一个实例，模拟重新启动。
    final fresh = make();
    final st = await fresh.init();

    expect(
      st,
      VaultState.unlocked,
      reason: '备份在就不能判成「没有数据」',
    );
    expect(fresh.document, isNotNull);
    expect(await master().exists(), isTrue, reason: '主文件应被恢复');
  });

  test('主文件和备份都没了才算真的没有', () async {
    final v = make();
    final st = await v.init();
    expect(st, VaultState.empty);
  });
}
