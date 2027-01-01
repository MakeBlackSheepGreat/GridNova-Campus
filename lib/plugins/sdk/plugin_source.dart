/// GitHub / AtomGit 插件仓库来源解析与候选版本读取（P4）。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'plugin_package.dart';
import '../contracts/plugin_manifest.dart';
import '../contracts/plugin_primitives.dart';
import 'plugin_signing.dart';

enum PluginSourceProvider {
  github('GitHub', 'github.com'),
  atomgit('AtomGit', 'atomgit.com'),
  local('本地安装包', 'local');

  const PluginSourceProvider(this.displayName, this.webHost);
  final String displayName;
  final String webHost;
}

class PluginSourceRef {
  const PluginSourceRef({
    required this.provider,
    required this.owner,
    required this.repo,
    this.ref,
    this.subdirectory = '',
  });

  final PluginSourceProvider provider;
  final String owner;
  final String repo;
  final String? ref;
  final String subdirectory;

  /// 规范化的来源描述，用于展示与去重；不包含访问令牌。
  String get canonical {
    if (provider == PluginSourceProvider.local) {
      return 'local://${Uri.encodeComponent(owner)}/${Uri.encodeComponent(repo)}';
    }
    final branch = ref == null ? '' : '/tree/${Uri.encodeComponent(ref!)}';
    final sub = subdirectory.isEmpty
        ? ''
        : '/${subdirectory.split('/').map(Uri.encodeComponent).join('/')}';
    return 'https://${provider.webHost}/$owner/$repo$branch$sub';
  }

  String get _descriptorPath {
    final prefix = subdirectory.isEmpty ? '' : '$subdirectory/';
    return '${prefix}gridnova-release.json';
  }

  /// GitHub 走 raw 静态源；AtomGit 使用官方 raw API（公开文档：
  /// GET /api/v5/repos/{owner}/{repo}/raw/{path}?ref=）。不附带任何令牌。
  Uri get descriptorUri {
    if (provider == PluginSourceProvider.local) {
      return Uri(scheme: 'local', host: owner, path: '/$repo');
    }
    final pathParts = _descriptorPath.split('/');
    if (provider == PluginSourceProvider.github) {
      return Uri(
        scheme: 'https',
        host: 'raw.githubusercontent.com',
        pathSegments: [owner, repo, ref ?? 'HEAD', ...pathParts],
      );
    }
    return Uri(
      scheme: 'https',
      host: 'api.atomgit.com',
      pathSegments: ['api', 'v5', 'repos', owner, repo, 'raw', ...pathParts],
      queryParameters: ref == null ? null : {'ref': ref!},
    );
  }

  /// 仓库根目录（或 tree 子目录）下的 catalog.json 原始地址。
  ///
  /// GitHub 根链接使用 HEAD；AtomGit 根链接不附带 ref，交给服务端使用
  /// 默认分支。树链接的 ref 与子目录原样拼入清单路径。
  Uri get catalogUri {
    if (provider == PluginSourceProvider.local) {
      throw const PluginSdkException(
        'SOURCE_URL_INVALID',
        '本地安装包没有远程 catalog.json',
      );
    }
    final prefix = subdirectory.isEmpty ? '' : '$subdirectory/';
    final pathParts = '${prefix}catalog.json'.split('/');
    if (provider == PluginSourceProvider.github) {
      return Uri(
        scheme: 'https',
        host: 'raw.githubusercontent.com',
        pathSegments: [owner, repo, ref ?? 'HEAD', ...pathParts],
      );
    }
    return Uri(
      scheme: 'https',
      host: 'api.atomgit.com',
      pathSegments: ['api', 'v5', 'repos', owner, repo, 'raw', ...pathParts],
      queryParameters: ref == null ? null : {'ref': ref!},
    );
  }
}

/// 仅识别代码托管站的仓库/树/标签链接，拒绝其他路由、查询参数、片段与用户信息。
PluginSourceRef parsePluginSourceUrl(String raw) {
  if (raw.length > 2048 || raw.trim() != raw) {
    throw const PluginSdkException('SOURCE_URL_INVALID', '仓库链接为空、过长或含首尾空白');
  }
  // 在 Uri 归一化路径前拦截明文或百分号编码的点段遍历。
  if (RegExp(r'\.\.|%2e', caseSensitive: false).hasMatch(raw)) {
    throw const PluginSdkException('SOURCE_URL_INVALID', '仓库链接不得包含点段遍历或编码点段');
  }
  final uri = Uri.tryParse(raw);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment) {
    throw const PluginSdkException(
      'SOURCE_URL_INVALID',
      '仅接受不带凭据、查询与片段的 HTTPS 仓库链接',
    );
  }
  final host = uri.host.toLowerCase();
  final provider = PluginSourceProvider.values
      .where((p) => p.webHost == host)
      .firstOrNull;
  if (provider == null || (uri.hasPort && uri.port != 443)) {
    throw const PluginSdkException(
      'SOURCE_HOST_UNSUPPORTED',
      '仅支持 github.com 与 atomgit.com',
    );
  }
  final segments = uri.pathSegments;
  if (segments.length < 2) {
    throw const PluginSdkException('SOURCE_URL_INVALID', '链接须包含 owner/repo');
  }
  final owner = segments[0];
  var repo = segments[1];
  if (repo.endsWith('.git')) repo = repo.substring(0, repo.length - 4);
  if (!_validName(owner) || !_validName(repo)) {
    throw const PluginSdkException('SOURCE_URL_INVALID', 'owner 或 repo 名称无效');
  }
  final rest = segments.sublist(2);
  String? ref;
  var subdirectory = '';
  if (rest.isEmpty) {
    // 仓库根。
  } else if (rest[0] == 'tree' && rest.length >= 2) {
    ref = _validRef(rest[1]);
    if (rest.length > 2) subdirectory = _validSubdirectory(rest.sublist(2));
  } else if (rest[0] == 'releases' && rest.length == 3 && rest[1] == 'tag') {
    ref = _validRef(rest[2]);
  } else {
    throw const PluginSdkException('SOURCE_URL_INVALID', '不支持的仓库链接路由');
  }
  return PluginSourceRef(
    provider: provider,
    owner: owner,
    repo: repo,
    ref: ref,
    subdirectory: subdirectory,
  );
}

bool _validName(String value) =>
    RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.-]{0,99}$').hasMatch(value) &&
    value != '.' &&
    value != '..';

String _validRef(String value) {
  if (value.isEmpty ||
      value.length > 128 ||
      value == '.' ||
      value == '..' ||
      RegExp(r'[\s\\/?#]').hasMatch(value)) {
    throw const PluginSdkException('SOURCE_URL_INVALID', 'ref 无效');
  }
  return value;
}

String _validSubdirectory(List<String> parts) {
  if (parts.isEmpty || parts.length > 12) {
    throw const PluginSdkException('SOURCE_URL_INVALID', '子目录层级无效');
  }
  for (final part in parts) {
    if (!_validName(part) || part.startsWith('.')) {
      throw const PluginSdkException('SOURCE_URL_INVALID', '子目录段无效');
    }
  }
  return parts.join('/');
}

class PluginSourceDocument {
  const PluginSourceDocument({required this.bytes, this.finalUri});
  final Uint8List bytes;
  final Uri? finalUri;

  String get text {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      throw const PluginSdkException('SOURCE_ENCODING_INVALID', '响应不是有效 UTF-8');
    }
  }
}

abstract interface class PluginSourceTransport {
  Future<PluginSourceDocument> get(Uri uri, {required int maxBytes});
}

class HttpPluginSourceTransport implements PluginSourceTransport {
  HttpPluginSourceTransport({
    HttpClient? client,
    this.timeout = const Duration(seconds: 20),
    this.allowInsecureLoopback = false,
  }) : _client = client ?? HttpClient(),
       _ownsClient = client == null {
    _client.connectionTimeout = timeout;
  }

  final HttpClient _client;
  final bool _ownsClient;
  final Duration timeout;
  final bool allowInsecureLoopback;

  @override
  Future<PluginSourceDocument> get(Uri uri, {required int maxBytes}) async {
    final loopback =
        uri.host == '127.0.0.1' || uri.host == 'localhost' || uri.host == '::1';
    final safeScheme =
        uri.scheme == 'https' ||
        (allowInsecureLoopback && uri.scheme == 'http' && loopback);
    if (!safeScheme || uri.userInfo.isNotEmpty || uri.hasFragment) {
      throw const PluginSdkException(
        'SOURCE_TRANSPORT_UNSAFE',
        '来源读取只允许无凭据 HTTPS',
      );
    }
    if (maxBytes < 1 || timeout <= Duration.zero) {
      throw const PluginSdkException(
        'SOURCE_TRANSPORT_LIMIT_INVALID',
        '来源读取限制无效',
      );
    }
    HttpClientResponse? response;
    try {
      final request = await _client.openUrl('GET', uri).timeout(timeout);
      request.followRedirects = false;
      request.maxRedirects = 0;
      response = await request.close().timeout(timeout);
      if (response.statusCode != 200) {
        throw PluginSdkException(
          'SOURCE_HTTP_${response.statusCode}',
          '来源返回 HTTP ${response.statusCode}',
        );
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(timeout)) {
        if (bytes.length + chunk.length > maxBytes) {
          throw const PluginSdkException(
            'SOURCE_RESPONSE_TOO_LARGE',
            '来源响应超过大小上限',
          );
        }
        bytes.add(chunk);
      }
      return PluginSourceDocument(bytes: bytes.takeBytes(), finalUri: uri);
    } on PluginSdkException {
      rethrow;
    } catch (_) {
      throw const PluginSdkException('SOURCE_NETWORK_ERROR', '读取来源失败');
    }
  }

  void close() {
    if (_ownsClient) _client.close(force: true);
  }
}

/// 对只读来源 GET 做有限重试；确定性安全/内容错误不重试，避免掩盖问题或放大请求。
class RetryingPluginSourceTransport implements PluginSourceTransport {
  RetryingPluginSourceTransport(
    this.inner, {
    this.maxAttempts = 3,
    this.baseDelay = const Duration(milliseconds: 250),
    Future<void> Function(Duration delay)? sleep,
  }) : assert(maxAttempts >= 1 && maxAttempts <= 5),
       assert(!baseDelay.isNegative),
       _sleep = sleep ?? Future<void>.delayed;

  final PluginSourceTransport inner;
  final int maxAttempts;
  final Duration baseDelay;
  final Future<void> Function(Duration) _sleep;

  static const _retryable = {
    'SOURCE_NETWORK_ERROR',
    'SOURCE_HTTP_429',
    'SOURCE_HTTP_500',
    'SOURCE_HTTP_502',
    'SOURCE_HTTP_503',
    'SOURCE_HTTP_504',
  };

  @override
  Future<PluginSourceDocument> get(Uri uri, {required int maxBytes}) async {
    for (var attempt = 1; ; attempt++) {
      try {
        return await inner.get(uri, maxBytes: maxBytes);
      } on PluginSdkException catch (error) {
        if (attempt >= maxAttempts || !_retryable.contains(error.code)) rethrow;
        await _sleep(baseDelay * attempt);
      }
    }
  }

  void close() {
    if (inner case final HttpPluginSourceTransport transport) transport.close();
  }
}

class PublisherDescriptor {
  PublisherDescriptor._(this.base);
  factory PublisherDescriptor.fromKey(PublisherPublicKey key) =>
      PublisherDescriptor._(key);
  final PublisherPublicKey base;

  static Future<PublisherDescriptor> parseJson(String source) async {
    final json = _object(source, 'RELEASE_DESCRIPTOR_INVALID', 'publisher');
    return PublisherDescriptor._(
      await PublisherPublicKey.fromJson(canonicalJson(json)),
    );
  }

  String get keyId => base.keyId;
  PublisherPublicKey get publicKey => base;
}

class PluginReleaseDescriptor {
  PluginReleaseDescriptor._({
    required this.artifactUri,
    required this.artifactSha256,
    required this.signatureUri,
    required this.publisher,
  });

  final Uri artifactUri;
  final String artifactSha256;
  final Uri signatureUri;
  final PublisherDescriptor publisher;

  static Future<PluginReleaseDescriptor> parse(
    String source, {
    required Uri descriptorUri,
  }) async {
    final json = _object(source, 'RELEASE_DESCRIPTOR_INVALID', 'descriptor');
    _only(json, const {
      'schemaVersion',
      'artifact',
      'signature',
      'publisher',
    }, 'RELEASE_DESCRIPTOR_INVALID');
    if (json['schemaVersion'] != 1) {
      throw const PluginSdkException(
        'RELEASE_DESCRIPTOR_UNSUPPORTED',
        '仅支持发布描述 schemaVersion 1',
      );
    }
    final artifact = _object(
      canonicalJson(json['artifact']),
      'RELEASE_DESCRIPTOR_INVALID',
      'artifact',
    );
    _only(artifact, const {'path', 'sha256'}, 'RELEASE_DESCRIPTOR_INVALID');
    final signature = _object(
      canonicalJson(json['signature']),
      'RELEASE_DESCRIPTOR_INVALID',
      'signature',
    );
    _only(signature, const {'path'}, 'RELEASE_DESCRIPTOR_INVALID');
    final sha = artifact['sha256'];
    if (sha is! String || !isValidSha256Hex(sha)) {
      throw const PluginSdkException(
        'RELEASE_DESCRIPTOR_INVALID',
        'artifact.sha256 须为 64 位小写十六进制',
      );
    }
    final publisher = await PublisherDescriptor.parseJson(
      canonicalJson(json['publisher']),
    );
    return PluginReleaseDescriptor._(
      artifactUri: _resolveSafeRelative(descriptorUri, artifact['path']),
      artifactSha256: sha,
      signatureUri: _resolveSafeRelative(descriptorUri, signature['path']),
      publisher: publisher,
    );
  }
}

class ResolvedPluginCandidate {
  const ResolvedPluginCandidate({
    required this.source,
    required this.descriptorUri,
    required this.artifactUri,
    required this.package,
    required this.signature,
    required this.publisher,
    this.verified = false,
    this.manifest,
  });

  final PluginSourceRef source;
  final Uri descriptorUri;
  final Uri artifactUri;
  final PluginPackage package;
  final PluginSignature signature;
  final PublisherDescriptor publisher;

  /// 解析期已验签过。安装段据此跳过重复验签（历史实现是下载验一次、
  /// 安装再验一次，同一份字节被 Ed25519 验了两遍）。
  final bool verified;

  /// 解析期已解析过的清单；携带后安装段不再从字节里第三次解析。
  final ExternalPluginManifest? manifest;
}

class PluginSourceResolver {
  const PluginSourceResolver(this.transport);
  final PluginSourceTransport transport;

  Future<ResolvedPluginCandidate> resolve(PluginSourceRef source) async {
    final descriptorUri = source.descriptorUri;
    final descriptorDoc = await transport.get(
      descriptorUri,
      maxBytes: 64 * 1024,
    );
    final descriptor = await PluginReleaseDescriptor.parse(
      descriptorDoc.text,
      descriptorUri: descriptorUri,
    );
    final artifactDoc = await transport.get(
      descriptor.artifactUri,
      maxBytes: kMaxPluginArtifactBytes,
    );
    if (sha256Hex(artifactDoc.bytes) != descriptor.artifactSha256) {
      throw const PluginSdkException(
        'RELEASE_DIGEST_MISMATCH',
        '制品文件摘要与发布描述不一致',
      );
    }
    final package = PluginPackage.fromArtifactJson(artifactDoc.text);
    final signatureDoc = await transport.get(
      descriptor.signatureUri,
      maxBytes: 16 * 1024,
    );
    final signature = PluginSignature.parse(signatureDoc.text);
    await signature.verify(package, descriptor.publisher.publicKey);
    // 验签已知通过、清单在这里解析一次就随候选带走：安装段不再重复验签，
    // 也不再从字节里反复解析清单（历史实现一共验 2 次、解析 3 次）。
    final manifest = ExternalPluginManifest.parse(
      jsonDecode(package.files['manifest.json']!),
    );
    return ResolvedPluginCandidate(
      source: source,
      descriptorUri: descriptorUri,
      artifactUri: descriptor.artifactUri,
      package: package,
      signature: signature,
      publisher: descriptor.publisher,
      verified: true,
      manifest: manifest,
    );
  }
}

Uri _resolveSafeRelative(Uri base, Object? rawPath) {
  final path = boundedRelativePath(rawPath);
  if (path == null || hasAbsoluteOrSeparatorMarker(path)) {
    throw const PluginSdkException(
      'RELEASE_DESCRIPTOR_INVALID',
      '发布制品路径须为包内相对路径',
    );
  }
  final parts = path.split('/');
  if (parts.any((part) => !_validName(part) || part.startsWith('.'))) {
    throw const PluginSdkException('RELEASE_DESCRIPTOR_INVALID', '发布制品路径含非法段');
  }
  final baseDir = base.pathSegments.sublist(0, base.pathSegments.length - 1);
  return base.replace(
    pathSegments: [...baseDir, ...parts],
    queryParameters: base.queryParameters.isEmpty ? null : base.queryParameters,
  );
}

Map<String, dynamic> _object(String source, String code, String path) {
  try {
    return decodeStrictJson(
      source,
      code: code,
      message: '$path 不是有效 JSON',
      objectMessage: '$path 须为对象',
    );
  } on PluginContractException catch (error) {
    throw PluginSdkException(error.code, error.message);
  }
}

void _only(Map<String, dynamic> json, Set<String> allowed, String code) {
  if (onlyKeys(json, allowed).isNotEmpty || json.length != allowed.length) {
    throw PluginSdkException(code, '发布描述字段不符合 v1');
  }
}
