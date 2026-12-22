/// 插件声明式 Agent 动作契约与宿主参数校验。
///
/// 插件只声明动作名称、风险与 JSON Schema；执行器由宿主提供。
/// 该库不访问文件、Shell 或进程，也不允许任意脚本。
library;

import 'agent_types.dart';

class AgentActionSpec {
  const AgentActionSpec({
    required this.name,
    required this.title,
    required this.description,
    required this.ownerPluginId,
    required this.mutatesState,
    required this.inputSchema,
  });

  final String name;
  final String title;
  final String description;
  final String ownerPluginId;
  final bool mutatesState;
  final Map<String, Object?> inputSchema;

  AgentToolDefinition toDefinition() => AgentToolDefinition(
    name: name,
    description: '$title：$description',
    inputSchema: inputSchema,
    mutatesState: mutatesState,
  );
}

/// 仅执行宿主提供的处理器；调用前强制校验参数 schema。
class AgentActionTool implements AgentTool {
  AgentActionTool({
    required this.spec,
    required Future<Object?> Function(Map<String, Object?> arguments) execute,
  }) : _execute = execute;

  final AgentActionSpec spec;
  final Future<Object?> Function(Map<String, Object?> arguments) _execute;

  @override
  AgentToolDefinition get definition => spec.toDefinition();

  @override
  Future<Object?> call(Map<String, Object?> arguments) async {
    validateAgentArguments(spec.inputSchema, arguments, name: spec.name);
    return _execute(arguments);
  }
}

/// 对宿主动作使用的 JSON Schema 子集做严格校验；失败抛出 TOOL_ARGUMENT_INVALID。
/// 支持 object/string/integer/number/boolean/array，以及 required、enum、
/// minimum、maximum、minLength、maxLength、minItems、maxItems、additionalProperties=false。
void validateAgentArguments(
  Map<String, Object?> schema,
  Map<String, Object?> arguments, {
  required String name,
}) {
  Never fail(String message) =>
      throw AgentException('TOOL_ARGUMENT_INVALID', '$name: $message');

  void validate(Object? value, Map<String, Object?> rule, String path) {
    final type = rule['type'];
    if (type == 'object') {
      if (value is! Map) fail('$path 须为对象');
      final properties = rule['properties'];
      final props = properties is Map ? properties : const {};
      final required = rule['required'];
      if (required is List) {
        for (final key in required) {
          if (!value.containsKey(key)) fail('$path 缺少必填字段 $key');
        }
      }
      if (rule['additionalProperties'] == false) {
        for (final key in value.keys) {
          if (!props.containsKey(key)) fail('$path 含有未声明字段 $key');
        }
      }
      for (final entry in props.entries) {
        if (!value.containsKey(entry.key)) continue;
        final child = entry.value;
        if (child is! Map) continue;
        validate(
          value[entry.key],
          child.cast<String, Object?>(),
          '$path.${entry.key}',
        );
      }
      return;
    }
    if (type == 'string') {
      if (value is! String) fail('$path 须为字符串');
      final min = rule['minLength'];
      final max = rule['maxLength'];
      if (min is int && value.length < min) fail('$path 长度不足');
      if (max is int && value.length > max) fail('$path 过长');
    } else if (type == 'integer') {
      if (value is! int) fail('$path 须为整数');
    } else if (type == 'number') {
      if (value is! num) fail('$path 须为数字');
    } else if (type == 'boolean') {
      if (value is! bool) fail('$path 须为布尔值');
    } else if (type == 'array') {
      if (value is! List) fail('$path 须为数组');
      final min = rule['minItems'];
      final max = rule['maxItems'];
      if (min is int && value.length < min) fail('$path 项数不足');
      if (max is int && value.length > max) fail('$path 项数过多');
      final items = rule['items'];
      if (items is Map) {
        for (var i = 0; i < value.length; i++) {
          validate(value[i], items.cast<String, Object?>(), '$path[$i]');
        }
      }
    }
    if (rule['enum'] is List && !(rule['enum'] as List).contains(value)) {
      fail('$path 不在允许取值中');
    }
    if (value is num) {
      final min = rule['minimum'];
      final max = rule['maximum'];
      if (min is num && value < min) fail('$path 小于下限 $min');
      if (max is num && value > max) fail('$path 大于上限 $max');
    }
  }

  validate(arguments, schema, r'$');
}
