/// 声明式认证流程可使用的宿主密码预处理原语。
/// 只做公钥 RSA 加密与对称 AES-CBC 加密，不提供解密、私钥或任意密钥导出。
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../contracts/plugin_manifest.dart';

class RsaPublicKeySpec {
  RsaPublicKeySpec({required this.modulus, required this.exponent});
  final Uint8List modulus;
  final Uint8List exponent;
  int get byteLength => modulus.length;

  factory RsaPublicKeySpec.fromBase64(String modulusB64, String exponentB64) {
    List<int> decode(String input) {
      var s = input
          .trim()
          .replaceAll(RegExp(r'\s'), '')
          .replaceAll('-', '+')
          .replaceAll('_', '/');
      while (s.length % 4 != 0) {
        s += '=';
      }
      return base64Decode(s);
    }

    List<int> strip(List<int> raw) {
      var start = 0;
      while (start < raw.length - 1 && raw[start] == 0) {
        start++;
      }
      return raw.sublist(start);
    }

    final mod = strip(decode(modulusB64));
    final exp = strip(decode(exponentB64));
    if (mod.length < 64 || mod.length > 512 || exp.isEmpty || exp.length > 16) {
      throw const PluginFailure('FLOW_CRYPTO_INVALID', 'RSA 公钥长度无效');
    }
    return RsaPublicKeySpec(
      modulus: Uint8List.fromList(mod),
      exponent: Uint8List.fromList(exp),
    );
  }

  BigInt get _n => _bytesToBigInt(modulus);
  BigInt get _e => _bytesToBigInt(exponent);

  Uint8List encryptPkcs1v15(Uint8List message, {Random? random}) {
    final k = byteLength;
    final mLen = message.length;
    if (mLen > k - 11) {
      throw const PluginFailure('FLOW_CRYPTO_INVALID', 'RSA 明文超过块上限');
    }
    final rnd = random ?? Random.secure();
    final psLen = k - mLen - 3;
    final em = Uint8List(k);
    em[0] = 0x00;
    em[1] = 0x02;
    for (var i = 0; i < psLen; i++) {
      var b = 0;
      while (b == 0) {
        b = rnd.nextInt(256);
      }
      em[2 + i] = b;
    }
    em[2 + psLen] = 0x00;
    em.setRange(3 + psLen, k, message);
    final c = _bytesToBigInt(em).modPow(_e, _n);
    final out = Uint8List(k);
    var v = c;
    final mask = BigInt.from(0xff);
    for (var i = k - 1; i >= 0; i--) {
      out[i] = (v & mask).toInt();
      v = v >> 8;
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
}

String _encodeBytes(List<int> bytes, String encoding) {
  if (encoding == 'base64') return base64Encode(bytes);
  if (encoding == 'hex') {
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }
  throw const PluginFailure('FLOW_CRYPTO_INVALID', '仅支持 base64 或 hex 输出');
}

String flowRsaEncrypt({
  required String plain,
  required String modulus,
  required String exponent,
  required String encoding,
}) {
  if (utf8.encode(plain).length > 512) {
    throw const PluginFailure('FLOW_CRYPTO_INVALID', 'RSA 明文过长');
  }
  final key = RsaPublicKeySpec.fromBase64(modulus, exponent);
  return _encodeBytes(
    key.encryptPkcs1v15(Uint8List.fromList(utf8.encode(plain))),
    encoding,
  );
}

Future<String> flowAes128CbcEncrypt({
  required String plain,
  required String key,
  required String iv,
  required String encoding,
}) async {
  final keyBytes = utf8.encode(key);
  final ivBytes = utf8.encode(iv);
  if (keyBytes.length != 16 || ivBytes.length != 16) {
    throw const PluginFailure(
      'FLOW_CRYPTO_INVALID',
      'AES-128-CBC 的 key/iv 须为 16 字节',
    );
  }
  if (utf8.encode(plain).length > 65536) {
    throw const PluginFailure('FLOW_CRYPTO_INVALID', 'AES 明文超过上限');
  }
  final algorithm = AesCbc.with128bits(macAlgorithm: MacAlgorithm.empty);
  final box = await algorithm.encrypt(
    utf8.encode(plain),
    secretKey: SecretKey(keyBytes),
    nonce: ivBytes,
  );
  return _encodeBytes(box.cipherText, encoding);
}
