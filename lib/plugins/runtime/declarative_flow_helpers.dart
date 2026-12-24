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
