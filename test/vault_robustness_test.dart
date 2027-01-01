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


class _ControlledSealCrypto extends CryptoService {
  final Set<int> pauseAt = {};
  final Set<int> failAt = {};
  final release = Completer<void>();
  int _count = 0;

  @override
  Future<SealedPayload> seal(Uint8List plainText, MasterKey key) async {
    final sequence = ++_count;
    if (pauseAt.contains(sequence)) await release.future;
    if (failAt.contains(sequence)) throw StateError('模拟保存失败');
    return super.seal(plainText, key);
  }
}

class _PausedUnsealCrypto extends CryptoService {
  final entered = Completer<void>();
  final release = Completer<void>();
  bool _paused = false;

  @override
  Future<Uint8List> unseal(SealedPayload payload, MasterKey key) async {
    if (!_paused) {
      _paused = true;
      entered.complete();
      await release.future;
    }
    return super.unseal(payload, key);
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

  test('加密迁移剔除凭据，错误口令不改数据，成功恢复保留目标设备账号', () async {
    const password = 'secure-migration-passphrase';
    final source = make();
    await source.create();
    source.document!
      ..campus = const CampusAccount(
        phone: '13800000000',
        cookies: [
          {'name': 'session', 'value': 'secret-token'},
        ],
      )
      ..semesters.add(
        Semester(
          id: 'term',
          name: 'Test term',
          startDate: DateTime(2026, 9, 7),
        ),
      )
      ..courses.add(Course(id: 'course', semesterId: 'term', name: 'Math'))
      ..settings = const AppSettings(
        calendarExportEnabled: true,
        calendarId: 'device-calendar',
      );

    final bytes = await source.exportMigrationBytes(password);
    expect(bytes, isNotNull);
    final beforeWrongPassword = VaultDocument.fromJson(
      source.document!.toJson(),
    );
    final targetDir = await Directory.systemTemp.createTemp(
      'gridnova_migration_target_',
    );
    addTearDown(() async {
      if (await targetDir.exists()) await targetDir.delete(recursive: true);
    });
    final target = Vault(
      directory: targetDir,
      keyStore: InMemoryKeyStore(),
      crypto: CryptoService(),
    );
    await target.create();
    target.document!.campus = const CampusAccount(
      phone: '13911112222',
      cookies: [
        {'name': 'target', 'value': 'keep-me'},
      ],
    );
    final targetDocument = target.document!;
    final targetFile = File(
      '${targetDir.path}${Platform.pathSeparator}vault.sbk',
    );
    final originalVaultBytes = await targetFile.readAsBytes();

    final tampered = Uint8List.fromList(bytes!);
    tampered[tampered.length - 1] ^= 0xff;
    expect(await target.previewMigrationBytes(tampered, password), isNull);
    final payload = VaultFormat.decode(bytes);
    final excessiveKdf = VaultFormat.encode(
      SealedPayload(
        cipherText: payload.cipherText,
        nonce: payload.nonce,
        mac: payload.mac,
        salt: payload.salt,
        params: payload.params.copyWith(iterations: 1000001),
      ),
    );
    expect(await target.previewMigrationBytes(excessiveKdf, password), isNull);
    expect(
      await target.previewMigrationBytes(
        Uint8List.fromList([1, 2, 3]),
        password,
      ),
      isNull,
    );
    expect(target.document, same(targetDocument));
    expect(await targetFile.readAsBytes(), originalVaultBytes);

    expect(
      await target.importMigrationBytes(bytes, 'incorrect-password'),
      isFalse,
    );
    expect(target.document!.campus.phone, '13911112222');
    expect(target.document!.courses, isEmpty);
    expect(source.document!.campus.phone, beforeWrongPassword.campus.phone);

    final blockedWrite = Directory('${targetDir.path}/${Vault.tmpName}');
    await blockedWrite.create();
    expect(await target.importMigrationBytes(bytes, password), isFalse);
    expect(target.document, same(targetDocument));
    expect(await targetFile.readAsBytes(), originalVaultBytes);
    await blockedWrite.delete();

    final preview = await target.previewMigrationBytes(bytes, password);
    expect(preview, isNotNull);
    expect(preview!.campus.phone, isEmpty);
    expect(preview.campus.cookies, isEmpty);
    expect(preview.courses.single.name, 'Math');
    expect(await target.importMigrationBytes(bytes, password), isTrue);
    expect(target.document!.campus.phone, '13911112222');
    expect(target.document!.campus.cookies.single['value'], 'keep-me');
    expect(target.document!.courses.single.name, 'Math');
    expect(target.document!.settings.calendarExportEnabled, isFalse);
    expect(target.document!.settings.calendarId, isNull);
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

  test('写入进行中的并发保存合并到同一轮，落盘的是最新文档', () async {
    final crypto = _ControlledSealCrypto();
    final vault = Vault(directory: dir, keyStore: keyStore, crypto: crypto);
    final doc = await vault.create();
    crypto.pauseAt.add(2);
    final first = vault.save();
    final second = vault.save();
    doc.courses.add(Course(id: 'new', semesterId: 's', name: '数学'));
    final last = vault.save();
    crypto.release.complete();
    await Future.wait([first, second, last]);
    final fresh = make();
    expect(await fresh.init(), VaultState.unlocked);
    expect(fresh.document!.courses.single.id, 'new');
  });

  test('一轮写入失败时该轮所有等待方都拿到错误，后续保存仍能成功', () async {
    final crypto = _ControlledSealCrypto();
    final vault = Vault(directory: dir, keyStore: keyStore, crypto: crypto);
    final doc = await vault.create();
    // 第 2 次加密失败：这一轮的所有等待方都要看到失败，而不是静默吞掉。
    crypto.failAt.add(2);
    final a = vault.save();
    final b = vault.save();
    await expectLater(a, throwsStateError);
    await expectLater(b, throwsStateError);
    doc.courses.add(Course(id: 'new', semesterId: 's', name: '数学'));
    await vault.save();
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

  test('导入失败回滚时不会把导入期间排队的保存落成新数据', () async {
    final crypto = _ControlledSealCrypto();
    final vault = Vault(directory: dir, keyStore: keyStore, crypto: crypto);
    final original = await vault.create();
    original.courses.add(Course(id: 'old', semesterId: 's', name: '原课程'));
    await vault.save();

    final imported = VaultDocument()
      ..courses.add(Course(id: 'imported', semesterId: 's', name: '导入课程'));
    crypto.pauseAt.add(3);
    crypto.failAt.add(3);
    final importing = vault.importPlaintextText(jsonEncode(imported.toJson()));
    await Future<void>.delayed(Duration.zero);
    final saving = vault.save();
    crypto.release.complete();

    expect(await importing, isFalse);
    await saving;
    expect(vault.document, same(original));
    expect(original.courses.single.id, 'old');
    final fresh = make();
    expect(await fresh.init(), VaultState.unlocked);
    expect(fresh.document!.courses.single.id, 'old');
  });

  test('重叠的导入都失败时回滚到原文档并与磁盘保持一致', () async {
    final crypto = _ControlledSealCrypto();
    final vault = Vault(directory: dir, keyStore: keyStore, crypto: crypto);
    final original = await vault.create();
    original.courses.add(Course(id: 'old', semesterId: 's', name: '原课程'));
    await vault.save();

    crypto.pauseAt.addAll({3, 4});
    crypto.failAt.addAll({3, 4});
    final firstDoc = VaultDocument()
      ..courses.add(Course(id: 'first', semesterId: 's', name: '第一次'));
    final secondDoc = VaultDocument()
      ..courses.add(Course(id: 'second', semesterId: 's', name: '第二次'));
    final first = vault.importPlaintextText(jsonEncode(firstDoc.toJson()));
    final second = vault.importPlaintextText(jsonEncode(secondDoc.toJson()));
    await Future<void>.delayed(Duration.zero);
    crypto.release.complete();

    expect(await first, isFalse);
    expect(await second, isFalse);
    expect(vault.document, same(original));
    expect(original.courses.single.id, 'old');
    final fresh = make();
    expect(await fresh.init(), VaultState.unlocked);
    expect(fresh.document!.courses.single.id, 'old');
  });

  test('过期预览失败不会把旧文档写回新导入的保险库', () async {
    const password = 'secure-migration-passphrase';
    final source = make();
    await source.create();
    source.document!.courses.add(
      Course(id: 'from-source', semesterId: 's', name: '迁移课程'),
    );
    final bytes = await source.exportMigrationBytes(password);
    expect(bytes, isNotNull);

    final targetDir = await Directory.systemTemp.createTemp(
      'gridnova_preview_target_',
    );
    addTearDown(() async {
      if (await targetDir.exists()) await targetDir.delete(recursive: true);
    });
    final crypto = _PausedUnsealCrypto();
    final target = Vault(
      directory: targetDir,
      keyStore: InMemoryKeyStore(),
      crypto: crypto,
    );
    await target.create();
    target.document!.courses.add(
      Course(id: 'old', semesterId: 's', name: '原课程'),
    );
    final preview = target.previewMigrationBytes(bytes!, 'incorrect-password');
    await crypto.entered.future;

    final local = VaultDocument()
      ..courses.add(Course(id: 'local-new', semesterId: 's', name: '新导入'));
    expect(
      await target.importPlaintextText(jsonEncode(local.toJson())),
      isTrue,
    );
    final importedDoc = target.document!;
    crypto.release.complete();

    expect(await preview, isNull);
    expect(target.document, same(importedDoc));
    expect(target.document!.courses.single.id, 'local-new');
  });
}
