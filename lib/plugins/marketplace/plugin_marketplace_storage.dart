part of 'plugin_marketplace.dart';

class _StoredPackage {
  const _StoredPackage(
    this.package,
    this.signature,
    this.publisher, {
    this.manifest,
  });
  final PluginPackage package;
  final PluginSignature signature;
  final PublisherPublicKey publisher;
  final ExternalPluginManifest? manifest;
}

Future<String> _readBoundedText(
  File file,
  int maxBytes,
  String code,
  String message,
) async {
  if (!await file.exists()) throw MarketException(code, '市场数据文件缺失');
  final bytes = <int>[];
  await for (final chunk in file.openRead()) {
    if (bytes.length + chunk.length > maxBytes) {
      throw MarketException(code, message);
    }
    bytes.addAll(chunk);
  }
  try {
    return utf8.decode(bytes);
  } on FormatException {
    throw MarketException(code, '市场数据文件不是有效 UTF-8');
  }
}

Map<String, dynamic> _decodeObject(String source, String code) {
  try {
    final Object? value = jsonDecode(source);
    if (value is Map<String, dynamic>) return value;
  } on FormatException {
    // 统一转换为稳定市场错误码。
  }
  throw MarketException(code, '市场登记文件不是有效对象');
}

void _validateId(String id) {
  if (!RegExp(r'^[a-z][a-z0-9-]*(\.[a-z0-9][a-z0-9-]*){2,}$').hasMatch(id)) {
    throw const MarketException('MARKET_ID_INVALID', '插件 id 无效');
  }
}
