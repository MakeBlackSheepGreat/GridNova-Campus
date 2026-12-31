part of 'declarative_flow.dart';

int _textSectionsThreshold(Object? raw, String key, int fallback, int max) {
  if (raw == null) return fallback;
  if (raw is! int || raw < 1 || raw > max) {
    throw PluginFailure('FLOW_INVALID', 'text_sections.$key 须为 1..$max 整数');
  }
  return raw;
}

_FlowStep _parseFlowStep(Object? raw, int version, {int depth = 0}) {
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

  /// 解析「可预期失败」算子共用的 `onFail` / `saveErrorAs` 组合。
  ///
  /// 语义与 `assert.onFail` 对齐：`fail`（缺省）保持历史行为，出错即中断；
  /// `continue` 时把失败原因写进 [saveErrorAs] 指定的变量，主输出置空，
  /// 插件据此展示 issue 并继续用上一次成功的结果。`saveErrorAs` 单独声明
  /// 没有意义（不会生效），因此要求同时给出 `onFail: continue`。
  ({bool onFailContinue, String? errorVar}) parseOnFail({
    required String saveAs,
  }) {
    final rawOnFail = json['onFail'] ?? 'fail';
    if (rawOnFail != 'fail' && rawOnFail != 'continue') {
      throw PluginFailure('FLOW_INVALID', '$op.onFail 仅支持 fail/continue');
    }
    final onFailContinue = rawOnFail == 'continue';
    final explicit = json['saveErrorAs'] == null
        ? null
        : _variableName(json, 'saveErrorAs', op);
    if (explicit != null && !onFailContinue) {
      throw PluginFailure(
        'FLOW_INVALID',
        '$op.saveErrorAs 须与 onFail: continue 一起声明',
      );
    }
    final errorVar = explicit ?? (onFailContinue ? '${id}Error' : null);
    if (errorVar != null && errorVar == saveAs) {
      throw PluginFailure('FLOW_INVALID', '$op.saveErrorAs 不能与 saveAs 同名');
    }
    return (onFailContinue: onFailContinue, errorVar: errorVar);
  }

  switch (op) {
    case 'repeat':
      _flowKeys(json, const {
        'id',
        'op',
        'over',
        'count',
        'as',
        'indexAs',
        'maxIterations',
        'steps',
      }, 'repeat');
      final rawOver = json['over'];
      final rawCount = json['count'];
      if ((rawOver == null) == (rawCount == null)) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'repeat 须且只能提供 over 或 count 之一',
        );
      }
      final over = rawOver == null
          ? null
          : _variableName(json, 'over', 'repeat');
      int? count;
      if (rawCount != null) {
        if (rawCount is! int ||
            rawCount < 1 ||
            rawCount > kFlowRepeatMaxIterationsLimit) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'repeat.count 须为 1..$kFlowRepeatMaxIterationsLimit 的整数',
          );
        }
        count = rawCount;
      }
      final rawMaxIterations =
          json['maxIterations'] ?? kFlowRepeatDefaultMaxIterations;
      if (rawMaxIterations is! int ||
          rawMaxIterations < 1 ||
          rawMaxIterations > kFlowRepeatMaxIterationsLimit) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'repeat.maxIterations 须为 1..$kFlowRepeatMaxIterationsLimit 的整数',
        );
      }
      if (count != null && count > rawMaxIterations) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'repeat.count 不能超过 maxIterations',
        );
      }
      final itemAs = json['as'] == null
          ? kFlowRepeatDefaultItemVar
          : _variableName(json, 'as', 'repeat');
      final indexAs = json['indexAs'] == null
          ? kFlowRepeatDefaultIndexVar
          : _variableName(json, 'indexAs', 'repeat');
      if (itemAs == indexAs) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'repeat.as 与 repeat.indexAs 不能同名',
        );
      }
      if (depth + 1 > kFlowRepeatMaxDepth) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'repeat 嵌套层数超过上限 $kFlowRepeatMaxDepth',
        );
      }
      final rawBody = json['steps'];
      if (rawBody is! List ||
          rawBody.isEmpty ||
          rawBody.length > kFlowRepeatMaxBodySteps) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'repeat.steps 须为 1..$kFlowRepeatMaxBodySteps 项数组',
        );
      }
      final body = <_FlowStep>[];
      for (final rawStep in rawBody) {
        body.add(_parseFlowStep(rawStep, version, depth: depth + 1));
      }
      return _RepeatStep(
        id,
        over: over,
        count: count,
        itemAs: itemAs,
        indexAs: indexAs,
        maxIterations: rawMaxIterations,
        body: List.unmodifiable(body),
      );
    case 'prompt':
      _flowKeys(json, const {'id', 'op', 'fields'}, 'prompt');
      final rawFields = json['fields'];
      if (rawFields is! List || rawFields.isEmpty || rawFields.length > 8) {
        throw const PluginFailure('FLOW_INVALID', 'prompt.fields 须为 1..8 项数组');
      }
      final fields = <PromptFieldSpec>[];
      final names = <String>{};
      for (final fieldRaw in rawFields) {
        final f = _requireObject(fieldRaw, 'prompt.field');
        _flowKeys(f, const {'name', 'label', 'secret', 'kind'}, 'prompt.field');
        final name = _str(f, 'name');
        if (!RegExp(r'^[a-z][a-zA-Z0-9]*$').hasMatch(name) ||
            !names.add(name)) {
          throw const PluginFailure('FLOW_INVALID', 'prompt 字段名无效或重复');
        }
        final kind = f['kind'] ?? 'text';
        if (kind is! String || !const {'text', 'phone', 'otp'}.contains(kind)) {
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
          PromptFieldSpec(name: name, label: label, secret: secret, kind: kind),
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
        if (!const {'json', 'html', 'base64'}.contains(responseType)) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'request.responseType 仅支持 json/html/base64',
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
        'urlVar',
        'headers',
        'json',
        'form',
        'responseType',
        'saveAs',
        'saveStatusAs',
        'saveHeadersAs',
        'saveUrlAs',
        'redirectMethodPolicy',
        'maxBytes',
        'followRedirects',
        'onHttpError',
        'saveBodyAs',
        'saveIndexAs',
        'candidates',
        'whenVar',
      }, 'request');
      final method = _str(json, 'method');
      if (!const {'GET', 'POST'}.contains(method)) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'request.method 仅支持 GET/POST',
        );
      }
      final hasUrl = json['url'] != null;
      final hasUrlVar = json['urlVar'] != null;
      final rawCandidates = json['candidates'];
      if (rawCandidates != null) {
        // 候选链本身就是尝试顺序：父级再写 url/urlVar 只会制造「它排第几个」的歧义。
        if (hasUrl || hasUrlVar) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'request 使用 candidates 时不能再提供 url 或 urlVar',
          );
        }
      } else if (hasUrl == hasUrlVar) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'request 须且只能提供 url 或 urlVar 之一',
        );
      }
      final rawUrl = hasUrl ? _str(json, 'url') : null;
      if (rawUrl != null) {
        if (rawUrl.length > 2048) {
          throw const PluginFailure('FLOW_INVALID', 'request.url 过长');
        }
        _validateTemplateString(rawUrl, 'request.url');
      }
      final urlVar = hasUrlVar
          ? _variableName(json, 'urlVar', 'request')
          : null;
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
      final rawRedirectPolicy = json['redirectMethodPolicy'] ?? 'browser';
      if (rawRedirectPolicy is! String ||
          !const {'browser', 'strict'}.contains(rawRedirectPolicy)) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'request.redirectMethodPolicy 仅支持 browser/strict',
        );
      }
      final rawMaxBytes = json['maxBytes'];
      int? maxBytes;
      if (rawMaxBytes != null) {
        if (rawMaxBytes is! int ||
            rawMaxBytes <= 0 ||
            rawMaxBytes > kFlowRequestMaxBytesLimit) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'request.maxBytes 须为 1..24 MiB 的整数',
          );
        }
        maxBytes = rawMaxBytes;
      }
      final rawFollowRedirects = json['followRedirects'] ?? true;
      if (rawFollowRedirects is! bool) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'request.followRedirects 须为布尔值',
        );
      }
      final rawJson = json['json'];
      final rawForm = json['form'];
      if (rawJson != null && rawForm != null) {
        throw const PluginFailure('FLOW_INVALID', 'json 与 form 只能选择一个');
      }
      if (method == 'GET' && (rawJson != null || rawForm != null)) {
        throw const PluginFailure('FLOW_INVALID', 'GET 请求不接受请求体');
      }
      // 候选链场景下请求体可以只写在候选里，父级不强制自带 json/form。
      if (rawCandidates == null &&
          method == 'POST' &&
          rawJson == null &&
          rawForm == null) {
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
          if (!RegExp(r"^[A-Za-z0-9!#$%&'*+.^_\x60|~-]{1,64}$").hasMatch(key) ||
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
      final rawOnHttpError = json['onHttpError'] ?? 'fail';
      if (rawOnHttpError is! String ||
          !const {'fail', 'continue'}.contains(rawOnHttpError)) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'request.onHttpError 仅支持 fail/continue',
        );
      }
      final saveBodyAs = optionalName('saveBodyAs');
      final saveIndexAs = optionalName('saveIndexAs');
      final candidates = _parseRequestCandidates(json, method);
      // 条件触发：whenVar 为假时整步跳过（不动网络），用于「仅在出现某状态时才请求」的场景。
      final requestWhenVar = json['whenVar'] == null
          ? null
          : _variableName(json, 'whenVar', 'request');
      if (saveIndexAs != null && candidates.isEmpty) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'request.saveIndexAs 须与 candidates 一起声明',
        );
      }
      return _RequestStep(
        id,
        method,
        rawUrl,
        body,
        responseType,
        saveAs,
        headers: headers,
        redirectMethodPolicy: rawRedirectPolicy,
        maxBytes: maxBytes,
        followRedirects: rawFollowRedirects,
        formBody: form.isEmpty ? null : form,
        saveStatusAs: saveStatusAs,
        saveHeadersAs: saveHeadersAs,
        saveUrlAs: saveUrlAs,
        whenVar: requestWhenVar,
        urlVar: urlVar,
        onHttpError: rawOnHttpError,
        saveBodyAs: saveBodyAs,
        saveIndexAs: saveIndexAs,
        candidates: candidates,
      );
    case 'map_records':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'items',
        'fields',
        'saveAs',
        'itemsMissingAsEmpty',
        'skipNonMapItems',
      }, 'map_records');
      final inputName = _variableName(json, 'input', 'map_records');
      final saveName = _variableName(json, 'saveAs', 'map_records');
      final rawItemsMissingAsEmpty = json['itemsMissingAsEmpty'] ?? false;
      if (rawItemsMissingAsEmpty is! bool) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'map_records.itemsMissingAsEmpty 须为布尔值',
        );
      }
      final rawSkipNonMapItems = json['skipNonMapItems'] ?? false;
      if (rawSkipNonMapItems is! bool) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'map_records.skipNonMapItems 须为布尔值',
        );
      }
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
          throw const PluginFailure('FLOW_INVALID', 'map_records.fields 字段无效');
        }
        final spec = _requireObject(entry.value, 'map_records.field');
        _flowKeys(spec, const {
          'path',
          'value',
          'type',
          'regex',
          'group',
          'default',
          'map',
          'offset',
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
        Map<String, Object?>? lookup;
        if (spec.containsKey('map')) {
          final rawMap = spec['map'];
          if (rawMap is! Map || rawMap.isEmpty || rawMap.length > 256) {
            throw const PluginFailure(
              'FLOW_INVALID',
              'map_records.field.map 须为 1..256 项对象',
            );
          }
          final entries = <String, Object?>{};
          for (final item in rawMap.entries) {
            final key = item.key;
            final value = item.value;
            if (key is! String || key.isEmpty || key.length > 128) {
              throw const PluginFailure(
                'FLOW_INVALID',
                'map_records.field.map 键无效',
              );
            }
            if (value is Map || value is List) {
              throw const PluginFailure(
                'FLOW_INVALID',
                'map_records.field.map 值须为标量',
              );
            }
            entries[key] = value;
          }
          lookup = Map.unmodifiable(entries);
        }
        int? offset;
        if (spec.containsKey('offset')) {
          final rawOffset = spec['offset'];
          if (rawOffset is! int || rawOffset < -10000 || rawOffset > 10000) {
            throw const PluginFailure(
              'FLOW_INVALID',
              'map_records.field.offset 须为整数',
            );
          }
          offset = rawOffset;
        }
        fields[key] = _MapFieldSpec(
          path: path,
          valueTemplate: valueTemplate,
          type: type,
          regex: regex,
          group: group,
          hasDefault: spec.containsKey('default'),
          defaultValue: spec['default'],
          map: lookup,
          offset: offset,
        );
      }
      return _MapRecordsStep(
        id,
        inputName,
        saveName,
        itemsPath,
        Map.unmodifiable(fields),
        rawItemsMissingAsEmpty,
        rawSkipNonMapItems,
      );
    case 'match_records':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'itemPath',
        'pattern',
        'multiLine',
        'caseSensitive',
        'requireItemMatches',
        'where',
        'flags',
        'dedupeBy',
        'max',
        'maxMillis',
        'allowEmpty',
        'saveAs',
      }, 'match_records');
      final inputName = _variableName(json, 'input', 'match_records');
      final saveName = _variableName(json, 'saveAs', 'match_records');
      String? itemPath;
      if (json['itemPath'] != null) {
        final rawItemPath = json['itemPath'];
        if (rawItemPath is! String ||
            rawItemPath.isEmpty ||
            rawItemPath.length > 512 ||
            !RegExp(
              r'^[A-Za-z0-9_$-]+(\.[A-Za-z0-9_$-]+)*$',
            ).hasMatch(rawItemPath)) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'match_records.itemPath 无效',
          );
        }
        itemPath = rawItemPath;
      }
      bool boolOption(String key, bool fallback) {
        final raw = json[key];
        if (raw == null) return fallback;
        if (raw is! bool) {
          throw PluginFailure('FLOW_INVALID', 'match_records.$key 须为布尔值');
        }
        return raw;
      }

      final multiLine = boolOption('multiLine', false);
      final caseSensitive = boolOption('caseSensitive', true);
      final rawPattern = _str(json, 'pattern');
      if (rawPattern.length > 1024) {
        throw const PluginFailure('FLOW_INVALID', 'match_records.pattern 过长');
      }
      _compileFlowRegex(
        rawPattern,
        'match_records.pattern',
        maxLength: 1024,
        multiLine: multiLine,
        caseSensitive: caseSensitive,
      );
      final groupNames = _recordGroupNames(rawPattern);
      if (groupNames.isEmpty) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'match_records.pattern 须含至少一个命名组',
        );
      }
      if (groupNames.length > 16) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'match_records.pattern 命名组超过 16 个',
        );
      }
      String? requireItemMatchesSource;
      if (json['requireItemMatches'] != null) {
        requireItemMatchesSource = _str(json, 'requireItemMatches').trim();
        _compileFlowRegex(
          requireItemMatchesSource,
          'match_records.requireItemMatches',
          maxLength: 256,
          multiLine: multiLine,
          caseSensitive: caseSensitive,
        );
      }
      final rules = <_RecordRule>[];
      final rawWhere = json['where'];
      if (rawWhere != null) {
        if (rawWhere is! List || rawWhere.isEmpty || rawWhere.length > 4) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'match_records.where 须为 1..4 项数组',
          );
        }
        for (final rawRule in rawWhere) {
          const path = 'match_records.where';
          final rule = _requireObject(rawRule, path);
          _flowKeys(rule, const {'groupSum', 'groupNotEmpty'}, path);
          if (rule.length != 1) {
            throw const PluginFailure(
              'FLOW_INVALID',
              'match_records.where 条件须且只能声明一种',
            );
          }
          if (rule.containsKey('groupNotEmpty')) {
            final group = _str(rule, 'groupNotEmpty');
            if (!groupNames.contains(group)) {
              throw PluginFailure(
                'FLOW_INVALID',
                'match_records.where 引用了未知命名组：$group',
              );
            }
            rules.add(_RecordRule.notEmpty(group));
            continue;
          }
          final sum = _requireObject(rule['groupSum'], '$path.groupSum');
          _flowKeys(sum, const {'target', 'parts'}, '$path.groupSum');
          final target = _str(sum, 'target');
          if (!groupNames.contains(target)) {
            throw PluginFailure(
              'FLOW_INVALID',
              'match_records.where 引用了未知命名组：$target',
            );
          }
          final parts = _stringList(
            sum['parts'],
            '$path.groupSum.parts',
            maxItems: 4,
            maxLength: 24,
          );
          for (final part in parts) {
            if (!groupNames.contains(part)) {
              throw PluginFailure(
                'FLOW_INVALID',
                'match_records.where 引用了未知命名组：$part',
              );
            }
          }
          rules.add(_RecordRule.sum(target, parts));
        }
      }
      final flags = <String, _RecordFlag>{};
      final rawFlags = json['flags'];
      if (rawFlags != null) {
        if (rawFlags is! Map || rawFlags.isEmpty || rawFlags.length > 4) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'match_records.flags 须为 1..4 项对象',
          );
        }
        for (final entry in rawFlags.entries) {
          final name = entry.key.toString();
          if (!RegExp(r'^[a-zA-Z][a-zA-Z0-9_]{0,15}$').hasMatch(name) ||
              name.startsWith('_') ||
              groupNames.contains(name)) {
            throw PluginFailure(
              'FLOW_INVALID',
              'match_records.flags 字段名无效：$name',
            );
          }
          final spec = _requireObject(entry.value, 'match_records.flags.$name');
          _flowKeys(spec, const {'all', 'any'}, 'match_records.flags.$name');
          final hasAll = spec.containsKey('all');
          if (hasAll == spec.containsKey('any')) {
            throw PluginFailure(
              'FLOW_INVALID',
              'match_records.flags.$name 须且只能声明 all 或 any',
            );
          }
          final rawConditions = spec[hasAll ? 'all' : 'any'];
          if (rawConditions is! List ||
              rawConditions.isEmpty ||
              rawConditions.length > 3) {
            throw PluginFailure(
              'FLOW_INVALID',
              'match_records.flags.$name 须为 1..3 项条件数组',
            );
          }
          flags[name] = _RecordFlag(
            requireAll: hasAll,
            conditions: List.unmodifiable([
              for (final rawCondition in rawConditions)
                _recordCondition(
                  rawCondition,
                  groups: groupNames,
                  multiLine: multiLine,
                  caseSensitive: caseSensitive,
                ),
            ]),
          );
        }
      }
      final dedupeBy = _stringList(
        json['dedupeBy'],
        'match_records.dedupeBy',
        maxItems: 4,
        maxLength: 24,
      );
      for (final name in dedupeBy) {
        if (!groupNames.contains(name)) {
          throw PluginFailure(
            'FLOW_INVALID',
            'match_records.dedupeBy 引用了未知命名组：$name',
          );
        }
      }
      final max = json['max'] ?? 200;
      if (max is! int || max < 1 || max > 2000) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'match_records.max 须为 1..2000 的整数',
        );
      }
      final maxMillis = json['maxMillis'] ?? 2000;
      if (maxMillis is! int || maxMillis < 50 || maxMillis > 10000) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'match_records.maxMillis 须为 50..10000 的整数',
        );
      }
      return _MatchRecordsStep(
        id,
        input: inputName,
        itemPath: itemPath,
        patternSource: rawPattern,
        groupNames: List.unmodifiable(groupNames),
        requireItemMatchesSource: requireItemMatchesSource,
        rules: List.unmodifiable(rules),
        flags: Map.unmodifiable(flags),
        dedupeBy: dedupeBy,
        max: max,
        maxMillis: maxMillis,
        multiLine: multiLine,
        caseSensitive: caseSensitive,
        allowEmpty: boolOption('allowEmpty', true),
        saveAs: saveName,
      );
    case 'captcha':
      _flowKeys(json, const {
        'id',
        'op',
        'image',
        'hint',
        'saveAs',
        'whenVar',
      }, 'captcha');
      final imageVar = _variableName(json, 'image', 'captcha');
      final saveName = _variableName(json, 'saveAs', 'captcha');
      // 条件触发：只有 whenVar 指向的布尔变量为真时才弹窗。
      final whenVar = json['whenVar'] == null
          ? null
          : _variableName(json, 'whenVar', 'captcha');
      if (whenVar == saveName) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'captcha.whenVar 不能与 saveAs 同名',
        );
      }
      final rawHint = json['hint'] ?? '请输入图中验证码';
      if (rawHint is! String || rawHint.isEmpty || rawHint.length > 64) {
        throw const PluginFailure('FLOW_INVALID', 'captcha.hint 无效');
      }
      return _CaptchaStep(id, imageVar, saveName, rawHint, whenVar: whenVar);
    case 'gpa_projection':
      _flowKeys(json, const {
        'id',
        'op',
        'currentGpa',
        'currentCredits',
        'targetGpa',
        'projectedCredits',
        'projectedScore',
        'saveProjectedAs',
        'saveRequiredAs',
        'saveReachableAs',
      }, 'gpa_projection');
      String varName(String key) => _variableName(json, key, 'gpa_projection');
      return _GpaProjectionStep(
        id,
        varName('currentGpa'),
        varName('currentCredits'),
        varName('targetGpa'),
        varName('projectedCredits'),
        varName('projectedScore'),
        varName('saveProjectedAs'),
        varName('saveRequiredAs'),
        varName('saveReachableAs'),
      );
    case 'grade_stats':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'saveGpaAs',
        'saveGpaTextAs',
        'saveWeightedAverageAs',
        'saveWeightedAverageTextAs',
        'saveRequiredGpaAs',
        'saveRequiredGpaTextAs',
        'saveRequiredCreditAs',
        'saveTotalCreditAs',
        'saveTotalCreditTextAs',
        'saveEarnedCreditAs',
        'saveEarnedCreditTextAs',
        'saveFailedCountAs',
        'saveCourseCountAs',
        'saveSimGpaAs',
        'saveSimCreditsAs',
        'saveSimCreditsTextAs',
      }, 'grade_stats');
      const statsKeys = {
        'gpa': 'saveGpaAs',
        'gpaText': 'saveGpaTextAs',
        'weightedAverage': 'saveWeightedAverageAs',
        'weightedAverageText': 'saveWeightedAverageTextAs',
        'requiredGpa': 'saveRequiredGpaAs',
        'requiredGpaText': 'saveRequiredGpaTextAs',
        'requiredCredit': 'saveRequiredCreditAs',
        'totalCredit': 'saveTotalCreditAs',
        'totalCreditText': 'saveTotalCreditTextAs',
        'earnedCredit': 'saveEarnedCreditAs',
        'earnedCreditText': 'saveEarnedCreditTextAs',
        'failedCount': 'saveFailedCountAs',
        'courseCount': 'saveCourseCountAs',
        'simGpa': 'saveSimGpaAs',
        'simCredits': 'saveSimCreditsAs',
        'simCreditsText': 'saveSimCreditsTextAs',
      };
      final statsSaves = <String, String>{
        for (final entry in statsKeys.entries)
          if (json[entry.value] != null)
            entry.key: _variableName(json, entry.value, 'grade_stats'),
      };
      if (statsSaves.isEmpty) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'grade_stats 须至少提供一个 save*As 输出',
        );
      }
      return _GradeStatsStep(
        id,
        _variableName(json, 'input', 'grade_stats'),
        Map.unmodifiable(statsSaves),
      );
    case 'grade_analysis':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'saveBucket90As',
        'saveBucket80As',
        'saveBucket70As',
        'saveBucket60As',
        'saveBucketFailAs',
        'saveNonNumericAs',
        'saveTrendAs',
        'saveTrendCountAs',
        'saveRecentComparisonAs',
        'saveHasRecentComparisonAs',
        'saveRecentGpaLineAs',
        'saveRecentWeightedLineAs',
        'saveExplanationsAs',
      }, 'grade_analysis');
      const analysisKeys = {
        'bucket90': 'saveBucket90As',
        'bucket80': 'saveBucket80As',
        'bucket70': 'saveBucket70As',
        'bucket60': 'saveBucket60As',
        'bucketFail': 'saveBucketFailAs',
        'nonNumeric': 'saveNonNumericAs',
        'trend': 'saveTrendAs',
        'trendCount': 'saveTrendCountAs',
        'recentComparison': 'saveRecentComparisonAs',
        'hasRecentComparison': 'saveHasRecentComparisonAs',
        'recentGpaLine': 'saveRecentGpaLineAs',
        'recentWeightedLine': 'saveRecentWeightedLineAs',
        'explanations': 'saveExplanationsAs',
      };
      final analysisSaves = <String, String>{
        for (final entry in analysisKeys.entries)
          if (json[entry.value] != null)
            entry.key: _variableName(json, entry.value, 'grade_analysis'),
      };
      if (analysisSaves.isEmpty) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'grade_analysis 须至少提供一个 save*As 输出',
        );
      }
      return _GradeAnalysisStep(
        id,
        _variableName(json, 'input', 'grade_analysis'),
        Map.unmodifiable(analysisSaves),
      );
    case 'credit_summary':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'saveEarnedAs',
        'saveEarnedTextAs',
        'saveOngoingAs',
        'saveOngoingTextAs',
        'savePendingAs',
        'savePendingTextAs',
        'saveRequiredTotalAs',
        'saveRequiredTotalTextAs',
        'saveMandatoryTotalAs',
        'saveMandatoryTotalTextAs',
        'saveRequiredEarnedAs',
        'saveRequiredEarnedTextAs',
        'saveRequiredPendingAs',
        'saveRequiredPendingTextAs',
        'saveElectiveEarnedAs',
        'saveElectiveEarnedTextAs',
        'saveElectivePendingAs',
        'saveElectivePendingTextAs',
        'saveElectiveTotalAs',
        'saveElectiveTotalTextAs',
        'saveSegReqEarnedAs',
        'saveSegReqPendingAs',
        'saveSegEleEarnedAs',
        'saveSegElePendingAs',
        'savePlanEarnedAs',
        'savePlanEarnedTextAs',
        'saveRemainingAs',
        'saveRemainingTextAs',
        'saveRatioAs',
        'saveRatioTextAs',
        'saveCourseCountAs',
      }, 'credit_summary');
      const creditKeys = {
        'earned': 'saveEarnedAs',
        'earnedText': 'saveEarnedTextAs',
        'ongoing': 'saveOngoingAs',
        'ongoingText': 'saveOngoingTextAs',
        'pending': 'savePendingAs',
        'pendingText': 'savePendingTextAs',
        'requiredTotal': 'saveRequiredTotalAs',
        'requiredTotalText': 'saveRequiredTotalTextAs',
        'mandatoryTotal': 'saveMandatoryTotalAs',
        'mandatoryTotalText': 'saveMandatoryTotalTextAs',
        'requiredEarned': 'saveRequiredEarnedAs',
        'requiredEarnedText': 'saveRequiredEarnedTextAs',
        'requiredPending': 'saveRequiredPendingAs',
        'requiredPendingText': 'saveRequiredPendingTextAs',
        'electiveEarned': 'saveElectiveEarnedAs',
        'electiveEarnedText': 'saveElectiveEarnedTextAs',
        'electivePending': 'saveElectivePendingAs',
        'electivePendingText': 'saveElectivePendingTextAs',
        'electiveTotal': 'saveElectiveTotalAs',
        'electiveTotalText': 'saveElectiveTotalTextAs',
        'segReqEarned': 'saveSegReqEarnedAs',
        'segReqPending': 'saveSegReqPendingAs',
        'segEleEarned': 'saveSegEleEarnedAs',
        'segElePending': 'saveSegElePendingAs',
        'planEarned': 'savePlanEarnedAs',
        'planEarnedText': 'savePlanEarnedTextAs',
        'remaining': 'saveRemainingAs',
        'remainingText': 'saveRemainingTextAs',
        'ratio': 'saveRatioAs',
        'ratioText': 'saveRatioTextAs',
        'courseCount': 'saveCourseCountAs',
      };
      final creditSaves = <String, String>{
        for (final entry in creditKeys.entries)
          if (json[entry.value] != null)
            entry.key: _variableName(json, entry.value, 'credit_summary'),
      };
      if (creditSaves.isEmpty) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'credit_summary 须至少提供一个 save*As 输出',
        );
      }
      return _CreditSummaryStep(
        id,
        _variableName(json, 'input', 'credit_summary'),
        Map.unmodifiable(creditSaves),
      );
    case 'exam_overview':
      _flowKeys(json, const {
        'id',
        'op',
        'exams',
        'semesters',
        'now',
        'scope',
        'saveSemesterOptionsAs',
        'saveSemesterScopeAs',
        'saveHasAnyExamAs',
        'saveAllAs',
        'saveNextAs',
        'saveHasNextAs',
        'saveOngoingAs',
        'saveUpcomingAs',
        'savePendingAs',
        'saveFinishedAs',
        'saveOngoingCountAs',
        'saveUpcomingCountAs',
        'savePendingCountAs',
        'saveFinishedCountAs',
        'saveNextIdAs',
        'saveNextCourseNameAs',
        'saveNextCountdownAs',
        'saveNextDetailAs',
        'saveNextStartsAtAs',
        'saveNextDateAs',
        'saveNextSemesterLineAs',
        'saveNextWeekTextAs',
      }, 'exam_overview');
      const examKeys = {
        'hasAnyExam': 'saveHasAnyExamAs',
        'all': 'saveAllAs',
        'next': 'saveNextAs',
        'hasNext': 'saveHasNextAs',
        'ongoing': 'saveOngoingAs',
        'upcoming': 'saveUpcomingAs',
        'pending': 'savePendingAs',
        'finished': 'saveFinishedAs',
        'ongoingCount': 'saveOngoingCountAs',
        'upcomingCount': 'saveUpcomingCountAs',
        'pendingCount': 'savePendingCountAs',
        'finishedCount': 'saveFinishedCountAs',
        'nextId': 'saveNextIdAs',
        'nextCourseName': 'saveNextCourseNameAs',
        'nextCountdown': 'saveNextCountdownAs',
        'nextDetail': 'saveNextDetailAs',
        'nextStartsAt': 'saveNextStartsAtAs',
        'nextDate': 'saveNextDateAs',
        'nextSemesterLine': 'saveNextSemesterLineAs',
        'nextWeekText': 'saveNextWeekTextAs',
      };
      final examSaves = <String, String>{
        for (final entry in examKeys.entries)
          if (json[entry.value] != null)
            entry.key: _variableName(json, entry.value, 'exam_overview'),
      };
      if (examSaves.isEmpty) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'exam_overview 须至少提供一个 save*As 输出',
        );
      }
      String? optionalVar(String key) =>
          json[key] == null ? null : _variableName(json, key, 'exam_overview');
      return _ExamOverviewStep(
        id,
        _variableName(json, 'exams', 'exam_overview'),
        optionalVar('semesters'),
        optionalVar('now'),
        optionalVar('scope'),
        optionalVar('saveSemesterOptionsAs'),
        optionalVar('saveSemesterScopeAs'),
        Map.unmodifiable(examSaves),
      );
    case 'filter_list':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'field',
        'fields',
        'equals',
        'equalsVar',
        'contains',
        'containsVar',
        'notEquals',
        'notEqualsVar',
        'notEmpty',
        'matches',
        'inVar',
        'inFieldVar',
        'inField',
        'afterVar',
        'beforeVar',
        'inclusive',
        'optionalVars',
        'trimVar',
        'saveAs',
      }, 'filter_list');
      final rawField = json['field'];
      final rawFields = json['fields'];
      final fieldPattern = RegExp(r'^[a-zA-Z][a-zA-Z0-9_]{0,31}$');
      if (rawFields != null) {
        if (rawField != null) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'filter_list.field 与 fields 只能声明一个',
          );
        }
        if (rawFields is! List ||
            rawFields.isEmpty ||
            rawFields.length > 8 ||
            rawFields.any(
              (item) => item is! String || !fieldPattern.hasMatch(item),
            )) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'filter_list.fields 须为 1..8 个字段名',
          );
        }
      } else if (rawField is! String || !fieldPattern.hasMatch(rawField)) {
        throw const PluginFailure('FLOW_INVALID', 'filter_list.field 无效');
      }
      final fields = rawFields == null
          ? <String>[rawField as String]
          : (rawFields as List).cast<String>();
      final optionalVars = json['optionalVars'];
      if (optionalVars != null && optionalVars is! bool) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'filter_list.optionalVars 须为布尔值',
        );
      }
      final trimVar = json['trimVar'];
      if (trimVar != null && trimVar is! bool) {
        throw const PluginFailure('FLOW_INVALID', 'filter_list.trimVar 须为布尔值');
      }
      final equals = json['equals'];
      final equalsVar = json['equalsVar'] == null
          ? null
          : _variableName(json, 'equalsVar', 'filter_list');
      final contains = json['contains'];
      final containsVar = json['containsVar'] == null
          ? null
          : _variableName(json, 'containsVar', 'filter_list');
      if (trimVar == true && containsVar == null) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'filter_list.trimVar 须与 containsVar 一起声明',
        );
      }
      final notEquals = json['notEquals'];
      final notEqualsVar = json['notEqualsVar'] == null
          ? null
          : _variableName(json, 'notEqualsVar', 'filter_list');
      final notEmpty = json['notEmpty'];
      final rawMatches = json['matches'];
      String? inVar;
      String? inFieldVar;
      String? inField;
      String? afterVar;
      String? beforeVar;
      if (json['inVar'] != null) {
        inVar = _variableName(json, 'inVar', 'filter_list');
      }
      if (json['inFieldVar'] != null) {
        inFieldVar = _variableName(json, 'inFieldVar', 'filter_list');
        inField = _str(json, 'inField');
        if (!RegExp(r'^[a-zA-Z][a-zA-Z0-9_]{0,31}$').hasMatch(inField)) {
          throw const PluginFailure('FLOW_INVALID', 'filter_list.inField 无效');
        }
      } else if (json['inField'] != null) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'filter_list.inField 须与 inFieldVar 一起声明',
        );
      }
      if (inVar != null && inFieldVar != null) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'filter_list.inVar 与 inFieldVar 只能声明一个',
        );
      }
      if (json['afterVar'] != null) {
        afterVar = _variableName(json, 'afterVar', 'filter_list');
      }
      if (json['beforeVar'] != null) {
        beforeVar = _variableName(json, 'beforeVar', 'filter_list');
      }
      var inclusive = true;
      if (json['inclusive'] != null) {
        final rawInclusive = json['inclusive'];
        if (rawInclusive is! bool) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'filter_list.inclusive 须为布尔值',
          );
        }
        inclusive = rawInclusive;
      }
      if ((afterVar != null || beforeVar != null) &&
          (inVar != null || inFieldVar != null)) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'filter_list 的日期窗口与成员过滤不能同时声明',
        );
      }
      if ((afterVar != null || beforeVar != null) && fields.length > 1) {
        throw const PluginFailure('FLOW_INVALID', 'filter_list 的日期窗口只支持单字段');
      }
      if (equals == null &&
          equalsVar == null &&
          contains == null &&
          containsVar == null &&
          notEquals == null &&
          notEqualsVar == null &&
          notEmpty == null &&
          rawMatches == null &&
          inVar == null &&
          inFieldVar == null &&
          afterVar == null &&
          beforeVar == null) {
        throw const PluginFailure('FLOW_INVALID', 'filter_list 须至少提供一种过滤条件');
      }
      if (equals != null &&
          equals is! String &&
          equals is! num &&
          equals is! bool) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'filter_list.equals 须为文本、数字或布尔值',
        );
      }
      if (contains != null && contains is! String) {
        throw const PluginFailure('FLOW_INVALID', 'filter_list.contains 须为文本');
      }
      if (notEquals != null &&
          notEquals is! String &&
          notEquals is! num &&
          notEquals is! bool) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'filter_list.notEquals 须为文本、数字或布尔值',
        );
      }
      if (notEquals != null && notEqualsVar != null) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'filter_list.notEquals 与 notEqualsVar 只能选择一个',
        );
      }
      if (notEmpty != null && notEmpty is! bool) {
        throw const PluginFailure('FLOW_INVALID', 'filter_list.notEmpty 须为布尔值');
      }
      String? matches;
      if (rawMatches != null) {
        if (rawMatches is! String ||
            rawMatches.isEmpty ||
            rawMatches.length > 256) {
          throw const PluginFailure('FLOW_INVALID', 'filter_list.matches 无效');
        }
        try {
          RegExp(rawMatches);
        } on FormatException {
          throw const PluginFailure('FLOW_INVALID', 'filter_list.matches 正则无效');
        }
        matches = rawMatches;
      }
      return _FilterListStep(
        id,
        _variableName(json, 'input', 'filter_list'),
        fields.first,
        equals,
        equalsVar,
        contains as String?,
        containsVar,
        notEquals,
        notEqualsVar,
        notEmpty as bool?,
        matches,
        _variableName(json, 'saveAs', 'filter_list'),
        inVar: inVar,
        inFieldVar: inFieldVar,
        inField: inField,
        afterVar: afterVar,
        beforeVar: beforeVar,
        inclusive: inclusive,
        fields: fields.length > 1 ? List.unmodifiable(fields) : null,
        optionalVars: optionalVars == true,
        trimVar: trimVar == true,
      );
    case 'count_list':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'saveAs',
        'saveNonEmptyAs',
      }, 'count_list');
      final saveAs = json['saveAs'] == null
          ? null
          : _variableName(json, 'saveAs', 'count_list');
      final saveNonEmptyAs = json['saveNonEmptyAs'] == null
          ? null
          : _variableName(json, 'saveNonEmptyAs', 'count_list');
      if (saveAs == null && saveNonEmptyAs == null) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'count_list 须至少提供 saveAs 或 saveNonEmptyAs',
        );
      }
      return _CountListStep(
        id,
        _variableName(json, 'input', 'count_list'),
        saveAs: saveAs,
        saveNonEmptyAs: saveNonEmptyAs,
      );
    case 'plan_lookup':
      _flowKeys(json, const {
        'id',
        'op',
        'major',
        'plans',
        'majorField',
        'coursesField',
        'savePlanAs',
        'savePlanIndexAs',
        'savePlanMajorAs',
        'saveHasPlanAs',
        'saveCoursesAs',
      }, 'plan_lookup');
      final planSaves = <String, String>{
        for (final entry in const {
          'savePlanAs': 'plan',
          'savePlanIndexAs': 'planIndex',
          'savePlanMajorAs': 'planMajor',
          'saveHasPlanAs': 'hasPlan',
          'saveCoursesAs': 'courses',
        }.entries)
          if (json[entry.key] != null)
            entry.value: _variableName(json, entry.key, 'plan_lookup'),
      };
      if (planSaves.isEmpty) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'plan_lookup 须至少提供一个 save*As 输出',
        );
      }
      return _PlanLookupStep(
        id,
        _variableName(json, 'major', 'plan_lookup'),
        _variableName(json, 'plans', 'plan_lookup'),
        majorField: _fieldName(json, 'majorField', 'plan_lookup', 'major'),
        coursesField: _fieldName(
          json,
          'coursesField',
          'plan_lookup',
          'degreeCourses',
        ),
        savePlanAs: planSaves['plan'],
        savePlanIndexAs: planSaves['planIndex'],
        savePlanMajorAs: planSaves['planMajor'],
        saveHasPlanAs: planSaves['hasPlan'],
        saveCoursesAs: planSaves['courses'],
      );
    case 'degree_match':
      _flowKeys(json, const {
        'id',
        'op',
        'courses',
        'degreeCourses',
        'nameField',
        'codeField',
        'saveRowsAs',
        'saveDegreeCountAs',
      }, 'degree_match');
      final degreeSaves = <String, String>{
        for (final entry in const {
          'saveRowsAs': 'rows',
          'saveDegreeCountAs': 'degreeCount',
        }.entries)
          if (json[entry.key] != null)
            entry.value: _variableName(json, entry.key, 'degree_match'),
      };
      if (degreeSaves.isEmpty) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'degree_match 须至少提供一个 save*As 输出',
        );
      }
      return _DegreeMatchStep(
        id,
        _variableName(json, 'courses', 'degree_match'),
        _variableName(json, 'degreeCourses', 'degree_match'),
        nameField: _fieldName(json, 'nameField', 'degree_match', 'courseName'),
        codeField: _fieldName(json, 'codeField', 'degree_match', 'courseCode'),
        saveRowsAs: degreeSaves['rows'],
        saveDegreeCountAs: degreeSaves['degreeCount'],
      );
    case 'degree_progress':
      _flowKeys(json, const {
        'id',
        'op',
        'planCourses',
        'grades',
        'totalCredits',
        'nameField',
        'codeField',
        'saveCompletedAs',
        'saveCompletedCountAs',
        'saveRemainingAs',
        'saveRemainingCountAs',
        'saveUnknownAs',
        'saveUnknownCountAs',
        'saveEarnedCreditsAs',
        'saveEarnedCreditsTextAs',
        'saveRequiredCreditsAs',
        'saveRequiredCreditsTextAs',
        'saveRatioAs',
        'saveRatioTextAs',
        'saveMissingCreditsAs',
        'saveMissingCreditsTextAs',
        'saveHasPlanAs',
        'savePlanCountAs',
      }, 'degree_progress');
      final progressSaves = <String, String>{
        for (final entry in const {
          'completed': 'saveCompletedAs',
          'completedCount': 'saveCompletedCountAs',
          'remaining': 'saveRemainingAs',
          'remainingCount': 'saveRemainingCountAs',
          'unknown': 'saveUnknownAs',
          'unknownCount': 'saveUnknownCountAs',
          'earnedCredits': 'saveEarnedCreditsAs',
          'earnedCreditsText': 'saveEarnedCreditsTextAs',
          'requiredCredits': 'saveRequiredCreditsAs',
          'requiredCreditsText': 'saveRequiredCreditsTextAs',
          'ratio': 'saveRatioAs',
          'ratioText': 'saveRatioTextAs',
          'missingCredits': 'saveMissingCreditsAs',
          'missingCreditsText': 'saveMissingCreditsTextAs',
          'hasPlan': 'saveHasPlanAs',
          'planCount': 'savePlanCountAs',
        }.entries)
          if (json[entry.value] != null)
            entry.key: _variableName(json, entry.value, 'degree_progress'),
      };
      if (progressSaves.isEmpty) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'degree_progress 须至少提供一个 save*As 输出',
        );
      }
      return _DegreeProgressStep(
        id,
        _variableName(json, 'planCourses', 'degree_progress'),
        _variableName(json, 'grades', 'degree_progress'),
        totalCreditsInput: json['totalCredits'] == null
            ? null
            : _variableName(json, 'totalCredits', 'degree_progress'),
        nameField: _fieldName(
          json,
          'nameField',
          'degree_progress',
          'courseName',
        ),
        codeField: _fieldName(
          json,
          'codeField',
          'degree_progress',
          'courseCode',
        ),
        saves: Map.unmodifiable(progressSaves),
      );
    case 'limit_list':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'max',
        'saveAs',
      }, 'limit_list');
      final max = json['max'];
      if (max is! int || max < 1 || max > 500) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'limit_list.max 须为 1..500 的整数',
        );
      }
      return _LimitListStep(
        id,
        _variableName(json, 'input', 'limit_list'),
        max,
        _variableName(json, 'saveAs', 'limit_list'),
      );
    case 'group_rows':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'keyFields',
        'nameField',
        'ignoreWhitespace',
        'unifyHyphens',
        'countAs',
        'sumFields',
        'firstRowAs',
        'detailField',
        'detailAs',
        'detailSeparator',
        'skipEmpty',
        'saveAs',
      }, 'group_rows');
      final rawKeyFields = json['keyFields'];
      if (rawKeyFields is! List ||
          rawKeyFields.isEmpty ||
          rawKeyFields.length > 3) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'group_rows.keyFields 须为 1..3 项数组',
        );
      }
      final keyFields = <String>[];
      for (final item in rawKeyFields) {
        if (item is! String ||
            !RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,63}$').hasMatch(item)) {
          throw const PluginFailure('FLOW_INVALID', 'group_rows.keyFields 项无效');
        }
        if (keyFields.contains(item)) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'group_rows.keyFields 不能重复',
          );
        }
        keyFields.add(item);
      }
      final ignoreWhitespace = json['ignoreWhitespace'] ?? false;
      if (ignoreWhitespace is! bool) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'group_rows.ignoreWhitespace 须为布尔',
        );
      }
      final unifyHyphens = json['unifyHyphens'] ?? false;
      if (unifyHyphens is! bool) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'group_rows.unifyHyphens 须为布尔',
        );
      }
      final countAs = _fieldName(json, 'countAs', 'group_rows', 'count');
      final firstRowAs = _fieldName(json, 'firstRowAs', 'group_rows', 'row');
      if (countAs == firstRowAs) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'group_rows.countAs 与 firstRowAs 不能同名',
        );
      }
      final rawSumFields = json['sumFields'];
      final sumFields = <String, String>{};
      if (rawSumFields != null) {
        if (rawSumFields is! Map ||
            rawSumFields.isEmpty ||
            rawSumFields.length > 12) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'group_rows.sumFields 须为 1..12 项对象',
          );
        }
        for (final entry in rawSumFields.entries) {
          final source = entry.key;
          final target = entry.value;
          if (source is! String ||
              !RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,63}$').hasMatch(source) ||
              target is! String ||
              !RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,63}$').hasMatch(target) ||
              target == countAs ||
              target == firstRowAs ||
              sumFields.containsValue(target)) {
            throw const PluginFailure(
              'FLOW_INVALID',
              'group_rows.sumFields 输出名无效或重复',
            );
          }
          sumFields[source] = target;
        }
      }
      String? nameField;
      if (json['nameField'] != null) {
        nameField = _fieldName(json, 'nameField', 'group_rows', '');
        if (nameField.isEmpty) {
          throw const PluginFailure('FLOW_INVALID', 'group_rows.nameField 无效');
        }
      }
      final detailField = _fieldName(json, 'detailField', 'group_rows', '');
      final detailAs = _fieldName(json, 'detailAs', 'group_rows', '');
      if (detailField.isEmpty != detailAs.isEmpty) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'group_rows.detailField 与 detailAs 必须同时声明',
        );
      }
      if (detailField.isEmpty &&
          (json['detailSeparator'] != null || json['skipEmpty'] != null)) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'group_rows.detailSeparator 与 skipEmpty 须配合 detailField 使用',
        );
      }
      if (detailAs.isNotEmpty) {
        final taken = {countAs, firstRowAs, ...keyFields, ...sumFields.values};
        if (taken.contains(detailAs)) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'group_rows.detailAs 与既有输出名重复',
          );
        }
      }
      final detailSeparator = json['detailSeparator'] ?? '、';
      if (detailSeparator is! String ||
          detailSeparator.isEmpty ||
          detailSeparator.length > 8) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'group_rows.detailSeparator 须为 1..8 字符文本',
        );
      }
      final skipEmpty = json['skipEmpty'] ?? true;
      if (skipEmpty is! bool) {
        throw const PluginFailure('FLOW_INVALID', 'group_rows.skipEmpty 须为布尔');
      }
      return _GroupRowsStep(
        id,
        _variableName(json, 'input', 'group_rows'),
        keyFields: List.unmodifiable(keyFields),
        nameField: nameField,
        ignoreWhitespace: ignoreWhitespace,
        unifyHyphens: unifyHyphens,
        countAs: countAs,
        sumFields: Map.unmodifiable(sumFields),
        firstRowAs: firstRowAs,
        detailField: detailField.isEmpty ? null : detailField,
        detailAs: detailAs.isEmpty ? null : detailAs,
        detailSeparator: detailSeparator,
        skipEmpty: skipEmpty,
        saveAs: _variableName(json, 'saveAs', 'group_rows'),
      );
    case 'group_courses':
      _flowKeys(json, const {
        'id',
        'op',
        'courses',
        'field',
        'unassignedLabel',
        'saveAs',
      }, 'group_courses');
      final field = json['field'] ?? 'semesterName';
      if (field is! String || field.isEmpty || field.length > 40) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'group_courses.field 须为 1..40 字符文本',
        );
      }
      final unassigned = json['unassignedLabel'] ?? '未安排学期';
      if (unassigned is! String ||
          unassigned.isEmpty ||
          unassigned.length > 20) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'group_courses.unassignedLabel 须为 1..20 字符文本',
        );
      }
      return _GroupCoursesStep(
        id,
        _variableName(json, 'courses', 'group_courses'),
        _variableName(json, 'saveAs', 'group_courses'),
        field: field,
        unassignedLabel: unassigned,
      );
    case 'format_number':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'decimals',
        'trimZeros',
        'nullText',
        'multiplier',
        'saveAs',
      }, 'format_number');
      final rawMultiplier = json['multiplier'] ?? 1;
      if (rawMultiplier is! num || !rawMultiplier.isFinite) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'format_number.multiplier 须为有限数值',
        );
      }
      final decimals = json['decimals'] ?? 2;
      if (decimals is! int || decimals < 0 || decimals > 4) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'format_number.decimals 须为 0..4 的整数',
        );
      }
      final trimZeros = json['trimZeros'] ?? true;
      if (trimZeros is! bool) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'format_number.trimZeros 须为布尔',
        );
      }
      final nullText = json['nullText'] ?? '—';
      if (nullText is! String || nullText.length > 16) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'format_number.nullText 须为不超过 16 字符的文本',
        );
      }
      return _FormatNumberStep(
        id,
        _variableName(json, 'input', 'format_number'),
        decimals: decimals,
        trimZeros: trimZeros,
        nullText: nullText,
        multiplier: rawMultiplier.toDouble(),
        saveAs: _variableName(json, 'saveAs', 'format_number'),
      );
    case 'sort_list':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'keys',
        'saveAs',
      }, 'sort_list');
      final rawKeys = json['keys'];
      if (rawKeys is! List || rawKeys.isEmpty || rawKeys.length > 3) {
        throw const PluginFailure('FLOW_INVALID', 'sort_list.keys 须为 1..3 项数组');
      }
      final sortKeys = <_SortKey>[];
      for (final rawKey in rawKeys) {
        const path = 'sort_list.keys';
        final key = _requireObject(rawKey, path);
        _flowKeys(key, const {
          'field',
          'fieldVar',
          'order',
          'orderVar',
          'missing',
          'kind',
        }, path);
        String? field;
        if (key['field'] != null) {
          final rawField = key['field'];
          if (rawField is! String ||
              !RegExp(r'^[a-zA-Z][a-zA-Z0-9_]{0,31}$').hasMatch(rawField)) {
            throw const PluginFailure(
              'FLOW_INVALID',
              'sort_list.keys.field 无效',
            );
          }
          field = rawField;
        }
        String? fieldVar;
        if (key['fieldVar'] != null) {
          if (field != null) {
            throw const PluginFailure(
              'FLOW_INVALID',
              'sort_list.keys.field 与 fieldVar 只能声明一个',
            );
          }
          fieldVar = _variableName(key, 'fieldVar', 'sort_list.keys');
        }
        final order = key['order'] ?? 'asc';
        if (order is! String || !const {'asc', 'desc'}.contains(order)) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'sort_list.keys.order 仅支持 asc/desc',
          );
        }
        String? orderVar;
        if (key['orderVar'] != null) {
          if (key.containsKey('order')) {
            throw const PluginFailure(
              'FLOW_INVALID',
              'sort_list.keys.order 与 orderVar 只能声明一个',
            );
          }
          orderVar = _variableName(key, 'orderVar', 'sort_list.keys');
        }
        final missing = key['missing'] ?? 'last';
        if (missing is! String || !const {'last', 'first'}.contains(missing)) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'sort_list.keys.missing 仅支持 last/first',
          );
        }
        final kind = key['kind'] ?? 'auto';
        if (kind is! String ||
            !const {
              'auto',
              'string',
              'number',
              'date',
              'dateTime',
            }.contains(kind)) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'sort_list.keys.kind 仅支持 auto/string/number/date/dateTime',
          );
        }
        sortKeys.add(
          _SortKey(
            field: field,
            fieldVar: fieldVar,
            orderVar: orderVar,
            descending: order == 'desc',
            missingFirst: missing == 'first',
            kind: kind,
          ),
        );
      }
      return _SortListStep(
        id,
        _variableName(json, 'input', 'sort_list'),
        List.unmodifiable(sortKeys),
        _variableName(json, 'saveAs', 'sort_list'),
      );
    case 'fallback_value':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'allowedVar',
        'fallback',
        'saveAs',
      }, 'fallback_value');
      String? allowedVar;
      if (json['allowedVar'] != null) {
        allowedVar = _variableName(json, 'allowedVar', 'fallback_value');
      }
      final fallback = json['fallback'];
      if (fallback is Map || fallback is List) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'fallback_value.fallback 须为标量',
        );
      }
      return _FallbackValueStep(
        id,
        _variableName(json, 'input', 'fallback_value'),
        allowedVar,
        fallback,
        _variableName(json, 'saveAs', 'fallback_value'),
      );
    case 'calendar_add_event':
      _flowKeys(json, const {
        'id',
        'op',
        'title',
        'startAt',
        'endAt',
        'relatedExamId',
        'relatedExamAt',
        'saveOkAs',
      }, 'calendar_add_event');
      String? optionalCalendarVar(String key) => json[key] == null
          ? null
          : _variableName(json, key, 'calendar_add_event');
      return _CalendarAddStep(
        id,
        _variableName(json, 'title', 'calendar_add_event'),
        _variableName(json, 'startAt', 'calendar_add_event'),
        _variableName(json, 'endAt', 'calendar_add_event'),
        relatedExamId: optionalCalendarVar('relatedExamId'),
        relatedExamAt: optionalCalendarVar('relatedExamAt'),
        saveOkAs: optionalCalendarVar('saveOkAs'),
      );
    case 'calendar_update_event':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'startAt',
        'endAt',
        'saveOkAs',
        'saveErrorAs',
      }, 'calendar_update_event');
      final updateStartAt = json['startAt'] == null
          ? null
          : _variableName(json, 'startAt', 'calendar_update_event');
      final updateEndAt = json['endAt'] == null
          ? null
          : _variableName(json, 'endAt', 'calendar_update_event');
      if (updateStartAt == null && updateEndAt == null) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'calendar_update_event 至少须提供 startAt 或 endAt 变量',
        );
      }
      return _CalendarUpdateStep(
        id,
        _variableName(json, 'input', 'calendar_update_event'),
        updateStartAt,
        endAt: updateEndAt,
        saveOkAs: json['saveOkAs'] == null
            ? null
            : _variableName(json, 'saveOkAs', 'calendar_update_event'),
        saveErrorAs: json['saveErrorAs'] == null
            ? null
            : _variableName(json, 'saveErrorAs', 'calendar_update_event'),
      );
    case 'calendar_remove_event':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'saveOkAs',
      }, 'calendar_remove_event');
      return _CalendarRemoveStep(
        id,
        _variableName(json, 'input', 'calendar_remove_event'),
        saveOkAs: json['saveOkAs'] == null
            ? null
            : _variableName(json, 'saveOkAs', 'calendar_remove_event'),
      );
    case 'match_requirements':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'requirements',
        'saveItemsAs',
        'saveEarnedTotalAs',
        'saveEarnedTotalTextAs',
        'saveRequiredTotalAs',
        'saveRequiredTotalTextAs',
        'saveRemainingTextAs',
      }, 'match_requirements');
      final rawRequirements = json['requirements'];
      if (rawRequirements is! List ||
          rawRequirements.isEmpty ||
          rawRequirements.length > 12) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'match_requirements.requirements 须为 1..12 项数组',
        );
      }
      final requirements = <Map<String, Object?>>[];
      for (var i = 0; i < rawRequirements.length; i++) {
        final path = 'match_requirements.requirements[$i]';
        final raw = _requireObject(rawRequirements[i], path);
        _flowKeys(raw, const {'name', 'credit', 'note', 'matchers'}, path);
        final name = raw['name'];
        final credit = raw['credit'];
        final rawNote = raw['note'];
        final rawMatchers = raw['matchers'];
        if (name is! String ||
            name.isEmpty ||
            name.length > 40 ||
            credit is! num ||
            credit < 0 ||
            credit > 100 ||
            rawMatchers is! List ||
            rawMatchers.length > 12) {
          throw PluginFailure('FLOW_INVALID', '$path 无效');
        }
        if (rawNote != null && (rawNote is! String || rawNote.length > 120)) {
          throw PluginFailure('FLOW_INVALID', '$path.note 无效');
        }
        final matchers = <String>[];
        for (final matcher in rawMatchers) {
          if (matcher is! String || matcher.isEmpty || matcher.length > 20) {
            throw PluginFailure('FLOW_INVALID', '$path.matchers 无效');
          }
          matchers.add(matcher);
        }
        requirements.add({
          'name': name,
          'credit': credit.toDouble(),
          'note': (rawNote as String?) ?? '',
          'matchers': matchers,
        });
      }
      final requirementSaves = <String, String>{};
      const requirementKeys = {
        'items': 'saveItemsAs',
        'earnedTotal': 'saveEarnedTotalAs',
        'earnedTotalText': 'saveEarnedTotalTextAs',
        'requiredTotal': 'saveRequiredTotalAs',
        'requiredTotalText': 'saveRequiredTotalTextAs',
        'remainingText': 'saveRemainingTextAs',
      };
      for (final entry in requirementKeys.entries) {
        if (json[entry.value] != null) {
          requirementSaves[entry.key] = _variableName(
            json,
            entry.value,
            'match_requirements',
          );
        }
      }
      if (!requirementSaves.containsKey('items')) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'match_requirements 须提供 saveItemsAs',
        );
      }
      return _MatchRequirementsStep(
        id,
        _variableName(json, 'input', 'match_requirements'),
        List.unmodifiable(requirements),
        Map.unmodifiable(requirementSaves),
      );
    case 'semester_overview':
      _flowKeys(json, const {
        'id',
        'op',
        'semesters',
        'builtin',
        'now',
        'activeId',
        'monthIn',
        'saveListAs',
        'saveMonthAs',
      }, 'semester_overview');
      String? optionalSemesterVar(String key) => json[key] == null
          ? null
          : _variableName(json, key, 'semester_overview');
      return _SemesterOverviewStep(
        id,
        _variableName(json, 'semesters', 'semester_overview'),
        optionalSemesterVar('builtin'),
        optionalSemesterVar('now'),
        optionalSemesterVar('activeId'),
        optionalSemesterVar('monthIn'),
        _variableName(json, 'saveListAs', 'semester_overview'),
        optionalSemesterVar('saveMonthAs'),
      );
    case 'holiday_overview':
      _flowKeys(json, const {
        'id',
        'op',
        'holidays',
        'month',
        'now',
        'saveMarksAs',
        'saveUpcomingAs',
      }, 'holiday_overview');
      if (json['saveMarksAs'] == null && json['saveUpcomingAs'] == null) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'holiday_overview 须至少提供 saveMarksAs 或 saveUpcomingAs',
        );
      }
      return _HolidayOverviewStep(
        id,
        _variableName(json, 'holidays', 'holiday_overview'),
        _variableName(json, 'month', 'holiday_overview'),
        json['now'] == null
            ? null
            : _variableName(json, 'now', 'holiday_overview'),
        json['saveMarksAs'] == null
            ? null
            : _variableName(json, 'saveMarksAs', 'holiday_overview'),
        json['saveUpcomingAs'] == null
            ? null
            : _variableName(json, 'saveUpcomingAs', 'holiday_overview'),
      );
    case 'map_value':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'values',
        'saveAs',
        'default',
      }, 'map_value');
      final input = _variableName(json, 'input', 'map_value');
      final saveName = _variableName(json, 'saveAs', 'map_value');
      final rawValues = json['values'];
      if (rawValues is! Map || rawValues.isEmpty || rawValues.length > 256) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'map_value.values 须为 1..256 项对象',
        );
      }
      final values = <String, Object?>{};
      for (final entry in rawValues.entries) {
        final key = entry.key;
        if (key is! String || key.isEmpty || key.length > 128) {
          throw const PluginFailure('FLOW_INVALID', 'map_value.values 键无效');
        }
        final value = entry.value;
        if (value is Map || value is List) {
          throw const PluginFailure('FLOW_INVALID', 'map_value.values 值须为标量');
        }
        values[key] = value;
      }
      final hasDefault = json.containsKey('default');
      final defaultValue = json['default'];
      if (hasDefault && (defaultValue is Map || defaultValue is List)) {
        throw const PluginFailure('FLOW_INVALID', 'map_value.default 须为标量');
      }
      return _MapValueStep(
        id,
        input,
        Map.unmodifiable(values),
        saveName,
        hasDefault: hasDefault,
        defaultValue: defaultValue,
      );
    case 'session_activate':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'saveAs',
        'verifyExisting',
      }, 'session_activate');
      final rawVerifyExisting = json['verifyExisting'] ?? false;
      if (rawVerifyExisting is! bool) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'session_activate.verifyExisting 须为布尔值',
        );
      }
      final verifyExisting = rawVerifyExisting;
      final input = verifyExisting
          ? (json['input'] == null
                ? null
                : _variableName(json, 'input', 'session_activate'))
          : _variableName(json, 'input', 'session_activate');
      final saveName = json['saveAs'] == null
          ? 'authPhoneMasked'
          : _variableName(json, 'saveAs', 'session_activate');
      return _SessionActivateStep(
        id,
        input,
        saveName,
        verifyExisting: verifyExisting,
      );
    case 'session_logout':
      _flowKeys(json, const {'id', 'op'}, 'session_logout');
      return _SessionLogoutStep(id);
    case 'session_renew_captcha':
      _flowKeys(json, const {
        'id',
        'op',
        'image',
        'hint',
        'saveAs',
      }, 'session_renew_captcha');
      // image 可选：插件已经取到验证码图时把字节交回宿主，让宿主用同一张图重放登录；
      // 不传则宿主自己取图。两者都不涉及账号口令。
      final imageVar = json['image'] == null
          ? null
          : _variableName(json, 'image', 'session_renew_captcha');
      final saveName = json['saveAs'] == null
          ? 'authPhoneMasked'
          : _variableName(json, 'saveAs', 'session_renew_captcha');
      final rawHint = json['hint'] ?? '请输入图中验证码';
      if (rawHint is! String || rawHint.isEmpty || rawHint.length > 64) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'session_renew_captcha.hint 无效',
        );
      }
      return _SessionRenewCaptchaStep(id, saveName, rawHint, image: imageVar);
    case 'storage_read':
      _flowKeys(json, const {
        'id',
        'op',
        'key',
        'saveAs',
        'default',
      }, 'storage_read');
      final keyRaw = json['key'];
      if (keyRaw is! String ||
          !RegExp(r'^[a-zA-Z][a-zA-Z0-9_.-]{0,63}$').hasMatch(keyRaw)) {
        throw const PluginFailure('FLOW_INVALID', 'storage_read.key 无效');
      }
      final saveName = _variableName(json, 'saveAs', 'storage_read');
      final defaultRaw = json['default'];
      if (defaultRaw != null) {
        _validateTemplateValue(defaultRaw, 'storage_read.default');
      }
      return _StorageReadStep(id, keyRaw, saveName, defaultRaw);
    case 'storage_write':
      _flowKeys(json, const {'id', 'op', 'key', 'input'}, 'storage_write');
      final keyRaw = json['key'];
      if (keyRaw is! String ||
          !RegExp(r'^[a-zA-Z][a-zA-Z0-9_.-]{0,63}$').hasMatch(keyRaw)) {
        throw const PluginFailure('FLOW_INVALID', 'storage_write.key 无效');
      }
      return _StorageWriteStep(
        id,
        keyRaw,
        _variableName(json, 'input', 'storage_write'),
      );
    case 'storage_remove':
      _flowKeys(json, const {'id', 'op', 'key'}, 'storage_remove');
      final keyRaw = json['key'];
      if (keyRaw is! String ||
          !RegExp(r'^[a-zA-Z][a-zA-Z0-9_.-]{0,63}$').hasMatch(keyRaw)) {
        throw const PluginFailure('FLOW_INVALID', 'storage_remove.key 无效');
      }
      return _StorageRemoveStep(id, keyRaw);
    case 'default_var':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'default',
        'saveAs',
      }, 'default_var');
      if (!json.containsKey('default')) {
        throw const PluginFailure('FLOW_INVALID', 'default_var 缺少 default');
      }
      final defaultValue = json['default'];
      if (defaultValue is Map || defaultValue is List) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'default_var.default 须为标量或 null',
        );
      }
      return _DefaultVarStep(
        id,
        _variableName(json, 'input', 'default_var'),
        defaultValue,
        _variableName(json, 'saveAs', 'default_var'),
      );
    case 'parse_json':
      _flowKeys(json, const {'id', 'op', 'input', 'saveAs'}, 'parse_json');
      return _ParseJsonStep(
        id,
        _variableName(json, 'input', 'parse_json'),
        _variableName(json, 'saveAs', 'parse_json'),
      );
    case 'pdf_text':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'maxPages',
        'maxChars',
        'saveAs',
        'onFail',
        'saveErrorAs',
      }, 'pdf_text');
      final rawMaxPages = json['maxPages'] ?? kPdfDefaultMaxPages;
      if (rawMaxPages is! int ||
          rawMaxPages < 1 ||
          rawMaxPages > kPdfPageLimit) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'pdf_text.maxPages 须为 1..200 整数',
        );
      }
      final rawMaxChars = json['maxChars'] ?? kPdfDefaultMaxChars;
      if (rawMaxChars is! int ||
          rawMaxChars < 1 ||
          rawMaxChars > kPdfCharLimit) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'pdf_text.maxChars 须为 1..1000000 整数',
        );
      }
      final parsed = parseOnFail(
        saveAs: _variableName(json, 'saveAs', 'pdf_text'),
      );
      return _PdfTextStep(
        id,
        _variableName(json, 'input', 'pdf_text'),
        rawMaxPages,
        rawMaxChars,
        _variableName(json, 'saveAs', 'pdf_text'),
        onFailContinue: parsed.onFailContinue,
        saveErrorAs: parsed.errorVar,
      );
    case 'normalize_text':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'saveAs',
        'stripWhitespace',
        'fullWidthToHalf',
        'lowercase',
      }, 'normalize_text');
      final rawStrip = json['stripWhitespace'] ?? true;
      if (rawStrip is! bool) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'normalize_text.stripWhitespace 须为布尔值',
        );
      }
      final rawFullWidth = json['fullWidthToHalf'] ?? true;
      if (rawFullWidth is! bool) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'normalize_text.fullWidthToHalf 须为布尔值',
        );
      }
      final rawLowercase = json['lowercase'] ?? false;
      if (rawLowercase is! bool) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'normalize_text.lowercase 须为布尔值',
        );
      }
      return _NormalizeTextStep(
        id,
        _variableName(json, 'input', 'normalize_text'),
        _variableName(json, 'saveAs', 'normalize_text'),
        stripWhitespace: rawStrip,
        fullWidthToHalf: rawFullWidth,
        lowercase: rawLowercase,
      );
    case 'set':
      _flowKeys(json, const {'id', 'op', 'value', 'saveAs'}, 'set');
      final saveName = _variableName(json, 'saveAs', 'set');
      final value = json['value'];
      _validateTemplateValue(value, 'set.value');
      return _SetStep(id, value, saveName);
    case 'date_math':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'offsetDays',
        'clampMinToday',
        'format',
        'saveAs',
      }, 'date_math');
      final input = json['input'] == null
          ? null
          : _variableName(json, 'input', 'date_math');
      final rawOffset = json['offsetDays'] ?? 0;
      if (rawOffset is! int || rawOffset < -3650 || rawOffset > 3650) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'date_math.offsetDays 须为 -3650..3650 整数',
        );
      }
      final rawClamp = json['clampMinToday'] ?? false;
      if (rawClamp is! bool) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'date_math.clampMinToday 须为布尔值',
        );
      }
      final format = json['format'] ?? 'isoDate';
      if (format is! String ||
          !const {'isoDate', 'isoDateTime'}.contains(format)) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'date_math.format 仅支持 isoDate/isoDateTime',
        );
      }
      return _DateMathStep(
        id,
        input,
        rawOffset,
        rawClamp,
        format,
        _variableName(json, 'saveAs', 'date_math'),
      );
    case 'date_calc':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'start',
        'offsetMinutes',
        'saveDateAs',
        'saveDateTimeAs',
        'saveWeekdayAs',
        'saveWeekdayNameAs',
        'saveDayOffsetAs',
        'saveWeekAs',
        'saveTermStartAs',
        'saveWeekStartAs',
        'saveWeekEndAs',
      }, 'date_calc');
      final input = json['input'] == null
          ? null
          : _variableName(json, 'input', 'date_calc');
      final start = json['start'] == null
          ? null
          : _variableName(json, 'start', 'date_calc');
      final offsetMinutes = json['offsetMinutes'] ?? 0;
      if (offsetMinutes is! int ||
          offsetMinutes.abs() > kDateCalcMaxOffsetMinutes) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'date_calc.offsetMinutes 须为 -5256000..5256000 整数',
        );
      }
      const dateKeys = {
        'date': 'saveDateAs',
        'dateTime': 'saveDateTimeAs',
        'weekday': 'saveWeekdayAs',
        'weekdayName': 'saveWeekdayNameAs',
        'dayOffset': 'saveDayOffsetAs',
        'week': 'saveWeekAs',
        'termStart': 'saveTermStartAs',
        'weekStart': 'saveWeekStartAs',
        'weekEnd': 'saveWeekEndAs',
      };
      final saves = <String, String>{
        for (final entry in dateKeys.entries)
          if (json[entry.value] != null)
            entry.key: _variableName(json, entry.value, 'date_calc'),
      };
      if (saves.isEmpty) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'date_calc 须至少提供一个 save*As 输出',
        );
      }
      if (start == null &&
          saves.keys.any(
            (key) => key == 'dayOffset' || key == 'week' || key == 'termStart',
          )) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'date_calc 输出 dayOffset/week/termStart 时必须提供 start',
        );
      }
      return _DateCalcStep(
        id,
        input,
        start,
        offsetMinutes,
        Map.unmodifiable(saves),
      );
    case 'semester_terms':
      _flowKeys(json, const {
        'id',
        'op',
        'semester',
        'page',
        'now',
        'studentId',
        'studentIdYearDigits',
        'minEnrollmentYear',
        'historyYears',
        'indexCodes',
        'saveXnmAs',
        'saveXqmAs',
        'saveSourceAs',
        'saveTermsAs',
        'saveSemesterIdAs',
      }, 'semester_terms');
      final semester = json['semester'] == null
          ? null
          : _variableName(json, 'semester', 'semester_terms');
      final page = json['page'] == null
          ? null
          : _variableName(json, 'page', 'semester_terms');
      final now = json['now'] == null
          ? null
          : _variableName(json, 'now', 'semester_terms');
      final studentId = json['studentId'] == null
          ? null
          : _variableName(json, 'studentId', 'semester_terms');
      final studentIdYearDigits = json['studentIdYearDigits'] ?? 4;
      if (studentIdYearDigits is! int ||
          studentIdYearDigits < 2 ||
          studentIdYearDigits > 8) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'semester_terms.studentIdYearDigits 须为 2..8 整数',
        );
      }
      final minEnrollmentYear = json['minEnrollmentYear'] ?? 2015;
      if (minEnrollmentYear is! int ||
          minEnrollmentYear < 1900 ||
          minEnrollmentYear > 2100) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'semester_terms.minEnrollmentYear 须为 1900..2100 整数',
        );
      }
      final historyYears = json['historyYears'] ?? 3;
      if (historyYears is! int || historyYears < 0 || historyYears > 10) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'semester_terms.historyYears 须为 0..10 整数',
        );
      }
      final indexCodes = json['indexCodes'] == null
          ? kDefaultTermIndexCodes
          : _stringList(
              json['indexCodes'],
              'semester_terms.indexCodes',
              maxItems: 4,
              maxLength: 8,
            );
      if (indexCodes.length < 2) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'semester_terms.indexCodes 须为 2..4 项数组',
        );
      }
      if (indexCodes.toSet().length != indexCodes.length) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'semester_terms.indexCodes 含重复取值',
        );
      }
      final saves = <String>[
        if (json['saveXnmAs'] != null)
          _variableName(json, 'saveXnmAs', 'semester_terms'),
        if (json['saveXqmAs'] != null)
          _variableName(json, 'saveXqmAs', 'semester_terms'),
        if (json['saveSourceAs'] != null)
          _variableName(json, 'saveSourceAs', 'semester_terms'),
        if (json['saveTermsAs'] != null)
          _variableName(json, 'saveTermsAs', 'semester_terms'),
        if (json['saveSemesterIdAs'] != null)
          _variableName(json, 'saveSemesterIdAs', 'semester_terms'),
      ];
      if (saves.isEmpty) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'semester_terms 须至少提供一个 save*As 输出',
        );
      }
      if (saves.toSet().length != saves.length) {
        throw const PluginFailure('FLOW_INVALID', 'semester_terms 的输出名称不得重复');
      }
      return _SemesterTermsStep(
        id,
        semester: semester,
        page: page,
        now: now,
        studentId: studentId,
        studentIdYearDigits: studentIdYearDigits,
        minEnrollmentYear: minEnrollmentYear,
        historyYears: historyYears,
        indexCodes: List.unmodifiable(indexCodes),
        saveXnmAs: json['saveXnmAs'] == null
            ? null
            : _variableName(json, 'saveXnmAs', 'semester_terms'),
        saveXqmAs: json['saveXqmAs'] == null
            ? null
            : _variableName(json, 'saveXqmAs', 'semester_terms'),
        saveSourceAs: json['saveSourceAs'] == null
            ? null
            : _variableName(json, 'saveSourceAs', 'semester_terms'),
        saveTermsAs: json['saveTermsAs'] == null
            ? null
            : _variableName(json, 'saveTermsAs', 'semester_terms'),
        saveSemesterIdAs: json['saveSemesterIdAs'] == null
            ? null
            : _variableName(json, 'saveSemesterIdAs', 'semester_terms'),
      );
    case 'calendar_terms':
      _flowKeys(json, const {
        'id',
        'op',
        'candidates',
        'listFields',
        'xnmFields',
        'xqmFields',
        'startFields',
        'endFields',
        'indexCodes',
        'termLabels',
        'nameTemplate',
        'minWeeks',
        'maxWeeks',
        'defaultWeeks',
        'allowEmpty',
        'saveTermsAs',
        'saveSourceAs',
      }, 'calendar_terms');
      final rawCandidates = json['candidates'];
      if (rawCandidates is! List ||
          rawCandidates.isEmpty ||
          rawCandidates.length > 8) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'calendar_terms.candidates 须为 1..8 项数组',
        );
      }
      final candidates = <_CalendarCandidate>[];
      for (final raw in rawCandidates) {
        final candidate = _requireObject(raw, 'calendar_terms.candidate');
        _flowKeys(candidate, const {
          'url',
          'label',
          'method',
          'form',
          'json',
          'headers',
          'redirectMethodPolicy',
        }, 'calendar_terms.candidate');
        final url = _str(candidate, 'url');
        if (url.length > 2048) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'calendar_terms.candidate.url 过长',
          );
        }
        _validateTemplateString(url, 'calendar_terms.candidate.url');
        final method = candidate['method'] ?? 'GET';
        if (method is! String || !const {'GET', 'POST'}.contains(method)) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'calendar_terms.candidate.method 仅支持 GET/POST',
          );
        }
        final rawLabel = candidate['label'] ?? '';
        if (rawLabel is! String || rawLabel.length > 32) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'calendar_terms.candidate.label 须为不超过 32 字符的文本',
          );
        }
        final rawJson = candidate['json'];
        final rawForm = candidate['form'];
        if (rawJson != null && rawForm != null) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'calendar_terms.candidate.json 与 form 只能选择一个',
          );
        }
        if (method == 'GET' && (rawJson != null || rawForm != null)) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'calendar_terms.candidate GET 不接受请求体',
          );
        }
        if (method == 'POST' && rawJson == null && rawForm == null) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'calendar_terms.candidate POST 须提供 json 或 form',
          );
        }
        final jsonBody = rawJson == null
            ? null
            : _requireObject(rawJson, 'calendar_terms.candidate.json');
        if (jsonBody != null) {
          _validateBodyTemplate(jsonBody, 'calendar_terms.candidate.json');
        }
        final formBody = <String, String>{};
        if (rawForm != null) {
          if (rawForm is! Map || rawForm.isEmpty || rawForm.length > 64) {
            throw const PluginFailure(
              'FLOW_INVALID',
              'calendar_terms.candidate.form 须为 1..64 项对象',
            );
          }
          for (final entry in rawForm.entries) {
            final key = entry.key.toString();
            if (!RegExp(r'^[A-Za-z0-9_.-]{1,80}$').hasMatch(key) ||
                entry.value is! String) {
              throw const PluginFailure(
                'FLOW_INVALID',
                'calendar_terms.candidate.form 字段无效',
              );
            }
            _validateTemplateString(
              entry.value as String,
              'calendar_terms.candidate.form.$key',
            );
            formBody[key] = entry.value as String;
          }
        }
        final redirectMethodPolicy =
            candidate['redirectMethodPolicy'] ?? 'browser';
        if (redirectMethodPolicy is! String ||
            !const {'browser', 'strict'}.contains(redirectMethodPolicy)) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'calendar_terms.candidate.redirectMethodPolicy 仅支持 browser/strict',
          );
        }
        candidates.add(
          _CalendarCandidate(
            url: url,
            method: method,
            label: rawLabel,
            redirectMethodPolicy: redirectMethodPolicy,
            jsonBody: jsonBody,
            formBody: formBody.isEmpty ? null : formBody,
            headers: _parseHeaders(
              candidate['headers'],
              'calendar_terms.candidate.headers',
            ),
          ),
        );
      }
      final indexCodes = json['indexCodes'] == null
          ? kDefaultTermIndexCodes
          : _stringList(
              json['indexCodes'],
              'calendar_terms.indexCodes',
              maxItems: 4,
              maxLength: 8,
            );
      if (indexCodes.length < 2 || indexCodes.length > 4) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'calendar_terms.indexCodes 须为 2..4 项数组',
        );
      }
      if (indexCodes.toSet().length != indexCodes.length) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'calendar_terms.indexCodes 含重复取值',
        );
      }
      final termLabels = json['termLabels'] == null
          ? kDefaultTermLabels
          : _stringList(
              json['termLabels'],
              'calendar_terms.termLabels',
              maxItems: 4,
              maxLength: 16,
            );
      if (termLabels.isEmpty || termLabels.length > 4) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'calendar_terms.termLabels 须为 1..4 项数组',
        );
      }
      final nameTemplate = json['nameTemplate'] ?? kDefaultTermNameTemplate;
      if (nameTemplate is! String || nameTemplate.isEmpty) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'calendar_terms.nameTemplate 须为非空文本',
        );
      }
      if (nameTemplate.length > 120) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'calendar_terms.nameTemplate 过长',
        );
      }
      final placeholderMatches = RegExp(
        r'\{([^{}]*)\}',
      ).allMatches(nameTemplate);
      final strippedTemplate = nameTemplate.replaceAll(
        RegExp(r'\{[^{}]*\}'),
        '',
      );
      if (strippedTemplate.contains('{') || strippedTemplate.contains('}')) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'calendar_terms.nameTemplate 含未闭合占位符',
        );
      }
      for (final match in placeholderMatches) {
        if (!kTermNameTemplatePlaceholders.contains(match.group(1))) {
          throw PluginFailure(
            'FLOW_INVALID',
            'calendar_terms.nameTemplate 含未知占位符：${match.group(1)}',
          );
        }
      }
      final minWeeks = json['minWeeks'] ?? 16;
      final maxWeeks = json['maxWeeks'] ?? 26;
      final defaultWeeks = json['defaultWeeks'] ?? 20;
      if (minWeeks is! int || minWeeks < 1 || minWeeks > 60) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'calendar_terms.minWeeks 须为 1..60 整数',
        );
      }
      if (maxWeeks is! int || maxWeeks < minWeeks || maxWeeks > 60) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'calendar_terms.maxWeeks 须为 minWeeks..60 整数',
        );
      }
      if (defaultWeeks is! int ||
          defaultWeeks < minWeeks ||
          defaultWeeks > maxWeeks) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'calendar_terms.defaultWeeks 须落在 minWeeks..maxWeeks',
        );
      }
      final allowEmpty = json['allowEmpty'] ?? true;
      if (allowEmpty is! bool) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'calendar_terms.allowEmpty 须为布尔值',
        );
      }
      return _CalendarTermsStep(
        id,
        candidates: List.unmodifiable(candidates),
        rules: CalendarTermRules(
          indexCodes: List.unmodifiable(indexCodes),
          termLabels: List.unmodifiable(termLabels),
          listFields: json['listFields'] == null
              ? kDefaultCalendarListFields
              : List.unmodifiable(
                  _stringList(
                    json['listFields'],
                    'calendar_terms.listFields',
                    maxItems: 8,
                    maxLength: 32,
                  ),
                ),
          xnmFields: json['xnmFields'] == null
              ? kDefaultCalendarXnmFields
              : List.unmodifiable(
                  _stringList(
                    json['xnmFields'],
                    'calendar_terms.xnmFields',
                    maxItems: 8,
                    maxLength: 32,
                  ),
                ),
          xqmFields: json['xqmFields'] == null
              ? kDefaultCalendarXqmFields
              : List.unmodifiable(
                  _stringList(
                    json['xqmFields'],
                    'calendar_terms.xqmFields',
                    maxItems: 8,
                    maxLength: 32,
                  ),
                ),
          startFields: json['startFields'] == null
              ? kDefaultCalendarStartFields
              : List.unmodifiable(
                  _stringList(
                    json['startFields'],
                    'calendar_terms.startFields',
                    maxItems: 8,
                    maxLength: 32,
                  ),
                ),
          endFields: json['endFields'] == null
              ? kDefaultCalendarEndFields
              : List.unmodifiable(
                  _stringList(
                    json['endFields'],
                    'calendar_terms.endFields',
                    maxItems: 8,
                    maxLength: 32,
                  ),
                ),
          nameTemplate: nameTemplate,
          minWeeks: minWeeks,
          maxWeeks: maxWeeks,
          defaultWeeks: defaultWeeks,
        ),
        saveTermsAs: _variableName(json, 'saveTermsAs', 'calendar_terms'),
        saveSourceAs: json['saveSourceAs'] == null
            ? null
            : _variableName(json, 'saveSourceAs', 'calendar_terms'),
        allowEmpty: allowEmpty,
      );
    case 'random_string':
      _flowKeys(json, const {'id', 'op', 'length', 'saveAs'}, 'random_string');
      final length = json['length'] ?? kRandomStringDefaultLength;
      if (length is! int || !isRandomStringLengthSupported(length)) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'random_string.length 须为 1..256 整数',
        );
      }
      return _RandomStringStep(
        id,
        length,
        _variableName(json, 'saveAs', 'random_string'),
      );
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
        'containsVar',
        'notContainsVar',
        'matches',
        'empty',
        'gtVar',
        'gteVar',
        'ltVar',
        'lteVar',
        'message',
        'errorKind',
        'onFail',
        'saveOkAs',
      }, 'assert');
      final inputName = _variableName(json, 'input', 'assert');
      final empty = json['empty'];
      if (empty != null && empty is! bool) {
        throw const PluginFailure('FLOW_INVALID', 'assert.empty 须为布尔值');
      }
      String? comparisonVar(String key) =>
          json[key] == null ? null : _variableName(json, key, 'assert');
      final gtVar = comparisonVar('gtVar');
      final gteVar = comparisonVar('gteVar');
      final ltVar = comparisonVar('ltVar');
      final lteVar = comparisonVar('lteVar');
      final containsVar = comparisonVar('containsVar');
      final notContainsVar = comparisonVar('notContainsVar');
      if (!json.containsKey('equals') &&
          !json.containsKey('notEquals') &&
          !json.containsKey('contains') &&
          !json.containsKey('notContains') &&
          containsVar == null &&
          notContainsVar == null &&
          !json.containsKey('matches') &&
          !json.containsKey('empty') &&
          gtVar == null &&
          gteVar == null &&
          ltVar == null &&
          lteVar == null) {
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
      final errorKind = json['errorKind'] == null
          ? null
          : stringRule('errorKind');
      if (errorKind != null && errorKind != 'needsLogin') {
        throw const PluginFailure(
          'FLOW_INVALID',
          'assert.errorKind 仅支持 needsLogin',
        );
      }
      // 条件触发的一半：断言失败不中断，改为把结果写成布尔变量供后续步骤判断。
      final onFail = json['onFail'] ?? 'fail';
      if (onFail != 'fail' && onFail != 'continue') {
        throw const PluginFailure(
          'FLOW_INVALID',
          'assert.onFail 仅支持 fail/continue',
        );
      }
      final onFailContinue = onFail == 'continue';
      if (onFailContinue && errorKind != null) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'assert.onFail 为 continue 时不能再声明 errorKind',
        );
      }
      final explicitOkAs = json['saveOkAs'] == null
          ? null
          : _variableName(json, 'saveOkAs', 'assert');
      final saveOkAs = explicitOkAs ?? (onFailContinue ? '${id}Ok' : null);
      if (saveOkAs == inputName) {
        throw const PluginFailure('FLOW_INVALID', 'assert.saveOkAs 不能与被断言变量同名');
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
        containsVar: containsVar,
        notContainsVar: notContainsVar,
        matches: matches,
        empty: empty as bool?,
        gtVar: gtVar,
        gteVar: gteVar,
        ltVar: ltVar,
        lteVar: lteVar,
        message: stringRule('message'),
        errorKind: errorKind,
        onFailContinue: onFailContinue,
        saveOkAs: saveOkAs,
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
        'optional',
        'default',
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
              !RegExp(r'^[a-zA-Z_:][a-zA-Z0-9_.:-]{0,63}$').hasMatch(rawAttr)) {
            throw const PluginFailure('FLOW_INVALID', 'extract.attribute 无效');
          }
          attribute = rawAttr;
        }
      } else if (format == 'json') {
        path = _str(json, 'path');
        if (path.length > 512 ||
            !RegExp(r'^[A-Za-z0-9_$-]+(\.[A-Za-z0-9_$-]+)*$').hasMatch(path)) {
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
            throw const PluginFailure('FLOW_INVALID', 'extract.group 须为 0..9');
          }
          group = rawGroup;
        }
      }
      var optional = false;
      Object? defaultValue;
      if (json['optional'] != null) {
        if (format == 'html') {
          throw const PluginFailure(
            'FLOW_INVALID',
            'extract.optional 仅支持 format: regex/json',
          );
        }
        final rawOptional = json['optional'];
        if (rawOptional is! bool) {
          throw const PluginFailure('FLOW_INVALID', 'extract.optional 须为布尔值');
        }
        optional = rawOptional;
      }
      if (json.containsKey('default')) {
        if (!optional) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'extract.default 须与 extract.optional: true 一起使用',
          );
        }
        final rawDefault = json['default'];
        if (rawDefault is Map || rawDefault is List) {
          throw const PluginFailure('FLOW_INVALID', 'extract.default 须为标量');
        }
        defaultValue = rawDefault;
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
        optional: optional,
        defaultValue: defaultValue,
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
      if (!const {'rsa_pkcs1_v1_5', 'aes_128_cbc_pkcs7'}.contains(algorithm)) {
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
      final modulus = field('modulus', required: algorithm == 'rsa_pkcs1_v1_5');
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
        'tableIndex',
        'columns',
        'saveAs',
        'onFail',
        'saveErrorAs',
      }, 'parse_table');
      final selector = _str(json, 'tableSelector');
      if (selector.length > 128) {
        throw const PluginFailure('FLOW_INVALID', 'tableSelector 过长');
      }
      final rawColumns = json['columns'];
      if (rawColumns is! Map || rawColumns.isEmpty || rawColumns.length > 16) {
        throw const PluginFailure('FLOW_INVALID', 'parse_table.columns 须为非空对象');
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
      final tableIndex = json['tableIndex'] ?? 0;
      if (tableIndex is! int || tableIndex < 0 || tableIndex > 20) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'parse_table.tableIndex 须为 0..20 的整数',
        );
      }
      final tableSaveAs = _str(json, 'saveAs');
      final tableFail = parseOnFail(saveAs: tableSaveAs);
      return _ParseTableStep(
        id,
        _str(json, 'input'),
        selector,
        Map.unmodifiable(columns),
        tableSaveAs,
        tableIndex: tableIndex,
        onFailContinue: tableFail.onFailContinue,
        saveErrorAs: tableFail.errorVar,
      );
    case 'parse_tables':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'tableSelector',
        'columns',
        'saveAs',
        'all',
        'tableIndex',
        'allowEmpty',
      }, 'parse_tables');
      final selector = _str(json, 'tableSelector');
      if (selector.length > 128) {
        throw const PluginFailure('FLOW_INVALID', 'tableSelector 过长');
      }
      final rawColumns = json['columns'];
      if (rawColumns is! Map || rawColumns.isEmpty || rawColumns.length > 16) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'parse_tables.columns 须为 1..16 项对象',
        );
      }
      final columns = <String, _TableColumnSpec>{};
      for (final entry in rawColumns.entries) {
        final key = entry.key.toString();
        if (!RegExp(r'^[a-zA-Z][a-zA-Z0-9_.-]{0,63}$').hasMatch(key)) {
          throw const PluginFailure('FLOW_INVALID', 'parse_tables 列字段名无效');
        }
        final rawSpec = entry.value;
        List<String> aliases;
        var optional = false;
        if (rawSpec is String) {
          aliases = [rawSpec];
        } else if (rawSpec is List) {
          aliases = rawSpec.map((item) {
            if (item is! String) {
              throw const PluginFailure('FLOW_INVALID', 'parse_tables 列别名须为文本');
            }
            return item;
          }).toList();
        } else if (rawSpec is Map) {
          final spec = _requireObject(rawSpec, 'parse_tables.column');
          _flowKeys(spec, const {'aliases', 'optional'}, 'parse_tables.column');
          final rawAliases = spec['aliases'];
          if (rawAliases is! List) {
            throw const PluginFailure(
              'FLOW_INVALID',
              'parse_tables.column.aliases 须为数组',
            );
          }
          aliases = rawAliases.map((item) {
            if (item is! String) {
              throw const PluginFailure(
                'FLOW_INVALID',
                'parse_tables.column.aliases 项须为文本',
              );
            }
            return item;
          }).toList();
          final rawOptional = spec['optional'] ?? false;
          if (rawOptional is! bool) {
            throw const PluginFailure(
              'FLOW_INVALID',
              'parse_tables.column.optional 须为布尔值',
            );
          }
          optional = rawOptional;
        } else {
          throw const PluginFailure('FLOW_INVALID', 'parse_tables 列映射无效');
        }
        if (aliases.isEmpty || aliases.length > 8) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'parse_tables 列别名须为 1..8 项',
          );
        }
        for (final alias in aliases) {
          if (alias.isEmpty || alias.length > 64) {
            throw const PluginFailure('FLOW_INVALID', 'parse_tables 列别名长度无效');
          }
        }
        columns[key] = _TableColumnSpec(
          aliases: List.unmodifiable(aliases),
          optional: optional,
        );
      }
      final rawAll = json['all'] ?? false;
      if (rawAll is! bool) {
        throw const PluginFailure('FLOW_INVALID', 'parse_tables.all 须为布尔值');
      }
      final rawAllowEmpty = json['allowEmpty'] ?? false;
      if (rawAllowEmpty is! bool) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'parse_tables.allowEmpty 须为布尔值',
        );
      }
      final tableIndex = json['tableIndex'] ?? 0;
      if (tableIndex is! int || tableIndex < 0 || tableIndex > 20) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'parse_tables.tableIndex 须为 0..20 的整数',
        );
      }
      return _ParseTablesStep(
        id,
        _variableName(json, 'input', 'parse_tables'),
        selector,
        Map.unmodifiable(columns),
        _variableName(json, 'saveAs', 'parse_tables'),
        all: rawAll,
        tableIndex: tableIndex,
        allowEmpty: rawAllowEmpty,
      );
    case 'parse_table_grid':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'tableSelector',
        'tableIndex',
        'headerRows',
        'skipEmptyRows',
        'allowEmpty',
        'saveAs',
      }, 'parse_table_grid');
      final gridSelector = _str(json, 'tableSelector');
      if (gridSelector.isEmpty || gridSelector.length > 128) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'parse_table_grid.tableSelector 须为 1..128 字符',
        );
      }
      final gridTableIndex = json['tableIndex'] ?? 0;
      if (gridTableIndex is! int || gridTableIndex < 0 || gridTableIndex > 20) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'parse_table_grid.tableIndex 须为 0..20 的整数',
        );
      }
      final gridHeaderRows = json['headerRows'] ?? 0;
      if (gridHeaderRows is! int ||
          gridHeaderRows < 0 ||
          gridHeaderRows > kTableGridMaxHeaderRows) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'parse_table_grid.headerRows 须为 0..3 的整数',
        );
      }
      final gridSkipEmptyRows = json['skipEmptyRows'] ?? true;
      if (gridSkipEmptyRows is! bool) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'parse_table_grid.skipEmptyRows 须为布尔值',
        );
      }
      final gridAllowEmpty = json['allowEmpty'] ?? false;
      if (gridAllowEmpty is! bool) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'parse_table_grid.allowEmpty 须为布尔值',
        );
      }
      return _ParseTableGridStep(
        id,
        _variableName(json, 'input', 'parse_table_grid'),
        gridSelector,
        _variableName(json, 'saveAs', 'parse_table_grid'),
        tableIndex: gridTableIndex,
        headerRows: gridHeaderRows,
        skipEmptyRows: gridSkipEmptyRows,
        allowEmpty: gridAllowEmpty,
      );
    case 'parse_table_index':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'tableSelector',
        'headerRows',
        'includeEmpty',
        'allowEmpty',
        'saveAs',
      }, 'parse_table_index');
      final indexSelector = json['tableSelector'] ?? 'table';
      if (indexSelector is! String ||
          indexSelector.isEmpty ||
          indexSelector.length > 128) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'parse_table_index.tableSelector 须为 1..128 字符',
        );
      }
      final indexHeaderRows = json['headerRows'] ?? 1;
      if (indexHeaderRows is! int ||
          indexHeaderRows < 0 ||
          indexHeaderRows > kTableGridMaxHeaderRows) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'parse_table_index.headerRows 须为 0..3 的整数',
        );
      }
      final indexIncludeEmpty = json['includeEmpty'] ?? false;
      if (indexIncludeEmpty is! bool) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'parse_table_index.includeEmpty 须为布尔值',
        );
      }
      final indexAllowEmpty = json['allowEmpty'] ?? false;
      if (indexAllowEmpty is! bool) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'parse_table_index.allowEmpty 须为布尔值',
        );
      }
      return _ParseTableIndexStep(
        id,
        _variableName(json, 'input', 'parse_table_index'),
        indexSelector,
        _variableName(json, 'saveAs', 'parse_table_index'),
        headerRows: indexHeaderRows,
        includeEmpty: indexIncludeEmpty,
        allowEmpty: indexAllowEmpty,
      );
    case 'table_classify':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'tableSelector',
        'tableIndex',
        'all',
        'allowEmpty',
        'saveAs',
      }, 'table_classify');
      final classifySelector = json['tableSelector'] ?? 'table';
      if (classifySelector is! String ||
          classifySelector.isEmpty ||
          classifySelector.length > 128) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'table_classify.tableSelector 须为 1..128 字符',
        );
      }
      final classifyTableIndex = json['tableIndex'] ?? 0;
      if (classifyTableIndex is! int ||
          classifyTableIndex < 0 ||
          classifyTableIndex > 20) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'table_classify.tableIndex 须为 0..20 的整数',
        );
      }
      final classifyAll = json['all'] ?? false;
      if (classifyAll is! bool) {
        throw const PluginFailure('FLOW_INVALID', 'table_classify.all 须为布尔值');
      }
      final classifyAllowEmpty = json['allowEmpty'] ?? false;
      if (classifyAllowEmpty is! bool) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'table_classify.allowEmpty 须为布尔值',
        );
      }
      return _TableClassifyStep(
        id,
        _variableName(json, 'input', 'table_classify'),
        classifySelector,
        _variableName(json, 'saveAs', 'table_classify'),
        tableIndex: classifyTableIndex,
        all: classifyAll,
        allowEmpty: classifyAllowEmpty,
      );
    case 'parse_timetable_table':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'tableSelector',
        'tableIndex',
        'semesterId',
        'cellBlockSelector',
        'allowEmpty',
        'saveAs',
      }, 'parse_timetable_table');
      final timetableSelector = json['tableSelector'] ?? 'table';
      if (timetableSelector is! String ||
          timetableSelector.isEmpty ||
          timetableSelector.length > 128) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'parse_timetable_table.tableSelector 须为 1..128 字符',
        );
      }
      final timetableTableIndex = json['tableIndex'] ?? 0;
      if (timetableTableIndex is! int ||
          timetableTableIndex < 0 ||
          timetableTableIndex > 20) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'parse_timetable_table.tableIndex 须为 0..20 的整数',
        );
      }
      String timetableSemester = '';
      if (json['semesterId'] != null) {
        final rawSemester = json['semesterId'];
        if (rawSemester is! String || rawSemester.length > 128) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'parse_timetable_table.semesterId 须为不超过 128 字符的文本',
          );
        }
        timetableSemester = rawSemester;
      }
      final timetableAllowEmpty = json['allowEmpty'] ?? false;
      if (timetableAllowEmpty is! bool) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'parse_timetable_table.allowEmpty 须为布尔值',
        );
      }
      final timetableBlockSelector = json['cellBlockSelector'];
      if (timetableBlockSelector != null &&
          (timetableBlockSelector is! String ||
              timetableBlockSelector.isEmpty ||
              timetableBlockSelector.length > 128)) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'parse_timetable_table.cellBlockSelector 须为 1..128 字符',
        );
      }
      return _ParseTimetableTableStep(
        id,
        _variableName(json, 'input', 'parse_timetable_table'),
        timetableSelector,
        _variableName(json, 'saveAs', 'parse_timetable_table'),
        tableIndex: timetableTableIndex,
        semesterId: timetableSemester,
        allowEmpty: timetableAllowEmpty,
        cellBlockSelector: timetableBlockSelector as String?,
      );
    case 'parse_timetable_tables':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'tableSelector',
        'headerRows',
        'semesterId',
        'cellBlockSelector',
        'allowEmpty',
        'saveAs',
      }, 'parse_timetable_tables');
      final scanSelector = json['tableSelector'] ?? 'table';
      if (scanSelector is! String ||
          scanSelector.isEmpty ||
          scanSelector.length > 128) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'parse_timetable_tables.tableSelector 须为 1..128 字符',
        );
      }
      final scanHeaderRows = json['headerRows'] ?? kGenericTableHeadScanRows;
      if (scanHeaderRows is! int ||
          scanHeaderRows < 1 ||
          scanHeaderRows > kGenericTableHeadScanRows) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'parse_timetable_tables.headerRows 须为 1..5 的整数',
        );
      }
      String scanSemester = '';
      if (json['semesterId'] != null) {
        final rawScanSemester = json['semesterId'];
        if (rawScanSemester is! String || rawScanSemester.length > 128) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'parse_timetable_tables.semesterId 须为不超过 128 字符的文本',
          );
        }
        scanSemester = rawScanSemester;
      }
      final scanAllowEmpty = json['allowEmpty'] ?? false;
      if (scanAllowEmpty is! bool) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'parse_timetable_tables.allowEmpty 须为布尔值',
        );
      }
      final scanBlockSelector = json['cellBlockSelector'];
      if (scanBlockSelector != null &&
          (scanBlockSelector is! String ||
              scanBlockSelector.isEmpty ||
              scanBlockSelector.length > 128)) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'parse_timetable_tables.cellBlockSelector 须为 1..128 字符',
        );
      }
      return _ParseTimetableTablesStep(
        id,
        _variableName(json, 'input', 'parse_timetable_tables'),
        scanSelector,
        _variableName(json, 'saveAs', 'parse_timetable_tables'),
        headerRows: scanHeaderRows,
        semesterId: scanSemester,
        allowEmpty: scanAllowEmpty,
        cellBlockSelector: scanBlockSelector as String?,
      );
    case 'parse_timetable_rows':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'semesterId',
        'allowEmpty',
        'saveAs',
      }, 'parse_timetable_rows');
      String rowsSemester = '';
      if (json['semesterId'] != null) {
        final rawRowsSemester = json['semesterId'];
        if (rawRowsSemester is! String || rawRowsSemester.length > 128) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'parse_timetable_rows.semesterId 须为不超过 128 字符的文本',
          );
        }
        rowsSemester = rawRowsSemester;
      }
      final rowsAllowEmpty = json['allowEmpty'] ?? false;
      if (rowsAllowEmpty is! bool) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'parse_timetable_rows.allowEmpty 须为布尔值',
        );
      }
      return _ParseTimetableRowsStep(
        id,
        _variableName(json, 'input', 'parse_timetable_rows'),
        _variableName(json, 'saveAs', 'parse_timetable_rows'),
        semesterId: rowsSemester,
        allowEmpty: rowsAllowEmpty,
      );
    case 'scan_generic_page':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'tableSelector',
        'semesterId',
        'cellBlockSelector',
        'saveAs',
      }, 'scan_generic_page');
      final scanSelector = json['tableSelector'] ?? 'table';
      if (scanSelector is! String ||
          scanSelector.isEmpty ||
          scanSelector.length > 128) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'scan_generic_page.tableSelector 须为 1..128 字符',
        );
      }
      String scanSemester = '';
      if (json['semesterId'] != null) {
        final rawSemester = json['semesterId'];
        if (rawSemester is! String || rawSemester.length > 128) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'scan_generic_page.semesterId 须为不超过 128 字符的文本',
          );
        }
        scanSemester = rawSemester;
      }
      final blockSelector = json['cellBlockSelector'];
      if (blockSelector != null &&
          (blockSelector is! String ||
              blockSelector.isEmpty ||
              blockSelector.length > 128)) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'scan_generic_page.cellBlockSelector 须为 1..128 字符',
        );
      }
      return _ScanGenericPageStep(
        id,
        _variableName(json, 'input', 'scan_generic_page'),
        _variableName(json, 'saveAs', 'scan_generic_page'),
        tableSelector: scanSelector,
        semesterId: scanSemester,
        cellBlockSelector: blockSelector as String?,
      );
    case 'text_sections':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'headingTitles',
        'summaryAnchor',
        'shortHeadingMaxChars',
        'fallbackHeadingMaxChars',
        'summaryMinChars',
        'summaryMaxChars',
        'saveAs',
      }, 'text_sections');
      final headingTitles = _stringList(
        json['headingTitles'],
        'text_sections.headingTitles',
        maxItems: kTextSectionsMaxHeadingTitles,
        maxLength: kTextSectionsMaxHeadingTitleChars,
      );
      String summaryAnchor = '';
      if (json['summaryAnchor'] != null) {
        final rawAnchor = json['summaryAnchor'];
        if (rawAnchor is! String ||
            rawAnchor.isEmpty ||
            rawAnchor.length > kTextSectionsMaxAnchorChars) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'text_sections.summaryAnchor 须为 1..$kTextSectionsMaxAnchorChars '
                '字符文本',
          );
        }
        summaryAnchor = rawAnchor;
      }
      final shortHeadingMaxChars = _textSectionsThreshold(
        json['shortHeadingMaxChars'],
        'shortHeadingMaxChars',
        kTextSectionsDefaultShortHeadingChars,
        kTextSectionsMaxShortHeadingChars,
      );
      final fallbackHeadingMaxChars = _textSectionsThreshold(
        json['fallbackHeadingMaxChars'],
        'fallbackHeadingMaxChars',
        kTextSectionsDefaultFallbackHeadingChars,
        kTextSectionsMaxFallbackHeadingChars,
      );
      final summaryMinChars = _textSectionsThreshold(
        json['summaryMinChars'],
        'summaryMinChars',
        kTextSectionsDefaultSummaryMinChars,
        kTextSectionsMaxSummaryChars,
      );
      final summaryMaxChars = _textSectionsThreshold(
        json['summaryMaxChars'],
        'summaryMaxChars',
        kTextSectionsDefaultSummaryMaxChars,
        kTextSectionsMaxSummaryChars,
      );
      if (summaryMaxChars < summaryMinChars) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'text_sections.summaryMaxChars 须不小于 summaryMinChars',
        );
      }
      return _TextSectionsStep(
        id,
        _variableName(json, 'input', 'text_sections'),
        _variableName(json, 'saveAs', 'text_sections'),
        headingTitles: headingTitles,
        summaryAnchor: summaryAnchor,
        shortHeadingMaxChars: shortHeadingMaxChars,
        fallbackHeadingMaxChars: fallbackHeadingMaxChars,
        summaryMinChars: summaryMinChars,
        summaryMaxChars: summaryMaxChars,
      );
    case 'parse_html_records':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'itemSelector',
        'fields',
        'allowEmpty',
        'saveAs',
      }, 'parse_html_records');
      final itemSelectors = _selectorList(
        json['itemSelector'],
        'parse_html_records.itemSelector',
      );
      final rawAllowEmpty = json['allowEmpty'] ?? true;
      if (rawAllowEmpty is! bool) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'parse_html_records.allowEmpty 须为布尔值',
        );
      }
      final rawFields = json['fields'];
      if (rawFields is! Map || rawFields.isEmpty || rawFields.length > 32) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'parse_html_records.fields 须为 1..32 项对象',
        );
      }
      final fields = <String, _HtmlRecordFieldSpec>{};
      for (final entry in rawFields.entries) {
        final key = entry.key.toString();
        if (!RegExp(r'^[a-zA-Z][a-zA-Z0-9_.-]{0,63}$').hasMatch(key) ||
            entry.value is! Map) {
          throw const PluginFailure('FLOW_INVALID', 'parse_html_records 字段无效');
        }
        final spec = _requireObject(entry.value, 'parse_html_records.field');
        _flowKeys(spec, const {
          'selectors',
          'attributes',
          'textFallback',
          'regex',
          'group',
          'optional',
          'default',
        }, 'parse_html_records.field');
        final selectors = _selectorList(
          spec['selectors'],
          'parse_html_records.field.selectors',
        );
        final attributes = _attributeList(
          spec['attributes'],
          'parse_html_records.field.attributes',
        );
        final rawTextFallback = spec['textFallback'] ?? true;
        if (rawTextFallback is! bool) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'parse_html_records.field.textFallback 须为布尔值',
          );
        }
        final rawOptional = spec['optional'] ?? false;
        if (rawOptional is! bool) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'parse_html_records.field.optional 须为布尔值',
          );
        }
        String? regex;
        if (spec['regex'] != null) {
          final rawRegex = spec['regex'];
          if (rawRegex is! String ||
              rawRegex.isEmpty ||
              rawRegex.length > 256) {
            throw const PluginFailure(
              'FLOW_INVALID',
              'parse_html_records.field.regex 无效',
            );
          }
          try {
            RegExp(rawRegex);
          } on FormatException {
            throw const PluginFailure(
              'FLOW_INVALID',
              'parse_html_records.field.regex 无效',
            );
          }
          regex = rawRegex;
        }
        final rawGroup = spec['group'] ?? 0;
        if (rawGroup is! int || rawGroup < 0 || rawGroup > 9) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'parse_html_records.field.group 须为 0..9',
          );
        }
        final hasDefault = spec.containsKey('default');
        final defaultValue = spec['default'];
        if (hasDefault && (defaultValue is Map || defaultValue is List)) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'parse_html_records.field.default 须为标量或 null',
          );
        }
        fields[key] = _HtmlRecordFieldSpec(
          selectors: selectors,
          attributes: attributes,
          textFallback: rawTextFallback,
          regex: regex,
          group: rawGroup,
          optional: rawOptional,
          hasDefault: hasDefault,
          defaultValue: defaultValue,
        );
      }
      return _ParseHtmlRecordsStep(
        id,
        _variableName(json, 'input', 'parse_html_records'),
        itemSelectors,
        Map.unmodifiable(fields),
        rawAllowEmpty,
        _variableName(json, 'saveAs', 'parse_html_records'),
      );
    case 'append_list':
      _flowKeys(json, const {
        'id',
        'op',
        'inputs',
        'saveAs',
        'uniqueBy',
      }, 'append_list');
      final rawInputs = json['inputs'];
      if (rawInputs is! List || rawInputs.isEmpty || rawInputs.length > 16) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'append_list.inputs 须为 1..16 项数组',
        );
      }
      final inputs = <String>[];
      for (final raw in rawInputs) {
        if (raw is! String || !RegExp(r'^[a-z][a-zA-Z0-9]*$').hasMatch(raw)) {
          throw const PluginFailure('FLOW_INVALID', 'append_list.inputs 变量名无效');
        }
        inputs.add(raw);
      }
      String? uniqueBy;
      if (json['uniqueBy'] != null) {
        final rawUniqueBy = json['uniqueBy'];
        if (rawUniqueBy is! String ||
            !RegExp(r'^[a-zA-Z][a-zA-Z0-9_.-]{0,63}$').hasMatch(rawUniqueBy)) {
          throw const PluginFailure('FLOW_INVALID', 'append_list.uniqueBy 无效');
        }
        uniqueBy = rawUniqueBy;
      }
      return _AppendListStep(
        id,
        List.unmodifiable(inputs),
        _variableName(json, 'saveAs', 'append_list'),
        uniqueBy: uniqueBy,
      );
    case 'extract_links':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'baseUrl',
        'selector',
        'sources',
        'labelFields',
        'includeTextAny',
        'matchAny',
        'labelPattern',
        'excludeTextAny',
        'excludeUrlContains',
        'unwrapQueryParam',
        'pdfSignalsOnly',
        'pdfSignal',
        'excludeExtensions',
        'downloadMarkers',
        'majorFilter',
        'max',
        'saveAs',
      }, 'extract_links');
      final baseUrl = _str(json, 'baseUrl');
      if (baseUrl.length > 2048) {
        throw const PluginFailure('FLOW_INVALID', 'extract_links.baseUrl 过长');
      }
      _validateTemplateString(baseUrl, 'extract_links.baseUrl');
      final sources = _tokenList(
        json['sources'],
        'extract_links.sources',
        allowed: _linkSourceSelectors.keys,
        maxItems: _linkSourceSelectors.length,
      );
      String? selector;
      final rawSelector = json['selector'];
      if (rawSelector != null) {
        if (sources.isNotEmpty) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'extract_links.selector 与 sources 只能声明一个',
          );
        }
        if (rawSelector is! String ||
            rawSelector.isEmpty ||
            rawSelector.length > 128) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'extract_links.selector 无效',
          );
        }
        selector = rawSelector;
      }
      final labelFields = json['labelFields'] == null
          ? const ['text']
          : _tokenList(
              json['labelFields'],
              'extract_links.labelFields',
              allowed: _linkLabelFields,
              maxItems: _linkLabelFields.length,
            );
      final includeTextAny = _stringList(
        json['includeTextAny'],
        'extract_links.includeTextAny',
        maxItems: 16,
        maxLength: 32,
      );
      final matchAny = _stringList(
        json['matchAny'],
        'extract_links.matchAny',
        maxItems: 16,
        maxLength: 32,
      );
      RegExp? labelPattern;
      if (json['labelPattern'] != null) {
        final rawPattern = json['labelPattern'];
        if (rawPattern is! String ||
            rawPattern.isEmpty ||
            rawPattern.length > 256) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'extract_links.labelPattern 无效',
          );
        }
        try {
          labelPattern = RegExp(rawPattern);
        } catch (_) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'extract_links.labelPattern 不是合法正则',
          );
        }
      }
      final excludeTextAny = _stringList(
        json['excludeTextAny'],
        'extract_links.excludeTextAny',
        maxItems: 16,
        maxLength: 32,
      );
      final excludeUrlContains = _stringList(
        json['excludeUrlContains'],
        'extract_links.excludeUrlContains',
        maxItems: 16,
        maxLength: 64,
      );
      final max = json['max'] ?? 8;
      if (max is! int || max < 1 || max > 16) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'extract_links.max 须为 1..16 的整数',
        );
      }
      String? unwrapQueryParam;
      if (json['unwrapQueryParam'] != null) {
        final rawParam = json['unwrapQueryParam'];
        if (rawParam is! String ||
            !RegExp(r'^[a-zA-Z][a-zA-Z0-9_.-]{0,32}$').hasMatch(rawParam)) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'extract_links.unwrapQueryParam 无效',
          );
        }
        unwrapQueryParam = rawParam;
      }
      final rawPdfSignal = json['pdfSignal'];
      final rawPdfSignalsOnly = json['pdfSignalsOnly'];
      if (rawPdfSignal != null && rawPdfSignalsOnly != null) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'extract_links.pdfSignal 与 pdfSignalsOnly 只能声明一个',
        );
      }
      var pdfSignal = 'off';
      if (rawPdfSignal != null) {
        if (rawPdfSignal is! String ||
            !_linkPdfSignalModes.contains(rawPdfSignal)) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'extract_links.pdfSignal 仅支持 off/require/requireOrDownload/exclude',
          );
        }
        pdfSignal = rawPdfSignal;
      } else if (rawPdfSignalsOnly != null) {
        if (rawPdfSignalsOnly is! bool) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'extract_links.pdfSignalsOnly 须为布尔值',
          );
        }
        pdfSignal = rawPdfSignalsOnly ? 'require' : 'off';
      }
      return _ExtractLinksStep(
        id,
        input: _variableName(json, 'input', 'extract_links'),
        baseUrl: baseUrl,
        selector: selector,
        sources: sources,
        labelFields: labelFields,
        includeTextAny: includeTextAny,
        matchAny: matchAny,
        labelPattern: labelPattern,
        excludeTextAny: excludeTextAny,
        excludeUrlContains: excludeUrlContains,
        max: max,
        unwrapQueryParam: unwrapQueryParam,
        pdfSignal: pdfSignal,
        excludeExtensions: _extensionList(
          json['excludeExtensions'],
          'extract_links.excludeExtensions',
        ),
        downloadMarkers: _stringList(
          json['downloadMarkers'],
          'extract_links.downloadMarkers',
          maxItems: 16,
          maxLength: 16,
        ),
        majorFilter: _majorFilterSpec(json['majorFilter']),
        saveAs: _variableName(json, 'saveAs', 'extract_links'),
      );
    case 'fetch_urls':
      _flowKeys(json, const {
        'id',
        'op',
        'input',
        'headers',
        'responseType',
        'max',
        'saveAs',
      }, 'fetch_urls');
      final responseType = _str(json, 'responseType');
      if (!const {'html', 'text'}.contains(responseType)) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'fetch_urls.responseType 仅支持 html/text',
        );
      }
      final max = json['max'] ?? 8;
      if (max is! int || max < 1 || max > 16) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'fetch_urls.max 须为 1..16 的整数',
        );
      }
      return _FetchUrlsStep(
        id,
        _variableName(json, 'input', 'fetch_urls'),
        _parseHeaders(json['headers'], 'fetch_urls.headers'),
        responseType,
        max,
        _variableName(json, 'saveAs', 'fetch_urls'),
      );
    case 'http_pages':
      _flowKeys(json, const {
        'id',
        'op',
        'firstUrl',
        'nextUrlTemplate',
        'pageStart',
        'maxPages',
        'totalPattern',
        'totalFallbackPattern',
        'stopIfContainsAny',
        'headers',
        'responseType',
        'savePagesAs',
        'saveHtmlAs',
        'saveCountAs',
      }, 'http_pages');
      final firstUrl = _str(json, 'firstUrl');
      if (firstUrl.length > 2048) {
        throw const PluginFailure('FLOW_INVALID', 'http_pages.firstUrl 过长');
      }
      _validateTemplateString(firstUrl, 'http_pages.firstUrl');
      final rawNext = json['nextUrlTemplate'];
      String? nextUrlTemplate;
      if (rawNext != null) {
        if (rawNext is! String || rawNext.isEmpty || rawNext.length > 2048) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'http_pages.nextUrlTemplate 无效',
          );
        }
        _validateTemplateString(rawNext, 'http_pages.nextUrlTemplate');
        nextUrlTemplate = rawNext;
      }
      final pageStart = json['pageStart'] ?? 2;
      if (pageStart is! int || pageStart < 2 || pageStart > 20) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'http_pages.pageStart 须为 2..20 的整数',
        );
      }
      final maxPages = json['maxPages'] ?? 1;
      if (maxPages is! int || maxPages < 1 || maxPages > 20) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'http_pages.maxPages 须为 1..20 的整数',
        );
      }
      if (maxPages > 1 && nextUrlTemplate == null) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'http_pages.maxPages>1 时须提供 nextUrlTemplate',
        );
      }
      String? totalPattern;
      final rawTotalPattern = json['totalPattern'];
      if (rawTotalPattern != null) {
        if (rawTotalPattern is! String ||
            rawTotalPattern.isEmpty ||
            rawTotalPattern.length > 256) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'http_pages.totalPattern 无效',
          );
        }
        try {
          RegExp(rawTotalPattern);
        } on FormatException {
          throw const PluginFailure(
            'FLOW_INVALID',
            'http_pages.totalPattern 正则无效',
          );
        }
        totalPattern = rawTotalPattern;
      }
      // 末页兜底正则：缺省用内置的 `page.pageNum=(\d+)`；显式传空字符串关闭兜底。
      String? totalFallbackPattern = kHttpPagesDefaultTotalFallbackPattern;
      final rawFallbackPattern = json['totalFallbackPattern'];
      if (rawFallbackPattern is String && rawFallbackPattern.isEmpty) {
        totalFallbackPattern = null;
      } else if (rawFallbackPattern != null) {
        if (rawFallbackPattern is! String || rawFallbackPattern.length > 256) {
          throw const PluginFailure(
            'FLOW_INVALID',
            'http_pages.totalFallbackPattern 无效',
          );
        }
        try {
          RegExp(rawFallbackPattern);
        } on FormatException {
          throw const PluginFailure(
            'FLOW_INVALID',
            'http_pages.totalFallbackPattern 正则无效',
          );
        }
        totalFallbackPattern = rawFallbackPattern;
      }
      final stopIfContainsAny = _stringList(
        json['stopIfContainsAny'],
        'http_pages.stopIfContainsAny',
        maxItems: 8,
        maxLength: 64,
      );
      final responseType = _str(json, 'responseType');
      if (!const {'html', 'text'}.contains(responseType)) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'http_pages.responseType 仅支持 html/text',
        );
      }
      String? savePagesAs;
      String? saveHtmlAs;
      String? saveCountAs;
      if (json['savePagesAs'] != null) {
        savePagesAs = _variableName(json, 'savePagesAs', 'http_pages');
      }
      if (json['saveHtmlAs'] != null) {
        saveHtmlAs = _variableName(json, 'saveHtmlAs', 'http_pages');
      }
      if (json['saveCountAs'] != null) {
        saveCountAs = _variableName(json, 'saveCountAs', 'http_pages');
      }
      if (savePagesAs == null && saveHtmlAs == null) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'http_pages 须至少提供 savePagesAs 或 saveHtmlAs',
        );
      }
      return _HttpPagesStep(
        id,
        firstUrl,
        nextUrlTemplate,
        pageStart,
        maxPages,
        totalPattern,
        totalFallbackPattern,
        stopIfContainsAny,
        _parseHeaders(json['headers'], 'http_pages.headers'),
        responseType,
        savePagesAs: savePagesAs,
        saveHtmlAs: saveHtmlAs,
        saveCountAs: saveCountAs,
      );
  }
  throw PluginFailure('FLOW_UNKNOWN_OP', '未知操作码：$op');
}

/// 解析 `request.candidates`：同一个请求的多个变体，按声明顺序尝试。
///
/// 每项必须自带目标（`url` 或 `urlVar`）；`method`/`headers`/`json`/`form` 缺省
/// 沿用父级同名声明，`headers` 按同名键覆盖。上限 8 项：候选链是「几个已知
/// 接口变体挨个试」，不是把请求重试做成无边界扫描。
List<_RequestCandidate> _parseRequestCandidates(
  Map<String, Object?> json,
  String method,
) {
  final raw = json['candidates'];
  if (raw == null) return const [];
  if (raw is! List || raw.isEmpty || raw.length > kFlowRequestCandidatesLimit) {
    throw const PluginFailure(
      'FLOW_INVALID',
      'request.candidates 须为 1..$kFlowRequestCandidatesLimit 项数组',
    );
  }
  final parentHasBody = json['json'] != null || json['form'] != null;
  final out = <_RequestCandidate>[];
  for (final item in raw) {
    final candidate = _requireObject(item, 'request.candidates');
    _flowKeys(candidate, const {
      'url',
      'urlVar',
      'method',
      'headers',
      'json',
      'form',
    }, 'request.candidates');
    final hasUrl = candidate['url'] != null;
    final hasUrlVar = candidate['urlVar'] != null;
    if (hasUrl == hasUrlVar) {
      throw const PluginFailure(
        'FLOW_INVALID',
        'request.candidates 单项须且只能提供 url 或 urlVar 之一',
      );
    }
    final url = hasUrl ? _str(candidate, 'url') : null;
    if (url != null) {
      if (url.length > 2048) {
        throw const PluginFailure('FLOW_INVALID', 'request.candidates.url 过长');
      }
      _validateTemplateString(url, 'request.candidates.url');
    }
    final urlVar = hasUrlVar
        ? _variableName(candidate, 'urlVar', 'request.candidates')
        : null;
    final rawMethod = candidate['method'];
    String? candidateMethod;
    if (rawMethod != null) {
      if (rawMethod is! String || !const {'GET', 'POST'}.contains(rawMethod)) {
        throw const PluginFailure(
          'FLOW_INVALID',
          'request.candidates.method 仅支持 GET/POST',
        );
      }
      candidateMethod = rawMethod;
    }
    final effectiveMethod = candidateMethod ?? method;
    final rawJson = candidate['json'];
    final rawForm = candidate['form'];
    if (rawJson != null && rawForm != null) {
      throw const PluginFailure('FLOW_INVALID', 'json 与 form 只能选择一个');
    }
    final body = rawJson == null
        ? null
        : _requireObject(rawJson, 'request.candidates.json');
    if (body != null) {
      _validateTemplateValue(body, 'request.candidates.json');
    }
    final form = <String, String>{};
    if (rawForm != null) {
      if (rawForm is! Map || rawForm.isEmpty || rawForm.length > 64) {
        throw const PluginFailure('FLOW_INVALID', 'request.form 须为 1..64 项对象');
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
    if (effectiveMethod == 'GET' && (rawJson != null || rawForm != null)) {
      throw const PluginFailure('FLOW_INVALID', 'GET 请求不接受请求体');
    }
    if (effectiveMethod == 'POST' &&
        rawJson == null &&
        rawForm == null &&
        !parentHasBody) {
      throw const PluginFailure('FLOW_INVALID', 'POST 请求须提供 json 或 form');
    }
    out.add(
      _RequestCandidate(
        method: candidateMethod,
        url: url,
        urlVar: urlVar,
        headers: _parseHeaders(candidate['headers'], 'request.headers'),
        body: body,
        formBody: form.isEmpty ? null : form,
      ),
    );
  }
  return List.unmodifiable(out);
}

/// 收集一个步骤及其 `repeat` 迭代体里的全部步骤 id，重复即视为流程写错。
///
/// 嵌套步骤的 id 与顶层步骤共用同一个命名空间：轨迹、错误信息与进度回调都
/// 按 id 定位，允许重名会让「到底哪一步失败了」不可诊断。
void _collectFlowStepIds(_FlowStep step, Set<String> into) {
  if (!into.add(step.id)) {
    throw const PluginFailure('FLOW_INVALID', '流程内步骤 id 重复');
  }
  if (step is _RepeatStep) {
    for (final child in step.body) {
      _collectFlowStepIds(child, into);
    }
  }
}
