/// 通用正文结构化：段落合并、小标题判定/拆分与摘要生成。
///
/// 规则形状对齐 v5.1.1 的正文渲染实现（`lib/data/innovation_classes.dart`
/// 的 `paragraphs`/`summary` 与 `lib/ui/innovation_classes_page.dart` 的
/// `_isHeading`/`_headingText`/`_restText`），但本模块不内置任何校本词语：
/// 小标题词表、摘要锚点与全部阈值由调用方（插件）声明。纯函数、无 IO、
/// 不写日志，也不持有任何全局状态。
library;

/// 单次输入的正文最大字符数。
const int kTextSectionsMaxInputChars = 20000;

/// `headingTitles` 的最大条目数。
const int kTextSectionsMaxHeadingTitles = 64;

/// `headingTitles` 单项的最大字符数。
const int kTextSectionsMaxHeadingTitleChars = 16;

/// `summaryAnchor` 的最大字符数。
const int kTextSectionsMaxAnchorChars = 32;

/// 「短标题」长度阈值的取值范围上限。
const int kTextSectionsMaxShortHeadingChars = 40;

/// 兜底标题截取长度阈值的取值范围上限。
const int kTextSectionsMaxFallbackHeadingChars = 40;

/// 摘要长度阈值的取值范围上限。
const int kTextSectionsMaxSummaryChars = 1000;

/// 「短标题」长度阈值缺省值。
const int kTextSectionsDefaultShortHeadingChars = 20;

/// 兜底标题截取长度阈值缺省值。
const int kTextSectionsDefaultFallbackHeadingChars = 8;

/// 摘要累计长度阈值缺省值。
const int kTextSectionsDefaultSummaryMinChars = 60;

/// 摘要输出长度上限缺省值。
const int kTextSectionsDefaultSummaryMaxChars = 62;

/// 以中文序号开头的小标题（`一、`、`十二、`）。
final RegExp _numberedHeadingStart = RegExp(r'^[一二三四五六七八九十]+、');

/// 以中文序号开头的标题前缀，用于把标题与粘连正文切开。
final RegExp _numberedHeadingPrefix = RegExp(r'^([一二三四五六七八九十]+、)');

/// 以阿拉伯数字加 `.`/`、` 开头的小标题。
final RegExp _decimalHeadingStart = RegExp(r'^\d+[.、]');

/// 仅由标点组成的行，并入上一段。
final RegExp _punctuationOnlyLine = RegExp(r'^[：:，。；、（）()]+$');

/// 段落/摘要开头的分隔标点。
final RegExp _leadingSeparators = RegExp(r'^[：:，。；、\s]+');

/// 结构化后的一段正文。
class TextSectionParagraph {
  const TextSectionParagraph({
    required this.text,
    required this.isHeading,
    required this.title,
    required this.body,
  });

  /// 合并后的整段文本（含小标题前缀）。
  final String text;

  /// 是否判定为小标题段。
  final bool isHeading;

  /// 小标题文本；非小标题段为空串。
  final String title;

  /// 粘在小标题后面的正文；非小标题段与小标题独立成段时为空串。
  final String body;

  Map<String, Object?> toJson() => {
    'text': text,
    'isHeading': isHeading,
    'title': title,
    'body': body,
  };
}

/// 一次结构化扫描的结果。
class TextSectionsResult {
  const TextSectionsResult({
    required this.paragraphs,
    required this.summary,
    required this.summaryAnchorFound,
  });

  final List<TextSectionParagraph> paragraphs;
  final String summary;

  /// 摘要锚点是否命中；未命中时摘要走「首个非小标题段」兜底。
  final bool summaryAnchorFound;

  int get headingCount {
    var count = 0;
    for (final paragraph in paragraphs) {
      if (paragraph.isHeading) count++;
    }
    return count;
  }

  Map<String, Object?> toJson() => {
    'paragraphCount': paragraphs.length,
    'headingCount': headingCount,
    'summaryAnchorFound': summaryAnchorFound,
    'summary': summary,
    'paragraphs': [for (final paragraph in paragraphs) paragraph.toJson()],
  };
}

/// 把 [text] 结构化成分段正文与一句话摘要。
///
/// 规则：
/// 1. 按换行拆分、去空行；仅由标点组成的行并入上一段；命中标题行或首行时
///    另起一段，其余行并入上一段。
/// 2. 标题段按中文序号前缀切开，先在 [headingTitles] 里取最长前缀匹配；
///    未命中则退回「序号 + 遇到标点前的至多 [fallbackHeadingMaxChars] 字」。
///    标题后粘连的正文从标题末尾切出，并去掉开头分隔标点。
/// 3. 摘要定位第一个包含 [summaryAnchor] 的段落，取锚点后内容并续接后续段
///    直至长度达到 [summaryMinChars]，遇到下一个中文序号标题即停止；锚点
///    未命中时退回首个非标题段。结果超过 [summaryMaxChars] 时截断并加「…」。
///
/// [summaryAnchor] 为空串时不启用锚点，摘要直接走兜底分支。
TextSectionsResult splitTextSections(
  String text, {
  List<String> headingTitles = const [],
  String summaryAnchor = '',
  int shortHeadingMaxChars = kTextSectionsDefaultShortHeadingChars,
  int fallbackHeadingMaxChars = kTextSectionsDefaultFallbackHeadingChars,
  int summaryMinChars = kTextSectionsDefaultSummaryMinChars,
  int summaryMaxChars = kTextSectionsDefaultSummaryMaxChars,
}) {
  if (text.length > kTextSectionsMaxInputChars) {
    throw ArgumentError.value(
      text.length,
      'text',
      '正文超过 $kTextSectionsMaxInputChars 字符上限',
    );
  }
  _checkRange(
    shortHeadingMaxChars,
    'shortHeadingMaxChars',
    kTextSectionsMaxShortHeadingChars,
  );
  _checkRange(
    fallbackHeadingMaxChars,
    'fallbackHeadingMaxChars',
    kTextSectionsMaxFallbackHeadingChars,
  );
  _checkRange(summaryMinChars, 'summaryMinChars', kTextSectionsMaxSummaryChars);
  _checkRange(summaryMaxChars, 'summaryMaxChars', kTextSectionsMaxSummaryChars);
  if (summaryMaxChars < summaryMinChars) {
    throw ArgumentError.value(
      summaryMaxChars,
      'summaryMaxChars',
      '摘要上限不得小于累计阈值',
    );
  }
  if (headingTitles.length > kTextSectionsMaxHeadingTitles) {
    throw ArgumentError.value(
      headingTitles.length,
      'headingTitles',
      '标题词表超过 $kTextSectionsMaxHeadingTitles 项上限',
    );
  }
  for (final title in headingTitles) {
    if (title.isEmpty || title.length > kTextSectionsMaxHeadingTitleChars) {
      throw ArgumentError.value(
        title,
        'headingTitles',
        '标题词须为 1..$kTextSectionsMaxHeadingTitleChars 字符',
      );
    }
  }
  if (summaryAnchor.length > kTextSectionsMaxAnchorChars) {
    throw ArgumentError.value(
      summaryAnchor.length,
      'summaryAnchor',
      '摘要锚点超过 $kTextSectionsMaxAnchorChars 字符上限',
    );
  }

  final merged = _mergeParagraphs(text);
  final paragraphs = <TextSectionParagraph>[];
  for (final paragraphText in merged) {
    final isHeading = _looksLikeHeading(paragraphText, shortHeadingMaxChars);
    if (!isHeading) {
      paragraphs.add(
        TextSectionParagraph(
          text: paragraphText,
          isHeading: false,
          title: '',
          body: '',
        ),
      );
      continue;
    }
    final title = _headingOf(
      paragraphText,
      headingTitles,
      fallbackHeadingMaxChars,
    );
    paragraphs.add(
      TextSectionParagraph(
        text: paragraphText,
        isHeading: true,
        title: title,
        body: _bodyAfterHeading(paragraphText, title),
      ),
    );
  }

  final anchorFound =
      summaryAnchor.isNotEmpty &&
      merged.any((paragraph) => paragraph.contains(summaryAnchor));
  final summary = _buildSummary(
    merged,
    summaryAnchor: summaryAnchor,
    summaryMinChars: summaryMinChars,
    summaryMaxChars: summaryMaxChars,
  );
  return TextSectionsResult(
    paragraphs: List.unmodifiable(paragraphs),
    summary: summary,
    summaryAnchorFound: anchorFound,
  );
}

void _checkRange(int value, String name, int max) {
  if (value < 1 || value > max) {
    throw ArgumentError.value(value, name, '取值须为 1..$max');
  }
}

List<String> _mergeParagraphs(String text) {
  final merged = <String>[];
  for (final raw in text.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    if (_punctuationOnlyLine.hasMatch(line)) {
      if (merged.isNotEmpty) {
        merged[merged.length - 1] += line;
      }
      continue;
    }
    if (_numberedHeadingStart.hasMatch(line) ||
        _decimalHeadingStart.hasMatch(line) ||
        merged.isEmpty) {
      merged.add(line);
    } else {
      merged[merged.length - 1] += line;
    }
  }
  return merged;
}

bool _looksLikeHeading(String text, int shortHeadingMaxChars) {
  final trimmed = text.trim();
  return _numberedHeadingStart.hasMatch(trimmed) ||
      (trimmed.startsWith('（') && trimmed.length <= shortHeadingMaxChars) ||
      _decimalHeadingStart.hasMatch(trimmed);
}

String _headingOf(
  String text,
  List<String> headingTitles,
  int fallbackHeadingMaxChars,
) {
  final trimmed = text.trim();
  final match = _numberedHeadingPrefix.firstMatch(trimmed);
  if (match == null) return trimmed;
  final prefix = match.group(1)!;
  final rest = trimmed.substring(prefix.length);

  var best = '';
  for (final title in headingTitles) {
    if (rest.startsWith(title) && title.length > best.length) {
      best = title;
    }
  }
  if (best.isNotEmpty) return '$prefix$best';

  final fallback = RegExp(
    '^[^，。；：、（]{1,$fallbackHeadingMaxChars}',
  ).firstMatch(rest);
  return '$prefix${fallback?.group(0) ?? ''}';
}

String _bodyAfterHeading(String text, String title) {
  final trimmed = text.trim();
  if (trimmed.length > title.length && trimmed.startsWith(title)) {
    return trimmed
        .substring(title.length)
        .replaceFirst(_leadingSeparators, '')
        .trim();
  }
  return '';
}

String _buildSummary(
  List<String> paragraphs, {
  required String summaryAnchor,
  required int summaryMinChars,
  required int summaryMaxChars,
}) {
  final buffer = StringBuffer();
  if (summaryAnchor.isNotEmpty) {
    var start = -1;
    for (var index = 0; index < paragraphs.length; index++) {
      if (paragraphs[index].contains(summaryAnchor)) {
        start = index;
        break;
      }
    }
    if (start >= 0) {
      final rest = paragraphs[start]
          .split(summaryAnchor)
          .last
          .replaceFirst(_leadingSeparators, '')
          .trim();
      if (rest.isNotEmpty) buffer.write(rest);
      for (
        var index = start + 1;
        index < paragraphs.length && buffer.length < summaryMinChars;
        index++
      ) {
        if (_numberedHeadingStart.hasMatch(paragraphs[index])) break;
        buffer.write(paragraphs[index]);
      }
    }
  }
  if (buffer.isEmpty) {
    for (final paragraph in paragraphs) {
      if (_numberedHeadingStart.hasMatch(paragraph)) continue;
      buffer.write(paragraph);
      if (buffer.length >= summaryMinChars) break;
    }
  }
  final summary = buffer.toString().trim();
  if (summary.isEmpty) return '';
  return summary.length > summaryMaxChars
      ? '${summary.substring(0, summaryMaxChars)}…'
      : summary;
}
