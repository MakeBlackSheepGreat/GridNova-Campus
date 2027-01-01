/// 插件契约层原语：标识/路径/摘要/指纹的判定常量，以及严格 JSON 解码与
/// 键集白名单。
///
/// 这些规则原先在各层（contracts / sdk / marketplace / runtime）逐处手写，
/// 逐字相同的副本开始漂移。这里收一份判定原语与常量表：判定通过与否与
/// 改造前逐字等价，调用层只保留一行异常适配，对外错误码与文案不变。
library;

import 'dart:convert';

// ---------------------------------------------------------------------------
// 常量表
// ---------------------------------------------------------------------------

/// 插件 id：小写字母开头、至少三段、段间以 `.` 分隔，段内允许小写字母、
/// 数字与连字符。
final RegExp kPluginIdPattern = RegExp(
  r'^[a-z][a-z0-9-]*(\.[a-z0-9][a-z0-9-]*){2,}$',
);

/// 包内入口名的形态约束：小写字母或数字开头，主体允许小写字母、数字、`.`、
/// `_`、`-`，后缀固定为 `.json`。
///
/// 形态之外还有一条「不得含连续点段」的约束，见 [isValidPluginEntryName]。
final RegExp kPluginEntryNamePattern = RegExp(r'^[a-z0-9][a-z0-9._-]*\.json$');

/// 小写十六进制 SHA-256 摘要（64 位）。
final RegExp kSha256HexPattern = RegExp(r'^[0-9a-f]{64}$');

/// 发布会话指纹：`sha256:<64 位小写十六进制>`。
final RegExp kSessionFingerprintPattern = RegExp(r'^sha256:[0-9a-f]{64}$');

/// 发布者密钥 id：`ed25519:<16 位小写十六进制>`。
final RegExp kPublisherKeyIdPattern = RegExp(r'^ed25519:[0-9a-f]{16}$');

/// 包内相对路径的长度上限（字符数）。
const int kPluginRelativePathMaxLength = 256;

// ---------------------------------------------------------------------------
// 判定原语
// ---------------------------------------------------------------------------

/// 是否为合法插件 id。
bool isValidPluginId(String id) => kPluginIdPattern.hasMatch(id);

/// 是否为合法包内入口名。
///
/// 判定 = [kPluginEntryNamePattern] 的形态约束 + 拒绝连续点段（`a..b.json`）。
/// 连续点会与路径段的 `..` 语义混淆，清单侧（`ExternalPluginManifest`）
/// 与 SDK 侧（`PluginPackage` 制品文件表）都走这一个判定：先前清单侧只
/// 走形态正则、SDK 侧另手写 `!contains('..')`，同一份输入两边结论不一致，
/// 现在统一到本原语。两侧仍各自抛自己的错误码与文案，接受集除连续点段
/// 外不变。
bool isValidPluginEntryName(String name) =>
    kPluginEntryNamePattern.hasMatch(name) && !name.contains('..');

/// 是否为 64 位小写十六进制摘要。
bool isValidSha256Hex(Object? value) =>
    value is String && kSha256HexPattern.hasMatch(value);

/// 是否为合法发布会话指纹。
bool isValidSessionFingerprint(Object? value) =>
    value is String && kSessionFingerprintPattern.hasMatch(value);

/// 是否为合法发布者密钥 id。
bool isValidPublisherKeyId(Object? value) =>
    value is String && kPublisherKeyIdPattern.hasMatch(value);

/// 包内相对路径的基础形态检查：非空文本且不超过长度上限。
///
/// 通过时返回原文本，失败返回 null，由调用层抛自己的路径错误码。
String? boundedRelativePath(Object? raw) {
  if (raw is! String ||
      raw.isEmpty ||
      raw.length > kPluginRelativePathMaxLength) {
    return null;
  }
  return raw;
}

/// 包内路径是否含绝对路径起始斜杠、反斜杠或盘符/协议冒号。
bool hasAbsoluteOrSeparatorMarker(String path) =>
    path.startsWith('/') || path.contains('\\') || path.contains(':');

/// 分段中是否出现空段、`.` 或 `..`。
bool hasDotSegment(List<String> segments) => segments.any(
  (segment) => segment.isEmpty || segment == '.' || segment == '..',
);

// ---------------------------------------------------------------------------
// 严格 JSON 解码与键集白名单
// ---------------------------------------------------------------------------

/// 契约层解码异常。
///
/// 原语只区分「JSON 语法错误」与「顶层不是对象」两种失败，具体错误码与文案
/// 由调用层给出；调用层用一行 `on PluginContractException` 翻成自己既有的异常
/// 类型，保持对外错误码与文案逐字不变。
class PluginContractException implements Exception {
  const PluginContractException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'PluginContractException($code): $message';
}

/// 严格 JSON 解码：JSON 语法错误或顶层不是对象时一律抛
/// [PluginContractException]。
///
/// [code] 与 [message] 用于语法错误；[objectCode] 与 [objectMessage] 用于
/// 顶层不是对象的情况，未给出时沿用语法错误的错误码与文案。
Map<String, Object?> decodeStrictJson(
  String source, {
  required String code,
  required String message,
  String? objectCode,
  String? objectMessage,
}) {
  final Object? value;
  try {
    value = jsonDecode(source);
  } on FormatException {
    throw PluginContractException(code, message);
  }
  if (value is! Map<String, Object?>) {
    throw PluginContractException(objectCode ?? code, objectMessage ?? message);
  }
  return value;
}

/// 键集白名单：返回 [json] 中不在 [allowed] 内的键，保持原始出现顺序。
///
/// 调用层据此抛自己既有的「含未知字段」错误，不再各写一份过滤逻辑。
List<String> onlyKeys(Map<String, Object?> json, Set<String> allowed) =>
    <String>[
      for (final key in json.keys)
        if (!allowed.contains(key)) key,
    ];
