/// 签名插件压缩包（.gnplugin.zip）读取与验签。
///
/// 压缩包只包含 plugin.gnplugin、plugin.sig.json、publisher.json 与可选 README.md。
/// 宿主在内存中解包并校验制品摘要、发布者指纹与 Ed25519 签名，绝不把 zip 条目路径
/// 直接写入磁盘。
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../contracts/plugin_primitives.dart';
import 'plugin_package.dart';
import 'plugin_signing.dart';
import 'plugin_source.dart';

const int kMaxPluginBundleBytes = 8 * 1024 * 1024;
const int kMaxPluginBundleReadmeBytes = 256 * 1024;
const int kMaxPluginBundleSidecarBytes = 16 * 1024;

class PluginBundle {
  PluginBundle._({
    required this.package,
    required this.signature,
    required this.publisher,
    required this.artifactSha256,
  });

  final PluginPackage package;
  final PluginSignature signature;
  final PublisherDescriptor publisher;
  final String artifactSha256;

  static const Map<String, int> _allowed = {
    'plugin.gnplugin': kMaxPluginArtifactBytes,
    'plugin.sig.json': kMaxPluginBundleSidecarBytes,
    'publisher.json': kMaxPluginBundleSidecarBytes,
    'README.md': kMaxPluginBundleReadmeBytes,
  };

  static String _text(Uint8List bytes, String name) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      throw PluginSdkException('BUNDLE_UTF8_INVALID', '$name 不是有效 UTF-8');
    }
  }

  /// 解析并验证签名插件 zip。支持根目录直接放置文件，或统一放在一个顶层目录内。
  static Future<PluginBundle> fromZipBytes(Uint8List bytes) async {
    if (bytes.isEmpty || bytes.length > kMaxPluginBundleBytes) {
      throw const PluginSdkException(
        'BUNDLE_SIZE_INVALID',
        '插件压缩包为空或超过 8 MB 上限',
      );
    }
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes, verify: true);
    } catch (_) {
      throw const PluginSdkException('BUNDLE_ZIP_INVALID', '不是有效的 zip 插件压缩包');
    }
    final entries = <String, Uint8List>{};
    for (final file in archive) {
      if (file.isDirectory) continue;
      final rawName = file.name.replaceAll('\\', '/');
      if (rawName.startsWith('/') || RegExp(r'^[A-Za-z]:').hasMatch(rawName)) {
        throw const PluginSdkException('BUNDLE_PATH_INVALID', '压缩包内路径必须为相对路径');
      }
      final parts = rawName.split('/');
      if (hasDotSegment(parts)) {
        throw const PluginSdkException('BUNDLE_PATH_INVALID', '压缩包内路径包含非法点段');
      }
      final name = parts.length == 1
          ? parts.single
          : (parts.length == 2 ? parts.last : '');
      final limit = _allowed[name];
      if (limit == null) {
        throw PluginSdkException(
          'BUNDLE_ENTRY_INVALID',
          '压缩包包含不支持的条目：$rawName',
        );
      }
      if (entries.containsKey(name)) {
        throw PluginSdkException('BUNDLE_ENTRY_DUPLICATE', '压缩包条目重复：$name');
      }
      if (file.size > limit) {
        throw PluginSdkException('BUNDLE_ENTRY_TOO_LARGE', '$name 超过大小上限');
      }
      final Uint8List? data;
      try {
        data = file.readBytes();
      } catch (_) {
        throw PluginSdkException('BUNDLE_ENTRY_INVALID', '无法读取压缩包条目：$name');
      }
      if (data == null || data.isEmpty || data.length > limit) {
        throw PluginSdkException('BUNDLE_ENTRY_INVALID', '$name 为空或超过大小上限');
      }
      entries[name] = data;
    }
    for (final required in const [
      'plugin.gnplugin',
      'plugin.sig.json',
      'publisher.json',
    ]) {
      if (!entries.containsKey(required)) {
        throw PluginSdkException('BUNDLE_ENTRY_MISSING', '插件压缩包缺少 $required');
      }
    }
    final artifactBytes = entries['plugin.gnplugin']!;
    final package = PluginPackage.fromArtifactJson(
      _text(artifactBytes, 'plugin.gnplugin'),
    );
    final publisherKey = await PublisherPublicKey.fromJson(
      _text(entries['publisher.json']!, 'publisher.json'),
    );
    final signature = PluginSignature.parse(
      _text(entries['plugin.sig.json']!, 'plugin.sig.json'),
    );
    if (signature.keyId != publisherKey.keyId) {
      throw const PluginSdkException('SIGNATURE_KEY_MISMATCH', '签名发布者与制品公钥不一致');
    }
    await signature.verify(package, publisherKey);
    return PluginBundle._(
      package: package,
      signature: signature,
      publisher: PublisherDescriptor.fromKey(publisherKey),
      artifactSha256: sha256Hex(artifactBytes),
    );
  }
}
