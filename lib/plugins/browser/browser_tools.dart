/// P8 只读网页取数工具协议：由宿主注入浏览器会话实现，模型/插件只拿工具接口。
library;

import 'dart:convert';

import '../agent/agent_types.dart';

abstract interface class BrowserReadSession {
  Future<Map<String, Object?>> snapshot();
  Future<Map<String, Object?>> queryText(String selector);
  Future<Map<String, Object?>> readTable(String selector);
}

class BrowserReadOnlyTools {
  static const int maxSelectorChars = 256;
  static const int maxResultBytes = 256 * 1024;

  static String validateSelector(String raw) {
    final selector = raw.trim();
    if (selector.isEmpty ||
        selector.length > maxSelectorChars ||
        RegExp(r'[\x00-\x1f\x7f]').hasMatch(selector)) {
      throw const AgentException('BROWSER_TOOL_ARGUMENTS_INVALID', '选择器参数无效');
    }
    return selector;
  }

  static AgentToolRegistry registry(BrowserReadSession session) =>
      AgentToolRegistry.fromTools([
        _BrowserReadTool(
          name: 'browser.snapshot',
          description: '读取当前页面标题、地址、可见文本摘要、标题与链接；只读',
          schema: const {
            'type': 'object',
            'properties': {},
            'additionalProperties': false,
          },
          invoke: (_, _) => session.snapshot(),
        ),
        _BrowserReadTool(
          name: 'browser.queryText',
          description: '按 CSS 选择器读取第一个匹配元素的文本，仅只读',
          schema: const {
            'type': 'object',
            'properties': {
              'selector': {'type': 'string', 'maxLength': maxSelectorChars},
            },
            'required': ['selector'],
            'additionalProperties': false,
          },
          invoke: (_, selector) => session.queryText(selector),
        ),
        _BrowserReadTool(
          name: 'browser.readTable',
          description: '按 CSS 选择器读取第一个匹配表格的表头与数据行，仅只读',
          schema: const {
            'type': 'object',
            'properties': {
              'selector': {'type': 'string', 'maxLength': maxSelectorChars},
            },
            'required': ['selector'],
            'additionalProperties': false,
          },
          invoke: (_, selector) => session.readTable(selector),
        ),
      ]);
}

class _BrowserReadTool implements ReadOnlyAgentTool {
  _BrowserReadTool({
    required this.name,
    required this.description,
    required this.schema,
    required this.invoke,
  });
  final String name;
  final String description;
  final Map<String, Object?> schema;
  final Future<Map<String, Object?>> Function(
    Map<String, Object?> args,
    String selector,
  )
  invoke;

  @override
  AgentToolDefinition get definition => AgentToolDefinition(
    name: name,
    description: description,
    inputSchema: schema,
  );

  @override
  Future<Object?> call(Map<String, Object?> arguments) async {
    String selector = '';
    if (name == 'browser.snapshot') {
      if (arguments.isNotEmpty) {
        throw const AgentException(
          'BROWSER_TOOL_ARGUMENTS_INVALID',
          '页面快照不接受参数',
        );
      }
    } else {
      final raw = arguments['selector'];
      if (arguments.length != 1 || raw is! String) {
        throw const AgentException('BROWSER_TOOL_ARGUMENTS_INVALID', '选择器参数无效');
      }
      selector = BrowserReadOnlyTools.validateSelector(raw);
    }
    try {
      final result = await invoke(arguments, selector);
      final encoded = jsonEncode(result);
      if (encoded.length > BrowserReadOnlyTools.maxResultBytes) {
        throw const AgentException(
          'BROWSER_TOOL_RESULT_TOO_LARGE',
          '页面读数超过宿主上限',
        );
      }
      return result;
    } on AgentException {
      rethrow;
    } catch (_) {
      throw const AgentException('BROWSER_TOOL_FAILED', '浏览器只读取数失败，原始错误已隐藏');
    }
  }
}
