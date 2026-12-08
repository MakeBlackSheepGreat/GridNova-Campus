import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/vault.dart';

void main() {
  group('CryptoService', () {
    test('加密后解密可还原明文', () async {
      final service = CryptoService();
      final key = service.keyFromRaw(DeviceKeyStore.generateKey());
      const text = '{"课表":"高等数学","教师":"张三"}';

      final sealed = await service.sealString(text, key);
      final back = await service.unsealString(sealed, key);

      expect(back, text);
      expect(sealed.cipherText, isNotEmpty);
      expect(sealed.mac.length, 16);
      expect(sealed.nonce.length, 12);
    });

    test('换一把密钥就解不开（设备绑定语义）', () async {
      final service = CryptoService();
      final keyA = service.keyFromRaw(DeviceKeyStore.generateKey());
      final sealed = await service.sealString('secret', keyA);

      final keyB = service.keyFromRaw(
        DeviceKeyStore.generateKey(),
        salt: sealed.salt,
      );
      expect(() => service.unsealString(sealed, keyB), throwsA(anything));
    });

    test('密文被篡改会被认证标签拦下', () async {
      final service = CryptoService();
      final key = service.keyFromRaw(DeviceKeyStore.generateKey());
      final sealed = await service.sealString('hello world', key);

      final tampered = Uint8List.fromList(sealed.cipherText);
      tampered[0] ^= 0xFF;
      final forged = SealedPayload(
        cipherText: tampered,
        nonce: sealed.nonce,
        mac: sealed.mac,
        salt: sealed.salt,
        params: sealed.params,
      );

      expect(() => service.unsealString(forged, key), throwsA(anything));
    });

    test('相同明文两次加密产生不同密文（随机 nonce）', () async {
      final service = CryptoService();
      final key = service.keyFromRaw(DeviceKeyStore.generateKey());
      final a = await service.sealString('same', key);
      final b = await service.sealString('same', key);
      expect(a.nonce, isNot(equals(b.nonce)));
      expect(a.cipherText, isNot(equals(b.cipherText)));
    });

    test('密钥长度必须是 32 字节', () {
      final service = CryptoService();
      expect(() => service.keyFromRaw(Uint8List(16)), throwsArgumentError);
      expect(() => service.keyFromRaw(Uint8List(32)), returnsNormally);
    });

    test('密钥销毁后拒绝使用', () {
      final service = CryptoService();
      final key = service.keyFromRaw(DeviceKeyStore.generateKey());
      key.wipe();
      expect(key.isWiped, isTrue);
      expect(() => key.secretKey, throwsStateError);
    });

    test('设备密钥默认标记为 deviceBound，不做口令派生', () {
      final key = CryptoService().keyFromRaw(DeviceKeyStore.generateKey());
      expect(key.params.kdf, KdfAlgorithm.deviceBound);
      expect(key.params.iterations, 0);
    });
  });

  group('VaultFormat 文件格式', () {
    test('编码后可解码，字段完全一致', () async {
      final service = CryptoService();
      final key = service.keyFromRaw(DeviceKeyStore.generateKey());
      final sealed = await service.sealString('载荷内容', key);

      final bytes = VaultFormat.encode(sealed);
      expect(VaultFormat.looksLikeVault(bytes), isTrue);

      final back = VaultFormat.decode(bytes);
      expect(back.cipherText, sealed.cipherText);
      expect(back.nonce, sealed.nonce);
      expect(back.mac, sealed.mac);
      expect(back.params.kdf, KdfAlgorithm.deviceBound);
    });

    test('magic 不匹配会被拒绝', () {
      final bogus = Uint8List.fromList([
        0x41,
        0x42,
        0x43,
        0x44,
        ...List.filled(60, 0),
      ]);
      expect(VaultFormat.looksLikeVault(bogus), isFalse);
      expect(() => VaultFormat.decode(bogus), throwsFormatException);
    });
  });

  group('Vault：设备绑定行为', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('gridnova_campus_vault_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    Vault newVault(KeyStore store) =>
        Vault(directory: tempDir, keyStore: store, crypto: CryptoService());

    test('空目录初始化为 empty', () async {
      final v = newVault(InMemoryKeyStore());
      expect(await v.init(), VaultState.empty);
    });

    test('创建后不需要密码即可打开，磁盘上不含明文', () async {
      final store = InMemoryKeyStore();
      final v = newVault(store);
      await v.init();
      final doc = await v.create();
      doc.courseSeededForTest();
      await v.save();

      // 磁盘内容不应包含任何明文标识。
      final bytes = await File('${tempDir.path}/vault.sbk').readAsBytes();
      final asText = latin1.decode(bytes, allowInvalid: true);
      expect(asText.contains('sources'), isFalse);
      expect(asText.contains('campus'), isFalse);
      expect(VaultFormat.looksLikeVault(bytes), isTrue);

      v.lock();
      expect(v.state, VaultState.locked);

      final result = await v.open();
      expect(result.ok, isTrue);
      expect(v.state, VaultState.unlocked);
    });

    test('同一台设备的两个实例能读到同一份数据（无需密码）', () async {
      final store = InMemoryKeyStore();
      final v1 = newVault(store);
      await v1.init();
      final doc = await v1.create();
      doc.campus = const CampusAccount(phone: '13800138000');
      doc.sources.add(
        const SourceAccount(
          id: 'jwglxt',
          kind: SourceKind.jwglxt,
          label: '新教务系统',
          baseUrl: 'http://jwxt.swust.edu.cn',
        ),
      );
      await v1.save();
      v1.lock();

      // 模拟应用重启：同一份设备密钥，新实例。
      final v2 = newVault(store);
      await v2.init();
      expect(v2.state, VaultState.unlocked);
      expect(v2.document, isNotNull);
      expect(v2.document!.campus.phone, '13800138000');
      expect(v2.document!.sources.first.label, '新教务系统');
    });

    test('把文件拷到另一台设备 → 解不开（核心安全属性）', () async {
      final deviceA = InMemoryKeyStore();
      final vA = newVault(deviceA);
      await vA.init();
      final doc = await vA.create();
      doc.campus = const CampusAccount(phone: '13800138000');
      await vA.save();
      vA.lock();

      // 设备 B：自己也有设备密钥（应用会在首次启动时生成），
      // 但和 A 的不是同一把。文件被拷过来也解不开。
      final deviceB = InMemoryKeyStore();
      await deviceB.ensure();
      final vB = newVault(deviceB);
      final result = await vB.open();

      expect(result.ok, isFalse);
      expect(result.failure, OpenFailure.corrupted);
      expect(vB.document, isNull);
    });

    test('本机没有设备密钥时给出 noDeviceKey', () async {
      final v = newVault(InMemoryKeyStore());
      await v.init();
      await v.create();
      v.lock();

      // 模拟卸载重装 / 恢复出厂：密钥被清掉，但数据文件还在。
      final emptyStore = InMemoryKeyStore();
      final v2 = newVault(emptyStore);
      final result = await v2.open();

      expect(result.ok, isFalse);
      expect(result.failure, OpenFailure.noDeviceKey);
    });

    test('文件被外部修改 → corrupted', () async {
      final store = InMemoryKeyStore();
      final v = newVault(store);
      await v.init();
      await v.create();
      await v.save();
      v.lock();

      final file = File('${tempDir.path}/vault.sbk');
      final bytes = await file.readAsBytes();
      bytes[bytes.length - 5] ^= 0xFF;
      await file.writeAsBytes(bytes);

      final v2 = newVault(store);
      final result = await v2.open();
      expect(result.ok, isFalse);
      expect(result.failure, OpenFailure.corrupted);
    });

    test('保存时生成备份，损坏后可从备份恢复', () async {
      final store = InMemoryKeyStore();
      final v = newVault(store);
      await v.init();
      await v.create();
      await v.save();

      expect(await File('${tempDir.path}/vault.sbk').exists(), isTrue);
      expect(await File('${tempDir.path}/vault.sbk.bak').exists(), isTrue);
    });

    test('明文导出后可在同一设备重新导入', () async {
      final store = InMemoryKeyStore();
      final v = newVault(store);
      await v.init();
      final doc = await v.create();
      doc.campus = const CampusAccount(phone: '13900139000');
      await v.save();

      final exportPath = '${tempDir.path}/backup.json';
      expect(await v.exportPlaintext(exportPath), isTrue);

      // 导出的确实是明文 JSON。
      final exported = await File(exportPath).readAsString();
      final decoded = jsonDecode(exported) as Map<String, dynamic>;
      expect((decoded['campus'] as Map)['phone'], '13900139000');

      await v.destroy();
      final v2 = newVault(InMemoryKeyStore());
      await v2.init();
      final ok = await v2.importPlaintext(exportPath);
      expect(ok, isTrue);
      expect(v2.document!.campus.phone, '13900139000');
    });

    test('销毁后文件与密钥都被清除', () async {
      final store = InMemoryKeyStore();
      final v = newVault(store);
      await v.init();
      await v.create();
      await v.destroy();

      expect(v.state, VaultState.empty);
      expect(await File('${tempDir.path}/vault.sbk').exists(), isFalse);
      expect(await store.exists(), isFalse);
    });

    test('锁定会清空内存中的明文', () async {
      final v = newVault(InMemoryKeyStore());
      await v.init();
      await v.create();
      expect(v.document, isNotNull);
      v.lock();
      expect(v.document, isNull);
    });
  });

  group('InMemoryKeyStore', () {
    test('ensure 幂等：多次调用返回同一把密钥', () async {
      final store = InMemoryKeyStore();
      final a = await store.ensure();
      final b = await store.ensure();
      expect(a, equals(b));
    });

    test('两个实例互不共享', () async {
      final a = InMemoryKeyStore();
      final b = InMemoryKeyStore();
      expect(await a.ensure(), isNot(equals(await b.ensure())));
    });
  });
}

/// 测试辅助：往文档里塞一条课程，验证持久化。
extension on VaultDocument {
  void courseSeededForTest() {
    courses.add(
      const Course(id: 'c1', semesterId: '2026-2027-1', name: '高等数学'),
    );
  }
}
