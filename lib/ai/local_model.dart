/// 设备端小模型：下载、存放、状态。
///
/// ## 为什么不是 Needle
///
/// Needle（Cactus Compute）是 14MB / 45M 参数的工具调用模型，思路完全对，
/// 但它只有 Cactus 自家的原生推理引擎，Windows/Linux 没有官方支持——
/// 而这个应用要跑五端。
///
/// 换成了 **Qwen2.5-0.5B-Instruct（GGUF, Q4_K_M）**：
///
///   * 中文指令跟随在 0.5B 这个量级里最好；
///   * GGUF 格式，llama.cpp 能跑，五端都支持；
///   * 用 llamadart 这个包，纯 Dart 调用，不需要自己写原生桥。
///
/// ## 为什么不打包进安装包
///
/// 468.6 MB。塞进 APK 会让安装包从 60MB 涨到 500MB+，
/// 而大部分用户根本不用语音/AI 输入。所以做成**按需下载**：
/// 用户第一次启用时才下载，存在应用私有目录，随时可删。
library;

import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// 模型描述。
class LocalModelSpec {
  const LocalModelSpec({
    required this.id,
    required this.fileName,
    required this.sizeBytes,
    required this.urls,
    required this.label,
    this.note = '',
  });

  final String id;
  final String fileName;

  /// 下载前用来显示预计大小。真实大小以服务器为准。
  final int sizeBytes;

  /// 按顺序尝试的下载地址。国内镜像排在前面。
  final List<String> urls;

  final String label;
  final String note;

  String get sizeText => '${(sizeBytes / 1024 / 1024).toStringAsFixed(1)} MB';
}

/// 当前用的模型。
///
/// 换模型只改这里：文件名、大小、下载地址。
const LocalModelSpec kDefaultLocalModel = LocalModelSpec(
  id: 'qwen2.5-0.5b-instruct-q4km',
  fileName: 'qwen2.5-0.5b-instruct-q4_k_m.gguf',
  sizeBytes: 491364160, // 468.6 MB
  label: 'Qwen2.5 0.5B',
  note: '中文指令跟随在 0.5B 量级里最好，四端通用',
  urls: [
    // ModelScope 国内直连，速度比 HuggingFace 稳。
    'https://modelscope.cn/api/v1/models/Qwen/Qwen2.5-0.5B-Instruct-GGUF/repo'
        '?Revision=master&FilePath=qwen2.5-0.5b-instruct-q4_k_m.gguf',
    'https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/'
        'qwen2.5-0.5b-instruct-q4_k_m.gguf',
  ],
);

/// 下载进度。
class ModelDownloadProgress {
  const ModelDownloadProgress({
    required this.received,
    required this.total,
  });

  final int received;
  final int total;

  /// 0~1。总长度未知时返回 null（服务器没给 Content-Length）。
  double? get fraction =>
      total > 0 ? (received / total).clamp(0.0, 1.0) : null;
}

/// 模型文件管理。
class LocalModelStore {
  LocalModelStore._();

  static final LocalModelStore instance = LocalModelStore._();

  Directory? _dir;
  bool? _ready;

  /// 模型目录：应用支持目录下的 models/。
  ///
  /// 用支持目录而不是缓存目录——缓存会被系统随时清掉，
  /// 用户辛苦下载的 468MB 不该因为「空间不足」就被删。
  Future<Directory> dir() async {
    final cached = _dir;
    if (cached != null) return cached;
    final base = await getApplicationSupportDirectory();
    final d = Directory('${base.path}${Platform.pathSeparator}models');
    if (!await d.exists()) await d.create(recursive: true);
    _dir = d;
    return d;
  }

  Future<File> file([LocalModelSpec spec = kDefaultLocalModel]) async {
    final d = await dir();
    return File('${d.path}${Platform.pathSeparator}${spec.fileName}');
  }

  /// 模型是否可用。
  ///
  /// 判据是「文件在 且 大小接近预期」。只判存在不够——
  /// 下载中断会留下半个文件，那种情况加载必然失败，不如提前说不
  /// 可用、让界面提示重新下载。
  Future<bool> isReady([LocalModelSpec spec = kDefaultLocalModel]) async {
    final cached = _ready;
    if (cached != null) return cached;
    final f = await file(spec);
    if (!await f.exists()) return _ready = false;
    final len = await f.length();
    // 允许 3% 误差：不同镜像的分片可能略有出入。
    final ok = len >= spec.sizeBytes * 0.97;
    _ready = ok;
    return ok;
  }

  /// 当前已下载的大小（字节）。没下载时为 0。
  Future<int> downloadedBytes([LocalModelSpec spec = kDefaultLocalModel]) async {
    final f = await file(spec);
    if (!await f.exists()) return 0;
    return f.length();
  }

  /// 下载模型。
  ///
  /// 先写 `.part` 再重命名——中途失败不会留下一个「看起来完整」的文件，
  /// 也让 [isReady] 的大小判断不会被半截文件骗过。
  Future<void> download({
    LocalModelSpec spec = kDefaultLocalModel,
    void Function(ModelDownloadProgress)? onProgress,
    CancelToken? cancel,
  }) async {
    final target = await file(spec);
    final part = File('${target.path}.part');
    if (await part.exists()) await part.delete();

    Object? lastError;
    for (final url in spec.urls) {
      try {
        await _downloadFrom(url, part, onProgress, cancel);
        // 校验大小再落名，避免把错误页存成模型。
        final len = await part.length();
        if (len < spec.sizeBytes * 0.97) {
          throw StateError('下载不完整：$len 字节');
        }
        if (await target.exists()) await target.delete();
        await part.rename(target.path);
        _ready = true;
        return;
      } catch (e) {
        lastError = e;
        if (await part.exists()) {
          try {
            await part.delete();
          } catch (_) {}
        }
        if (cancel?.isCancelled == true) rethrow;
        // 换下一个源继续试。
      }
    }
    throw StateError('所有下载源都失败了：$lastError');
  }

  Future<void> _downloadFrom(
    String url,
    File part,
    void Function(ModelDownloadProgress)? onProgress,
    CancelToken? cancel,
  ) async {
    final client = http.Client();
    try {
      final req = http.Request('GET', Uri.parse(url));
      final resp = await client.send(req);
      if (resp.statusCode != 200) {
        throw HttpException(
            'HTTP ${resp.statusCode}',
            uri: Uri.parse(url));
      }

      final total = resp.contentLength ?? 0;
      final sink = part.openWrite();
      var received = 0;
      var lastReport = DateTime.now();

      try {
        await for (final chunk in resp.stream) {
          if (cancel?.isCancelled == true) {
            throw const _Cancelled();
          }
          sink.add(chunk);
          received += chunk.length;
          // 每 200ms 报一次，太频繁会让 UI 一直重建。
          final now = DateTime.now();
          if (now.difference(lastReport).inMilliseconds >= 200) {
            lastReport = now;
            onProgress?.call(
              ModelDownloadProgress(received: received, total: total),
            );
          }
        }
      } finally {
        await sink.close();
      }
      onProgress?.call(
        ModelDownloadProgress(received: received, total: total),
      );
    } finally {
      client.close();
    }
  }

  /// 删除模型，释放空间。
  Future<void> delete([LocalModelSpec spec = kDefaultLocalModel]) async {
    final f = await file(spec);
    if (await f.exists()) await f.delete();
    final part = File('${f.path}.part');
    if (await part.exists()) await part.delete();
    _ready = null;
  }
}

/// 取消下载用的标记。
class CancelToken {
  bool isCancelled = false;
  void cancel() => isCancelled = true;
}

class _Cancelled implements Exception {
  const _Cancelled();
  @override
  String toString() => '已取消';
}
