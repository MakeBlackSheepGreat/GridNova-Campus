/// P6 格子 AI Agent 基础循环：有限步数、只读工具、预算、取消与超时。
///
/// 不访问文件/进程；真正的网络传输由宿主模型客户端注入。安全策略钩子
/// 与正式联网门禁属于 P7，本库当前只用于离线测试和宿主受控装配。
library;

import 'dart:async';

import 'agent_security.dart';
import 'agent_types.dart';

const Object _cancelledMarker = Object();

class AgentLoop {
  const AgentLoop({required this.client, required this.tools, this.security});

  final AgentModelClient client;
  final AgentToolRegistry tools;

  /// 生产装配必须提供宿主安全管线；空值仅用于 P6 协议/预算离线测试。
  final HostSecurityPipeline? security;

  Future<AgentRunResult> run({
    required AgentConfig config,
    required String userInput,
    List<AgentImageAttachment> images = const [],
    List<AgentMessage> history = const [],
    AgentCancellation? cancellation,
    void Function(AgentEvent event)? onEvent,
    void Function(String textDelta, String reasoningDelta)? onDelta,
  }) async {
    final cancel = cancellation ?? AgentCancellation();
    final messages = <AgentMessage>[...history];
    final events = <AgentEvent>[];
    var usage = const AgentUsage();
    var steps = 0;
    var toolCallCount = 0;
    var status = AgentRunStatus.completed;
    String? blockCode;
    String? blockMessage;
    final stopwatch = Stopwatch()..start();

    void emit(AgentEventType type, Map<String, Object?> details) {
      final event = AgentEvent(type, Map.unmodifiable(details));
      events.add(event);
      try {
        onEvent?.call(event);
      } catch (_) {
        // UI/审计观察者异常不改变循环结果；生产审计由宿主独立持久化。
      }
    }

    Duration remaining() {
      final left = config.budget.timeout - stopwatch.elapsed;
      return left.isNegative ? Duration.zero : left;
    }

    var effectiveConfig = config;
    if (security != null) {
      final inputVerdict = await security!.checkInput(userInput);
      if (!inputVerdict.allowed) {
        blockCode = inputVerdict.code ?? HostSecurityPipeline.illegalInputCode;
        blockMessage = blockCode == HostSecurityPipeline.hookFailureCode
            ? HostSecurityPipeline.hookFailureMessage
            : HostSecurityPipeline.blockedIllegalMessage;
        emit(AgentEventType.securityBlocked, {
          'stage': 'input',
          'code': blockCode,
          'policyVersion': security!.policyVersion,
        });
        return AgentRunResult(
          status: AgentRunStatus.blocked,
          messages: const [],
          usage: usage,
          steps: 0,
          toolCalls: 0,
          events: List.unmodifiable(events),
          blockCode: blockCode,
          blockMessage: blockMessage,
        );
      }
      effectiveConfig = security!.secureConfig(config);
      messages.add(
        AgentUserMessage(security!.redact(userInput), images: images),
      );
    } else {
      messages.add(AgentUserMessage(userInput, images: images));
    }

    outer:
    while (true) {
      if (cancel.isCancelled) {
        status = AgentRunStatus.cancelled;
        break;
      }
      if (steps >= config.budget.maxSteps) {
        status = AgentRunStatus.stepLimit;
        break;
      }
      final timeLeft = remaining();
      if (timeLeft <= Duration.zero) {
        status = AgentRunStatus.timeout;
        break;
      }
      emit(AgentEventType.modelRequest, {
        'provider': config.provider.name,
        'model': config.model,
        'step': steps + 1,
        'messageCount': messages.length,
        'toolCount': tools.length,
      });

      final AgentModelResponse response;
      try {
        final request = AgentModelRequest(
          config: effectiveConfig,
          messages: List.unmodifiable(
            security == null ? messages : security!.sanitizeMessages(messages),
          ),
          tools: tools.definitions,
        );
        if (onDelta != null && client is AgentStreamingModelClient) {
          final streaming = client as AgentStreamingModelClient;
          final textBuffer = StringBuffer();
          final reasoningBuffer = StringBuffer();
          var streamUsage = const AgentUsage();
          var stopReason = '';
          final streamedCalls = <AgentToolCall>[];
          final streamedAnnotations = <Map<String, Object?>>[];
          final streamedServerCalls = <Map<String, Object?>>[];
          AgentModelResponse? streamed;
          final iterator = StreamIterator<AgentModelStreamChunk>(
            streaming.stream(request, cancellation: cancel),
          );
          while (true) {
            final next = await Future.any<Object?>([
              iterator.moveNext(),
              cancel.whenCancelled.then((_) => _cancelledMarker),
            ]).timeout(timeLeft);
            if (identical(next, _cancelledMarker)) {
              status = AgentRunStatus.cancelled;
              unawaited(iterator.cancel());
              break;
            }
            if (next == false) break;
            final chunk = iterator.current;
            if (chunk.textDelta.isNotEmpty || chunk.reasoningDelta.isNotEmpty) {
              textBuffer.write(chunk.textDelta);
              reasoningBuffer.write(chunk.reasoningDelta);
              if (security != null) {
                final verdict = await security!.checkOutput(
                  textBuffer.toString(),
                );
                if (!verdict.allowed) {
                  final code =
                      verdict.code ?? HostSecurityPipeline.blockedOutputCode;
                  blockCode = code;
                  blockMessage = code == HostSecurityPipeline.hookFailureCode
                      ? HostSecurityPipeline.hookFailureMessage
                      : HostSecurityPipeline.blockedOutputMessage;
                  status = AgentRunStatus.blocked;
                  emit(AgentEventType.securityBlocked, {
                    'stage': 'output',
                    'code': code,
                    'policyVersion': security!.policyVersion,
                  });
                  unawaited(iterator.cancel());
                  break;
                }
              }
              onDelta(
                security == null
                    ? chunk.textDelta
                    : security!.redact(chunk.textDelta),
                security == null
                    ? chunk.reasoningDelta
                    : security!.redact(chunk.reasoningDelta),
              );
            }
            if (chunk.toolCalls.isNotEmpty) {
              streamedCalls.addAll(chunk.toolCalls);
            }
            if (chunk.annotations.isNotEmpty) {
              streamedAnnotations.addAll(chunk.annotations);
            }
            if (chunk.serverToolCalls.isNotEmpty) {
              streamedServerCalls.addAll(chunk.serverToolCalls);
            }
            if (chunk.usage != null) {
              streamUsage = streamUsage + chunk.usage!;
            }
            if (chunk.stopReason.isNotEmpty) {
              stopReason = chunk.stopReason;
            }
          }
          if (cancel.isCancelled) status = AgentRunStatus.cancelled;
          if (status != AgentRunStatus.completed) break;
          streamed = AgentModelResponse(
            text: textBuffer.toString(),
            reasoning: reasoningBuffer.toString(),
            toolCalls: List.unmodifiable(streamedCalls),
            annotations: List.unmodifiable(streamedAnnotations),
            serverToolCalls: List.unmodifiable(streamedServerCalls),
            usage: streamUsage,
            stopReason: stopReason,
          );
          response = streamed;
        } else {
          final future = client.complete(request);
          final raw = await _raceWithCancellation(future, cancel, timeLeft);
          if (identical(raw, _cancelledMarker)) {
            status = AgentRunStatus.cancelled;
            break;
          }
          response = raw as AgentModelResponse;
        }
      } on TimeoutException {
        status = AgentRunStatus.timeout;
        break;
      } on AgentException {
        rethrow;
      } catch (_) {
        throw const AgentException('MODEL_CLIENT_ERROR', '模型客户端调用失败，已隐藏原始错误细节');
      }
      steps++;
      usage = usage + response.usage;
      var effectiveText = response.text;
      if (security != null) {
        final outputVerdict = await security!.checkOutput(response.text);
        if (!outputVerdict.allowed) {
          final code =
              outputVerdict.code ?? HostSecurityPipeline.blockedOutputCode;
          blockCode = code;
          blockMessage = code == HostSecurityPipeline.hookFailureCode
              ? HostSecurityPipeline.hookFailureMessage
              : HostSecurityPipeline.blockedOutputMessage;
          status = AgentRunStatus.blocked;
          emit(AgentEventType.securityBlocked, {
            'stage': 'output',
            'code': code,
            'policyVersion': security!.policyVersion,
          });
          break;
        }
        effectiveText = security!.redact(response.text);
      }
      emit(AgentEventType.modelResponse, {
        'step': steps,
        'textLength': effectiveText.length,
        'toolCalls': [for (final call in response.toolCalls) call.name],
        'inputTokens': response.usage.inputTokens,
        'outputTokens': response.usage.outputTokens,
      });
      final storedCalls = security == null
          ? response.toolCalls
          : [
              for (final call in response.toolCalls)
                AgentToolCall(
                  id: call.id,
                  name: call.name,
                  arguments:
                      (security!.redactor.redactValue(call.arguments) as Map)
                          .cast<String, Object?>(),
                ),
            ];
      messages.add(
        AgentAssistantMessage(
          text: effectiveText,
          reasoning: security == null
              ? response.reasoning
              : security!.redact(response.reasoning),
          toolCalls: List.unmodifiable(storedCalls),
          annotations: security == null
              ? response.annotations
              : (security!.redactor.redactValue(response.annotations) as List)
                    .whereType<Map>()
                    .map((item) => item.cast<String, Object?>())
                    .toList(growable: false),
          serverToolCalls: security == null
              ? response.serverToolCalls
              : (security!.redactor.redactValue(response.serverToolCalls)
                        as List)
                    .whereType<Map>()
                    .map((item) => item.cast<String, Object?>())
                    .toList(growable: false),
        ),
      );

      if (usage.total > config.budget.maxTokens) {
        status = AgentRunStatus.tokenLimit;
        break;
      }
      if (response.toolCalls.isEmpty) {
        status = AgentRunStatus.completed;
        break;
      }
      if (steps >= config.budget.maxSteps) {
        status = AgentRunStatus.stepLimit;
        break;
      }

      for (final call in response.toolCalls) {
        if (cancel.isCancelled) {
          status = AgentRunStatus.cancelled;
          break outer;
        }
        if (toolCallCount >= config.budget.maxToolCalls) {
          status = AgentRunStatus.toolLimit;
          break outer;
        }
        toolCallCount++;
        Object? content;
        var isError = false;
        final tool = tools[call.name];
        if (tool == null) {
          content = 'Tool not available: ${call.name}';
          isError = true;
        } else {
          if (security != null) {
            final toolVerdict = await security!.authorizeTool(call);
            if (!toolVerdict.allowed) {
              final code =
                  toolVerdict.code ?? HostSecurityPipeline.blockedToolCode;
              blockCode = code;
              blockMessage = code == HostSecurityPipeline.hookFailureCode
                  ? HostSecurityPipeline.hookFailureMessage
                  : HostSecurityPipeline.blockedToolMessage;
              status = AgentRunStatus.blocked;
              emit(AgentEventType.securityBlocked, {
                'stage': 'toolArguments',
                'code': code,
                'policyVersion': security!.policyVersion,
              });
              break outer;
            }
          }
          final left = remaining();
          if (left <= Duration.zero) {
            status = AgentRunStatus.timeout;
            break outer;
          }
          try {
            final raw = await _raceWithCancellation(
              tool.call(call.arguments),
              cancel,
              left,
            );
            if (identical(raw, _cancelledMarker)) {
              status = AgentRunStatus.cancelled;
              break outer;
            }
            content = raw;
          } on TimeoutException {
            status = AgentRunStatus.timeout;
            break outer;
          } on AgentException catch (error) {
            content = '${error.code}: ${error.message}';
            isError = true;
          } catch (_) {
            content = 'Tool execution failed';
            isError = true;
          }
        }
        if (security != null) {
          try {
            content = await security!.sanitizeToolResult(call.name, content);
            final verdict = await security!.checkOutput(content as String);
            if (!verdict.allowed) {
              final code =
                  verdict.code ?? HostSecurityPipeline.blockedOutputCode;
              blockCode = code;
              blockMessage = code == HostSecurityPipeline.hookFailureCode
                  ? HostSecurityPipeline.hookFailureMessage
                  : HostSecurityPipeline.blockedOutputMessage;
              status = AgentRunStatus.blocked;
              emit(AgentEventType.securityBlocked, {
                'stage': 'toolResultContent',
                'code': code,
                'policyVersion': security!.policyVersion,
              });
              break outer;
            }
          } catch (_) {
            blockCode = HostSecurityPipeline.hookFailureCode;
            blockMessage = HostSecurityPipeline.hookFailureMessage;
            status = AgentRunStatus.blocked;
            emit(AgentEventType.securityBlocked, {
              'stage': 'toolResult',
              'code': blockCode,
              'policyVersion': security!.policyVersion,
            });
            break outer;
          }
        }
        messages.add(
          AgentToolResultMessage(
            callId: call.id,
            name: call.name,
            content: content,
            isError: isError,
          ),
        );
        emit(AgentEventType.toolResult, {'name': call.name, 'ok': !isError});
      }
      if (remaining() <= Duration.zero) {
        status = AgentRunStatus.timeout;
        break;
      }
    }

    return AgentRunResult(
      status: status,
      messages: List.unmodifiable(messages),
      usage: usage,
      steps: steps,
      toolCalls: toolCallCount,
      events: List.unmodifiable(events),
      blockCode: blockCode,
      blockMessage: blockMessage,
    );
  }
}

Future<Object?> _raceWithCancellation<T>(
  Future<T> operation,
  AgentCancellation cancel,
  Duration timeout,
) {
  return Future.any<Object?>([
    operation,
    cancel.whenCancelled.then((_) => _cancelledMarker),
  ]).timeout(timeout);
}
