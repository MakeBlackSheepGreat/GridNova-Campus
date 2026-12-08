/// RSA PKCS#1 v1.5 加密（仅公钥加密，正方/金智登录用）。
///
/// cryptography 包只提供 RSA 签名（PSS / SSA-PKCS1v15），没有加密原语，
/// 因此这里用 Dart 内置 BigInt 直接实现：
///
///   1. 按 RFC 8017 §7.2.1 组装块：`0x00 || 0x02 || PS || 0x00 || M`
///      （PS 为至少 8 字节的非零随机串）；
///   2. `c = m^e mod n`；
///   3. 输出定长大端字节，再按调用方要求转 base64 或 hex。
///
/// 这条路径与浏览器里 JSEncrypt / 正方 `RSAUtils` 的行为一致，
/// 因此服务端可以解密我们提交的密文。
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

/// RSA 公钥。
class RsaPublicKeySpec {
  RsaPublicKeySpec({required this.modulus, required this.exponent});

  /// 模数（大端字节，已去除前导 0）。
  final Uint8List modulus;

  /// 指数（大端字节）。
  final Uint8List exponent;

  /// 模数字节长度 k。
  int get byteLength => modulus.length;

  /// 从 base64 解析。教务系统普遍返回 `{"modulus":"...","exponent":"AQAB"}`。
  factory RsaPublicKeySpec.fromBase64(String modulusB64, String exponentB64) {
    final rawMod = base64Decode(_normalizeBase64(modulusB64));
    // 去掉可能的 leading zero（ASN.1 正数编码）。
    var start = 0;
    while (start < rawMod.length - 1 && rawMod[start] == 0) {
      start++;
    }
    final mod = Uint8List.fromList(rawMod.sublist(start));

    final rawExp = base64Decode(_normalizeBase64(exponentB64));
    var eStart = 0;
    while (eStart < rawExp.length - 1 && rawExp[eStart] == 0) {
      eStart++;
    }
    return RsaPublicKeySpec(
      modulus: mod,
      exponent: Uint8List.fromList(rawExp.sublist(eStart)),
    );
  }

  /// 从十六进制解析（部分系统用 hex 传 modulus/exponent）。
  factory RsaPublicKeySpec.fromHex(String modulusHex, String exponentHex) {
    return RsaPublicKeySpec(
      modulus: _hexToBytes(modulusHex),
      exponent: _hexToBytes(exponentHex.isEmpty ? '10001' : exponentHex),
    );
  }

  BigInt get _n => _bytesToBigInt(modulus);
  BigInt get _e => _bytesToBigInt(exponent);

  /// PKCS#1 v1.5 加密，返回定长密文字节。
  Uint8List encryptPkcs1v15(Uint8List message, {Random? random}) {
    final k = byteLength;
    final mLen = message.length;
    if (mLen > k - 11) {
      throw ArgumentError('明文过长：$mLen 字节，RSA 块最多 ${k - 11} 字节');
    }

    final rnd = random ?? Random.secure();
    final psLen = k - mLen - 3;
    final em = Uint8List(k);
    em[0] = 0x00;
    em[1] = 0x02;
    for (var i = 0; i < psLen; i++) {
      // PS 必须是非零字节。
      var b = 0;
      while (b == 0) {
        b = rnd.nextInt(256);
      }
      em[2 + i] = b;
    }
    em[2 + psLen] = 0x00;
    em.setRange(3 + psLen, k, message);

    final m = _bytesToBigInt(em);
    final c = m.modPow(_e, _n);
    return _bigIntToBytes(c, k);
  }

  /// 加密并返回 base64（正方 / JSEncrypt 风格）。
  String encryptToBase64(String plain) =>
      base64Encode(encryptPkcs1v15(Uint8List.fromList(utf8.encode(plain))));

  /// 加密并返回大写十六进制（部分系统要求）。
  String encryptToHex(String plain) {
    final bytes = encryptPkcs1v15(Uint8List.fromList(utf8.encode(plain)));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static String _normalizeBase64(String input) {
    var s = input
        .trim()
        .replaceAll('\n', '')
        .replaceAll('\r', '')
        .replaceAll(' ', '');
    // Base64url → Base64
    s = s.replaceAll('-', '+').replaceAll('_', '/');
    while (s.length % 4 != 0) {
      s += '=';
    }
    return s;
  }

  static Uint8List _hexToBytes(String hex) {
    var h = hex.trim();
    if (h.startsWith('0x') || h.startsWith('0X')) h = h.substring(2);
    if (h.length.isOdd) h = '0$h';
    final out = Uint8List(h.length ~/ 2);
    for (var i = 0; i < out.length; i++) {
      out[i] = int.parse(h.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return out;
  }

  static BigInt _bytesToBigInt(Uint8List bytes) {
    var result = BigInt.zero;
    for (final b in bytes) {
      result = (result << 8) | BigInt.from(b);
    }
    return result;
  }

  static Uint8List _bigIntToBytes(BigInt value, int length) {
    final out = Uint8List(length);
    var v = value;
    final mask = BigInt.from(0xff);
    for (var i = length - 1; i >= 0; i--) {
      out[i] = (v & mask).toInt();
      v = v >> 8;
    }
    return out;
  }
}

/// 金智 CAS 的密码预处理：AES-128-CBC，key = iv = salt，PKCS7。
///
/// 部分金智部署页面里带 `pwdDefaultEncryptSalt`，此时浏览器会先用它加密密码；
/// 西南科技大学的 CAS 首页没有该变量，实测走明文提交，因此仅把本函数作为
/// 兼容分支保留，由适配器按页面特征决定是否调用。
class CasPasswordCipher {
  const CasPasswordCipher._();

  /// 生成与浏览器一致的随机前缀 + 密码明文结构。
  static String buildPlain(
    String password, {
    int prefixLength = 64,
    Random? random,
  }) {
    final rnd = random ?? Random.secure();
    const charset =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final sb = StringBuffer();
    for (var i = 0; i < prefixLength; i++) {
      sb.write(charset[rnd.nextInt(charset.length)]);
    }
    sb.write(password);
    return sb.toString();
  }
}
