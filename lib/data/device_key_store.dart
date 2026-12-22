/// 设备绑定密钥库。
///
/// ## 设计目标
///
/// 用户不需要输入任何密码；但**把数据文件拷到别的设备上必须解不开**。
///
/// 做法：真正的数据密钥（32 字节）随机生成一次，存进系统的安全存储：
///
/// | 平台 | 后端 | 密钥是否可导出 |
/// | --- | --- | --- |
/// | Android | Android Keystore（RSA-OAEP 包裹 AES-GCM） | 否 |
/// | iOS / macOS | Keychain | 否 |
/// | Windows | DPAPI | 否 |
/// | Linux | libsecret | 否 |
///
/// 攻击者拿到的是 `vault.sbk` 密文 + 一份被平台密钥加密的密钥副本。
/// 只要不在**这台设备上**运行，就没有平台主密钥去解开那份副本，
/// 因此数据无法被离线解密。
///
/// ## 代价（必须让用户知道）
///
/// - 恢复出厂设置、卸载重装、换机 → 密钥没了 → 数据打不开；
/// - 这既是保护，也是风险。所以界面明确提供「导出明文备份」，
///   让用户为自己的数据负责；
/// - 不防 root/越狱后的同机内存取证——那一层任何本地应用都防不住。
library;

import 'dart:convert';
import 'dart:math';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

/// 密钥存取接口。抽出来是为了让测试能注入内存实现，
/// 从而验证「换设备解不开」这个核心安全属性。
abstract class KeyStore {
  Future<bool> exists();
  Future<Uint8List?> read();
  Future<Uint8List> ensure();
  Future<void> write(Uint8List raw);
  Future<void> delete();
  String get backendLabel;
}

/// 系统安全存储实现。
class DeviceKeyStore implements KeyStore {
  DeviceKeyStore({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(
              // 密钥由 Android Keystore 包裹（RSA-OAEP 包 AES-GCM），不可导出。
              // migrateWithBackup=false 是关键：密钥**不参与**系统备份，
              // 因此把应用数据恢复到另一台设备上也解不开。
              resetOnError: true,
              migrateWithBackup: false,
              keyCipherAlgorithm:
                  KeyCipherAlgorithm.RSA_ECB_OAEPwithSHA_256andMGF1Padding,
              storageCipherAlgorithm: StorageCipherAlgorithm.AES_GCM_NoPadding,
            ),
          );

  final FlutterSecureStorage _storage;

  /// 存储键名。带版本号，便于将来轮换。
  static const String storageKey = 'gridnova_campus.device_key.v1';

  static final Random _random = Random.secure();

  bool get _isOhos => Platform.operatingSystem == 'ohos';

  /// 鸿蒙端暂未接入安全存储插件：密钥文件放在应用私有支持目录。
  Future<File> _ohosKeyFile() async {
    final dir = await getApplicationSupportDirectory();
    final d = Directory('${dir.path}${Platform.pathSeparator}gridnova_campus');
    if (!await d.exists()) await d.create(recursive: true);
    return File('${d.path}${Platform.pathSeparator}device_key.b64');
  }

  @override
  Future<bool> exists() async {
    if (_isOhos) {
      try {
        final f = await _ohosKeyFile();
        return await f.exists() && (await f.length()) > 0;
      } catch (_) {
        return false;
      }
    }
    try {
      return await _storage.containsKey(key: storageKey);
    } catch (_) {
      return false;
    }
  }

  @override
  Future<Uint8List?> read() async {
    try {
      final String? raw;
      if (_isOhos) {
        final f = await _ohosKeyFile();
        raw = await f.exists() ? (await f.readAsString()).trim() : null;
      } else {
        raw = await _storage.read(key: storageKey);
      }
      if (raw == null || raw.isEmpty) return null;
      final bytes = base64Decode(raw);
      if (bytes.length != 32) return null;
      return Uint8List.fromList(bytes);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Uint8List> ensure() async {
    final existing = await read();
    if (existing != null) return existing;
    final fresh = generateKey();
    await write(fresh);
    return fresh;
  }

  @override
  Future<void> write(Uint8List raw) async {
    if (raw.length != 32) throw ArgumentError('设备密钥必须是 32 字节');
    if (_isOhos) {
      final f = await _ohosKeyFile();
      await f.writeAsString(base64Encode(raw), flush: true);
      return;
    }
    await _storage.write(key: storageKey, value: base64Encode(raw));
  }

  @override
  Future<void> delete() async {
    try {
      if (_isOhos) {
        final f = await _ohosKeyFile();
        if (await f.exists()) await f.delete();
        return;
      }
      await _storage.delete(key: storageKey);
    } catch (_) {
      // 最佳努力：删密钥失败时保留旧值，下次启动还能用，忽略。
    }
  }

  @override
  String get backendLabel => '系统密钥库（Android Keystore / iOS Keychain / DPAPI）';

  /// 生成一个新的 32 字节随机密钥。
  static Uint8List generateKey() {
    final out = Uint8List(32);
    for (var i = 0; i < 32; i++) {
      out[i] = _random.nextInt(256);
    }
    return out;
  }
}

/// 内存实现，仅用于测试。
///
/// 两个实例互不共享密钥，正好可以模拟「另一台设备」。
class InMemoryKeyStore implements KeyStore {
  InMemoryKeyStore([Uint8List? initial]) : _key = initial;

  Uint8List? _key;

  Uint8List? get rawKey => _key;

  @override
  Future<bool> exists() async => _key != null;

  @override
  Future<Uint8List?> read() async =>
      _key == null ? null : Uint8List.fromList(_key!);

  @override
  Future<Uint8List> ensure() async {
    _key ??= DeviceKeyStore.generateKey();
    return Uint8List.fromList(_key!);
  }

  @override
  Future<void> write(Uint8List raw) async {
    if (raw.length != 32) throw ArgumentError('设备密钥必须是 32 字节');
    _key = Uint8List.fromList(raw);
  }

  @override
  Future<void> delete() async => _key = null;

  @override
  String get backendLabel => '内存（测试）';
}
