/// P1 宿主能力代理：权限检查、会话隔离、脱敏轨迹。
library;

import 'plugin_manifest.dart';

/// 传输层只看到宿主生成的不透明会话键，不向插件暴露 Cookie。
class TransportRequest {
  const TransportRequest({
    required this.method,
    required this.url,
    required this.jsonBody,
    required this.sessionKey,
  });

  final String method;
  final Uri url;
  final Map<String, Object?>? jsonBody;
  final String sessionKey;
}

class TransportResponse {
  const TransportResponse({required this.status, required this.body});
  final int status;
  final String body;
}

/// 真实实现将由受控网络会话或已授权的浏览器读取器提供；探针注入合成站点。
abstract interface class NetworkTransport {
  Future<TransportResponse> send(TransportRequest request);
}

class HostBroker {
  HostBroker({
    required NetworkTransport transport,
    required Map<String, PluginGrant> grants,
  }) : _transport = transport,
       _grants = Map.unmodifiable(grants);

  final NetworkTransport _transport;
  final Map<String, PluginGrant> _grants;
  final List<Map<String, Object?>> _trace = [];

  List<Map<String, Object?>> get trace => List.unmodifiable(_trace);

  void record(String type, Map<String, Object?> fields) {
    _trace.add(Map.unmodifiable({'type': type, ...fields}));
  }

  Future<TransportResponse> request({
    required String pluginId,
    required PluginCapability capability,
    required String method,
    required Uri url,
    Map<String, Object?>? jsonBody,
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
        (method == 'GET' && jsonBody != null)) {
      throw const PluginFailure('BROKER_REQUEST_INVALID', '代理请求方法或请求体无效');
    }
    return _transport.send(
      TransportRequest(
        method: method,
        url: url,
        jsonBody: jsonBody,
        sessionKey: '$pluginId#session',
      ),
    );
  }
}
