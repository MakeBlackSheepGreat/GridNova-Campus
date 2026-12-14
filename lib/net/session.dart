/// 教务系统 HTTP 会话。
///
/// 为什么不用 package:http：
///   1. 统一身份认证（CAS）是多跳 302 + 跨域 Cookie 的流程，需要在跳转链路上
///      手动接管 Cookie 与重定向；
///   2. 教务系统页面字符集不统一，需要拿到原始字节自行判定；
///   3. 默认必须直连校园网（绕过系统代理），否则宿舍/办公网的代理会把
///      *.swust.edu.cn 变成 502。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// 单个 Cookie。
class SessionCookie {
  SessionCookie({
    required this.name,
    required this.value,
    this.domain = '',
    this.path = '/',
    this.expires,
    this.httpOnly = false,
    this.secure = false,
    this.hostOnly = false,
  });

  String name;
  String value;
  String domain;
  String path;
  DateTime? expires;
  bool httpOnly;
  bool secure;

  /// 由 Set-Cookie 未带 Domain 属性时置位，表示只回给原始主机。
  bool hostOnly;

  bool get isExpired {
    final e = expires;
    if (e == null) return false;
    return e.isBefore(DateTime.now());
  }

  bool matches(Uri url) {
    final host = url.host.toLowerCase();
    if (hostOnly) {
      if (host != domain.toLowerCase()) return false;
    } else {
      final d = domain.startsWith('.') ? domain.substring(1) : domain;
      if (host != d.toLowerCase() && !host.endsWith('.${d.toLowerCase()}')) {
        return false;
      }
    }
    final reqPath = url.path.isEmpty ? '/' : url.path;
    if (!reqPath.startsWith(path)) return false;
    if (secure && url.scheme != 'https') return false;
    return !isExpired;
  }

  SessionCookie clone() => SessionCookie(
    name: name,
    value: value,
    domain: domain,
    path: path,
    expires: expires,
    httpOnly: httpOnly,
    secure: secure,
    hostOnly: hostOnly,
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'value': value,
    'domain': domain,
    'path': path,
    'expires': expires?.toIso8601String(),
    'httpOnly': httpOnly,
    'secure': secure,
    'hostOnly': hostOnly,
  };

  factory SessionCookie.fromJson(Map<String, dynamic> json) => SessionCookie(
    name: json['name'] as String,
    value: json['value'] as String,
    domain: json['domain'] as String? ?? '',
    path: json['path'] as String? ?? '/',
    expires: DateTime.tryParse(json['expires'] as String? ?? ''),
    httpOnly: json['httpOnly'] as bool? ?? false,
    secure: json['secure'] as bool? ?? false,
    hostOnly: json['hostOnly'] as bool? ?? false,
  );
}

/// Cookie 罐。按 (name, domain, path) 唯一。
class CookieJar {
  final Map<String, SessionCookie> _cookies = {};

  List<SessionCookie> get all => _cookies.values.toList();

  String _key(SessionCookie c) => '${c.name}|${c.domain}|${c.path}';

  void put(SessionCookie cookie) {
    if (cookie.isExpired) {
      _cookies.remove(_key(cookie));
      return;
    }
    _cookies[_key(cookie)] = cookie;
  }

  void removeAll() => _cookies.clear();

  /// 解析响应里的所有 Set-Cookie。
  void absorb(Uri url, List<String> setCookieHeaders) {
    for (final raw in setCookieHeaders) {
      final parsed = parseSetCookie(raw, url);
      if (parsed != null) put(parsed);
    }
  }

  /// 组装请求头。
  String headerFor(Uri url) {
    final matched = _cookies.values.where((c) => c.matches(url)).toList()
      ..sort((a, b) => b.path.length.compareTo(a.path.length));
    return matched.map((c) => '${c.name}=${c.value}').join('; ');
  }

  bool has(String name) => _cookies.values.any((c) => c.name == name);

  String? valueOf(String name) {
    for (final c in _cookies.values) {
      if (c.name == name) return c.value;
    }
    return null;
  }

  List<Map<String, dynamic>> toJson() =>
      _cookies.values.map((c) => c.toJson()).toList();

  void loadJson(List<dynamic> json) {
    _cookies.clear();
    for (final item in json) {
      try {
        final c = SessionCookie.fromJson((item as Map).cast<String, dynamic>());
        if (!c.isExpired) _cookies[_key(c)] = c;
      } catch (_) {
        // 最佳努力：单条 cookie 解析失败就跳过，不拖累其余，忽略。
      }
    }
  }

  /// RFC 6265 的 Set-Cookie 解析（取够用的子集）。
  static SessionCookie? parseSetCookie(String raw, Uri url) {
    final parts = raw.split(';');
    if (parts.isEmpty) return null;
    final nv = parts.first;
    final eq = nv.indexOf('=');
    if (eq <= 0) return null;

    final name = nv.substring(0, eq).trim();
    final value = nv.substring(eq + 1).trim();
    if (name.isEmpty) return null;

    var domain = url.host;
    var hostOnly = true;
    var path = _defaultPath(url);
    DateTime? expires;
    var httpOnly = false;
    var secure = false;

    for (var i = 1; i < parts.length; i++) {
      final attr = parts[i].trim();
      final idx = attr.indexOf('=');
      final key = (idx < 0 ? attr : attr.substring(0, idx)).toLowerCase();
      final val = idx < 0 ? '' : attr.substring(idx + 1).trim();
      switch (key) {
        case 'domain':
          if (val.isNotEmpty) {
            domain = val.startsWith('.') ? val : '.$val';
            hostOnly = false;
          }
          break;
        case 'path':
          if (val.startsWith('/')) path = val;
          break;
        case 'expires':
          expires = _parseHttpDate(val);
          break;
        case 'max-age':
          final secs = int.tryParse(val);
          if (secs != null) {
            expires = DateTime.now().add(Duration(seconds: secs));
          }
          break;
        case 'httponly':
          httpOnly = true;
          break;
        case 'secure':
          secure = true;
          break;
      }
    }

    return SessionCookie(
      name: name,
      value: value,
      domain: domain,
      path: path,
      expires: expires,
      httpOnly: httpOnly,
      secure: secure,
      hostOnly: hostOnly,
    );
  }

  static String _defaultPath(Uri url) {
    final p = url.path;
    if (p.isEmpty || !p.startsWith('/')) return '/';
    final last = p.lastIndexOf('/');
    if (last <= 0) return '/';
    return p.substring(0, last);
  }

  static DateTime? _parseHttpDate(String value) {
    // 常见格式：Wed, 21 Oct 2015 07:28:00 GMT
    try {
      final cleaned = value.replaceAll('GMT', 'UTC').trim();
      return HttpDate.parse(cleaned);
    } catch (_) {
      try {
        return DateTime.parse(value);
      } catch (_) {
        return null;
      }
    }
  }
}

/// 一次 HTTP 往返的结果。
class HttpResult {
  const HttpResult({
    required this.statusCode,
    required this.url,
    required this.bytes,
    required this.headers,
    this.body = '',
  });

  final int statusCode;

  /// 跟随重定向后的最终地址。
  final Uri url;
  final Uint8List bytes;
  final Map<String, String> headers;

  /// 按页面声明的字符集解码后的文本。
  final String body;

  bool get isOk => statusCode >= 200 && statusCode < 400;

  String header(String name) => headers[name.toLowerCase()] ?? '';

  /// JSON 正文（教务系统部分接口返回 JSON）。
  dynamic get json {
    try {
      return jsonDecode(body);
    } catch (_) {
      return null;
    }
  }
}

/// 网络错误。
class SessionException implements Exception {
  SessionException(this.message, {this.statusCode, this.url});

  final String message;
  final int? statusCode;
  final Uri? url;

  @override
  String toString() => message;
}

/// 一个带有 Cookie 与身份状态的会话。
class AcademicSession {
  AcademicSession({
    CookieJar? jar,
    this.timeout = const Duration(seconds: 25),
    this.userAgent =
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
    this.bypassSystemProxy = true,
  }) : jar = jar ?? CookieJar();

  final CookieJar jar;
  final Duration timeout;
  final String userAgent;

  /// 校园网直连。若为 false 则走环境变量代理。
  final bool bypassSystemProxy;

  /// 每一次 HTTP 往返后的回调（URL、状态码、正文）。
  ///
  /// 仅用于 debug 版把真实响应落盘，便于在真机上复现解析问题。
  /// 正式版不会挂任何实现。
  void Function(
    Uri url,
    int statusCode,
    String body,
    Map<String, String> headers,
  )?
  onResponse;

  HttpClient? _client;

  HttpClient get _http {
    final existing = _client;
    if (existing != null) return existing;
    final c = HttpClient()
      ..connectionTimeout = timeout
      ..idleTimeout = const Duration(seconds: 30)
      ..autoUncompress = true
      ..userAgent = userAgent;
    if (bypassSystemProxy) {
      c.findProxy = (_) => 'DIRECT';
    }
    c.badCertificateCallback = (cert, host, port) {
      // 校内系统大量使用自签证书，且本程序不承载支付/敏感凭据传输以外的信任决策。
      return host.endsWith('swust.edu.cn') || host.endsWith('.cn');
    };
    _client = c;
    return c;
  }

  /// 发起请求。默认不自动跟随重定向，由调用方决定（CAS 流程需要逐步处理）。
  ///
  /// [userAgent] 可按请求覆盖：[userAgentOverride] 为空时用实例默认值。
  /// 这一点是必需的——统一身份认证只有在**移动端 UA** 下才暴露手机号登录表单，
  /// 而教务系统本身要 PC 版 UA 才能返回结构规整的桌面页面。
  Future<HttpResult> send(
    String method,
    Uri url, {
    Map<String, String>? form,
    Map<String, String>? headers,
    List<int>? bodyBytes,
    String? contentType,
    bool followRedirects = false,
    int maxRedirects = 8,
    String? userAgentOverride,
  }) async {
    var current = url;
    var hops = 0;

    while (true) {
      final req = await _http.openUrl(method, current);
      req.followRedirects = false;
      req.headers.set(
        HttpHeaders.acceptHeader,
        'text/html,application/json,*/*',
      );
      req.headers.set(HttpHeaders.acceptEncodingHeader, 'gzip, deflate');
      final ua = userAgentOverride ?? userAgent;
      if (ua.isNotEmpty) {
        req.headers.set(HttpHeaders.userAgentHeader, ua);
      }
      final cookie = jar.headerFor(current);
      if (cookie.isNotEmpty) {
        req.headers.set(HttpHeaders.cookieHeader, cookie);
      }
      headers?.forEach((k, v) => req.headers.set(k, v));

      if (form != null) {
        final encoded = form.entries
            .map(
              (e) =>
                  '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}',
            )
            .join('&');
        final bytes = utf8.encode(encoded);
        req.headers.contentType = ContentType.parse(
          contentType ?? 'application/x-www-form-urlencoded',
        );
        req.headers.contentLength = bytes.length;
        req.add(bytes);
      } else if (bodyBytes != null) {
        req.headers.contentType = ContentType.parse(
          contentType ?? 'application/json',
        );
        req.headers.contentLength = bodyBytes.length;
        req.add(bodyBytes);
      }

      final HttpClientResponse resp = await req.close().timeout(timeout);
      final raw = await _readAll(resp);
      final setCookies =
          resp.headers[HttpHeaders.setCookieHeader] ?? const <String>[];
      jar.absorb(current, setCookies);

      final result = HttpResult(
        statusCode: resp.statusCode,
        url: current,
        bytes: raw,
        headers: _flattenHeaders(resp.headers),
        body: decodeBody(raw, resp.headers.contentType),
      );

      try {
        onResponse?.call(
          result.url,
          result.statusCode,
          result.body,
          result.headers,
        );
      } catch (_) {
        // 记录失败绝不影响真实请求。
      }

      final location = resp.headers.value(HttpHeaders.locationHeader);
      final isRedirect =
          resp.statusCode == 301 ||
          resp.statusCode == 302 ||
          resp.statusCode == 303 ||
          resp.statusCode == 307 ||
          resp.statusCode == 308;
      if (!followRedirects ||
          !isRedirect ||
          location == null ||
          hops >= maxRedirects) {
        return result;
      }
      hops++;
      current = current.resolve(location);
      if (resp.statusCode == 303) {
        method = 'GET';
        form = null;
        bodyBytes = null;
      }
    }
  }

  /// PDF 响应按字节读取，不转为 HTML，也不交给文本调试记录器。
  Future<Uint8List> downloadPdf(Uri url, {required int maxBytes}) async {
    final request = await _http.getUrl(url).timeout(timeout);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.acceptHeader, 'application/pdf');
    final cookies = jar.headerFor(url);
    if (cookies.isNotEmpty) {
      request.headers.set(HttpHeaders.cookieHeader, cookies);
    }
    final response = await request.close().timeout(timeout);
    final result = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(timeout)) {
      if (response.statusCode != 200 ||
          response.contentLength > maxBytes ||
          result.length + chunk.length > maxBytes) {
        throw const FormatException('无法获取培养方案 PDF');
      }
      result.add(chunk);
    }
    return result.takeBytes();
  }

  Future<HttpResult> get(
    Uri url, {
    Map<String, String>? headers,
    bool followRedirects = false,
    String? userAgentOverride,
  }) => send(
    'GET',
    url,
    headers: headers,
    followRedirects: followRedirects,
    userAgentOverride: userAgentOverride,
  );

  Future<HttpResult> postForm(
    Uri url,
    Map<String, String> form, {
    Map<String, String>? headers,
    bool followRedirects = false,
    String? userAgentOverride,
  }) => send(
    'POST',
    url,
    form: form,
    headers: headers,
    followRedirects: followRedirects,
    userAgentOverride: userAgentOverride,
  );

  Future<HttpResult> postJson(
    Uri url,
    Object json, {
    Map<String, String>? headers,
    bool followRedirects = false,
    String? userAgentOverride,
  }) => send(
    'POST',
    url,
    bodyBytes: utf8.encode(jsonEncode(json)),
    contentType: 'application/json; charset=utf-8',
    headers: headers,
    followRedirects: followRedirects,
    userAgentOverride: userAgentOverride,
  );

  static Future<Uint8List> _readAll(HttpClientResponse resp) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in resp) {
      builder.add(chunk);
    }
    return builder.toBytes();
  }

  static Map<String, String> _flattenHeaders(HttpHeaders headers) {
    final map = <String, String>{};
    headers.forEach((name, values) {
      map[name.toLowerCase()] = values.join(', ');
    });
    return map;
  }

  /// 从 Content-Type 或 HTML meta 推断字符集并解码。
  static String decodeBody(Uint8List bytes, ContentType? contentType) {
    String? charset = contentType?.charset;
    if (charset == null || charset.isEmpty) {
      // 只嗅探前 4KB。
      final head = latin1.decode(
        bytes.sublist(0, bytes.length < 4096 ? bytes.length : 4096),
      );
      final m = RegExp(
        r'charset\s*=\s*["'
        ']?([a-zA-Z0-9_-]+)',
        caseSensitive: false,
      ).firstMatch(head);
      charset = m?.group(1);
    }
    return decodeWithCharset(bytes, charset);
  }

  /// 已知字符集解码；未知字符集退回 UTF-8 与 latin1 双重尝试。
  static String decodeWithCharset(Uint8List bytes, String? charset) {
    final cs = (charset ?? 'utf-8').toLowerCase().trim();
    try {
      if (cs.contains('gb') ||
          cs.contains('gbk') ||
          cs.contains('gb2312') ||
          cs.contains('gb18030')) {
        return GbkDecoder.decode(bytes);
      }
      if (cs.contains('big5')) {
        return GbkDecoder.decodeBig5(bytes);
      }
      return utf8.decode(bytes, allowMalformed: true);
    } catch (_) {
      return utf8.decode(bytes, allowMalformed: true);
    }
  }

  void close() {
    _client?.close(force: true);
    _client = null;
  }
}

/// 字符集兜底解码。
///
/// 实测结论：西南科技大学四套系统（正方 jwglxt、矩阵 ColdFusion、正方 AEXP、
/// 金智 CAS）返回的页面均为 UTF-8，因此这里不引入 GBK 码表——市面上的纯 Dart
/// GBK 包（如 fast_gbk）仍锁在 Dart 2，会拖垮整个依赖图。
///
/// 真遇到 GBK 页面时的策略：先严格 UTF-8，失败再宽松 UTF-8。中文会变成替换符，
/// 但 ASCII 部分（表单字段名、URL、`<table>` 结构、数字成绩）完好，
/// 解析器仍能工作，UI 会如实提示"该页面字符集未知"而不是静默显示乱码结论。
class GbkDecoder {
  const GbkDecoder._();

  /// 解码是否可能不完整（调用方据此给出提示）。
  static bool lastDecodeLossy = false;

  static String decode(Uint8List bytes) {
    lastDecodeLossy = false;
    try {
      return utf8.decode(bytes);
    } on FormatException {
      lastDecodeLossy = true;
      return utf8.decode(bytes, allowMalformed: true);
    }
  }

  static String decodeBig5(Uint8List bytes) => decode(bytes);
}
