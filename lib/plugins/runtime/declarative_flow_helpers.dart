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
