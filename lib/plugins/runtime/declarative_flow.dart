/// P1 外部声明式流程解释器。
///
/// 只实现版本化操作码；插件提供的任意脚本、表达式或函数没有执行入口。
/// 输入变量与原始响应只存在解释器私有状态，不进入公开结果或轨迹。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

import 'academic_terms.dart';
import 'flow_crypto.dart';
import 'calendar_metrics.dart';
import 'credit_metrics.dart';
import 'date_calc.dart';
import 'degree_metrics.dart';
import 'exam_metrics.dart';
import 'grade_metrics.dart';
import 'generic_page_scan.dart';
import 'generic_tables.dart';
import 'host_broker.dart';
import 'pdf_text.dart';
import '../contracts/plugin_manifest.dart';
import 'random_string.dart';
import 'row_metrics.dart';
import 'table_grid.dart';
import 'text_sections.dart';

part 'declarative_flow_steps.dart';
part 'declarative_flow_helpers.dart';
part 'declarative_flow_parse_part.dart';

const Set<String> kFlowOperationsV1 = {'prompt', 'request', 'parse_table'};
const Set<String> kFlowOperationsV2 = {
  'prompt',
  'repeat',
  'request',
  'extract',
  'crypto',
  'assert',
  'emit',
  'captcha',
  'map_records',
  'default_var',
  'parse_json',
  'set',
  'parse_table',
  'parse_tables',
  'parse_table_grid',
  'parse_table_index',
  'parse_html_records',
  'append_list',
  'extract_links',
  'fetch_urls',
  'http_pages',
  'storage_read',
  'storage_write',
  'storage_remove',
  'map_value',
  'session_activate',
  'session_logout',
  'session_renew_captcha',
  'gpa_projection',
  'grade_stats',
  'grade_analysis',
  'credit_summary',
  'exam_overview',
  'filter_list',
  'count_list',
  'calendar_add_event',
  'calendar_update_event',
  'calendar_remove_event',
  'match_requirements',
  'semester_overview',
  'holiday_overview',
  'date_math',
  'date_calc',
  'sort_list',
  'fallback_value',
  'pdf_text',
  'match_records',
  'plan_lookup',
  'degree_match',
  'degree_progress',
  'limit_list',
  'group_rows',
  'group_courses',
  'format_number',
  'table_classify',
  'parse_timetable_table',
  'parse_timetable_tables',
  'parse_timetable_rows',
  'scan_generic_page',
  'random_string',
  'semester_terms',
  'calendar_terms',
  'text_sections',
  'normalize_text',
};

/// `pdf_text(onFail: continue)` 允许降级的失败码。
///
/// 只收「这份附件的内容不可用」三类：没有文本层（扫描版）、PDF 解析失败
/// （加密或损坏）、拿到的字节不是有效 PDF（常见于下回来了 HTML 错误页）。
/// 引擎不可用、体积/次数预算与流程写错仍然中断本轮——那些是部署或制品自身
/// 的问题，降级只会把故障藏起来。
const Set<String> kPdfTextContinuableCodes = {
  'PDF_TEXT_EMPTY',
  'PDF_PARSE_FAILED',
  'PDF_INPUT_INVALID',
};

/// `parse_table(onFail: continue)` 允许降级的失败码。
///
/// 口径与 `parse_tables` / `parse_table_grid` 的 `allowEmpty` 一致：没找到目标表、
/// 表头列对不上、空表或列数不足都属于「这页不是我们要的表格」。
const Set<String> kParseTableContinuableCodes = {
  'PARSER_TABLE_NOT_FOUND',
  'PARSER_COLUMNS_MISSING',
  'PARSER_TABLE_INVALID',
};

/// 降级失败写进插件变量的形状：只给错误码与可展示文案，不含宿主内部细节。
Map<String, Object?> _flowFailureJson(PluginFailure failure) => {
  'code': failure.code,
  'message': failure.message,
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

class _ScanGenericPageStep extends _FlowStep {
  const _ScanGenericPageStep(
    super.id,
    this.input,
    this.saveAs, {
    this.tableSelector = 'table',
    this.semesterId = '',
    this.cellBlockSelector,
  });

  final String input;
  final String saveAs;
  final String tableSelector;
  final String semesterId;
  final String? cellBlockSelector;
}

class _TextSectionsStep extends _FlowStep {
  const _TextSectionsStep(
    super.id,
    this.input,
    this.saveAs, {
    this.headingTitles = const [],
    this.summaryAnchor = '',
    this.shortHeadingMaxChars = kTextSectionsDefaultShortHeadingChars,
    this.fallbackHeadingMaxChars = kTextSectionsDefaultFallbackHeadingChars,
    this.summaryMinChars = kTextSectionsDefaultSummaryMinChars,
    this.summaryMaxChars = kTextSectionsDefaultSummaryMaxChars,
  });

  final String input;
  final String saveAs;
  final List<String> headingTitles;
  final String summaryAnchor;
  final int shortHeadingMaxChars;
  final int fallbackHeadingMaxChars;
  final int summaryMinChars;
  final int summaryMaxChars;
}

class FlowResult {
  const FlowResult({required this.outputs});

  /// 值允许为 null：`credit_summary` 在无培养方案要求时故意输出 null（ratio /
  /// missingCredits），语义是「没有这个值」而不是「流程写错」。
  final Map<String, Object?> outputs;
}

/// 宿主观察流程步骤进度；只暴露步骤位置与插件声明的步骤 id。
typedef FlowStepObserver =
    FutureOr<void> Function(int completed, int total, String stepId);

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
      _collectFlowStepIds(parsed, ids);
      steps.add(parsed);
    }
    return DeclarativeFlow._(flowId, schemaVersion, List.unmodifiable(steps));
  }

  static _FlowStep _parseStep(Object? raw, int version, {int depth = 0}) =>
      _parseFlowStep(raw, version, depth: depth);

  Future<FlowResult> run({
    required HostBroker broker,
    required String pluginId,
    required PromptHandler prompts,
    CaptchaHandler? captcha,
    int maxRequests = 16,
    int maxPdfTexts = 2,
    Map<String, Object?>? initialVars,
    FlowStepObserver? onStep,
  }) async {
    final vars = <String, Object?>{...?initialVars};
    final outputs = <String, Object?>{};
    var requests = 0;
    var pdfTexts = 0;
    Future<TransportResponse> sendRequest({
      required String method,
      required Uri url,
      Map<String, Object?>? jsonBody,
      Map<String, String>? formBody,
      Map<String, String> headers = const {},
      String redirectMethodPolicy = 'browser',
      int? maxBytes,
      bool followRedirects = true,
    }) {
      requests++;
      if (requests > maxRequests) {
        throw const PluginFailure('FLOW_BUDGET_EXCEEDED', '请求次数超过本轮上限');
      }
      return broker.request(
        pluginId: pluginId,
        capability: PluginCapability.networkRequest,
        method: method,
        url: url,
        jsonBody: jsonBody,
        formBody: formBody,
        headers: headers,
        redirectMethodPolicy: redirectMethodPolicy,
        maxBytes: maxBytes,
        followRedirects: followRedirects,
      );
    }

    Future<void> observe(int completed, int total, String stepId) async {
      final observer = onStep;
      if (observer == null) return;
      try {
        await observer(completed, total, stepId);
      } catch (_) {
        // 进度观察失败不得影响同步本身。
      }
    }

    // 展开式执行：`repeat` 命中时把自己的迭代体插进 program，后面照常按普通
    // 步骤执行。这样循环体可以用任意既有操作，既有分发链一行都不用改。
    final program = List<_FlowStep>.of(_steps);
    for (var index = 0; index < program.length; index++) {
      final step = program[index];
      await observe(index, program.length, step.id);
      if (step is _BindIterationVarsStep) {
        vars.addAll(step.values);
      } else if (step is _RestoreIterationVarsStep) {
        for (final entry in step.saved.entries) {
          vars[entry.key] = entry.value;
        }
        for (final key in step.absent) {
          vars.remove(key);
        }
      } else if (step is _RepeatStep) {
        final iterations = <Object?>[];
        if (step.over != null) {
          if (!vars.containsKey(step.over!)) {
            throw PluginFailure(
              'FLOW_VARIABLE_MISSING',
              'repeat 列表变量 ${step.over} 不存在',
            );
          }
          final source = vars[step.over!];
          if (source is! List) {
            throw const PluginFailure(
              'FLOW_INPUT_INVALID',
              'repeat.over 须为数组变量',
            );
          }
          // 超过声明上限直接报错，不静默截断：「读到 40 个学年就悄悄跑 8 个」
          // 会让插件以为整轮同步是完整的。
          if (source.length > step.maxIterations) {
            throw PluginFailure(
              'FLOW_BUDGET_EXCEEDED',
              'repeat 迭代次数 ${source.length} 超过 maxIterations '
                  '${step.maxIterations}',
            );
          }
          iterations.addAll(source);
        } else {
          iterations.addAll(List<Object?>.filled(step.count!, null));
        }
        // 迭代变量在本次循环开始前的值：每轮结束都还原到这一份快照，因此
        // 嵌套循环各自看到自己的下标，循环体外的同名变量也不会被污染。
        final savedIterationVars = <String, Object?>{};
        final absentIterationVars = <String>[];
        for (final key in <String>[
          step.indexAs,
          if (step.over != null) step.itemAs,
        ]) {
          if (vars.containsKey(key)) {
            savedIterationVars[key] = vars[key];
          } else {
            absentIterationVars.add(key);
          }
        }
        final injected = <_FlowStep>[];
        for (var i = 0; i < iterations.length; i++) {
          injected.add(
            _BindIterationVarsStep('${step.id}Bind$i', {
              step.indexAs: i,
              if (step.over != null) step.itemAs: iterations[i],
            }),
          );
          injected.addAll(step.body);
          injected.add(
            _RestoreIterationVarsStep(
              '${step.id}Restore$i',
              Map.unmodifiable(savedIterationVars),
              List.unmodifiable(absentIterationVars),
            ),
          );
        }
        if (program.length + injected.length > kFlowProgramMaxSteps) {
          throw const PluginFailure(
            'FLOW_BUDGET_EXCEEDED',
            'repeat 展开后的步骤数超过上限 $kFlowProgramMaxSteps',
          );
        }
        program.insertAll(index + 1, injected);
        broker.record('repeat', {
          'step': step.id,
          'iterations': iterations.length,
        });
      } else if (step is _PromptStep) {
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
        // 条件触发：whenVar 为假时整步跳过、不发请求，只把 saveAs 写成空串，
        // 让后续模板仍能解析到该变量。
        final requestWhen = step.whenVar;
        if (requestWhen != null &&
            !_flowTruthyVar(vars, requestWhen, 'request.whenVar')) {
          vars[step.saveAs] = '';
          broker.record('request', {'step': step.id, 'skipped': true});
          continue;
        }
        // 候选链：按声明顺序逐个尝试，命中即停。单 URL 请求就是「只有一个候选」
        // 的特例，但它的成功判定仍是原有 2xx 语义（候选链另有更严的命中判定）。
        final attempts = _resolveRequestAttempts(step, vars, version);
        var hit = false;
        var hitIndex = -1;
        var lastUri = attempts.first.url;
        TransportResponse? lastResponse;
        for (var attempt = 0; attempt < attempts.length; attempt++) {
          final spec = attempts[attempt];
          lastUri = spec.url;
          final sent = await sendRequest(
            method: spec.method,
            url: spec.url,
            jsonBody: spec.body,
            formBody: spec.form,
            headers: spec.headers,
            redirectMethodPolicy: step.redirectMethodPolicy,
            maxBytes: step.maxBytes,
            followRedirects: step.followRedirects,
          );
          lastResponse = sent;
          broker.record('request', {
            'step': step.id,
            'status': sent.status,
            if (attempts.length > 1) 'candidate': attempt,
          });
          final ok2xx = sent.status >= 200 && sent.status < 300;
          if (step.candidates.isEmpty) {
            hit = ok2xx;
            if (ok2xx) hitIndex = 0;
            break;
          }
          // 候选链的命中判定比「非 2xx 即失败」更严：4xx/5xx 即使带了正文
          // （登录页、错误页）也不算命中，否则候选链会退化成「第一个有回包的
          // 地址胜出」，严格候选链就失去意义。
          if (ok2xx && sent.body.trim().isNotEmpty) {
            hit = true;
            hitIndex = attempt;
            break;
          }
        }
        final response = lastResponse!;
        if (!hit && step.onHttpError != 'continue') {
          throw PluginFailure(
            'FLOW_HTTP_STATUS',
            attempts.length > 1
                ? '步骤 ${step.id} 的 ${attempts.length} 个候选全部未命中'
                      '（末次状态 ${response.status}）'
                : '步骤 ${step.id} 返回状态 ${response.status}',
          );
        }
        // `onHttpError: continue`：非 2xx 也把响应体与状态写下去，交给后续步骤
        // （同步内弹码、登录页识别）自己判断要不要中断。
        vars[step.saveAs] = _requestBodyValue(
          step,
          response,
          version: version,
          lenient: !hit,
        );
        if (version == 2) {
          if (step.saveBodyAs != null) {
            vars[step.saveBodyAs!] = response.body;
          }
          if (step.saveStatusAs != null) {
            vars[step.saveStatusAs!] = response.status;
          }
          if (step.saveHeadersAs != null) {
            vars[step.saveHeadersAs!] = Map<String, String>.unmodifiable(
              response.headers,
            );
          }
          if (step.saveUrlAs != null) {
            vars[step.saveUrlAs!] = (response.finalUri ?? lastUri).toString();
          }
          if (step.saveIndexAs != null) {
            vars[step.saveIndexAs!] = hit ? hitIndex : -1;
          }
        }
      } else if (step is _MapRecordsStep) {
        Object? itemsSource;
        if (!vars.containsKey(step.input)) {
          if (step.itemsMissingAsEmpty) {
            itemsSource = const <Object?>[];
          } else {
            throw PluginFailure(
              'FLOW_VARIABLE_MISSING',
              'map_records 输入变量 ${step.input} 不存在',
            );
          }
        } else {
          itemsSource = vars[step.input];
          if (step.itemsPath != null) {
            try {
              itemsSource = _readJsonPath(itemsSource, step.itemsPath!);
            } on PluginFailure {
              if (!step.itemsMissingAsEmpty) rethrow;
              itemsSource = const <Object?>[];
            }
          }
          if (itemsSource == null && step.itemsMissingAsEmpty) {
            itemsSource = const <Object?>[];
          }
        }
        if (itemsSource is! List) {
          throw const PluginFailure('FLOW_MAP_INVALID', 'map_records 目标不是数组');
        }
        if (itemsSource.length > 5000) {
          throw const PluginFailure('FLOW_MAP_INVALID', 'map_records 行数超过上限');
        }
        final pathEntries = <MapEntry<String, _MapFieldSpec>>[];
        final valueEntries = <MapEntry<String, _MapFieldSpec>>[];
        for (final entry in step.fields.entries) {
          if (entry.value.valueTemplate == null) {
            pathEntries.add(entry);
          } else {
            valueEntries.add(entry);
          }
        }
        final rows = <Map<String, Object?>>[];
        for (final item in itemsSource) {
          if (item is! Map) {
            if (step.skipNonMapItems) continue;
            throw const PluginFailure('FLOW_MAP_INVALID', 'map_records 行须为对象');
          }
          final mapItem = item.map(
            (key, value) => MapEntry(key.toString(), value),
          );
          final row = <String, Object?>{};
          for (final entry in pathEntries) {
            Object? raw;
            try {
              raw = _readJsonPath(mapItem, entry.value.path!);
            } on PluginFailure {
              if (!entry.value.hasDefault) rethrow;
              raw = entry.value.defaultValue;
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
            // 上游算子（如 group_rows）会把缺失键压成空串。声明了默认值且字段
            // 需要类型转换时，空串按「值不可用」回退默认值；string/auto 保留
            // 空串本身，避免吞掉合法的空文本。
            if (raw is String &&
                raw.trim().isEmpty &&
                entry.value.hasDefault &&
                entry.value.type != 'string' &&
                entry.value.type != 'auto') {
              raw = entry.value.defaultValue;
            }
            raw = _applyMapTransforms(raw, entry.value, entry.key);
            row[entry.key] = _coerceMappedValue(
              raw,
              entry.value.type,
              entry.key,
            );
          }
          var remaining = valueEntries.toList();
          final maxPasses = remaining.length + 1;
          for (var pass = 0; pass < maxPasses && remaining.isNotEmpty; pass++) {
            var progress = false;
            final next = <MapEntry<String, _MapFieldSpec>>[];
            for (final entry in remaining) {
              final scope = <String, Object?>{...vars, ...row};
              if (_missingTemplateVars(
                entry.value.valueTemplate,
                scope,
              ).isNotEmpty) {
                next.add(entry);
                continue;
              }
              var raw = _resolveV2(entry.value.valueTemplate, scope);
              raw = _applyMapTransforms(raw, entry.value, entry.key);
              if (raw is String &&
                  raw.trim().isEmpty &&
                  entry.value.hasDefault &&
                  entry.value.defaultValue != null &&
                  (entry.value.type == 'int' || entry.value.type == 'double')) {
                raw = entry.value.defaultValue;
              }
              row[entry.key] = _coerceMappedValue(
                raw,
                entry.value.type,
                entry.key,
              );
              progress = true;
            }
            remaining = next;
            if (!progress) break;
          }
          if (remaining.isNotEmpty) {
            final entry = remaining.first;
            _resolveV2(entry.value.valueTemplate, {...vars, ...row});
            throw PluginFailure('FLOW_MAP_INVALID', '字段 ${entry.key} 模板依赖无法解析');
          }
          rows.add(row);
        }
        vars[step.saveAs] = rows;
        broker.record('map_records', {'step': step.id, 'rows': rows.length});
      } else if (step is _MatchRecordsStep) {
        if (!vars.containsKey(step.input)) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'match_records 输入变量 ${step.input} 不存在',
          );
        }
        final records = await _matchRecords(step, vars[step.input]);
        if (records.isEmpty && !step.allowEmpty) {
          throw const PluginFailure('FLOW_RECORDS_EMPTY', '文本中未匹配到任何记录');
        }
        vars[step.saveAs] = records;
        broker.record('match_records', {
          'step': step.id,
          'records': records.length,
        });
      } else if (step is _CaptchaStep) {
        // 条件触发：whenVar 为假时不读图、不弹窗，整步跳过并写空串占位，
        // 让后续请求模板仍能解析到该变量（空值即「本轮不需要验证码」）。
        final whenVar = step.whenVar;
        if (whenVar != null &&
            !_flowTruthyVar(vars, whenVar, 'captcha.whenVar')) {
          vars[step.saveAs] = '';
          broker.record('captcha', {'step': step.id, 'skipped': true});
          continue;
        }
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
      } else if (step is _GpaProjectionStep) {
        double readNum(String name) {
          final raw = vars[name];
          final value = raw is num
              ? raw.toDouble()
              : double.tryParse(raw?.toString() ?? '');
          if (value == null || value.isNaN || value.isInfinite) {
            throw PluginFailure('FLOW_INPUT_INVALID', '成绩试算变量 $name 不是数值');
          }
          return value;
        }

        final currentGpa = readNum(step.currentGpa);
        final currentCredits = readNum(step.currentCredits);
        final targetGpa = readNum(step.targetGpa);
        final projectedCredits = readNum(step.projectedCredits);
        final projectedScore = readNum(step.projectedScore);
        if (currentGpa < 0 ||
            currentGpa > 5 ||
            currentCredits < 0 ||
            targetGpa < 0 ||
            targetGpa > 5 ||
            projectedCredits <= 0 ||
            projectedScore < 0 ||
            projectedScore > 100) {
          throw const PluginFailure('FLOW_INPUT_INVALID', '成绩试算参数超出范围');
        }
        final points = currentGpa * currentCredits;
        final expectedGpa = projectedScore < 60
            ? 0.0
            : (projectedScore / 10 - 5).clamp(0.0, 5.0).toDouble();
        final projectedGpa =
            (points + expectedGpa * projectedCredits) /
            (currentCredits + projectedCredits);
        final required =
            (targetGpa * (currentCredits + projectedCredits) - points) /
            projectedCredits;
        final reachable = required <= 5;
        final requiredScore = !reachable
            ? null
            : required <= 0
            ? 0.0
            : required < 1
            ? 60.0
            : ((required + 5) * 10).clamp(0.0, 100.0).toDouble();
        vars[step.saveProjectedAs] = projectedGpa.toStringAsFixed(2);
        vars[step.saveRequiredAs] = requiredScore == null
            ? '不可达'
            : requiredScore.toStringAsFixed(1);
        vars[step.saveReachableAs] = reachable ? '可达' : '不可达';
      } else if (step is _GradeStatsStep) {
        final grades = _gradeRowsFrom(
          vars[step.input],
          step.input,
          'grade_stats',
        );
        final stats = computeGradeStats(grades);
        for (final entry in step.saves.entries) {
          vars[entry.value] = stats[entry.key]!;
        }
      } else if (step is _GradeAnalysisStep) {
        final grades = _gradeRowsFrom(
          vars[step.input],
          step.input,
          'grade_analysis',
        );
        final analysis = computeGradeAnalysis(grades);
        for (final entry in step.saves.entries) {
          vars[entry.value] = analysis[entry.key];
        }
      } else if (step is _CreditSummaryStep) {
        final courses = _gradeRowsFrom(
          vars[step.input],
          step.input,
          'credit_summary',
        );
        final summary = computeCreditSummary(courses);
        for (final entry in step.saves.entries) {
          final value = summary[entry.key];
          // null 也要写入：无培养方案要求时 ratio/missingCredits 就是 null，
          // 沿用上一次的值会让「这学期没有要求」显示成「上学期 65%」。
          vars[entry.value] = value;
        }
      } else if (step is _ExamOverviewStep) {
        final exams = _gradeRowsFrom(
          vars[step.examsInput],
          step.examsInput,
          'exam_overview',
        );
        final semesters = step.semestersInput == null
            ? const <Map<String, Object?>>[]
            : _gradeRowsFrom(
                vars[step.semestersInput],
                step.semestersInput!,
                'exam_overview',
              );
        DateTime? now;
        if (step.nowInput != null) {
          final rawNow = vars[step.nowInput];
          now = rawNow is DateTime
              ? rawNow
              : DateTime.tryParse(rawNow?.toString() ?? '');
          if (now == null) {
            throw const PluginFailure(
              'FLOW_INPUT_INVALID',
              'exam_overview now 变量须为 ISO 时间',
            );
          }
        }
        final overview = computeExamOverview(
          exams: exams,
          semesters: semesters,
          now: now,
          semesterScope: step.scopeInput == null
              ? ''
              : (vars[step.scopeInput] ?? '').toString(),
        );
        if (step.saveSemesterOptionsAs != null) {
          vars[step.saveSemesterOptionsAs!] = overview['semesterOptions']!;
        }
        if (step.saveSemesterScopeAs != null) {
          vars[step.saveSemesterScopeAs!] = overview['semesterScope']!;
        }
        final nextMap = overview['next'] as Map<String, Object?>?;
        final nextScalars = <String, Object>{
          'nextId': (nextMap?['id'] ?? '').toString(),
          'nextCourseName': (nextMap?['courseName'] ?? '').toString(),
          'nextCountdown': (nextMap?['countdownText'] ?? '').toString(),
          'nextDetail': (nextMap?['nextDetail'] ?? '').toString(),
          'nextStartsAt': (nextMap?['startsAtIso'] ?? '').toString(),
          'nextDate': (nextMap?['dateIso'] ?? '').toString(),
          'nextSemesterLine': (nextMap?['nextSemesterLine'] ?? '').toString(),
          'nextWeekText': (nextMap?['weekText'] ?? '').toString(),
        };
        for (final entry in step.saves.entries) {
          final value = overview.containsKey(entry.key)
              ? overview[entry.key]
              : nextScalars[entry.key];
          if (value != null) vars[entry.value] = value;
        }
      } else if (step is _FilterListStep) {
        final raw = vars[step.input];
        if (raw == null) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'filter_list 输入变量 ${step.input} 不存在',
          );
        }
        if (raw is! List) {
          throw const PluginFailure('FLOW_INPUT_INVALID', 'filter_list 输入须为数组');
        }
        final expected = step.equalsVar != null
            ? vars[step.equalsVar]
            : step.equals;
        final notEqualsExpected = step.notEqualsVar != null
            ? vars[step.notEqualsVar]
            : step.notEquals;
        final hasNotEquals =
            step.notEqualsVar != null || step.notEquals != null;
        final matchesRegex = step.matches == null
            ? null
            : RegExp(step.matches!);
        bool sameValue(Object? left, Object? right) =>
            left == right ||
            (left != null &&
                right != null &&
                left.toString() == right.toString());
        bool isEmptyValue(Object? value) =>
            value == null ||
            (value is String && value.trim().isEmpty) ||
            (value is List && value.isEmpty) ||
            (value is Map && value.isEmpty);
        final filtered = <Object?>[];
        for (final item in raw) {
          if (item is! Map) continue;
          final fields = step.fields ?? <String>[step.field];
          final Object? value = fields.length == 1
              ? item[step.field]
              : fields
                    .map((name) => item[name])
                    .where((part) => part != null)
                    .map((part) => part.toString())
                    .join();
          // optionalVars：引用变量缺失、null 或纯空白时该谓词不生效，
          // 用于「筛选项=全部/未填写」时把条件中性化。
          bool optionalSkip(String? variable) {
            if (variable == null || !step.optionalVars) return false;
            final raw = vars[variable];
            if (raw == null) return true;
            return raw is String && raw.trim().isEmpty;
          }

          var matched = true;
          if (expected != null && !optionalSkip(step.equalsVar)) {
            matched = sameValue(value, expected);
          }
          if (matched && hasNotEquals && !optionalSkip(step.notEqualsVar)) {
            matched = !sameValue(value, notEqualsExpected);
          }
          if (matched && step.notEmpty != null) {
            final empty = isEmptyValue(value);
            matched = step.notEmpty! ? !empty : empty;
          }
          if (matched && step.contains != null) {
            matched =
                value != null && value.toString().contains(step.contains!);
          }
          if (matched && step.containsVar != null) {
            final needle = vars[step.containsVar];
            final needleText = needle == null
                ? ''
                : step.trimVar
                ? needle.toString().trim()
                : needle.toString();
            matched =
                optionalSkip(step.containsVar) ||
                value != null &&
                    needle != null &&
                    value.toString().contains(needleText);
          }
          if (matched && matchesRegex != null) {
            matched = value != null && matchesRegex.hasMatch(value.toString());
          }
          if (matched && step.inVar != null) {
            final allowed = vars[step.inVar!];
            matched =
                optionalSkip(step.inVar) ||
                value != null &&
                    allowed is List &&
                    allowed.any((item) => sameValue(item, value));
          }
          if (matched && step.inFieldVar != null) {
            final others = vars[step.inFieldVar!];
            final inField = step.inField!;
            matched =
                optionalSkip(step.inFieldVar) ||
                value != null &&
                    others is List &&
                    others.any(
                      (item) => item is Map && sameValue(item[inField], value),
                    );
          }
          if (matched && (step.afterVar != null || step.beforeVar != null)) {
            final text = value == null ? '' : value.toString().trim();
            final parsed = text.isEmpty ? null : DateTime.tryParse(text);
            if (parsed == null) {
              matched = false;
            } else {
              final after = step.afterVar == null
                  ? null
                  : _parseFlowDateTime(vars[step.afterVar!]);
              final before = step.beforeVar == null
                  ? null
                  : _parseFlowDateTime(vars[step.beforeVar!]);
              if (after != null) {
                matched = step.inclusive
                    ? !parsed.isBefore(after)
                    : parsed.isAfter(after);
              }
              if (matched && before != null) {
                matched = step.inclusive
                    ? !parsed.isAfter(before)
                    : parsed.isBefore(before);
              }
            }
          }
          if (matched) filtered.add(item);
        }
        vars[step.saveAs] = filtered;
      } else if (step is _SortListStep) {
        final raw = vars[step.input];
        if (raw is! List) {
          throw const PluginFailure('FLOW_INPUT_INVALID', 'sort_list 输入须为数组');
        }
        if (raw.length > 5000) {
          throw const PluginFailure('FLOW_INPUT_INVALID', 'sort_list 行数超过上限');
        }
        final indexed = [
          for (var index = 0; index < raw.length; index++)
            (index: index, value: raw[index]),
        ];
        // `fieldVar`/`orderVar`：字段名与方向由变量给出；变量缺失或为空时
        // 整个排序键跳过，保持稳定排序的原顺序（用于「默认排序」中性态）。
        final resolvedKeys = <(_SortKey, String?, bool)>[];
        for (final key in step.keys) {
          var keyField = key.field;
          if (key.fieldVar != null) {
            final rawName = vars[key.fieldVar!];
            final name = rawName == null ? '' : rawName.toString().trim();
            if (name.isEmpty) continue;
            keyField = name;
          }
          final descending = key.orderVar == null
              ? key.descending
              : (vars[key.orderVar] ?? '').toString().trim() == 'desc';
          resolvedKeys.add((key, keyField, descending));
        }
        indexed.sort((a, b) {
          for (final resolved in resolvedKeys) {
            final key = resolved.$1;
            final cmp = _compareSortKeys(
              _sortKeyValue(a.value, key, resolved.$2),
              _sortKeyValue(b.value, key, resolved.$2),
              key,
              descending: resolved.$3,
            );
            if (cmp != 0) return cmp;
          }
          return a.index.compareTo(b.index);
        });
        vars[step.saveAs] = [for (final entry in indexed) entry.value];
      } else if (step is _FallbackValueStep) {
        final raw = vars.containsKey(step.input) ? vars[step.input] : null;
        final text = raw == null ? '' : _scalarText(raw).trim();
        var valid = text.isNotEmpty;
        if (valid && step.allowedVar != null) {
          final allowed = vars[step.allowedVar!];
          valid =
              allowed is List &&
              allowed.any(
                (item) =>
                    item is! Map &&
                    item is! List &&
                    _scalarText(item).trim() == text,
              );
        }
        vars[step.saveAs] = valid ? raw : step.fallback;
      } else if (step is _CountListStep) {
        final raw = vars[step.input];
        final count = raw is List ? raw.length : 0;
        if (step.saveAs != null) vars[step.saveAs!] = count;
        if (step.saveNonEmptyAs != null) {
          vars[step.saveNonEmptyAs!] = count > 0;
        }
      } else if (step is _PlanLookupStep) {
        final plans = _objectRowsFrom(
          vars[step.plansInput],
          step.plansInput,
          'plan_lookup',
          '方案',
          maxRows: 200,
        );
        if (!vars.containsKey(step.majorInput)) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'plan_lookup 输入变量 ${step.majorInput} 不存在',
          );
        }
        final rawMajor = vars[step.majorInput];
        if (rawMajor != null && rawMajor is! String) {
          throw const PluginFailure(
            'FLOW_INPUT_INVALID',
            'plan_lookup 的专业名须为文本或 null',
          );
        }
        final result = lookupDegreePlan(
          rawMajor as String?,
          plans,
          majorField: step.majorField,
        );
        if (step.savePlanAs != null) vars[step.savePlanAs!] = result.plan;
        if (step.savePlanIndexAs != null) {
          vars[step.savePlanIndexAs!] = result.index;
        }
        if (step.savePlanMajorAs != null) {
          vars[step.savePlanMajorAs!] = result.major;
        }
        if (step.saveHasPlanAs != null) {
          vars[step.saveHasPlanAs!] = result.hasPlan;
        }
        if (step.saveCoursesAs != null) {
          vars[step.saveCoursesAs!] = _planCoursesOf(
            result.plan,
            step.coursesField,
          );
        }
      } else if (step is _DegreeMatchStep) {
        final courses = _objectRowsFrom(
          vars[step.coursesInput],
          step.coursesInput,
          'degree_match',
          '课程记录',
        );
        final degreeCourses = _objectRowsFrom(
          vars[step.degreeCoursesInput],
          step.degreeCoursesInput,
          'degree_match',
          '学位课',
          maxRows: 2000,
        );
        final rows = flagDegreeCourses(
          courses,
          degreeCourses,
          nameField: step.nameField,
          codeField: step.codeField,
        );
        if (step.saveRowsAs != null) vars[step.saveRowsAs!] = rows;
        if (step.saveDegreeCountAs != null) {
          vars[step.saveDegreeCountAs!] = rows
              .where((row) => row['isDegree'] == true)
              .length;
        }
      } else if (step is _DegreeProgressStep) {
        final planCourses = _objectRowsFrom(
          vars[step.planInput],
          step.planInput,
          'degree_progress',
          '培养方案课程',
          maxRows: 500,
        );
        final progressGrades = _objectRowsFrom(
          vars[step.gradesInput],
          step.gradesInput,
          'degree_progress',
          '成绩记录',
        );
        final progress = computeDegreeProgress(
          planCourses,
          progressGrades,
          totalCredits: step.totalCreditsInput == null
              ? null
              : vars[step.totalCreditsInput!],
          nameField: step.nameField,
          codeField: step.codeField,
        );
        for (final entry in step.saves.entries) {
          // null（无要求时的 ratio / missingCredits）也要写入，避免沿用上一次
          // 运行留下的旧值。
          vars[entry.value] = progress[entry.key];
        }
      } else if (step is _LimitListStep) {
        final raw = vars[step.input];
        if (raw == null) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'limit_list 输入变量 ${step.input} 不存在',
          );
        }
        if (raw is! List) {
          throw const PluginFailure('FLOW_INPUT_INVALID', 'limit_list 输入须为数组');
        }
        vars[step.saveAs] = limitRows(raw, step.max);
      } else if (step is _GroupRowsStep) {
        final rows = _objectRowsFrom(
          vars[step.input],
          step.input,
          'group_rows',
          '行',
        );
        vars[step.saveAs] = groupRows(
          rows,
          keyFields: step.keyFields,
          nameField: step.nameField,
          ignoreWhitespace: step.ignoreWhitespace,
          unifyHyphens: step.unifyHyphens,
          countAs: step.countAs,
          sumFields: step.sumFields,
          firstRowAs: step.firstRowAs,
          detailField: step.detailField,
          detailAs: step.detailAs,
          detailSeparator: step.detailSeparator,
          skipEmpty: step.skipEmpty,
        );
      } else if (step is _GroupCoursesStep) {
        final rows = _objectRowsFrom(
          vars[step.input],
          step.input,
          'group_courses',
          '课程行',
        );
        vars[step.saveAs] = groupCoursesBySemester(
          rows,
          field: step.field,
          unassignedLabel: step.unassignedLabel,
        );
      } else if (step is _FormatNumberStep) {
        if (!vars.containsKey(step.input)) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'format_number 输入变量 ${step.input} 不存在',
          );
        }
        vars[step.saveAs] = formatNumberText(
          vars[step.input],
          decimals: step.decimals,
          trimZeros: step.trimZeros,
          nullText: step.nullText,
          multiplier: step.multiplier,
        );
      } else if (step is _CalendarAddStep) {
        final args = <String, Object?>{
          'title': (vars[step.title] ?? '').toString(),
          'startAt': (vars[step.startAt] ?? '').toString(),
          'endAt': (vars[step.endAt] ?? '').toString(),
          if (step.relatedExamId != null)
            'relatedExamId': (vars[step.relatedExamId] ?? '').toString(),
          if (step.relatedExamAt != null)
            'relatedExamAt': (vars[step.relatedExamAt] ?? '').toString(),
        };
        final result = await broker.addCalendarEvent(pluginId, args);
        if (step.saveOkAs != null) {
          vars[step.saveOkAs!] = result['ok'] == true;
        }
      } else if (step is _CalendarUpdateStep) {
        final args = <String, Object?>{
          'existingId': (vars[step.input] ?? '').toString(),
          if (step.startAt != null)
            'startAt': (vars[step.startAt!] ?? '').toString(),
          if (step.endAt != null) 'endAt': (vars[step.endAt!] ?? '').toString(),
        };
        final result = await broker.updateCalendarEvent(pluginId, args);
        if (step.saveOkAs != null) {
          vars[step.saveOkAs!] = result['ok'] == true;
        }
        if (step.saveErrorAs != null) {
          vars[step.saveErrorAs!] = (result['error'] ?? '').toString();
        }
      } else if (step is _CalendarRemoveStep) {
        final id = (vars[step.input] ?? '').toString();
        final removed = await broker.removeCalendarEvent(pluginId, id);
        if (step.saveOkAs != null) {
          vars[step.saveOkAs!] = removed;
        }
      } else if (step is _MatchRequirementsStep) {
        final courses = _gradeRowsFrom(
          vars[step.input],
          step.input,
          'match_requirements',
        );
        final result = computeRequirementMatches(courses, step.requirements);
        for (final entry in step.saves.entries) {
          final value = result[entry.key];
          if (value != null) vars[entry.value] = value;
        }
      } else if (step is _SemesterOverviewStep) {
        final semesters = _gradeRowsFrom(
          vars[step.semesters],
          step.semesters,
          'semester_overview',
        );
        final builtin = step.builtin == null
            ? const <Map<String, Object?>>[]
            : _gradeRowsFrom(
                vars[step.builtin],
                step.builtin!,
                'semester_overview',
              );
        DateTime? now;
        if (step.now != null) {
          final rawNow = vars[step.now];
          now = rawNow is DateTime
              ? rawNow
              : DateTime.tryParse(rawNow?.toString() ?? '');
          if (now == null) {
            throw const PluginFailure(
              'FLOW_INPUT_INVALID',
              'semester_overview now 变量须为 ISO 时间',
            );
          }
        }
        final overview = computeSemesterOverview(
          semesters: semesters,
          builtin: builtin,
          activeId: step.activeId == null
              ? ''
              : (vars[step.activeId] ?? '').toString(),
          now: now,
          monthIn: step.monthIn == null
              ? null
              : (vars[step.monthIn] ?? '').toString(),
        );
        vars[step.saveListAs] = overview['list']!;
        if (step.saveMonthAs != null) {
          vars[step.saveMonthAs!] = overview['month']!;
        }
      } else if (step is _HolidayOverviewStep) {
        final holidays = _gradeRowsFrom(
          vars[step.holidays],
          step.holidays,
          'holiday_overview',
        );
        DateTime? now;
        if (step.now != null) {
          final rawNow = vars[step.now];
          now = rawNow is DateTime
              ? rawNow
              : DateTime.tryParse(rawNow?.toString() ?? '');
          if (now == null) {
            throw const PluginFailure(
              'FLOW_INPUT_INVALID',
              'holiday_overview now 变量须为 ISO 时间',
            );
          }
        }
        final overview = computeHolidayOverview(
          holidays: holidays,
          month: (vars[step.month] ?? '').toString(),
          now: now,
        );
        if (step.saveMarksAs != null) {
          vars[step.saveMarksAs!] = overview['marks']!;
        }
        if (step.saveUpcomingAs != null) {
          vars[step.saveUpcomingAs!] = overview['upcoming']!;
        }
      } else if (step is _MapValueStep) {
        if (!vars.containsKey(step.input) || vars[step.input] == null) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'map_value 输入变量 ${step.input} 不存在',
          );
        }
        final raw = vars[step.input];
        if (raw is Map || raw is List) {
          throw const PluginFailure('FLOW_INPUT_INVALID', 'map_value 输入须为标量');
        }
        final key = raw.toString();
        final found = step.values.containsKey(key);
        if (found) {
          vars[step.saveAs] = step.values[key];
        } else if (step.hasDefault) {
          vars[step.saveAs] = step.defaultValue;
        } else {
          throw PluginFailure('FLOW_MAP_NOT_FOUND', 'map_value 未找到映射值：$key');
        }
        broker.record('map_value', {'step': step.id, 'found': found});
      } else if (step is _SessionActivateStep) {
        final Map<String, Object?> fields;
        if (step.verifyExisting) {
          fields = await broker.verifySession(pluginId);
        } else {
          final input = step.input!;
          if (!vars.containsKey(input) || vars[input] == null) {
            throw PluginFailure(
              'FLOW_VARIABLE_MISSING',
              'session_activate 输入变量 $input 不存在',
            );
          }
          final raw = vars[input];
          if (raw is! String || raw.trim().isEmpty || raw.length > 256) {
            throw const PluginFailure(
              'FLOW_INPUT_INVALID',
              'session_activate 输入须为非空文本',
            );
          }
          fields = await broker.activateSession(pluginId, raw.trim());
        }
        vars[step.saveAs] = fields['authPhoneMasked'] ?? '';
        _applySessionVars(vars, fields);
      } else if (step is _SessionLogoutStep) {
        final fields = await broker.logoutSession(pluginId);
        _applySessionVars(vars, fields);
      } else if (step is _SessionRenewCaptchaStep) {
        // 仅验证码续期：图可以由插件先取好（image 变量），也可以交给宿主自己取。
        // 账号口令不经这里，续期本身只发生在宿主侧。
        Uint8List? imageBytes;
        final imageVar = step.image;
        if (imageVar != null) {
          final raw = vars[imageVar];
          if (raw is! String) {
            throw const PluginFailure(
              'FLOW_VARIABLE_MISSING',
              'session_renew_captcha 验证码图片变量不存在',
            );
          }
          final Uint8List decoded;
          try {
            decoded = base64Decode(raw);
          } on FormatException {
            throw const PluginFailure(
              'FLOW_CAPTCHA_INVALID',
              '验证码图片不是有效 base64',
            );
          }
          if (decoded.isEmpty || decoded.length > 1024 * 1024) {
            throw const PluginFailure('FLOW_CAPTCHA_INVALID', '验证码图片大小无效');
          }
          imageBytes = decoded;
        }
        final handler = captcha;
        if (handler == null) {
          throw const PluginFailure(
            'FLOW_CAPTCHA_UNAVAILABLE',
            '该流程需要验证码，但宿主没有提供验证码处理器',
          );
        }
        final fields = await broker.renewSessionWithCaptcha(
          pluginId,
          imageBytes: imageBytes,
          hint: step.hint,
          prompt: (bytes, hint) async {
            final answer = (await handler(
              FlowCaptchaChallenge(imageBytes: bytes, hint: hint),
            ))?.trim();
            if (answer == null || answer.isEmpty) {
              throw const PluginFailure('FLOW_CAPTCHA_CANCELLED', '用户取消了验证码输入');
            }
            if (!RegExp(r'^[A-Za-z0-9]{1,16}$').hasMatch(answer)) {
              throw const PluginFailure('FLOW_CAPTCHA_INVALID', '验证码格式无效');
            }
            return answer;
          },
        );
        vars[step.saveAs] = fields['authPhoneMasked'] ?? '';
        _applySessionVars(vars, fields);
      } else if (step is _StorageReadStep) {
        final stored = await broker.storageRead(pluginId, step.key);
        vars[step.saveAs] = stored ?? step.defaultValue;
      } else if (step is _StorageWriteStep) {
        if (!vars.containsKey(step.input) || vars[step.input] == null) {
          throw const PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'storage_write 输入变量不存在',
          );
        }
        await broker.storageWrite(pluginId, step.key, vars[step.input]);
      } else if (step is _StorageRemoveStep) {
        await broker.storageRemove(pluginId, step.key);
      } else if (step is _DefaultVarStep) {
        final raw = vars[step.input];
        final useDefault =
            !vars.containsKey(step.input) ||
            raw == null ||
            (raw is String && raw.trim().isEmpty);
        vars[step.saveAs] = useDefault ? step.defaultValue : raw;
        broker.record('default_var', {
          'step': step.id,
          'usedDefault': useDefault,
        });
      } else if (step is _ParseJsonStep) {
        if (!vars.containsKey(step.input)) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'parse_json 输入变量 ${step.input} 不存在',
          );
        }
        final raw = vars[step.input];
        if (raw is! String) {
          throw const PluginFailure('FLOW_INPUT_INVALID', 'parse_json 输入须为文本');
        }
        if (raw.length > 2 * 1024 * 1024) {
          throw const PluginFailure(
            'FLOW_INPUT_INVALID',
            'parse_json 输入超过大小上限',
          );
        }
        try {
          vars[step.saveAs] = jsonDecode(raw);
        } on FormatException {
          throw const PluginFailure('FLOW_JSON_INVALID', '输入不是有效 JSON');
        }
        broker.record('parse_json', {'step': step.id});
      } else if (step is _SetStep) {
        vars[step.saveAs] = _resolveV2(step.value, vars);
        broker.record('set', {'step': step.id, 'name': step.saveAs});
      } else if (step is _NormalizeTextStep) {
        if (!vars.containsKey(step.input)) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'normalize_text 输入变量 ${step.input} 不存在',
          );
        }
        final raw = vars[step.input];
        if (raw != null && raw is! String) {
          throw const PluginFailure(
            'FLOW_INPUT_INVALID',
            'normalize_text 输入须为文本或 null',
          );
        }
        final normalized = normalizeFlowText(
          raw as String? ?? '',
          stripWhitespace: step.stripWhitespace,
          fullWidthToHalf: step.fullWidthToHalf,
          lowercase: step.lowercase,
        );
        vars[step.saveAs] = normalized;
        // 只记录结果长度与开关，不记录原文：归一化后的文本可能就是专业名等
        // 业务内容，trace 不承载它。
        broker.record('normalize_text', {
          'step': step.id,
          'length': normalized.length,
        });
      } else if (step is _RandomStringStep) {
        // 结果可能直接用作口令盐或一次性口令，trace 只记录步骤与长度，
        // 不记录生成值；`vars` 是解释器私有状态，结果只能经显式 `emit` 输出。
        vars[step.saveAs] = generateRandomString(length: step.length);
        broker.record('random_string', {
          'step': step.id,
          'name': step.saveAs,
          'length': step.length,
        });
      } else if (step is _PdfTextStep) {
        if (!vars.containsKey(step.input)) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'pdf_text 输入变量 ${step.input} 不存在',
          );
        }
        final raw = vars[step.input];
        if (raw is! String) {
          throw const PluginFailure(
            'FLOW_INPUT_INVALID',
            'pdf_text 输入须为 base64 文本',
          );
        }
        // base64 常被 JSON/表单折行包裹，先去掉空白再按长度与内容校验。
        final encoded = raw.replaceAll(RegExp(r'\s+'), '');
        if (encoded.isEmpty) {
          throw const PluginFailure('PDF_INPUT_INVALID', 'PDF 输入为空');
        }
        if (encoded.length > (kPluginBinaryPayloadLimitBytes ~/ 3 + 1) * 4) {
          throw const PluginFailure('PDF_INPUT_TOO_LARGE', 'PDF 输入超过宿主体积上限');
        }
        Uint8List bytes;
        try {
          bytes = base64Decode(encoded);
        } on FormatException {
          throw const PluginFailure('PDF_INPUT_INVALID', 'PDF 输入不是有效 base64');
        }
        pdfTexts++;
        if (pdfTexts > maxPdfTexts) {
          throw const PluginFailure('FLOW_BUDGET_EXCEEDED', 'PDF 解析次数超过本轮上限');
        }
        Map<String, Object?>? plan;
        PluginFailure? expected;
        try {
          final result = await broker.extractPdfText(
            pluginId: pluginId,
            bytes: bytes,
            maxPages: step.maxPages,
            maxChars: step.maxChars,
          );
          plan = result.toJson();
        } on PluginFailure catch (failure) {
          if (!step.onFailContinue ||
              !kPdfTextContinuableCodes.contains(failure.code)) {
            rethrow;
          }
          expected = failure;
        }
        if (expected != null) {
          // onFail: continue —— 扫描版没有文本层、附件损坏这类「内容不可用」
          // 只降级成 issue 变量：主输出置 null（`default_var` 会认它是「没有」），
          // 插件可以据此继续展示上一次成功解析的方案，而不是整轮同步失败。
          vars[step.saveAs] = null;
          vars[step.saveErrorAs!] = _flowFailureJson(expected);
          broker.record('pdf_text', {
            'step': step.id,
            'continued': true,
            'code': expected.code,
          });
        } else {
          vars[step.saveAs] = plan;
        }
      } else if (step is _DateMathStep) {
        final raw = step.input == null ? DateTime.now() : vars[step.input];
        final text = (raw ?? '').toString().trim();
        if (text.isEmpty) {
          vars[step.saveAs] = '';
        } else {
          final parsed = raw is DateTime ? raw : DateTime.tryParse(text);
          if (parsed == null) {
            throw const PluginFailure(
              'FLOW_INPUT_INVALID',
              'date_math 输入须为 ISO 日期或时间',
            );
          }
          final local = parsed.toLocal();
          var value = DateTime(
            local.year,
            local.month,
            local.day,
            local.hour,
            local.minute,
            local.second,
            local.millisecond,
            local.microsecond,
          ).add(Duration(days: step.offsetDays));
          if (step.clampMinToday) {
            final now = DateTime.now();
            final today = DateTime(now.year, now.month, now.day);
            if (value.isBefore(today)) value = today;
          }
          vars[step.saveAs] = step.format == 'isoDateTime'
              ? value.toIso8601String()
              : '${value.year.toString().padLeft(4, '0')}-'
                    '${value.month.toString().padLeft(2, '0')}-'
                    '${value.day.toString().padLeft(2, '0')}';
        }
      } else if (step is _DateCalcStep) {
        final raw = step.input == null ? DateTime.now() : vars[step.input];
        final text = (raw ?? '').toString().trim();
        if (text.isEmpty) {
          for (final save in step.saves.values) {
            vars[save] = '';
          }
        } else {
          final parsed = raw is DateTime ? raw : DateTime.tryParse(text);
          if (parsed == null) {
            throw const PluginFailure(
              'FLOW_INPUT_INVALID',
              'date_calc 输入须为 ISO 日期或时间',
            );
          }
          DateTime? start;
          if (step.start != null) {
            final rawStart = vars[step.start];
            final startText = (rawStart ?? '').toString().trim();
            start = rawStart is DateTime
                ? rawStart
                : DateTime.tryParse(startText);
            if (start == null) {
              throw const PluginFailure(
                'FLOW_INPUT_INVALID',
                'date_calc 起始日须为非空 ISO 日期或时间',
              );
            }
          }
          final fields = computeDateCalc(
            value: parsed,
            start: start,
            offsetMinutes: step.offsetMinutes,
          );
          for (final entry in step.saves.entries) {
            vars[entry.value] = fields[entry.key] ?? '';
          }
        }
      } else if (step is _SemesterTermsStep) {
        String? semesterId;
        if (step.semester != null) {
          if (!vars.containsKey(step.semester)) {
            throw PluginFailure(
              'FLOW_VARIABLE_MISSING',
              'semester_terms 学期变量 ${step.semester} 不存在',
            );
          }
          semesterId = vars[step.semester]?.toString();
        }
        String? pageHtml;
        if (step.page != null) {
          if (!vars.containsKey(step.page)) {
            throw PluginFailure(
              'FLOW_VARIABLE_MISSING',
              'semester_terms 页面变量 ${step.page} 不存在',
            );
          }
          final rawPage = vars[step.page];
          if (rawPage != null && rawPage is! String) {
            throw const PluginFailure(
              'FLOW_INPUT_INVALID',
              'semester_terms 页面变量须为 HTML 文本',
            );
          }
          pageHtml = rawPage as String?;
        }
        DateTime? now;
        if (step.now != null) {
          if (!vars.containsKey(step.now)) {
            throw PluginFailure(
              'FLOW_VARIABLE_MISSING',
              'semester_terms 时间变量 ${step.now} 不存在',
            );
          }
          final rawNow = vars[step.now];
          now = rawNow is DateTime ? rawNow : DateTime.tryParse('$rawNow');
          if (now == null) {
            throw const PluginFailure(
              'FLOW_INPUT_INVALID',
              'semester_terms 时间须为 ISO 日期或时间',
            );
          }
        }
        String? studentId;
        if (step.studentId != null) {
          if (!vars.containsKey(step.studentId)) {
            throw PluginFailure(
              'FLOW_VARIABLE_MISSING',
              'semester_terms 学号变量 ${step.studentId} 不存在',
            );
          }
          studentId = vars[step.studentId]?.toString();
        }
        final resolved = resolveSemesterTerm(
          semesterId: semesterId,
          pageHtml: pageHtml,
          now: now,
          indexCodes: step.indexCodes,
        );
        final terms = enumerateSemesterTerms(
          xnm: resolved.xnm,
          xqm: resolved.xqm,
          now: now,
          studentId: studentId,
          studentIdYearDigits: step.studentIdYearDigits,
          minEnrollmentYear: step.minEnrollmentYear,
          historyYears: step.historyYears,
          indexCodes: step.indexCodes,
        );
        if (step.saveXnmAs != null) vars[step.saveXnmAs!] = resolved.xnm;
        if (step.saveXqmAs != null) vars[step.saveXqmAs!] = resolved.xqm;
        if (step.saveSourceAs != null) {
          vars[step.saveSourceAs!] = resolved.source;
        }
        if (step.saveTermsAs != null) vars[step.saveTermsAs!] = terms;
        if (step.saveSemesterIdAs != null) {
          vars[step.saveSemesterIdAs!] = semesterIdFromParts(
            resolved.xnm,
            resolved.xqm,
            indexCodes: step.indexCodes,
          );
        }
        broker.record('semester_terms', {
          'step': step.id,
          'source': resolved.source,
          'terms': terms.length,
        });
      } else if (step is _CalendarTermsStep) {
        var terms = <Map<String, Object?>>[];
        var sourceIndex = -1;
        var attempted = 0;
        for (var i = 0; i < step.candidates.length; i++) {
          final candidate = step.candidates[i];
          attempted++;
          try {
            final rawUrl = _interpolate(candidate.url, vars, uriEncode: true);
            if (rawUrl.isEmpty) {
              throw const PluginFailure(
                'FLOW_REQUEST_INVALID',
                'calendar_terms 候选 URL 为空',
              );
            }
            final uri = Uri.tryParse(rawUrl);
            if (uri == null) {
              throw const PluginFailure(
                'FLOW_REQUEST_INVALID',
                'calendar_terms 候选 URL 解析失败',
              );
            }
            Map<String, Object?>? jsonBody;
            if (candidate.jsonBody != null) {
              final resolved = _resolveV2(candidate.jsonBody!, vars);
              jsonBody = Map<String, Object?>.from(resolved as Map);
            }
            Map<String, String>? formBody;
            if (candidate.formBody != null) {
              formBody = {
                for (final entry in candidate.formBody!.entries)
                  entry.key: _interpolate(entry.value, vars, rejectCrlf: true),
              };
            }
            final headers = <String, String>{
              for (final entry in candidate.headers.entries)
                entry.key: _interpolate(entry.value, vars, rejectCrlf: true),
            };
            final response = await sendRequest(
              method: candidate.method,
              url: uri,
              jsonBody: jsonBody,
              formBody: formBody,
              headers: headers,
              redirectMethodPolicy: candidate.redirectMethodPolicy,
            );
            if (response.status < 200 || response.status >= 300) {
              continue;
            }
            Object? decoded;
            try {
              decoded = jsonDecode(response.body);
            } on FormatException {
              continue;
            }
            final parsed = parseCalendarTermPayload(decoded, rules: step.rules);
            if (parsed == null || parsed.isEmpty) continue;
            terms = parsed;
            sourceIndex = i;
            break;
          } on PluginFailure catch (failure) {
            if (failure.code == 'FLOW_BUDGET_EXCEEDED' ||
                failure.code == 'PERMISSION_DENIED' ||
                failure.code == 'PERMISSION_ORIGIN_DENIED' ||
                failure.code == 'FLOW_VARIABLE_MISSING') {
              rethrow;
            }
            continue;
          } catch (_) {
            continue;
          }
        }
        if (terms.isEmpty && !step.allowEmpty) {
          throw const PluginFailure(
            'FLOW_RESPONSE_INVALID',
            'calendar_terms 未从候选响应中识别出学期数据',
          );
        }
        vars[step.saveTermsAs] = terms;
        if (step.saveSourceAs != null) vars[step.saveSourceAs!] = sourceIndex;
        broker.record('calendar_terms', {
          'step': step.id,
          'candidates': attempted,
          'terms': terms.length,
          'source': sourceIndex,
        });
      } else if (step is _EmitStep) {
        // 变量**存在但值为 null** 是合法输出（例如无培养方案要求时 `creditRatio`
        // 就是 null）；只有变量根本不存在才算流程写错。此前把 null 也当缺失，
        // 会让 `credit_summary` 产出的 null 在随后的 `emit` 处炸掉整条 flow。
        if (!vars.containsKey(step.input)) {
          throw const PluginFailure('FLOW_VARIABLE_MISSING', 'emit 输入变量不存在');
        }
        if (outputs.containsKey(step.saveAs)) {
          throw const PluginFailure('FLOW_INVALID', '输出名称重复');
        }
        outputs[step.saveAs] = vars[step.input];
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
        // 变量针：判断文本是否包含另一个变量的字符串值。空值、纯空白与非文本
        // 一律视为「无法证明命中」（contains*Var 失败、notContains*Var 通过），
        // 避免专业名为空时把任意文本判成命中；去空白、去括号等归一化由流程侧
        // 动作负责，宿主只做字面包含。
        String? needleOf(String? variable) {
          if (variable == null) return null;
          if (!vars.containsKey(variable)) {
            throw PluginFailure(
              'FLOW_VARIABLE_MISSING',
              'assert 参考变量不存在：$variable',
            );
          }
          final raw = vars[variable];
          if (raw is! String) return null;
          final trimmed = raw.trim();
          return trimmed.isEmpty ? null : trimmed;
        }

        if (step.containsVar != null) {
          final needle = needleOf(step.containsVar);
          ok = ok && text != null && needle != null && text.contains(needle);
        }
        if (step.notContainsVar != null) {
          final needle = needleOf(step.notContainsVar);
          ok = ok && (text == null || needle == null || !text.contains(needle));
        }
        if (step.matches != null) {
          ok = ok && text != null && RegExp(step.matches!).hasMatch(text);
        }
        if (step.empty != null) {
          final isEmpty =
              value == null ||
              (value is String && value.trim().isEmpty) ||
              (value is List && value.isEmpty) ||
              (value is Map && value.isEmpty);
          ok = ok && (step.empty! ? isEmpty : !isEmpty);
        }
        int? compareToVar(String? variable) {
          if (variable == null) return null;
          final other = vars[variable];
          final leftDate = value is DateTime
              ? value
              : DateTime.tryParse(value?.toString() ?? '');
          final rightDate = other is DateTime
              ? other
              : DateTime.tryParse(other?.toString() ?? '');
          if (leftDate != null && rightDate != null) {
            return leftDate.compareTo(rightDate);
          }
          if (value is num && other is num) return value.compareTo(other);
          if (value == null || other == null) return null;
          return value.toString().compareTo(other.toString());
        }

        final gt = compareToVar(step.gtVar);
        if (step.gtVar != null) ok = ok && gt != null && gt > 0;
        final gte = compareToVar(step.gteVar);
        if (step.gteVar != null) ok = ok && gte != null && gte >= 0;
        final lt = compareToVar(step.ltVar);
        if (step.ltVar != null) ok = ok && lt != null && lt < 0;
        final lte = compareToVar(step.lteVar);
        if (step.lteVar != null) ok = ok && lte != null && lte <= 0;
        if (!ok) {
          if (step.saveOkAs != null) vars[step.saveOkAs!] = false;
          if (step.onFailContinue) {
            // onFail: continue —— 断言失败不中断本轮，只留下可读的失败标记，
            // 后续步骤（如 captcha.whenVar）据此决定要不要走验证码分支。
            broker.record('assert', {
              'step': step.id,
              'ok': false,
              'continued': true,
            });
            continue;
          }
          // `errorKind: needsLogin` 让插件把「这条断言就是登录态校验」讲清楚：
          // 换成专门的错误码，宿主才能只对这类失败提示重新登录，而不是把所有
          // 断言失败都当成登录失效。
          throw PluginFailure(
            step.errorKind == 'needsLogin'
                ? 'FLOW_ASSERTION_NEEDS_LOGIN'
                : 'FLOW_ASSERTION_FAILED',
            step.message ?? '步骤 ${step.id} 断言未通过',
          );
        }
        if (step.saveOkAs != null) vars[step.saveOkAs!] = true;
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
          String? missingReason;
          for (final segment in step.path!.split('.')) {
            if (current is Map) {
              if (!current.containsKey(segment)) {
                missingReason = 'JSON 路径不存在';
                break;
              }
              current = current[segment];
            } else if (current is List) {
              final index = int.tryParse(segment);
              if (index == null || index < 0 || index >= current.length) {
                missingReason = 'JSON 数组索引无效';
                break;
              }
              current = current[index];
            } else {
              missingReason = 'JSON 路径中间节点不是容器';
              break;
            }
          }
          if (missingReason != null) {
            if (!step.optional) {
              throw PluginFailure('FLOW_EXTRACT_NOT_FOUND', missingReason);
            }
            current = step.defaultValue ?? '';
          }
          extracted = current;
        } else {
          if (source is! String) {
            throw const PluginFailure('FLOW_EXTRACT_TYPE', '正则提取输入须为文本');
          }
          final match = RegExp(step.pattern!).firstMatch(source);
          if (match == null || step.group > match.groupCount) {
            if (!step.optional) {
              throw const PluginFailure('FLOW_EXTRACT_NOT_FOUND', '正则未匹配到内容');
            }
            extracted = step.defaultValue ?? '';
          } else {
            extracted = match.group(step.group);
            if (extracted == null && step.optional) {
              extracted = step.defaultValue ?? '';
            }
          }
        }
        if (extracted == null && !step.optional) {
          throw const PluginFailure('FLOW_EXTRACT_NOT_FOUND', '提取结果为空');
        }
        extracted ??= step.defaultValue ?? '';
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
        List<Map<String, Object?>>? rows;
        PluginFailure? expected;
        // 大表格的 DOM 解析是成段的同步计算，会独占主 isolate 几十毫秒；
        // 解析前让出一次控制权，避免同步期间连续丢帧。
        //
        // 用微任务而不是 `Future.delayed(Duration.zero)`：后者是定时器，
        // 在 widget 测试的 FakeAsync 时钟里不会自己走，会让流程永远挂住
        // （`test/external_runtime_flow` 的端到端用例曾因此整轮卡死）。
        await Future<void>.microtask(() {});
        try {
          rows = _parseTable(
            source,
            step.tableSelector,
            step.columns,
            tableIndex: step.tableIndex,
          );
        } on PluginFailure catch (failure) {
          if (!step.onFailContinue ||
              !kParseTableContinuableCodes.contains(failure.code)) {
            rethrow;
          }
          expected = failure;
        }
        if (expected != null) {
          // onFail: continue —— 「这页不是我们要的表格」（没找到/表头不符/空表）
          // 降级成空结果 + issue 变量，插件据 issue 展示提示并保留上次的数据。
          outputs[step.saveAs] = const <Map<String, Object?>>[];
          vars[step.saveErrorAs!] = _flowFailureJson(expected);
          broker.record('parse_table', {
            'step': step.id,
            'continued': true,
            'code': expected.code,
          });
        } else {
          final parsedRows = rows!;
          outputs[step.saveAs] = parsedRows;
          broker.record('parse_table', {
            'step': step.id,
            'rows': parsedRows.length,
          });
        }
      } else if (step is _ParseTablesStep) {
        if (!vars.containsKey(step.input)) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'parse_tables 输入变量 ${step.input} 不存在',
          );
        }
        final rawInput = vars[step.input];
        final sources = rawInput == null && step.allowEmpty
            ? const <String>[]
            : _tableHtmlSources(rawInput);
        var totalLength = 0;
        for (final html in sources) {
          totalLength += html.length;
        }
        if (totalLength > 8 * 1024 * 1024) {
          throw const PluginFailure(
            'FLOW_INPUT_INVALID',
            'parse_tables HTML 总量超过上限',
          );
        }
        final tables = <dom.Element>[];
        for (final html in sources) {
          final document = html_parser.parse(html);
          List<dom.Element> found;
          try {
            found = document.querySelectorAll(step.tableSelector);
          } catch (_) {
            throw const PluginFailure(
              'FLOW_INVALID',
              'parse_tables.tableSelector 无效',
            );
          }
          tables.addAll(found);
          if (tables.length > 64) {
            throw const PluginFailure(
              'FLOW_INPUT_INVALID',
              'parse_tables 匹配表数量超过上限',
            );
          }
        }
        final rows = <Map<String, Object?>>[];
        if (step.all) {
          var matchedTables = 0;
          for (final table in tables) {
            final parsed = _parseTableByColumns(
              table,
              step.columns,
              allowEmpty: step.allowEmpty,
              skipIfNoHeader: true,
            );
            if (parsed == null) continue;
            matchedTables++;
            rows.addAll(parsed);
            if (rows.length > 10000) {
              throw const PluginFailure('PARSER_TABLE_INVALID', '表格超过行数上限');
            }
          }
          if (matchedTables == 0 && !step.allowEmpty) {
            throw const PluginFailure('PARSER_TABLE_NOT_FOUND', '未找到含所需表头的表格');
          }
        } else {
          if (step.tableIndex >= tables.length) {
            // allowEmpty 要覆盖「表格数不足」这一种空：页面结构变过之后（例如学业
            // 要求树在服务端就是空的），按序号取表必然越界，若这里直接抛错，插件
            // 就算声明了 allowEmpty 也救不回来，同步只能整项报失败。
            if (step.allowEmpty) {
              vars[step.saveAs] = rows;
              broker.record('parse_tables', {'step': step.id, 'rows': 0});
              continue;
            }
            // 报错带上下文：设备上排查解析失败时，直接看实得表格数与期望位置。
            throw PluginFailure(
              'PARSER_TABLE_NOT_FOUND',
              "页面中未找到目标表格（实得 ${tables.length} 张，期望序号 ${step.tableIndex}）",
            );
          }
          final parsed = _parseTableByColumns(
            tables[step.tableIndex],
            step.columns,
            allowEmpty: step.allowEmpty,
            skipIfNoHeader: false,
          )!;
          rows.addAll(parsed);
        }
        vars[step.saveAs] = rows;
        broker.record('parse_tables', {'step': step.id, 'rows': rows.length});
      } else if (step is _ParseTableGridStep) {
        if (!vars.containsKey(step.input)) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'parse_table_grid 输入变量 ${step.input} 不存在',
          );
        }
        final rawGridInput = vars[step.input];
        if (rawGridInput == null && !step.allowEmpty) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'parse_table_grid 输入变量 ${step.input} 不存在',
          );
        }
        final gridSources = rawGridInput == null
            ? const <String>[]
            : _tableHtmlSources(rawGridInput);
        if (outputs.containsKey(step.saveAs)) {
          throw const PluginFailure('FLOW_INVALID', '输出名称重复');
        }
        final grid = parseHtmlTableGrids(
          gridSources,
          selector: step.tableSelector,
          tableIndex: step.tableIndex,
          headerRows: step.headerRows,
          skipEmptyRows: step.skipEmptyRows,
          allowEmpty: step.allowEmpty,
        );
        vars[step.saveAs] = grid.toJson();
        broker.record('parse_table_grid', {
          'step': step.id,
          'rows': grid.rowCount,
          'cols': grid.colCount,
        });
      } else if (step is _ParseTableIndexStep) {
        if (!vars.containsKey(step.input)) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'parse_table_index 输入变量 ${step.input} 不存在',
          );
        }
        final rawIndexInput = vars[step.input];
        if (rawIndexInput == null && !step.allowEmpty) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'parse_table_index 输入变量 ${step.input} 不存在',
          );
        }
        if (outputs.containsKey(step.saveAs)) {
          throw const PluginFailure('FLOW_INVALID', '输出名称重复');
        }
        final summaries = summarizeHtmlTables(
          rawIndexInput ?? const <String>[],
          selector: step.tableSelector,
          headerRows: step.headerRows,
          includeEmpty: step.includeEmpty,
          allowEmpty: step.allowEmpty,
        );
        vars[step.saveAs] = {
          'count': summaries.length,
          'tables': [for (final summary in summaries) summary.toJson()],
        };
        broker.record('parse_table_index', {
          'step': step.id,
          'tables': summaries.length,
        });
      } else if (step is _TableClassifyStep) {
        if (!vars.containsKey(step.input)) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'table_classify 输入变量 ${step.input} 不存在',
          );
        }
        final rawClassifyInput = vars[step.input];
        if (rawClassifyInput == null && !step.allowEmpty) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'table_classify 输入变量 ${step.input} 不存在',
          );
        }
        if (outputs.containsKey(step.saveAs)) {
          throw const PluginFailure('FLOW_INVALID', '输出名称重复');
        }
        final classifySources = rawClassifyInput == null
            ? const <String>[]
            : _tableHtmlSources(rawClassifyInput);
        if (step.all) {
          final results = classifyGenericTables(
            classifySources,
            tableSelector: step.tableSelector,
            allowEmpty: step.allowEmpty,
          );
          vars[step.saveAs] = {
            'count': results.length,
            'tables': [for (final result in results) result.toJson()],
          };
          broker.record('table_classify', {
            'step': step.id,
            'tables': results.length,
          });
        } else {
          final result = classifyGenericTableAt(
            classifySources,
            tableSelector: step.tableSelector,
            tableIndex: step.tableIndex,
            allowEmpty: step.allowEmpty,
          );
          vars[step.saveAs] = result.toJson();
          broker.record('table_classify', {
            'step': step.id,
            'kind': result.kind.name,
          });
        }
      } else if (step is _ParseTimetableTableStep) {
        if (!vars.containsKey(step.input)) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'parse_timetable_table 输入变量 ${step.input} 不存在',
          );
        }
        final rawTimetableInput = vars[step.input];
        if (rawTimetableInput == null && !step.allowEmpty) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'parse_timetable_table 输入变量 ${step.input} 不存在',
          );
        }
        if (outputs.containsKey(step.saveAs)) {
          throw const PluginFailure('FLOW_INVALID', '输出名称重复');
        }
        final timetableSources = rawTimetableInput == null
            ? const <String>[]
            : _tableHtmlSources(rawTimetableInput);
        final timetable = parseTimetableTable(
          timetableSources,
          tableSelector: step.tableSelector,
          tableIndex: step.tableIndex,
          semesterId: step.semesterId.isEmpty
              ? ''
              : _interpolate(step.semesterId, vars),
          allowEmpty: step.allowEmpty,
          cellBlockSelector: step.cellBlockSelector,
        );
        vars[step.saveAs] = timetable.toJson();
        broker.record('parse_timetable_table', {
          'step': step.id,
          'courses': timetable.courses.length,
          'sessions': timetable.sessions.length,
        });
      } else if (step is _ParseTimetableTablesStep) {
        if (!vars.containsKey(step.input)) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'parse_timetable_tables 输入变量 ${step.input} 不存在',
          );
        }
        final rawScanInput = vars[step.input];
        if (rawScanInput == null && !step.allowEmpty) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'parse_timetable_tables 输入变量 ${step.input} 不存在',
          );
        }
        if (outputs.containsKey(step.saveAs)) {
          throw const PluginFailure('FLOW_INVALID', '输出名称重复');
        }
        final scanSources = rawScanInput == null
            ? const <String>[]
            : _tableHtmlSources(rawScanInput);
        final scanned = parseTimetableTables(
          scanSources,
          tableSelector: step.tableSelector,
          headerRows: step.headerRows,
          semesterId: step.semesterId.isEmpty
              ? ''
              : _interpolate(step.semesterId, vars),
          allowEmpty: step.allowEmpty,
          cellBlockSelector: step.cellBlockSelector,
        );
        vars[step.saveAs] = scanned.toJson();
        broker.record('parse_timetable_tables', {
          'step': step.id,
          'tables': scanned.tableCount,
          'timetables': scanned.sources.length,
          'courses': scanned.courses.length,
          'sessions': scanned.sessions.length,
        });
      } else if (step is _ParseTimetableRowsStep) {
        if (!vars.containsKey(step.input)) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'parse_timetable_rows 输入变量 ${step.input} 不存在',
          );
        }
        final rawRows = vars[step.input];
        if (rawRows != null && rawRows is! List) {
          throw const PluginFailure(
            'FLOW_INPUT_INVALID',
            'parse_timetable_rows 输入须为行数组',
          );
        }
        if (rawRows == null && !step.allowEmpty) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'parse_timetable_rows 输入变量 ${step.input} 不存在',
          );
        }
        if (outputs.containsKey(step.saveAs)) {
          throw const PluginFailure('FLOW_INVALID', '输出名称重复');
        }
        final timetable = parseTimetableRows(
          rawRows == null ? const [] : (rawRows as List).cast<Object?>(),
          semesterId: step.semesterId.isEmpty
              ? ''
              : _interpolate(step.semesterId, vars),
          allowEmpty: step.allowEmpty,
        );
        vars[step.saveAs] = timetable.toJson();
        broker.record('parse_timetable_rows', {
          'step': step.id,
          'courses': timetable.courses.length,
          'sessions': timetable.sessions.length,
        });
      } else if (step is _ScanGenericPageStep) {
        if (!vars.containsKey(step.input)) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'scan_generic_page 输入变量 ${step.input} 不存在',
          );
        }
        if (outputs.containsKey(step.saveAs)) {
          throw const PluginFailure('FLOW_INVALID', '输出名称重复');
        }
        final scanSources = _tableHtmlSources(vars[step.input]);
        final scan = GenericPageScanner.scanPages(
          scanSources,
          semesterId: step.semesterId.isEmpty
              ? ''
              : _interpolate(step.semesterId, vars),
          tableSelector: step.tableSelector,
          cellBlockSelector: step.cellBlockSelector,
        );
        vars[step.saveAs] = scan.toJson();
        broker.record('scan_generic_page', {
          'step': step.id,
          'tables': scan.tableCount,
          'courses': scan.courses.length,
          'sessions': scan.sessions.length,
          'grades': scan.grades.length,
          'exams': scan.exams.length,
        });
      } else if (step is _TextSectionsStep) {
        if (!vars.containsKey(step.input)) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'text_sections 输入变量 ${step.input} 不存在',
          );
        }
        if (outputs.containsKey(step.saveAs)) {
          throw const PluginFailure('FLOW_INVALID', '输出名称重复');
        }
        final rawSectionsText = vars[step.input];
        if (rawSectionsText is! String) {
          throw const PluginFailure(
            'FLOW_INPUT_INVALID',
            'text_sections 输入须为文本',
          );
        }
        if (rawSectionsText.length > kTextSectionsMaxInputChars) {
          throw const PluginFailure(
            'FLOW_INPUT_TOO_LARGE',
            'text_sections 输入超过 $kTextSectionsMaxInputChars 字符上限',
          );
        }
        final sections = splitTextSections(
          rawSectionsText,
          headingTitles: step.headingTitles,
          summaryAnchor: step.summaryAnchor,
          shortHeadingMaxChars: step.shortHeadingMaxChars,
          fallbackHeadingMaxChars: step.fallbackHeadingMaxChars,
          summaryMinChars: step.summaryMinChars,
          summaryMaxChars: step.summaryMaxChars,
        );
        vars[step.saveAs] = sections.toJson();
        // 只记录结构与长度，正文与摘要不进轨迹。
        broker.record('text_sections', {
          'step': step.id,
          'paragraphs': sections.paragraphs.length,
          'headings': sections.headingCount,
          'summaryLength': sections.summary.length,
        });
      } else if (step is _ParseHtmlRecordsStep) {
        if (!vars.containsKey(step.input)) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'parse_html_records 输入变量 ${step.input} 不存在',
          );
        }
        final sources = _tableHtmlSources(vars[step.input]);
        var totalLength = 0;
        for (final html in sources) {
          totalLength += html.length;
        }
        if (totalLength > 8 * 1024 * 1024) {
          throw const PluginFailure(
            'FLOW_INPUT_INVALID',
            'parse_html_records HTML 总量超过上限',
          );
        }
        final rows = <Map<String, Object?>>[];
        for (final html in sources) {
          final document = html_parser.parse(html);
          var items = <dom.Element>[];
          if (step.itemSelectors.isEmpty) {
            final root = document.body ?? document.documentElement;
            if (root != null) items = [root];
          } else {
            for (final selector in step.itemSelectors) {
              List<dom.Element> found;
              try {
                found = document.querySelectorAll(selector);
              } catch (_) {
                throw const PluginFailure(
                  'FLOW_INVALID',
                  'parse_html_records.itemSelector 无效',
                );
              }
              if (found.isNotEmpty) {
                items = found;
                break;
              }
            }
          }
          for (final item in items) {
            if (rows.length >= 5000) {
              throw const PluginFailure(
                'PARSER_RECORD_LIMIT',
                'parse_html_records 记录数超过上限',
              );
            }
            final row = <String, Object?>{};
            for (final entry in step.fields.entries) {
              final spec = entry.value;
              Object? extracted;
              var found = false;
              if (spec.selectors.isEmpty) {
                extracted = _extractHtmlRecordValue(item, spec);
                found = extracted is String && extracted.isNotEmpty;
              } else {
                for (final selector in spec.selectors) {
                  List<dom.Element> elements;
                  try {
                    elements = item.querySelectorAll(selector);
                  } catch (_) {
                    throw const PluginFailure(
                      'FLOW_INVALID',
                      'parse_html_records.field.selectors 无效',
                    );
                  }
                  for (final element in elements) {
                    final candidate = _extractHtmlRecordValue(element, spec);
                    if (candidate != null && candidate.isNotEmpty) {
                      extracted = candidate;
                      found = true;
                      break;
                    }
                  }
                  if (found) break;
                }
              }
              if (found && spec.regex != null) {
                final text = extracted is String
                    ? extracted
                    : _scalarText(extracted);
                final match = RegExp(spec.regex!).firstMatch(text);
                if (match == null || spec.group > match.groupCount) {
                  found = false;
                  extracted = null;
                } else {
                  final captured = match.group(spec.group);
                  if (captured == null ||
                      _normalizeTableText(captured).isEmpty) {
                    found = false;
                    extracted = null;
                  } else {
                    extracted = _normalizeTableText(captured);
                  }
                }
              }
              if (!found) {
                if (spec.hasDefault) {
                  extracted = spec.defaultValue;
                } else if (spec.optional) {
                  extracted = null;
                } else {
                  throw PluginFailure(
                    'PARSER_FIELD_MISSING',
                    '字段 ${entry.key} 缺失',
                  );
                }
              }
              row[entry.key] = extracted;
            }
            rows.add(row);
          }
        }
        if (rows.isEmpty && !step.allowEmpty) {
          throw const PluginFailure('PARSER_RECORD_NOT_FOUND', '未找到 HTML 记录');
        }
        vars[step.saveAs] = rows;
        broker.record('parse_html_records', {
          'step': step.id,
          'records': rows.length,
        });
      } else if (step is _AppendListStep) {
        final combined = <Object?>[];
        final seen = <String>{};
        for (final input in step.inputs) {
          if (!vars.containsKey(input) || vars[input] == null) continue;
          final raw = vars[input];
          if (raw is! List) {
            throw PluginFailure(
              'FLOW_INPUT_INVALID',
              'append_list 输入变量 $input 须为数组',
            );
          }
          for (final item in raw) {
            if (step.uniqueBy != null && item is Map) {
              final keyValue = item[step.uniqueBy];
              if (keyValue != null) {
                if (keyValue is Map || keyValue is List) {
                  throw const PluginFailure(
                    'FLOW_INPUT_INVALID',
                    'append_list.uniqueBy 字段须为标量',
                  );
                }
                if (!seen.add(keyValue.toString())) continue;
              }
            }
            if (combined.length >= 10000) {
              throw const PluginFailure(
                'FLOW_INPUT_INVALID',
                'append_list 结果超过行数上限',
              );
            }
            combined.add(item);
          }
        }
        vars[step.saveAs] = combined;
        broker.record('append_list', {
          'step': step.id,
          'count': combined.length,
        });
      } else if (step is _ExtractLinksStep) {
        if (!vars.containsKey(step.input)) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'extract_links 输入变量 ${step.input} 不存在',
          );
        }
        final raw = vars[step.input];
        if (raw is! String) {
          throw const PluginFailure(
            'FLOW_INPUT_INVALID',
            'extract_links 输入须为 HTML 文本',
          );
        }
        if (raw.length > 2 * 1024 * 1024) {
          throw const PluginFailure(
            'FLOW_INPUT_INVALID',
            'extract_links 输入超过上限',
          );
        }
        // baseUrl 必须是宿主可请求的 HTTPS 页面地址；候选链接按该页面
        // （及安全 `<base href>`）解析，只保留同源地址。
        final baseUri = _parseRequestUri(
          _interpolate(step.baseUrl, vars, uriEncode: true),
        );
        originOf(baseUri);
        final majorSpec = step.majorFilter;
        final major = majorSpec == null
            ? null
            : _MajorTarget.create(
                _interpolate(majorSpec.major, vars),
                majorSpec,
              );
        final links = _extractLinks(step, raw, baseUri, major: major);
        vars[step.saveAs] = links;
        broker.record('extract_links', {
          'step': step.id,
          'links': links.length,
        });
      } else if (step is _FetchUrlsStep) {
        if (!vars.containsKey(step.input)) {
          throw PluginFailure(
            'FLOW_VARIABLE_MISSING',
            'fetch_urls 输入变量 ${step.input} 不存在',
          );
        }
        final raw = vars[step.input];
        if (raw is! List) {
          throw const PluginFailure(
            'FLOW_INPUT_INVALID',
            'fetch_urls 输入须为 URL 数组',
          );
        }
        final headers = _resolveRequestHeaders(step.headers, vars);
        final pages = <Map<String, Object?>>[];
        var attempted = 0;
        var succeeded = 0;
        for (var i = 0; i < raw.length && pages.length < step.max; i++) {
          final item = raw[i];
          String rawUrl;
          var label = '';
          if (item is String) {
            rawUrl = item;
          } else if (item is Map) {
            final urlValue = item['url'];
            if (urlValue is! String) {
              throw const PluginFailure(
                'FLOW_INPUT_INVALID',
                'fetch_urls 输入项缺少 url',
              );
            }
            rawUrl = urlValue;
            final rawLabel = item['label'];
            if (rawLabel is String) label = rawLabel;
          } else {
            throw const PluginFailure('FLOW_INPUT_INVALID', 'fetch_urls 输入项无效');
          }
          final uri = Uri.tryParse(rawUrl);
          if (uri == null ||
              uri.scheme != 'https' ||
              uri.host.isEmpty ||
              uri.userInfo.isNotEmpty) {
            pages.add({
              'label': label,
              'url': rawUrl,
              'status': 0,
              'body': '',
              'finalUrl': '',
              'ok': false,
              'error': 'FLOW_URL_INVALID',
            });
            continue;
          }
          try {
            final response = await sendRequest(
              method: 'GET',
              url: uri,
              headers: headers,
            );
            attempted++;
            final ok = response.status >= 200 && response.status < 300;
            if (ok) succeeded++;
            pages.add({
              'label': label,
              'url': uri.toString(),
              'status': response.status,
              'body': response.body,
              'finalUrl': (response.finalUri ?? uri).toString(),
              'ok': ok,
              'error': ok ? '' : 'HTTP_STATUS',
            });
          } on PluginFailure catch (failure) {
            if (failure.code == 'FLOW_BUDGET_EXCEEDED' ||
                failure.code == 'PERMISSION_DENIED' ||
                failure.code == 'PERMISSION_ORIGIN_DENIED') {
              rethrow;
            }
            attempted++;
            pages.add({
              'label': label,
              'url': uri.toString(),
              'status': 0,
              'body': '',
              'finalUrl': '',
              'ok': false,
              'error': failure.code,
            });
          } catch (_) {
            attempted++;
            pages.add({
              'label': label,
              'url': uri.toString(),
              'status': 0,
              'body': '',
              'finalUrl': '',
              'ok': false,
              'error': 'TRANSPORT_ERROR',
            });
          }
        }
        vars[step.saveAs] = pages;
        broker.record('fetch_urls', {
          'step': step.id,
          'requests': attempted,
          'ok': succeeded,
        });
      } else if (step is _HttpPagesStep) {
        final headers = _resolveRequestHeaders(step.headers, vars);
        final pages = <String>[];
        final totalRegex = step.totalPattern == null
            ? null
            : RegExp(step.totalPattern!);
        final fallbackRegex = step.totalFallbackPattern == null
            ? null
            : RegExp(step.totalFallbackPattern!);
        int? readTotal(String body) {
          if (totalRegex == null) return null;
          final match = totalRegex.firstMatch(body);
          if (match == null) return null;
          final raw = match.groupCount >= 1 ? match.group(1) : null;
          final value = raw == null ? null : int.tryParse(raw);
          if (value == null) {
            throw const PluginFailure('FLOW_RESPONSE_INVALID', '分页总数格式无效');
          }
          // 总数 0 是合法结果（该学年学期没有记录），不是协议错误：
          // 以前这里按非法值抛错，会让「全量同步」在第一个空学期整源失败。
          if (value < 1) return 1;
          return value;
        }

        /// 末页兜底：页体里只给「末页」链接 `page.pageNum=N` 时按 N+1 计总页数。
        ///
        /// 只在声明了 `nextUrlTemplate`（确实要翻页）、且 `totalPattern` 未命中时
        /// 生效；值非法或缺失一律返回 null，交给「没有更多页」处理，绝不放大页数。
        int? readFallbackTotal(String body) {
          if (fallbackRegex == null || step.nextUrlTemplate == null) {
            return null;
          }
          final match = fallbackRegex.firstMatch(body);
          if (match == null) return null;
          final raw = match.groupCount >= 1 ? match.group(1) : null;
          final value = raw == null ? null : int.tryParse(raw);
          if (value == null || value < 1) return null;
          return value + 1;
        }

        int? readAnyTotal(String body) =>
            readTotal(body) ?? readFallbackTotal(body);

        Future<String> fetchPage(int page, Uri uri) async {
          final response = await sendRequest(
            method: 'GET',
            url: uri,
            headers: headers,
          );
          if (response.status < 200 || response.status >= 300) {
            throw PluginFailure(
              'FLOW_HTTP_STATUS',
              '步骤 ${step.id} 第 $page 页返回状态 ${response.status}',
            );
          }
          return response.body;
        }

        var body = await fetchPage(
          1,
          _parseRequestUri(_interpolate(step.firstUrl, vars, uriEncode: true)),
        );
        pages.add(body);
        var total = readAnyTotal(body);
        var stop =
            _containsAnyMarker(body, step.stopIfContainsAny) ||
            (total != null && total <= 1);
        var page = step.pageStart;
        while (!stop && page <= step.maxPages) {
          final pageVars = <String, Object?>{...vars, 'page': '$page'};
          final nextUri = _parseRequestUri(
            _interpolate(step.nextUrlTemplate!, pageVars, uriEncode: true),
          );
          body = await fetchPage(page, nextUri);
          pages.add(body);
          total ??= readAnyTotal(body);
          stop =
              _containsAnyMarker(body, step.stopIfContainsAny) ||
              (total != null && page >= total);
          page++;
        }
        if (step.savePagesAs != null) {
          vars[step.savePagesAs!] = pages;
        }
        if (step.saveHtmlAs != null) {
          vars[step.saveHtmlAs!] = pages.join('\n');
        }
        if (step.saveCountAs != null) {
          vars[step.saveCountAs!] = pages.length;
        }
        broker.record('http_pages', {'step': step.id, 'pages': pages.length});
      }
    }
    await observe(program.length, program.length, '');
    return FlowResult(outputs: Map.unmodifiable(outputs));
  }
}

void _applySessionVars(Map<String, Object?> vars, Map<String, Object?> fields) {
  for (final key in const [
    'authState',
    'authPhoneMasked',
    'authLastAtText',
    'authLastAtIso',
    'needsReauth',
    'authenticated',
  ]) {
    if (fields.containsKey(key)) vars[key] = fields[key];
  }
}

/// 条件步骤的真值判定（captcha.whenVar 一类）。
///
/// 变量缺失视为流程写错（抛 FLOW_VARIABLE_MISSING，与其它步骤引用变量的口径一致）；
/// 布尔 true、非零数字、文本 true/1（忽略大小写与首尾空白）为真，其余一律为假。
bool _flowTruthyVar(Map<String, Object?> vars, String name, String path) {
  if (!vars.containsKey(name)) {
    throw PluginFailure('FLOW_VARIABLE_MISSING', '$path 变量不存在：$name');
  }
  final value = vars[name];
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final text = value.trim().toLowerCase();
    return text == 'true' || text == '1';
  }
  return false;
}

List<Map<String, Object?>> _gradeRowsFrom(
  Object? raw,
  String inputVar,
  String op,
) => _objectRowsFrom(raw, inputVar, op, '成绩记录');

List<Map<String, Object?>> _objectRowsFrom(
  Object? raw,
  String inputVar,
  String op,
  String label, {
  int maxRows = 5000,
}) {
  if (raw == null) {
    throw PluginFailure('FLOW_VARIABLE_MISSING', '$op 输入变量 $inputVar 不存在');
  }
  if (raw is! List) {
    throw PluginFailure('FLOW_INPUT_INVALID', '$op 输入须为$label数组');
  }
  if (raw.length > maxRows) {
    throw PluginFailure('FLOW_INPUT_INVALID', '$op 行数超过上限');
  }
  final rows = <Map<String, Object?>>[];
  for (final item in raw) {
    if (item is Map) {
      rows.add({
        for (final entry in item.entries) entry.key.toString(): entry.value,
      });
    } else {
      throw PluginFailure('FLOW_INPUT_INVALID', '$op $label须为对象');
    }
  }
  return rows;
}

List<Map<String, Object?>> _planCoursesOf(
  Map<String, Object?>? plan,
  String field,
) {
  final raw = plan == null ? null : plan[field];
  if (raw == null) return const <Map<String, Object?>>[];
  final rows = _objectRowsFrom(
    raw,
    field,
    'plan_lookup',
    '方案课程',
    maxRows: 2000,
  );
  return rows;
}

// 链接发现、PDF/下载信号与专业过滤的结构化实现见
// declarative_flow_helpers.dart 的 `_extractLinks`。
