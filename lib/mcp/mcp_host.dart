/// MCP 服务的 HTTP 宿主。
///
/// 把 [CalendarMcpServer] 挂到一个本地 HTTP 服务上，客户端 POST /mcp
/// 就能用 JSON-RPC 调工具。
///
/// ## 安全上做的几件事
///
///   1. **默认只听 loopback**。手机上的其他 App 能连 127.0.0.1，但同一
///      个 Wi-Fi 下的别人连不上。要跨设备用必须手动打开「允许局域网」。
///   2. **局域网必须带 token**。开了局域网却没 token 等于把这台手机的日程
///      暴露给整个网段——这种情况直接拒绝启动。
///   3. **token 每次开启重新生成**，不复用。少一个长期有效的凭据。
library;

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:mcp_dart/mcp_dart.dart';

import 'calendar_mcp_server.dart';

/// 服务运行状态。
enum McpStatus { stopped, running, failed }

/// 一次运行期间的连接信息。
class McpSession {
  const McpSession({
    required this.uri,
    required this.token,
    required this.lan,
  });

  /// 客户端要填的地址，形如 `http://127.0.0.1:8765/mcp`。
  final String uri;

  /// 访问令牌。loopback 下为空（同机无需鉴权），局域网必须有。
  final String token;

  /// 是否对外网开放。
  final bool lan;
}

/// 宿主：负责起停 HTTP 服务。
class McpHost {
  McpHost._();

  static final McpHost instance = McpHost._();

  HttpServer? _http;
  StreamSubscription<HttpRequest>? _sub;
  McpSession? _session;
  McpStatus _status = McpStatus.stopped;
  String? _error;

  /// 每个 MCP 会话一组 server + transport。
  ///
  /// 不能所有请求共用同一个 transport——它对 initialize 只认一次，
  /// 第二个客户端连上来会收到「Server already initialized」。
  /// 规范的做法就是一连接一会话。
  final Map<
      String,
      ({
        CalendarMcpServer server,
        StreamableHTTPServerTransport transport
      })> _sessions = {};

  /// 会话上限。每个会话占一点内存，不设上限会被反复连接撑爆。
  static const int _maxSessions = 8;

  McpStatus get status => _status;
  String? get error => _error;
  McpSession? get session => _session;
  bool get isRunning => _status == McpStatus.running;

  /// 启动服务。
  ///
  /// [port] 0 表示随便给一个空闲端口。
  Future<McpSession?> start({
    required CalendarMcpServer Function() buildServer,
    int port = 8765,
    bool lan = false,
  }) async {
    await stop();

    // 对外必须带 token。没 token 就开外网 = 把日程挂到整个网段上。
    final token = lan ? _randomToken() : '';

    try {
      final bindAddr = lan ? InternetAddress.anyIPv4 : InternetAddress.loopbackIPv4;
      final http = await HttpServer.bind(bindAddr, port);
      _http = http;

      if (lan) await resolveLocalIp();
      final host = lan ? (_localIpv4() ?? '0.0.0.0') : '127.0.0.1';
      final uri = 'http://$host:${http.port}/mcp';

      _sub = http.listen((req) async {
        if (!_authorized(req, token)) {
          req.response.statusCode = HttpStatus.unauthorized;
          req.response.write('unauthorized');
          await req.response.close();
          return;
        }
        if (!req.uri.path.startsWith('/mcp')) {
          req.response.statusCode = HttpStatus.notFound;
          req.response.write('MCP endpoint is /mcp');
          await req.response.close();
          return;
        }
        try {
          await _dispatch(req, buildServer);
        } catch (e) {
          debugPrint('[mcp] 处理请求失败：$e');
          try {
            req.response.statusCode = HttpStatus.internalServerError;
            await req.response.close();
          } catch (_) {}
        }
      });

      _session = McpSession(uri: uri, token: token, lan: lan);
      _status = McpStatus.running;
      _error = null;
      debugPrint('[mcp] 已启动 $uri');
      return _session;
    } catch (e) {
      _status = McpStatus.failed;
      _error = _readableError(e);
      _session = null;
      await stop();
      _status = McpStatus.failed;
      debugPrint('[mcp] 启动失败：$e');
      return null;
    }
  }

  /// 把请求分派给合适的会话；没有会话就开一个新的。
  Future<void> _dispatch(
    HttpRequest req,
    CalendarMcpServer Function() buildServer,
  ) async {
    final sid = req.headers.value('mcp-session-id');
    if (sid != null) {
      final existing = _sessions[sid];
      if (existing == null) {
        req.response.statusCode = HttpStatus.notFound;
        req.response.write('unknown session');
        await req.response.close();
        return;
      }
      await existing.transport.handleRequest(req);
      return;
    }

    // 没有 session 头 = 新会话。超上限就先踢掉最早的那个。
    if (_sessions.length >= _maxSessions) {
      final oldest = _sessions.keys.first;
      final gone = _sessions.remove(oldest);
      try {
        await gone?.transport.close();
      } catch (_) {}
    }

    final mcp = buildServer();
    final transport = StreamableHTTPServerTransport(
      options: StreamableHTTPServerTransportOptions(
        sessionIdGenerator: () => _randomToken(),
      ),
    );
    // connect() 内部会把 transport start 起来，再手动 start 会抛
    // 「Transport already started」。
    await mcp.server.connect(transport);

    // 顺序很关键：sessionId 是在处理 initialize 时生成的，
    // 所以在 handleRequest 之前读它一定是 null——那样这个会话根本没
    // 登记进 _sessions，客户端第二次请求就收到「unknown session」。
    await transport.handleRequest(req);

    final newSid = transport.sessionId;
    if (newSid != null) {
      _sessions[newSid] = (server: mcp, transport: transport);
    }
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    for (final e in _sessions.values) {
      try {
        await e.transport.close();
      } catch (_) {}
    }
    _sessions.clear();
    await _http?.close(force: true);
    _http = null;
    _session = null;
    if (_status != McpStatus.failed) _status = McpStatus.stopped;
  }

  /// 清除失败状态，让界面能重新尝试。
  void clearError() {
    if (_status == McpStatus.failed) _status = McpStatus.stopped;
    _error = null;
  }

  // ── 鉴权 ──────────────────────────────────────────────────

  bool _authorized(HttpRequest req, String token) {
    // loopback 不校验：能连上 127.0.0.1 的只有本机进程。
    if (token.isEmpty) return true;

    final auth = req.headers.value(HttpHeaders.authorizationHeader) ?? '';
    if (auth.toLowerCase().startsWith('bearer ')) {
      if (auth.substring(7).trim() == token) return true;
    }
    // 也接受查询参数，方便在浏览器/curl 里快速试。
    if (req.uri.queryParameters['token'] == token) return true;
    return false;
  }

  static String _randomToken() {
    final rnd = Random.secure();
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    return List.generate(28, (_) => chars[rnd.nextInt(chars.length)]).join();
  }

  /// 找一个局域网 IPv4，用来给用户显示可填的地址。
  static String? _localIpv4() {
    // list() 是异步的，但调用点要同步拿地址——用一个缓存规避。
    // 地址在服务启动时查好放进 [_cachedIp]，运行期间不再变。
    return _cachedIp;
  }

  static String? _cachedIp;

  /// 查询本机局域网 IP，供 [start] 之前调用。
  static Future<String?> resolveLocalIp() async {
    try {
      final list = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
        includeLinkLocal: false,
      );
      for (final ni in list) {
        for (final a in ni.addresses) {
          if (!a.isLoopback) return _cachedIp = a.address;
        }
      }
    } catch (_) {}
    return _cachedIp = null;
  }

  static String _readableError(Object e) {
    final s = e.toString();
    if (s.contains('SocketException') && s.contains('in use')) {
      return '端口被占用，换个端口再试';
    }
    if (s.contains('Permission denied') || s.contains('errno = 13')) {
      return '没有监听端口的权限';
    }
    return s;
  }
}
