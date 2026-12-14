/// 设备端模型：下载、存放、状态。
///
/// ## 下载源全部是公共社区
///
/// 这个项目没有服务器，模型一律从公共社区直连下载。按实测速度排序：
///
/// | 源 | 实测速度 | 说明 |
/// |---|---|---|
/// | 魔搭 ModelScope | **4.2 MB/s** | 阿里达摩院，国内直连 |
/// | hf-mirror | 56 KB/s | HuggingFace 国内镜像 |
/// | HuggingFace | 时通时不通 | 需要代理 |
///
/// 所以**魔搭排第一**，其他作为回落。同学没有代理也能下。
///
/// ## 为什么按需下载而不是打包
///
/// 最小的 FunctionGemma 也有 241 MB，最大的 MiniCPM5-1B 是 656 MB。
/// 塞进 APK 会让安装包从 20.7 MB 涨到 260~680 MB——而大部分用户
/// 根本不用 AI 输入。所以做成**按需下载**：用户第一次启用时才下，
/// 存在应用私有目录，随时可删、可换。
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
  });

  final String id;
  final String fileName;

  /// 下载前用来显示预计大小。真实大小以服务器为准。
  final int sizeBytes;

  /// 按顺序尝试的下载地址。**国内源排在前面**。
  final List<String> urls;

  final String label;

  /// 一句话说明这个模型擅长什么。
  final String note;

  String get sizeText => '${(sizeBytes / 1024 / 1024).toStringAsFixed(0)} MB';
}

/// FunctionGemma 270M：Google 专为 function calling 微调。
const LocalModelSpec kFunctionGemma = LocalModelSpec(
  id: 'functiongemma-270m',
  fileName: 'functiongemma-270m-it-q4_k_m.gguf',
  sizeBytes: 253127904,
  label: 'FunctionGemma 270M',
  note: 'Google 专为工具调用微调，抽时间地点最准、最快',
  urls: [
    // 魔搭实测 4.2 MB/s，国内直连不用代理
    'https://modelscope.cn/api/v1/models/unsloth/functiongemma-270m-it-GGUF'
        '/repo?Revision=master&FilePath=functiongemma-270m-it-Q4_K_M.gguf',
    'https://hf-mirror.com/unsloth/functiongemma-270m-it-GGUF/resolve/main/'
        'functiongemma-270m-it-Q4_K_M.gguf',
  ],
);

/// Qwen2.5 0.5B：中文理解更稳，代价是体积翻倍。
const LocalModelSpec kQwen25 = LocalModelSpec(
  id: 'qwen2.5-0.5b',
  fileName: 'qwen2.5-0.5b-instruct-q4_k_m.gguf',
  sizeBytes: 491400032,
  label: 'Qwen2.5 0.5B',
  note: '中文理解更稳，能处理「下周找个时间」这类模糊说法',
  urls: [
    'https://modelscope.cn/api/v1/models/Qwen/Qwen2.5-0.5B-Instruct-GGUF'
        '/repo?Revision=master&FilePath=qwen2.5-0.5b-instruct-q4_k_m.gguf',
    'https://hf-mirror.com/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/'
        'qwen2.5-0.5b-instruct-q4_k_m.gguf',
  ],
);

/// Qwen3 0.6B：比 2.5 代新，工具调用能力更强。
const LocalModelSpec kQwen3 = LocalModelSpec(
  id: 'qwen3-0.6b',
  fileName: 'Qwen3-0.6B-Q8_0.gguf',
  sizeBytes: 639446688,
  label: 'Qwen3 0.6B',
  note: '比 2.5 代新的架构，工具调用更强（BFCL 46.4）',
  urls: [
    'https://modelscope.cn/api/v1/models/Qwen/Qwen3-0.6B-GGUF'
        '/repo?Revision=master&FilePath=Qwen3-0.6B-Q8_0.gguf',
    'https://hf-mirror.com/Qwen/Qwen3-0.6B-GGUF/resolve/main/Qwen3-0.6B-Q8_0.gguf',
  ],
);

/// MiniCPM5-1B：面壁出品，中文原生，官方标注 tool-calling SOTA。
const LocalModelSpec kMiniCpm5 = LocalModelSpec(
  id: 'minicpm5-1b',
  fileName: 'MiniCPM5-1B-Q4_K_M.gguf',
  sizeBytes: 688065920,
  label: 'MiniCPM5 1B',
  note: '面壁出品，中文原生，官方标注工具调用同尺寸 SOTA',
  urls: [
    'https://modelscope.cn/api/v1/models/openbmb/MiniCPM5-1B-GGUF'
        '/repo?Revision=master&FilePath=MiniCPM5-1B-Q4_K_M.gguf',
    'https://hf-mirror.com/openbmb/MiniCPM5-1B-GGUF/resolve/main/'
        'MiniCPM5-1B-Q4_K_M.gguf',
  ],
);

/// 所有可下载的模型，顺序即界面展示顺序（从小到大）。
const List<LocalModelSpec> kLocalModels = [
  kFunctionGemma,
  kQwen25,
  kQwen3,
  kMiniCpm5,
];

/// 默认模型：体积最小、抽槽位最准。
const LocalModelSpec kDefaultLocalModel = kFunctionGemma;

/// 按 id 找模型，找不到返回默认。
LocalModelSpec modelById(String? id) {
  for (final m in kLocalModels) {
    if (m.id == id) return m;
  }
  return kDefaultLocalModel;
}

/// 下载进度。
class ModelDownloadProgress {
  const ModelDownloadProgress({
    required this.received,
    required this.total,
    this.source = '',
  });

  final int received;
  final int total;

  /// 当前用的是哪个源（给用户看，出问题好排查）。
  final String source;

  /// 0~1。总长度未知时返回 null。
  double? get fraction => total > 0 ? (received / total).clamp(0.0, 1.0) : null;
}

/// 下载失败的单个源记录。
class DownloadFailure {
  const DownloadFailure(this.source, this.reason);
  final String source;
  final String reason;
}

/// 模型文件管理。
class LocalModelStore {
  LocalModelStore._();

  static final LocalModelStore instance = LocalModelStore._();

  Directory? _dir;

  /// 按模型 id 缓存可用性。多个模型共存时不能共用一个 bool。
  final Map<String, bool> _readyCache = {};

  /// 模型目录：应用支持目录下的 models/。
  ///
  /// 用支持目录而不是缓存目录——缓存会被系统随时清掉，
  /// 用户辛苦下载的 468 MB 不该因为「空间不足」就被删。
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
  /// 判据是「文件在 且 大小接近预期」。只判存在不够——下载中断会留下
  /// 半个文件，那种情况加载必然失败，不如提前说不可用。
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
  /// 依次尝试 [spec.urls] 里的每个源，全失败才抛错。失败原因带在异常
  /// 消息里——用户报告「下不动」时能直接看出是哪个源的问题。
  ///
  /// 先写 `.part` 再重命名：中途失败不会留下一个「看起来完整」的文件，
  /// 也让 [isReady] 的大小判断不会被半截文件骗过。
  Future<void> download({
    LocalModelSpec spec = kDefaultLocalModel,
    void Function(ModelDownloadProgress)? onProgress,
    CancelToken? cancel,
  }) async {
    final target = await file(spec);
    final failures = <DownloadFailure>[];

    for (final url in spec.urls) {
      if (cancel?.isCancelled == true) throw const _Cancelled();
      final host = Uri.parse(url).host;
      final part = File('${target.path}.part');
      if (await part.exists()) await part.delete();

      try {
        await _downloadFrom(url, part, onProgress, cancel, host);
        final len = await part.length();
        if (len < spec.sizeBytes * 0.97) {
          throw StateError('下载不完整：$len / ${spec.sizeBytes} 字节');
        }
        if (await target.exists()) await target.delete();
        await part.rename(target.path);
        _readyCache[spec.id] = true;
        return;
      } catch (e) {
        failures.add(DownloadFailure(host, '$e'));
        if (await part.exists()) {
          try {
            await part.delete();
          } catch (_) {}
        }
        if (cancel?.isCancelled == true) throw const _Cancelled();
        // 换下一个源继续试。
      }
    }

    throw StateError(
      '所有下载源都失败了：\n'
      '${failures.map((f) => '  ${f.source}: ${f.reason}').join('\n')}',
    );
  }

  Future<void> _downloadFrom(
    String url,
    File part,
    void Function(ModelDownloadProgress)? onProgress,
    CancelToken? cancel,
    String host,
  ) async {
    final client = http.Client();
    try {
      final req = http.Request('GET', Uri.parse(url));
      // 魔搭会 302 到 OSS，http 包默认跟随重定向。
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
          if (cancel?.isCancelled == true) throw const _Cancelled();
          sink.add(chunk);
          received += chunk.length;
          // 每 200ms 报一次，太频繁会让 UI 一直重建。
          final now = DateTime.now();
          if (now.difference(lastReport).inMilliseconds >= 200) {
            lastReport = now;
            onProgress?.call(
              ModelDownloadProgress(
                received: received,
                total: total,
                source: host,
              ),
            );
          }
        }
      } finally {
        await sink.close();
      }
      onProgress?.call(
        ModelDownloadProgress(received: received, total: total, source: host),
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
