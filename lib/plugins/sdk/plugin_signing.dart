/// 插件发布者 Ed25519 密钥与分离签名。私钥只用于离线/受控签名。
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../contracts/plugin_primitives.dart';
import 'plugin_package.dart';

const String kPluginSignatureFormat = 'gridnova.signature';
const int kPluginSignatureVersion = 1;
const String kEd25519Algorithm = 'ed25519';

String _keyIdFor(List<int> publicKeyBytes) =>
    'ed25519:${sha256Hex(publicKeyBytes).substring(0, 16)}';

String _checkString(Object? value, String path) {
  if (value is! String || value.isEmpty) {
    throw PluginSdkException('SIGNATURE_DOCUMENT_INVALID', '$path 须为非空文本');
  }
  return value;
}

Map<String, dynamic> _strictJson(String source, String code) {
  try {
    return decodeStrictJson(
      source,
      code: code,
      message: '文档不是有效 JSON',
      objectMessage: '文档顶层须为对象',
    );
  } on PluginContractException catch (error) {
    throw PluginSdkException(error.code, error.message);
  }
}

List<int> _decodeBase64(
  Object? value,
  int expectedLength,
  String code,
  String path,
) {
  if (value is! String) throw PluginSdkException(code, '$path 须为 Base64 文本');
  final List<int> bytes;
  try {
    bytes = base64Decode(value);
  } on FormatException {
    throw PluginSdkException(code, '$path 不是有效 Base64');
  }
  if (bytes.length != expectedLength) {
    throw PluginSdkException(code, '$path 长度须为 $expectedLength 字节');
  }
  return bytes;
}

class PublisherPublicKey {
  PublisherPublicKey._(this.keyId, this.bytes);

  final String keyId;
  final List<int> bytes;

  static Future<PublisherPublicKey> fromBytes(List<int> publicKeyBytes) async {
    if (publicKeyBytes.length != 32) {
      throw const PluginSdkException(
        'PUBLISHER_KEY_INVALID',
        'Ed25519 公钥须为 32 字节',
      );
    }
    final copy = List<int>.unmodifiable(publicKeyBytes);
    return PublisherPublicKey._(_keyIdFor(copy), copy);
  }

  static Future<PublisherPublicKey> fromJson(String source) async {
    final json = _strictJson(source, 'PUBLISHER_KEY_INVALID');
    _only(json, const {
      'format',
      'formatVersion',
      'algorithm',
      'keyId',
      'publicKey',
    }, 'PUBLISHER_KEY_INVALID');
    if (json['format'] != 'gridnova.publisher' ||
        json['formatVersion'] != 1 ||
        json['algorithm'] != kEd25519Algorithm) {
      throw const PluginSdkException('PUBLISHER_KEY_INVALID', '发布者公钥格式或算法不受支持');
    }
    final bytes = _decodeBase64(
      json['publicKey'],
      32,
      'PUBLISHER_KEY_INVALID',
      'publicKey',
    );
    final key = await fromBytes(bytes);
    if (_checkString(json['keyId'], 'keyId') != key.keyId) {
      throw const PluginSdkException('PUBLISHER_KEY_INVALID', 'keyId 与公钥指纹不一致');
    }
    return key;
  }

  String toJson() => canonicalJson({
    'format': 'gridnova.publisher',
    'formatVersion': 1,
    'algorithm': kEd25519Algorithm,
    'keyId': keyId,
    'publicKey': base64Encode(bytes),
  });

  SimplePublicKey get _simple =>
      SimplePublicKey(bytes, type: KeyPairType.ed25519);
}

class PublisherKeyPair {
  PublisherKeyPair._(this._pair, this.publicKey);

  final SimpleKeyPair _pair;
  final PublisherPublicKey publicKey;

  String get keyId => publicKey.keyId;

  static Future<PublisherKeyPair> generate() async {
    final pair = await Ed25519().newKeyPair();
    final publicKey = await PublisherPublicKey.fromBytes(
      (await pair.extractPublicKey()).bytes,
    );
    return PublisherKeyPair._(pair, publicKey);
  }

  static Future<PublisherKeyPair> fromSeed(List<int> seed) async {
    if (seed.length != 32) {
      throw const PluginSdkException(
        'PRIVATE_KEY_INVALID',
        'Ed25519 种子须为 32 字节',
      );
    }
    final pair = await Ed25519().newKeyPairFromSeed(seed);
    final publicKey = await PublisherPublicKey.fromBytes(
      (await pair.extractPublicKey()).bytes,
    );
    return PublisherKeyPair._(pair, publicKey);
  }

  static Future<PublisherKeyPair> fromPrivateJson(String source) async {
    final json = _strictJson(source, 'PRIVATE_KEY_INVALID');
    _only(json, const {
      'format',
      'formatVersion',
      'algorithm',
      'keyId',
      'seed',
    }, 'PRIVATE_KEY_INVALID');
    if (json['format'] != 'gridnova.private-key' ||
        json['formatVersion'] != 1 ||
        json['algorithm'] != kEd25519Algorithm) {
      throw const PluginSdkException('PRIVATE_KEY_INVALID', '私钥文件格式不受支持');
    }
    final seed = _decodeBase64(json['seed'], 32, 'PRIVATE_KEY_INVALID', 'seed');
    final pair = await fromSeed(seed);
    if (_checkString(json['keyId'], 'keyId') != pair.keyId) {
      throw const PluginSdkException('PRIVATE_KEY_INVALID', 'keyId 与私钥对应公钥不一致');
    }
    return pair;
  }

  Future<String> toPrivateJson() async {
    final seed = await _pair.extractPrivateKeyBytes();
    return canonicalJson({
      'format': 'gridnova.private-key',
      'formatVersion': 1,
      'algorithm': kEd25519Algorithm,
      'keyId': keyId,
      'seed': base64Encode(seed),
    });
  }

  Future<PluginSignature> sign(PluginPackage package) async {
    final signature = await Ed25519().sign(package.bytes, keyPair: _pair);
    return PluginSignature._(
      keyId,
      package.digest,
      Uint8List.fromList(signature.bytes),
    );
  }
}

class PluginSignature {
  PluginSignature._(this.keyId, this.artifactDigest, this.bytes);

  final String keyId;
  final String artifactDigest;
  final Uint8List bytes;

  static PluginSignature parse(String source) {
    final json = _strictJson(source, 'SIGNATURE_DOCUMENT_INVALID');
    _only(json, const {
      'format',
      'formatVersion',
      'algorithm',
      'keyId',
      'artifactDigest',
      'signature',
    }, 'SIGNATURE_DOCUMENT_INVALID');
    if (json['format'] != kPluginSignatureFormat ||
        json['formatVersion'] != kPluginSignatureVersion ||
        json['algorithm'] != kEd25519Algorithm) {
      throw const PluginSdkException(
        'SIGNATURE_DOCUMENT_INVALID',
        '签名文档格式或算法不受支持',
      );
    }
    final keyId = _checkString(json['keyId'], 'keyId');
    final digest = _checkString(json['artifactDigest'], 'artifactDigest');
    if (!isValidSha256Hex(digest)) {
      throw const PluginSdkException(
        'SIGNATURE_DOCUMENT_INVALID',
        'artifactDigest 格式无效',
      );
    }
    final signature = _decodeBase64(
      json['signature'],
      64,
      'SIGNATURE_DOCUMENT_INVALID',
      'signature',
    );
    return PluginSignature._(keyId, digest, Uint8List.fromList(signature));
  }

  String toJson() => canonicalJson({
    'format': kPluginSignatureFormat,
    'formatVersion': kPluginSignatureVersion,
    'algorithm': kEd25519Algorithm,
    'keyId': keyId,
    'artifactDigest': artifactDigest,
    'signature': base64Encode(bytes),
  });

  /// 校验发布者指纹、声明摘要与 Ed25519 签名；任何不一致均抛异常。
  Future<void> verify(
    PluginPackage package,
    PublisherPublicKey publisher,
  ) async {
    if (keyId != publisher.keyId) {
      throw const PluginSdkException(
        'SIGNATURE_KEY_MISMATCH',
        '签名 keyId 与发布者公钥不匹配',
      );
    }
    if (artifactDigest != package.digest) {
      throw const PluginSdkException(
        'SIGNATURE_DIGEST_MISMATCH',
        '签名绑定的制品摘要不匹配',
      );
    }
    final ok = await Ed25519().verify(
      package.bytes,
      signature: Signature(bytes, publicKey: publisher._simple),
    );
    if (!ok) {
      throw const PluginSdkException('SIGNATURE_INVALID', 'Ed25519 签名验证失败');
    }
  }
}

void _only(Map<String, dynamic> json, Set<String> allowed, String code) {
  if (json.keys.any((key) => !allowed.contains(key)) ||
      json.length != allowed.length) {
    throw PluginSdkException(code, '文档字段不符合协议');
  }
}
