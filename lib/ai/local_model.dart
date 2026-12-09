/// 设备端小模型：下载、存放、状态。
///
/// ## 为什么有几个模型可选
///
/// 日程解析这个任务其实分两半：
///
///   * **槽位抽取**——从「明天下午三点去二食堂吃饭」里抽出时间、地点、
///     动作。这是结构化的，用专门为 function calling 训过的小模型最划算。
///   * **意图理解**——「下周找个时间去教务处」这种没给具体时间的，
///     需要模型读懂「他在说什么」再反问一句。
///
/// 一个模型很难两头都强，所以给两个档位：
///
/// | 模型 | 体积 | 定位 |
/// |---|---|---|
/// | FunctionGemma 270M | 241 MB | 专为工具调用微调，抽槽位最准，速度最快 |
/// | Qwen2.5 0.5B | 468 MB | 通用对话更强，适合理解模糊表达 |
///
/// 都走 GGUF + llama.cpp，五端同一套代码。
///
/// ## 为什么不用 Needle
///
/// Needle（Cactus Compute）是 45M 的工具调用模型，体积和定位都很合适，
/// 但它**只发 `.cact` 格式和原生 `.a` 静态库**，必须配 Cactus 自家引擎：
///
/// ```
/// android-arm64/ ios-arm64/ linux-arm64/ macos-arm64/ ...  ← 没有 windows
/// ```
///
/// 这个应用要跑五端（含 Windows），接进来会让 Windows 版直接少一块功能。
/// 而且静态库意味着要给每个平台各写一套 FFI 绑定，维护成本远超收益。
///
/// ## 为什么不打包进安装包
///
/// 241~468 MB。塞进 APK 会让安装包从 72MB 涨到 300MB+，
/// 而大部分用户根本不用 AI 输入。所以做成**按需下载**：
/// 用户第一次启用时才下载，存在应用私有目录，随时可删、可换。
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
    required this.note,
    this.sizeTextOverride,
  });

  final String id;
  final String fileName;

  /// 下载前用来显示预计大小。真实大小以服务器为准。
  final int sizeBytes;

  /// 按顺序尝试的下载地址。国内镜像排在前面。
  final List<String> urls;

  final String label;

  /// 一句话说明这个模型擅长什么。
  final String note;

  /// 覆盖显示的大小文案（部分模型按实际下载量标注更准）。
  final String? sizeTextOverride;

  String get sizeText =>
      sizeTextOverride ?? '${(sizeBytes / 1024 / 1024).toStringAsFixed(0)} MB';
}

/// FunctionGemma 270M：专为 function calling 微调。
///
/// 比 Qwen2.5-0.5B 小一半、快一倍，抽槽位（时间/地点/动作）更准。
/// 缺点是通用对话弱一些，模糊表达的理解不如 0.5B。
const LocalModelSpec kFunctionGemmaModel = LocalModelSpec(
  id: 'functiongemma-270m-it-q4km',
  fileName: 'functiongemma-270m-it-q4_k_m.gguf',
  sizeBytes: 253127904, // 241.4 MB（HF 上的真实字节数）
  label: 'FunctionGemma 270M',
  note: 'Google 专为工具调用微调，抽时间地点最准、最快',
  urls: [
    'https://huggingface.co/unsloth/functiongemma-270m-it-GGUF/resolve/main/'
        'functiongemma-270m-it-Q4_K_M.gguf',
    'https://hf-mirror.com/unsloth/functiongemma-270m-it-GGUF/resolve/main/'
        'functiongemma-270m-it-Q4_K_M.gguf',
  ],
);

/// Qwen2.5 0.5B：通用对话能力更强。
const LocalModelSpec kQwenModel = LocalModelSpec(
  id: 'qwen2.5-0.5b-instruct-q4km',
  fileName: 'qwen2.5-0.5b-instruct-q4_k_m.gguf',
  sizeBytes: 491364160, // 468.6 MB
  label: 'Qwen2.5 0.5B',
  note: '通用对话更强，能理解「下周找个时间」这类模糊说法',
  urls: [
    'https://modelscope.cn/api/v1/models/Qwen/Qwen2.5-0.5B-Instruct-GGUF/repo'
        '?Revision=master&FilePath=qwen2.5-0.5b-instruct-q4_k_m.gguf',
    'https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/'
        'qwen2.5-0.5b-instruct-q4_k_m.gguf',
  ],
);

/// 所有可下载的模型，顺序即界面展示顺序。
const List<LocalModelSpec> kLocalModels = [kFunctionGemmaModel, kQwenModel];

/// 默认模型。
///
/// 选 FunctionGemma 而不是 Qwen：这个应用 90% 的 AI 调用是「把一句话
/// 变成一条日程」，正好是它的专长，而且体积和速度都占优。
const LocalModelSpec kDefaultLocalModel = kFunctionGemmaModel;

/// 按 id 找模型，找不到返回默认。
LocalModelSpec modelById(String? id) {
  for (final m in kLocalModels) {
    if (m.id == id) return m;
  }
  return kDefaultLocalModel;
}

/// 下载进度。
class ModelDownloadProgress {
  const ModelDownloadProgress({required this.received, required this.total});

  final int received;
  final int total;

  /// 0~1。总长度未知时返回 null（服务器没给 Content-Length）。
  double? get fraction => total > 0 ? (received / total).clamp(0.0, 1.0) : null;
}

/// 模型文件管理。
class LocalModelStore {
  LocalModelStore._();

  static final LocalModelStore instance = LocalModelStore._();

  Directory? _dir;

  /// 按模型 id 缓存可用性。
  ///
  /// 之前是单个 `bool? _ready`，装了多个模型后会互相干扰：
  /// 查过 FunctionGemma 得到 true，再查 Qwen 会直接拿到这个 true，
  /// 哪怕 Qwen 根本没下载。
  final Map<String, bool> _readyCache = {};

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
    final cached = _readyCache[spec.id];
    if (cached != null) return cached;
    final f = await file(spec);
    if (!await f.exists()) return _readyCache[spec.id] = false;
    final len = await f.length();
    // 允许 3% 误差：不同镜像的分片可能略有出入。
    final ok = len >= spec.sizeBytes * 0.97;
    _readyCache[spec.id] = ok;
    return ok;
  }

  /// 当前已下载的大小（字节）。没下载时为 0。
  Future<int> downloadedBytes([
    LocalModelSpec spec = kDefaultLocalModel,
  ]) async {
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
        _readyCache[spec.id] = true;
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
        throw HttpException('HTTP ${resp.statusCode}', uri: Uri.parse(url));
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
      onProgress?.call(ModelDownloadProgress(received: received, total: total));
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
    _readyCache.remove(spec.id);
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
