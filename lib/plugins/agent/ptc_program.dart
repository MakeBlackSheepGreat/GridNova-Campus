part of 'ptc_sandbox.dart';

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
