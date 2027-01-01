/// AI 对话页校园工具目录：只读列出当前已启用插件声明的受控动作与只读 flow，
/// 并构造可注入的 [AgentToolRegistry]。
///
/// 此处不授予新权限：内置动作仍经 [CampusAgentActionBridge] 校验与确认；
/// 外部 flow 仍走 HostBroker 与插件已批准权限。
library;

import 'dart:io';

import '../../ui/state/app_state.dart';
import '../runtime/host_broker.dart';
import '../contracts/plugin_manifest.dart';
import '../runtime/plugin_storage.dart';
import 'agent_actions.dart';
import 'agent_types.dart';
import 'campus_agent_actions.dart';
import 'external_agent_tools.dart';

typedef CampusToolConfirmation =
    Future<bool> Function(
      AgentActionSpec spec,
      Map<String, Object?> arguments,
      String preview,
    );

class AgentCampusToolEntry {
  const AgentCampusToolEntry({
    required this.name,
    required this.description,
    required this.mutatesState,
    required this.pluginName,
  });

  final String name;
  final String description;
  final bool mutatesState;
  final String pluginName;
}

class AgentCampusToolCatalog {
  const AgentCampusToolCatalog({required this.tools, required this.registry});

  final List<AgentCampusToolEntry> tools;
  final AgentToolRegistry registry;

  static final empty = AgentCampusToolCatalog(
    tools: const [],
    registry: _emptyRegistry,
  );
}

final AgentToolRegistry _emptyRegistry = AgentToolRegistry.fromTools(const []);

Future<AgentCampusToolCatalog> loadAgentCampusToolCatalog({
  required AppState state,
  required CampusToolConfirmation confirmMutation,
}) async {
  final builtins = CampusAgentActionBridge(
    state: state,
    confirmMutation: confirmMutation,
  ).buildTools();

  final all = <AgentTool>[...builtins];
  final entries = <String, AgentCampusToolEntry>{};
  final store = state.pluginStore;
  if (store != null) {
    try {
      final installed = await store.listInstalled();
      for (final item in installed.where((item) => item.enabled)) {
        try {
          final plugin = await store.describeInstalled(item.pluginId);
          // 旧口径把「声明了权限的插件」整体排除，等于多数真实插件都无法向 AI
          // 暴露工具。正确门禁是运行授权：未授权不暴露，已授权才暴露；工具本身
          // 走只读 flow（写回由页面层提交，工具侧无法写库）。
          final authorized = await store.consentStore.hasRuntimeAuthorization(
            pluginId: item.pluginId,
            publisherKeyId: plugin.publisherKeyId,
            source: plugin.source,
            permissions: plugin.manifest.permissions,
          );
          if (!authorized) continue;
          for (final contribution in plugin.manifest.contributes) {
            if (contribution.slot != 'ai.tool' || contribution.id == null) {
              continue;
            }
            HostBroker brokerFactory() {
              final dir = state.dataDir;
              return HostBroker(
                transport: state.pluginSessionTransport,
                grants: {
                  plugin.manifest.id: PluginGrant.fromManifestApproved(
                    plugin.manifest,
                  ),
                },
                storage: dir == null
                    ? MemoryPluginStorage()
                    : FilePluginStorage(
                        Directory(
                          '${dir.path}${Platform.pathSeparator}plugin_state',
                        ),
                      ),
              );
            }

            final tool = ExternalAgentTool(
              plugin: plugin,
              contribution: contribution,
              brokerFactory: brokerFactory,
            );
            all.add(tool);
            entries.putIfAbsent(
              tool.definition.name,
              () => AgentCampusToolEntry(
                name: tool.definition.name,
                description: tool.definition.description,
                mutatesState: tool.definition.mutatesState,
                pluginName: plugin.manifest.name,
              ),
            );
          }
        } catch (_) {
          // 单个外部插件损坏不阻塞其他工具。
        }
      }
    } catch (_) {
      // 插件存储不可用时保留内置工具。
    }
  }

  final unique = <String, AgentTool>{};
  for (final tool in all) {
    unique.putIfAbsent(tool.definition.name, () => tool);
  }
  final registry = AgentToolRegistry.fromTools(unique.values);
  for (final tool in builtins) {
    entries.putIfAbsent(
      tool.definition.name,
      () => AgentCampusToolEntry(
        name: tool.definition.name,
        description: tool.definition.description,
        mutatesState: tool.definition.mutatesState,
        pluginName: _builtinOwner(tool.definition.name),
      ),
    );
  }
  final sortedEntries = entries.values.toList()
    ..sort((a, b) => a.name.compareTo(b.name));
  return AgentCampusToolCatalog(
    tools: List.unmodifiable(sortedEntries),
    registry: registry,
  );
}

String _builtinOwner(String name) {
  if (name.startsWith('calendar.')) return '学习组织';
  if (name.startsWith('timetable.')) return '课表';
  if (name.startsWith('studyOrganizer.')) return '学习组织';
  return '宿主';
}

/// 测试/宿主可替换的校园工具提供器；默认从当前 AppState 实时装配。
typedef AgentCampusToolsLoader = Future<AgentCampusToolCatalog> Function();
