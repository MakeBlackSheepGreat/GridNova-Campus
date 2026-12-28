/// 外部插件的只读 AI 工具：把 v2 manifest 的 ai.tool 贡献映射到经过 HostBroker 的只读 flow。
library;

import '../runtime/external_plugin.dart';
import '../runtime/host_broker.dart';
import '../contracts/plugin_manifest.dart';
import 'agent_types.dart';

typedef ExternalToolBrokerFactory = HostBroker Function();

class ExternalAgentTool implements ReadOnlyAgentTool {
  ExternalAgentTool({
    required this.plugin,
    required this.contribution,
    required this.brokerFactory,
  });

  final ExternalPlugin plugin;
  final PluginContribution contribution;
  final ExternalToolBrokerFactory brokerFactory;

  @override
  late final AgentToolDefinition definition = AgentToolDefinition(
    name: contribution.id!,
    description:
        contribution.description ?? contribution.label ?? plugin.manifest.name,
    inputSchema:
        contribution.inputSchema ??
        const {'type': 'object', 'additionalProperties': true},
  );

  @override
  Future<Object?> call(Map<String, Object?> arguments) async {
    final flow = contribution.flow;
    if (flow == null) {
      throw const PluginFailure('CONTRIBUTION_NOT_RUNNABLE', 'AI 工具贡献缺少 flow');
    }
    final outputs = await plugin.runFlow(
      flow,
      broker: brokerFactory(),
      prompts: (_) async => throw const PluginFailure(
        'FLOW_PROMPT_UNSUPPORTED',
        'AI 工具不支持交互式提示输入',
      ),
      maxRequests: 4,
      initialVars: Map<String, Object?>.of(arguments),
    );
    return outputs;
  }
}
