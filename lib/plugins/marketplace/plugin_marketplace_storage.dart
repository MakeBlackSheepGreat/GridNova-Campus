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
    // 契约层原语判定失败时抛 PluginContractException，这里只做一行异常适配。
    return decodeStrictJson(source, code: code, message: '市场登记文件不是有效对象');
  } on PluginContractException catch (error) {
    throw MarketException(error.code, error.message);
  }
}

void _validateId(String id) {
  if (!isValidPluginId(id)) {
    throw const MarketException('MARKET_ID_INVALID', '插件 id 无效');
  }
}
