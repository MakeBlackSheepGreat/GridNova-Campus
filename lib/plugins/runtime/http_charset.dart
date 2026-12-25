/// 宿主 HTTP 响应的字符集识别与解码。
///
/// Unicode 走 `dart:convert`，GBK / GB18030 / Big5 走纯 Dart 中文编解码器；
/// 严格解码失败后按同字符集宽松解码并标记 `lossy`，不返回未标记的乱码。
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:chinese_codec/chinese_codec.dart' as chinese;

/// meta 嗅探窗口：只读响应前 4 KiB，与 v5.1.1 一致。
const int kCharsetSniffBytes = 4096;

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

String _canonicalCharset(String normalized) =>
    normalized == 'utf8' ? 'utf-8' : normalized;

String _decodeWithCharset(
  Uint8List bytes,
  String charset, {
  required bool lenient,
}) {
  switch (charset) {
    case 'gbk':
    case 'gb2312':
    case 'cp936':
    case 'ms936':
      return (lenient
              ? const chinese.GbkCodec(allowInvalid: true)
              : chinese.gbk)
          .decode(bytes);
    case 'gb18030':
      return (lenient
              ? const chinese.Gb18030Codec(allowInvalid: true)
              : chinese.gb18030)
          .decode(bytes);
    case 'big5':
    case 'cp950':
      return (lenient
              ? const chinese.Big5Codec(allowInvalid: true)
              : chinese.big5)
          .decode(bytes);
    case 'big5hk':
    case 'big5hkscs':
    case 'hkscs':
      return (lenient
              ? const chinese.Big5HkscsCodec(allowInvalid: true)
              : chinese.big5hkscs)
          .decode(bytes);
    default:
      return utf8.decode(bytes, allowMalformed: lenient);
  }
}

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
  try {
    return HttpDecodedBody(
      text: _decodeWithCharset(bytes, normalized, lenient: false),
      charset: _canonicalCharset(normalized),
      lossy: false,
    );
  } on FormatException {
    return HttpDecodedBody(
      text: _decodeWithCharset(bytes, normalized, lenient: true),
      charset: _canonicalCharset(normalized),
      lossy: true,
    );
  }
}
