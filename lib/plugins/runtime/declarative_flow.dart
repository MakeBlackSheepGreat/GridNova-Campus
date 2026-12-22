/// P1 外部声明式流程解释器。
///
/// 只实现版本化操作码；插件提供的任意脚本、表达式或函数没有执行入口。
/// 输入变量与原始响应只存在解释器私有状态，不进入公开结果或轨迹。
library;

import 'dart:convert';

import 'package:html/parser.dart' as html_parser;

import 'host_broker.dart';
import 'plugin_manifest.dart';

const Set<String> kFlowOperationsV1 = {'prompt', 'request', 'parse_table'};
const Set<String> kFlowOperationsV2 = kFlowOperationsV1;

class PromptFieldSpec {
  const PromptFieldSpec({
    required this.name,
    required this.label,
    required this.secret,
    required this.kind,
  });

  final String name;
  final String label;
  final bool secret;
  final String kind;

  Map<String, Object?> toJson() => {'name': name, 'label': label, 'kind': kind};
}

class FlowResult {
  const FlowResult({required this.outputs});
  final Map<String, Object> outputs;
}

class DeclarativeFlow {
  DeclarativeFlow._(this.id, this.version, this._steps);

  final String id;
  final int version;
  final List<_FlowStep> _steps;

  static DeclarativeFlow fromDocument(
    Map<String, Object?> document,
    String flowId,
  ) {
    final rootKeys = document.keys.toSet();
    final version = document['schemaVersion'];
    if (rootKeys.difference(const {'schemaVersion', 'flows'}).isNotEmpty ||
        (version != 1 && version != 2)) {
      throw const PluginFailure(
        'FLOW_INVALID',
        '流程文档须为 schemaVersion 1 或 2 且仅含 flows',
      );
    }
    final schemaVersion = version as int;
    final rawFlows = document['flows'];
    if (rawFlows is! Map || !rawFlows.containsKey(flowId)) {
      throw PluginFailure('FLOW_NOT_FOUND', '未找到流程 $flowId');
    }
    final json = _requireObject(rawFlows[flowId], 'flow');
    _flowKeys(json, const {'id', 'steps'}, 'flow');
    if (json['id'] != flowId) {
      throw const PluginFailure('FLOW_INVALID', '流程 id 与键名不一致');
    }
    final rawSteps = json['steps'];
    if (rawSteps is! List || rawSteps.isEmpty || rawSteps.length > 128) {
      throw const PluginFailure('FLOW_INVALID', 'steps 须为 1..128 项数组');
    }
    final ids = <String>{};
    final steps = <_FlowStep>[];
    for (final raw in rawSteps) {
      final parsed = _parseStep(raw, schemaVersion);
      if (!ids.add(parsed.id)) {
        throw const PluginFailure('FLOW_INVALID', '流程内步骤 id 重复');
      }
      steps.add(parsed);
    }
    return DeclarativeFlow._(flowId, schemaVersion, List.unmodifiable(steps));
  }

  static _FlowStep _parseStep(Object? raw, int version) {
    final json = _requireObject(raw, 'flow.step');
    final id = _str(json, 'id');
    final op = _str(json, 'op');
    if (!RegExp(r'^[a-z][a-zA-Z0-9]*$').hasMatch(id)) {
      throw const PluginFailure('FLOW_INVALID', '步骤 id 无效');
    }
    final supported = version == 2 ? kFlowOperationsV2 : kFlowOperationsV1;
    if (!supported.contains(op)) {
      throw PluginFailure('FLOW_UNKNOWN_OP', '未知操作码：$op');
    }
    switch (op) {
      case 'prompt':
        _flowKeys(json, const {'id', 'op', 'fields'}, 'prompt');
        final rawFields = json['fields'];
        if (rawFields is! List || rawFields.isEmpty || rawFields.length > 8) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'prompt.fields 须为 1..8 项数组',
          );
        }
        final fields = <PromptFieldSpec>[];
        final names = <String>{};
        for (final fieldRaw in rawFields) {
          final f = _requireObject(fieldRaw, 'prompt.field');
          _flowKeys(f, const {
            'name',
            'label',
            'secret',
            'kind',
          }, 'prompt.field');
          final name = _str(f, 'name');
          if (!RegExp(r'^[a-z][a-zA-Z0-9]*$').hasMatch(name) ||
              !names.add(name)) {
            throw const PluginFailure('FLOW_INVALID', 'prompt 字段名无效或重复');
          }
          final kind = f['kind'] ?? 'text';
          if (kind is! String ||
              !const {'text', 'phone', 'otp'}.contains(kind)) {
            throw const PluginFailure('FLOW_INVALID', 'prompt 字段 kind 无效');
          }
          final secret = f['secret'];
          if (secret is! bool) {
            throw const PluginFailure('FLOW_INVALID', 'prompt 字段 secret 须为布尔值');
          }
          final label = _str(f, 'label');
          if (label.length > 32) {
            throw const PluginFailure('FLOW_INVALID', 'prompt 标签过长');
          }
          fields.add(
            PromptFieldSpec(
              name: name,
              label: label,
              secret: secret,
              kind: kind,
            ),
          );
        }
        return _PromptStep(id, fields);
      case 'request':
        if (version == 1) {
          _flowKeys(json, const {
            'id',
            'op',
            'method',
            'url',
            'json',
            'responseType',
            'saveAs',
          }, 'request');
          final method = _str(json, 'method');
          if (!const {'GET', 'POST'}.contains(method)) {
            throw const PluginFailure(
              'FLOW_INVALID',
              'request.method 仅支持 GET/POST',
            );
          }
          final url = Uri.tryParse(_str(json, 'url'));
          if (url == null) {
            throw const PluginFailure('FLOW_INVALID', 'request.url 无效');
          }
          originOf(url);
          final responseType = _str(json, 'responseType');
          if (!const {'json', 'html'}.contains(responseType)) {
            throw const PluginFailure(
              'FLOW_INVALID',
              'request.responseType 仅支持 json/html',
            );
          }
          final saveAs = _str(json, 'saveAs');
          if (!RegExp(r'^[a-z][a-zA-Z0-9]*$').hasMatch(saveAs)) {
            throw const PluginFailure('FLOW_INVALID', 'request.saveAs 无效');
          }
          final rawBody = json['json'];
          if (method == 'GET' && rawBody != null) {
            throw const PluginFailure('FLOW_INVALID', 'GET 请求不接受 json 体');
          }
          if (method == 'POST' && rawBody is! Map) {
            throw const PluginFailure('FLOW_INVALID', 'POST 请求须提供对象体');
          }
          if (responseType == 'html' && rawBody != null) {
            throw const PluginFailure('FLOW_INVALID', '探针只支持无请求体的 HTML 文档 GET');
          }
          final body = rawBody == null
              ? null
              : _requireObject(rawBody, 'request.json');
          _validateBodyTemplate(body, 'request.json');
          return _RequestStep(
            id,
            method,
            _str(json, 'url'),
            body,
            responseType,
            saveAs,
          );
        }
        _flowKeys(json, const {
          'id',
          'op',
          'method',
          'url',
          'headers',
          'json',
          'form',
          'responseType',
          'saveAs',
          'saveStatusAs',
          'saveHeadersAs',
          'saveUrlAs',
        }, 'request');
        final method = _str(json, 'method');
        if (!const {'GET', 'POST'}.contains(method)) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'request.method 仅支持 GET/POST',
          );
        }
        final rawUrl = _str(json, 'url');
        if (rawUrl.length > 2048) {
          throw const PluginFailure('FLOW_INVALID', 'request.url 过长');
        }
        _validateTemplateString(rawUrl, 'request.url');
        final responseType = _str(json, 'responseType');
        if (!const {'json', 'html', 'text'}.contains(responseType)) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'request.responseType 仅支持 json/html/text',
          );
        }
        final saveAs = _str(json, 'saveAs');
        if (!RegExp(r'^[a-z][a-zA-Z0-9]*$').hasMatch(saveAs)) {
          throw const PluginFailure('FLOW_INVALID', 'request.saveAs 无效');
        }
        String? optionalName(String key) {
          final value = json[key];
          if (value == null) return null;
          if (value is! String ||
              !RegExp(r'^[a-z][a-zA-Z0-9]*$').hasMatch(value)) {
            throw PluginFailure('FLOW_INVALID', 'request.$key 无效');
          }
          return value;
        }
        final saveStatusAs = optionalName('saveStatusAs');
        final saveHeadersAs = optionalName('saveHeadersAs');
        final saveUrlAs = optionalName('saveUrlAs');
        final rawJson = json['json'];
        final rawForm = json['form'];
        if (rawJson != null && rawForm != null) {
          throw const PluginFailure('FLOW_INVALID', 'json 与 form 只能选择一个');
        }
        if (method == 'GET' && (rawJson != null || rawForm != null)) {
          throw const PluginFailure('FLOW_INVALID', 'GET 请求不接受请求体');
        }
        if (method == 'POST' && rawJson == null && rawForm == null) {
          throw const PluginFailure('FLOW_INVALID', 'POST 请求须提供 json 或 form');
        }
        final Map<String, Object?>? body = rawJson == null
            ? null
            : _requireObject(rawJson, 'request.json');
        if (body != null) _validateTemplateValue(body, 'request.json');
        final form = <String, String>{};
        if (rawForm != null) {
          if (rawForm is! Map || rawForm.isEmpty || rawForm.length > 64) {
            throw const PluginFailure(
              'FLOW_INVALID',
              'request.form 须为 1..64 项对象',
            );
          }
          for (final entry in rawForm.entries) {
            final key = entry.key.toString();
            if (!RegExp(r'^[A-Za-z0-9_.-]{1,80}$').hasMatch(key) ||
                entry.value is! String) {
              throw const PluginFailure('FLOW_INVALID', 'request.form 字段无效');
            }
            _validateTemplateString(entry.value as String, 'request.form.$key');
            form[key] = entry.value as String;
          }
        }
        final headers = <String, String>{};
        final rawHeaders = json['headers'];
        if (rawHeaders != null) {
          if (rawHeaders is! Map || rawHeaders.length > 32) {
            throw const PluginFailure(
              'FLOW_INVALID',
              'request.headers 须为不超过 32 项对象',
            );
          }
          for (final entry in rawHeaders.entries) {
            final key = entry.key.toString();
            if (!RegExp(
                  r"^[A-Za-z0-9!#$%&'*+.^_\x60|~-]{1,64}$",
                ).hasMatch(key) ||
                entry.value is! String) {
              throw const PluginFailure('FLOW_INVALID', 'request.headers 字段无效');
            }
            _validateTemplateString(
              entry.value as String,
              'request.headers.$key',
            );
            headers[key] = entry.value as String;
          }
        }
        return _RequestStep(
          id,
          method,
          rawUrl,
          body,
          responseType,
          saveAs,
          headers: headers,
          formBody: form.isEmpty ? null : form,
          saveStatusAs: saveStatusAs,
          saveHeadersAs: saveHeadersAs,
          saveUrlAs: saveUrlAs,
        );
      case 'parse_table':
        _flowKeys(json, const {
          'id',
          'op',
          'input',
          'tableSelector',
          'columns',
          'saveAs',
        }, 'parse_table');
        final selector = _str(json, 'tableSelector');
        if (selector.length > 128) {
          throw const PluginFailure('FLOW_INVALID', 'tableSelector 过长');
        }
        final rawColumns = json['columns'];
        if (rawColumns is! Map ||
            rawColumns.isEmpty ||
            rawColumns.length > 16) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'parse_table.columns 须为非空对象',
          );
        }
        final columns = <String, String>{};
        for (final entry in rawColumns.entries) {
          final key = entry.key.toString();
          final header = entry.value;
          if (!RegExp(r'^[a-z][a-zA-Z0-9]*$').hasMatch(key) ||
              header is! String ||
              header.isEmpty ||
              header.length > 64) {
            throw const PluginFailure('FLOW_INVALID', 'parse_table 列映射无效');
          }
          columns[key] = header;
        }
        return _ParseTableStep(
          id,
          _str(json, 'input'),
          selector,
          Map.unmodifiable(columns),
          _str(json, 'saveAs'),
        );
    }
    throw PluginFailure('FLOW_UNKNOWN_OP', '未知操作码：$op');
  }

  Future<FlowResult> run({
    required HostBroker broker,
    required String pluginId,
    required PromptHandler prompts,
    int maxRequests = 16,
  }) async {
    final vars = <String, Object?>{};
    final outputs = <String, Object>{};
    var requests = 0;
    for (final step in _steps) {
      if (step is _PromptStep) {
        final values = await prompts(step.fields);
        for (final field in step.fields) {
          final value = values[field.name]?.trim();
          if (value == null || value.isEmpty || value.length > 256) {
            throw PluginFailure(
              'FLOW_PROMPT_INVALID',
              '输入项 ${field.name} 缺失或过长',
            );
          }
          final valid = switch (field.kind) {
            'phone' => RegExp(r'^\+?[0-9]{6,20}$').hasMatch(value),
            'otp' => RegExp(r'^[0-9]{4,8}$').hasMatch(value),
            _ => value.length <= 128,
          };
          if (!valid) {
            throw PluginFailure(
              'FLOW_PROMPT_INVALID',
              '输入项 ${field.name} 格式不符合字段类型',
            );
          }
          vars[field.name] = value;
        }
        broker.record('prompt', {
          'step': step.id,
          'fields': [
            for (final f in step.fields)
              {'name': f.name, 'kind': f.kind, 'secret': f.secret},
          ],
        });
      } else if (step is _RequestStep) {
        requests++;
        if (requests > maxRequests) {
          throw const PluginFailure('FLOW_BUDGET_EXCEEDED', '请求次数超过本轮上限');
        }
        Uri resolvedUrl;
        Map<String, Object?>? resolvedBody;
        Map<String, String>? resolvedForm;
        Map<String, String> resolvedHeaders = const {};
        if (version == 1) {
          resolvedUrl = Uri.parse(step.url);
          if (step.body != null) {
            final resolved = _resolve(step.body!, vars);
            resolvedBody = Map<String, Object?>.from(resolved as Map);
          }
        } else {
          final rawUrl = _interpolate(step.url, vars, uriEncode: true);
          resolvedUrl =
              Uri.tryParse(rawUrl) ??
              (throw const PluginFailure(
                'FLOW_REQUEST_INVALID',
                '请求 URL 模板解析失败',
              ));
          if (step.body != null) {
            final resolved = _resolveV2(step.body!, vars);
            resolvedBody = Map<String, Object?>.from(resolved as Map);
          }
          if (step.formBody != null) {
            resolvedForm = {
              for (final entry in step.formBody!.entries)
                entry.key: _interpolate(entry.value, vars, rejectCrlf: true),
            };
          }
          if (step.headers.isNotEmpty) {
            final out = <String, String>{};
            for (final entry in step.headers.entries) {
              out[entry.key] = _interpolate(
                entry.value,
                vars,
                rejectCrlf: true,
              );
            }
            resolvedHeaders = out;
          }
        }
        final response = await broker.request(
          pluginId: pluginId,
          capability: PluginCapability.networkRequest,
          method: step.method,
          url: resolvedUrl,
          jsonBody: resolvedBody,
          formBody: resolvedForm,
          headers: resolvedHeaders,
        );
        broker.record('request', {'step': step.id, 'status': response.status});
        if (response.status < 200 || response.status >= 300) {
          throw PluginFailure(
            'FLOW_HTTP_STATUS',
            '步骤 ${step.id} 返回状态 ${response.status}',
          );
        }
        if (step.responseType == 'json') {
          if (version == 1) {
            final decoded = decodeJsonObject(
              response.body,
              'response',
              'FLOW_RESPONSE_INVALID',
            );
            if (decoded['ok'] != true) {
              throw const PluginFailure('FLOW_RESPONSE_INVALID', '服务端未确认请求成功');
            }
            vars[step.saveAs] = decoded;
          } else {
            try {
              vars[step.saveAs] = jsonDecode(response.body);
            } on FormatException {
              throw const PluginFailure('FLOW_RESPONSE_INVALID', '响应不是有效 JSON');
            }
          }
        } else {
          vars[step.saveAs] = response.body;
        }
        if (version == 2) {
          if (step.saveStatusAs != null) {
            vars[step.saveStatusAs!] = response.status;
          }
          if (step.saveHeadersAs != null) {
            vars[step.saveHeadersAs!] = Map<String, String>.unmodifiable(
              response.headers,
            );
          }
          if (step.saveUrlAs != null) {
            vars[step.saveUrlAs!] = (response.finalUri ?? resolvedUrl)
                .toString();
          }
        }
      } else if (step is _ParseTableStep) {
        final source = vars[step.input];
        if (source is! String) {
          throw PluginFailure('FLOW_VARIABLE_MISSING', '解析输入 ${step.input} 缺失');
        }
        if (outputs.containsKey(step.saveAs)) {
          throw const PluginFailure('FLOW_INVALID', '输出名称重复');
        }
        final rows = _parseTable(source, step.tableSelector, step.columns);
        outputs[step.saveAs] = rows;
        broker.record('parse_table', {'step': step.id, 'rows': rows.length});
      }
    }
    return FlowResult(outputs: Map.unmodifiable(outputs));
  }
}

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
  Map<String, String> columns,
) {
  final document = html_parser.parse(html);
  final table = document.querySelector(selector);
  if (table == null) {
    throw const PluginFailure('PARSER_TABLE_NOT_FOUND', '页面中未找到目标表格');
  }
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

sealed class _FlowStep {
  const _FlowStep(this.id);
  final String id;
}

class _PromptStep extends _FlowStep {
  const _PromptStep(super.id, this.fields);
  final List<PromptFieldSpec> fields;
}

class _RequestStep extends _FlowStep {
  const _RequestStep(
    super.id,
    this.method,
    this.url,
    this.body,
    this.responseType,
    this.saveAs, {
    this.headers = const {},
    this.formBody,
    this.saveStatusAs,
    this.saveHeadersAs,
    this.saveUrlAs,
  });
  final String method;
  final String url;
  final Map<String, Object?>? body;
  final String responseType;
  final String saveAs;
  final Map<String, String> headers;
  final Map<String, String>? formBody;
  final String? saveStatusAs;
  final String? saveHeadersAs;
  final String? saveUrlAs;
}

class _ParseTableStep extends _FlowStep {
  const _ParseTableStep(
    super.id,
    this.input,
    this.tableSelector,
    this.columns,
    this.saveAs,
  );
  final String input;
  final String tableSelector;
  final Map<String, String> columns;
  final String saveAs;
}

final RegExp _placeholder = RegExp(r'\{\{([a-z][a-zA-Z0-9]*)\}\}');

void _validateTemplateString(String value, String path) {
  if (value.length > 4096) throw PluginFailure('FLOW_INVALID', '$path 过长');
  final stripped = value.replaceAll(_placeholder, '');
  if (stripped.contains('{{') || stripped.contains('}}')) {
    throw PluginFailure('FLOW_INVALID', '$path 含非法模板占位符');
  }
}

void _validateTemplateValue(Object? value, String path) {
  if (value is String) {
    _validateTemplateString(value, path);
    return;
  }
  if (value is Map) {
    for (final entry in value.entries) {
      if (entry.key is! String) {
        throw PluginFailure('FLOW_INVALID', '$path 的对象键须为文本');
      }
      _validateTemplateValue(entry.value, '$path.${entry.key}');
    }
    return;
  }
  if (value is List) {
    for (var i = 0; i < value.length; i++) {
      _validateTemplateValue(value[i], '$path[$i]');
    }
    return;
  }
  if (value is num || value is bool || value == null) return;
  throw PluginFailure('FLOW_INVALID', '$path 含不支持的值');
}

String _scalarText(Object? value) {
  if (value is String || value is num || value is bool) return '$value';
  throw const PluginFailure('FLOW_TEMPLATE_TYPE', '模板变量须为文本、数字或布尔值');
}

String _interpolate(
  String template,
  Map<String, Object?> vars, {
  bool uriEncode = false,
  bool rejectCrlf = false,
}) {
  return template.replaceAllMapped(_placeholder, (match) {
    final key = match.group(1)!;
    if (!vars.containsKey(key)) {
      throw const PluginFailure('FLOW_VARIABLE_MISSING', '模板引用了不存在的变量');
    }
    final text = _scalarText(vars[key]);
    if (rejectCrlf && (text.contains('\r') || text.contains('\n'))) {
      throw const PluginFailure('FLOW_TEMPLATE_INVALID', '模板变量包含非法换行');
    }
    return uriEncode ? Uri.encodeComponent(text) : text;
  });
}

Object? _resolveV2(Object? template, Map<String, Object?> vars) {
  if (template is String) {
    final exact = _placeholder.firstMatch(template);
    if (exact != null && exact.start == 0 && exact.end == template.length) {
      final key = exact.group(1)!;
      if (!vars.containsKey(key)) {
        throw const PluginFailure('FLOW_VARIABLE_MISSING', '请求模板引用了不存在的变量');
      }
      final value = vars[key];
      if (value is Map || value is List) {
        throw const PluginFailure('FLOW_TEMPLATE_TYPE', '模板变量类型不符合请求结构');
      }
      return value;
    }
    return _interpolate(template, vars);
  }
  if (template is Map) {
    return {
      for (final entry in template.entries)
        entry.key as String: _resolveV2(entry.value, vars),
    };
  }
  if (template is List) {
    return [for (final item in template) _resolveV2(item, vars)];
  }
  return template;
}

Map<String, Object?> _requireObject(Object? value, String path) {
  if (value is Map<String, Object?>) return value;
  if (value is Map) {
    return value.map((key, item) => MapEntry(key.toString(), item));
  }
  throw PluginFailure('FLOW_INVALID', '$path 须为对象');
}

void _flowKeys(Map<String, Object?> value, Set<String> allowed, String path) {
  final unknown = value.keys.where((key) => !allowed.contains(key)).toList();
  if (unknown.isNotEmpty) {
    throw PluginFailure('FLOW_INVALID', '$path 含未知字段：${unknown.join(', ')}');
  }
}

String _str(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is String && value.isNotEmpty) return value;
  throw PluginFailure('FLOW_INVALID', '字段 $key 须为非空文本');
}
