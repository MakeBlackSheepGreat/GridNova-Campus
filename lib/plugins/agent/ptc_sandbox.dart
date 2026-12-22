/// P9 PTC 风格受限程序：工具调用的声明式指令 AST 与宿主沙箱。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'agent_security.dart';
import 'agent_types.dart';

const String kPtcProgramFormat = 'gridnova.ptc.program';
const int kPtcProgramVersion = 1;
const int kPtcMaxProgramChars = 64 * 1024;
const Object _ptcCancelledMarker = Object();

class PtcProgramException implements Exception {
  const PtcProgramException(this.code, this.message);
  final String code;
  final String message;
  @override
  String toString() => 'PtcProgramException($code): $message';
}

class PtcProgram {
  PtcProgram._(this._instructions, this._instructionCount);
  final List<Map<String, dynamic>> _instructions;
  final int _instructionCount;
  int get instructionCount => _instructionCount;

  static PtcProgram parse(String source) {
    if (source.length > kPtcMaxProgramChars) {
      throw const PtcProgramException('PROGRAM_TOO_LARGE', 'PTC 程序超过大小上限');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException {
      throw const PtcProgramException(
        'PROGRAM_JSON_INVALID',
        'PTC 程序须为有效的 JSON 指令',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const PtcProgramException('PROGRAM_INVALID', 'PTC 程序顶层须为对象');
    }
    _exact(decoded, const {
      'format',
      'version',
      'instructions',
    }, 'PROGRAM_INVALID');
    if (decoded['format'] != kPtcProgramFormat ||
        decoded['version'] != kPtcProgramVersion) {
      throw const PtcProgramException(
        'PROGRAM_VERSION_UNSUPPORTED',
        '不支持的 PTC 程序格式或版本',
      );
    }
    final raw = decoded['instructions'];
    if (raw is! List || raw.isEmpty || raw.length > 512) {
      throw const PtcProgramException(
        'PROGRAM_INVALID',
        'instructions 须为 1..512 项数组',
      );
    }
    var count = 0;
    void countOne() {
      count++;
      if (count > 512) {
        throw const PtcProgramException('PROGRAM_TOO_LARGE', 'PTC 指令总数超过上限');
      }
    }

    final top = _parseBlock(raw, allowReturn: true, depth: 0, count: countOne);
    if (top.last['op'] != 'return') {
      throw const PtcProgramException('PROGRAM_INVALID', '顶层最后一条指令须为 return');
    }
    return PtcProgram._(top, count);
  }

  static List<Map<String, dynamic>> _parseBlock(
    List<dynamic> raw, {
    required bool allowReturn,
    required int depth,
    required void Function() count,
  }) {
    if (depth > 8) {
      throw const PtcProgramException('PROGRAM_INVALID', '嵌套层级超过上限');
    }
    final out = <Map<String, dynamic>>[];
    for (var i = 0; i < raw.length; i++) {
      final item = raw[i];
      if (item is! Map<String, dynamic>) {
        throw const PtcProgramException('PROGRAM_INVALID', '指令须为对象');
      }
      count();
      final op = item['op'];
      switch (op) {
        case 'let':
          _exact(item, const {'op', 'name', 'value'}, 'PROGRAM_INVALID');
          _identifier(item['name']);
          _validateExpr(item['value']);
        case 'push':
          _exact(item, const {'op', 'name', 'value'}, 'PROGRAM_INVALID');
          _identifier(item['name']);
          _validateExpr(item['value']);
        case 'call':
          _exact(item, const {
            'op',
            'tool',
            'arguments',
            'saveAs',
          }, 'PROGRAM_INVALID');
          if (item['tool'] is! String ||
              !RegExp(
                r'^[a-z][a-zA-Z0-9_.-]{0,63}$',
              ).hasMatch(item['tool'] as String)) {
            throw const PtcProgramException('PROGRAM_INVALID', '工具名无效');
          }
          _identifier(item['saveAs']);
          if (item['arguments'] is! Map<String, dynamic>) {
            throw const PtcProgramException(
              'PROGRAM_INVALID',
              'call arguments 须为对象',
            );
          }
          _validateExpr(item['arguments']);
        case 'if':
          if (!item.containsKey('else')) {
            _exact(item, const {'op', 'condition', 'then'}, 'PROGRAM_INVALID');
          }
          if (item.containsKey('else')) {
            _exact(item, const {
              'op',
              'condition',
              'then',
              'else',
            }, 'PROGRAM_INVALID');
          }
          _validateExpr(item['condition']);
          for (final branch in ['then', 'else']) {
            final rawBranch = item[branch];
            if (rawBranch == null && branch == 'else') continue;
            if (rawBranch is! List) {
              throw const PtcProgramException('PROGRAM_INVALID', 'if 分支须为指令数组');
            }
            _parseBlock(
              rawBranch,
              allowReturn: false,
              depth: depth + 1,
              count: count,
            );
          }
        case 'foreach':
          _exact(
            item,
            const {'op', 'items', 'item', 'steps'},
            'PROGRAM_INVALID',
            optional: const {'index', 'maxIterations'},
          );
          _validateExpr(item['items']);
          _identifier(item['item']);
          if (item.containsKey('index')) _identifier(item['index']);
          if (item.containsKey('maxIterations')) {
            final max = item['maxIterations'];
            if (max is! int || max <= 0 || max > 10000) {
              throw const PtcProgramException(
                'PROGRAM_INVALID',
                'maxIterations 无效',
              );
            }
          }
          final steps = item['steps'];
          if (steps is! List) {
            throw const PtcProgramException(
              'PROGRAM_INVALID',
              'foreach.steps 须为指令数组',
            );
          }
          _parseBlock(
            steps,
            allowReturn: false,
            depth: depth + 1,
            count: count,
          );
        case 'return':
          if (!allowReturn || i != raw.length - 1) {
            throw const PtcProgramException(
              'PROGRAM_INVALID',
              'return 只能位于顶层最后一条',
            );
          }
          _exact(item, const {'op', 'value'}, 'PROGRAM_INVALID');
          _validateExpr(item['value']);
        default:
          throw const PtcProgramException('PROGRAM_UNKNOWN_OP', '不支持的 PTC 指令');
      }
      out.add(item);
    }
    return out;
  }

  static void _validateExpr(Object? expr, [int depth = 0]) {
    if (depth > 24) {
      throw const PtcProgramException('PROGRAM_INVALID', '表达式层级超过上限');
    }
    if (expr == null || expr is String || expr is bool || expr is num) return;
    if (expr is List) {
      for (final item in expr) {
        _validateExpr(item, depth + 1);
      }
      return;
    }
    if (expr is! Map<String, dynamic>) {
      throw const PtcProgramException('PROGRAM_INVALID', '表达式类型不受支持');
    }
    final dollarKeys = expr.keys.where((key) => key.startsWith(r'$')).toList();
    if (dollarKeys.isEmpty) {
      for (final value in expr.values) {
        _validateExpr(value, depth + 1);
      }
      return;
    }
    if (dollarKeys.length != 1 || expr.length != 1) {
      throw const PtcProgramException('PROGRAM_INVALID', '表达式节点只能包含一个美元符号操作符');
    }
    final op = dollarKeys.single;
    final arg = expr[op];
    if (op == r'$var') {
      _identifier(arg);
    } else if (op == r'$get') {
      if (arg is! String ||
          !RegExp(
            r'^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z0-9_]+)*$',
          ).hasMatch(arg)) {
        throw const PtcProgramException('PROGRAM_INVALID', '\$get 路径无效');
      }
    } else if (op == r'$literal') {
      // 原样数据：不将其中保留键（例如声明式流程的 $var 模板）当表达式。
      return;
    } else if (op == r'$not' || op == r'$len') {
      _validateExpr(arg, depth + 1);
    } else if (op == r'$eq' || op == r'$in') {
      if (arg is! List || arg.length != 2) {
        throw const PtcProgramException('PROGRAM_INVALID', '该表达式须有两个参数');
      }
      _validateExpr(arg[0], depth + 1);
      _validateExpr(arg[1], depth + 1);
    } else if (op == r'$and' || op == r'$or') {
      if (arg is! List) {
        throw const PtcProgramException('PROGRAM_INVALID', '该表达式须为数组');
      }
      for (final item in arg) {
        _validateExpr(item, depth + 1);
      }
    } else {
      throw const PtcProgramException('PROGRAM_UNKNOWN_EXPR', '不支持的表达式操作符');
    }
  }

  static void _exact(
    Map<String, dynamic> json,
    Set<String> required,
    String code, {
    Set<String> optional = const {},
  }) {
    final allowed = {...required, ...optional};
    if (!required.every(json.containsKey) ||
        json.keys.any((key) => !allowed.contains(key))) {
      throw PtcProgramException(code, '指令字段不符合 PTC v1');
    }
  }

  static void _identifier(Object? value) {
    if (value is! String ||
        !RegExp(r'^[a-z][a-zA-Z0-9_]{0,31}$').hasMatch(value)) {
      throw const PtcProgramException('PROGRAM_INVALID', '变量名无效');
    }
  }
}

class PtcBudget {
  const PtcBudget({
    this.maxInstructions = 512,
    this.maxToolCalls = 24,
    this.maxLoopIterations = 200,
    this.maxValueBytes = 256 * 1024,
    this.timeout = const Duration(seconds: 45),
  });
  final int maxInstructions;
  final int maxToolCalls;
  final int maxLoopIterations;
  final int maxValueBytes;
  final Duration timeout;
}

enum PtcRunStatus {
  completed,
  instructionLimit,
  toolLimit,
  iterationLimit,
  timeout,
  cancelled,
  failed,
}

class PtcRunResult {
  const PtcRunResult({
    required this.status,
    this.value,
    required this.toolCalls,
    required this.instructions,
    required this.iterations,
    this.errorCode,
    required this.trace,
  });
  final PtcRunStatus status;
  final Object? value;
  final int toolCalls;
  final int instructions;
  final int iterations;
  final String? errorCode;
  final List<Map<String, Object?>> trace;
}

class _Abort implements Exception {
  const _Abort(this.status, this.code);
  final PtcRunStatus status;
  final String code;
}

class PtcSandbox {
  const PtcSandbox({
    required this.tools,
    this.budget = const PtcBudget(),
    this.redactor,
    this.security,
  });

  final AgentToolRegistry tools;
  final PtcBudget budget;
  final SecretRedactor? redactor;
  final HostSecurityPipeline? security;

  Future<PtcRunResult> run(
    PtcProgram program, {
    Map<String, Object?> initialVariables = const {},
    AgentCancellation? cancellation,
  }) async {
    final cancel = cancellation ?? AgentCancellation();
    final variables = <String, Object?>{
      for (final entry in initialVariables.entries)
        entry.key: _cloneJson(entry.value),
    };
    final trace = <Map<String, Object?>>[];
    final stopwatch = Stopwatch()..start();
    var toolCalls = 0;
    var instructions = 0;
    var iterations = 0;
    var status = PtcRunStatus.completed;
    String? errorCode;
    Object? returnValue;

    Duration remaining() {
      final left = budget.timeout - stopwatch.elapsed;
      return left.isNegative ? Duration.zero : left;
    }

    void tick() {
      if (cancel.isCancelled) {
        throw const _Abort(PtcRunStatus.cancelled, 'CANCELLED');
      }
      if (remaining() <= Duration.zero) {
        throw const _Abort(PtcRunStatus.timeout, 'TIMEOUT');
      }
      instructions++;
      if (instructions > math.min(budget.maxInstructions, 4096)) {
        throw const _Abort(PtcRunStatus.instructionLimit, 'INSTRUCTION_LIMIT');
      }
    }

    Future<void> execute(List<Map<String, dynamic>> block) async {
      for (final item in block) {
        tick();
        final op = item['op'];
        if (op == 'let') {
          variables[item['name'] as String] = _cloneJson(
            _eval(item['value'], variables),
          );
          trace.add({'op': 'let', 'name': item['name']});
        } else if (op == 'push') {
          final name = item['name'] as String;
          final target = variables[name];
          if (target is! List) {
            throw const _Abort(PtcRunStatus.failed, 'VARIABLE_NOT_LIST');
          }
          target.add(_cloneJson(_eval(item['value'], variables)));
          trace.add({'op': 'push', 'name': name});
        } else if (op == 'call') {
          if (toolCalls >= budget.maxToolCalls) {
            throw const _Abort(PtcRunStatus.toolLimit, 'TOOL_LIMIT');
          }
          toolCalls++;
          final name = item['tool'] as String;
          final tool = tools[name];
          if (tool == null) {
            throw const _Abort(PtcRunStatus.failed, 'TOOL_UNAVAILABLE');
          }
          final rawArgs = _eval(item['arguments'], variables);
          if (rawArgs is! Map) {
            throw const _Abort(PtcRunStatus.failed, 'TOOL_ARGUMENTS_INVALID');
          }
          final args = <String, Object?>{
            for (final entry in rawArgs.entries)
              entry.key.toString(): _cloneJson(entry.value),
          };
          if (security != null) {
            final verdict = await security!.authorizeTool(
              AgentToolCall(id: 'ptc-$toolCalls', name: name, arguments: args),
            );
            if (!verdict.allowed) {
              throw _Abort(
                PtcRunStatus.failed,
                verdict.code ?? HostSecurityPipeline.blockedToolCode,
              );
            }
          }
          Object? value;
          try {
            final rawValue = await Future.any<Object?>([
              tool.call(args),
              cancel.whenCancelled.then((_) => _ptcCancelledMarker),
            ]).timeout(remaining());
            if (identical(rawValue, _ptcCancelledMarker)) {
              throw const _Abort(PtcRunStatus.cancelled, 'CANCELLED');
            }
            value = rawValue;
          } on TimeoutException {
            throw const _Abort(PtcRunStatus.timeout, 'TIMEOUT');
          } on _Abort {
            rethrow;
          } on AgentException catch (error) {
            errorCode = error.code;
            throw const _Abort(PtcRunStatus.failed, 'TOOL_EXECUTION_FAILED');
          } catch (_) {
            throw const _Abort(PtcRunStatus.failed, 'TOOL_EXECUTION_FAILED');
          }
          if (cancel.isCancelled) {
            throw const _Abort(PtcRunStatus.cancelled, 'CANCELLED');
          }
          final effectiveRedactor = security?.redactor ?? redactor;
          final safe = _cloneJson(
            effectiveRedactor?.redactValue(value) ?? value,
          );
          final encoded = jsonEncode(safe);
          if (encoded.length > budget.maxValueBytes) {
            throw const _Abort(PtcRunStatus.failed, 'VALUE_TOO_LARGE');
          }
          if (security != null) {
            final verdict = await security!.checkOutput(encoded);
            if (!verdict.allowed) {
              throw _Abort(
                PtcRunStatus.failed,
                verdict.code ?? HostSecurityPipeline.blockedOutputCode,
              );
            }
          }
          variables[item['saveAs'] as String] = safe;
          trace.add({'op': 'call', 'tool': name});
        } else if (op == 'if') {
          final condition = _eval(item['condition'], variables);
          if (condition is! bool) {
            throw const _Abort(PtcRunStatus.failed, 'CONDITION_NOT_BOOL');
          }
          final branch =
              (condition ? item['then'] : item['else']) as List<dynamic>?;
          if (branch != null) {
            await execute(branch.cast<Map<String, dynamic>>());
          }
        } else if (op == 'foreach') {
          final rawItems = _eval(item['items'], variables);
          if (rawItems is! List) {
            throw const _Abort(PtcRunStatus.failed, 'ITEMS_NOT_LIST');
          }
          final localMax = item['maxIterations'] as int?;
          if (localMax != null && rawItems.length > localMax) {
            throw const _Abort(PtcRunStatus.failed, 'LOOP_LIMIT_EXCEEDED');
          }
          final itemName = item['item'] as String;
          final indexName = item['index'] as String?;
          final hadItem = variables.containsKey(itemName);
          final oldItem = variables[itemName];
          final hadIndex =
              indexName != null && variables.containsKey(indexName);
          final oldIndex = indexName == null ? null : variables[indexName];
          try {
            for (var index = 0; index < rawItems.length; index++) {
              iterations++;
              if (iterations > budget.maxLoopIterations) {
                throw const _Abort(
                  PtcRunStatus.iterationLimit,
                  'ITERATION_LIMIT',
                );
              }
              variables[itemName] = _cloneJson(rawItems[index]);
              if (indexName != null) variables[indexName] = index;
              await execute(
                (item['steps'] as List).cast<Map<String, dynamic>>(),
              );
            }
          } finally {
            if (hadItem) {
              variables[itemName] = oldItem;
            } else {
              variables.remove(itemName);
            }
            if (indexName != null) {
              if (hadIndex) {
                variables[indexName] = oldIndex;
              } else {
                variables.remove(indexName);
              }
            }
          }
        } else if (op == 'return') {
          returnValue = _jsonValue(_eval(item['value'], variables));
          final encoded = jsonEncode(returnValue);
          if (encoded.length > budget.maxValueBytes) {
            throw const _Abort(PtcRunStatus.failed, 'VALUE_TOO_LARGE');
          }
        } else {
          throw const _Abort(PtcRunStatus.failed, 'PROGRAM_INVALID');
        }
      }
    }

    try {
      await execute(program._instructions);
      if (returnValue == null && program._instructions.last['op'] != 'return') {
        throw const _Abort(PtcRunStatus.failed, 'NO_RESULT');
      }
    } on _Abort catch (abort) {
      status = abort.status;
      errorCode ??= abort.code;
      returnValue = null;
    } catch (_) {
      status = PtcRunStatus.failed;
      errorCode ??= 'PROGRAM_EXECUTION_FAILED';
      returnValue = null;
    }
    return PtcRunResult(
      status: status,
      value: returnValue,
      toolCalls: toolCalls,
      instructions: instructions,
      iterations: iterations,
      errorCode: errorCode,
      trace: List.unmodifiable(trace),
    );
  }
}

Object? _eval(Object? expr, Map<String, Object?> variables) {
  if (expr == null || expr is String || expr is bool || expr is num) {
    return expr;
  }
  if (expr is List) return [for (final item in expr) _eval(item, variables)];
  if (expr is! Map<String, dynamic>) {
    throw const _Abort(PtcRunStatus.failed, 'EXPRESSION_INVALID');
  }
  if (expr.isNotEmpty && expr.keys.first.startsWith(r'$')) {
    final op = expr.keys.single;
    final arg = expr[op];
    if (op == r'$literal') {
      return _cloneJson(arg);
    }
    if (op == r'$var') {
      final name = arg as String;
      if (!variables.containsKey(name)) {
        throw const _Abort(PtcRunStatus.failed, 'VARIABLE_NOT_FOUND');
      }
      return variables[name];
    }
    if (op == r'$get') {
      final parts = (arg as String).split('.');
      if (!variables.containsKey(parts.first)) {
        throw const _Abort(PtcRunStatus.failed, 'VARIABLE_NOT_FOUND');
      }
      Object? current = variables[parts.first];
      for (final part in parts.skip(1)) {
        if (current is Map && current.containsKey(part)) {
          current = current[part];
        } else if (current is List && RegExp(r'^[0-9]+$').hasMatch(part)) {
          final index = int.parse(part);
          if (index >= current.length) {
            throw const _Abort(PtcRunStatus.failed, 'VALUE_PATH_NOT_FOUND');
          }
          current = current[index];
        } else {
          throw const _Abort(PtcRunStatus.failed, 'VALUE_PATH_NOT_FOUND');
        }
      }
      return current;
    }
    if (op == r'$eq') {
      final args = arg as List;
      return _deepEquals(_eval(args[0], variables), _eval(args[1], variables));
    }
    if (op == r'$in') {
      final args = arg as List;
      final needle = _eval(args[0], variables);
      final haystack = _eval(args[1], variables);
      if (haystack is! List) {
        throw const _Abort(PtcRunStatus.failed, 'EXPRESSION_TYPE_ERROR');
      }
      return haystack.any((item) => _deepEquals(needle, item));
    }
    if (op == r'$not') {
      final value = _eval(arg, variables);
      if (value is! bool) {
        throw const _Abort(PtcRunStatus.failed, 'EXPRESSION_TYPE_ERROR');
      }
      return !value;
    }
    if (op == r'$and' || op == r'$or') {
      final args = arg as List;
      var result = op == r'$and';
      for (final item in args) {
        final value = _eval(item, variables);
        if (value is! bool) {
          throw const _Abort(PtcRunStatus.failed, 'EXPRESSION_TYPE_ERROR');
        }
        result = op == r'$and' ? result && value : result || value;
      }
      return result;
    }
    if (op == r'$len') {
      final value = _eval(arg, variables);
      if (value is String) return value.length;
      if (value is List) return value.length;
      if (value is Map) return value.length;
      throw const _Abort(PtcRunStatus.failed, 'EXPRESSION_TYPE_ERROR');
    }
    throw const _Abort(PtcRunStatus.failed, 'EXPRESSION_INVALID');
  }
  return {
    for (final entry in expr.entries) entry.key: _eval(entry.value, variables),
  };
}

bool _deepEquals(Object? a, Object? b) {
  if (a == b) return true;
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_deepEquals(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key) ||
          !_deepEquals(entry.value, b[entry.key])) {
        return false;
      }
    }
    return true;
  }
  return false;
}

Object? _cloneJson(Object? value) => _jsonValue(value);

Object? _jsonValue(Object? value, [int depth = 0]) {
  if (depth > 32) throw const _Abort(PtcRunStatus.failed, 'VALUE_TOO_DEEP');
  if (value == null || value is String || value is bool || value is int) {
    return value;
  }
  if (value is double && value.isFinite) return value;
  if (value is List) {
    return [for (final item in value) _jsonValue(item, depth + 1)];
  }
  if (value is Map) {
    return {
      for (final entry in value.entries)
        entry.key.toString(): _jsonValue(entry.value, depth + 1),
    };
  }
  throw const _Abort(PtcRunStatus.failed, 'VALUE_NOT_JSON');
}
