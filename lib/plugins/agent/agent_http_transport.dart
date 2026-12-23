/// P6 BYOK HTTP 传输实现：仅 HTTPS、无重定向、限时与限长，错误不携带请求秘密。
///
/// 这是可注入的传输库；P7 生产闸门/安全存储完成前，应用不提供正式联网入口。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'agent_types.dart';

class IoAgentHttpTransport implements AgentStreamingHttpTransport {
  IoAgentHttpTransport({
    this.timeout = const Duration(seconds: 30),
    this.maxResponseBytes = 2 * 1024 * 1024,
    this.maxRequestBytes = 1024 * 1024,
    this.allowInsecureLoopback = false,
    HttpClient? client,
  }) : _client = client ?? HttpClient(),
       _ownsClient = client == null {
    _client.connectionTimeout = timeout;
    _client.idleTimeout = const Duration(seconds: 15);
  }

  final Duration timeout;
  final int maxResponseBytes;
  final int maxRequestBytes;
  final bool allowInsecureLoopback;
  final HttpClient _client;
  final bool _ownsClient;

  static const _blockedHeaders = {
    'host',
    'content-length',
    'connection',
    'transfer-encoding',
    'upgrade',
    'proxy-authorization',
    'proxy-connection',
    'te',
    'trailer',
  };

  @override
  Future<AgentApiResponse> send(AgentApiRequest request) async {
    _validateEndpoint(request.uri);
    if (timeout <= Duration.zero ||
        maxResponseBytes < 64 ||
        maxRequestBytes < 64) {
      throw const AgentException(
        'AGENT_TRANSPORT_LIMIT_INVALID',
        '传输超时或大小上限无效',
      );
    }
    for (final entry in request.headers.entries) {
      final lower = entry.key.toLowerCase();
      if (lower.isEmpty ||
          _blockedHeaders.contains(lower) ||
          entry.key.contains('\r') ||
          entry.key.contains('\n') ||
          entry.value.contains('\r') ||
          entry.value.contains('\n')) {
        throw const AgentException(
          'AGENT_TRANSPORT_HEADER_INVALID',
          '传输请求头不符合宿主白名单',
        );
      }
    }
    final List<int> body;
    try {
      body = utf8.encode(jsonEncode(request.body));
    } catch (_) {
      throw const AgentException(
        'AGENT_TRANSPORT_BODY_INVALID',
        '模型请求正文不是可编码 JSON',
      );
    }
    if (body.length > maxRequestBytes) {
      throw const AgentException(
        'AGENT_TRANSPORT_REQUEST_TOO_LARGE',
        '模型请求正文超过宿主上限',
      );
    }
    HttpClientResponse? response;
    try {
      final httpRequest = await _client
          .openUrl('POST', request.uri)
          .timeout(timeout);
      httpRequest.followRedirects = false;
      httpRequest.maxRedirects = 0;
      httpRequest.headers.contentType = ContentType.json;
      for (final entry in request.headers.entries) {
        httpRequest.headers.set(entry.key, entry.value);
      }
      httpRequest.add(body);
      response = await httpRequest.close().timeout(timeout);
      final bytes = <int>[];
      await for (final chunk in response.timeout(timeout)) {
        if (bytes.length + chunk.length > maxResponseBytes) {
          throw const AgentException(
            'AGENT_TRANSPORT_RESPONSE_TOO_LARGE',
            '模型服务响应超过宿主大小上限',
          );
        }
        bytes.addAll(chunk);
      }
      final text = utf8.decode(bytes);
      final Object? decoded;
      try {
        decoded = jsonDecode(text);
      } catch (_) {
        throw const AgentException(
          'AGENT_TRANSPORT_RESPONSE_INVALID',
          '模型服务响应不是有效 JSON',
        );
      }
      if (decoded is! Map) {
        throw const AgentException(
          'AGENT_TRANSPORT_RESPONSE_INVALID',
          '模型服务响应顶层须为对象',
        );
      }
      return AgentApiResponse(
        statusCode: response.statusCode,
        body: decoded.cast<String, Object?>(),
      );
    } on AgentException {
      rethrow;
    } on TimeoutException {
      throw const AgentException('AGENT_TRANSPORT_TIMEOUT', '模型服务请求超时');
    } on HandshakeException {
      throw const AgentException('AGENT_TRANSPORT_TLS_ERROR', '模型服务 TLS 握手失败');
    } catch (_) {
      throw const AgentException('AGENT_TRANSPORT_ERROR', '模型服务传输失败');
    }
  }

  @override
  Stream<String> stream(
    AgentApiRequest request, {
    AgentCancellation? cancellation,
  }) {
    late StreamController<String> controller;
    HttpClientRequest? httpRequest;
    StreamSubscription<String>? subscription;
    var started = false;

    Future<void> start() async {
      try {
        _validateEndpoint(request.uri);
        if (timeout <= Duration.zero ||
            maxResponseBytes < 64 ||
            maxRequestBytes < 64) {
          throw const AgentException(
            'AGENT_TRANSPORT_LIMIT_INVALID',
            '传输超时或大小上限无效',
          );
        }
        for (final entry in request.headers.entries) {
          final lower = entry.key.toLowerCase();
          if (lower.isEmpty ||
              _blockedHeaders.contains(lower) ||
              entry.key.contains('\r') ||
              entry.key.contains('\n') ||
              entry.value.contains('\r') ||
              entry.value.contains('\n')) {
            throw const AgentException(
              'AGENT_TRANSPORT_HEADER_INVALID',
              '传输请求头不符合宿主白名单',
            );
          }
        }
        final body = utf8.encode(jsonEncode(request.body));
        if (body.length > maxRequestBytes) {
          throw const AgentException(
            'AGENT_TRANSPORT_REQUEST_TOO_LARGE',
            '模型请求正文超过宿主上限',
          );
        }
        final req = await _client
            .openUrl('POST', request.uri)
            .timeout(timeout);
        httpRequest = req;
        if (cancellation != null) {
          cancellation.whenCancelled.then((_) {
            req.abort();
            subscription?.cancel();
            if (!controller.isClosed) controller.close();
          });
        }
        req.followRedirects = false;
        req.maxRedirects = 0;
        req.headers.contentType = ContentType.json;
        req.headers.set(HttpHeaders.acceptHeader, 'text/event-stream');
        for (final entry in request.headers.entries) {
          req.headers.set(entry.key, entry.value);
        }
        req.add(body);
        final response = await req.close().timeout(timeout);
        if (response.statusCode < 200 || response.statusCode >= 300) {
          final bytes = <int>[];
          await for (final chunk in response.timeout(timeout)) {
            if (bytes.length + chunk.length <= maxResponseBytes) {
              bytes.addAll(chunk);
            }
          }
          final bodyText = utf8.decode(bytes, allowMalformed: true);
          if (!controller.isClosed) {
            controller.addError(
              AgentException(
                'AGENT_STREAM_HTTP_${response.statusCode}',
                'HTTP ${response.statusCode}: $bodyText',
              ),
            );
            await controller.close();
          }
          return;
        }
        final lines = response
            .timeout(timeout)
            .transform(utf8.decoder)
            .transform(const LineSplitter());
        subscription = lines.listen(
          (line) {
            if (cancellation?.isCancelled == true) {
              req.abort();
              return;
            }
            if (!controller.isClosed) controller.add(line);
          },
          onError: (Object error, StackTrace stack) {
            if (!controller.isClosed) {
              controller.addError(_mapTransportError(error));
            }
          },
          onDone: () {
            if (!controller.isClosed) controller.close();
          },
        );
      } catch (error) {
        if (!controller.isClosed) {
          controller.addError(_mapTransportError(error));
          await controller.close();
        }
      }
    }

    controller = StreamController<String>(
      onListen: () {
        if (started) return;
        started = true;
        start();
      },
      onCancel: () async {
        httpRequest?.abort();
        await subscription?.cancel();
      },
    );
    return controller.stream;
  }

  AgentException _mapTransportError(Object error) {
    if (error is AgentException) return error;
    if (error is TimeoutException) {
      return const AgentException('AGENT_TRANSPORT_TIMEOUT', '模型服务请求超时');
    }
    if (error is HandshakeException) {
      return const AgentException('AGENT_TRANSPORT_TLS_ERROR', '模型服务 TLS 握手失败');
    }
    return const AgentException('AGENT_TRANSPORT_ERROR', '模型服务传输失败');
  }

  void _validateEndpoint(Uri uri) {
    if (uri.userInfo.isNotEmpty || uri.hasFragment) {
      throw const AgentException(
        'AGENT_TRANSPORT_ENDPOINT_REJECTED',
        '模型端点不得携带凭据或片段',
      );
    }
    if (uri.scheme == 'https' && uri.host.isNotEmpty) return;
    final loopback =
        uri.host == '127.0.0.1' || uri.host == 'localhost' || uri.host == '::1';
    if (allowInsecureLoopback && uri.scheme == 'http' && loopback) return;
    throw const AgentException(
      'AGENT_TRANSPORT_ENDPOINT_REJECTED',
      '模型端点须为 HTTPS；明文仅允许显式开启的回环测试',
    );
  }

  void close() {
    if (_ownsClient) _client.close(force: true);
  }
}
