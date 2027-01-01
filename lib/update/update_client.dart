/// 读取 AtomGit / GitHub 的公开发行版信息并下载更新文件。
///
/// GitHub 走 REST API；AtomGit 走公开仓库网页使用的 v2 接口，因为
/// `/api/v5` 的匿名请求会被归到共享机器人账号上触发限流。两者都只读取
/// 公开的发行版元数据，不上报任何用户信息或应用内数据。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'update_models.dart';

const String _repoOwner = 'MakeBlackSheepGreat';
const String _repoName = 'GridNova-Campus';

const String _githubLatestUrl =
    'https://api.github.com/repos/$_repoOwner/$_repoName/releases/latest';

/// AtomGit v2 接口用 URL 编码后的 `owner/repo` 作为项目标识。
const String _atomgitReleasesUrl =
    'https://web-api.atomgit.com/api/v2/projects/$_repoOwner%2F$_repoName/releases?page_size=20';

/// 检查更新失败时给用户看的原因。
class UpdateFeedException implements Exception {
  const UpdateFeedException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 对一个更新源的一次请求结果，包含网络环境观察值。
class FeedAttempt {
  const FeedAttempt({
    required this.source,
    required this.reachable,
    required this.latency,
    this.release,
    this.error,
  });

  final UpdateSource source;

  /// 是否收到了服务端的 HTTP 响应。超时、DNS、连接失败为 false。
  final bool reachable;
  final Duration latency;
  final ReleaseInfo? release;
  final String? error;
}

class UpdateClient {
  UpdateClient({
    http.Client? client,
    this.requestTimeout = const Duration(seconds: 8),
    this.downloadTimeout = const Duration(seconds: 20),
    this.streamIdleTimeout = const Duration(seconds: 30),
    this.userAgent = 'GridNova-Campus-update-check',
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final Duration requestTimeout;
  final Duration downloadTimeout;
  final Duration streamIdleTimeout;
  final String userAgent;

  Uri endpointFor(UpdateSource source) => Uri.parse(
    source == UpdateSource.github ? _githubLatestUrl : _atomgitReleasesUrl,
  );

  /// 请求指定更新源的最新正式版。
  Future<FeedAttempt> fetchLatest(UpdateSource source) async {
    final watch = Stopwatch()..start();
    try {
      final response = await _client
          .get(
            endpointFor(source),
            headers: {
              'Accept': source == UpdateSource.github
                  ? 'application/vnd.github+json'
                  : 'application/json',
              'User-Agent': userAgent,
            },
          )
          .timeout(requestTimeout);
      watch.stop();
      if (response.statusCode != 200) {
        return FeedAttempt(
          source: source,
          reachable: true,
          latency: watch.elapsed,
          error: _httpError(source, response.statusCode),
        );
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      final ReleaseInfo? release;
      if (source == UpdateSource.github) {
        release = parseGithubRelease(decoded);
      } else {
        release = parseAtomgitLatestRelease(decoded);
      }
      if (release == null || release.isPrerelease) {
        return FeedAttempt(
          source: source,
          reachable: true,
          latency: watch.elapsed,
          error: '暂无正式版发行版',
        );
      }
      return FeedAttempt(
        source: source,
        reachable: true,
        latency: watch.elapsed,
        release: release,
      );
    } on TimeoutException {
      watch.stop();
      return FeedAttempt(
        source: source,
        reachable: false,
        latency: watch.elapsed,
        error: '请求超时',
      );
    } on SocketException catch (e) {
      watch.stop();
      debugPrint('[update] ${source.label} 连接失败: ${e.message}');
      return FeedAttempt(
        source: source,
        reachable: false,
        latency: watch.elapsed,
        error: '网络不可达',
      );
    } on HandshakeException {
      watch.stop();
      return FeedAttempt(
        source: source,
        reachable: false,
        latency: watch.elapsed,
        error: '安全连接失败',
      );
    } on http.ClientException catch (e) {
      watch.stop();
      debugPrint('[update] ${source.label} 请求失败: ${e.message}');
      return FeedAttempt(
        source: source,
        reachable: false,
        latency: watch.elapsed,
        error: '网络请求失败',
      );
    } on FormatException catch (e) {
      watch.stop();
      debugPrint('[update] ${source.label} 返回格式异常: ${e.message}');
      return FeedAttempt(
        source: source,
        reachable: true,
        latency: watch.elapsed,
        error: '发行版信息格式异常',
      );
    }
  }

  String _httpError(UpdateSource source, int status) {
    if (status == 429) return '${source.label} 更新服务请求过于频繁，请稍后再试';
    if (source == UpdateSource.github && status == 403) {
      return 'GitHub 更新接口访问受限，请稍后再试';
    }
    if (status == 404) return '更新仓库或发行版不存在';
    return '${source.label} 更新服务返回 HTTP $status';
  }

  /// 下载 [asset] 到 [destination]，校验大小和（若提供）SHA-256。
  ///
  /// 返回实际计算出的 SHA-256。下载失败、长度不符或摘要不符时抛
  /// [UpdateFeedException]，由调用方清理临时文件。
  Future<String> downloadAsset(
    ReleaseAsset asset,
    File destination, {
    void Function(int received, int? total)? onProgress,
  }) async {
    if (asset.url.scheme != 'https') {
      throw const UpdateFeedException('更新文件地址不是 HTTPS，已拒绝下载');
    }
    final request = http.Request('GET', asset.url)
      ..headers['User-Agent'] = userAgent;
    final http.StreamedResponse response;
    try {
      response = await _client.send(request).timeout(downloadTimeout);
    } on TimeoutException {
      throw const UpdateFeedException('连接下载服务器超时，请检查网络后重试');
    } on SocketException {
      throw const UpdateFeedException('下载失败，请检查网络连接');
    } on http.ClientException {
      throw const UpdateFeedException('下载失败，请检查网络连接');
    }
    if (response.statusCode != 200) {
      throw UpdateFeedException('下载更新失败（HTTP ${response.statusCode}）');
    }

    final total = response.contentLength ?? asset.size;
    final digestSink = _DigestSink();
    final digestInput = sha256.startChunkedConversion(digestSink);
    final sink = destination.openWrite();
    var received = 0;
    var closed = false;
    try {
      await for (final chunk in response.stream.timeout(streamIdleTimeout)) {
        received += chunk.length;
        sink.add(chunk);
        digestInput.add(chunk);
        onProgress?.call(received, total);
      }
      digestInput.close();
      await sink.flush();
      await sink.close();
      closed = true;
    } on TimeoutException {
      throw const UpdateFeedException('下载中断，请检查网络后重试');
    } on http.ClientException {
      throw const UpdateFeedException('下载中断，请检查网络后重试');
    } on SocketException {
      throw const UpdateFeedException('下载中断，请检查网络后重试');
    } finally {
      if (!closed) {
        try {
          await sink.close();
        } catch (_) {
          // 失败时只保底释放文件句柄，错误由上面的异常说明。
        }
      }
    }

    if (asset.size != null && received != asset.size) {
      throw UpdateFeedException('下载文件大小不符（预期 ${asset.size}，实际 $received）');
    }
    final actual = digestSink.value.toString();
    final expected = asset.sha256?.toLowerCase();
    if (expected != null && expected.isNotEmpty && expected != actual) {
      throw const UpdateFeedException('更新包校验失败，请稍后重试');
    }
    return actual;
  }
}

/// GitHub `/releases/latest` 的响应解析。
ReleaseInfo? parseGithubRelease(Object? raw) {
  if (raw is! Map) throw const FormatException('GitHub Release 响应不是对象');
  final tag = raw['tag_name']?.toString().trim() ?? '';
  final version = AppReleaseVersion.tryParse(tag);
  if (version == null) return null;
  final isPrerelease = raw['prerelease'] == true || version.isPrerelease;
  final htmlUrl =
      _httpsUriOrNull(raw['html_url']) ??
      Uri.parse(UpdateSource.github.releasesUrl);
  final assets = <ReleaseAsset>[];
  final rawAssets = raw['assets'];
  if (rawAssets is List) {
    for (final item in rawAssets) {
      if (item is! Map) continue;
      final name = item['name']?.toString() ?? '';
      final url = _httpsUriOrNull(item['browser_download_url']);
      if (name.isEmpty || url == null) continue;
      assets.add(
        ReleaseAsset(
          name: name,
          url: url,
          size: (item['size'] as num?)?.toInt(),
          sha256: _normalizeSha256(item['digest']),
        ),
      );
    }
  }
  return ReleaseInfo(
    source: UpdateSource.github,
    tagName: tag,
    version: version,
    title: raw['name']?.toString().trim().isNotEmpty == true
        ? raw['name'].toString()
        : tag,
    notes: raw['body']?.toString() ?? '',
    pageUrl: htmlUrl,
    publishedAt: DateTime.tryParse(raw['published_at']?.toString() ?? ''),
    assets: List.unmodifiable(assets),
    isPrerelease: isPrerelease,
  );
}

/// AtomGit v2 `/releases` 列表的响应解析：取版本号最高的正式版。
ReleaseInfo? parseAtomgitLatestRelease(Object? raw) {
  if (raw is! Map) throw const FormatException('AtomGit Release 响应不是对象');
  final content = raw['content'];
  if (content is! List) return null;
  ReleaseInfo? best;
  for (final item in content) {
    if (item is! Map) continue;
    final tag = item['tag_name']?.toString().trim() ?? '';
    final version = AppReleaseVersion.tryParse(tag);
    if (version == null) continue;
    if (version.isPrerelease || _atomgitIsPrerelease(item)) continue;
    if (best != null && version.compareTo(best.version) <= 0) continue;

    final assets = <ReleaseAsset>[];
    final rawAssets = item['assets'];
    Iterable<Object?> links = const [];
    if (rawAssets is Map) {
      final value = rawAssets['links'];
      if (value is List) links = value;
    } else if (rawAssets is List) {
      links = rawAssets;
    }
    for (final link in links) {
      if (link is! Map) continue;
      final name = link['name']?.toString() ?? '';
      final url = _httpsUriOrNull(link['url']);
      if (name.isEmpty || url == null) continue;
      assets.add(
        ReleaseAsset(
          name: name,
          url: url,
          // v2 的 `size` 是取整后的 KB（例如 29,021,526 字节显示为 28341），
          // 不能当作精确字节数做下载长度校验；`size_bytes` 在实测响应里为 null。
          size: link['size_bytes'] is num
              ? (link['size_bytes'] as num).toInt()
              : null,
          sha256: _normalizeSha256(link['sha256']),
        ),
      );
    }
    best = ReleaseInfo(
      source: UpdateSource.atomgit,
      tagName: tag,
      version: version,
      title: item['name']?.toString().trim().isNotEmpty == true
          ? item['name'].toString()
          : tag,
      notes: item['description']?.toString() ?? item['body']?.toString() ?? '',
      pageUrl: Uri.parse(UpdateSource.atomgit.releasesUrl),
      publishedAt: DateTime.tryParse(
        (item['created_at'] ?? item['published_at'])?.toString() ?? '',
      ),
      assets: List.unmodifiable(assets),
    );
  }
  return best;
}

bool _atomgitIsPrerelease(Map<dynamic, dynamic> item) {
  for (final key in const ['prerelease', 'is_prerelease', 'draft']) {
    if (item[key] == true) return true;
  }
  final status = item['release_status'];
  if (status is String) {
    final value = status.toLowerCase();
    if (value == 'pre' || value == 'prerelease' || value == 'draft') {
      return true;
    }
  }
  // v2 列表中观察到的取值：0 = 普通，2 = 最新；1 为预发布。
  if (status is num && status.toInt() == 1) return true;
  return false;
}

Uri? _httpsUriOrNull(Object? value) {
  final text = value?.toString();
  if (text == null || text.isEmpty) return null;
  final uri = Uri.tryParse(text);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  return uri;
}

// 摘要判定：与 lib/plugins/contracts/plugin_primitives.dart 的
// kSha256HexPattern 逐字一致，本层只有这一处委托点。lib/update 属通用核心
// 层，按 docs/ARCHITECTURE.md 的依赖方向（通用插件能力层 → 通用核心层）
// 不得反向 import 插件契约层；现状也是单边的：
// lib/plugins/modules/update_plugin.dart 依赖 lib/update，反向引用会形成
// 层间双向边。改动契约层的摘要规则时同步本行。
final RegExp _sha256HexPattern = RegExp(r'^[0-9a-f]{64}$');

String? _normalizeSha256(Object? value) {
  if (value == null) return null;
  var text = value.toString().trim().toLowerCase();
  if (text.startsWith('sha256:')) text = text.substring(7).trim();
  if (!_sha256HexPattern.hasMatch(text)) return null;
  return text;
}

class _DigestSink implements Sink<Digest> {
  Digest? _value;

  Digest get value => _value!;

  @override
  void add(Digest data) {
    _value = data;
  }

  @override
  void close() {}
}
