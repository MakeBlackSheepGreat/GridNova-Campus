/// 通用学期与校历归一化。
///
/// 只处理学期 id、正方风格学年/学期代码、页面选中项与校历 JSON 的字段候选，
/// 不包含学校域名、接口路径或账号信息。网络请求、权限与响应体由调用方提供。
library;

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

/// 正方课表/校历默认的 `xqm` 代码：秋、春、第三学期。
const List<String> kDefaultTermIndexCodes = ['3', '12', '16'];

/// 默认学期序号名称。
const List<String> kDefaultTermLabels = ['第一', '第二', '第三'];

/// 校历 JSON 默认的列表字段候选。
const List<String> kDefaultCalendarListFields = ['xqlbList', 'items', 'rows'];

/// 校历 JSON 默认的学年字段候选。
const List<String> kDefaultCalendarXnmFields = ['xnm'];

/// 校历 JSON 默认的学期字段候选。
const List<String> kDefaultCalendarXqmFields = ['xqm'];

/// 校历 JSON 默认的开学日字段候选。
const List<String> kDefaultCalendarStartFields = [
  'xqkssj',
  'qsrq',
  'startDate',
];

/// 校历 JSON 默认的结束日字段候选。
const List<String> kDefaultCalendarEndFields = ['xqjssj', 'jsrq', 'endDate'];

/// 默认学期名模板，占位符见 [kTermNameTemplatePlaceholders]。
const String kDefaultTermNameTemplate = '{xnm}-{nextYear}学年{label}学期';

/// 学期名模板允许的占位符。
const Set<String> kTermNameTemplatePlaceholders = {
  'xnm',
  'nextYear',
  'index',
  'label',
  'xqm',
};

String _isoDate(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

/// 解析校历/学期文本中的日期。
///
/// 与 v5.1.1 一致：接受 `2026-09-07`、`2026/9/7`、`2026年9月7日` 等由任意
/// 1–2 个非数字字符分隔的日期；只校验月 1..12、日 1..31，超出当月天数的日期
/// 交给 [DateTime] 归一化。返回本地日期，避免 UTC 转换改变日界。
DateTime? parseAcademicDate(String text) {
  if (text.trim().isEmpty) return null;
  final match = RegExp(
    r'(\d{4})\D{1,2}(\d{1,2})\D{1,2}(\d{1,2})',
  ).firstMatch(text);
  if (match == null) return null;
  final year = int.tryParse(match.group(1)!);
  final month = int.tryParse(match.group(2)!);
  final day = int.tryParse(match.group(3)!);
  if (year == null || month == null || day == null) return null;
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  return DateTime(year, month, day);
}

/// 把 `xqm` 代码映射为学期序号。
///
/// 精确匹配 `indexCodes` 优先；未匹配时沿用 v5.1.1 的数值兜底：
/// 不大于第一学期代码的数值视为第一学期，其余视为第二学期。
int semesterIndexFromCode(
  String code, {
  List<String> indexCodes = kDefaultTermIndexCodes,
}) {
  final exact = indexCodes.indexOf(code);
  if (exact >= 0) return exact + 1;
  final value = int.tryParse(code);
  if (value == null) return 1;
  final first = int.tryParse(indexCodes.first) ?? 3;
  return value <= first ? 1 : 2;
}

/// 把学期序号映射为 `xqm` 代码；越界序号取第三学期或最后一个代码。
String termCodeForIndex(
  int index, {
  List<String> indexCodes = kDefaultTermIndexCodes,
}) {
  if (index >= 1 && index <= indexCodes.length) {
    return indexCodes[index - 1];
  }
  return indexCodes.length >= 3 ? indexCodes[2] : indexCodes.last;
}

/// 用学年与学期代码生成 `yyyy-(yyyy+1)-idx` 形式的学期 id。
String semesterIdFromParts(
  String xnm,
  String xqm, {
  List<String> indexCodes = kDefaultTermIndexCodes,
}) {
  final year = int.tryParse(xnm);
  if (year == null) return '';
  final index = semesterIndexFromCode(xqm, indexCodes: indexCodes);
  return '$xnm-${year + 1}-$index';
}

/// 从课表页读取 `select#xnm/xqm` 的选中项，或 `input#xnm/xqm` 的值。
///
/// 返回 `null` 表示页面没有可用的学年/学期组合。`select` 没有 `selected`
/// 属性时取第一项，与 v5.1.1 一致。
({String xnm, String xqm})? parseAcademicTermPage(String html) {
  final document = html_parser.parse(html);
  final xnm = _selectedOption(document, 'xnm');
  final xqm = _selectedOption(document, 'xqm');
  if (xnm != null && xqm != null) {
    return (xnm: xnm, xqm: xqm);
  }
  final hiddenXnm = document.querySelector('input#xnm')?.attributes['value'];
  final hiddenXqm = document.querySelector('input#xqm')?.attributes['value'];
  if (hiddenXnm != null && hiddenXqm != null && hiddenXnm.isNotEmpty) {
    return (xnm: hiddenXnm, xqm: hiddenXqm);
  }
  return null;
}

String? _selectedOption(dom.Document document, String id) {
  final select =
      document.querySelector('select#$id') ??
      document.querySelector('select[name="$id"]');
  if (select == null) return null;
  final options = select.querySelectorAll('option');
  for (final option in options) {
    if (option.attributes.containsKey('selected')) {
      return option.attributes['value'];
    }
  }
  return options.isEmpty ? null : options.first.attributes['value'];
}

/// 解析当前学期参数。
///
/// 优先级与 v5.1.1 一致：学期 id → 课表页选中项/隐藏域 → 按月份兜底。
/// 8 月及以后取当年秋季，否则取上一年春季。
({String xnm, String xqm, String source}) resolveSemesterTerm({
  String? semesterId,
  String? pageHtml,
  DateTime? now,
  List<String> indexCodes = kDefaultTermIndexCodes,
}) {
  if (semesterId != null) {
    final match = RegExp(r'(\d{4})-(\d{4})-(\d)').firstMatch(semesterId);
    if (match != null) {
      final index = int.parse(match.group(3)!);
      return (
        xnm: match.group(1)!,
        xqm: termCodeForIndex(index, indexCodes: indexCodes),
        source: 'semester',
      );
    }
  }
  if (pageHtml != null) {
    final page = parseAcademicTermPage(pageHtml);
    if (page != null) {
      return (xnm: page.xnm, xqm: page.xqm, source: 'page');
    }
  }
  final local = (now ?? DateTime.now()).toLocal();
  final autumn = local.month >= 8;
  return (
    xnm: '${autumn ? local.year : local.year - 1}',
    xqm: indexCodes[autumn ? 0 : 1],
    source: 'month',
  );
}

/// 枚举需要抓取的学年学期，按学年降序、同一学年秋在前春在后。
///
/// 入学年优先取学号开头的 `studentIdYearDigits` 位数字，且必须落在
/// `minEnrollmentYear..currentYear`；否则回退到 `currentYear-historyYears`。
List<Map<String, Object?>> enumerateSemesterTerms({
  required String xnm,
  required String xqm,
  DateTime? now,
  String? studentId,
  int studentIdYearDigits = 4,
  int minEnrollmentYear = 2015,
  int historyYears = 3,
  List<String> indexCodes = kDefaultTermIndexCodes,
}) {
  final local = (now ?? DateTime.now()).toLocal();
  final currentYear = int.tryParse(xnm) ?? local.year;
  final currentXqm = int.tryParse(xqm) ?? int.parse(indexCodes.first);
  var startYear = currentYear - historyYears;
  if (studentId != null && studentIdYearDigits > 0) {
    final match = RegExp('^(\\d{$studentIdYearDigits})').firstMatch(studentId);
    final year = match == null ? null : int.tryParse(match.group(1)!);
    if (year != null && year >= minEnrollmentYear && year <= currentYear) {
      startYear = year;
    }
  }

  final terms = <Map<String, Object?>>[];
  void add(String year, String code) {
    terms.add({
      'xnm': year,
      'xqm': code,
      'index': semesterIndexFromCode(code, indexCodes: indexCodes),
      'semesterId': semesterIdFromParts(year, code, indexCodes: indexCodes),
    });
  }

  for (var year = currentYear; year >= startYear; year--) {
    final yearText = '$year';
    if (year < currentYear) {
      add(yearText, indexCodes[0]);
      if (indexCodes.length > 1) add(yearText, indexCodes[1]);
    } else {
      if (currentXqm == int.parse(indexCodes[1])) {
        add(yearText, indexCodes[0]);
      }
      add(yearText, '$currentXqm');
    }
  }
  return terms;
}

/// 校历 JSON 的字段候选与周数规则。
class CalendarTermRules {
  const CalendarTermRules({
    this.indexCodes = kDefaultTermIndexCodes,
    this.termLabels = kDefaultTermLabels,
    this.listFields = kDefaultCalendarListFields,
    this.xnmFields = kDefaultCalendarXnmFields,
    this.xqmFields = kDefaultCalendarXqmFields,
    this.startFields = kDefaultCalendarStartFields,
    this.endFields = kDefaultCalendarEndFields,
    this.nameTemplate = kDefaultTermNameTemplate,
    this.minWeeks = 16,
    this.maxWeeks = 26,
    this.defaultWeeks = 20,
  });

  final List<String> indexCodes;
  final List<String> termLabels;
  final List<String> listFields;
  final List<String> xnmFields;
  final List<String> xqmFields;
  final List<String> startFields;
  final List<String> endFields;
  final String nameTemplate;
  final int minWeeks;
  final int maxWeeks;
  final int defaultWeeks;
}

/// 归一化一条校历响应。
///
/// 返回 `null` 表示响应不是对象或没有候选列表字段；列表存在但为空时返回空
/// 数组。`xnm` 非数字会抛 [FormatException]，调用方按候选整体失败处理，与
/// v5.1.1 的外层 `try/catch` 一致。
List<Map<String, Object?>>? parseCalendarTermPayload(
  Object? payload, {
  CalendarTermRules rules = const CalendarTermRules(),
}) {
  if (payload is! Map) return null;
  final listRaw = _firstNonNull(payload, rules.listFields);
  if (listRaw is! List) return null;

  final terms = <Map<String, Object?>>[];
  for (final item in listRaw) {
    if (item is! Map) continue;
    final xnm = (_firstNonNull(item, rules.xnmFields) ?? '').toString();
    final xqm = (_firstNonNull(item, rules.xqmFields) ?? '').toString();
    if (xnm.isEmpty || xqm.isEmpty) continue;

    final startText = (_firstNonNull(item, rules.startFields) ?? '').toString();
    final start = parseAcademicDate(startText);
    if (start == null) continue;
    final endText = (_firstNonNull(item, rules.endFields) ?? '').toString();
    final end = parseAcademicDate(endText);
    final totalWeeks = _totalWeeks(start, end, rules);
    final index = semesterIndexFromCode(xqm, indexCodes: rules.indexCodes);
    final nextYear = int.parse(xnm) + 1;
    final label = _termLabel(index, rules.termLabels);
    final semesterId = '$xnm-$nextYear-$index';
    terms.add({
      'xnm': xnm,
      'xqm': xqm,
      'index': index,
      'semesterId': semesterId,
      'name': _renderTermName(
        rules.nameTemplate,
        xnm: xnm,
        nextYear: '$nextYear',
        index: '$index',
        label: label,
        xqm: xqm,
      ),
      'startDate': _isoDate(start),
      'endDate': end == null ? '' : _isoDate(end),
      'totalWeeks': totalWeeks,
    });
  }
  return terms;
}

int _totalWeeks(DateTime start, DateTime? end, CalendarTermRules rules) {
  if (end == null) return rules.defaultWeeks;
  final weeks = (end.difference(start).inDays / 7).ceil();
  return weeks.clamp(rules.minWeeks, rules.maxWeeks).toInt();
}

String _termLabel(int index, List<String> labels) {
  if (index == 1) return labels[0];
  if (index == 2 && labels.length > 1) return labels[1];
  return labels.length > 2 ? labels[2] : labels.last;
}

String _renderTermName(
  String template, {
  required String xnm,
  required String nextYear,
  required String index,
  required String label,
  required String xqm,
}) {
  return template
      .replaceAll('{xnm}', xnm)
      .replaceAll('{nextYear}', nextYear)
      .replaceAll('{index}', index)
      .replaceAll('{label}', label)
      .replaceAll('{xqm}', xqm);
}

Object? _firstNonNull(Map<Object?, Object?> value, List<String> fields) {
  for (final field in fields) {
    final raw = value[field];
    if (raw != null) return raw;
  }
  return null;
}
