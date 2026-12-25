/// 宿主管理的认证会话传输：Cookie 只在宿主内存中保存，不暴露给插件或轨迹。
/// 支持 HTTPS（测试回环可显式放开 HTTP）、表单/JSON 请求、手动重定向与响应大小限制。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'host_broker.dart';
import 'http_charset.dart';
import 'plugin_manifest.dart';
import 'plugin_session_store.dart';

/// 宿主受控 HTTP 会话的默认重定向跳数上限（与 v5.1.1 `send(maxRedirects: 8)` 一致）。
const int kHostHttpMaxRedirects = 8;

/// 宿主受控 HTTP 会话的默认 `Accept` 头（与 v5.1.1 一致）。
const String kHostHttpDefaultAccept = 'text/html,application/json,*/*';

class _HostCookie {
  _HostCookie({
    required this.name,
    required this.value,
    required this.domain,
    required this.path,
    required this.hostOnly,
    required this.secure,
    this.expiresAt,
  });
  final String name;
  final String value;
  final String domain;
  final String path;
  final bool hostOnly;
  final bool secure;
  final DateTime? expiresAt;
  bool isExpiredAt(DateTime now) =>
      expiresAt != null && !expiresAt!.isAfter(now);
  bool matches(Uri uri) {
    if (uri.scheme != 'https' && secure) return false;
    final host = uri.host.toLowerCase();
    if (hostOnly) {
      if (host != domain) return false;
    } else if (host != domain && !host.endsWith('.$domain')) {
      return false;
    }
    final p = uri.path.isEmpty ? '/' : uri.path;
    return p == path || p.startsWith(path.endsWith('/') ? path : '$path/');
  }
}

class _HostCookieJar {
  final Map<String, _HostCookie> _cookies = {};
  String _key(_HostCookie c) => '${c.name}|${c.domain}|${c.path}';
  void store(Uri uri, String header, {required DateTime now}) {
    final parts = header.split(';');
    final first = parts.first;
    final eq = first.indexOf('=');
    if (eq <= 0) return;
    final name = first.substring(0, eq).trim();
    final value = first.substring(eq + 1).trim();
    if (name.isEmpty || name.contains(RegExp(r'[\r\n]'))) return;
    final host = uri.host.toLowerCase();
    String? domain;
    var hostOnly = true;
    var path = uri.path.isEmpty ? '/' : uri.path;
    final slash = path.lastIndexOf('/');
    if (slash > 0) path = path.substring(0, slash);
    if (path.isEmpty) path = '/';
    var secure = false;
    DateTime? expiresAt;
    for (final raw in parts.skip(1)) {
      final item = raw.trim();
      final i = item.indexOf('=');
      final key = (i < 0 ? item : item.substring(0, i)).trim().toLowerCase();
      final val = i < 0 ? '' : item.substring(i + 1).trim();
      if (key == 'domain' && val.isNotEmpty) {
        domain = val.replaceFirst(RegExp(r'^\.'), '').toLowerCase();
        hostOnly = false;
      } else if (key == 'path' && val.startsWith('/')) {
        path = val;
      } else if (key == 'secure') {
        secure = true;
      } else if (key == 'max-age') {
        final seconds = int.tryParse(val);
        if (seconds != null) {
          expiresAt = now.add(Duration(seconds: seconds));
        }
      } else if (key == 'expires') {
        try {
          expiresAt = HttpDate.parse(val);
        } catch (_) {}
      }
    }
    final finalDomain = domain ?? host;
    if (host != finalDomain && !host.endsWith('.$finalDomain')) return;
    final cookie = _HostCookie(
      name: name,
      value: value,
      domain: finalDomain,
      path: path,
      hostOnly: hostOnly || domain == null,
      secure: secure,
      expiresAt: expiresAt,
    );
    if (cookie.isExpiredAt(now)) {
      _cookies.remove(_key(cookie));
    } else {
      _cookies[_key(cookie)] = cookie;
    }
  }

  String headerFor(Uri uri, {required DateTime now}) {
    _cookies.removeWhere((_, c) => c.isExpiredAt(now));
    final matched = _cookies.values.where((c) => c.matches(uri)).toList()
      ..sort((a, b) => b.path.length.compareTo(a.path.length));
    return matched.map((c) => '${c.name}=${c.value}').join('; ');
  }
}

class IoSessionNetworkTransport implements NetworkTransport {
  IoSessionNetworkTransport({
    this.timeout = const Duration(seconds: 25),
    this.maxResponseBytes = 2 * 1024 * 1024,
    this.maxRedirects = kHostHttpMaxRedirects,
    this.allowInsecureLoopback = false,
    HttpClient? client,
    this.onSessionChanged,
    DateTime Function()? clock,
  }) : _client = client ?? HttpClient(),
       _ownsClient = client == null,
       _clock = clock ?? DateTime.now {
    _client.connectionTimeout = timeout;
  }

  final Duration timeout;
  final int maxResponseBytes;
  final int maxRedirects;
  final bool allowInsecureLoopback;
  final HttpClient _client;
  final bool _ownsClient;
  final DateTime Function() _clock;
  final Map<String, _HostCookieJar> _jars = {};
  final Future<void> Function(String sessionKey)? onSessionChanged;

  static const _allowedResponseHeaders = {
    'content-type',
    'etag',
    'last-modified',
    'content-disposition',
  };

  bool _safeUrl(Uri uri) {
    if (uri.scheme == 'https' && uri.host.isNotEmpty && uri.userInfo.isEmpty) {
      return true;
    }
    if (!allowInsecureLoopback ||
        uri.scheme != 'http' ||
        uri.userInfo.isNotEmpty) {
      return false;
    }
    return uri.host == '127.0.0.1' ||
        uri.host == 'localhost' ||
        uri.host == '::1';
  }

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    if (!_safeUrl(request.url)) {
      throw const PluginFailure(
        'SESSION_TRANSPORT_UNSAFE_URL',
        '认证会话只接受安全 HTTPS 地址',
      );
    }
    final jar = _jars.putIfAbsent(request.sessionKey, _HostCookieJar.new);
    var current = request.url;
    var method = request.method;
    var jsonBody = request.jsonBody;
    var formBody = request.formBody;
    var headers = Map<String, String>.of(request.headers);
    var redirects = 0;
    var cookiesChanged = false;
    while (true) {
      HttpClientRequest? req;
      HttpClientResponse? res;
      try {
        req = await _client.openUrl(method, current).timeout(timeout);
        req.followRedirects = false;
        req.headers.set(HttpHeaders.userAgentHeader, 'GridNova-Campus/1.0');
        req.headers.set(HttpHeaders.acceptHeader, kHostHttpDefaultAccept);
        if (jsonBody == null && formBody == null) {
          req.headers.set(HttpHeaders.acceptEncodingHeader, 'gzip, deflate');
        }
        for (final entry in headers.entries) {
          req.headers.set(entry.key, entry.value);
        }
        final cookie = jar.headerFor(current, now: _clock());
        if (cookie.isNotEmpty) {
          req.headers.set(HttpHeaders.cookieHeader, cookie);
        }
        List<int>? bytes;
        if (jsonBody != null) {
          bytes = utf8.encode(jsonEncode(jsonBody));
          req.headers.set(
            HttpHeaders.contentTypeHeader,
            'application/json; charset=utf-8',
          );
        } else if (formBody != null) {
          final encoded = formBody.entries
              .map(
                (e) =>
                    '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}',
              )
              .join('&');
          bytes = utf8.encode(encoded);
          req.headers.set(
            HttpHeaders.contentTypeHeader,
            'application/x-www-form-urlencoded; charset=utf-8',
          );
        }
        if (bytes != null) {
          req.contentLength = bytes.length;
          req.add(bytes);
        }
        res = await req.close().timeout(timeout);
        final setCookies = res.headers[HttpHeaders.setCookieHeader];
        if (setCookies != null) {
          for (final item in setCookies) {
            jar.store(current, item, now: _clock());
          }
          if (setCookies.isNotEmpty) cookiesChanged = true;
        }
        final status = res.statusCode;
        final location = res.headers.value(HttpHeaders.locationHeader);
        if (status == 301 ||
            status == 302 ||
            status == 303 ||
            status == 307 ||
            status == 308) {
          if (location == null ||
              location.isEmpty ||
              redirects >= maxRedirects) {
            throw const PluginFailure(
              'SESSION_TRANSPORT_REDIRECT',
              '重定向缺失或超过上限',
            );
          }
          final next = current.resolve(location);
          if (!_safeUrl(next)) {
            throw const PluginFailure(
              'SESSION_TRANSPORT_UNSAFE_URL',
              '重定向目标不是安全地址',
            );
          }
          final sameOrigin =
              '${current.scheme}://${current.host}:${current.port}' ==
              '${next.scheme}://${next.host}:${next.port}';
          if (!sameOrigin) {
            headers = Map.of(headers)
              ..removeWhere((k, _) {
                final l = k.toLowerCase();
                return l == 'authorization' ||
                    l == 'referer' ||
                    l == 'origin' ||
                    l.startsWith('x-csrf');
              });
          }
          final strictMethod = request.redirectMethodPolicy == 'strict';
          if (status == 303 ||
              (!strictMethod &&
                  (status == 301 || status == 302) &&
                  method == 'POST')) {
            method = 'GET';
            jsonBody = null;
            formBody = null;
          }
          current = next;
          redirects++;
          continue;
        }
        final builder = BytesBuilder(copy: false);
        await for (final chunk in res.timeout(timeout)) {
          builder.add(chunk);
          if (builder.length > maxResponseBytes) {
            throw const PluginFailure('SESSION_RESPONSE_TOO_LARGE', '响应体超过上限');
          }
        }
        final safe = <String, String>{};
        res.headers.forEach((name, values) {
          final lower = name.toLowerCase();
          if (_allowedResponseHeaders.contains(lower)) {
            safe[lower] = values.join(', ');
          }
        });
        final raw = builder.takeBytes();
        if (cookiesChanged) {
          await _notifySessionChanged(request.sessionKey);
        }
        return TransportResponse(
          status: status,
          body: decodeHttpBody(
            raw,
            contentType: res.headers.contentType?.toString(),
          ).text,
          bodyBytes: raw,
          headers: Map.unmodifiable(safe),
          finalUri: current,
        );
      } on PluginFailure {
        rethrow;
      } on TimeoutException {
        req?.abort();
        throw const PluginFailure('SESSION_TRANSPORT_TIMEOUT', '会话请求超时');
      } on SocketException {
        throw const PluginFailure('SESSION_TRANSPORT_NETWORK', '会话网络连接失败');
      } on HandshakeException {
        throw const PluginFailure('SESSION_TRANSPORT_TLS', '会话 TLS 握手失败');
      } on HttpException {
        throw const PluginFailure('SESSION_TRANSPORT_HTTP', '会话 HTTP 传输失败');
      }
    }
  }

  void clearSession(String sessionKey) {
    _jars.remove(sessionKey);
  }

  void clearAllSessions() {
    _jars.clear();
  }

  /// 仅供宿主持久化层读取；过滤非明确过期 Cookie 和授权源范围外域名。
  List<PersistedSessionCookie> exportPersistentCookies(
    String sessionKey, {
    required Iterable<String> allowedOrigins,
    DateTime? now,
  }) {
    if (!_isPersistableSessionKey(sessionKey)) return const [];
    final jar = _jars[sessionKey];
    if (jar == null) return const [];
    final hosts = _allowedOriginHosts(allowedOrigins);
    if (hosts.isEmpty) return const [];
    final at = now ?? _clock();
    final out = <PersistedSessionCookie>[];
    for (final cookie in jar._cookies.values) {
      final expiresAt = cookie.expiresAt;
      if (expiresAt == null || !expiresAt.isAfter(at)) continue;
      if (!_cookieMatchesAllowedHost(cookie, hosts)) continue;
      out.add(
        PersistedSessionCookie(
          name: cookie.name,
          value: cookie.value,
          domain: cookie.domain,
          path: cookie.path,
          hostOnly: cookie.hostOnly,
          secure: cookie.secure,
          expiresAt: expiresAt,
        ),
      );
    }
    out.sort((a, b) {
      final byDomain = a.domain.compareTo(b.domain);
      if (byDomain != 0) return byDomain;
      final byPath = a.path.compareTo(b.path);
      if (byPath != 0) return byPath;
      return a.name.compareTo(b.name);
    });
    return List.unmodifiable(out);
  }

  /// 仅供宿主持久化层恢复；跳过过期、越界域名或缺失属性的 Cookie。
  int restorePersistentCookies(
    String sessionKey,
    Iterable<PersistedSessionCookie> cookies, {
    required Iterable<String> allowedOrigins,
    DateTime? now,
  }) {
    if (!_isPersistableSessionKey(sessionKey)) return 0;
    final hosts = _allowedOriginHosts(allowedOrigins);
    if (hosts.isEmpty) return 0;
    final at = now ?? _clock();
    final jar = _HostCookieJar();
    for (final cookie in cookies) {
      if (!cookie.expiresAt.isAfter(at)) continue;
      final restored = _HostCookie(
        name: cookie.name,
        value: cookie.value,
        domain: cookie.domain,
        path: cookie.path,
        hostOnly: cookie.hostOnly,
        secure: cookie.secure,
        expiresAt: cookie.expiresAt,
      );
      if (!_cookieMatchesAllowedHost(restored, hosts)) continue;
      jar._cookies[jar._key(restored)] = restored;
    }
    if (jar._cookies.isEmpty) {
      _jars.remove(sessionKey);
      return 0;
    }
    _jars[sessionKey] = jar;
    return jar._cookies.length;
  }

  bool hasUnexpiredCookies(String sessionKey, {DateTime? now}) {
    final jar = _jars[sessionKey];
    if (jar == null) return false;
    final at = now ?? _clock();
    jar._cookies.removeWhere((_, cookie) => cookie.isExpiredAt(at));
    return jar._cookies.values.any(
      (cookie) => cookie.expiresAt == null || cookie.expiresAt!.isAfter(at),
    );
  }

  Future<void> _notifySessionChanged(String sessionKey) async {
    final callback = onSessionChanged;
    if (callback == null) return;
    try {
      await callback(sessionKey);
    } catch (_) {
      clearSession(sessionKey);
      throw const PluginFailure('SESSION_PERSIST_FAILED', '会话状态保存失败，请重新登录');
    }
  }

  static final RegExp _persistableSessionKey = RegExp(
    r'^[a-z][a-z0-9-]*(\.[a-z0-9][a-z0-9-]*){2,}#session$',
  );

  bool _isPersistableSessionKey(String sessionKey) =>
      _persistableSessionKey.hasMatch(sessionKey);

  Set<String> _allowedOriginHosts(Iterable<String> origins) {
    final hosts = <String>{};
    for (final raw in origins) {
      try {
        final uri = Uri.parse(raw);
        if (uri.scheme == 'https' &&
            uri.host.isNotEmpty &&
            uri.userInfo.isEmpty) {
          hosts.add(uri.host.toLowerCase());
        }
      } catch (_) {}
    }
    return hosts;
  }

  bool _cookieMatchesAllowedHost(_HostCookie cookie, Set<String> hosts) {
    for (final host in hosts) {
      if (cookie.hostOnly) {
        if (host == cookie.domain) return true;
      } else if (host == cookie.domain || host.endsWith('.${cookie.domain}')) {
        return true;
      }
    }
    return false;
  }

  void close() {
    _jars.clear();
    if (_ownsClient) _client.close(force: true);
  }
}
