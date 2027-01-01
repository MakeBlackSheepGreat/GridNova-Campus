/// 格子 AI Agent 基础循环的规范化模型、受控工具与预算结果类型。
///
/// 该库刻意不导入 dart:io、进程或文件 API；Agent 只能调用宿主显式
/// 注册的读工具与插件声明动作，所有写副作用由宿主执行并受安全管线约束。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

enum AgentProvider { openai, anthropic, deepseek }

class AgentUsage {
  const AgentUsage({this.inputTokens = 0, this.outputTokens = 0});
  final int inputTokens;
  final int outputTokens;
  int get total => inputTokens + outputTokens;
  AgentUsage operator +(AgentUsage other) => AgentUsage(
    inputTokens: inputTokens + other.inputTokens,
    outputTokens: outputTokens + other.outputTokens,
  );
}

class AgentToolCall {
  const AgentToolCall({
    required this.id,
    required this.name,
    required this.arguments,
  });
  final String id;
  final String name;
  final Map<String, Object?> arguments;
}

sealed class AgentMessage {
  const AgentMessage();
}

class AgentUserMessage extends AgentMessage {
  const AgentUserMessage(this.text, {this.images = const []});
  final String text;
  final List<AgentImageAttachment> images;
}

class AgentImageAttachment {
  const AgentImageAttachment({
    this.id,
    required this.name,
    required this.mimeType,
    required this.bytes,
  });

  static const int maxBytes = 8 * 1024 * 1024;
  static const Set<String> supportedMimeTypes = {
    'image/jpeg',
    'image/png',
    'image/gif',
    'image/webp',
  };

  final String? id;
  final String name;
  final String mimeType;
  final Uint8List bytes;

  String get dataUrl => 'data:$mimeType;base64,${base64Encode(bytes)}';

  AgentImageAttachment copyWith({String? id}) => AgentImageAttachment(
    id: id ?? this.id,
    name: name,
    mimeType: mimeType,
    bytes: bytes,
  );

  /// 依据文件实际内容判定 MIME；只接受 DeepSeek 文档列出的四种格式。
  static String? detectMimeType(Uint8List bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'image/jpeg';
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return 'image/png';
    }
    if (bytes.length >= 6) {
      final head = ascii.decode(bytes.sublist(0, 6), allowInvalid: true);
      if (head == 'GIF87a' || head == 'GIF89a') return 'image/gif';
    }
    if (bytes.length >= 12) {
      final head = ascii.decode(bytes.sublist(0, 12), allowInvalid: true);
      if (head.startsWith('RIFF') && head.endsWith('WEBP')) {
        return 'image/webp';
      }
    }
    return null;
  }

  static AgentImageAttachment? tryCreate({
    required Uint8List bytes,
    required String name,
  }) {
    if (bytes.isEmpty || bytes.length > maxBytes) return null;
    final mime = detectMimeType(bytes);
    if (mime == null) return null;
    return AgentImageAttachment(name: name, mimeType: mime, bytes: bytes);
  }
}

class AgentAssistantMessage extends AgentMessage {
  const AgentAssistantMessage({
    this.text = '',
    this.reasoning = '',
    this.toolCalls = const [],
    this.annotations = const [],
    this.serverToolCalls = const [],
  });
  final String text;
  final String reasoning;
  final List<AgentToolCall> toolCalls;
  final List<Map<String, Object?>> annotations;
  final List<Map<String, Object?>> serverToolCalls;
}

class AgentToolResultMessage extends AgentMessage {
  const AgentToolResultMessage({
    required this.callId,
    required this.name,
    required this.content,
    this.isError = false,
  });
  final String callId;
  final String name;
  final Object? content;
  final bool isError;
}

class AgentToolDefinition {
  const AgentToolDefinition({
    required this.name,
    required this.description,
    required this.inputSchema,
    this.mutatesState = false,
  });
  final String name;
  final String description;
  final Map<String, Object?> inputSchema;

  /// 是否会修改用户数据。写动作仍必须由宿主插件注册并经过安全管线授权。
  final bool mutatesState;

  Map<String, Object?> toJson() => {
    'name': name,
    'description': description,
    'inputSchema': inputSchema,
    if (mutatesState) 'mutatesState': true,
  };
}

/// 宿主可注册的受控工具：没有任意文件、Shell、安装或进程入口。
/// 读工具使用 [ReadOnlyAgentTool]；写动作通过插件声明与宿主动作桥提供。
abstract interface class AgentTool {
  AgentToolDefinition get definition;
  Future<Object?> call(Map<String, Object?> arguments);
}

/// 只读工具语义标记；实现必须没有用户数据写副作用。
abstract interface class ReadOnlyAgentTool implements AgentTool {}

class AgentToolRegistry {
  AgentToolRegistry._(this._tools);

  final Map<String, AgentTool> _tools;

  factory AgentToolRegistry.fromTools(Iterable<AgentTool> tools) {
    final map = <String, AgentTool>{};
    final namePattern = RegExp(r'^[a-z][a-zA-Z0-9_.-]{0,63}$');
    for (final tool in tools) {
      final name = tool.definition.name;
      if (!namePattern.hasMatch(name) || map.containsKey(name)) {
        throw AgentException('TOOL_NAME_INVALID', '工具名称无效或重复: $name');
      }
      map[name] = tool;
    }
    return AgentToolRegistry._(Map.unmodifiable(map));
  }

  static AgentToolRegistry get empty => AgentToolRegistry._(const {});

  List<AgentToolDefinition> get definitions =>
      List.unmodifiable(_tools.values.map((tool) => tool.definition));
  AgentTool? operator [](String name) => _tools[name];
  bool contains(String name) => _tools.containsKey(name);
  int get length => _tools.length;
}

class AgentBudget {
  const AgentBudget({
    this.maxSteps = 8,
    this.maxToolCalls = 16,
    this.maxTokens = 32000,
    this.timeout = const Duration(seconds: 90),
  }) : assert(maxSteps > 0),
       assert(maxToolCalls >= 0),
       assert(maxTokens > 0);

  final int maxSteps;
  final int maxToolCalls;
  final int maxTokens;
  final Duration timeout;
}

class AgentConfig {
  const AgentConfig({
    required this.provider,
    required this.model,
    this.systemPrompt = '',
    this.serverTools = const [],
    this.budget = const AgentBudget(),
    this.maxOutputTokens = 1024,
  });
  final AgentProvider provider;
  final String model;
  final String systemPrompt;
  final List<String> serverTools;
  final AgentBudget budget;
  final int maxOutputTokens;
}

class AgentModelRequest {
  const AgentModelRequest({
    required this.config,
    required this.messages,
    required this.tools,
  });
  final AgentConfig config;
  final List<AgentMessage> messages;
  final List<AgentToolDefinition> tools;
}

class AgentModelResponse {
  const AgentModelResponse({
    this.text = '',
    this.reasoning = '',
    this.toolCalls = const [],
    this.annotations = const [],
    this.serverToolCalls = const [],
    this.usage = const AgentUsage(),
    this.stopReason = '',
  });
  final String text;
  final String reasoning;
  final List<AgentToolCall> toolCalls;
  final List<Map<String, Object?>> annotations;
  final List<Map<String, Object?>> serverToolCalls;
  final AgentUsage usage;
  final String stopReason;
}

class AgentModelStreamChunk {
  const AgentModelStreamChunk({
    this.textDelta = '',
    this.reasoningDelta = '',
    this.toolCalls = const [],
    this.annotations = const [],
    this.serverToolCalls = const [],
    this.usage,
    this.stopReason = '',
    this.done = false,
  });
  final String textDelta;
  final String reasoningDelta;
  final List<AgentToolCall> toolCalls;
  final List<Map<String, Object?>> annotations;
  final List<Map<String, Object?>> serverToolCalls;
  final AgentUsage? usage;
  final String stopReason;
  final bool done;
}

class AgentApiRequest {
  const AgentApiRequest({
    required this.uri,
    required this.headers,
    required this.body,
  });
  final Uri uri;
  final Map<String, String> headers;
  final Map<String, Object?> body;
}

class AgentApiResponse {
  const AgentApiResponse({required this.statusCode, required this.body});
  final int statusCode;
  final Map<String, Object?> body;
}

/// 宿主注入的 HTTP 传输；P6 测试使用合成实现，真实联网需先完成 P7 钩子。
abstract interface class AgentHttpTransport {
  Future<AgentApiResponse> send(AgentApiRequest request);
}

abstract interface class AgentStreamingHttpTransport
    implements AgentHttpTransport {
  Stream<String> stream(
    AgentApiRequest request, {
    AgentCancellation? cancellation,
  });
}

abstract interface class AgentApiKeyProvider {
  Future<String?> keyFor(AgentProvider provider);
}

/// 请求头鉴权来源：DeepSeek 官方账号用 `x-dsh-auth-token`，其余提供商仍走 API Key。
abstract interface class AgentRequestAuthProvider {
  /// 返回需要附加到模型请求的鉴权头；没有可用凭据时返回 null。
  Future<Map<String, String>?> headersFor(AgentProvider provider, Uri endpoint);
}

class MemoryAgentApiKeyProvider implements AgentApiKeyProvider {
  MemoryAgentApiKeyProvider(Map<AgentProvider, String> keys)
    : _keys = Map.of(keys);
  final Map<AgentProvider, String> _keys;
  @override
  Future<String?> keyFor(AgentProvider provider) async => _keys[provider];
}

abstract interface class AgentModelClient {
  Future<AgentModelResponse> complete(AgentModelRequest request);
}

abstract interface class AgentStreamingModelClient implements AgentModelClient {
  Stream<AgentModelStreamChunk> stream(
    AgentModelRequest request, {
    AgentCancellation? cancellation,
  });
}

class AgentCancellation {
  bool _cancelled = false;
  final List<Completer<void>> _waiters = [];

  bool get isCancelled => _cancelled;
  Future<void> get whenCancelled {
    if (_cancelled) return Future.value();
    final completer = Completer<void>();
    _waiters.add(completer);
    return completer.future;
  }

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    final waiters = List.of(_waiters);
    _waiters.clear();
    for (final waiter in waiters) {
      if (!waiter.isCompleted) waiter.complete();
    }
  }
}

class AgentException implements Exception {
  const AgentException(this.code, this.message);
  final String code;
  final String message;

  @override
  String toString() => 'AgentException($code): $message';
}

enum AgentRunStatus {
  completed,
  stepLimit,
  toolLimit,
  tokenLimit,
  timeout,
  cancelled,
  blocked,
}

enum AgentEventType { modelRequest, modelResponse, toolResult, securityBlocked }

class AgentEvent {
  const AgentEvent(this.type, this.details);
  final AgentEventType type;
  final Map<String, Object?> details;
}

class AgentRunResult {
  const AgentRunResult({
    required this.status,
    required this.messages,
    required this.usage,
    required this.steps,
    required this.toolCalls,
    required this.events,
    this.blockCode,
    this.blockMessage,
  });
  final AgentRunStatus status;
  final List<AgentMessage> messages;
  final AgentUsage usage;
  final int steps;
  final int toolCalls;
  final List<AgentEvent> events;

  /// 安全闸门终止时只返回固定提示与策略 code，不包含被拦截原文。
  final String? blockCode;
  final String? blockMessage;

  String? get finalText {
    for (var i = messages.length - 1; i >= 0; i--) {
      final message = messages[i];
      if (message is AgentAssistantMessage && message.text.isNotEmpty) {
        return message.text;
      }
    }
    return null;
  }

  String? get finalReasoning {
    for (var i = messages.length - 1; i >= 0; i--) {
      final message = messages[i];
      if (message is AgentAssistantMessage && message.reasoning.isNotEmpty) {
        return message.reasoning;
      }
    }
    return null;
  }

  List<Map<String, Object?>> get finalAnnotations {
    for (var i = messages.length - 1; i >= 0; i--) {
      final message = messages[i];
      if (message is AgentAssistantMessage) {
        return message.annotations;
      }
    }
    return const [];
  }

  List<Map<String, Object?>> get finalServerToolCalls {
    for (var i = messages.length - 1; i >= 0; i--) {
      final message = messages[i];
      if (message is AgentAssistantMessage) {
        return message.serverToolCalls;
      }
    }
    return const [];
  }
}
