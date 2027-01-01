/// 外部声明式插件 SDK：规范化、确定性打包与制品解析/校验。
///
/// 本库只依赖 contracts，不引用运行时对象：声明式 flows/views 的深度校验
/// 由宿主侧装载器扩展 `PluginPackageBridge` 在安装、启用与运行时路径上完成。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

import '../contracts/host_version.dart';
import '../contracts/plugin_manifest.dart';
import '../contracts/plugin_primitives.dart';

const String kPluginArtifactFormat = 'gridnova.plugin';
const int kPluginArtifactVersion = 1;
const int kMaxPluginFileBytes = 2 * 1024 * 1024;
const int kMaxPluginArtifactBytes = 6 * 1024 * 1024;

class PluginSdkException implements Exception {
  const PluginSdkException(this.code, this.message);
  final String code;
  final String message;
  @override
  String toString() => 'PluginSdkException($code): $message';
}

String sha256Hex(List<int> bytes) => crypto.sha256.convert(bytes).toString();

/// 递归按键排序、去掉无意义空白，保证同一 JSON 语义得到同一字节串。
String canonicalJson(Object? value) {
  if (value == null) return 'null';
  if (value is String) return jsonEncode(value);
  if (value is bool) return value ? 'true' : 'false';
  if (value is int) return value.toString();
  if (value is double) {
    if (!value.isFinite) {
      throw const PluginSdkException('CANONICAL_JSON_INVALID', 'JSON 数值必须有限');
    }
    return jsonEncode(value);
  }
  if (value is List) return '[${value.map(canonicalJson).join(',')}]';
  if (value is Map) {
    final keys = value.keys.map((key) {
      if (key is! String) {
        throw const PluginSdkException(
          'CANONICAL_JSON_INVALID',
          'JSON 对象键必须为字符串',
        );
      }
      return key;
    }).toList()..sort();
    return '{${keys.map((key) => '${jsonEncode(key)}:${canonicalJson(value[key])}').join(',')}}';
  }
  throw PluginSdkException(
    'CANONICAL_JSON_INVALID',
    '不支持的值类型: ${value.runtimeType}',
  );
}

String _canonicalizeJsonSource(String source, String path) {
  try {
    return canonicalJson(
      decodeStrictJson(
        source,
        code: 'JSON_INVALID',
        message: '$path 不是有效 JSON',
        objectMessage: '$path 顶层必须为对象',
      ),
    );
  } on PluginContractException catch (error) {
    throw PluginSdkException(error.code, error.message);
  }
}

/// 不可变插件包。files 的值是规范化后的 UTF-8 JSON 文本。
class PluginPackage {
  PluginPackage._({
    required this.pluginId,
    required this.version,
    required this.hostRange,
    required Map<String, String> files,
    required this.digest,
  }) : files = Map.unmodifiable(files);

  final String pluginId;
  final String version;
  final String hostRange;
  final Map<String, String> files;
  final String digest;

  static Future<PluginPackage> fromDirectory(
    Directory directory, {
    String hostVersion = kHostProtocolVersion,
  }) async {
    if (FileSystemEntity.typeSync(directory.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      throw const PluginSdkException('SDK_DIRECTORY_INVALID', '插件目录不存在或为符号链接');
    }
    final manifestFile = _regularFile(directory, 'manifest.json');
    final manifestText = await manifestFile.readAsString();
    final ExternalPluginManifest manifest;
    try {
      manifest = ExternalPluginManifest.parse(
        _decodeObject(manifestText, 'manifest.json'),
      );
    } on PluginFailure catch (failure) {
      throw PluginSdkException(failure.code, failure.message);
    }
    final sources = <String, String>{
      'manifest.json': _canonicalizeJsonSource(manifestText, 'manifest.json'),
    };
    for (final entry in [manifest.flowsEntry, manifest.viewsEntry]) {
      if (sources.containsKey(entry)) {
        throw const PluginSdkException('SDK_ENTRY_CONFLICT', '入口文件不得与另一入口重叠');
      }
      final file = _regularFile(directory, entry);
      sources[entry] = _canonicalizeJsonSource(
        await file.readAsString(),
        entry,
      );
    }
    return _buildPackage(sources: sources, hostVersion: hostVersion);
  }

  /// 内存草稿校验：不写文件，仅将三份映射规范化并走与制品相同的验证。
  static PluginPackage fromSources({
    required Map<String, Object?> manifest,
    required Map<String, Object?> flows,
    required Map<String, Object?> views,
    String hostVersion = kHostProtocolVersion,
  }) {
    final manifestText = canonicalJson(manifest);
    final parsed = ExternalPluginManifest.parse(jsonDecode(manifestText));
    return _buildPackage(
      sources: {
        'manifest.json': manifestText,
        parsed.flowsEntry: canonicalJson(flows),
        parsed.viewsEntry: canonicalJson(views),
      },
      hostVersion: hostVersion,
    );
  }

  /// 打包期只做规范化、文件集合、清单与宿主兼容校验；声明式 flows/views
  /// 的深度校验不在这里，由宿主装载器（`PluginPackageBridge`）负责。
  static PluginPackage _buildPackage({
    required Map<String, String> sources,
    required String hostVersion,
  }) {
    final canonicalSources = Map<String, String>.unmodifiable(sources);
    final ExternalPluginManifest manifest;
    try {
      manifest = ExternalPluginManifest.parse(
        _decodeObject(canonicalSources['manifest.json']!, 'manifest.json'),
      );
      final expected = <String>{
        'manifest.json',
        manifest.flowsEntry,
        manifest.viewsEntry,
      };
      if (canonicalSources.keys.toSet().difference(expected).isNotEmpty ||
          expected.difference(canonicalSources.keys.toSet()).isNotEmpty) {
        throw const PluginSdkException(
          'SDK_FILES_INVALID',
          '包内文件须恰好为 manifest 与两个入口',
        );
      }
      if (!manifest.supportsHost(hostVersion)) {
        throw PluginFailure(
          'MANIFEST_HOST_INCOMPATIBLE',
          '插件要求宿主 ${manifest.hostRange}，当前 $hostVersion',
        );
      }
    } on PluginFailure catch (failure) {
      throw PluginSdkException(failure.code, failure.message);
    }
    final encoded = <String, Object?>{
      for (final entry in canonicalSources.entries)
        entry.key: base64Encode(utf8.encode(entry.value)),
    };
    final digest = sha256Hex(
      utf8.encode(
        canonicalJson({
          'format': kPluginArtifactFormat,
          'formatVersion': kPluginArtifactVersion,
          'files': encoded,
        }),
      ),
    );
    return PluginPackage._(
      pluginId: manifest.id,
      version: manifest.version,
      hostRange: manifest.hostRange,
      files: canonicalSources,
      digest: digest,
    );
  }

  /// 解析并校验制品；不接受非规范 JSON、额外文件、错误摘要或越界入口。
  static PluginPackage fromArtifactJson(String artifactSource) {
    if (artifactSource.length > kMaxPluginArtifactBytes) {
      throw const PluginSdkException('ARTIFACT_TOO_LARGE', '制品超过大小上限');
    }
    final Map<String, Object?> decoded;
    try {
      decoded = decodeStrictJson(
        artifactSource,
        code: 'ARTIFACT_JSON_INVALID',
        message: '制品不是有效 JSON',
        objectCode: 'ARTIFACT_INVALID',
        objectMessage: '制品顶层必须为对象',
      );
    } on PluginContractException catch (error) {
      throw PluginSdkException(error.code, error.message);
    }
    const allowed = {'format', 'formatVersion', 'digest', 'files'};
    if (onlyKeys(decoded, allowed).isNotEmpty ||
        decoded.length != allowed.length) {
      throw const PluginSdkException('ARTIFACT_INVALID', '制品字段不符合 v1');
    }
    if (decoded['format'] != kPluginArtifactFormat ||
        decoded['formatVersion'] != kPluginArtifactVersion) {
      throw const PluginSdkException(
        'ARTIFACT_VERSION_UNSUPPORTED',
        '不支持的制品格式或版本',
      );
    }
    final rawFiles = decoded['files'];
    if (rawFiles is! Map<String, dynamic> ||
        rawFiles.isEmpty ||
        rawFiles.length > 3) {
      throw const PluginSdkException(
        'ARTIFACT_FILES_INVALID',
        '制品 files 必须为 1..3 项对象',
      );
    }
    final sources = <String, String>{};
    for (final entry in rawFiles.entries) {
      if (!_safeEntryName(entry.key) || entry.value is! String) {
        throw const PluginSdkException('ARTIFACT_FILES_INVALID', '非法包内路径或编码');
      }
      final Uint8List bytes;
      try {
        bytes = base64Decode(entry.value as String);
      } on FormatException {
        throw PluginSdkException(
          'ARTIFACT_FILES_INVALID',
          '${entry.key} 不是有效 Base64',
        );
      }
      if (bytes.isEmpty || bytes.length > kMaxPluginFileBytes) {
        throw PluginSdkException(
          'ARTIFACT_FILES_INVALID',
          '${entry.key} 超过大小限制',
        );
      }
      final String text;
      try {
        text = utf8.decode(bytes);
      } on FormatException {
        throw PluginSdkException(
          'ARTIFACT_FILES_INVALID',
          '${entry.key} 不是有效 UTF-8',
        );
      }
      final canonicalText = _canonicalizeJsonSource(text, entry.key);
      if (canonicalText != text) {
        throw PluginSdkException(
          'ARTIFACT_NON_CANONICAL',
          '${entry.key} 不是规范 JSON',
        );
      }
      sources[entry.key] = text;
    }
    final suppliedDigest = decoded['digest'];
    if (suppliedDigest is! String || !isValidSha256Hex(suppliedDigest)) {
      throw const PluginSdkException('ARTIFACT_DIGEST_INVALID', '制品摘要格式无效');
    }
    final expectedDigest = _canonicalDigest(rawFiles);
    if (suppliedDigest != expectedDigest) {
      throw const PluginSdkException('ARTIFACT_DIGEST_MISMATCH', '制品内容与摘要不一致');
    }
    final package = _buildPackage(
      sources: sources,
      hostVersion: kHostProtocolVersion,
    );
    if (package.digest != expectedDigest) {
      throw const PluginSdkException(
        'ARTIFACT_DIGEST_MISMATCH',
        '制品摘要与重新计算结果不一致',
      );
    }
    return package;
  }

  String toJson() => canonicalJson({
    'format': kPluginArtifactFormat,
    'formatVersion': kPluginArtifactVersion,
    'digest': digest,
    'files': {
      for (final entry in files.entries)
        entry.key: base64Encode(utf8.encode(entry.value)),
    },
  });

  Uint8List get bytes => Uint8List.fromList(utf8.encode(toJson()));
}

String _canonicalDigest(Map<String, dynamic> rawFiles) => sha256Hex(
  utf8.encode(
    canonicalJson({
      'format': kPluginArtifactFormat,
      'formatVersion': kPluginArtifactVersion,
      'files': rawFiles,
    }),
  ),
);

Map<String, dynamic> _decodeObject(String source, String path) {
  try {
    return decodeStrictJson(
      source,
      code: 'JSON_INVALID',
      message: '$path 不是有效 JSON',
      objectMessage: '$path 顶层必须为对象',
    );
  } on PluginContractException catch (error) {
    throw PluginSdkException(error.code, error.message);
  }
}

/// 入口/制品文件名的安全判定：直接委托契约层原语。
///
/// 连续点段（`a..b.json`）的拒绝已并入
/// `lib/plugins/contracts/plugin_primitives.dart` 的
/// `isValidPluginEntryName`，这里不再另写 `!contains('..')`，避免清单侧
/// 与 SDK 侧对同一份输入给出不同结论。
bool _safeEntryName(String name) => isValidPluginEntryName(name);

File _regularFile(Directory directory, String name) {
  if (!_safeEntryName(name)) {
    throw PluginSdkException('SDK_ENTRY_INVALID', '非法入口名: $name');
  }
  final path = '${directory.path}${Platform.pathSeparator}$name';
  if (FileSystemEntity.typeSync(path, followLinks: false) !=
      FileSystemEntityType.file) {
    throw PluginSdkException('SDK_FILE_MISSING', '缺少普通文件: $name');
  }
  return File(path);
}
