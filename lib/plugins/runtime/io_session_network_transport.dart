/// 宿主管理的认证会话传输：Cookie 只在宿主内存中保存，不暴露给插件或轨迹。
/// 支持 HTTPS（测试回环可显式放开 HTTP）、表单/JSON 请求、手动重定向与响应大小限制。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'host_broker.dart';
import 'http_charset.dart';
import '../contracts/plugin_manifest.dart';
import 'plugin_session_store.dart';

/// 宿主受控 HTTP 会话的默认重定向跳数上限（与 v5.1.1 `send(maxRedirects: 8)` 一致）。
const int kHostHttpMaxRedirects = 8;

/// 宿主受控 HTTP 会话的默认 `Accept` 头（与 v5.1.1 一致）。
const String kHostHttpDefaultAccept = 'text/html,application/json,*/*';

/// 宿主受控 HTTP 会话的默认请求超时（与 v5.1.1 `AcademicSession` 的 25s 一致）。
const Duration kHostHttpRequestTimeout = Duration(seconds: 25);

/// 宿主受控 HTTP 会话的默认空闲连接超时（与 v5.1.1 `idleTimeout=30s` 一致）。
const Duration kHostHttpIdleTimeout = Duration(seconds: 30);

/// 宿主受控 HTTP 会话的默认 `User-Agent`：桌面形态的通用标识，不含学校信息。
///
/// 插件可按请求用 `headers.User-Agent` 覆盖（例如移动端 UA 走登录页、桌面端 UA
/// 走业务页），宿主只提供与具体站点无关的兜底值。
const String kHostHttpDefaultUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36 '
    'GridNova-Campus/1.0';

/// 宿主受控 HTTP 会话的默认响应体上限：文本页面/JSON 够用的 2 MiB。
const int kHostHttpDefaultMaxResponseBytes = 2 * 1024 * 1024;

/// 响应体上限的允许下限：低于它连一张正常教务页面都装不下。
const int kHostHttpMinResponseBytes = 64 * 1024;

/// 响应体上限的允许上限（24 MiB）：基准里培养方案 PDF 单份最大 24 MB，
/// 再大就会把手机内存和流量预算打穿，因此作为硬顶而不是可任意放宽的开关。
const int kHostHttpMaxResponseBytesLimit = 24 * 1024 * 1024;

/// 培养方案 PDF 场景需要的一次性上限（基准 5..24 MB 区间的上界）。
const int kHostHttpPdfResponseBytes = 24 * 1024 * 1024;

/// 一次已完成的宿主会话响应摘要。
///
/// 只含请求方法、最终地址、状态码、重定向次数、响应字节数与耗时；不含请求头、
/// 响应头、Cookie、正文或变量值，最终地址还会去掉 query 与 fragment，可直接交给
/// 宿主调试日志使用。
class HostHttpResponseTrace {
  const HostHttpResponseTrace({
    required this.method,
    required this.finalUri,
    required this.status,
    required this.redirects,
    required this.bodyBytes,
    required this.elapsed,
  });

  final String method;
  final Uri finalUri;
  final int status;
  final int redirects;
  final int bodyBytes;
  final Duration elapsed;

  @override
  String toString() =>
      'HTTP $method $finalUri -> $status '
      '($bodyBytes B, $redirects redirect, ${elapsed.inMilliseconds} ms)';
}

typedef HostHttpResponseObserver = void Function(HostHttpResponseTrace trace);

/// 诊断用地址：去掉 query 与 fragment，避免一次性 token 或参数流进日志。
Uri redactTraceUri(Uri uri) => Uri(
  scheme: uri.scheme,
  host: uri.host,
  port: uri.hasPort ? uri.port : null,
  path: uri.path,
);

/// 宿主自签证书例外策略：按「插件会话 + 精确 HTTPS 源」放行的可审计白名单。
///
/// 唯一来源是插件清单 `permissions[].origins` 中已被用户批准的网络源：构造函数
/// 要求同时传入该插件的批准源集合，任何不在其中的例外源都会直接失败
/// （`TLS_EXCEPTION_ORIGIN_NOT_APPROVED`）。策略不内置任何域名，也不提供
/// 「忽略全部证书」的开关；插件无法在运行时追加例外，宿主只能在用户确认/撤销后
/// 用 [IoSessionNetworkTransport.updateTlsExceptionPolicy] 整体替换。
class HostTlsExceptionPolicy {
  const HostTlsExceptionPolicy._(this._originsBySession);

  /// 严格策略：完全不参与证书例外，连接失败即失败。
  static const HostTlsExceptionPolicy strict = HostTlsExceptionPolicy._({});

  /// 从已批准网络源与会话例外构造策略。
  ///
  /// [approvedOrigins] 是清单 `permissions[].origins` 经用户批准后的精确源，作为
  /// 未在 [approvedOriginsBySession] 中出现的会话的兜底批准集合。
  /// [exceptionsBySession] 的键是插件会话键（如 `org.demo.session#session`），值
  /// 是该会话允许使用自签证书的源。空映射等价于 [strict]。
  ///
  /// [approvedOriginsBySession] 给出按会话的批准源，用于多插件共用一个策略对象时
  /// 保持「例外源属于该插件自己的已批准源」。该映射中出现的会话只按自身集合校验，
  /// 不再回落到 [approvedOrigins]；映射内集合为空表示该会话没有任何批准源，其例外
  /// 会直接失败。
  factory HostTlsExceptionPolicy.forSessions({
    Iterable<String> approvedOrigins = const [],
    Map<String, Iterable<String>> exceptionsBySession = const {},
    Map<String, Iterable<String>> approvedOriginsBySession = const {},
  }) {
    final approved = approvedOrigins.map(normalizeHttpsOrigin).toSet();
    final approvedBySession = <String, Set<String>>{};
    approvedOriginsBySession.forEach((sessionKey, origins) {
      if (sessionKey.trim().isEmpty) {
        throw const PluginFailure(
          'TLS_EXCEPTION_SESSION_INVALID',
          '证书例外的会话键不能为空',
        );
      }
      approvedBySession[sessionKey] = Set.unmodifiable(
        origins.map(normalizeHttpsOrigin).toSet(),
      );
    });
    final bySession = <String, Set<String>>{};
    exceptionsBySession.forEach((sessionKey, origins) {
      if (sessionKey.trim().isEmpty) {
        throw const PluginFailure(
          'TLS_EXCEPTION_SESSION_INVALID',
          '证书例外的会话键不能为空',
        );
      }
      final scope = approvedBySession[sessionKey] ?? approved;
      final allowed = <String>{};
      for (final raw in origins) {
        final origin = normalizeHttpsOrigin(raw);
        if (!scope.contains(origin)) {
          throw const PluginFailure(
            'TLS_EXCEPTION_ORIGIN_NOT_APPROVED',
            '证书例外源必须是清单已批准的精确网络源',
          );
        }
        allowed.add(origin);
      }
      if (allowed.isNotEmpty) bySession[sessionKey] = Set.unmodifiable(allowed);
    });
    if (bySession.isEmpty) return strict;
    return HostTlsExceptionPolicy._({
      for (final entry in bySession.entries) entry.key: entry.value,
    });
  }

  final Map<String, Set<String>> _originsBySession;

  /// 空映射表示严格校验（不放行任何自签证书）。
  bool get isStrict => _originsBySession.isEmpty;

  /// 只读审计视图：会话键 → 允许自签证书的精确源。
  Map<String, Set<String>> get auditView => Map.unmodifiable(_originsBySession);

  Set<String> originsForSession(String sessionKey) =>
      _originsBySession[sessionKey] ?? const {};

  /// 会话 + 连接 host/port 精确命中；默认端口 443 省略冒号。
  bool permits(String sessionKey, String host, int port) {
    final origins = _originsBySession[sessionKey];
    if (origins == null || origins.isEmpty) return false;
    final normalizedHost = host.toLowerCase();
    if (normalizedHost.isEmpty) return false;
    final suffix = port == 443 ? '' : ':$port';
    return origins.contains('https://$normalizedHost$suffix');
  }

  @override
  String toString() => isStrict
      ? 'HostTlsExceptionPolicy.strict'
      : 'HostTlsExceptionPolicy(${auditView.keys.join(', ')})';
}

/// 一次在途请求的 TLS 目标：插件会话键 + 精确 host/port。
class HostTlsTarget {
  const HostTlsTarget({
    required this.sessionKey,
    required this.host,
    required this.port,
  });

  final String sessionKey;
  final String host;
  final int port;

  String get origin {
    final normalizedHost = host.toLowerCase();
    final suffix = port == 443 ? '' : ':$port';
    return 'https://$normalizedHost$suffix';
  }

  @override
  String toString() => '$sessionKey@$origin';
}

/// 宿主 TLS 握手守卫：把「在途请求目标」与「会话级例外策略」绑在一起，
/// 决定平台不信任的证书能否被接受。
///
/// 只有同时满足「有一条在途请求连向该 host/port」与「该请求所属会话在策略里
/// 显式声明了这个精确源」时才返回 `true`；其余一律 `false`，即交给平台拒绝握手。
/// 守卫不持有证书内容，也不做任何域名硬编码，便于用合成证书直接验证分支。
///
/// [accept] 供共用同一 `HttpClient` 的调用方使用，按 host/port 汇总所有在途会话，
/// 任一未授权即整体拒绝。[acceptForSession] 供按会话隔离 `HttpClient` 的调用方使用，
/// 只结算该会话自己的在途目标，因此别的会话不会影响它的判断。
class HostTlsHandshakeGuard {
  HostTlsHandshakeGuard(this.policy, {this.onAccepted});

  HostTlsExceptionPolicy policy;

  /// 放行时的审计钩子；异常不影响握手结果。
  final void Function(String sessionKey, String origin)? onAccepted;

  final List<HostTlsTarget> _inFlight = [];

  List<HostTlsTarget> get inFlight => List.unmodifiable(_inFlight);

  /// 在 [action] 执行期间登记目标（连接建立即握手完成），结束后立即撤销。
  Future<T> track<T>(HostTlsTarget target, Future<T> Function() action) async {
    _inFlight.add(target);
    try {
      return await action();
    } finally {
      _inFlight.remove(target);
    }
  }

  bool accept(X509Certificate cert, String host, int port) {
    final normalizedHost = host.toLowerCase();
    final matching = _inFlight
        .where(
          (target) =>
              target.host.toLowerCase() == normalizedHost &&
              target.port == port,
        )
        .toList();
    if (matching.isEmpty) return false;
    // 共享 HttpClient 的一次握手会同时服务同 host:port 的所有在途请求，
    // 因此只要其中任一会话未被授权，就整体拒绝（fail-closed）。
    for (final target in matching) {
      if (!policy.permits(target.sessionKey, normalizedHost, port)) {
        return false;
      }
    }
    for (final target in matching) {
      try {
        onAccepted?.call(target.sessionKey, target.origin);
      } catch (_) {}
    }
    return true;
  }

  /// 按会话结算：只考虑 [sessionKey] 自己的在途目标。
  ///
  /// 调用方必须保证连接的 `HttpClient` 只服务该会话，否则同 host:port 上别的
  /// 会话的在途请求会绕过这里的分支。
  bool acceptForSession(
    String sessionKey,
    X509Certificate cert,
    String host,
    int port,
  ) {
    final normalizedHost = host.toLowerCase();
    final matching = _inFlight
        .where(
          (target) =>
              target.sessionKey == sessionKey &&
              target.host.toLowerCase() == normalizedHost &&
              target.port == port,
        )
        .toList();
    if (matching.isEmpty) return false;
    if (!policy.permits(sessionKey, normalizedHost, port)) return false;
    for (final target in matching) {
      try {
        onAccepted?.call(target.sessionKey, target.origin);
      } catch (_) {}
    }
    return true;
  }
}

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
    this.timeout = kHostHttpRequestTimeout,
    int maxResponseBytes = kHostHttpDefaultMaxResponseBytes,
    this.maxRedirects = kHostHttpMaxRedirects,
    this.allowInsecureLoopback = false,
    this.idleTimeout = kHostHttpIdleTimeout,
    this.autoUncompress = true,
    this.bypassSystemProxy = true,
    this.defaultUserAgent = kHostHttpDefaultUserAgent,
    this.onResponse,
    this.onTlsExceptionAccepted,
    HostTlsExceptionPolicy? tlsExceptionPolicy,
    HttpClient? client,
    HttpClient Function()? clientFactory,
    this.onSessionChanged,
    DateTime Function()? clock,
  }) : maxResponseBytes = _checkedMaxResponseBytes(maxResponseBytes),
       _clientFactory = clientFactory ?? HttpClient.new,
       _client = client ?? (clientFactory ?? HttpClient.new)(),
       _ownsClient = client == null,
       _tlsGuard = HostTlsHandshakeGuard(
         tlsExceptionPolicy ?? HostTlsExceptionPolicy.strict,
         onAccepted: onTlsExceptionAccepted,
       ),
       _clock = clock ?? DateTime.now {
    _configureClient(_client);
    _applyTlsExceptionPolicy();
  }

  /// 把调用方给的上限收敛到 [kHostHttpMinResponseBytes]..[kHostHttpMaxResponseBytesLimit]。
  ///
  /// 越界值直接拒绝而不是静默改小：PDF 场景依赖「能调大」，文本场景依赖
  /// 「默认就是 2 MiB」，两边都不能被一个写错的常量悄悄改掉。
  static int _checkedMaxResponseBytes(int value) {
    if (value < kHostHttpMinResponseBytes ||
        value > kHostHttpMaxResponseBytesLimit) {
      throw ArgumentError.value(
        value,
        'maxResponseBytes',
        '响应体上限须在 $kHostHttpMinResponseBytes..$kHostHttpMaxResponseBytesLimit 之间',
      );
    }
    return value;
  }

  final Duration timeout;
  final int maxResponseBytes;
  final int maxRedirects;
  final bool allowInsecureLoopback;
  final Duration idleTimeout;
  final bool autoUncompress;

  /// 直连（`findProxy` 固定 `DIRECT`），不走系统/环境变量代理。
  final bool bypassSystemProxy;

  /// 插件未声明 `User-Agent` 时使用的兜底 UA（桌面形态通用标识）。
  final String defaultUserAgent;

  /// 响应摘要观察钩子；钩子抛出的异常不会影响请求结果。
  final HostHttpResponseObserver? onResponse;

  /// 自签证书被按策略放行时的审计钩子（只含会话键与精确源，不含证书细节）。
  final void Function(String sessionKey, String origin)? onTlsExceptionAccepted;

  /// 主客户端：只服务没有自签证书例外的会话，永不安装 `badCertificateCallback`。
  final HttpClient _client;

  /// 例外会话专用客户端的构造器；测试可注入以观察隔离与回收。
  final HttpClient Function() _clientFactory;
  final bool _ownsClient;
  final DateTime Function() _clock;
  final Map<String, _HostCookieJar> _jars = {};
  final Map<String, HttpClient> _sessionClients = {};
  final Future<void> Function(String sessionKey)? onSessionChanged;
  final HostTlsHandshakeGuard _tlsGuard;

  /// 允许回传给声明式流程的响应头白名单（键为小写名）。
  ///
  /// 只放行内容协商、缓存校验与站点识别所需的非秘密头：`Set-Cookie`、
  /// `Authorization`、`WWW-Authenticate` 等会话或凭据头即便出现在响应里也不进入
  /// [TransportResponse.headers]，插件只有声明 `request.saveHeadersAs` 才能读取
  /// 这里的条目；诊断轨迹 [HostHttpResponseTrace] 不含任何响应头。
  static const _allowedResponseHeaders = {
    'content-type',
    'etag',
    'last-modified',
    'content-disposition',
    'server',
  };

  /// 宿主当前生效的自签证书例外策略；空集合即严格校验。
  HostTlsExceptionPolicy get tlsExceptionPolicy => _tlsGuard.policy;

  /// 当前在途 TLS 目标，正常请求结束后应为空（供诊断与回归断言）。
  List<HostTlsTarget> get inFlightTlsTargets => _tlsGuard.inFlight;

  /// 当前存在的例外会话专用客户端数量（供诊断与回归断言）。
  int get sessionScopedClientCount => _sessionClients.length;

  /// 宿主在用户确认/撤销自签证书例外后就地更新策略。
  ///
  /// 已有 Cookie 罐不受影响，因此登录态不丢；例外会话的专用客户端会被关闭并丢弃，
  /// 撤销后不会继续复用此前按例外策略建立的连接。
  void updateTlsExceptionPolicy(HostTlsExceptionPolicy policy) {
    _tlsGuard.policy = policy;
    _applyTlsExceptionPolicy();
  }

  void _applyTlsExceptionPolicy() {
    // 主客户端始终严格校验：例外一律走会话专用客户端。
    _client.badCertificateCallback = null;
    _disposeSessionClients();
  }

  void _configureClient(HttpClient client) {
    client.connectionTimeout = timeout;
    client.idleTimeout = idleTimeout;
    client.autoUncompress = autoUncompress;
    if (bypassSystemProxy) {
      client.findProxy = (Uri _) => 'DIRECT';
    }
  }

  /// 按会话选择客户端：有例外源用会话专用客户端，其余共用严格主客户端。
  ///
  /// 会话专用客户端的证书回调只结算本会话在途目标；`HttpClient` 连接池按
  /// host:port 复用，共用客户端会让 A 会话放行的连接被 B 会话直接复用，因此
  /// 例外必须与连接池一起隔离。
  HttpClient _clientFor(String sessionKey) {
    if (_tlsGuard.policy.originsForSession(sessionKey).isEmpty) return _client;
    return _sessionClients.putIfAbsent(sessionKey, () {
      final client = _clientFactory();
      _configureClient(client);
      client.badCertificateCallback = (cert, host, port) =>
          _tlsGuard.acceptForSession(sessionKey, cert, host, port);
      return client;
    });
  }

  void _disposeSessionClients() {
    for (final client in _sessionClients.values) {
      client.close(force: true);
    }
    _sessionClients.clear();
  }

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

  /// 本次请求可用的响应体上限：请求自带 [TransportRequest.maxBytes] 时以它
  /// 为准，缺省沿用实例上限。声明值不在协议范围内直接拒绝，不静默改小——
  /// 写错的上限若被悄悄换掉，PDF 全链路会退化成「读一半就算成功」。
  int _requestByteLimit(TransportRequest request) {
    final declared = request.maxBytes;
    if (declared == null) return maxResponseBytes;
    if (declared <= 0 || declared > kHostHttpMaxResponseBytesLimit) {
      throw const PluginFailure(
        'SESSION_RESPONSE_LIMIT_INVALID',
        '本次请求的响应体上限超出协议范围',
      );
    }
    return declared;
  }

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    if (!_safeUrl(request.url)) {
      throw const PluginFailure(
        'SESSION_TRANSPORT_UNSAFE_URL',
        '认证会话只接受安全 HTTPS 地址',
      );
    }
    _checkOriginGrant(request, request.url);
    final stopwatch = onResponse == null ? null : (Stopwatch()..start());
    final byteLimit = _requestByteLimit(request);
    final jar = _jars.putIfAbsent(request.sessionKey, _HostCookieJar.new);
    final client = _clientFor(request.sessionKey);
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
        req = await _tlsGuard.track<HttpClientRequest>(
          HostTlsTarget(
            sessionKey: request.sessionKey,
            host: current.host,
            port: current.port,
          ),
          () => client.openUrl(method, current).timeout(timeout),
        );
        req.followRedirects = false;
        req.headers.set(HttpHeaders.userAgentHeader, defaultUserAgent);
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
        // 声明 followRedirects=false 时把 3xx 原样返回给调用方：PDF 全链路
        // 据此把「跳去 SSO 登录页」判成失败，而不是把登录页的 HTML 当文件
        // 读进来；缺省（true）行为与既有一致。
        if (request.followRedirects &&
            (status == 301 ||
                status == 302 ||
                status == 303 ||
                status == 307 ||
                status == 308)) {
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
          _checkOriginGrant(request, next);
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
        // 先按 `Content-Length` 预检：声明体积已经超限时不必把正文读进内存再抛错，
        // 24 MiB 量级的 PDF 也不会先占满一次缓冲区。缺失或分块传输时仍由下面的
        // 流式累加兜底。
        final declaredLength = res.contentLength;
        if (declaredLength > byteLimit) {
          throw PluginFailure(
            'SESSION_RESPONSE_TOO_LARGE',
            '响应体声明 $declaredLength 字节，超过上限 $byteLimit',
          );
        }
        await for (final chunk in res.timeout(timeout)) {
          builder.add(chunk);
          if (builder.length > byteLimit) {
            throw PluginFailure(
              'SESSION_RESPONSE_TOO_LARGE',
              '响应体超过上限 $byteLimit 字节',
            );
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
        _emitResponseTrace(
          stopwatch: stopwatch,
          method: method,
          finalUri: current,
          status: status,
          redirects: redirects,
          bodyBytes: raw.length,
        );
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

  void _checkOriginGrant(TransportRequest request, Uri uri) {
    final approved = request.approvedOrigins;
    if (approved == null) return;
    if (approved.contains(_transportOrigin(uri))) return;
    throw const PluginFailure('PERMISSION_ORIGIN_DENIED', '目标源不在本次请求的已授权范围');
  }

  String _transportOrigin(Uri uri) {
    final defaultPort = uri.scheme == 'https'
        ? 443
        : (uri.scheme == 'http' ? 80 : -1);
    final suffix = uri.port == defaultPort ? '' : ':${uri.port}';
    return '${uri.scheme}://${uri.host.toLowerCase()}$suffix';
  }

  void _emitResponseTrace({
    required Stopwatch? stopwatch,
    required String method,
    required Uri finalUri,
    required int status,
    required int redirects,
    required int bodyBytes,
  }) {
    final observer = onResponse;
    if (observer == null || stopwatch == null) return;
    stopwatch.stop();
    try {
      observer(
        HostHttpResponseTrace(
          method: method,
          finalUri: redactTraceUri(finalUri),
          status: status,
          redirects: redirects,
          bodyBytes: bodyBytes,
          elapsed: stopwatch.elapsed,
        ),
      );
    } catch (_) {
      // 观察钩子只用于诊断，失败不得影响请求结果或 Cookie 状态。
    }
  }

  void clearSession(String sessionKey) {
    _jars.remove(sessionKey);
    _sessionClients.remove(sessionKey)?.close(force: true);
  }

  void clearAllSessions() {
    _jars.clear();
    _disposeSessionClients();
  }

  /// 仅供宿主持久化层读取；只导出授权源范围内的 Cookie。
  ///
  /// [includeSessionOnly] 为真时把服务端没给过期时间的会话级 Cookie 也导出，
  /// 到期时间按 [sessionOnlyRetention] 截断——登录页签发的凭据大多是会话级
  /// Cookie，不导出就等于「每次重启都要重新收一次短信」。导出范围仍受插件
  /// 已授权精确源限制，恢复后也仍要服务端复核。
  List<PersistedSessionCookie> exportPersistentCookies(
    String sessionKey, {
    required Iterable<String> allowedOrigins,
    DateTime? now,
    bool includeSessionOnly = false,
    Duration sessionOnlyRetention = const Duration(days: 7),
  }) {
    if (!_isPersistableSessionKey(sessionKey)) return const [];
    final jar = _jars[sessionKey];
    if (jar == null) return const [];
    final hosts = _allowedOriginHosts(allowedOrigins);
    if (hosts.isEmpty) return const [];
    final at = now ?? _clock();
    final out = <PersistedSessionCookie>[];
    for (final cookie in jar._cookies.values) {
      var expiresAt = cookie.expiresAt;
      var sessionOnly = false;
      if (expiresAt == null) {
        if (!includeSessionOnly || sessionOnlyRetention <= Duration.zero) {
          continue;
        }
        expiresAt = at.add(sessionOnlyRetention);
        sessionOnly = true;
      }
      if (!expiresAt.isAfter(at)) continue;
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
          sessionOnly: sessionOnly,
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
    _disposeSessionClients();
    if (_ownsClient) _client.close(force: true);
  }
}
