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

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/vault.dart';

class _DelayedCrypto extends CryptoService {
  final release = Completer<void>();
  int _count = 0;

  @override
  Future<SealedPayload> seal(Uint8List plainText, MasterKey key) async {
    final sequence = ++_count;
    // 第一次创建成功，第二次暂停，第三次先于第二次失败。
    if (sequence == 2) await release.future;
    if (sequence == 3) throw StateError('模拟保存失败');
    return super.seal(plainText, key);
  }
}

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

  Vault make() =>
      Vault(directory: dir, keyStore: keyStore, crypto: CryptoService());

  File master() => File('${dir.path}${Platform.pathSeparator}vault.sbk');
  File backup() =>
      File('${dir.path}${Platform.pathSeparator}${Vault.backupName}');

  test('写完一次之后主文件和备份都在', () async {
    final v = make();
    await v.create();
    v.document!.courses.add(Course(id: 'c1', semesterId: 's1', name: '高等数学'));
    await v.save();

    expect(await master().exists(), isTrue, reason: '主文件必须存在');
    // 第一次保存时旧文件还不存在，备份要第二次才产生。
    await v.save();
    expect(await backup().exists(), isTrue, reason: '第二次保存后有备份');
  });

  test('主文件被删、只剩备份，init 要能从备份恢复', () async {
    final v = make();
    await v.create();
    v.document!.courses.add(Course(id: 'c1', semesterId: 's1', name: '高等数学'));
    await v.save();
    await v.save();
    expect(await master().exists(), isTrue);
    expect(await backup().exists(), isTrue);

    // 模拟 _persist 窗口期被杀：主文件消失。
    await master().delete();

    // 换一个实例，模拟重新启动。
    final fresh = make();
    final st = await fresh.init();

    expect(st, VaultState.unlocked, reason: '备份在就不能判成「没有数据」');
    expect(fresh.document, isNotNull);
    expect(await master().exists(), isTrue, reason: '主文件应被恢复');
  });

  test('主文件和备份都没了才算真的没有', () async {
    final v = make();
    final st = await v.init();
    expect(st, VaultState.empty);
  });

  test('连续触发多次保存后可重新读取最后一次提交的数据', () async {
    final vault = make();
    final doc = await vault.create();
    final pending = <Future<void>>[];
    for (var i = 0; i < 8; i++) {
      doc.courses.add(Course(id: '$i', semesterId: 's', name: '课程 $i'));
      pending.add(vault.save());
    }
    await Future.wait(pending);
    final fresh = make();
    expect(await fresh.init(), VaultState.unlocked);
    expect(fresh.document!.courses, hasLength(8));
    expect(fresh.document!.courses.last.id, '7');
  });

  test('导入写盘失败后继续使用原文档', () async {
    final vault = make();
    final original = await vault.create();
    final obstacle = Directory('${dir.path}/${Vault.tmpName}');
    await obstacle.create();
    expect(
      await vault.importPlaintextText(jsonEncode(VaultDocument().toJson())),
      isFalse,
    );
    expect(vault.document, same(original));
    await obstacle.delete();
    await vault.save();
  });

  test('中途一次失败不会让较慢的旧写入覆盖最后一次保存', () async {
    final crypto = _DelayedCrypto();
    final vault = Vault(directory: dir, keyStore: keyStore, crypto: crypto);
    final doc = await vault.create();
    final first = vault.save();
    await expectLater(vault.save(), throwsStateError);
    doc.courses.add(Course(id: 'new', semesterId: 's', name: '数学'));
    final last = vault.save();
    crypto.release.complete();
    await Future.wait([first, last]);
    final fresh = make();
    expect(await fresh.init(), VaultState.unlocked);
    expect(fresh.document!.courses.single.id, 'new');
  });

  test('普通 JSON、损坏列表和不支持的版本不会覆盖本地数据', () async {
    final vault = make();
    final original = await vault.create();
    original.courses.add(Course(id: 'a', semesterId: 's', name: '数学'));
    await vault.save();
    final bytes = await master().readAsBytes();
    for (final data in [
      {},
      {'courses': []},
      {...original.toJson(), 'grades': 'invalid'},
      {...original.toJson(), 'schemaVersion': 999},
    ]) {
      expect(await vault.importPlaintextText(jsonEncode(data)), isFalse);
      expect(vault.document, same(original));
      expect(await master().readAsBytes(), bytes);
    }
  });

  test('残缺主文件不能触发首次创建流程', () async {
    await master().writeAsBytes([1, 2, 3]);
    final vault = make();
    expect(await vault.init(), VaultState.locked);
    expect((await vault.open()).failure, OpenFailure.corrupted);
    expect(await master().readAsBytes(), [1, 2, 3]);
  });

  test('保存过程中导出加密副本会等待最后一次写入', () async {
    final vault = make();
    final doc = await vault.create();
    doc.courses.add(Course(id: 'a', semesterId: 's', name: '数学'));
    final save = vault.save();
    final target = File('${dir.path}/export.sbk');
    expect(await vault.exportSealed(target.path), isTrue);
    await save;
    expect(await target.readAsBytes(), await master().readAsBytes());
  });
}
