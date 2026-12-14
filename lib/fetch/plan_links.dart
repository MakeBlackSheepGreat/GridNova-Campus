/// 培养方案 PDF 链接提取。
///
/// 纯函数：只解析 HTML、解析并校验地址，不发起网络请求、不下载、不解析 PDF。
library;

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

/// 从教务页面 [html] 中提取培养方案 PDF（含嵌入文档）的同源地址。
///
/// - 支持 `<a href>`、`<area href>`，以及
///   `<iframe/frame/embed src>`、`<object data>`（含旧式 `<param>` 回退）；
/// - 相对地址按页面（及页面内首个可用 `<base href>`）解析，保留查询参数；
/// - 只接受与 [page] 严格同源（协议、主机、端口均一致）的 http/https 地址；
/// - 仅保留链接文字、标题或文件名明确带有「培养方案 / 培养计划 / plan」等
///   方案语义，且确实指向 PDF 或明确下载入口的地址；通知、名单、成绩单、
///   Word/压缩包等无关附件会被排除；
/// - 提供 [major] 时，排除明确标注为其他专业的方案；未写明专业的通用方案
///   与只写到学院层级的方案保留；
/// - 返回值按文档出现顺序去重，去掉 URL 片段（`#...`）。
///
/// [page] 本身必须是带主机名的 http/https 地址，否则返回空列表。
List<Uri> planPdfLinks(
  String html,
  Uri page, {
  String? major,
  bool inPlanPage = false,
}) {
  if (html.trim().isEmpty) return const [];
  if (!_isHttpUri(page) || page.host.trim().isEmpty) return const [];
  if (page.userInfo.isNotEmpty) return const [];

  final document = html_parser.parse(html);
  final base = _documentBase(document, page);
  final target = _MajorTarget.parse(major);
  final out = <Uri>[];
  final seen = <String>{};

  void consider(dom.Element element, String? raw) {
    if (raw == null) return;
    final dom.Element owner;
    if (element.localName == 'param') {
      final parent = element.parent;
      owner = parent is dom.Element ? parent : element;
    } else {
      owner = element;
    }
    final uri = _resolveSameOrigin(raw, base, page);
    if (uri == null) return;
    if (_hasUnsafeNestedLocation(uri, page)) return;

    final label = '${_labelOf(owner)}${inPlanPage ? ' 培养方案' : ''}';
    if (!_isPlanDocument(owner, uri, label)) return;
    if (target != null && target.excludes(label, uri)) return;
    if (!seen.add(uri.toString())) return;
    out.add(uri);
  }

  final elements = document.querySelectorAll(
    'a[href], area[href], iframe[src], frame[src], embed[src], '
    'object[data], object param',
  );
  for (final element in elements) {
    consider(element, _rawLocation(element));
  }
  return out;
}

/// 从学业情况页或教务菜单跟进一层明确标注的个人培养方案页面。
Iterable<Uri> planDetailLinks(String html, Uri page) sync* {
  final document = html_parser.parse(html);
  final base = _documentBase(document, page);
  final seen = {page.removeFragment()};
  for (final element in document.querySelectorAll('a[href], iframe[src]')) {
    final label = _compact(
      element.text.trim().isEmpty ? _labelOf(element) : element.text,
    );
    if (!RegExp(
      r'^(?:查看|我的|个人|专业|学生|本科|人才)*(?:培养方案|培养计划)(?:查看|查询|详情|预览)?$',
    ).hasMatch(label)) {
      continue;
    }
    final uri = _resolveSameOrigin(_rawLocation(element) ?? '', base, page);
    if (uri == null ||
        !seen.add(uri) ||
        _hasUnsafeNestedLocation(uri, page) ||
        _isPlanDocument(element, uri, label) ||
        _pathHasNonPdfExtension(_safePath(uri))) {
      continue;
    }
    yield uri;
  }
}

// ─────────────────────────────────────────────────────────────
// 地址解析与安全校验
// ─────────────────────────────────────────────────────────────

final RegExp _unsafeRawHrefRe = RegExp(r'[\u0000-\u001F\u007F\\]');
final RegExp _edgeTrimRe = RegExp(
  r'^[-\s_—–·.•、,，:：;；/\\|]+|[-\s_—–·.•、,，:：;；/\\|]+$',
);
final RegExp _spaceRe = RegExp(r'[\s\u00A0\u3000]+');
final RegExp _latinWordRe = RegExp(r'[a-z]+');
final RegExp _chineseRe = RegExp(r'[\u4e00-\u9fff]');

const Set<String> _objectParamNames = {
  'src',
  'data',
  'movie',
  'url',
  'file',
  'href',
};

bool _isHttpUri(Uri uri) {
  final scheme = uri.scheme.toLowerCase();
  return (scheme == 'http' || scheme == 'https') && uri.host.isNotEmpty;
}

bool _sameOrigin(Uri a, Uri b) {
  if (!_isHttpUri(a) || !_isHttpUri(b)) return false;
  if (a.scheme.toLowerCase() != b.scheme.toLowerCase()) return false;
  if (a.host.toLowerCase() != b.host.toLowerCase()) return false;
  if (a.port != b.port) return false;
  return true;
}

Uri _documentBase(dom.Document document, Uri page) {
  final raw = document.querySelector('base[href]')?.attributes['href'];
  if (raw == null) return page;
  final href = raw.trim();
  if (href.isEmpty || _unsafeRawHrefRe.hasMatch(href)) return page;
  try {
    final base = page.resolve(href);
    if (_isHttpUri(base) && base.userInfo.isEmpty) {
      return base.removeFragment();
    }
  } catch (_) {
    // 非法 <base> 忽略，退回页面地址。
  }
  return page;
}

Uri? _resolveSameOrigin(String raw, Uri base, Uri page) {
  final href = raw.trim();
  if (href.isEmpty || href.startsWith('#')) return null;
  if (_unsafeRawHrefRe.hasMatch(href)) return null;

  Uri uri;
  try {
    uri = base.resolve(href);
  } catch (_) {
    return null;
  }
  if (uri.userInfo.isNotEmpty) return null;
  if (!_sameOrigin(page, uri)) return null;
  return uri.removeFragment();
}

String? _rawLocation(dom.Element element) {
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
      if (!_objectParamNames.contains(name)) return null;
      return element.attributes['value'];
    default:
      return null;
  }
}

String _safePath(Uri uri) {
  try {
    return Uri.decodeComponent(uri.path);
  } catch (_) {
    return '';
  }
}

Map<String, List<String>> _queryParams(Uri uri) {
  try {
    return uri.queryParametersAll;
  } catch (_) {
    return const {};
  }
}

List<String> _queryValues(Uri uri) {
  final out = <String>[];
  for (final values in _queryParams(uri).values) {
    for (final value in values) {
      final trimmed = value.trim();
      if (trimmed.isNotEmpty) out.add(trimmed);
    }
  }
  return out;
}

final RegExp _absoluteValueRe = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.\-]*:');

/// 查询参数里如果夹带外部地址或非 http(s) 协议（常见于 PDF 预览器的
/// `?file=https://evil/...`），整条链接视为不安全。
bool _hasUnsafeNestedLocation(Uri uri, Uri page) {
  for (final value in _queryValues(uri)) {
    if (_unsafeRawHrefRe.hasMatch(value)) return true;
    final looksAbsolute =
        value.startsWith('//') || _absoluteValueRe.hasMatch(value);
    if (!looksAbsolute) continue;
    Uri? nested;
    try {
      nested = page.resolve(value);
    } catch (_) {
      return true;
    }
    if (!_isHttpUri(nested) || nested.userInfo.isNotEmpty) return true;
    if (!_sameOrigin(page, nested)) return true;
  }
  return false;
}

// ─────────────────────────────────────────────────────────────
// 文本、信号与负向过滤
// ─────────────────────────────────────────────────────────────

String _foldWidth(String input) {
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

String _compact(String input) =>
    _foldWidth(input).replaceAll(_spaceRe, '').toLowerCase();

String _labelOf(dom.Element element) {
  final parts = <String>[];
  void add(String? value) {
    final trimmed = value?.trim();
    if (trimmed != null && trimmed.isNotEmpty) parts.add(trimmed);
  }

  add(element.text);
  add(element.attributes['title']);
  add(element.attributes['aria-label']);
  add(element.attributes['alt']);
  add(element.attributes['download']);
  for (final child in element.querySelectorAll('img[alt], [title]')) {
    add(child.attributes['alt']);
    add(child.attributes['title']);
  }
  return parts.join(' ');
}

final RegExp _pdfTextRe = RegExp(r'\.pdf(?![a-z0-9])', caseSensitive: false);

bool _looksLikePdfText(String value) => _pdfTextRe.hasMatch(value);

bool _pathLooksLikePdf(String path) {
  final lower = _foldWidth(path).trim().toLowerCase();
  return RegExp(r'\.pdf(?:$|;)').hasMatch(lower);
}

bool _queryValueLooksLikePdf(String value) {
  var folded = _foldWidth(value).trim();
  if (folded.contains('%')) {
    try {
      folded = Uri.decodeFull(folded);
    } catch (_) {
      // 保留原值继续判断。
    }
  }
  return _pdfTextRe.hasMatch(folded);
}

final RegExp _nonPdfExtensionRe = RegExp(
  r'\.(?:docx?|xlsx?|pptx?|wps|et|dps|odt|ods|odp|rtf|txt|csv|zip|rar|7z|'
  r'tar|gz|bz2|png|jpe?g|gif|bmp|webp|svg|mp4|mpe?g|mp3|wav|avi|mov|wmv|flv|'
  r'exe|apk|ipa|msi|dmg|iso|bat|cmd|ps1|sh)(?:$|[?#\s])',
  caseSensitive: false,
);

bool _pathHasNonPdfExtension(String path) {
  final lower = _foldWidth(path).trim().toLowerCase();
  return _nonPdfExtensionRe.hasMatch('$lower#');
}

bool _valueHasNonPdfExtension(String value) {
  final lower = _foldWidth(value).trim().toLowerCase();
  return _nonPdfExtensionRe.hasMatch('$lower#');
}

final RegExp _downloadMarkerRe = RegExp(
  r'download|downfile|filedown|getfile|fileget|attachment|attach|fujian|'
  r'xiaza|下载|附件',
  caseSensitive: false,
);

bool _hasDownloadSemantics(dom.Element element, Uri uri, String label) {
  if (element.attributes.containsKey('download')) return true;
  final buffer = StringBuffer(_safePath(uri))..write(' ');
  for (final entry in _queryParams(uri).entries) {
    buffer
      ..write(entry.key)
      ..write(' ')
      ..write(entry.value.join(' '))
      ..write(' ');
  }
  if (_downloadMarkerRe.hasMatch(_foldWidth(buffer.toString()))) return true;
  if (_downloadMarkerRe.hasMatch(_foldWidth(label))) return true;
  return _looksLikePdfText(label);
}

bool _hasPlanSignal(String compact, String raw) {
  if (compact.contains('培养方案') || compact.contains('培养计划')) {
    return true;
  }
  final lower = _foldWidth(raw).toLowerCase();
  for (final match in _latinWordRe.allMatches(lower)) {
    final word = match.group(0);
    if (word == 'plan' || word == 'plans' || word == 'curriculum') {
      return true;
    }
  }
  return false;
}

final RegExp _negativeZhRe = RegExp(
  r'通知|公告|公示|名单|汇总|统计|一览表|安排表|时间表|成绩|考试|补考|缓考|'
  r'监考|校历|课表|选课|转专业|退学|休学|复学|学籍|处分|奖学金|助学|申请|'
  r'审批|报名|竞赛|实习|论文|答辩|教材|征订|调停课|缴费|注册|报到|迎新|'
  r'关于|做好|办法|规定|细则|指南|说明|解读|问答|模板|样表|承诺书|责任书|'
  r'告知书|回执|登记表|申请表|推荐表',
);

const Set<String> _negativeLatinWords = {
  'notice',
  'announcement',
  'schedule',
  'timetable',
  'exam',
  'exams',
  'grade',
  'grades',
  'transcript',
  'roster',
  'application',
  'template',
  'guide',
  'faq',
};

bool _hasNegativeSignal(String compact) {
  if (_negativeZhRe.hasMatch(compact)) return true;
  for (final match in _latinWordRe.allMatches(compact)) {
    if (_negativeLatinWords.contains(match.group(0))) return true;
  }
  return false;
}

/// 只取文件名本身（最后一段路径 + 文件名类查询参数），避免把路径里的
/// 「通知公告」等栏目名误当成附件标题。
String _fileNameText(Uri uri) {
  final parts = <String>[];
  final path = _safePath(uri);
  final segments = path.split('/').where((s) => s.trim().isNotEmpty).toList();
  if (segments.isNotEmpty) parts.add(segments.last);
  for (final entry in _queryParams(uri).entries) {
    final key = entry.key.toLowerCase();
    final nameLike =
        key.contains('name') ||
        key.contains('file') ||
        key.contains('title') ||
        key.contains('attach') ||
        key.contains('doc') ||
        key.contains('path');
    for (final value in entry.value) {
      if (nameLike || _looksLikePdfText(value)) parts.add(value);
    }
  }
  return parts.join(' ');
}

bool _isPlanDocument(dom.Element element, Uri uri, String label) {
  final type = (element.attributes['type'] ?? '').toLowerCase();
  final declaredPdf = type.contains('pdf');
  final path = _safePath(uri);
  final pathPdf = _pathLooksLikePdf(path);
  final values = _queryValues(uri);
  final queryPdf = values.any(_queryValueLooksLikePdf);
  final labelPdf = _looksLikePdfText(_foldWidth(label));
  final pdfLike = declaredPdf || pathPdf || queryPdf || labelPdf;

  // 明确指向 Word / 压缩包 / 图片等非 PDF 附件时排除，即使标题里写了「下载」。
  if (!declaredPdf && !pathPdf && _pathHasNonPdfExtension(path)) return false;
  if (!declaredPdf &&
      !pathPdf &&
      !queryPdf &&
      values.any(_valueHasNonPdfExtension)) {
    return false;
  }

  final signalParts = <String>[
    label,
    _foldWidth(path),
    for (final entry in _queryParams(uri).entries) ...<String>[
      entry.key,
      ...entry.value,
    ],
  ];
  final rawSignal = signalParts.join(' ');
  if (!_hasPlanSignal(_compact(rawSignal), rawSignal)) return false;

  final negativeText = _compact('$label ${_fileNameText(uri)}');
  if (_hasNegativeSignal(negativeText)) return false;

  if (!pdfLike && !_hasDownloadSemantics(element, uri, label)) return false;
  return true;
}

// ─────────────────────────────────────────────────────────────
// 专业过滤
// ─────────────────────────────────────────────────────────────

String _normMajor(String input) {
  return _foldWidth(input).toLowerCase().replaceAll(
    RegExp(r'[\s\u00A0\u3000·•・\-_/\\()（）\[\]【】]+'),
    '',
  );
}

const Set<String> _genericMajorTokens = {
  '本科',
  '本科生',
  '普通本科',
  '全日制',
  '全日制本科',
  '专科',
  '专升本',
  '各',
  '各专业',
  '全校',
  '学校',
  '我校',
  '本校',
  '年级',
  '年度',
  '届',
  '级',
  '年',
  '版',
  '修订版',
  '试行版',
  '标准版',
  '专业',
  '专业大类',
  '大类',
  '人才',
  '人才培养',
  '培养',
  '方案',
  '计划',
  '培养方案',
  '培养计划',
  '教学计划',
  '教学',
  '教务',
  '教务处',
  '教务系统',
  '管理系统',
  '系统',
  '下载',
  '附件',
  '文件',
  '文档',
  '链接',
  '详情',
  '查看',
  '预览',
  '打开',
  '点击',
  '更多',
  '进入',
  '获取',
  '资料',
  '表格',
  '材料',
  '通知',
  '公告',
  '通知公告',
  '公示',
  '新闻',
  '动态',
  '首页',
  '返回',
  '登录',
  '学生',
  '招生',
  '新生',
  '全体',
  'pdf',
  'word',
  'excel',
};

final RegExp _collegeOnlySuffixRe = RegExp(r'(?:学院|学部|系|部|处|中心|办公室|委员会|学校)$');

/// 清洗候选中提取出的专业名；不像专业名（通用词、学院名、纯英文路径）时
/// 返回 null，避免把「2024级」「信息工程学院」误判成其他专业。
String? _cleanMajorToken(String raw) {
  var text = _foldWidth(raw).trim();
  if (text.isEmpty || text.length > 40) return null;

  var guard = 0;
  while (text.isNotEmpty && guard++ < 24) {
    final before = text;
    final paren = RegExp(
      r'[（(【\[][^（()）【】\[\]]{0,24}[）)】\]]$',
    ).firstMatch(text);
    if (paren != null && paren.start > 0) {
      text = text.substring(0, paren.start);
    }
    final year = RegExp(r'(?:19|20)\d{2}(?:级|年|届|年度|版)?$').firstMatch(text);
    if (year != null && year.start > 0) {
      text = text.substring(0, year.start);
    }
    final suffix = RegExp(
      r'(?:本科人才培养|人才培养|普通本科|全日制本科|本科生|本科|专科|专升本|'
      r'各专业|专业|年级|年度|届|级|年|版本?|修订版?|修订稿?|试行版?|'
      r'标准版?|草案|送审稿|人才|各|下载|查看|预览|打开|点击|文件|文档|'
      r'附件|链接|详情)$',
    ).firstMatch(text);
    if (suffix != null && suffix.start > 0) {
      text = text.substring(0, suffix.start);
    }
    text = text.replaceAll(_edgeTrimRe, '');
    final lead = RegExp(
      r'^(?:附件[一二三四五六七八九十百\d]*|点击查看|点击下载|请查看|请点击|'
      r'请下载|请同学们|同学们|各位同学|同学|查看|点击|下载|预览|打开|获取|'
      r'进入|阅读|了解|详见|参见|关于|有关|印发|发布|公布|最新|新版|全校|'
      r'学校|我校|本校|普通本科|全日制本科|本科生|本科|专科|专升本|年级|'
      r'年度|级|年|届|各专业|各|本|该|每|请)',
    ).firstMatch(text);
    if (lead != null && lead.end < text.length) {
      text = text.substring(lead.end);
    }
    final leadYear = RegExp(r'^(?:19|20)\d{2}(?:级|年|届|年度|版)?').firstMatch(text);
    if (leadYear != null && leadYear.end < text.length) {
      text = text.substring(leadYear.end);
    }
    text = text.replaceAll(_edgeTrimRe, '');
    if (text == before) break;
  }

  if (text.isEmpty) return null;
  if (_collegeOnlySuffixRe.hasMatch(text)) return null;

  // 「计算机学院软件工程」→「软件工程」。
  final college = RegExp(r'^.{1,20}?(?:学院|学部|系)(?=.{2,}$)').firstMatch(text);
  if (college != null) text = text.substring(college.end);
  text = text.replaceAll(_edgeTrimRe, '');

  final chinese = _chineseRe.allMatches(text).length;
  if (chinese < 2) return null;
  if (_genericMajorTokens.contains(text)) return null;
  if (_collegeOnlySuffixRe.hasMatch(text) && chinese <= 14) return null;
  return text;
}

/// 从「……软件工程专业……」这类文本中提取专业名。
bool _claimFromMajorSuffix(String text) {
  for (final match in RegExp(r'([\u4e00-\u9fff]{1,16})专业').allMatches(text)) {
    final token = _cleanMajorToken(match.group(1)!);
    if (token != null) return true;
  }
  return false;
}

/// 从「软件工程2024级培养方案」「2024级软件工程培养方案」中取关键词前的专业名。
bool _claimBeforePlanKeyword(String text) {
  final match = RegExp(r'培养方案|培养计划').firstMatch(text);
  if (match == null) return false;
  final before = text.substring(0, match.start);
  final segments = before.split(RegExp(r'[/\\|:：,，、;；]+'));
  final segment = segments.isEmpty || segments.last.isEmpty
      ? before
      : segments.last;
  return _cleanMajorToken(segment) != null;
}

/// 链接文字或路径片段本身就是专业名（如链接文字只写「软件工程」）。
bool _looksLikeOtherMajorToken(String raw) {
  var text = _foldWidth(raw).trim().replaceAll(_spaceRe, '');
  if (text.isEmpty) return false;

  var guard = 0;
  var changed = true;
  while (changed && text.isNotEmpty && guard++ < 8) {
    changed = false;
    final match = RegExp(
      r'(?:培养方案|培养计划|下载|查看|预览|打开|点击|文件|文档|附件|链接|详情|进入)$',
    ).firstMatch(text);
    if (match != null && match.start > 0) {
      text = text.substring(0, match.start);
      changed = true;
    }
  }
  text = text.replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), '');
  return _cleanMajorToken(text) != null;
}

class _MajorTarget {
  _MajorTarget(this.variants);

  final List<String> variants;

  static _MajorTarget? parse(String? major) {
    if (major == null) return null;
    final folded = _foldWidth(major).trim();
    if (folded.isEmpty) return null;

    final variants = <String>[];
    void add(String value) {
      final normalized = _normMajor(value);
      if (normalized.length >= 2 && !variants.contains(normalized)) {
        variants.add(normalized);
      }
    }

    add(folded);
    add(folded.replaceAll(RegExp(r'[（(【\[].*$'), '').trim());
    for (final value in List<String>.of(variants)) {
      if (value.endsWith('专业') && value.length > 2) {
        add(value.substring(0, value.length - 2));
      }
    }
    if (variants.isEmpty) return null;
    return _MajorTarget(variants);
  }

  /// 返回 true 表示这条链接明确属于其他专业，应排除。
  bool excludes(String label, Uri uri) {
    final path = _safePath(uri);
    final segments = path
        .split('/')
        .where((segment) => segment.trim().isNotEmpty)
        .toList();
    final queryValues = _queryValues(uri);

    final combined = _normMajor(
      <String>[label, path, ...queryValues].join(' '),
    );
    for (final variant in variants) {
      if (combined.contains(variant)) return false;
    }

    final texts = <String>[label, path, ...queryValues];
    for (final raw in texts) {
      final text = _foldWidth(raw).toLowerCase();
      if (_claimFromMajorSuffix(text)) return true;
      if (_claimBeforePlanKeyword(text)) return true;
    }

    if (_looksLikeOtherMajorToken(label)) return true;
    for (var i = 0; i < segments.length - 1; i++) {
      if (_looksLikeOtherMajorToken(segments[i])) return true;
    }
    for (final value in queryValues) {
      if (_looksLikeOtherMajorToken(value)) return true;
    }
    return false;
  }
}
