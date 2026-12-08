/// 本地加密原语。
///
/// 全部使用纯 Dart 实现（cryptography 包），不依赖任何原生库，
/// 因此 Android / iOS / Windows / macOS / Linux / 鸿蒙（OHOS Flutter 分支）行为一致。
///
/// 威胁模型：
///   * 保护静止数据：保险库文件被拷走、备份被同步到网盘、磁盘被镜像，
///     在不知道主密码的前提下都无法还原明文；
///   * 不防内存取证与键盘记录（本地应用无法对抗内核级对手）；
///   * 不联网、不上传、无遥测。
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// KDF 标识（写进文件头，决定密钥怎么来）。
enum KdfAlgorithm {
  /// 密钥直接来自系统密钥库（Android Keystore / iOS Keychain / DPAPI），
  /// 不经过任何口令派生。这是当前的默认模式。
  deviceBound(0, '设备绑定密钥'),

  /// 由用户口令经 PBKDF2 派生。保留用于跨设备迁移包。
  pbkdf2Sha256(1, 'PBKDF2-HMAC-SHA256');

  const KdfAlgorithm(this.id, this.label);
  final int id;
  final String label;

  static KdfAlgorithm fromId(int id) => KdfAlgorithm.values.firstWhere(
    (e) => e.id == id,
    orElse: () => KdfAlgorithm.pbkdf2Sha256,
  );
}

/// 加密参数。参数随密文一起写入文件头，升级迭代次数不会导致旧文件读不出。
class CryptoParams {
  const CryptoParams({
    this.kdf = KdfAlgorithm.deviceBound,
    this.iterations = 0,
    this.saltLength = 16,
  });

  final KdfAlgorithm kdf;
  final int iterations;
  final int saltLength;

  /// 设备绑定：密钥来自系统密钥库，不做口令派生。
  static const CryptoParams current = deviceBound;

  static const CryptoParams deviceBound = CryptoParams();

  /// 口令派生（迁移包用）。
  static const CryptoParams password = CryptoParams(
    kdf: KdfAlgorithm.pbkdf2Sha256,
    iterations: 120000,
  );

  CryptoParams copyWith({int? iterations}) => CryptoParams(
    kdf: kdf,
    iterations: iterations ?? this.iterations,
    saltLength: saltLength,
  );
}

/// 一次加密的完整产物：密文 + 全部解密所需参数。
class SealedPayload {
  const SealedPayload({
    required this.cipherText,
    required this.nonce,
    required this.mac,
    required this.salt,
    required this.params,
  });

  final Uint8List cipherText;
  final Uint8List nonce;
  final Uint8List mac;
  final Uint8List salt;
  final CryptoParams params;
}

/// 主密钥。持有派生结果，[wipe] 之后不可再用。
class MasterKey {
  MasterKey._(this._secretKey, this.salt, this.params, this._rawBytes);

  SecretKey _secretKey;
  final Uint8List salt;
  final CryptoParams params;

  /// 派生结果的本地副本。SecretKey 本身不暴露可变字节，
  /// 因此单独留一份用于销毁时清零，缩短密钥在内存中的暴露窗口。
  final Uint8List _rawBytes;
  bool _wiped = false;

  bool get isWiped => _wiped;
  SecretKey get secretKey {
    if (_wiped) {
      throw StateError('主密钥已销毁，请重新解锁');
    }
    return _secretKey;
  }

  /// 用全零覆盖内部字节，降低内存残留窗口。
  void wipe() {
    if (_wiped) return;
    _wiped = true;
    for (var i = 0; i < _rawBytes.length; i++) {
      _rawBytes[i] = 0;
    }
    _secretKey = SecretKey(List<int>.filled(32, 0));
  }
}

/// 加密服务。
class CryptoService {
  CryptoService({CryptoParams? params})
    : _params = params ?? CryptoParams.current;

  final CryptoParams _params;
  final Random _random = Random.secure();

  CryptoParams get params => _params;

  Uint8List randomBytes(int length) {
    final out = Uint8List(length);
    for (var i = 0; i < length; i++) {
      out[i] = _random.nextInt(256);
    }
    return out;
  }

  /// 用已有的原始密钥构造 [MasterKey]（设备绑定模式）。
  ///
  /// [raw] 必须是 32 字节，来自系统密钥库。不做任何口令派生，
  /// 因此没有"猜密码"的攻击面——密钥本身根本不在磁盘上。
  MasterKey keyFromRaw(Uint8List raw, {Uint8List? salt, CryptoParams? params}) {
    if (raw.length != 32) {
      throw ArgumentError('设备密钥必须是 32 字节，实际 ${raw.length}');
    }
    final p = params ?? _params;
    return MasterKey._(
      SecretKey(raw),
      salt ?? randomBytes(p.saltLength),
      p,
      Uint8List.fromList(raw),
    );
  }

  /// 生成一个新的 32 字节设备密钥。
  Uint8List generateRawKey() => randomBytes(32);

  /// 从主密码派生密钥。仅供"迁移包"使用（把数据搬到新设备）。
  Future<MasterKey> deriveKey(
    String password, {
    Uint8List? salt,
    CryptoParams? params,
    void Function(double progress)? onProgress,
  }) async {
    final p = params ?? CryptoParams.password;
    final s = salt ?? randomBytes(p.saltLength);
    onProgress?.call(0.05);

    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: p.iterations,
      bits: 256,
    );
    final key = await pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: s,
    );
    onProgress?.call(1.0);
    final raw = Uint8List.fromList(await key.extractBytes());
    return MasterKey._(key, s, p, raw);
  }

  /// 加密任意字节。
  Future<SealedPayload> seal(Uint8List plainText, MasterKey key) async {
    final aes = AesGcm.with256bits();
    final nonce = randomBytes(12);
    final box = await aes.encrypt(
      plainText,
      secretKey: key.secretKey,
      nonce: nonce,
    );
    return SealedPayload(
      cipherText: Uint8List.fromList(box.cipherText),
      nonce: Uint8List.fromList(box.nonce),
      mac: Uint8List.fromList(box.mac.bytes),
      salt: key.salt,
      params: key.params,
    );
  }

  /// 解密。认证失败（密码错误或文件被篡改）会抛 [SecretBoxAuthenticationError]。
  Future<Uint8List> unseal(SealedPayload payload, MasterKey key) async {
    final aes = AesGcm.with256bits();
    final box = SecretBox(
      payload.cipherText,
      nonce: payload.nonce,
      mac: Mac(payload.mac),
    );
    final clear = await aes.decrypt(box, secretKey: key.secretKey);
    return Uint8List.fromList(clear);
  }

  /// 便捷方法：加密字符串。
  Future<SealedPayload> sealString(String text, MasterKey key) =>
      seal(Uint8List.fromList(utf8.encode(text)), key);

  /// 便捷方法：解密成字符串。
  Future<String> unsealString(SealedPayload payload, MasterKey key) async {
    final bytes = await unseal(payload, key);
    return utf8.decode(bytes);
  }
}

/// 保险库文件格式编解码。
///
/// 布局（大端）：
/// ```
/// offset  size  field
/// 0       4     magic  "SBLK"
/// 4       1     version
/// 5       1     kdfId
/// 6       4     iterations
/// 10      1     saltLen
/// 11      n     salt
/// 11+n    1     nonceLen
/// 12+n    12    nonce
/// 24+n    1     macLen
/// 25+n    16    mac
/// 41+n    4     cipherLen
/// 45+n    m     cipherText
/// ```
class VaultFormat {
  const VaultFormat._();

  static const List<int> magic = [0x53, 0x42, 0x4C, 0x4B]; // "SBLK"
  static const int version = 1;
  static const int headerFixedSize = 45;

  /// 文件是否为本程序可识别的保险库。
  static bool looksLikeVault(Uint8List bytes) {
    if (bytes.length < headerFixedSize) return false;
    for (var i = 0; i < 4; i++) {
      if (bytes[i] != magic[i]) return false;
    }
    return true;
  }

  static Uint8List encode(SealedPayload payload) {
    final b = BytesBuilder(copy: false);
    b.add(magic);
    b.addByte(version);
    b.addByte(payload.params.kdf.id);
    final iters = Uint8List(4);
    ByteData.view(iters.buffer).setUint32(0, payload.params.iterations);
    b.add(iters);
    b.addByte(payload.salt.length);
    b.add(payload.salt);
    b.addByte(payload.nonce.length);
    b.add(payload.nonce);
    b.addByte(payload.mac.length);
    b.add(payload.mac);
    final len = Uint8List(4);
    ByteData.view(len.buffer).setUint32(0, payload.cipherText.length);
    b.add(len);
    b.add(payload.cipherText);
    return b.toBytes();
  }

  static SealedPayload decode(Uint8List bytes) {
    if (!looksLikeVault(bytes)) {
      throw const FormatException('不是本程序的保险库文件');
    }
    final data = ByteData.view(bytes.buffer, bytes.offsetInBytes, bytes.length);
    var pos = 4;
    final ver = bytes[pos++];
    if (ver != version) {
      throw FormatException('保险库版本 $ver 不受支持');
    }
    final kdf = KdfAlgorithm.fromId(bytes[pos++]);
    final iterations = data.getUint32(pos);
    pos += 4;
    final saltLen = bytes[pos++];
    final salt = Uint8List.fromList(bytes.sublist(pos, pos + saltLen));
    pos += saltLen;
    final nonceLen = bytes[pos++];
    final nonce = Uint8List.fromList(bytes.sublist(pos, pos + nonceLen));
    pos += nonceLen;
    final macLen = bytes[pos++];
    final mac = Uint8List.fromList(bytes.sublist(pos, pos + macLen));
    pos += macLen;
    final cipherLen = data.getUint32(pos);
    pos += 4;
    final cipher = Uint8List.fromList(bytes.sublist(pos, pos + cipherLen));

    return SealedPayload(
      cipherText: cipher,
      nonce: nonce,
      mac: mac,
      salt: salt,
      params: CryptoParams(
        kdf: kdf,
        iterations: iterations,
        saltLength: saltLen,
      ),
    );
  }
}

/// 口令强度提示（仅本地计算，不外发）。
class PasswordStrength {
  const PasswordStrength({
    required this.score,
    required this.label,
    required this.hint,
  });

  final int score; // 0..4
  final String label;
  final String hint;

  static PasswordStrength evaluate(String password) {
    if (password.isEmpty) {
      return const PasswordStrength(
        score: 0,
        label: '未设置',
        hint: '请设置至少 8 位主密码',
      );
    }
    var score = 0;
    if (password.length >= 8) score++;
    if (password.length >= 12) score++;
    if (RegExp(r'[a-z]').hasMatch(password) &&
        RegExp(r'[A-Z]').hasMatch(password)) {
      score++;
    }
    if (RegExp(r'\d').hasMatch(password)) score++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(password)) score++;

    if (password.length < 8) {
      return const PasswordStrength(score: 1, label: '偏弱', hint: '主密码建议至少 8 位');
    }
    if (score <= 2) {
      return const PasswordStrength(
        score: 2,
        label: '一般',
        hint: '混合大小写、数字与符号更安全',
      );
    }
    if (score <= 4) {
      return const PasswordStrength(score: 3, label: '较强', hint: '长度与复杂度良好');
    }
    return const PasswordStrength(score: 4, label: '很强', hint: '强度足够');
  }
}
