/// 宿主 HTTP 响应的字符集识别与解码。
///
/// 只依赖 `dart:convert`：UTF-8 走标准解码，GBK/Big5 等编码在宿主未内置解码器时
/// 明确报 `GBK_ENGINE_UNAVAILABLE`，不做静默乱码；其余未知编码回退 UTF-8 宽松解码。
library;

import 'dart:convert';
import 'dart:typed_data';

import 'plugin_manifest.dart';

/// meta 嗅探窗口：只读响应前 4 KiB，与 v5.1.1 一致。
const int kCharsetSniffBytes = 4096;

const Set<String> _gbkCharsets = {
  'gbk',
  'gb2312',
  'gb18030',
  'cp936',
  'ms936',
  'big5',
  'big5hk',
  'cp950',
};

/// 从 `Content-Type` 头提取字符集，已归一为小写。
String? charsetFromContentType(String? contentType) {
  if (contentType == null || contentType.isEmpty) return null;
  final match = RegExp(
    r'''charset\s*=\s*["']?\s*([A-Za-z0-9._-]+)''',
    caseSensitive: false,
  ).firstMatch(contentType);
  final value = match?.group(1)?.trim().toLowerCase();
  return (value == null || value.isEmpty) ? null : value;
}

/// 从 HTML 前 4 KiB 的 `<meta>` 声明提取字符集。
///
/// 支持 `<meta charset="gbk">` 与 `<meta http-equiv="Content-Type"
/// content="text/html; charset=gbk">` 两种写法。
String? charsetFromHtmlMeta(Uint8List bytes) {
  if (bytes.isEmpty) return null;
  final end = bytes.length > kCharsetSniffBytes
      ? kCharsetSniffBytes
      : bytes.length;
  final head = latin1.decode(bytes.sublist(0, end), allowInvalid: true);
  final direct = RegExp(
    r'''<meta[^>]+charset\s*=\s*["']?\s*([A-Za-z0-9._-]+)''',
    caseSensitive: false,
  ).firstMatch(head);
  if (direct != null) {
    final value = direct.group(1)?.trim().toLowerCase();
    if (value != null && value.isNotEmpty) return value;
  }
  final httpEquiv = RegExp(
    r'''<meta[^>]+http-equiv\s*=\s*["']?content-type["']?'''
    r'''[^>]*content\s*=\s*["'][^"']*charset\s*=\s*([A-Za-z0-9._-]+)''',
    caseSensitive: false,
  ).firstMatch(head);
  final value = httpEquiv?.group(1)?.trim().toLowerCase();
  return (value == null || value.isEmpty) ? null : value;
}

class HttpDecodedBody {
  const HttpDecodedBody({
    required this.text,
    required this.charset,
    required this.lossy,
  });

  final String text;
  final String charset;

  /// 严格解码失败后用替换字符宽松解码。
  final bool lossy;
}

String _normalizeCharset(String charset) =>
    charset.toLowerCase().replaceAll('-', '').replaceAll('_', '');

/// 解码响应体：头优先、其次前 4 KiB meta、最后按 UTF-8。
HttpDecodedBody decodeHttpBody(
  Uint8List bytes, {
  String? contentType,
  bool sniffMeta = true,
}) {
  final declared =
      charsetFromContentType(contentType) ??
      (sniffMeta ? charsetFromHtmlMeta(bytes) : null) ??
      'utf-8';
  final normalized = _normalizeCharset(declared);
  if (_gbkCharsets.contains(normalized)) {
    throw PluginFailure(
      'GBK_ENGINE_UNAVAILABLE',
      '当前宿主未内置 $declared 解码器，无法按声明字符集解码响应',
    );
  }
  try {
    return HttpDecodedBody(
      text: utf8.decode(bytes),
      charset: normalized == 'utf8' || normalized == 'utf-8'
          ? 'utf-8'
          : normalized,
      lossy: false,
    );
  } on FormatException {
    return HttpDecodedBody(
      text: utf8.decode(bytes, allowMalformed: true),
      charset: normalized,
      lossy: true,
    );
  }
}
