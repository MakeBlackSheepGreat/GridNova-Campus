/// P1 宿主能力代理：权限检查、会话隔离、脱敏轨迹。
library;

import 'dart:async';
import 'dart:typed_data';

import 'pdf_text.dart';
import '../contracts/plugin_manifest.dart';
import 'plugin_storage.dart';

/// 传输层只看到宿主生成的不透明会话键，不向插件暴露 Cookie。
class TransportRequest {
  const TransportRequest({
    required this.method,
    required this.url,
    required this.jsonBody,
    required this.sessionKey,
    this.formBody,
    this.headers = const {},
    this.redirectMethodPolicy = 'browser',
    this.approvedOrigins,
    this.maxBytes,
    this.followRedirects = true,
  });

  final String method;
  final Uri url;
  final Map<String, Object?>? jsonBody;
  final String sessionKey;

  /// 宿主编码为 application/x-www-form-urlencoded；与 [jsonBody] 互斥。
  final Map<String, String>? formBody;

  /// 受控附加请求头（不含 Cookie/Host/Content-Length 等宿主保留头）。
  final Map<String, String> headers;

  /// 301/302 的 POST 处理策略：
  /// - `browser`（默认）按浏览器语义改为 GET 并清空请求体；
  /// - `strict` 对齐 v5.1.1，只有 303 改 GET，301/302 保留方法与请求体。
  final String redirectMethodPolicy;

  /// 本次请求所属能力已批准的精确 HTTPS 源；传输层逐跳复核。
  ///
  /// `null` 只用于宿主内部直接构造的合成传输请求；经 [HostBroker] 发出的请求
  /// 总会带上当前能力的批准源，空集合表示没有可用源。
  final Set<String>? approvedOrigins;

  /// 本次请求的响应体字节上限；null 表示沿用传输层实例上限。
  final int? maxBytes;

  /// 是否跟随 3xx；false 表示把 3xx 原样回给调用方（例如登录跳转要先被识别）。
  final bool followRedirects;
}

class TransportResponse {
  const TransportResponse({
    required this.status,
    required this.body,
    this.bodyBytes,
    this.headers = const {},
    this.finalUri,
  });
  final int status;
  final String body;

  /// 原始响应字节（用于验证码图片等二进制资源；文本接口可继续只设置 body）。
  final Uint8List? bodyBytes;

  /// 宿主清洗后的响应头（不得包含 Set-Cookie 等会话秘密）。
  final Map<String, String> headers;
  final Uri? finalUri;
}

/// 真实实现将由受控网络会话或已授权的浏览器读取器提供；探针注入合成站点。
abstract interface class NetworkTransport {
  Future<TransportResponse> send(TransportRequest request);
}

/// 宿主数据写桥：向声明式流程提供受控的宿主数据写入（例如日历事件）。
///
/// 具体实现由宿主注入；插件需在清单中声明 `data.write` 并由用户批准。
abstract interface class HostCalendarBridge {
  Future<Map<String, Object?>> addEvent(Map<String, Object?> args);
  Future<Map<String, Object?>> updateEvent(Map<String, Object?> args);
  Future<bool> removeEvent(String id);
}

/// 宿主进程内插件认证会话桥：只保存脱敏标识与时间，不落盘。
abstract interface class HostSessionBridge {
  Map<String, Object?> fieldsFor(String pluginId);
  FutureOr<Map<String, Object?>> activate(String pluginId, String identifier);
  FutureOr<Map<String, Object?>> verify(String pluginId);
  Future<Map<String, Object?>> logout(String pluginId);
}

class HostBroker {
  HostBroker({
    required NetworkTransport transport,
    required Map<String, PluginGrant> grants,
    PluginStorage? storage,
    HostCalendarBridge? calendar,
    HostSessionBridge? session,
    PdfTextExtractor? pdfText,
  }) : _transport = transport,
       _grants = Map.unmodifiable(grants),
       _storage = storage,
       _calendar = calendar,
       _session = session,
       _pdfText = pdfText ?? const PdfiumPdfTextExtractor();

  final NetworkTransport _transport;
  final Map<String, PluginGrant> _grants;
  final PluginStorage? _storage;
  final HostCalendarBridge? _calendar;
  final HostSessionBridge? _session;
  final PdfTextExtractor _pdfText;
  final List<Map<String, Object?>> _trace = [];

  List<Map<String, Object?>> get trace => List.unmodifiable(_trace);

  void record(String type, Map<String, Object?> fields) {
    _trace.add(Map.unmodifiable({'type': type, ...fields}));
  }

  void _checkStorage(String pluginId) {
    final grant = _grants[pluginId];
    if (grant == null ||
        !grant.capabilities.contains(PluginCapability.storagePlugin)) {
      record('denied', {'code': 'PERMISSION_DENIED'});
      throw const PluginFailure('PERMISSION_DENIED', '插件未获 storage.plugin 授权');
    }
    if (_storage == null) {
      throw const PluginFailure('STORAGE_UNAVAILABLE', '宿主未提供插件存储');
    }
  }

  static final RegExp _storageKey = RegExp(r'^[a-zA-Z][a-zA-Z0-9_.-]{0,63}$');

  Future<Object?> storageRead(String pluginId, String key) async {
    _checkStorage(pluginId);
    if (!_storageKey.hasMatch(key)) {
      throw const PluginFailure('STORAGE_KEY_INVALID', '存储键格式无效');
    }
    final value = await _storage!.read(pluginId, key);
    record('storage_read', {'name': key, 'found': value != null});
    return value;
  }

  Future<void> storageWrite(String pluginId, String key, Object? value) async {
    _checkStorage(pluginId);
    if (!_storageKey.hasMatch(key)) {
      throw const PluginFailure('STORAGE_KEY_INVALID', '存储键格式无效');
    }
    await _storage!.write(pluginId, key, value);
    record('storage_write', {'name': key});
  }

  Future<void> storageRemove(String pluginId, String key) async {
    _checkStorage(pluginId);
    if (!_storageKey.hasMatch(key)) {
      throw const PluginFailure('STORAGE_KEY_INVALID', '存储键格式无效');
    }
    await _storage!.remove(pluginId, key);
    record('storage_remove', {'name': key});
  }

  void _checkDataWrite(String pluginId) {
    final grant = _grants[pluginId];
    if (grant == null ||
        !grant.capabilities.contains(PluginCapability.dataWrite)) {
      record('denied', {'code': 'PERMISSION_DENIED'});
      throw const PluginFailure('PERMISSION_DENIED', '插件未获 data.write 授权');
    }
    if (_calendar == null) {
      throw const PluginFailure('HOST_DATA_UNAVAILABLE', '宿主未提供日历写入能力');
    }
  }

  Future<Map<String, Object?>> addCalendarEvent(
    String pluginId,
    Map<String, Object?> args,
  ) async {
    _checkDataWrite(pluginId);
    final result = await _calendar!.addEvent(args);
    record('calendar_add_event', {'ok': result['ok'] == true});
    return result;
  }

  Future<Map<String, Object?>> updateCalendarEvent(
    String pluginId,
    Map<String, Object?> args,
  ) async {
    _checkDataWrite(pluginId);
    final result = await _calendar!.updateEvent(args);
    record('calendar_update_event', {
      'ok': result['ok'] == true,
      if (result['error'] != null) 'error': result['error'],
    });
    return result;
  }

  Future<bool> removeCalendarEvent(String pluginId, String id) async {
    _checkDataWrite(pluginId);
    final ok = await _calendar!.removeEvent(id);
    record('calendar_remove_event', {'ok': ok});
    return ok;
  }

  /// 宿主解析插件提交的 PDF 字节并返回分页文本。
  ///
  /// 不新增权限槽：解析只在宿主进程内进行，不触网、不读宿主数据；输入字节上限与
  /// 页数、字符预算由宿主固定，插件无法放宽。轨迹只记录计数，不记录文本内容。
  Future<PdfTextResult> extractPdfText({
    required String pluginId,
    required Uint8List bytes,
    required int maxPages,
    required int maxChars,
  }) async {
    if (bytes.isEmpty) {
      record('denied', {'code': 'PDF_INPUT_INVALID'});
      throw const PluginFailure('PDF_INPUT_INVALID', 'PDF 输入为空');
    }
    if (bytes.length > kPluginBinaryPayloadLimitBytes) {
      record('denied', {'code': 'PDF_INPUT_TOO_LARGE'});
      throw const PluginFailure('PDF_INPUT_TOO_LARGE', 'PDF 输入超过宿主体积上限');
    }
    final result = await _pdfText.extract(
      bytes,
      maxPages: maxPages,
      maxChars: maxChars,
    );
    record('pdf_text', {
      'plugin': pluginId,
      'pageCount': result.pageCount,
      'pages': result.pages.length,
      'chars': result.chars,
      'truncated': result.truncated,
    });
    return result;
  }

  void _checkSession(String pluginId) {
    final grant = _grants[pluginId];
    if (grant == null ||
        (!grant.capabilities.contains(PluginCapability.networkRequest) &&
            !grant.capabilities.contains(PluginCapability.browserSession))) {
      record('denied', {'code': 'PERMISSION_DENIED'});
      throw const PluginFailure('PERMISSION_DENIED', '插件未获会话授权');
    }
    if (_session == null) {
      throw const PluginFailure('HOST_SESSION_UNAVAILABLE', '宿主未提供会话能力');
    }
  }

  Future<Map<String, Object?>> activateSession(
    String pluginId,
    String identifier,
  ) async {
    _checkSession(pluginId);
    final fields = await _session!.activate(pluginId, identifier);
    if (fields['authState'] != 'signedIn') {
      throw const PluginFailure('SESSION_PERSIST_FAILED', '会话状态保存失败，请重新登录');
    }
    record('session_activate', {
      'authState': fields['authState'],
      'authPhoneMasked': fields['authPhoneMasked'],
    });
    return fields;
  }

  Future<Map<String, Object?>> verifySession(String pluginId) async {
    _checkSession(pluginId);
    final fields = await _session!.verify(pluginId);
    if (fields['authState'] != 'signedIn') {
      throw const PluginFailure(
        'SESSION_VERIFY_FAILED',
        '会话已过期或未处于待验证状态，请重新登录',
      );
    }
    record('session_verify', {
      'authState': fields['authState'],
      'authPhoneMasked': fields['authPhoneMasked'],
    });
    return fields;
  }

  Future<Map<String, Object?>> logoutSession(String pluginId) async {
    _checkSession(pluginId);
    final fields = await _session!.logout(pluginId);
    record('session_logout', {'authState': fields['authState']});
    return fields;
  }

  static const _blockedHeaders = {
    'host',
    'content-length',
    'connection',
    'transfer-encoding',
    'upgrade',
    'cookie',
    'set-cookie',
    'proxy-authorization',
    'proxy-connection',
    'te',
  };

  Future<TransportResponse> request({
    required String pluginId,
    required PluginCapability capability,
    required String method,
    required Uri url,
    Map<String, Object?>? jsonBody,
    Map<String, String>? formBody,
    Map<String, String> headers = const {},
    String redirectMethodPolicy = 'browser',
    int? maxBytes,
    bool followRedirects = true,
  }) async {
    final String origin;
    try {
      origin = originOf(url);
    } on PluginFailure catch (failure) {
      record('denied', {'code': failure.code});
      rethrow;
    }
    final grant = _grants[pluginId];
    if (grant == null || !grant.capabilities.contains(capability)) {
      record('denied', {'code': 'PERMISSION_DENIED'});
      throw PluginFailure(
        'PERMISSION_DENIED',
        '插件未获 ${capability.wireName} 授权',
      );
    }
    if (!grant.allows(capability, origin)) {
      record('denied', {'code': 'PERMISSION_ORIGIN_DENIED'});
      throw const PluginFailure('PERMISSION_ORIGIN_DENIED', '目标源不在已授权范围');
    }
    if (!const {'GET', 'POST'}.contains(method) ||
        (method == 'GET' && (jsonBody != null || formBody != null)) ||
        (jsonBody != null && formBody != null) ||
        !const {'browser', 'strict'}.contains(redirectMethodPolicy)) {
      throw const PluginFailure('BROKER_REQUEST_INVALID', '代理请求方法或请求体无效');
    }
    if (maxBytes != null && maxBytes <= 0) {
      throw const PluginFailure('BROKER_REQUEST_INVALID', '响应体上限须为正整数');
    }
    for (final entry in headers.entries) {
      final name = entry.key.toLowerCase();
      if (name.isEmpty ||
          name.length > 64 ||
          _blockedHeaders.contains(name) ||
          entry.key.contains('\r') ||
          entry.key.contains('\n') ||
          entry.value.contains('\r') ||
          entry.value.contains('\n') ||
          entry.value.length > 2048) {
        throw const PluginFailure('BROKER_HEADER_INVALID', '代理请求头不在白名单或含非法字符');
      }
    }
    return _transport.send(
      TransportRequest(
        method: method,
        url: url,
        jsonBody: jsonBody,
        formBody: formBody,
        headers: Map.unmodifiable(headers),
        sessionKey: '$pluginId#session',
        redirectMethodPolicy: redirectMethodPolicy,
        maxBytes: maxBytes,
        followRedirects: followRedirects,
        approvedOrigins: Set.unmodifiable(
          grant.origins[capability] ?? const <String>{},
        ),
      ),
    );
  }
}
