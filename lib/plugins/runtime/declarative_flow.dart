/// P1 外部声明式流程解释器。
///
/// 只实现版本化操作码；插件提供的任意脚本、表达式或函数没有执行入口。
/// 输入变量与原始响应只存在解释器私有状态，不进入公开结果或轨迹。
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:html/parser.dart' as html_parser;

import 'flow_crypto.dart';
import 'host_broker.dart';
import 'plugin_manifest.dart';

const Set<String> kFlowOperationsV1 = {'prompt', 'request', 'parse_table'};
const Set<String> kFlowOperationsV2 = {
  'prompt',
  'request',
  'extract',
  'crypto',
  'assert',
  'emit',
  'captcha',
  'map_records',
  'set',
  'parse_table',
};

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
        if (!const {'json', 'html', 'text', 'base64'}.contains(responseType)) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'request.responseType 仅支持 json/html/text/base64',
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
      case 'map_records':
        _flowKeys(json, const {
          'id',
          'op',
          'input',
          'items',
          'fields',
          'saveAs',
        }, 'map_records');
        final inputName = _variableName(json, 'input', 'map_records');
        final saveName = _variableName(json, 'saveAs', 'map_records');
        final rawItems = json['items'];
        String? itemsPath;
        if (rawItems != null) {
          if (rawItems is! String ||
              rawItems.isEmpty ||
              rawItems.length > 512 ||
              !RegExp(
                r'^[A-Za-z0-9_$-]+(\.[A-Za-z0-9_$-]+)*$',
              ).hasMatch(rawItems)) {
            throw const PluginFailure('FLOW_INVALID', 'map_records.items 路径无效');
          }
          itemsPath = rawItems;
        }
        final rawFields = json['fields'];
        if (rawFields is! Map || rawFields.isEmpty || rawFields.length > 32) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'map_records.fields 须为 1..32 项对象',
          );
        }
        final fields = <String, _MapFieldSpec>{};
        for (final entry in rawFields.entries) {
          final key = entry.key.toString();
          if (!RegExp(r'^[a-zA-Z][a-zA-Z0-9_.-]{0,63}$').hasMatch(key) ||
              entry.value is! Map) {
            throw const PluginFailure(
              'FLOW_INVALID',
              'map_records.fields 字段无效',
            );
          }
          final spec = _requireObject(entry.value, 'map_records.field');
          _flowKeys(spec, const {
            'path',
            'value',
            'type',
            'regex',
            'group',
            'default',
          }, 'map_records.field');
          final rawPath = spec['path'];
          final rawValue = spec['value'];
          if ((rawPath == null) == (rawValue == null)) {
            throw const PluginFailure(
              'FLOW_INVALID',
              'map_records.field 须且只能声明 path 或 value 之一',
            );
          }
          String? path;
          String? valueTemplate;
          if (rawPath != null) {
            if (rawPath is! String ||
                rawPath.isEmpty ||
                rawPath.length > 512 ||
                !RegExp(
                  r'^[A-Za-z0-9_$-]+(\.[A-Za-z0-9_$-]+)*$',
                ).hasMatch(rawPath)) {
              throw const PluginFailure(
                'FLOW_INVALID',
                'map_records.field.path 无效',
              );
            }
            path = rawPath;
          } else {
            if (rawValue is! String || rawValue.length > 512) {
              throw const PluginFailure(
                'FLOW_INVALID',
                'map_records.field.value 无效',
              );
            }
            _validateTemplateString(rawValue, 'map_records.field.value');
            valueTemplate = rawValue;
          }
          final type = spec['type'] ?? 'auto';
          if (type is! String ||
              !const {
                'auto',
                'string',
                'int',
                'double',
                'bool',
                'weeks',
              }.contains(type)) {
            throw const PluginFailure(
              'FLOW_INVALID',
              'map_records.field.type 无效',
            );
          }
          String? regex;
          var group = 0;
          if (spec.containsKey('regex')) {
            regex = _str(spec, 'regex');
            if (regex.length > 256) {
              throw const PluginFailure(
                'FLOW_INVALID',
                'map_records.field.regex 过长',
              );
            }
            try {
              RegExp(regex);
            } on FormatException {
              throw const PluginFailure(
                'FLOW_INVALID',
                'map_records.field.regex 无效',
              );
            }
            final rawGroup = spec['group'];
            if (rawGroup != null) {
              if (rawGroup is! int || rawGroup < 0 || rawGroup > 9) {
                throw const PluginFailure(
                  'FLOW_INVALID',
                  'map_records.field.group 无效',
                );
              }
              group = rawGroup;
            }
          }
          fields[key] = _MapFieldSpec(
            path: path,
            valueTemplate: valueTemplate,
            type: type,
            regex: regex,
            group: group,
            hasDefault: spec.containsKey('default'),
            defaultValue: spec['default'],
          );
        }
        return _MapRecordsStep(
          id,
          inputName,
          saveName,
          itemsPath,
          Map.unmodifiable(fields),
        );
      case 'captcha':
        _flowKeys(json, const {
          'id',
          'op',
          'image',
          'hint',
          'saveAs',
        }, 'captcha');
        final imageVar = _variableName(json, 'image', 'captcha');
        final saveName = _variableName(json, 'saveAs', 'captcha');
        final rawHint = json['hint'] ?? '请输入图中验证码';
        if (rawHint is! String || rawHint.isEmpty || rawHint.length > 64) {
          throw const PluginFailure('FLOW_INVALID', 'captcha.hint 无效');
        }
        return _CaptchaStep(id, imageVar, saveName, rawHint);
      case 'set':
        _flowKeys(json, const {'id', 'op', 'value', 'saveAs'}, 'set');
        final saveName = _variableName(json, 'saveAs', 'set');
        final value = json['value'];
        _validateTemplateValue(value, 'set.value');
        return _SetStep(id, value, saveName);
      case 'emit':
        _flowKeys(json, const {'id', 'op', 'input', 'saveAs'}, 'emit');
        final inputName = _variableName(json, 'input', 'emit');
        final saveName = _variableName(json, 'saveAs', 'emit');
        return _EmitStep(id, inputName, saveName);
      case 'assert':
        _flowKeys(json, const {
          'id',
          'op',
          'input',
          'equals',
          'notEquals',
          'contains',
          'notContains',
          'matches',
        }, 'assert');
        final inputName = _variableName(json, 'input', 'assert');
        if (!json.containsKey('equals') &&
            !json.containsKey('notEquals') &&
            !json.containsKey('contains') &&
            !json.containsKey('notContains') &&
            !json.containsKey('matches')) {
          throw const PluginFailure('FLOW_INVALID', 'assert 须至少声明一种断言');
        }
        String? stringRule(String key) {
          final value = json[key];
          if (value == null) return null;
          if (value is! String || value.length > 1024) {
            throw PluginFailure('FLOW_INVALID', 'assert.$key 无效');
          }
          return value;
        }
        final matches = stringRule('matches');
        if (matches != null) {
          try {
            RegExp(matches);
          } on FormatException {
            throw const PluginFailure('FLOW_INVALID', 'assert.matches 正则无效');
          }
        }
        return _AssertStep(
          id,
          inputName,
          hasEquals: json.containsKey('equals'),
          equals: json['equals'],
          hasNotEquals: json.containsKey('notEquals'),
          notEquals: json['notEquals'],
          contains: stringRule('contains'),
          notContains: stringRule('notContains'),
          matches: matches,
        );
      case 'extract':
        _flowKeys(json, const {
          'id',
          'op',
          'input',
          'format',
          'selector',
          'attribute',
          'path',
          'pattern',
          'group',
          'saveAs',
        }, 'extract');
        final inputName = _variableName(json, 'input', 'extract');
        final saveName = _variableName(json, 'saveAs', 'extract');
        final format = _str(json, 'format');
        if (!const {'html', 'json', 'regex'}.contains(format)) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'extract.format 仅支持 html/json/regex',
          );
        }
        String? selector;
        String? attribute;
        String? path;
        String? pattern;
        var group = 0;
        if (format == 'html') {
          selector = _str(json, 'selector');
          if (selector.length > 256) {
            throw const PluginFailure('FLOW_INVALID', 'extract.selector 过长');
          }
          final rawAttr = json['attribute'];
          if (rawAttr != null) {
            if (rawAttr is! String ||
                !RegExp(
                  r'^[a-zA-Z_:][a-zA-Z0-9_.:-]{0,63}$',
                ).hasMatch(rawAttr)) {
              throw const PluginFailure('FLOW_INVALID', 'extract.attribute 无效');
            }
            attribute = rawAttr;
          }
        } else if (format == 'json') {
          path = _str(json, 'path');
          if (path.length > 512 ||
              !RegExp(
                r'^[A-Za-z0-9_$-]+(\.[A-Za-z0-9_$-]+)*$',
              ).hasMatch(path)) {
            throw const PluginFailure('FLOW_INVALID', 'extract.path 无效');
          }
        } else {
          pattern = _str(json, 'pattern');
          if (pattern.length > 512) {
            throw const PluginFailure('FLOW_INVALID', 'extract.pattern 过长');
          }
          try {
            RegExp(pattern);
          } on FormatException {
            throw const PluginFailure('FLOW_INVALID', 'extract.pattern 正则无效');
          }
          final rawGroup = json['group'];
          if (rawGroup != null) {
            if (rawGroup is! int || rawGroup < 0 || rawGroup > 9) {
              throw const PluginFailure(
                'FLOW_INVALID',
                'extract.group 须为 0..9',
              );
            }
            group = rawGroup;
          }
        }
        return _ExtractStep(
          id,
          inputName,
          format,
          saveAs: saveName,
          selector: selector,
          attribute: attribute,
          path: path,
          pattern: pattern,
          group: group,
        );
      case 'crypto':
        _flowKeys(json, const {
          'id',
          'op',
          'algorithm',
          'input',
          'modulus',
          'exponent',
          'key',
          'iv',
          'encoding',
          'saveAs',
        }, 'crypto');
        final algorithm = _str(json, 'algorithm');
        if (!const {
          'rsa_pkcs1_v1_5',
          'aes_128_cbc_pkcs7',
        }.contains(algorithm)) {
          throw const PluginFailure('FLOW_INVALID', 'crypto.algorithm 不支持');
        }
        final input = _str(json, 'input');
        final encoding = _str(json, 'encoding');
        if (!const {'base64', 'hex'}.contains(encoding)) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'crypto.encoding 仅支持 base64/hex',
          );
        }
        String? field(String name, {required bool required}) {
          final value = json[name];
          if (value == null) {
            if (required) {
              throw PluginFailure('FLOW_INVALID', 'crypto 缺少 $name');
            }
            return null;
          }
          if (value is! String || value.length > 4096) {
            throw PluginFailure('FLOW_INVALID', 'crypto.$name 无效');
          }
          _validateTemplateString(value, 'crypto.$name');
          return value;
        }
        final modulus = field(
          'modulus',
          required: algorithm == 'rsa_pkcs1_v1_5',
        );
        final exponent = field(
          'exponent',
          required: algorithm == 'rsa_pkcs1_v1_5',
        );
        final key = field('key', required: algorithm == 'aes_128_cbc_pkcs7');
        final iv = field('iv', required: algorithm == 'aes_128_cbc_pkcs7');
        _validateTemplateString(input, 'crypto.input');
        return _CryptoStep(
          id,
          algorithm,
          input,
          encoding,
          _variableName(json, 'saveAs', 'crypto'),
          modulus: modulus,
          exponent: exponent,
          key: key,
          iv: iv,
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
    CaptchaHandler? captcha,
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
        } else if (step.responseType == 'base64') {
          final raw = response.bodyBytes ?? utf8.encode(response.body);
          if (raw.length > 1024 * 1024) {
            throw const PluginFailure('FLOW_RESPONSE_TOO_LARGE', '二进制响应超过上限');
          }
          vars[step.saveAs] = base64Encode(raw);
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
      } else if (step is _MapRecordsStep) {
        if (!vars.containsKey(step.input)) {
          throw const PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'map_records 输入变量不存在',
          );
        }
        var itemsSource = vars[step.input];
        if (step.itemsPath != null) {
          itemsSource = _readJsonPath(itemsSource, step.itemsPath!);
        }
        if (itemsSource is! List) {
          throw const PluginFailure('FLOW_MAP_INVALID', 'map_records 目标不是数组');
        }
        if (itemsSource.length > 5000) {
          throw const PluginFailure('FLOW_MAP_INVALID', 'map_records 行数超过上限');
        }
        final rows = <Map<String, Object?>>[];
        for (final item in itemsSource) {
          final row = <String, Object?>{};
          for (final entry in step.fields.entries) {
            Object? raw;
            if (entry.value.valueTemplate != null) {
              raw = _resolveV2(entry.value.valueTemplate, vars);
            } else {
              try {
                raw = _readJsonPath(item, entry.value.path!);
              } on PluginFailure {
                if (!entry.value.hasDefault) rethrow;
                raw = entry.value.defaultValue;
              }
            }
            if (raw == null) {
              if (!entry.value.hasDefault) {
                throw PluginFailure(
                  'FLOW_EXTRACT_NOT_FOUND',
                  '字段 ${entry.key} 为空',
                );
              }
              raw = entry.value.defaultValue;
            }
            if (entry.value.regex != null) {
              final text = _scalarText(raw);
              final match = RegExp(entry.value.regex!).firstMatch(text);
              if (match == null || entry.value.group > match.groupCount) {
                if (!entry.value.hasDefault) {
                  throw PluginFailure(
                    'FLOW_EXTRACT_NOT_FOUND',
                    '字段 ${entry.key} 正则未匹配',
                  );
                }
                raw = entry.value.defaultValue;
              } else {
                raw = match.group(entry.value.group);
              }
            }
            row[entry.key] = _coerceMappedValue(
              raw,
              entry.value.type,
              entry.key,
            );
          }
          rows.add(row);
        }
        vars[step.saveAs] = rows;
        broker.record('map_records', {'step': step.id, 'rows': rows.length});
      } else if (step is _CaptchaStep) {
        final raw = vars[step.image];
        if (raw is! String) {
          throw const PluginFailure('FLOW_VARIABLE_MISSING', '验证码图片变量不存在');
        }
        final Uint8List bytes;
        try {
          bytes = base64Decode(raw);
        } on FormatException {
          throw const PluginFailure('FLOW_CAPTCHA_INVALID', '验证码图片不是有效 base64');
        }
        if (bytes.isEmpty || bytes.length > 1024 * 1024) {
          throw const PluginFailure('FLOW_CAPTCHA_INVALID', '验证码图片大小无效');
        }
        if (captcha == null) {
          throw const PluginFailure(
            'FLOW_CAPTCHA_UNAVAILABLE',
            '该流程需要验证码，但宿主没有提供验证码处理器',
          );
        }
        final answer = (await captcha(
          FlowCaptchaChallenge(imageBytes: bytes, hint: step.hint),
        ))?.trim();
        if (answer == null || answer.isEmpty) {
          throw const PluginFailure('FLOW_CAPTCHA_CANCELLED', '用户取消了验证码输入');
        }
        if (!RegExp(r'^[A-Za-z0-9]{1,16}$').hasMatch(answer)) {
          throw const PluginFailure('FLOW_CAPTCHA_INVALID', '验证码格式无效');
        }
        vars[step.saveAs] = answer;
        broker.record('captcha', {'step': step.id});
      } else if (step is _SetStep) {
        vars[step.saveAs] = _resolveV2(step.value, vars);
        broker.record('set', {'step': step.id, 'name': step.saveAs});
      } else if (step is _EmitStep) {
        if (!vars.containsKey(step.input) || vars[step.input] == null) {
          throw const PluginFailure('FLOW_VARIABLE_MISSING', 'emit 输入变量不存在');
        }
        if (outputs.containsKey(step.saveAs)) {
          throw const PluginFailure('FLOW_INVALID', '输出名称重复');
        }
        outputs[step.saveAs] = vars[step.input]!;
        broker.record('emit', {'step': step.id, 'name': step.saveAs});
      } else if (step is _AssertStep) {
        if (!vars.containsKey(step.input)) {
          throw const PluginFailure('FLOW_VARIABLE_MISSING', 'assert 输入变量不存在');
        }
        final value = vars[step.input];
        var ok = true;
        if (step.hasEquals) ok = ok && value == step.equals;
        if (step.hasNotEquals) ok = ok && value != step.notEquals;
        final text = value is String ? value : null;
        if (step.contains != null) {
          ok = ok && text != null && text.contains(step.contains!);
        }
        if (step.notContains != null) {
          ok = ok && (text == null || !text.contains(step.notContains!));
        }
        if (step.matches != null) {
          ok = ok && text != null && RegExp(step.matches!).hasMatch(text);
        }
        if (!ok) {
          throw PluginFailure('FLOW_ASSERTION_FAILED', '步骤 ${step.id} 断言未通过');
        }
        broker.record('assert', {'step': step.id, 'ok': true});
      } else if (step is _ExtractStep) {
        if (!vars.containsKey(step.input)) {
          throw const PluginFailure('FLOW_VARIABLE_MISSING', 'extract 输入变量不存在');
        }
        final source = vars[step.input];
        Object? extracted;
        if (step.format == 'html') {
          if (source is! String) {
            throw const PluginFailure('FLOW_EXTRACT_TYPE', 'HTML 提取输入须为文本');
          }
          final doc = html_parser.parse(source);
          final node = doc.querySelector(step.selector!);
          if (node == null) {
            throw const PluginFailure(
              'FLOW_EXTRACT_NOT_FOUND',
              '未找到匹配的 HTML 节点',
            );
          }
          if (step.attribute != null) {
            extracted = node.attributes[step.attribute!];
            if (extracted == null) {
              throw const PluginFailure('FLOW_EXTRACT_NOT_FOUND', '目标节点缺少指定属性');
            }
          } else {
            extracted = node.text.trim();
          }
        } else if (step.format == 'json') {
          Object? current = source;
          for (final segment in step.path!.split('.')) {
            if (current is Map) {
              if (!current.containsKey(segment)) {
                throw const PluginFailure(
                  'FLOW_EXTRACT_NOT_FOUND',
                  'JSON 路径不存在',
                );
              }
              current = current[segment];
            } else if (current is List) {
              final index = int.tryParse(segment);
              if (index == null || index < 0 || index >= current.length) {
                throw const PluginFailure(
                  'FLOW_EXTRACT_NOT_FOUND',
                  'JSON 数组索引无效',
                );
              }
              current = current[index];
            } else {
              throw const PluginFailure(
                'FLOW_EXTRACT_NOT_FOUND',
                'JSON 路径中间节点不是容器',
              );
            }
          }
          extracted = current;
        } else {
          if (source is! String) {
            throw const PluginFailure('FLOW_EXTRACT_TYPE', '正则提取输入须为文本');
          }
          final match = RegExp(step.pattern!).firstMatch(source);
          if (match == null || step.group > match.groupCount) {
            throw const PluginFailure('FLOW_EXTRACT_NOT_FOUND', '正则未匹配到内容');
          }
          extracted = match.group(step.group);
        }
        if (extracted == null) {
          throw const PluginFailure('FLOW_EXTRACT_NOT_FOUND', '提取结果为空');
        }
        vars[step.saveAs] = extracted;
        broker.record('extract', {'step': step.id, 'format': step.format});
      } else if (step is _CryptoStep) {
        final plain = _interpolate(step.input, vars);
        final String encrypted;
        if (step.algorithm == 'rsa_pkcs1_v1_5') {
          encrypted = flowRsaEncrypt(
            plain: plain,
            modulus: _interpolate(
              step.modulus!,
              vars,
            ).replaceAll(RegExp(r'\s'), ''),
            exponent: _interpolate(
              step.exponent!,
              vars,
            ).replaceAll(RegExp(r'\s'), ''),
            encoding: step.encoding,
          );
        } else {
          encrypted = await flowAes128CbcEncrypt(
            plain: plain,
            key: _interpolate(step.key!, vars),
            iv: _interpolate(step.iv!, vars),
            encoding: step.encoding,
          );
        }
        vars[step.saveAs] = encrypted;
        broker.record('crypto', {'step': step.id, 'algorithm': step.algorithm});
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

class _SetStep extends _FlowStep {
  const _SetStep(super.id, this.value, this.saveAs);
  final Object? value;
  final String saveAs;
}

class _MapFieldSpec {
  const _MapFieldSpec({
    this.path,
    this.valueTemplate,
    required this.type,
    this.regex,
    this.group = 0,
    this.hasDefault = false,
    this.defaultValue,
  });
  final String? path;
  final String? valueTemplate;
  final String type;
  final String? regex;
  final int group;
  final bool hasDefault;
  final Object? defaultValue;
}

class _MapRecordsStep extends _FlowStep {
  const _MapRecordsStep(
    super.id,
    this.input,
    this.saveAs,
    this.itemsPath,
    this.fields,
  );
  final String input;
  final String saveAs;
  final String? itemsPath;
  final Map<String, _MapFieldSpec> fields;
}

class FlowCaptchaChallenge {
  const FlowCaptchaChallenge({required this.imageBytes, required this.hint});
  final Uint8List imageBytes;
  final String hint;
}

typedef CaptchaHandler =
    Future<String?> Function(FlowCaptchaChallenge challenge);

class _CaptchaStep extends _FlowStep {
  const _CaptchaStep(super.id, this.image, this.saveAs, this.hint);
  final String image;
  final String saveAs;
  final String hint;
}

class _EmitStep extends _FlowStep {
  const _EmitStep(super.id, this.input, this.saveAs);
  final String input;
  final String saveAs;
}

class _AssertStep extends _FlowStep {
  const _AssertStep(
    super.id,
    this.input, {
    required this.hasEquals,
    required this.equals,
    required this.hasNotEquals,
    required this.notEquals,
    required this.contains,
    required this.notContains,
    required this.matches,
  });
  final String input;
  final bool hasEquals;
  final Object? equals;
  final bool hasNotEquals;
  final Object? notEquals;
  final String? contains;
  final String? notContains;
  final String? matches;
}

class _ExtractStep extends _FlowStep {
  const _ExtractStep(
    super.id,
    this.input,
    this.format, {
    required this.saveAs,
    this.selector,
    this.attribute,
    this.path,
    this.pattern,
    this.group = 0,
  });
  final String input;
  final String format;
  final String saveAs;
  final String? selector;
  final String? attribute;
  final String? path;
  final String? pattern;
  final int group;
}

class _CryptoStep extends _FlowStep {
  const _CryptoStep(
    super.id,
    this.algorithm,
    this.input,
    this.encoding,
    this.saveAs, {
    this.modulus,
    this.exponent,
    this.key,
    this.iv,
  });
  final String algorithm;
  final String input;
  final String encoding;
  final String saveAs;
  final String? modulus;
  final String? exponent;
  final String? key;
  final String? iv;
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

Object? _readJsonPath(Object? source, String path) {
  Object? current = source;
  for (final segment in path.split('.')) {
    if (current is Map) {
      if (!current.containsKey(segment)) {
        throw const PluginFailure('FLOW_EXTRACT_NOT_FOUND', 'JSON 路径不存在');
      }
      current = current[segment];
    } else if (current is List) {
      final index = int.tryParse(segment);
      if (index == null || index < 0 || index >= current.length) {
        throw const PluginFailure('FLOW_EXTRACT_NOT_FOUND', 'JSON 数组索引无效');
      }
      current = current[index];
    } else {
      throw const PluginFailure('FLOW_EXTRACT_NOT_FOUND', 'JSON 路径中间节点不是容器');
    }
  }
  return current;
}

Object? _coerceMappedValue(Object? raw, String type, String field) {
  if (type == 'auto' || raw == null) return raw;
  if (type == 'string') return _scalarText(raw).trim();
  if (type == 'int') {
    if (raw is int) return raw;
    if (raw is num && raw == raw.roundToDouble()) return raw.toInt();
    final v = int.tryParse('$raw'.trim());
    if (v == null) throw PluginFailure('FLOW_MAP_INVALID', '字段 $field 无法转为整数');
    return v;
  }
  if (type == 'double') {
    final v = raw is num ? raw.toDouble() : double.tryParse('$raw'.trim());
    if (v == null) throw PluginFailure('FLOW_MAP_INVALID', '字段 $field 无法转为数字');
    return v;
  }
  if (type == 'weeks') {
    if (raw is List) {
      final out = <int>[];
      for (final item in raw) {
        final v = item is int ? item : int.tryParse('$item');
        if (v == null || v < 1 || v > 60) {
          throw PluginFailure('FLOW_MAP_INVALID', '字段 $field 周次无效');
        }
        if (!out.contains(v)) out.add(v);
      }
      return out..sort();
    }
    final text = _scalarText(raw).replaceAll(RegExp(r'\s'), '');
    final out = <int>{};
    for (final part in text.split(RegExp(r'[,，]'))) {
      if (part.isEmpty) continue;
      final m = RegExp(
        r'^(\d{1,2})(?:-(\d{1,2}))?周?(?:\(([单双])\))?$',
      ).firstMatch(part);
      if (m == null) {
        throw PluginFailure('FLOW_MAP_INVALID', '字段 $field 周次格式无效');
      }
      final a = int.parse(m.group(1)!);
      final b = int.parse(m.group(2) ?? m.group(1)!);
      final parity = m.group(3);
      if (a < 1 || b < a || b > 60) {
        throw PluginFailure('FLOW_MAP_INVALID', '字段 $field 周次范围无效');
      }
      for (var w = a; w <= b; w++) {
        if (parity == '单' && w.isEven) continue;
        if (parity == '双' && w.isOdd) continue;
        out.add(w);
      }
    }
    return out.toList()..sort();
  }
  if (type == 'weeks') {
    if (raw is List) {
      final out = <int>[];
      for (final item in raw) {
        final v = item is int ? item : int.tryParse('$item');
        if (v == null || v < 1 || v > 60) {
          throw PluginFailure('FLOW_MAP_INVALID', '字段 $field 周次无效');
        }
        if (!out.contains(v)) out.add(v);
      }
      return out..sort();
    }
    final text = _scalarText(raw).replaceAll(RegExp(r'\s'), '');
    final out = <int>{};
    for (final part in text.split(RegExp(r'[,，]'))) {
      if (part.isEmpty) continue;
      final m = RegExp(
        r'^(\d{1,2})(?:-(\d{1,2}))?周?(?:\(([单双])\))?$',
      ).firstMatch(part);
      if (m == null) {
        throw PluginFailure('FLOW_MAP_INVALID', '字段 $field 周次格式无效');
      }
      final a = int.parse(m.group(1)!);
      final b = int.parse(m.group(2) ?? m.group(1)!);
      final parity = m.group(3);
      if (a < 1 || b < a || b > 60) {
        throw PluginFailure('FLOW_MAP_INVALID', '字段 $field 周次范围无效');
      }
      for (var w = a; w <= b; w++) {
        if (parity == '单' && w.isEven) continue;
        if (parity == '双' && w.isOdd) continue;
        out.add(w);
      }
    }
    return out.toList()..sort();
  }
  if (type == 'bool') {
    if (raw is bool) return raw;
    final s = '$raw'.trim().toLowerCase();
    if (s == 'true' || s == '1') return true;
    if (s == 'false' || s == '0') return false;
    throw PluginFailure('FLOW_MAP_INVALID', '字段 $field 无法转为布尔值');
  }
  return raw;
}

String _variableName(Map<String, Object?> json, String key, String op) {
  final value = json[key];
  if (value is! String || !RegExp(r'^[a-z][a-zA-Z0-9]*$').hasMatch(value)) {
    throw PluginFailure('FLOW_INVALID', '$op.$key 变量名无效');
  }
  return value;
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
