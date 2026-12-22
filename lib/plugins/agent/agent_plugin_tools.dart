/// 将插件提案校验/安装作为受控工具暴露给 AgentLoop。
///
/// 写工具是否注册由宿主装配决定；Agent 不能通过参数自行提升为允许带权限安装。
library;

import 'agent_actions.dart';
import 'agent_plugin_installer.dart';
import 'agent_types.dart';
import 'plugin_proposal.dart';

class AgentPluginTools {
  AgentPluginTools({
    required this.installer,
    this.enableInstall = true,
    this.allowPermissioned = false,
  });

  final AgentPluginInstaller installer;
  final bool enableInstall;
  final bool allowPermissioned;

  static const Map<String, Object?> _proposalSchema = {
    'type': 'object',
    'additionalProperties': false,
    'required': ['proposal'],
    'properties': {
      'proposal': {'type': 'object'},
    },
  };

  List<AgentTool> build() {
    final validate = AgentActionTool(
      spec: const AgentActionSpec(
        name: 'plugin.validate_proposal',
        title: '校验插件提案',
        description: '校验 manifest、flows、views 三段声明式 JSON；只返回摘要，不写盘、不签名、不安装。',
        ownerPluginId: 'agent.plugin_authoring',
        mutatesState: false,
        inputSchema: _proposalSchema,
      ),
      execute: (args) async {
        final proposal = PluginProposal.fromPtcValue(args['proposal']);
        return {...proposal.preview(), 'digest': proposal.digest};
      },
    );
    final tools = <AgentTool>[validate];
    if (enableInstall) {
      tools.add(
        AgentActionTool(
          spec: const AgentActionSpec(
            name: 'plugin.install_proposal',
            title: '安装插件提案',
            description: '校验通过后由宿主本地发布者签名、持久安装并启用；默认只接受无额外权限的声明式插件，需宿主启用安装工具。',
            ownerPluginId: 'agent.plugin_authoring',
            mutatesState: true,
            inputSchema: _proposalSchema,
          ),
          execute: (args) async {
            final result = await installer.installFromProposal(
              args['proposal'],
              confirmed: true,
              allowPermissioned: allowPermissioned,
            );
            return {
              'ok': true,
              'pluginId': result.installed.pluginId,
              'version': result.installed.activeVersion,
              'enabled': result.installed.enabled,
              'features': result.manifest.features,
              'digest': result.digest,
            };
          },
        ),
      );
    }
    return tools;
  }
}
