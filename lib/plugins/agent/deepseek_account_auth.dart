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
const String deepSeekHarnessVersion = '0.3.0-rc.5';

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

final RegExp _tokenPattern = RegExp(r'^[\x21-\x7e]+$');
final RegExp _uuidPattern = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
  r'[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

/// 是否属于账号 token 被平台拒绝（HTTP 401 或业务码 40003）的失效错误。
bool isDeepSeekAccountAuthError(AgentException error) =>
    error.code == 'DEEPSEEK_ACCOUNT_HTTP_401' ||
    error.code == 'DEEPSEEK_ACCOUNT_BIZ_40003';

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
    required Future<void> Function() cancel,
  }) : _cancel = cancel;

  final Uri authorizeUrl;
  final Future<DeepSeekAccountSession> future;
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
  }) : platformOrigin = platformOrigin ?? Uri.parse(deepSeekPlatformOrigin),
       inferenceOrigin = inferenceOrigin ?? Uri.parse(deepSeekInferenceOrigin),
       _clientPlatform = clientPlatform,
       _browserHeaders = {
         'user-agent':
             'DeepSeekGridNova/$clientVersion (+https://api.deepseek.com)',
       };

  final DeepSeekAccountStore store;
  final Uri platformOrigin;
  final Uri inferenceOrigin;
  final String clientVersion;
  final String? _clientPlatform;
  final bool allowLoopbackHttp;
  final Duration requestTimeout;
  final Duration attemptTimeout;
  final Map<String, String> _browserHeaders;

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
    var authorizeId = '';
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

    void cancelRemote() {
      if (authorizeId.isEmpty) return;
      unawaited(
        _postPlatformJson(
          'auth_cancel',
          {'authorize_id': authorizeId, 'code_verifier': verifier},
          timeout: const Duration(seconds: 10),
        ).catchError((_) => <String, Object?>{}),
      );
    }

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
      cancelRemote();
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
      final initRaw = await _postPlatformJson('auth_init', {
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
        'state': state,
        'redirect_uri': redirectUri,
        'locale': _wireLocale,
        'login_source': _loginSource,
      }, extraHeaders: _browserHeaders);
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
      authorizeId = rawAuthorizeId;
      authorizeUrl = _validatePlatformUrl(rawAuthorizeUrl, '/dsh/authorize');
      expiresIn = rawExpiresIn.toInt();
    } catch (_) {
      await cleanup();
      rethrow;
    }

    final waitSeconds = min(expiresIn, attemptTimeout.inSeconds);
    final maxWait = Duration(seconds: waitSeconds < 1 ? 1 : waitSeconds);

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
        }, extraHeaders: _browserHeaders);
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
        cancelRemote();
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
    Map<String, String> extraHeaders = const {},
  }) {
    return _requestJson(
      Uri.parse('${platformOrigin.origin}/auth-api/v0/dsh/$method'),
      method: 'POST',
      headers: {..._platformClientHeaders(), ...extraHeaders},
      body: body,
      timeout: timeout,
    );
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
        request.add(bytes);
      }
      final response = await request.close().timeout(effectiveTimeout);
      final bytes = <int>[];
      await for (final chunk in response.timeout(effectiveTimeout)) {
        bytes.addAll(chunk);
        if (bytes.length > 64 * 1024) throw _accountProtocolError;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AgentException(
          'DEEPSEEK_ACCOUNT_HTTP_${response.statusCode}',
          'DeepSeek 平台请求失败（HTTP ${response.statusCode}）',
        );
      }
      final Object? decoded;
      try {
        decoded = jsonDecode(utf8.decode(bytes));
      } catch (_) {
        throw _accountProtocolError;
      }
      if (decoded is! Map) throw _accountProtocolError;
      final map = decoded.cast<String, Object?>();
      if (map['code'] == 40003) {
        throw const AgentException(
          'DEEPSEEK_ACCOUNT_BIZ_40003',
          'DeepSeek 账号登录已失效，请重新登录',
        );
      }
      return map;
    } on AgentException {
      rethrow;
    } on TimeoutException {
      throw const AgentException('DEEPSEEK_ACCOUNT_TIMEOUT', 'DeepSeek 平台请求超时');
    } on HandshakeException {
      throw const AgentException(
        'DEEPSEEK_ACCOUNT_TLS',
        'DeepSeek 平台 TLS 握手失败',
      );
    } catch (_) {
      throw const AgentException(
        'DEEPSEEK_ACCOUNT_NETWORK',
        '无法连接 DeepSeek 平台，请检查网络',
      );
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
    throw AgentException('DEEPSEEK_ACCOUNT_BIZ_$bizCode', 'DeepSeek 平台拒绝了本次请求');
  }
  return map['biz_data'];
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
