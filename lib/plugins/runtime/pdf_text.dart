/// 通用 PDF 文本提取能力：宿主解析插件自己下载的 PDF 附件，插件只拿到分页文本。
///
/// 边界：
/// - 只在宿主进程内解析，不接受插件提供的文件路径或原生库路径。
/// - 解析结果不含原始字节、字体、图片或文档元数据，插件不能据此还原附件。
/// - 输入上限与页数、字符数预算固定在本文件，不在插件侧声明。
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:pdfrx_engine/pdfrx_engine.dart';

import '../contracts/plugin_manifest.dart';

/// 插件可传给宿主解析的二进制上限（原始字节）。
///
/// 与 `IoSessionNetworkTransport.maxResponseBytes` 的默认值一致：流程能拿到的
/// 二进制响应本来就被传输层截在 2 MiB，这里不放宽网络边界，只让 PDF 附件不再
/// 被更小的 1 MiB 旧上限挡住。宿主调高传输上限后，该常量仍是本批的解析上限。
const int kPluginBinaryPayloadLimitBytes = 2 * 1024 * 1024;

/// 单次解析的默认与最大页数。
const int kPdfDefaultMaxPages = 40;
const int kPdfPageLimit = 200;

/// 单次解析的默认与最大字符数（跨页累计）。
const int kPdfDefaultMaxChars = 200000;
const int kPdfCharLimit = 1000000;

/// 单页文本切片。
class PdfTextPage {
  const PdfTextPage({
    required this.pageNumber,
    required this.text,
    required this.truncated,
    required this.error,
  });

  /// 页码从 1 开始，与 PDF 阅读器一致。
  final int pageNumber;
  final String text;

  /// 该页文本超过单页可分配字符预算时被截断。
  final bool truncated;

  /// 该页文本抽取抛错（宿主不伪造文字，页文本为空且此处为 true）。
  final bool error;

  Map<String, Object?> toJson() => <String, Object?>{
    'page': pageNumber,
    'text': text,
    'chars': text.length,
    'truncated': truncated,
    'error': error,
  };
}

/// 解析结果：只有分页文本与计数，没有附件内容本身。
class PdfTextResult {
  const PdfTextResult({
    required this.pageCount,
    required this.pages,
    required this.truncatedPages,
    required this.failedPages,
  });

  /// PDF 实际页数；可能大于 [pages] 长度（超过页数预算）。
  final int pageCount;
  final List<PdfTextPage> pages;

  /// 被字符预算截断的页数。
  final int truncatedPages;

  /// 文本抽取抛错的页数；与「页面本来没有文字」区分开。
  final int failedPages;

  /// 已返回页里没有任何可提取文字（典型为扫描版，无文本层）。
  bool get textEmpty => chars == 0;

  /// 已返回文本的总字符数，按页文本累计，不含页间分隔换行（与字符预算同口径）。
  int get chars =>
      pages.fold<int>(0, (total, page) => total + page.text.length);

  /// 返回文本：按页顺序拼接，页间以换行分隔，丢弃空页。
  String get text => pages
      .map((page) => page.text)
      .where((value) => value.isNotEmpty)
      .join('\n');

  /// 页数或字符数任一被预算截断。
  bool get truncated => pages.length < pageCount || truncatedPages > 0;

  Map<String, Object?> toJson() => <String, Object?>{
    'pageCount': pageCount,
    'extractedPages': pages.length,
    'pages': [for (final page in pages) page.toJson()],
    'text': text,
    'chars': chars,
    'truncated': truncated,
    'truncatedPages': truncatedPages,
    'failedPages': failedPages,
    'textEmpty': textEmpty,
  };
}

/// 宿主 PDF 文本提取实现；测试或其它平台可注入替代实现。
abstract interface class PdfTextExtractor {
  Future<PdfTextResult> extract(
    Uint8List bytes, {
    required int maxPages,
    required int maxChars,
  });
}

/// 基于 PDFium（经 `pdfrx_engine`）的默认实现。
class PdfiumPdfTextExtractor implements PdfTextExtractor {
  const PdfiumPdfTextExtractor();

  @override
  Future<PdfTextResult> extract(
    Uint8List bytes, {
    required int maxPages,
    required int maxChars,
  }) async {
    if (bytes.isEmpty || !_looksLikePdf(bytes)) {
      throw const PluginFailure('PDF_INPUT_INVALID', 'PDF 输入不是有效 PDF 文件');
    }
    await _ensureEngine();
    PdfDocument document;
    try {
      document = await PdfDocument.openData(bytes, sourceName: 'plugin.pdf');
    } catch (_) {
      throw const PluginFailure('PDF_PARSE_FAILED', 'PDF 无法解析，可能已加密或文件损坏');
    }
    try {
      final result = await _collect(
        document,
        maxPages: maxPages,
        maxChars: maxChars,
      );
      // 失败与「空」必须分开：整页抽取全失败是解析失败，扫描版是无文本层。
      if (result.pageCount == 0) {
        throw const PluginFailure('PDF_PARSE_FAILED', 'PDF 没有可读取的页面');
      }
      if (result.failedPages == result.pages.length) {
        throw const PluginFailure('PDF_PARSE_FAILED', 'PDF 页面文本提取全部失败');
      }
      if (result.textEmpty) {
        throw const PluginFailure('PDF_TEXT_EMPTY', 'PDF 缺少文本层，暂不支持扫描版');
      }
      return result;
    } finally {
      try {
        await document.dispose();
      } catch (_) {
        // 释放失败不影响已取得的文本，也不向插件暴露宿主细节。
      }
    }
  }

  Future<void> _ensureEngine() async {
    try {
      // 宿主可用 PDFIUM_PATH 指定 pdfium 动态库（CI 与自定义部署都走这个约定）；
      // 未指定时交给 pdfrx 的默认查找顺序（系统路径 → 打包的原生资产）。
      if (Pdfrx.pdfiumModulePath == null) {
        final override = Platform.environment['PDFIUM_PATH'];
        if (override != null &&
            override.isNotEmpty &&
            File(override).existsSync()) {
          Pdfrx.pdfiumModulePath = override;
        }
      }
      await PdfrxEntryFunctions.instance.init();
    } catch (_) {
      throw const PluginFailure('PDF_ENGINE_UNAVAILABLE', '宿主 PDF 解析引擎不可用');
    }
  }

  Future<PdfTextResult> _collect(
    PdfDocument document, {
    required int maxPages,
    required int maxChars,
  }) async {
    final pageCount = document.pages.length;
    final pages = <PdfTextPage>[];
    var remaining = maxChars;
    var truncatedPages = 0;
    var failedPages = 0;
    for (final page in document.pages) {
      if (pages.length >= maxPages) break;
      if (remaining <= 0) break;
      String text;
      var failed = false;
      try {
        final raw = await page.loadText();
        // PDFium 按内容流返回 CRLF；统一成 LF，便于插件用正则与按行解析。
        text = (raw?.fullText ?? '')
            .replaceAll('\r\n', '\n')
            .replaceAll('\r', '\n');
      } catch (_) {
        // 单页抽取失败按空页继续，但用 error/failedPages 如实标记，不伪装成
        // 「这页本来没有文字」。
        text = '';
        failed = true;
        failedPages++;
      }
      var truncated = false;
      if (text.length > remaining) {
        text = text.substring(0, remaining);
        truncated = true;
        truncatedPages++;
      }
      remaining -= text.length;
      pages.add(
        PdfTextPage(
          pageNumber: page.pageNumber,
          text: text,
          truncated: truncated,
          error: failed,
        ),
      );
    }
    return PdfTextResult(
      pageCount: pageCount,
      pages: List.unmodifiable(pages),
      truncatedPages: truncatedPages,
      failedPages: failedPages,
    );
  }

  static bool _looksLikePdf(Uint8List bytes) {
    // PDF 头允许出现在前 1024 字节内（规范允许前导垃圾字节）。
    final limit = bytes.length < 1024 ? bytes.length : 1024;
    for (var index = 0; index + 5 <= limit; index++) {
      if (bytes[index] == 0x25 &&
          bytes[index + 1] == 0x50 &&
          bytes[index + 2] == 0x44 &&
          bytes[index + 3] == 0x46 &&
          bytes[index + 4] == 0x2D) {
        return true;
      }
    }
    return false;
  }
}
