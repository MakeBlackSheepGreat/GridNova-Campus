/// DeepSeek 官方账号登录：复刻 DeepSeek Harness 的 PKCE + 回环回调授权流程。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import 'agent_types.dart';

const String deepSeekPlatformOrigin = 'https://platform.deepseek.com';
const String deepSeekHarnessOrigin = 'https://harness.deepseek.com';
const String deepSeekInferenceOrigin = 'https://api.deepseek.com';
const String deepSeekAccountMessagesEndpoint =
    'https://api.deepseek.com/anthropic/v1/messages';
const String deepSeekAccountModelsEndpoint = 'https://api.deepseek.com/models';
const String deepSeekAccountTokenHeader = 'x-dsh-auth-token';

/// 客户端版本号，跟随 DSH `@deepseek-ai/dsh-deepseek-account` 包版本。
const String deepSeekHarnessVersion = '0.4.0-rc.1';

const AgentException _accountProtocolError = AgentException(
  'DEEPSEEK_ACCOUNT_PROTOCOL',
  'DeepSeek 平台返回了无法识别的登录响应',
);
const AgentException _accountCancelledError = AgentException(
  'DEEPSEEK_ACCOUNT_CANCELLED',
  '已取消 DeepSeek 账号登录',
);
const AgentException _accountExpiredError = AgentException(
  'DEEPSEEK_ACCOUNT_EXPIRED',
  'DeepSeek 账号登录已过期，请重试',
);
const AgentException _accountNoResponseError = AgentException(
  'DEEPSEEK_ACCOUNT_NO_RESPONSE',
  '无法连接 DeepSeek 平台，请检查网络',
);
const AgentException _accountRateLimitedError = AgentException(
  'DEEPSEEK_ACCOUNT_RATE_LIMITED',
  '请求过于频繁，请稍后重试',
);

final RegExp _tokenPattern = RegExp(r'^[\x21-\x7e]+$');
final RegExp _uuidPattern = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
  r'[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

/// 是否属于账号 token 被平台拒绝（HTTP 401 或业务码 40003）的失效错误。
bool isDeepSeekAccountAuthError(AgentException error) =>
    error.code == 'DEEPSEEK_ACCOUNT_EXPIRED';

class DeepSeekAccountSession {
  const DeepSeekAccountSession({
    required this.token,
    required this.issuer,
    this.userId,
    this.name,
    this.contact,
  });

  final String token;
  final String issuer;
  final String? userId;
  final String? name;
  final String? contact;

  Map<String, Object?> toJson() => {
    'version': 1,
    'token': token,
    'issuer': issuer,
    if (userId != null) 'userId': userId,
    if (name != null) 'name': name,
    if (contact != null) 'contact': contact,
  };

  static DeepSeekAccountSession? fromJson(Object? raw) {
    if (raw is! Map) return null;
    if (raw['version'] != 1) return null;
    final token = raw['token'];
    final issuer = raw['issuer'];
    if (token is! String ||
        token.isEmpty ||
        !_tokenPattern.hasMatch(token) ||
        issuer is! String ||
        issuer.isEmpty) {
      return null;
    }
    return DeepSeekAccountSession(
      token: token,
      issuer: issuer,
      userId: raw['userId'] is String ? raw['userId'] as String : null,
      name: raw['name'] is String ? raw['name'] as String : null,
      contact: raw['contact'] is String ? raw['contact'] as String : null,
    );
  }
}

class DeepSeekAccountProfile {
  const DeepSeekAccountProfile({
    this.id,
    this.name,
    this.contact,
    this.avatarUrl,
  });

  final String? id;
  final String? name;
  final String? contact;
  final String? avatarUrl;
}

/// 账号余额概览；平台没有返回的字段保持 null。
class DeepSeekAccountBalance {
  const DeepSeekAccountBalance({
    this.currency,
    this.total,
    this.granted,
    this.toppedUp,
  });

  final String? currency;
  final String? total;
  final String? granted;
  final String? toppedUp;

  bool get isEmpty =>
      currency == null && total == null && granted == null && toppedUp == null;
}

abstract interface class DeepSeekAccountStore {
  Future<DeepSeekAccountSession?> read();
  Future<void> write(DeepSeekAccountSession session);
  Future<void> delete();
  Future<String> deviceId();
}

/// 打开系统浏览器的抽象入口；生产用 url_launcher，测试用内存实现。
typedef DeepSeekBrowserLauncher = Future<bool> Function(Uri uri);

class MemoryDeepSeekAccountStore implements DeepSeekAccountStore {
  DeepSeekAccountSession? _session;
  String? _deviceId;

  @override
  Future<DeepSeekAccountSession?> read() async => _session;

  @override
  Future<void> write(DeepSeekAccountSession session) async {
    _session = session;
  }

  @override
  Future<void> delete() async {
    _session = null;
  }

  @override
  Future<String> deviceId() async => _deviceId ??= _generateUuidV4();
}

class DeviceDeepSeekAccountStore implements DeepSeekAccountStore {
  DeviceDeepSeekAccountStore({
    FlutterSecureStorage? storage,
    Directory? directory,
  }) : _storage = storage ?? const FlutterSecureStorage(),
       _directory = directory;

  final FlutterSecureStorage _storage;
  final Directory? _directory;
  static const String _sessionKey = 'gridnova_campus.deepseek_account.v1';
  static const String _deviceKey = 'gridnova_campus.deepseek_account.device.v1';

  bool get _isOhos => Platform.operatingSystem == 'ohos';

  Future<Directory> _resolveDirectory() async {
    if (_directory != null) return _directory;
    final base = await getApplicationSupportDirectory();
    final directory = Directory(
      '${base.path}${Platform.pathSeparator}gridnova_campus',
    );
    if (!await directory.exists()) await directory.create(recursive: true);
    return directory;
  }

  Future<File> _file(String key) async {
    final directory = await _resolveDirectory();
    return File('${directory.path}${Platform.pathSeparator}$key.txt');
  }

  Future<String?> _readValue(String key) async {
    try {
      if (_isOhos) {
        final file = await _file(key);
        if (!await file.exists()) return null;
        final value = (await file.readAsString()).trim();
        return value.isEmpty ? null : value;
      }
      final value = await _storage.read(key: key);
      return (value == null || value.trim().isEmpty) ? null : value.trim();
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeValue(String key, String value) async {
    if (_isOhos) {
      final file = await _file(key);
      if (value.isEmpty) {
        if (await file.exists()) await file.delete();
      } else {
        await file.writeAsString(value, flush: true);
      }
      return;
    }
    if (value.isEmpty) {
      await _storage.delete(key: key);
    } else {
      await _storage.write(key: key, value: value);
    }
  }

  @override
  Future<DeepSeekAccountSession?> read() async {
    final raw = await _readValue(_sessionKey);
    if (raw == null) return null;
    try {
      return DeepSeekAccountSession.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(DeepSeekAccountSession session) =>
      _writeValue(_sessionKey, jsonEncode(session.toJson()));

  @override
  Future<void> delete() => _writeValue(_sessionKey, '');

  @override
  Future<String> deviceId() async {
    final existing = await _readValue(_deviceKey);
    if (existing != null && _uuidPattern.hasMatch(existing)) return existing;
    final generated = _generateUuidV4();
    await _writeValue(_deviceKey, generated);
    return generated;
  }
}

class DeepSeekAccountSignInAttempt {
  DeepSeekAccountSignInAttempt({
    required this.authorizeUrl,
    required this.future,
    this.expiresAt,
    required Future<void> Function() cancel,
  }) : _cancel = cancel;

  final Uri authorizeUrl;
  final Future<DeepSeekAccountSession> future;

  /// 授权页失效时刻：取 `auth_init` 返回的 `expires_in` 与 `attemptTimeout` 的较小者。
  /// UI 用它算「剩余 mm:ss」，比按 `attemptTimeout` 猜更准。
  /// 测试替身可以不提供，此时 UI 回退到 `attemptTimeout`。
  final DateTime? expiresAt;
  final Future<void> Function() _cancel;

  Future<void> cancel() => _cancel();
}

class DeepSeekAccountClient {
  DeepSeekAccountClient({
    required this.store,
    Uri? platformOrigin,
    Uri? inferenceOrigin,
    this.clientVersion = deepSeekHarnessVersion,
    String? clientPlatform,
    this.allowLoopbackHttp = false,
    this.requestTimeout = const Duration(seconds: 30),
    this.attemptTimeout = const Duration(minutes: 10),
    this.rateLimitRetryDelay = const Duration(seconds: 1),
  }) : platformOrigin = platformOrigin ?? Uri.parse(deepSeekPlatformOrigin),
       inferenceOrigin = inferenceOrigin ?? Uri.parse(deepSeekInferenceOrigin),
       _clientPlatform = clientPlatform;

  final DeepSeekAccountStore store;
  final Uri platformOrigin;
  final Uri inferenceOrigin;
  final String clientVersion;
  final String? _clientPlatform;
  final bool allowLoopbackHttp;
  final Duration requestTimeout;
  final Duration attemptTimeout;

  /// auth_init 被限流后的一次性退避时长（不做无限重试）。
  final Duration rateLimitRetryDelay;

  String get clientPlatform => _clientPlatform ?? defaultClientPlatform();

  static String defaultClientPlatform() {
    switch (Platform.operatingSystem) {
      case 'windows':
        return 'desktop-win';
      case 'macos':
        return 'desktop-mac';
      case 'linux':
        return 'desktop-linux';
      default:
        return 'web';
    }
  }

  String get _loginSource =>
      clientPlatform.startsWith('desktop-') ? 'desktop' : 'web';

  String get _wireLocale {
    try {
      return Platform.localeName.toLowerCase().startsWith('zh')
          ? 'zh_CN'
          : 'en_US';
    } catch (_) {
      return 'zh_CN';
    }
  }

  Map<String, String> _platformClientHeaders() => {
    'x-client-bundle-id': '',
    'x-client-platform': clientPlatform,
    'x-client-version': clientVersion,
    'x-client-locale': _wireLocale,
    'x-client-timezone-offset': '${DateTime.now().timeZoneOffset.inSeconds}',
  };

  Map<String, String> _inferenceHeaders(String token) => {
    'x-client-platform': clientPlatform,
    'x-client-version': clientVersion,
    deepSeekAccountTokenHeader: token,
  };

  Future<DeepSeekAccountSignInAttempt> startSignIn() async {
    final verifier = _randomBase64Url(32);
    final state = _randomBase64Url(32);
    final challenge = base64UrlEncode(
      sha256.convert(utf8.encode(verifier)).bytes,
    ).replaceAll('=', '');
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final callbackOrigin = 'http://127.0.0.1:${server.port}';
    final redirectUri = '$callbackOrigin/oauth/callback';
    final codeCompleter = Completer<String>();
    final resultCompleter = Completer<DeepSeekAccountSession>();
    resultCompleter.future.ignore();
    HttpResponse? pendingResponse;
    var cancelled = false;
    var cleanedUp = false;
    StreamSubscription<HttpRequest>? subscription;

    Future<void> cleanup() async {
      if (cleanedUp) return;
      cleanedUp = true;
      try {
        await subscription?.cancel();
      } catch (_) {}
      try {
        await server.close(force: true);
      } catch (_) {}
    }

    Future<void> respond(
      HttpResponse response,
      int statusCode,
      String body,
    ) async {
      try {
        response.statusCode = statusCode;
        response.headers.contentType = ContentType.html;
        response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
        response.write(body);
        await response.close();
      } catch (_) {}
    }

    // 平台没有 auth_cancel 端点：取消完全是本地行为，只关服务器并丢弃本次尝试。
    Future<void> cancel() async {
      if (cancelled || resultCompleter.isCompleted) return;
      cancelled = true;
      if (!codeCompleter.isCompleted) {
        codeCompleter.completeError(_accountCancelledError);
      }
      if (!resultCompleter.isCompleted) {
        resultCompleter.completeError(_accountCancelledError);
      }
      final response = pendingResponse;
      pendingResponse = null;
      if (response != null) {
        try {
          response.statusCode = HttpStatus.noContent;
          await response.close();
        } catch (_) {}
      }
      await cleanup();
    }

    subscription = server.listen((request) async {
      if (request.method != 'GET' || request.uri.path != '/oauth/callback') {
        await respond(request.response, HttpStatus.notFound, _html('未找到页面'));
        return;
      }
      final codes = request.uri.queryParametersAll['code'] ?? const <String>[];
      final states =
          request.uri.queryParametersAll['state'] ?? const <String>[];
      if (codes.length != 1 ||
          states.length != 1 ||
          codes.single.isEmpty ||
          !_constantTimeEquals(states.single, state)) {
        await respond(
          request.response,
          HttpStatus.badRequest,
          _html('登录回调无效，请返回应用重试。'),
        );
        return;
      }
      if (cancelled || pendingResponse != null || codeCompleter.isCompleted) {
        await respond(
          request.response,
          HttpStatus.gone,
          _html('本次登录已结束，请返回应用重新发起登录。'),
        );
        return;
      }
      pendingResponse = request.response;
      codeCompleter.complete(codes.single);
    });

    Uri authorizeUrl;
    int expiresIn;
    try {
      final initRaw = await _postAuthInitWithRetry({
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
        'state': state,
        'redirect_uri': redirectUri,
        'locale': _wireLocale,
        'login_source': _loginSource,
      });
      final init = _unwrapEnvelope(initRaw);
      if (init is! Map) throw _accountProtocolError;
      final map = init.cast<String, Object?>();
      final rawAuthorizeUrl = map['authorize_url'];
      final rawAuthorizeId = map['authorize_id'];
      final rawExpiresIn = map['expires_in'];
      if (rawAuthorizeUrl is! String ||
          rawAuthorizeId is! String ||
          rawAuthorizeId.isEmpty ||
          rawExpiresIn is! num ||
          rawExpiresIn <= 0) {
        throw _accountProtocolError;
      }
      authorizeUrl = _validatePlatformUrl(rawAuthorizeUrl, '/dsh/authorize');
      expiresIn = rawExpiresIn.toInt();
    } catch (_) {
      await cleanup();
      rethrow;
    }

    final waitSeconds = min(expiresIn, attemptTimeout.inSeconds);
    final maxWait = Duration(seconds: waitSeconds < 1 ? 1 : waitSeconds);
    final expiresAt = DateTime.now().add(maxWait);

    unawaited(() async {
      try {
        final code = await codeCompleter.future.timeout(maxWait);
        if (cancelled) return;
        final exchangeRaw = await _postPlatformJson('auth_exchange', {
          'code': code,
          'code_verifier': verifier,
          'redirect_uri': redirectUri,
          'device_id': await store.deviceId(),
          'device_model': _deviceModel(),
          'os_version': _osVersion(),
        });
        final exchange = _unwrapEnvelope(exchangeRaw);
        if (exchange is! Map) throw _accountProtocolError;
        final map = exchange.cast<String, Object?>();
        final token = map['token'];
        final authorizedUrlRaw = map['authorized_url'];
        if (token is! String ||
            token.isEmpty ||
            !_tokenPattern.hasMatch(token) ||
            authorizedUrlRaw is! String) {
          throw _accountProtocolError;
        }
        if (token.startsWith('dsh_mock_')) {
          throw _accountProtocolError;
        }
        final issuer = Uri.tryParse(platformOrigin.origin);
        if (issuer == null || issuer.host.isEmpty) {
          throw _accountProtocolError;
        }
        if (!allowLoopbackHttp &&
            (issuer.host == 'localhost' ||
                issuer.host == '127.0.0.1' ||
                issuer.host == '::1')) {
          throw _accountProtocolError;
        }
        final profile = _parseProfile(map['user']);
        final session = DeepSeekAccountSession(
          token: token,
          issuer: platformOrigin.origin,
          userId: profile?.id,
          name: profile?.name,
          contact: profile?.contact,
        );
        if (cancelled) return;
        await store.write(session);
        if (cancelled) {
          try {
            await store.delete();
          } catch (_) {}
          return;
        }
        final response = pendingResponse;
        pendingResponse = null;
        if (response != null) {
          try {
            final completionUrl = _validatePlatformUrl(
              authorizedUrlRaw,
              '/dsh/authorized',
              loginSource: _loginSource,
            );
            response.statusCode = HttpStatus.found;
            response.headers.set(
              HttpHeaders.locationHeader,
              completionUrl.toString(),
            );
            response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
            await response.close();
          } catch (_) {
            await respond(
              response,
              HttpStatus.ok,
              _html('DeepSeek 登录成功，请返回应用。'),
            );
          }
        }
        if (!resultCompleter.isCompleted) resultCompleter.complete(session);
      } on TimeoutException {
        if (!cancelled && !resultCompleter.isCompleted) {
          resultCompleter.completeError(_accountExpiredError);
        }
        final response = pendingResponse;
        pendingResponse = null;
        if (response != null) {
          await respond(
            response,
            HttpStatus.ok,
            _html('DeepSeek 登录已过期，请返回应用重新发起登录。'),
          );
        }
      } on AgentException catch (error) {
        if (!cancelled && !resultCompleter.isCompleted) {
          resultCompleter.completeError(error);
        }
        final response = pendingResponse;
        pendingResponse = null;
        if (response != null) {
          await respond(
            response,
            HttpStatus.ok,
            _html('DeepSeek 登录失败，请返回应用重试。'),
          );
        }
      } catch (_) {
        if (!cancelled && !resultCompleter.isCompleted) {
          resultCompleter.completeError(_accountProtocolError);
        }
        final response = pendingResponse;
        pendingResponse = null;
        if (response != null) {
          await respond(
            response,
            HttpStatus.ok,
            _html('DeepSeek 登录失败，请返回应用重试。'),
          );
        }
      } finally {
        await cleanup();
      }
    }());

    return DeepSeekAccountSignInAttempt(
      authorizeUrl: authorizeUrl,
      future: resultCompleter.future,
      expiresAt: expiresAt,
      cancel: cancel,
    );
  }

  Future<DeepSeekAccountProfile?> fetchProfile(String token) async {
    try {
      final raw = await _requestJson(
        Uri.parse('${platformOrigin.origin}/auth-api/v0/users/current'),
        method: 'GET',
        headers: {
          ..._platformClientHeaders(),
          deepSeekAccountTokenHeader: token,
        },
      );
      return _parseProfile(_unwrapEnvelope(raw));
    } on AgentException catch (error) {
      if (isDeepSeekAccountAuthError(error)) rethrow;
      return null;
    } catch (_) {
      return null;
    }
  }

  /// 查询账号余额；平台不返回可识别字段时返回 null，不向 UI 抛异常。
  Future<DeepSeekAccountBalance?> fetchBalance(String token) async {
    try {
      final raw = await _requestJson(
        Uri.parse('${platformOrigin.origin}/api/v0/users/get_user_summary'),
        method: 'GET',
        headers: {
          ..._platformClientHeaders(),
          deepSeekAccountTokenHeader: token,
        },
      );
      return _parseBalance(_balancePayload(raw));
    } on AgentException catch (error) {
      if (isDeepSeekAccountAuthError(error)) rethrow;
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<List<String>> listModels(String token) async {
    final raw = await _requestJson(
      Uri.parse('${inferenceOrigin.origin}/models'),
      method: 'GET',
      headers: {'accept': 'application/json', ..._inferenceHeaders(token)},
    );
    final data = raw['data'];
    if (data is! List) throw _accountProtocolError;
    final ids = <String>[];
    for (final item in data) {
      if (item is Map) {
        final id = item['id'];
        if (id is String && id.isNotEmpty) ids.add(id);
      }
    }
    if (ids.isEmpty) throw _accountProtocolError;
    return List.unmodifiable(ids);
  }

  Future<void> signOut() async {
    final session = await store.read();
    await store.delete();
    if (session == null) return;
    try {
      await _requestJson(
        Uri.parse('${platformOrigin.origin}/auth-api/v0/users/logout'),
        method: 'POST',
        headers: {
          ..._platformClientHeaders(),
          deepSeekAccountTokenHeader: session.token,
        },
        timeout: const Duration(seconds: 10),
      );
    } catch (_) {
      // 本地凭据已删除；远端撤销失败不恢复本地登录态。
    }
  }

  Future<Map<String, String>?> headersFor(
    AgentProvider provider,
    Uri endpoint,
  ) async {
    if (provider != AgentProvider.deepseek) return null;
    final session = await store.read();
    if (session == null) return null;
    if (session.issuer != platformOrigin.origin) return null;
    if (!_sameOrigin(endpoint, inferenceOrigin)) return null;
    return _inferenceHeaders(session.token);
  }

  /// 该端点是否属于当前账号凭据允许发送的官方推理来源。
  bool isOfficialInferenceEndpoint(Uri endpoint) =>
      _sameOrigin(endpoint, inferenceOrigin);

  Future<Map<String, Object?>> _postPlatformJson(
    String method,
    Object? body, {
    Duration? timeout,
  }) {
    return _requestJson(
      Uri.parse('${platformOrigin.origin}/auth-api/v0/dsh/$method'),
      method: 'POST',
      headers: _platformClientHeaders(),
      body: body,
      timeout: timeout,
    );
  }

  /// auth_init 被平台限流（HTTP 429）时退避后重试一次，不做无限重试。
  Future<Map<String, Object?>> _postAuthInitWithRetry(Object? body) async {
    try {
      return await _postPlatformJson('auth_init', body);
    } on AgentException catch (error) {
      if (error.code != 'DEEPSEEK_ACCOUNT_RATE_LIMITED') rethrow;
      await Future<void>.delayed(rateLimitRetryDelay);
      return _postPlatformJson('auth_init', body);
    }
  }

  Future<Map<String, Object?>> _requestJson(
    Uri uri, {
    required String method,
    Map<String, String> headers = const {},
    Object? body,
    Duration? timeout,
  }) async {
    _validateEndpoint(uri);
    final effectiveTimeout = timeout ?? requestTimeout;
    final client = HttpClient()..connectionTimeout = effectiveTimeout;
    try {
      final request = await client
          .openUrl(method, uri)
          .timeout(effectiveTimeout);
      request.followRedirects = false;
      request.maxRedirects = 0;
      headers.forEach(request.headers.set);
      if (body != null) {
        final bytes = utf8.encode(jsonEncode(body));
        if (bytes.length > 64 * 1024) throw _accountProtocolError;
        request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
        request.contentLength = bytes.length;
        request.add(bytes);
      }
      final response = await request.close().timeout(effectiveTimeout);
      final statusCode = response.statusCode;
      final bytes = <int>[];
      await for (final chunk in response.timeout(effectiveTimeout)) {
        bytes.addAll(chunk);
        if (bytes.length > 64 * 1024) throw _accountProtocolError;
      }
      if (statusCode == HttpStatus.unauthorized) throw _accountExpiredError;
      if (statusCode == 429) throw _accountRateLimitedError;
      if (statusCode < 200 || statusCode >= 300) {
        throw _accountNetworkError(statusCode);
      }
      final Object? decoded;
      try {
        decoded = jsonDecode(utf8.decode(bytes));
      } catch (_) {
        throw _accountProtocolError;
      }
      if (decoded is! Map) throw _accountProtocolError;
      final map = decoded.cast<String, Object?>();
      final code = map['code'];
      if (code is num && code == 40003) throw _accountExpiredError;
      return map;
    } on AgentException {
      rethrow;
    } on TimeoutException {
      throw _accountNoResponseError;
    } on HandshakeException {
      throw _accountNoResponseError;
    } catch (_) {
      throw _accountNoResponseError;
    } finally {
      client.close(force: true);
    }
  }

  void _validateEndpoint(Uri uri) {
    if (uri.userInfo.isNotEmpty || uri.hasFragment || uri.host.isEmpty) {
      throw _accountProtocolError;
    }
    if (uri.scheme == 'https') return;
    if (allowLoopbackHttp && uri.scheme == 'http' && _isLoopback(uri.host)) {
      return;
    }
    throw _accountProtocolError;
  }

  Uri _validatePlatformUrl(
    String raw,
    String expectedPath, {
    String? loginSource,
  }) {
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        uri.path != expectedPath ||
        !_sameOrigin(uri, platformOrigin)) {
      throw _accountProtocolError;
    }
    if (uri.scheme != 'https' &&
        !(allowLoopbackHttp && uri.scheme == 'http' && _isLoopback(uri.host))) {
      throw _accountProtocolError;
    }
    if (loginSource == null) return uri;
    return uri.replace(
      queryParameters: {...uri.queryParameters, 'login_source': loginSource},
    );
  }
}

/// 只在官方推理来源发送账号 token，其他主机保持原有 API Key 流程。
class DeepSeekAccountAuthHeaders implements AgentRequestAuthProvider {
  DeepSeekAccountAuthHeaders({required this.client, required this.endpoint});

  final DeepSeekAccountClient client;
  final Uri endpoint;

  @override
  Future<Map<String, String>?> headersFor(
    AgentProvider provider,
    Uri requestedEndpoint,
  ) async {
    if (provider != AgentProvider.deepseek) return null;
    if (!client.isOfficialInferenceEndpoint(requestedEndpoint)) return null;
    if (requestedEndpoint.origin != endpoint.origin) return null;
    return client.headersFor(provider, requestedEndpoint);
  }
}

Object? _unwrapEnvelope(Map<String, Object?> raw) {
  final code = raw['code'];
  final data = raw['data'];
  if (code != 0 || data is! Map) throw _accountProtocolError;
  final map = data.cast<String, Object?>();
  final bizCode = map['biz_code'];
  if (bizCode != 0) {
    // biz_msg 可能带上后端内部信息：只保留业务码，不向用户展示平台文案。
    if (bizCode is num && bizCode == 40003) throw _accountExpiredError;
    throw AgentException(
      'DEEPSEEK_ACCOUNT_PROTOCOL',
      'DeepSeek 平台拒绝了本次请求（biz_code $bizCode）',
    );
  }
  return map['biz_data'];
}

AgentException _accountNetworkError(int statusCode) => AgentException(
  'DEEPSEEK_ACCOUNT_NETWORK',
  'DeepSeek 平台请求失败（HTTP $statusCode）',
);

/// 余额接口既可能包在统一信封里，也可能直接返回业务 JSON。
Object? _balancePayload(Map<String, Object?> raw) {
  if (raw.containsKey('code') || raw.containsKey('data')) {
    return _unwrapEnvelope(raw);
  }
  return raw;
}

DeepSeekAccountBalance? _parseBalance(Object? raw) {
  Object? payload = raw;
  if (payload is List) {
    payload = payload.isEmpty ? null : payload.first;
  }
  if (payload is! Map) return null;
  final map = payload.cast<String, Object?>();
  Map<String, Object?>? source;
  final infos = map['balance_infos'];
  if (infos is List) {
    for (final item in infos) {
      if (item is Map) {
        source = item.cast<String, Object?>();
        break;
      }
    }
  }
  source ??= map;
  final balance = DeepSeekAccountBalance(
    currency: _stringField(source, const ['currency']),
    total: _stringField(source, const [
      'total_balance',
      'totalBalance',
      'total_available_amount',
      'total',
    ]),
    granted: _stringField(source, const [
      'granted_balance',
      'grantedBalance',
      'granted',
    ]),
    toppedUp: _stringField(source, const [
      'topped_up_balance',
      'toppedUpBalance',
      'topped_up',
      'toppedUp',
    ]),
  );
  return balance.isEmpty ? null : balance;
}

String? _stringField(Map<String, Object?> map, List<String> keys) {
  for (final key in keys) {
    final value = map[key];
    if (value is String && value.trim().isNotEmpty) return value.trim();
    if (value is num) return value.toString();
  }
  return null;
}

DeepSeekAccountProfile? _parseProfile(Object? raw) {
  if (raw is! Map) return null;
  final id = raw['id'];
  final identity = raw['id_profile'];
  String? name;
  String? avatarUrl;
  if (identity is Map) {
    final rawName = identity['name'];
    if (rawName is String) name = rawName;
    final rawAvatar = identity['picture'];
    if (rawAvatar is String && rawAvatar.isNotEmpty) avatarUrl = rawAvatar;
  }
  String? contact;
  for (final key in const ['mobile', 'mobile_number', 'email']) {
    final value = raw[key];
    if (value is String && value.isNotEmpty) {
      contact = value;
      break;
    }
  }
  return DeepSeekAccountProfile(
    id: id is String ? id : null,
    name: name,
    contact: contact,
    avatarUrl: avatarUrl,
  );
}

String _deviceModel() {
  return switch (Platform.operatingSystem) {
    'windows' => 'win32',
    'macos' => 'darwin',
    final other => other,
  };
}

String _osVersion() =>
    '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';

bool _isLoopback(String host) =>
    host == 'localhost' || host == '127.0.0.1' || host == '::1';

bool _sameOrigin(Uri a, Uri b) =>
    a.scheme == b.scheme &&
    a.host.toLowerCase() == b.host.toLowerCase() &&
    a.port == b.port;

bool _constantTimeEquals(String a, String b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var index = 0; index < a.length; index++) {
    diff |= a.codeUnitAt(index) ^ b.codeUnitAt(index);
  }
  return diff == 0;
}

String _randomBase64Url(int length) {
  final random = Random.secure();
  final bytes = List<int>.generate(length, (_) => random.nextInt(256));
  return base64UrlEncode(bytes).replaceAll('=', '');
}

String _generateUuidV4() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  String hex(int value) => value.toRadixString(16).padLeft(2, '0');
  final text = bytes.map(hex).join();
  return '${text.substring(0, 8)}-${text.substring(8, 12)}-'
      '${text.substring(12, 16)}-${text.substring(16, 20)}-'
      '${text.substring(20)}';
}

String _html(String message) =>
    '<!doctype html><html lang="zh-CN"><meta charset="utf-8">'
    '<title>DeepSeek 账号登录</title>'
    '<body style="font-family:sans-serif;padding:32px">'
    '<p>$message</p>'
    '<script>try{window.close()}catch(e){}</script>'
    '</body></html>';
