/// OpenAI Chat Completions 与 Anthropic Messages 的请求/响应规范化适配。
library;

import 'dart:async';
import 'dart:convert';

import 'agent_types.dart';

abstract interface class AgentProviderAdapter {
  AgentProvider get provider;
  Uri get endpoint;
  AgentApiRequest buildRequest({
    required AgentConfig config,
    required List<AgentMessage> messages,
    required List<AgentToolDefinition> tools,
    required String apiKey,
    bool stream = false,
  });
  AgentModelResponse parseResponse(AgentApiResponse response);
}

abstract interface class AgentStreamingProviderAdapter
    implements AgentProviderAdapter {
  Stream<AgentModelStreamChunk> parseStream(
    Stream<String> lines, {
    AgentCancellation? cancellation,
  });
}

String _toolContent(Object? content) =>
    content is String ? content : jsonEncode(content);

Map<String, Object?> _jsonObject(Object? value, String code) {
  if (value is Map<String, Object?>) return value;
  if (value is Map) {
    return value.map((key, item) => MapEntry(key.toString(), item));
  }
  throw AgentException(code, '模型工具参数不是 JSON 对象');
}

class _OpenAiToolCallBuilder {
  String id = '';
  String name = '';
  final StringBuffer arguments = StringBuffer();
}

class OpenAiChatAdapter implements AgentStreamingProviderAdapter {
  const OpenAiChatAdapter({
    this.baseUrl = 'https://api.openai.com/v1/chat/completions',
    this.provider = AgentProvider.openai,
    this.thinking = false,
    this.reasoningEffort,
  });
  final String baseUrl;

  /// 兼容 OpenAI Chat Completions 的服务共用本适配器；DeepSeek 走独立供应商枚举。
  @override
  final AgentProvider provider;

  /// DeepSeek 思考模式开关，仅对 DeepSeek 请求体生效。
  final bool thinking;

  /// DeepSeek reasoning_effort（如 high/max），为空时不下发。
  final String? reasoningEffort;

  @override
  Uri get endpoint => Uri.parse(baseUrl);

  @override
  AgentApiRequest buildRequest({
    required AgentConfig config,
    required List<AgentMessage> messages,
    required List<AgentToolDefinition> tools,
    required String apiKey,
    bool stream = false,
  }) {
    if (config.serverTools.isNotEmpty &&
        config.provider != AgentProvider.deepseek) {
      throw const AgentException(
        'PROVIDER_CONFIG_MISMATCH',
        '服务端联网工具只支持 DeepSeek 官方 API',
      );
    }
    final outMessages = <Map<String, Object?>>[];
    if (config.systemPrompt.isNotEmpty) {
      outMessages.add({'role': 'system', 'content': config.systemPrompt});
    }
    for (final message in messages) {
      if (message is AgentUserMessage) {
        outMessages.add({
          'role': 'user',
          'content': message.images.isEmpty
              ? message.text
              : [
                  if (message.text.isNotEmpty)
                    {'type': 'text', 'text': message.text},
                  for (final image in message.images)
                    {
                      'type': 'image_url',
                      'image_url': {'url': image.dataUrl},
                    },
                ],
        });
      } else if (message is AgentAssistantMessage) {
        outMessages.add({
          'role': 'assistant',
          'content': message.text.isEmpty && message.toolCalls.isNotEmpty
              ? null
              : message.text,
          if (message.reasoning.isNotEmpty &&
              (tools.isNotEmpty || config.serverTools.isNotEmpty))
            'reasoning_content': message.reasoning,
          if (message.toolCalls.isNotEmpty)
            'tool_calls': [
              for (final call in message.toolCalls)
                {
                  'id': call.id,
                  'type': 'function',
                  'function': {
                    'name': call.name,
                    'arguments': jsonEncode(call.arguments),
                  },
                },
            ],
          if (message.annotations.isNotEmpty)
            'annotations': message.annotations,
          if (message.serverToolCalls.isNotEmpty)
            'server_tool_calls': message.serverToolCalls,
        });
      } else if (message is AgentToolResultMessage) {
        outMessages.add({
          'role': 'tool',
          'tool_call_id': message.callId,
          'name': message.name,
          'content': _toolContent(message.content),
        });
      }
    }
    return AgentApiRequest(
      uri: endpoint,
      headers: {
        'Authorization': 'Bearer $apiKey',
        'Content-Type': 'application/json',
      },
      body: {
        'model': config.model,
        'messages': outMessages,
        'max_tokens': config.maxOutputTokens,
        if (stream) 'stream': true,
        if (provider == AgentProvider.deepseek && thinking)
          'thinking': {'type': 'enabled'},
        if (provider == AgentProvider.deepseek &&
            reasoningEffort != null &&
            reasoningEffort!.isNotEmpty)
          'reasoning_effort': reasoningEffort,
        if (tools.isNotEmpty || config.serverTools.isNotEmpty)
          'tools': [
            for (final tool in tools)
              {
                'type': 'function',
                'function': {
                  'name': tool.name,
                  'description': tool.description,
                  'parameters': tool.inputSchema,
                },
              },
            if (provider == AgentProvider.deepseek)
              for (final name in config.serverTools) {'type': name},
          ],
      },
    );
  }

  @override
  Stream<AgentModelStreamChunk> parseStream(
    Stream<String> lines, {
    AgentCancellation? cancellation,
  }) async* {
    final toolBuilders = <int, _OpenAiToolCallBuilder>{};

    List<AgentToolCall> takeToolCalls() {
      if (toolBuilders.isEmpty) return const [];
      final keys = toolBuilders.keys.toList()..sort();
      final calls = <AgentToolCall>[];
      for (final index in keys) {
        final builder = toolBuilders[index];
        if (builder == null) continue;
        if (builder.id.isEmpty || builder.name.isEmpty) {
          throw const AgentException(
            'MODEL_RESPONSE_INVALID',
            'OpenAI 流式 tool_call 缺少 id/name',
          );
        }
        final rawArgs = builder.arguments.toString().trim();
        Object? decoded;
        try {
          decoded = rawArgs.isEmpty ? <String, Object?>{} : jsonDecode(rawArgs);
        } catch (_) {
          throw const AgentException(
            'MODEL_INVALID_TOOL_CALL',
            'OpenAI 流式工具参数不是有效 JSON',
          );
        }
        calls.add(
          AgentToolCall(
            id: builder.id,
            name: builder.name,
            arguments: _jsonObject(decoded, 'MODEL_INVALID_TOOL_CALL'),
          ),
        );
      }
      toolBuilders.clear();
      return List.unmodifiable(calls);
    }

    await for (final rawLine in lines) {
      if (cancellation?.isCancelled == true) return;
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith(':') || line.startsWith('event:')) {
        continue;
      }
      if (!line.startsWith('data:')) continue;
      final payload = line.substring(5).trim();
      if (payload.isEmpty) continue;
      if (payload == '[DONE]') {
        yield AgentModelStreamChunk(toolCalls: takeToolCalls(), done: true);
        continue;
      }
      final Object? decoded;
      try {
        decoded = jsonDecode(payload);
      } catch (_) {
        throw const AgentException('MODEL_RESPONSE_INVALID', 'SSE 数据不是有效 JSON');
      }
      if (decoded is! Map) {
        throw const AgentException('MODEL_RESPONSE_INVALID', 'SSE 数据顶层须为对象');
      }
      final map = decoded.cast<String, Object?>();
      var textDelta = '';
      var reasoningDelta = '';
      var stopReason = '';
      final annotations = <Map<String, Object?>>[];
      final serverToolCalls = <Map<String, Object?>>[];
      final choices = map['choices'];
      if (choices is List && choices.isNotEmpty && choices.first is Map) {
        final choice = (choices.first as Map).cast<String, Object?>();
        final delta = choice['delta'];
        if (delta is Map) {
          final content = delta['content'];
          if (content is String) textDelta = content;
          final reasoning = delta['reasoning_content'];
          if (reasoning is String) reasoningDelta = reasoning;
          final rawCalls = delta['tool_calls'];
          if (rawCalls is List) {
            for (final raw in rawCalls) {
              if (raw is! Map) continue;
              final index = raw['index'] is int ? raw['index'] as int : 0;
              final builder = toolBuilders.putIfAbsent(
                index,
                _OpenAiToolCallBuilder.new,
              );
              final id = raw['id'];
              final function = raw['function'];
              if (id is String && id.isNotEmpty) builder.id = id;
              if (function is Map) {
                final name = function['name'];
                if (name is String && name.isNotEmpty) builder.name = name;
                final rawArgs = function['arguments'];
                if (rawArgs is String) builder.arguments.write(rawArgs);
              }
            }
          }
          final rawAnnotations = delta['annotations'];
          if (rawAnnotations is List) {
            for (final raw in rawAnnotations) {
              if (raw is Map) {
                annotations.add(raw.cast<String, Object?>());
              }
            }
          }
          final rawServerCalls = delta['server_tool_calls'];
          if (rawServerCalls is List) {
            for (final raw in rawServerCalls) {
              if (raw is Map) {
                serverToolCalls.add(raw.cast<String, Object?>());
              }
            }
          }
        }
        final finish = choice['finish_reason'];
        if (finish is String) stopReason = finish;
      }
      final completedCalls = stopReason.isEmpty
          ? const <AgentToolCall>[]
          : takeToolCalls();
      AgentUsage? usage;
      final rawUsage = map['usage'];
      if (rawUsage is Map) {
        final input = rawUsage['prompt_tokens'];
        final output = rawUsage['completion_tokens'];
        usage = AgentUsage(
          inputTokens: input is int ? input : 0,
          outputTokens: output is int ? output : 0,
        );
      }
      if (textDelta.isNotEmpty ||
          reasoningDelta.isNotEmpty ||
          completedCalls.isNotEmpty ||
          annotations.isNotEmpty ||
          serverToolCalls.isNotEmpty ||
          stopReason.isNotEmpty ||
          usage != null) {
        yield AgentModelStreamChunk(
          textDelta: textDelta,
          reasoningDelta: reasoningDelta,
          toolCalls: completedCalls,
          annotations: List.unmodifiable(annotations),
          serverToolCalls: List.unmodifiable(serverToolCalls),
          usage: usage,
          stopReason: stopReason,
        );
      }
    }
    final trailingCalls = takeToolCalls();
    if (trailingCalls.isNotEmpty) {
      yield AgentModelStreamChunk(toolCalls: trailingCalls);
    }
  }

  @override
  AgentModelResponse parseResponse(AgentApiResponse response) {
    final choices = response.body['choices'];
    if (choices is! List || choices.isEmpty) {
      throw const AgentException(
        'MODEL_RESPONSE_INVALID',
        'OpenAI 响应缺少 choices',
      );
    }
    final choice = choices.first;
    if (choice is! Map) {
      throw const AgentException('MODEL_RESPONSE_INVALID', 'OpenAI choice 无效');
    }
    final message = choice['message'];
    if (message is! Map) {
      throw const AgentException('MODEL_RESPONSE_INVALID', 'OpenAI message 无效');
    }
    final rawContent = message['content'];
    final String text;
    if (rawContent == null) {
      text = '';
    } else if (rawContent is String) {
      text = rawContent;
    } else {
      throw const AgentException(
        'MODEL_RESPONSE_INVALID',
        'OpenAI content 类型不受支持',
      );
    }
    final rawReasoning = message['reasoning_content'];
    final reasoning = rawReasoning is String ? rawReasoning : '';
    final annotations = <Map<String, Object?>>[];
    final rawAnnotations = message['annotations'];
    if (rawAnnotations is List) {
      for (final raw in rawAnnotations) {
        if (raw is Map) annotations.add(raw.cast<String, Object?>());
      }
    }
    final serverToolCalls = <Map<String, Object?>>[];
    final rawServerToolCalls = message['server_tool_calls'];
    if (rawServerToolCalls is List) {
      for (final raw in rawServerToolCalls) {
        if (raw is Map) serverToolCalls.add(raw.cast<String, Object?>());
      }
    }
    final calls = <AgentToolCall>[];
    final rawCalls = message['tool_calls'];
    if (rawCalls is List) {
      for (final raw in rawCalls) {
        if (raw is! Map) {
          throw const AgentException(
            'MODEL_RESPONSE_INVALID',
            'OpenAI tool_call 无效',
          );
        }
        final id = raw['id'];
        final function = raw['function'];
        if (id is! String ||
            id.isEmpty ||
            function is! Map ||
            function['name'] is! String ||
            (function['name'] as String).isEmpty) {
          throw const AgentException(
            'MODEL_RESPONSE_INVALID',
            'OpenAI tool_call 缺少 id/function',
          );
        }
        final argumentsSource = function['arguments'];
        if (argumentsSource is! String) {
          throw const AgentException(
            'MODEL_RESPONSE_INVALID',
            'OpenAI 工具参数须为 JSON 字符串',
          );
        }
        Object? decoded;
        try {
          decoded = jsonDecode(argumentsSource);
        } on FormatException {
          throw const AgentException(
            'MODEL_INVALID_TOOL_CALL',
            'OpenAI 工具参数不是有效 JSON',
          );
        }
        calls.add(
          AgentToolCall(
            id: id,
            name: function['name'] as String,
            arguments: _jsonObject(decoded, 'MODEL_INVALID_TOOL_CALL'),
          ),
        );
      }
    }
    final usage = response.body['usage'];
    var inputTokens = 0;
    var outputTokens = 0;
    if (usage is Map) {
      if (usage['prompt_tokens'] is int) {
        inputTokens = usage['prompt_tokens'] as int;
      }
      if (usage['completion_tokens'] is int) {
        outputTokens = usage['completion_tokens'] as int;
      }
    }
    return AgentModelResponse(
      text: text,
      reasoning: reasoning,
      toolCalls: List.unmodifiable(calls),
      annotations: List.unmodifiable(annotations),
      serverToolCalls: List.unmodifiable(serverToolCalls),
      usage: AgentUsage(inputTokens: inputTokens, outputTokens: outputTokens),
      stopReason: choice['finish_reason'] is String
          ? choice['finish_reason'] as String
          : '',
    );
  }
}

class AnthropicMessagesAdapter implements AgentProviderAdapter {
  const AnthropicMessagesAdapter({
    this.baseUrl = 'https://api.anthropic.com/v1/messages',
    this.provider = AgentProvider.anthropic,
    this.deepSeekThinking = false,
    this.deepSeekReasoningEffort,
  });
  final String baseUrl;
  @override
  final AgentProvider provider;
  final bool deepSeekThinking;

  /// DeepSeek Messages 的 `output_config.effort`；为空时不下发。
  final String? deepSeekReasoningEffort;
  static const String _apiVersion = '2023-06-01';

  @override
  Uri get endpoint => Uri.parse(baseUrl);

  @override
  AgentApiRequest buildRequest({
    required AgentConfig config,
    required List<AgentMessage> messages,
    required List<AgentToolDefinition> tools,
    required String apiKey,
    bool stream = false,
  }) {
    final outMessages = <Map<String, Object?>>[];
    var pendingToolResults = <Map<String, Object?>>[];
    void flushToolResults() {
      if (pendingToolResults.isEmpty) return;
      outMessages.add({'role': 'user', 'content': pendingToolResults});
      pendingToolResults = [];
    }

    for (final message in messages) {
      if (message is AgentToolResultMessage) {
        pendingToolResults.add({
          'type': 'tool_result',
          'tool_use_id': message.callId,
          'content': _toolContent(message.content),
          'is_error': message.isError,
        });
        continue;
      }
      flushToolResults();
      if (message is AgentUserMessage) {
        outMessages.add({
          'role': 'user',
          'content': message.images.isEmpty
              ? message.text
              : [
                  if (message.text.isNotEmpty)
                    {'type': 'text', 'text': message.text},
                  for (final image in message.images)
                    {
                      'type': 'image',
                      'source': {
                        'type': 'base64',
                        'media_type': image.mimeType,
                        'data': base64Encode(image.bytes),
                      },
                    },
                ],
        });
      } else if (message is AgentAssistantMessage) {
        final blocks = <Map<String, Object?>>[
          if (message.text.isNotEmpty) {'type': 'text', 'text': message.text},
          for (final call in message.toolCalls)
            {
              'type': 'tool_use',
              'id': call.id,
              'name': call.name,
              'input': call.arguments,
            },
        ];
        if (blocks.isNotEmpty) {
          outMessages.add({'role': 'assistant', 'content': blocks});
        }
      }
    }
    flushToolResults();
    return AgentApiRequest(
      uri: endpoint,
      headers: {
        'x-api-key': apiKey,
        'anthropic-version': _apiVersion,
        'Content-Type': 'application/json',
      },
      body: {
        'model': config.model,
        'max_tokens': config.maxOutputTokens,
        if (config.systemPrompt.isNotEmpty) 'system': config.systemPrompt,
        if (provider == AgentProvider.deepseek && deepSeekThinking)
          'thinking': {'type': 'enabled'},
        if (provider == AgentProvider.deepseek &&
            deepSeekReasoningEffort != null &&
            deepSeekReasoningEffort!.isNotEmpty)
          'output_config': {'effort': deepSeekReasoningEffort},
        'messages': outMessages,
        if (tools.isNotEmpty)
          'tools': [
            for (final tool in tools)
              {
                'name': tool.name,
                'description': tool.description,
                'input_schema': tool.inputSchema,
              },
          ],
      },
    );
  }

  @override
  AgentModelResponse parseResponse(AgentApiResponse response) {
    final content = response.body['content'];
    if (content is! List) {
      throw const AgentException(
        'MODEL_RESPONSE_INVALID',
        'Anthropic 响应缺少 content',
      );
    }
    final text = StringBuffer();
    final reasoning = StringBuffer();
    final calls = <AgentToolCall>[];
    for (final raw in content) {
      if (raw is! Map) continue;
      if (raw['type'] == 'text') {
        final value = raw['text'];
        if (value is String) text.write(value);
      } else if (raw['type'] == 'thinking') {
        final value = raw['thinking'];
        if (value is String) reasoning.write(value);
      } else if (raw['type'] == 'tool_use') {
        final id = raw['id'];
        final name = raw['name'];
        if (id is! String || id.isEmpty || name is! String || name.isEmpty) {
          throw const AgentException(
            'MODEL_RESPONSE_INVALID',
            'Anthropic tool_use 缺少 id/name',
          );
        }
        calls.add(
          AgentToolCall(
            id: id,
            name: name,
            arguments: _jsonObject(raw['input'], 'MODEL_INVALID_TOOL_CALL'),
          ),
        );
      }
    }
    final usage = response.body['usage'];
    var inputTokens = 0;
    var outputTokens = 0;
    if (usage is Map) {
      if (usage['input_tokens'] is int) {
        inputTokens = usage['input_tokens'] as int;
      }
      if (usage['output_tokens'] is int) {
        outputTokens = usage['output_tokens'] as int;
      }
    }
    return AgentModelResponse(
      text: text.toString(),
      reasoning: reasoning.toString(),
      toolCalls: List.unmodifiable(calls),
      usage: AgentUsage(inputTokens: inputTokens, outputTokens: outputTokens),
      stopReason: response.body['stop_reason'] is String
          ? response.body['stop_reason'] as String
          : '',
    );
  }
}

class ProviderAgentClient implements AgentStreamingModelClient {
  ProviderAgentClient({
    required this.adapter,
    required this.transport,
    required this.keys,
    this.authHeaders,
  });
  final AgentProviderAdapter adapter;
  final AgentHttpTransport transport;
  final AgentApiKeyProvider keys;

  /// 可选请求头鉴权；存在且返回凭据时覆盖 API Key 鉴权头。
  final AgentRequestAuthProvider? authHeaders;

  Future<Map<String, String>?> _resolveAuth(AgentProvider provider) async {
    final supplied = await authHeaders?.headersFor(provider, adapter.endpoint);
    if (supplied != null && supplied.isNotEmpty) return supplied;
    final key = await keys.keyFor(provider);
    if (key == null || key.trim().isEmpty) return null;
    return switch (adapter.provider) {
      AgentProvider.anthropic => {'x-api-key': key},
      AgentProvider.deepseek =>
        adapter is AnthropicMessagesAdapter
            ? {'x-api-key': key}
            : {'Authorization': 'Bearer $key'},
      AgentProvider.openai => {'Authorization': 'Bearer $key'},
    };
  }

  static String _redactionSecret(AgentApiRequest request) {
    for (final entry in request.headers.entries) {
      if (entry.key.toLowerCase() == 'authorization' &&
          entry.value.startsWith('Bearer ')) {
        return entry.value.substring(7).trim();
      }
    }
    for (final entry in request.headers.entries) {
      final lower = entry.key.toLowerCase();
      if (lower == 'x-api-key' || lower == 'x-dsh-auth-token') {
        return entry.value;
      }
    }
    return '';
  }

  Future<AgentApiRequest> _build(
    AgentModelRequest request, {
    bool stream = false,
  }) async {
    final headers = await _resolveAuth(adapter.provider);
    if (headers == null) {
      throw const AgentException(
        'API_KEY_MISSING',
        '尚未配置该提供商的 API Key 或 DeepSeek 账号登录',
      );
    }
    final base = adapter.buildRequest(
      config: request.config,
      messages: request.messages,
      tools: request.tools,
      apiKey: '',
      stream: stream,
    );
    final merged = <String, String>{
      for (final entry in base.headers.entries)
        if (!_isAuthHeader(entry.key)) entry.key: entry.value,
      ...headers,
    };
    return AgentApiRequest(uri: base.uri, headers: merged, body: base.body);
  }

  static bool _isAuthHeader(String name) {
    final lower = name.toLowerCase();
    return lower == 'authorization' ||
        lower == 'x-api-key' ||
        lower == 'x-dsh-auth-token';
  }

  @override
  Future<AgentModelResponse> complete(AgentModelRequest request) async {
    if (request.config.provider != adapter.provider) {
      throw const AgentException('PROVIDER_CONFIG_MISMATCH', '模型供应商与适配器不一致');
    }
    final apiRequest = await _build(request);
    final secret = _redactionSecret(apiRequest);
    AgentApiResponse response;
    try {
      response = await transport.send(apiRequest);
    } catch (error) {
      throw AgentException(
        'PROVIDER_TRANSPORT_ERROR',
        redactProviderError(error.toString(), secret),
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AgentException(
        'PROVIDER_HTTP_${response.statusCode}',
        redactProviderError(
          'HTTP ${response.statusCode}: ${jsonEncode(response.body)}',
          secret,
        ),
      );
    }
    try {
      return adapter.parseResponse(response);
    } on AgentException {
      rethrow;
    } catch (error) {
      throw AgentException(
        'MODEL_RESPONSE_INVALID',
        redactProviderError(error.toString(), secret),
      );
    }
  }

  @override
  Stream<AgentModelStreamChunk> stream(
    AgentModelRequest request, {
    AgentCancellation? cancellation,
  }) async* {
    if (request.config.provider != adapter.provider) {
      throw const AgentException('PROVIDER_CONFIG_MISMATCH', '模型供应商与适配器不一致');
    }
    final streamingAdapter = adapter;
    if (streamingAdapter is! AgentStreamingProviderAdapter) {
      throw const AgentException('STREAM_UNSUPPORTED', '该模型供应商暂不支持流式输出');
    }
    final streamingTransport = transport;
    if (streamingTransport is! AgentStreamingHttpTransport) {
      throw const AgentException('STREAM_UNSUPPORTED', '当前传输不支持流式输出');
    }
    final apiRequest = await _build(request, stream: true);
    final secret = _redactionSecret(apiRequest);
    try {
      final lines = streamingTransport.stream(
        apiRequest,
        cancellation: cancellation,
      );
      await for (final chunk in streamingAdapter.parseStream(
        lines,
        cancellation: cancellation,
      )) {
        yield chunk;
      }
    } on AgentException catch (error) {
      if (error.code.startsWith('AGENT_STREAM_HTTP_')) {
        final status = error.code.substring('AGENT_STREAM_HTTP_'.length);
        throw AgentException(
          'PROVIDER_HTTP_$status',
          redactProviderError(error.message, secret),
        );
      }
      throw AgentException(
        error.code,
        redactProviderError(error.message, secret),
      );
    } catch (error) {
      throw AgentException(
        'PROVIDER_TRANSPORT_ERROR',
        redactProviderError(error.toString(), secret),
      );
    }
  }
}

/// 对外错误只保留受限长度的脱敏摘要，避免提供商回显密钥进入日志/UI。
String redactProviderError(String source, String secret) {
  var clean = secret.isEmpty ? source : source.replaceAll(secret, '[REDACTED]');
  clean = clean.replaceAll(
    RegExp(r'Bearer\s+[A-Za-z0-9._\-]+'),
    'Bearer [REDACTED]',
  );
  clean = clean.replaceAllMapped(
    RegExp(r'(x-dsh-auth-token["\s:=]+)[^\s",}]+', caseSensitive: false),
    (match) => '${match.group(1)}[REDACTED]',
  );
  if (clean.length > 300) clean = clean.substring(0, 300);
  return clean;
}
