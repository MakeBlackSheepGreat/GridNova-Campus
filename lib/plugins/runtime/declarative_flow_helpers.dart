part of 'declarative_flow.dart';

typedef PromptHandler =
    Future<Map<String, String>> Function(List<PromptFieldSpec> fields);

void _validateBodyTemplate(Object? value, String path) {
  if (value is Map) {
    if (value.length == 1 && value.containsKey(r'$var')) {
      if (value[r'$var'] is! String) {
        throw PluginFailure('FLOW_INVALID', '$path 的变量引用无效');
      }
      return;
    }
    for (final entry in value.entries) {
      if (entry.key is! String) {
        throw PluginFailure('FLOW_INVALID', '$path 的对象键须为文本');
      }
      _validateBodyTemplate(entry.value, '$path.${entry.key}');
    }
    return;
  }
  if (value is List) {
    for (final item in value) {
      _validateBodyTemplate(item, path);
    }
    return;
  }
  if (value is String || value is num || value is bool || value == null) return;
  throw PluginFailure('FLOW_INVALID', '$path 含不支持的值');
}

Object? _resolve(Object? template, Map<String, Object?> vars) {
  if (template is Map) {
    if (template.length == 1 && template.containsKey(r'$var')) {
      final key = template[r'$var'];
      if (key is! String || !vars.containsKey(key)) {
        throw const PluginFailure('FLOW_VARIABLE_MISSING', '请求模板引用了不存在的变量');
      }
      return vars[key];
    }
    return {
      for (final entry in template.entries)
        entry.key as String: _resolve(entry.value, vars),
    };
  }
  if (template is List) {
    return [for (final item in template) _resolve(item, vars)];
  }
  return template;
}

List<Map<String, Object?>> _parseTable(
  String html,
  String selector,
  Map<String, String> columns, {
  int tableIndex = 0,
}) {
  final document = html_parser.parse(html);
  final tables = document.querySelectorAll(selector);
  if (tableIndex < 0 || tableIndex >= tables.length) {
    throw const PluginFailure('PARSER_TABLE_NOT_FOUND', '页面中未找到目标表格');
  }
  final table = tables[tableIndex];
  final headerCells = table
      .querySelectorAll('thead th')
      .map((e) => e.text.trim())
      .toList();
  if (headerCells.isEmpty) {
    throw const PluginFailure('PARSER_COLUMNS_MISSING', '表格缺少表头');
  }
  final indices = <String, int>{};
  for (final entry in columns.entries) {
    final index = headerCells.indexOf(entry.value);
    if (index < 0) {
      throw PluginFailure('PARSER_COLUMNS_MISSING', '缺少列：${entry.value}');
    }
    indices[entry.key] = index;
  }
  final rows = <Map<String, Object?>>[];
  for (final tr in table.querySelectorAll('tbody tr')) {
    final cells = tr.querySelectorAll('td').map((e) => e.text.trim()).toList();
    if (cells.isEmpty) continue;
    final row = <String, Object?>{};
    for (final entry in indices.entries) {
      if (entry.value >= cells.length) {
        throw const PluginFailure('PARSER_TABLE_INVALID', '数据行列数不足');
      }
      row[entry.key] = cells[entry.value];
    }
    rows.add(row);
  }
  if (rows.isEmpty) {
    throw const PluginFailure('PARSER_TABLE_INVALID', '表格没有数据行');
  }
  if (rows.length > 10000) {
    throw const PluginFailure('PARSER_TABLE_INVALID', '表格超过行数上限');
  }
  return rows;
}

String _normalizeTableText(String value) =>
    value.replaceAll(RegExp(r'[\s\u00a0\u3000]+'), ' ').trim();

/// 流程侧文本归一化：`normalize_text` 算子的唯一实现。
///
/// 与 [_normalizeTableText] 的区别是「删」而不是「压成一个空格」：表格取单元格
/// 时要保留词间可读性，而专业名比对要的是「除字符外全等」，所以这里默认把空白
/// 全部丢掉。触发场景是 PDF 明文侧——PDF 抽取常把「计算机科学与技术」排成
/// 「计算机 科学 与 技术」，甚至断成两页两段，`assert containsVar` 只做字面
/// 包含，插件改不动正则也补不了跨段；把归一化做成显式算子后，插件对「PDF 里
/// 的文本」和「自己从页面拿到的专业名」各跑一遍同一算子再比较即可。
///
/// - [fullWidthToHalf]：U+FF01..U+FF5E 折回 ASCII，U+3000 折成空格；
/// - [stripWhitespace]：删掉全部空白（含制表、换行、NBSP、全角空格、零宽空格、BOM）；
/// - [lowercase]：按 Unicode 简单小写折叠（英文专业名大小写不敏感匹配）。
String normalizeFlowText(
  String value, {
  bool stripWhitespace = true,
  bool fullWidthToHalf = true,
  bool lowercase = false,
}) {
  var text = value;
  if (fullWidthToHalf) {
    final buffer = StringBuffer();
    for (final rune in text.runes) {
      if (rune >= 0xFF01 && rune <= 0xFF5E) {
        buffer.writeCharCode(rune - 0xFEE0);
      } else if (rune == 0x3000) {
        buffer.writeCharCode(0x20);
      } else {
        buffer.writeCharCode(rune);
      }
    }
    text = buffer.toString();
  }
  if (stripWhitespace) {
    // 显式列出 NBSP / 全角空格 / 零宽空格 / BOM：只依赖 \s 会让「全角空格算
    // 不算空白」取决于正则实现细节，PDF 抽取恰恰最爱吐这几种字符。
    text = text.replaceAll(RegExp(r'[\s\u00a0\u3000\u200b\ufeff]+'), '');
  }
  if (lowercase) text = text.toLowerCase();
  return text;
}

List<String> _tableRowCells(dom.Element row) => row.children
    .where((element) => element.localName == 'th' || element.localName == 'td')
    .map((element) => _normalizeTableText(element.text))
    .toList();

bool _isTablePlaceholderRow(List<String> cells) {
  final nonEmpty = cells.where((cell) => cell.isNotEmpty).toList();
  if (nonEmpty.isEmpty) return true;
  const markers = {'暂无数据', '暂无记录', '没有记录'};
  return nonEmpty.every(markers.contains);
}

List<Map<String, Object?>>? _parseTableByColumns(
  dom.Element table,
  Map<String, _TableColumnSpec> columns, {
  required bool allowEmpty,
  required bool skipIfNoHeader,
}) {
  final rows = table.querySelectorAll('tr');
  dom.Element? headerRow;
  Map<String, int?>? columnIndices;
  for (var rowIndex = 0; rowIndex < rows.length && rowIndex < 8; rowIndex++) {
    final cells = _tableRowCells(rows[rowIndex]);
    if (cells.isEmpty) continue;
    final used = <int>{};
    final indices = <String, int?>{};
    var matchedAny = false;
    for (final entry in columns.entries) {
      int? found;
      for (final alias in entry.value.aliases) {
        final normalizedAlias = _normalizeTableText(alias);
        for (var i = 0; i < cells.length; i++) {
          if (!used.contains(i) && cells[i] == normalizedAlias) {
            found = i;
            break;
          }
        }
        if (found != null) break;
      }
      if (found != null) {
        used.add(found);
        indices[entry.key] = found;
        matchedAny = true;
      }
    }
    for (final entry in columns.entries) {
      if (indices.containsKey(entry.key)) continue;
      int? found;
      for (final alias in entry.value.aliases) {
        final normalizedAlias = _normalizeTableText(alias);
        if (normalizedAlias.isEmpty) continue;
        for (var i = 0; i < cells.length; i++) {
          if (!used.contains(i) && cells[i].contains(normalizedAlias)) {
            found = i;
            break;
          }
        }
        if (found != null) break;
      }
      if (found != null) {
        used.add(found);
        indices[entry.key] = found;
        matchedAny = true;
      }
    }
    if (!matchedAny) continue;
    var requiredMatched = true;
    for (final entry in columns.entries) {
      if (!entry.value.optional && !indices.containsKey(entry.key)) {
        requiredMatched = false;
        break;
      }
    }
    if (!requiredMatched) continue;
    headerRow = rows[rowIndex];
    columnIndices = indices;
    break;
  }
  if (headerRow == null) {
    if (skipIfNoHeader) return null;
    throw const PluginFailure('PARSER_COLUMNS_MISSING', '表格缺少所需的表头列');
  }
  final headerIndex = rows.indexOf(headerRow);
  final parsed = <Map<String, Object?>>[];
  for (var rowIndex = headerIndex + 1; rowIndex < rows.length; rowIndex++) {
    final cells = _tableRowCells(rows[rowIndex]);
    if (cells.isEmpty || _isTablePlaceholderRow(cells)) continue;
    final row = <String, Object?>{};
    for (final entry in columns.entries) {
      final index = columnIndices![entry.key];
      if (index == null) {
        row[entry.key] = null;
        continue;
      }
      if (index >= cells.length) {
        throw const PluginFailure('PARSER_TABLE_INVALID', '数据行列数不足');
      }
      row[entry.key] = cells[index];
    }
    parsed.add(row);
    if (parsed.length > 10000) {
      throw const PluginFailure('PARSER_TABLE_INVALID', '表格超过行数上限');
    }
  }
  if (parsed.isEmpty && !allowEmpty) {
    throw const PluginFailure('PARSER_TABLE_INVALID', '表格没有数据行');
  }
  return parsed;
}

List<String> _tableHtmlSources(Object? input) {
  if (input is String) return [input];
  if (input is List) {
    if (input.length > 32) {
      throw const PluginFailure('FLOW_INPUT_INVALID', 'HTML 文档数量超过上限');
    }
    final out = <String>[];
    for (final item in input) {
      if (item is String) {
        out.add(item);
        continue;
      }
      if (item is Map) {
        if (item['ok'] == false) continue;
        final body = item['body'];
        if (body is String) {
          out.add(body);
          continue;
        }
      }
      throw const PluginFailure(
        'FLOW_INPUT_INVALID',
        'HTML 输入项须为文本或含 body 的对象',
      );
    }
    return out;
  }
  throw const PluginFailure('FLOW_INPUT_INVALID', 'HTML 输入须为文本或文本数组');
}

Map<String, String> _resolveRequestHeaders(
  Map<String, String> headers,
  Map<String, Object?> vars,
) => {
  for (final entry in headers.entries)
    entry.key: _interpolate(entry.value, vars, rejectCrlf: true),
};

Uri _parseRequestUri(String rawUrl) {
  final uri = Uri.tryParse(rawUrl);
  if (uri == null || uri.host.isEmpty) {
    throw const PluginFailure('FLOW_REQUEST_INVALID', '请求 URL 模板解析失败');
  }
  return uri;
}

bool _containsAnyMarker(String body, List<String> markers) {
  for (final marker in markers) {
    if (body.contains(marker)) return true;
  }
  return false;
}

String? _extractHtmlRecordValue(
  dom.Element element,
  _HtmlRecordFieldSpec spec,
) {
  for (final attribute in spec.attributes) {
    final value = element.attributes[attribute];
    if (value != null) {
      final normalized = _normalizeTableText(value);
      if (normalized.isNotEmpty) return normalized;
    }
  }
  if (!spec.textFallback) return null;
  if (!spec.attributes.contains('value')) {
    final value = element.attributes['value'];
    if (value != null) {
      final normalized = _normalizeTableText(value);
      if (normalized.isNotEmpty) return normalized;
    }
  }
  final text = _normalizeTableText(element.text);
  return text.isEmpty ? null : text;
}

// ─────────────────────────────────────────────────────────────
// extract_links：链接发现、文本聚合、信号过滤与专业过滤
// ─────────────────────────────────────────────────────────────

/// 链接来源元素到选择器的映射，供 `extract_links.sources` 使用。
const Map<String, String> _linkSourceSelectors = {
  'a': 'a[href]',
  'area': 'area[href]',
  'iframe': 'iframe[src]',
  'frame': 'frame[src]',
  'embed': 'embed[src]',
  'object': 'object[data]',
  'objectParam': 'object param',
};

/// 旧式 `<object><param>` 里被当作地址的 `name` 取值。
const Set<String> _linkObjectParamNames = {
  'src',
  'data',
  'movie',
  'url',
  'file',
  'href',
};

/// `extract_links.labelFields` 支持的标签文字来源。
const List<String> _linkLabelFields = [
  'text',
  'title',
  'ariaLabel',
  'alt',
  'download',
  'descendants',
];

/// `extract_links.pdfSignal` 的取值。
const List<String> _linkPdfSignalModes = [
  'off',
  'require',
  'requireOrDownload',
  'exclude',
];

/// 宿主内置的通用非 PDF 扩展名清单（办公文档、压缩包、图片、音视频、可执行）。
const List<String> _linkDefaultNonPdfExtensions = [
  'doc',
  'docx',
  'wps',
  'xls',
  'xlsx',
  'et',
  'ppt',
  'pptx',
  'dps',
  'odt',
  'ods',
  'odp',
  'rtf',
  'txt',
  'csv',
  'zip',
  'rar',
  '7z',
  'tar',
  'gz',
  'bz2',
  'png',
  'jpg',
  'jpeg',
  'gif',
  'bmp',
  'webp',
  'svg',
  'mp4',
  'mpeg',
  'mpg',
  'mp3',
  'wav',
  'avi',
  'mov',
  'wmv',
  'flv',
  'exe',
  'apk',
  'ipa',
  'msi',
  'dmg',
  'iso',
  'bat',
  'cmd',
  'ps1',
  'sh',
];

/// 通用的下载入口标记，URL 路径、查询参数或标签命中任一即视为下载语义。
const List<String> _linkDefaultDownloadMarkers = [
  'download',
  'downfile',
  'filedown',
  'getfile',
  'attachment',
  'attach',
  'fujian',
  'xiaza',
  '下载',
  '附件',
];

final RegExp _linkUnsafeRe = RegExp(r'[\u0000-\u001F\u007F\\]');
final RegExp _linkSpaceRe = RegExp(r'[\s\u00A0\u3000]+');
final RegExp _linkAbsoluteRe = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.\-]*:');
final RegExp _linkPdfTextRe = RegExp(
  r'\.pdf(?![a-z0-9])',
  caseSensitive: false,
);
final RegExp _linkPdfPathRe = RegExp(r'\.pdf(?:$|;)');
final RegExp _linkChineseRe = RegExp(r'[\u4e00-\u9fff]');
final RegExp _linkEdgeTrimRe = RegExp(
  r'^[-\s_—–·.•、,，:：;；/\\|]+|[-\s_—–·.•、,，:：;；/\\|]+$',
);
final RegExp _linkParenTailRe = RegExp(r'[（(【\[][^（()）【】\[\]]{0,24}[）)】\]]$');
final RegExp _linkYearTailRe = RegExp(r'(?:19|20)\d{2}(?:级|年|届|年度|版)?$');
final RegExp _linkYearLeadRe = RegExp(r'^(?:19|20)\d{2}(?:级|年|届|年度|版)?');
final RegExp _linkMajorNormRe = RegExp(r'[\s\u00A0\u3000·•・\-_/\\()（）\[\]【】]+');
final RegExp _linkParenSuffixRe = RegExp(r'[（(【\[].*$');
final RegExp _linkSegmentSplitRe = RegExp(r'[/\\|:：,，、;；]+');
final RegExp _linkPdfSuffixRe = RegExp(r'\.pdf$', caseSensitive: false);

String _foldLinkWidth(String input) {
  final out = StringBuffer();
  for (final unit in input.codeUnits) {
    if (unit == 0x3000) {
      out.writeCharCode(0x20);
    } else if (unit >= 0xFF01 && unit <= 0xFF5E) {
      out.writeCharCode(unit - 0xFEE0);
    } else {
      out.writeCharCode(unit);
    }
  }
  return out.toString();
}

String _compactLinkText(String input) =>
    _foldLinkWidth(input).replaceAll(_linkSpaceRe, '').toLowerCase();

bool _isHttpLink(Uri uri) {
  final scheme = uri.scheme.toLowerCase();
  return (scheme == 'http' || scheme == 'https') && uri.host.isNotEmpty;
}

bool _isSameOriginAs(Uri a, Uri b) {
  if (!_isHttpLink(a) || !_isHttpLink(b)) return false;
  if (a.scheme.toLowerCase() != b.scheme.toLowerCase()) return false;
  if (a.host.toLowerCase() != b.host.toLowerCase()) return false;
  return a.port == b.port;
}

String _linkSafePath(Uri uri) {
  try {
    return Uri.decodeComponent(uri.path);
  } catch (_) {
    return '';
  }
}

List<String> _linkPathSegments(Uri uri) => _linkSafePath(
  uri,
).split('/').where((segment) => segment.trim().isNotEmpty).toList();

Map<String, List<String>> _linkQueryParams(Uri uri) {
  try {
    return uri.queryParametersAll;
  } catch (_) {
    return const {};
  }
}

List<String> _linkQueryValues(Uri uri) {
  final out = <String>[];
  for (final values in _linkQueryParams(uri).values) {
    for (final value in values) {
      final trimmed = value.trim();
      if (trimmed.isNotEmpty) out.add(trimmed);
    }
  }
  return out;
}

String? _linkRawLocation(dom.Element element) {
  switch (element.localName) {
    case 'a':
    case 'area':
      return element.attributes['href'];
    case 'iframe':
    case 'frame':
    case 'embed':
      return element.attributes['src'];
    case 'object':
      return element.attributes['data'];
    case 'param':
      final parent = element.parent;
      if (parent is! dom.Element || parent.localName != 'object') return null;
      if ((parent.attributes['data'] ?? '').trim().isNotEmpty) return null;
      final name = (element.attributes['name'] ?? '').trim().toLowerCase();
      if (!_linkObjectParamNames.contains(name)) return null;
      return element.attributes['value'];
    default:
      return element.attributes['href'] ??
          element.attributes['src'] ??
          element.attributes['data'];
  }
}

String _linkSelectorFor(List<String> sources) {
  if (sources.isEmpty) return _linkSourceSelectors['a']!;
  final selectors = <String>[];
  for (final source in sources) {
    final selector = _linkSourceSelectors[source];
    if (selector != null) selectors.add(selector);
  }
  return selectors.isEmpty ? _linkSourceSelectors['a']! : selectors.join(', ');
}

/// `<param>` 候选的标签与信号取自它所属的 `<object>`。
dom.Element _linkOwner(dom.Element element) {
  if (element.localName != 'param') return element;
  final parent = element.parent;
  if (parent is dom.Element && parent.localName == 'object') return parent;
  return element;
}

/// `<base href>` 仅在可解析为安全 http(s) 地址且不带用户信息时生效。
Uri _linkDocumentBase(dom.Document document, Uri page) {
  final raw = document.querySelector('base[href]')?.attributes['href'];
  if (raw == null) return page;
  final href = raw.trim();
  if (href.isEmpty || _linkUnsafeRe.hasMatch(href)) return page;
  try {
    final base = page.resolve(href);
    if (_isHttpLink(base) && base.userInfo.isEmpty) {
      return base.removeFragment();
    }
  } catch (_) {
    // 非法 <base> 忽略，退回页面地址。
  }
  return page;
}

Uri? _linkResolve(String raw, Uri base, Uri page) {
  final href = raw.trim();
  if (href.isEmpty || href.startsWith('#')) return null;
  if (_linkUnsafeRe.hasMatch(href)) return null;
  Uri uri;
  try {
    uri = base.resolve(href);
  } catch (_) {
    return null;
  }
  if (uri.userInfo.isNotEmpty) return null;
  if (!_isSameOriginAs(page, uri)) return null;
  return uri.removeFragment();
}

/// 查询参数若夹带绝对地址或 `//` 开头的外部位置，整条链接视为不安全。
bool _linkHasUnsafeNestedQuery(Uri uri, Uri page) {
  for (final value in _linkQueryValues(uri)) {
    if (_linkUnsafeRe.hasMatch(value)) return true;
    final looksAbsolute =
        value.startsWith('//') || _linkAbsoluteRe.hasMatch(value);
    if (!looksAbsolute) continue;
    Uri? nested;
    try {
      nested = page.resolve(value);
    } catch (_) {
      return true;
    }
    if (!_isHttpLink(nested) || nested.userInfo.isNotEmpty) return true;
    if (!_isSameOriginAs(page, nested)) return true;
  }
  return false;
}

String _linkLabel(dom.Element element, List<String> fields) {
  final parts = <String>[];
  void add(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return;
    final normalized = _normalizeTableText(trimmed);
    if (normalized.isNotEmpty) parts.add(normalized);
  }

  for (final field in fields) {
    switch (field) {
      case 'text':
        add(element.text);
      case 'title':
        add(element.attributes['title']);
      case 'ariaLabel':
        add(element.attributes['aria-label']);
      case 'alt':
        add(element.attributes['alt']);
      case 'download':
        add(element.attributes['download']);
      case 'descendants':
        for (final child in element.querySelectorAll('img[alt], [title]')) {
          add(child.attributes['alt']);
          add(child.attributes['title']);
        }
    }
  }
  return parts.join(' ');
}

RegExp? _linkExtensionRegex(List<String> extensions) {
  final escaped = extensions.map(RegExp.escape).toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  if (escaped.isEmpty) return null;
  return RegExp(
    '\\.(?:${escaped.join('|')})(?:\$|[?#\\s;,)])',
    caseSensitive: false,
  );
}

RegExp? _linkMarkerRegex(List<String> markers) {
  final escaped = markers.map(RegExp.escape).toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  if (escaped.isEmpty) return null;
  return RegExp(escaped.join('|'), caseSensitive: false);
}

bool _linkPathLooksLikePdf(String path) =>
    _linkPdfPathRe.hasMatch(_foldLinkWidth(path).trim().toLowerCase());

bool _linkQueryValueLooksLikePdf(String value) {
  var folded = _foldLinkWidth(value).trim();
  if (folded.contains('%')) {
    try {
      folded = Uri.decodeFull(folded);
    } catch (_) {
      // 保留原值继续判断。
    }
  }
  return _linkPdfTextRe.hasMatch(folded);
}

bool _linkHasNonPdfExtension(String value, RegExp? nonPdfRe) {
  if (nonPdfRe == null) return false;
  return nonPdfRe.hasMatch(_foldLinkWidth(value).trim().toLowerCase());
}

/// 负向过滤使用的「文件名类文本」：只取最后一段路径与文件名类查询参数，
/// 避免把栏目标题误当成附件标题。
String _linkFileText(Uri uri) {
  final parts = <String>[];
  final segments = _linkPathSegments(uri);
  if (segments.isNotEmpty) parts.add(segments.last);
  for (final entry in _linkQueryParams(uri).entries) {
    final key = entry.key.toLowerCase();
    final nameLike =
        key.contains('name') ||
        key.contains('file') ||
        key.contains('title') ||
        key.contains('attach') ||
        key.contains('doc') ||
        key.contains('path');
    for (final value in entry.value) {
      if (nameLike || _linkPdfTextRe.hasMatch(value)) parts.add(value);
    }
  }
  return parts.join(' ');
}

bool _linkHasDownloadSemantics(
  dom.Element element,
  Uri uri,
  String label,
  RegExp? downloadRe,
) {
  if (element.attributes.containsKey('download')) return true;
  if (downloadRe != null) {
    final buffer = StringBuffer(_linkSafePath(uri))..write(' ');
    for (final entry in _linkQueryParams(uri).entries) {
      buffer
        ..write(entry.key)
        ..write(' ')
        ..write(entry.value.join(' '))
        ..write(' ');
    }
    if (downloadRe.hasMatch(_foldLinkWidth(buffer.toString()))) return true;
    if (downloadRe.hasMatch(_foldLinkWidth(label))) return true;
  }
  return _linkPdfTextRe.hasMatch(_foldLinkWidth(label));
}

class _LinkSignals {
  const _LinkSignals({
    required this.declaredPdf,
    required this.pathPdf,
    required this.queryPdf,
    required this.labelPdf,
    required this.pathNonPdf,
    required this.queryNonPdf,
    required this.download,
  });
  final bool declaredPdf;
  final bool pathPdf;
  final bool queryPdf;
  final bool labelPdf;
  final bool pathNonPdf;
  final bool queryNonPdf;
  final bool download;

  bool get pdfLike => declaredPdf || pathPdf || queryPdf || labelPdf;
}

_LinkSignals _linkSignals(
  dom.Element element,
  Uri uri,
  String label, {
  required RegExp? nonPdfRe,
  required RegExp? downloadRe,
}) {
  final type = (element.attributes['type'] ?? '').toLowerCase();
  final path = _linkSafePath(uri);
  final values = _linkQueryValues(uri);
  return _LinkSignals(
    declaredPdf: type.contains('pdf'),
    pathPdf: _linkPathLooksLikePdf(path),
    queryPdf: values.any(_linkQueryValueLooksLikePdf),
    labelPdf: _linkPdfTextRe.hasMatch(_foldLinkWidth(label)),
    pathNonPdf: _linkHasNonPdfExtension(path, nonPdfRe),
    queryNonPdf: values.any(
      (value) => _linkHasNonPdfExtension(value, nonPdfRe),
    ),
    download: _linkHasDownloadSemantics(element, uri, label, downloadRe),
  );
}

/// 按 `pdfSignal` 模式判定候选是否保留。
///
/// - `off`：不做 PDF 判定；
/// - `require`：只保留带 PDF 信号的地址，明确指向非 PDF 附件的一律排除；
/// - `requireOrDownload`：带 PDF 信号，或缺少 PDF 信号但命中下载语义；
/// - `exclude`：丢弃带 PDF 信号或已指向非 PDF 附件的地址（用于发现页面链接）。
bool _linkPassesSignal(String mode, _LinkSignals signals) {
  switch (mode) {
    case 'require':
      if (!signals.declaredPdf &&
          !signals.pathPdf &&
          (signals.pathNonPdf || signals.queryNonPdf)) {
        return false;
      }
      return signals.pdfLike;
    case 'requireOrDownload':
      if (!signals.declaredPdf && !signals.pathPdf && signals.pathNonPdf) {
        return false;
      }
      if (!signals.declaredPdf &&
          !signals.pathPdf &&
          !signals.queryPdf &&
          signals.queryNonPdf) {
        return false;
      }
      if (signals.pdfLike) return true;
      return signals.download;
    case 'exclude':
      if (signals.pdfLike) return false;
      return !signals.pathNonPdf;
    default:
      return true;
  }
}

String _normMajorToken(String input) =>
    _foldLinkWidth(input).toLowerCase().replaceAll(_linkMajorNormRe, '');

RegExp? _linkTokenTailRegex(List<String> tokens) {
  if (tokens.isEmpty) return null;
  final escaped = tokens.map(RegExp.escape).toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  return RegExp('(?:${escaped.join('|')})\$', caseSensitive: false);
}

/// 其他专业判定：组合文本命中目标专业变体则保留，否则按「…专业」后缀、
/// 方案关键词前的专业名、纯专业名 token、路径片段与查询值判定。
class _MajorTarget {
  _MajorTarget._({
    required this.variants,
    required this.spec,
    required this.orgSuffixRe,
    required this.collegePrefixRe,
    required this.stripSuffixRe,
    required this.stripPrefixRe,
    required this.claimSuffixRe,
    required this.notMajorTokens,
  });

  final List<String> variants;
  final _MajorFilterSpec spec;
  final RegExp? orgSuffixRe;
  final RegExp? collegePrefixRe;
  final RegExp? stripSuffixRe;
  final RegExp? stripPrefixRe;
  final RegExp? claimSuffixRe;
  final Set<String> notMajorTokens;

  static _MajorTarget? create(String major, _MajorFilterSpec spec) {
    final folded = _foldLinkWidth(major).trim();
    if (folded.isEmpty) return null;

    final variants = <String>[];
    void add(String value) {
      final normalized = _normMajorToken(value);
      if (normalized.length >= 2 && !variants.contains(normalized)) {
        variants.add(normalized);
      }
    }

    add(folded);
    add(folded.replaceAll(_linkParenSuffixRe, '').trim());
    final suffix = spec.majorSuffix;
    if (suffix != null) {
      for (final value in List<String>.of(variants)) {
        if (value.endsWith(suffix) && value.length > suffix.length) {
          add(value.substring(0, value.length - suffix.length));
        }
      }
    }
    if (variants.isEmpty) return null;

    final collegeSuffixes = [
      for (final value in spec.orgSuffixes)
        if (value.length >= 2) value,
    ];
    return _MajorTarget._(
      variants: variants,
      spec: spec,
      orgSuffixRe: _linkTokenTailRegex(spec.orgSuffixes),
      collegePrefixRe: collegeSuffixes.isEmpty
          ? null
          : RegExp(
              '^.{1,20}?(?:${collegeSuffixes.map(RegExp.escape).join('|')})'
              '(?=.{2,}\$)',
              caseSensitive: false,
            ),
      stripSuffixRe: _linkTokenTailRegex(spec.stripSuffixes),
      stripPrefixRe: spec.stripPrefixes.isEmpty
          ? null
          : RegExp(
              '^(?:${spec.stripPrefixes.map(RegExp.escape).join('|')})',
              caseSensitive: false,
            ),
      claimSuffixRe: suffix == null
          ? null
          : RegExp(
              '([\\u4e00-\\u9fff]{1,16})${RegExp.escape(suffix)}',
              caseSensitive: false,
            ),
      notMajorTokens: spec.notMajorTokens.map(_normMajorToken).toSet(),
    );
  }

  String? clean(String raw) {
    var text = _foldLinkWidth(raw).trim();
    if (text.isEmpty || text.length > 40) return null;

    var guard = 0;
    while (text.isNotEmpty && guard++ < 24) {
      final before = text;
      final paren = _linkParenTailRe.firstMatch(text);
      if (paren != null && paren.start > 0) {
        text = text.substring(0, paren.start);
      }
      final year = _linkYearTailRe.firstMatch(text);
      if (year != null && year.start > 0) {
        text = text.substring(0, year.start);
      }
      final suffix = stripSuffixRe?.firstMatch(text);
      if (suffix != null && suffix.start > 0) {
        text = text.substring(0, suffix.start);
      }
      text = text.replaceAll(_linkEdgeTrimRe, '');
      final lead = stripPrefixRe?.firstMatch(text);
      if (lead != null && lead.end < text.length) {
        text = text.substring(lead.end);
      }
      final leadYear = _linkYearLeadRe.firstMatch(text);
      if (leadYear != null && leadYear.end < text.length) {
        text = text.substring(leadYear.end);
      }
      text = text.replaceAll(_linkEdgeTrimRe, '');
      if (text == before) break;
    }

    if (text.isEmpty) return null;
    if (orgSuffixRe != null && orgSuffixRe!.hasMatch(text)) return null;

    final college = collegePrefixRe?.firstMatch(text);
    if (college != null) text = text.substring(college.end);
    text = text.replaceAll(_linkEdgeTrimRe, '');

    final chinese = _linkChineseRe.allMatches(text).length;
    if (chinese < 2) return null;
    if (notMajorTokens.contains(_normMajorToken(text))) return null;
    if (orgSuffixRe != null && orgSuffixRe!.hasMatch(text) && chinese <= 14) {
      return null;
    }
    return text;
  }

  /// 返回 true 表示这条链接明确属于其他专业，应排除。
  bool excludes(String label, Uri uri) {
    final path = _linkSafePath(uri);
    final segments = _linkPathSegments(uri);
    final values = _linkQueryValues(uri);
    final combined = _normMajorToken(
      <String>[label, path, ...values].join(' '),
    );
    for (final variant in variants) {
      if (combined.contains(variant)) return false;
    }

    for (final raw in <String>[label, path, ...values]) {
      final text = _foldLinkWidth(raw).toLowerCase();
      if (_claimsSuffixMajor(text)) return true;
      if (_claimsBeforePlanKeyword(text)) return true;
    }

    if (_looksLikeMajorToken(label)) return true;
    for (var i = 0; i < segments.length - 1; i++) {
      if (_looksLikeMajorToken(segments[i])) return true;
    }
    for (final value in values) {
      if (_looksLikeMajorToken(value)) return true;
    }
    return false;
  }

  bool _claimsSuffixMajor(String text) {
    final pattern = claimSuffixRe;
    if (pattern == null) return false;
    for (final match in pattern.allMatches(text)) {
      if (clean(match.group(1)!) != null) return true;
    }
    return false;
  }

  bool _claimsBeforePlanKeyword(String text) {
    var start = -1;
    for (final keyword in spec.planKeywords) {
      final index = text.indexOf(keyword.toLowerCase());
      if (index < 0) continue;
      if (start < 0 || index < start) start = index;
    }
    if (start <= 0) return false;
    final before = text.substring(0, start);
    final segments = before.split(_linkSegmentSplitRe);
    final segment = segments.last;
    final candidate = segment.isEmpty ? before : segment;
    return clean(candidate) != null;
  }

  bool _looksLikeMajorToken(String raw) {
    var text = _foldLinkWidth(raw).trim().replaceAll(_linkSpaceRe, '');
    if (text.isEmpty) return false;
    var guard = 0;
    var changed = true;
    while (changed && text.isNotEmpty && guard++ < 8) {
      changed = false;
      final match = stripSuffixRe?.firstMatch(text);
      if (match != null && match.start > 0) {
        text = text.substring(0, match.start);
        changed = true;
      }
    }
    text = text.replaceFirst(_linkPdfSuffixRe, '');
    return clean(text) != null;
  }
}

/// 执行 `extract_links`：按声明的来源元素发现候选，逐条做安全校验与过滤。
List<Map<String, Object?>> _extractLinks(
  _ExtractLinksStep step,
  String html,
  Uri page, {
  _MajorTarget? major,
}) {
  final document = html_parser.parse(html);
  final base = _linkDocumentBase(document, page);
  final selector = step.selector ?? _linkSelectorFor(step.sources);
  List<dom.Element> elements;
  try {
    elements = document.querySelectorAll(selector);
  } catch (_) {
    throw const PluginFailure('FLOW_INVALID', 'extract_links.selector 无效');
  }

  final nonPdfRe = _linkExtensionRegex([
    ..._linkDefaultNonPdfExtensions,
    ...step.excludeExtensions,
  ]);
  final downloadRe = _linkMarkerRegex([
    ..._linkDefaultDownloadMarkers,
    ...step.downloadMarkers,
  ]);

  final out = <Map<String, Object?>>[];
  // 当前页面自身不算候选，避免详情页发现出现自指链接。
  final seenUrls = <String>{page.removeFragment().toString()};
  final seenLabels = <String>{};
  for (final element in elements) {
    final raw = _linkRawLocation(element);
    if (raw == null) continue;
    final resolved = _linkResolve(raw, base, page);
    if (resolved == null) continue;
    if (_linkHasUnsafeNestedQuery(resolved, page)) continue;

    final owner = _linkOwner(element);
    final label = _linkLabel(owner, step.labelFields);
    if (label.isEmpty) continue;
    if (step.includeTextAny.isNotEmpty &&
        !step.includeTextAny.any(label.contains)) {
      continue;
    }
    if (step.matchAny.isNotEmpty) {
      final haystack = _compactLinkText(
        <String>[
          label,
          _linkSafePath(resolved),
          for (final entry in _linkQueryParams(resolved).entries) ...[
            entry.key,
            ...entry.value,
          ],
        ].join(' '),
      );
      if (!step.matchAny.any(
        (token) => haystack.contains(_compactLinkText(token)),
      )) {
        continue;
      }
    }
    final labelPattern = step.labelPattern;
    if (labelPattern != null &&
        !labelPattern.hasMatch(_compactLinkText(label))) {
      continue;
    }

    var target = resolved;
    String? wrapperUrl;
    final unwrapParam = step.unwrapQueryParam;
    if (unwrapParam != null) {
      final values = _linkQueryParams(resolved)[unwrapParam];
      final inner = (values == null || values.isEmpty ? '' : values.first)
          .trim();
      if (inner.isNotEmpty) {
        var innerUri = Uri.tryParse(inner);
        if (innerUri == null) continue;
        if (!innerUri.hasScheme) {
          try {
            innerUri = page.resolveUri(innerUri);
          } catch (_) {
            continue;
          }
        }
        if (!_isSameOriginAs(page, innerUri) || innerUri.userInfo.isNotEmpty) {
          continue;
        }
        if (_linkHasUnsafeNestedQuery(innerUri, page)) continue;
        wrapperUrl = resolved.toString();
        target = innerUri.removeFragment();
      }
    }

    final url = target.toString();
    if (step.excludeUrlContains.any(
      (part) => raw.contains(part) || url.contains(part),
    )) {
      continue;
    }
    final signals = _linkSignals(
      owner,
      target,
      label,
      nonPdfRe: nonPdfRe,
      downloadRe: downloadRe,
    );
    if (!_linkPassesSignal(step.pdfSignal, signals)) continue;
    if (step.excludeTextAny.isNotEmpty) {
      final negative = _compactLinkText('$label ${_linkFileText(target)}');
      if (step.excludeTextAny.any(
        (token) => negative.contains(_compactLinkText(token)),
      )) {
        continue;
      }
    }
    if (major != null && major.excludes(label, target)) continue;

    if (!seenUrls.add(url) || !seenLabels.add(label)) continue;
    out.add({
      'label': label,
      'url': url,
      if (wrapperUrl != null) 'unwrapped': true,
      'wrapperUrl': ?wrapperUrl,
    });
    if (out.length >= step.max) break;
  }
  return out;
}

// ─────────────────────────────────────────────────────────────
// match_records：文本按元素分条匹配、数值校验、去重与页级标志
// ─────────────────────────────────────────────────────────────

/// 单次 `match_records` 可接受的输入元素数。
const int _kRecordMaxItems = 256;

/// 单次 `match_records` 可接受的输入文本总字符数。
const int _kRecordMaxTotalChars = 1024 * 1024;

/// 单个元素文本的字符上限，同时限制单个正则在该文本上的回溯成本。
const int _kRecordMaxItemChars = 64 * 1024;

/// 单次 `match_records` 最多扫描的匹配数，用于兜住会命中每个位置的模式。
const int _kRecordMaxScannedMatches = 20000;

/// 一个匹配作用域：元素文本与它在输入里的原始下标。
class _RecordScope {
  const _RecordScope(this.index, this.text);
  final int index;
  final String text;
}

/// 把 `match_records` 输入整理成「每个元素一段文本」，保留原始下标。
List<_RecordScope> _recordScopes(Object? input, String? itemPath) {
  if (input is String) {
    if (input.length > _kRecordMaxItemChars) {
      throw const PluginFailure('FLOW_INPUT_INVALID', 'match_records 单段文本超过上限');
    }
    return input.trim().isEmpty ? const [] : [_RecordScope(0, input)];
  }
  if (input is! List) {
    throw const PluginFailure(
      'FLOW_INPUT_INVALID',
      'match_records 输入须为文本或文本数组',
    );
  }
  if (input.length > _kRecordMaxItems) {
    throw const PluginFailure('FLOW_INPUT_INVALID', 'match_records 输入项数超过上限');
  }
  final out = <_RecordScope>[];
  var total = 0;
  for (var index = 0; index < input.length; index++) {
    final item = input[index];
    String? text;
    if (item is String) {
      text = item;
    } else if (item is Map) {
      if (item['ok'] == false) continue;
      final error = item['error'];
      if (error is String && error.trim().isNotEmpty) continue;
      try {
        final value = _readJsonPath(item, itemPath ?? 'text');
        if (value is String) text = value;
      } on PluginFailure {
        continue;
      }
    } else {
      throw const PluginFailure(
        'FLOW_INPUT_INVALID',
        'match_records 输入项须为文本或含文本字段的对象',
      );
    }
    if (text == null) continue;
    if (text.length > _kRecordMaxItemChars) {
      throw const PluginFailure('FLOW_INPUT_INVALID', 'match_records 单段文本超过上限');
    }
    if (text.trim().isEmpty) continue;
    total += text.length;
    if (total > _kRecordMaxTotalChars) {
      throw const PluginFailure(
        'FLOW_INPUT_INVALID',
        'match_records 输入文本总量超过上限',
      );
    }
    out.add(_RecordScope(index, text));
  }
  return out;
}

double? _recordNumber(Object? value) {
  if (value == null) return null;
  final text = value.toString().trim();
  if (text.isEmpty) return null;
  return double.tryParse(text);
}

String _recordGroupText(Map<String, Object?> record, String group) {
  final value = record[group];
  return value is String ? value.trim() : '';
}

/// 隔离区入口：在独立 isolate 里执行匹配，避免不受信任正则卡住主 isolate。
void _recordMatchEntry(Map<String, Object?> payload) {
  final reply = payload['reply'] as SendPort;
  try {
    reply.send({'ok': true, 'records': _runRecordMatch(payload)});
  } on PluginFailure catch (failure) {
    reply.send({'ok': false, 'code': failure.code, 'message': failure.message});
  } catch (_) {
    reply.send({
      'ok': false,
      'code': 'FLOW_INPUT_INVALID',
      'message': '文本匹配失败',
    });
  }
}

/// 纯数据版匹配实现：可在隔离区里跑，也可在单测里直接调用。
List<Map<String, Object?>> _runRecordMatch(Map<String, Object?> payload) {
  final multiLine = payload['multiLine'] == true;
  final caseSensitive = payload['caseSensitive'] != false;
  RegExp compile(Object? source) =>
      RegExp('$source', multiLine: multiLine, caseSensitive: caseSensitive);

  final pattern = compile(payload['pattern']);
  final requireSource = payload['requireItemMatches'];
  final requireItemMatches = requireSource is String
      ? compile(requireSource)
      : null;
  final groupNames = (payload['groupNames'] as List).cast<String>();
  final dedupeBy = (payload['dedupeBy'] as List).cast<String>();
  final max = payload['max'] as int;
  final rules = [
    for (final raw in (payload['rules'] as List? ?? const []))
      _RecordRulePayload.fromJson((raw as List).cast<Object?>()),
  ];
  final flags = <String, List<Object?>>{
    for (final entry in (payload['flags'] as Map? ?? const {}).entries)
      entry.key as String: (entry.value as List).cast<Object?>(),
  };

  final out = <Map<String, Object?>>[];
  final seen = <String>{};
  var scanned = 0;
  for (final rawScope in (payload['scopes'] as List)) {
    final scope = (rawScope as List).cast<Object?>();
    final itemIndex = scope[0] as int;
    final text = scope[1] as String;
    final itemMatched = requireItemMatches?.hasMatch(text) ?? false;
    for (final match in pattern.allMatches(text)) {
      scanned++;
      if (scanned > _kRecordMaxScannedMatches) {
        throw const PluginFailure(
          'FLOW_INPUT_INVALID',
          'match_records 匹配次数超过上限',
        );
      }
      final record = <String, Object?>{
        for (final name in groupNames) name: match.namedGroup(name),
      };
      if (!_recordPassesRules(rules, record)) continue;
      record['_item'] = itemIndex;
      if (requireItemMatches != null) record['_itemMatched'] = itemMatched;
      for (final entry in flags.entries) {
        record[entry.key] = _recordFlagValue(entry.value, record, text);
      }
      if (dedupeBy.isNotEmpty) {
        final key = dedupeBy
            .map((name) => _recordGroupText(record, name))
            .join('\u0000');
        if (!seen.add(key)) continue;
      }
      out.add(record);
      if (out.length > max) {
        throw const PluginFailure('FLOW_MAP_INVALID', 'match_records 记录数超过上限');
      }
    }
  }
  return out;
}

/// 过滤规则的可传输形态。
class _RecordRulePayload {
  _RecordRulePayload(this.kind, this.target, this.parts, this.group);

  factory _RecordRulePayload.fromJson(List<Object?> raw) {
    final kind = raw[0] as String;
    if (kind == 'groupSum') {
      return _RecordRulePayload(
        kind,
        raw[1] as String,
        (raw[2] as List).cast<String>(),
        null,
      );
    }
    return _RecordRulePayload(kind, null, const [], raw[1] as String);
  }

  final String kind;
  final String? target;
  final List<String> parts;
  final String? group;
}

bool _recordPassesRules(
  List<_RecordRulePayload> rules,
  Map<String, Object?> record,
) {
  for (final rule in rules) {
    switch (rule.kind) {
      case 'groupSum':
        final target = _recordNumber(record[rule.target]);
        if (target == null) return false;
        var sum = 0.0;
        for (final part in rule.parts) {
          final value = _recordNumber(record[part]);
          if (value == null) return false;
          sum += value;
        }
        if ((target - sum).abs() > 1e-6) return false;
      default:
        if (_recordGroupText(record, rule.group!).isEmpty) return false;
    }
  }
  return true;
}

bool _recordFlagValue(
  List<Object?> flag,
  Map<String, Object?> record,
  String text,
) {
  final requireAll = flag[0] as bool;
  var anyTrue = false;
  var allTrue = true;
  for (final rawCondition in (flag[1] as List)) {
    final condition = (rawCondition as List).cast<Object?>();
    final kind = condition[0] as String;
    final group = condition[1] as String?;
    final source = condition[2] as String?;
    final bool value;
    switch (kind) {
      case 'itemMatches':
        value = RegExp(source!).hasMatch(text);
      case 'groupMatches':
        value = RegExp(source!).hasMatch(_recordGroupText(record, group!));
      default:
        value = _recordGroupText(record, group!).isNotEmpty;
    }
    if (value) {
      anyTrue = true;
    } else {
      allTrue = false;
    }
  }
  return requireAll ? allTrue : anyTrue;
}

/// 执行 `match_records`：在独立 isolate 内匹配，超时即终止并报错。
Future<List<Map<String, Object?>>> _matchRecords(
  _MatchRecordsStep step,
  Object? input,
) async {
  final scopes = _recordScopes(input, step.itemPath);
  if (scopes.isEmpty) return const [];
  final payload = <String, Object?>{
    'pattern': step.patternSource,
    'multiLine': step.multiLine,
    'caseSensitive': step.caseSensitive,
    'requireItemMatches': step.requireItemMatchesSource,
    'groupNames': step.groupNames,
    'rules': [
      for (final rule in step.rules)
        rule.kind == 'groupSum'
            ? ['groupSum', rule.target, rule.parts]
            : ['groupNotEmpty', rule.group],
    ],
    'flags': {
      for (final entry in step.flags.entries)
        entry.key: [
          entry.value.requireAll,
          [
            for (final condition in entry.value.conditions)
              [condition.kind, condition.group, condition.patternSource],
          ],
        ],
    },
    'dedupeBy': step.dedupeBy,
    'max': step.max,
    'scopes': [
      for (final scope in scopes) [scope.index, scope.text],
    ],
  };
  final receive = ReceivePort();
  Isolate? isolate;
  try {
    payload['reply'] = receive.sendPort;
    isolate = await Isolate.spawn(
      _recordMatchEntry,
      payload,
      debugName: 'match_records',
    );
    final message = await receive.first.timeout(
      Duration(milliseconds: step.maxMillis),
    );
    final reply = (message as Map).cast<String, Object?>();
    if (reply['ok'] != true) {
      throw PluginFailure(
        '${reply['code'] ?? 'FLOW_RECORDS_FAILED'}',
        '${reply['message'] ?? '文本匹配失败'}',
      );
    }
    return [
      for (final row in (reply['records'] as List))
        (row as Map).cast<String, Object?>(),
    ];
  } on TimeoutException {
    throw const PluginFailure('FLOW_RECORDS_TIMEOUT', '文本匹配超过时间上限');
  } finally {
    isolate?.kill(priority: Isolate.immediate);
    receive.close();
  }
}

// ─────────────────────────────────────────────────────────────
// 列表排序与日期窗口：sort_list / filter_list 日期与成员过滤
// ─────────────────────────────────────────────────────────────

/// 把变量值解析成日期时间；非文本、空串或不可解析时返回 null。
DateTime? _parseFlowDateTime(Object? raw) {
  final text = raw == null ? '' : '$raw'.trim();
  if (text.isEmpty) return null;
  return DateTime.tryParse(text);
}

/// 取出排序键对应的原始值：`field` 为空表示元素本身是标量。
Object? _sortFieldValue(Object? item, String? field) {
  if (field == null) return item;
  return item is Map ? item[field] : null;
}

/// 按 `kind` 归一化排序值；null、空串或不可解析都算缺失。
({bool missing, Object? value}) _sortKeyValue(
  Object? item,
  _SortKey key, [
  String? resolvedField,
]) {
  final raw = _sortFieldValue(item, resolvedField ?? key.field);
  final text = raw == null ? '' : '$raw'.trim();
  if (text.isEmpty) return (missing: true, value: null);
  switch (key.kind) {
    case 'number':
      final number = double.tryParse(text);
      return number == null
          ? (missing: true, value: null)
          : (missing: false, value: number);
    case 'date':
    case 'dateTime':
      final parsed = DateTime.tryParse(text);
      return parsed == null
          ? (missing: true, value: null)
          : (missing: false, value: parsed);
    case 'string':
      return (missing: false, value: text);
    default:
      final number = double.tryParse(text);
      if (number != null) return (missing: false, value: number);
      final parsed = DateTime.tryParse(text);
      if (parsed != null) return (missing: false, value: parsed);
      return (missing: false, value: text);
  }
}

/// 缺失值的位置由 `missing` 决定，与升降序无关。
int _compareSortKeys(
  ({bool missing, Object? value}) a,
  ({bool missing, Object? value}) b,
  _SortKey key, {
  bool? descending,
}) {
  if (a.missing && b.missing) return 0;
  if (a.missing) return key.missingFirst ? -1 : 1;
  if (b.missing) return key.missingFirst ? 1 : -1;
  final left = a.value;
  final right = b.value;
  int result;
  if (left is num && right is num) {
    result = left.compareTo(right);
  } else if (left is DateTime && right is DateTime) {
    result = left.compareTo(right);
  } else {
    result = left.toString().compareTo(right.toString());
  }
  return (descending ?? key.descending) ? -result : result;
}
