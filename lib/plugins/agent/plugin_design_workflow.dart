/// P9 离线工作流：模型输出受限 PTC 程序 → 宿主解析/沙箱执行 → 校验插件提案。
library;

import 'agent_loop.dart';
import 'agent_security.dart';
import 'agent_types.dart';
import 'plugin_proposal.dart';
import 'ptc_sandbox.dart';

enum PluginDesignStatus { awaitingConfirmation, blocked, failed }

class PluginDesignOutcome {
  const PluginDesignOutcome({
    required this.status,
    required this.attempts,
    this.proposal,
    this.program,
    this.sandbox,
    this.message,
    this.errorCode,
    this.agent,
  });
  final PluginDesignStatus status;
  final int attempts;
  final PluginProposal? proposal;
  final PtcProgram? program;
  final PtcRunResult? sandbox;
  final String? message;
  final String? errorCode;
  final AgentRunResult? agent;
}

class PluginDesignWorkflow {
  const PluginDesignWorkflow({
    required this.client,
    required this.security,
    required this.sandboxTools,
    this.budget = const PtcBudget(),
    this.maxAttempts = 2,
  });

  final AgentModelClient client;
  final HostSecurityPipeline security;
  final AgentToolRegistry sandboxTools;
  final PtcBudget budget;
  final int maxAttempts;

  Future<PluginDesignOutcome> design({
    required AgentConfig config,
    required String request,
    AgentCancellation? cancellation,
  }) async {
    final designer = AgentLoop(
      client: client,
      tools: AgentToolRegistry.empty,
      security: security,
    );
    var prompt = request;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      final run = await designer.run(
        config: config,
        userInput: prompt,
        cancellation: cancellation,
      );
      if (run.status == AgentRunStatus.blocked) {
        return PluginDesignOutcome(
          status: PluginDesignStatus.blocked,
          attempts: attempt,
          message: run.blockMessage,
          errorCode: run.blockCode,
          agent: run,
        );
      }
      if (run.status != AgentRunStatus.completed) {
        return PluginDesignOutcome(
          status: PluginDesignStatus.failed,
          attempts: attempt,
          errorCode: 'AGENT_${run.status.name}',
          agent: run,
        );
      }
      final PtcProgram program;
      try {
        program = PtcProgram.parse(_stripFence(run.finalText ?? ''));
      } on PtcProgramException catch (error) {
        prompt =
            '$request\n\n上一次输出未通过宿主解析（${error.code}）。请仅返回一个合法的 PTC JSON 程序。';
        continue;
      }
      final sandbox = await PtcSandbox(
        tools: sandboxTools,
        budget: budget,
        security: security,
      ).run(program, cancellation: cancellation);
      if (sandbox.status != PtcRunStatus.completed) {
        return PluginDesignOutcome(
          status: PluginDesignStatus.failed,
          attempts: attempt,
          program: program,
          sandbox: sandbox,
          errorCode: sandbox.errorCode,
          agent: run,
        );
      }
      try {
        final proposal = PluginProposal.fromPtcValue(sandbox.value);
        return PluginDesignOutcome(
          status: PluginDesignStatus.awaitingConfirmation,
          attempts: attempt,
          proposal: proposal,
          program: program,
          sandbox: sandbox,
          agent: run,
        );
      } on AgentException catch (error) {
        prompt =
            '$request\n\n上一次程序返回值未通过插件结构校验（${error.code}）。请返回 {manifest,flows,views} 三字段的修正提案程序。';
      }
    }
    return PluginDesignOutcome(
      status: PluginDesignStatus.failed,
      attempts: maxAttempts,
      errorCode: 'DESIGN_ATTEMPTS_EXHAUSTED',
    );
  }
}

String _stripFence(String source) {
  final trimmed = source.trim();
  final fence = String.fromCharCode(96) * 3;
  final match = RegExp(
    '^$fence(?:json)?\\s*\\n?([\\s\\S]*?)\\n?$fence\$',
  ).firstMatch(trimmed);
  return match?.group(1)?.trim() ?? trimmed;
}
