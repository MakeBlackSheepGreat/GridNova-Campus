/// P8 受控 CDP 客户端：仅回环调试端点、请求超时、响应大小上限与事件流。
///
/// 当前用于宿主侧诊断/探针桥，不直接暴露给插件或模型；生产浏览器工具仍需
/// P8 原生 ArkWeb 桥接与 release 调试端口关闭验证。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

class CdpException implements Exception {
  const CdpException(this.code, this.message);
  final String code;
  final String message;
  @override
  String toString() => 'CdpException($code): $message';
}

class CdpEvent {
  const CdpEvent({required this.method, required this.params});
  final String method;
  final Map<String, Object?> params;
}

class _PendingRequest {
  _PendingRequest(this.method, this.completer, this.timer);
  final String method;
  final Completer<Map<String, Object?>> completer;
  final Timer timer;
}

class CdpClient {
  CdpClient._(this._socket, this._maxMessageBytes, this._requestTimeout) {
    _subscription = _socket.listen(
      _onMessage,
      onDone: _onClosed,
      onError: (_) => _failAll('CDP_CONNECTION_ERROR'),
    );
  }

  final WebSocket _socket;
  final int _maxMessageBytes;
  final Duration _requestTimeout;
  late final StreamSubscription<dynamic> _subscription;
  final Map<int, _PendingRequest> _pending = {};
  final StreamController<CdpEvent> _events =
      StreamController<CdpEvent>.broadcast();
  int _nextId = 1;
  bool _closed = false;

  Stream<CdpEvent> get events => _events.stream;
  bool get isClosed => _closed;

  static Future<CdpClient> connect(
    Uri endpoint, {
    Duration connectTimeout = const Duration(seconds: 8),
    Duration requestTimeout = const Duration(seconds: 12),
    int maxMessageBytes = 512 * 1024,
  }) async {
    if (endpoint.scheme != 'ws' ||
        endpoint.userInfo.isNotEmpty ||
        endpoint.hasQuery ||
        endpoint.hasFragment) {
      throw const CdpException(
        'CDP_ENDPOINT_INVALID',
        'CDP 仅接受无凭据/查询/片段的 ws:// 回环地址',
      );
    }
    final host = endpoint.host.toLowerCase();
    if (host != '127.0.0.1' && host != 'localhost' && host != '::1') {
      throw const CdpException('CDP_ENDPOINT_NOT_LOOPBACK', 'CDP 调试端点必须绑定回环主机');
    }
    if (maxMessageBytes < 1024 || requestTimeout <= Duration.zero) {
      throw const CdpException('CDP_LIMIT_INVALID', 'CDP 大小或超时限制无效');
    }
    final WebSocket socket;
    try {
      socket = await WebSocket.connect(
        endpoint.toString(),
      ).timeout(connectTimeout);
    } on TimeoutException {
      throw const CdpException('CDP_CONNECT_TIMEOUT', '连接本地调试端点超时');
    } catch (_) {
      throw const CdpException('CDP_CONNECT_FAILED', '无法连接本地调试端点');
    }
    return CdpClient._(socket, maxMessageBytes, requestTimeout);
  }

  Future<Map<String, Object?>> send(
    String method, [
    Map<String, Object?> params = const {},
    Duration? timeout,
  ]) {
    if (_closed) {
      return Future.error(const CdpException('CDP_CLOSED', 'CDP 客户端已关闭'));
    }
    if (!RegExp(r'^[A-Za-z]+\.[A-Za-z0-9]+$').hasMatch(method)) {
      return Future.error(
        const CdpException('CDP_METHOD_INVALID', 'CDP 方法名无效'),
      );
    }
    final id = _nextId++;
    final completer = Completer<Map<String, Object?>>();
    final effectiveTimeout = timeout ?? _requestTimeout;
    final timer = Timer(effectiveTimeout, () {
      _pending.remove(id);
      if (!completer.isCompleted) {
        completer.completeError(
          CdpException('CDP_TIMEOUT', 'CDP 请求超时: $method'),
        );
      }
    });
    _pending[id] = _PendingRequest(method, completer, timer);
    try {
      _socket.add(jsonEncode({'id': id, 'method': method, 'params': params}));
    } catch (_) {
      timer.cancel();
      _pending.remove(id);
      return Future.error(const CdpException('CDP_CLOSED', 'CDP 发送失败'));
    }
    return completer.future;
  }

  void _onMessage(dynamic raw) {
    final length = raw is String
        ? utf8.encode(raw).length
        : raw is List<int>
        ? raw.length
        : _maxMessageBytes + 1;
    if (length > _maxMessageBytes) {
      _failAll('CDP_RESPONSE_TOO_LARGE');
      unawaited(_socket.close(WebSocketStatus.messageTooBig));
      return;
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(raw is String ? raw : utf8.decode(raw as List<int>));
    } catch (_) {
      _failAll('CDP_MESSAGE_INVALID');
      unawaited(_socket.close(WebSocketStatus.protocolError));
      return;
    }
    if (decoded is! Map<String, dynamic>) {
      _failAll('CDP_MESSAGE_INVALID');
      return;
    }
    if (decoded.containsKey('id')) {
      final id = decoded['id'];
      if (id is! int) return;
      final pending = _pending.remove(id);
      if (pending == null) return;
      pending.timer.cancel();
      final error = decoded['error'];
      if (error is Map) {
        final code = error['code'];
        final message = error['message'];
        pending.completer.completeError(
          CdpException(
            'CDP_PROTOCOL_${code is int ? code.toString() : 'ERROR'}',
            message is String && message.length <= 300 ? message : 'CDP 返回协议错误',
          ),
        );
      } else {
        final result = decoded['result'];
        pending.completer.complete(
          result is Map ? result.cast<String, Object?>() : <String, Object?>{},
        );
      }
      return;
    }
    final method = decoded['method'];
    final params = decoded['params'];
    if (method is String && params is Map && !_events.isClosed) {
      _events.add(
        CdpEvent(method: method, params: params.cast<String, Object?>()),
      );
    }
  }

  void _onClosed() {
    _closed = true;
    _failAll('CDP_CLOSED');
    if (!_events.isClosed) unawaited(_events.close());
  }

  void _failAll(String code) {
    for (final pending in _pending.values) {
      pending.timer.cancel();
      if (!pending.completer.isCompleted) {
        pending.completer.completeError(
          CdpException(code, 'CDP 连接已终止: ${pending.method}'),
        );
      }
    }
    _pending.clear();
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _subscription.cancel();
    await _socket.close(WebSocketStatus.normalClosure);
    _failAll('CDP_CLOSED');
    if (!_events.isClosed) await _events.close();
  }
}
