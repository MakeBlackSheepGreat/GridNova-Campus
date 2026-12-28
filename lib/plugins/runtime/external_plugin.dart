/// P1 插件包装载器：把清单、流程和视图核对为可执行的声明式插件。
library;

import 'dart:convert';
import 'dart:io';

import 'declarative_flow.dart';
import 'declarative_views.dart';
import 'host_broker.dart';
import '../contracts/host_version.dart';
import '../contracts/plugin_manifest.dart';

class PluginPageResult {
  const PluginPageResult({required this.definition, required this.data});
  final PageDefinition definition;
  final Map<String, Object?> data;
}

class ExternalPlugin {
  ExternalPlugin._({
    required this.manifest,
    required this.views,
    required this.hostVersion,
    required Map<String, DeclarativeFlow> flows,
    this.publisherKeyId,
    this.source,
  }) : _flows = flows;

  final ExternalPluginManifest manifest;
  final DeclarativeViews views;
  final String hostVersion;
  final String? publisherKeyId;
  final String? source;
  final Map<String, DeclarativeFlow> _flows;

  /// 是否登记了指定流程 id；`sourceSync` 数据源动作允许直接引用流程 id。
  bool hasFlow(String flowId) => _flows.containsKey(flowId);

  ExternalPlugin withInstallIdentity({
    String? publisherKeyId,
    String? source,
  }) => ExternalPlugin._(
    manifest: manifest,
    views: views,
    hostVersion: hostVersion,
    flows: _flows,
    publisherKeyId: publisherKeyId ?? this.publisherKeyId,
    source: source ?? this.source,
  );

  static ExternalPlugin fromJson({
    required String manifestSource,
    required String flowsSource,
    required String viewsSource,
    String hostVersion = kHostProtocolVersion,
  }) {
    final rawManifest = decodeJsonObject(
      manifestSource,
      'manifest',
      'MANIFEST_INVALID',
    );
    final manifest = ExternalPluginManifest.parse(rawManifest);
    if (!manifest.supportsHost(hostVersion)) {
      throw PluginFailure(
        'MANIFEST_HOST_INCOMPATIBLE',
        '插件要求宿主 ${manifest.hostRange}，当前 $hostVersion',
      );
    }
    final flowsDoc = decodeJsonObject(flowsSource, 'flows', 'FLOW_INVALID');
    final views = DeclarativeViews.parse(
      decodeJsonObject(viewsSource, 'views', 'VIEW_INVALID'),
    );
    final declaredFlowIds = switch (flowsDoc['flows']) {
      final Map<dynamic, dynamic> raw => {for (final key in raw.keys) '$key'},
      _ => const <String>{},
    };
    final flowIds = <String>{
      for (final contribution in manifest.contributes)
        if (contribution.flow != null) contribution.flow!,
      for (final id in views.pageIds) ...views.page(id)!.actions.values,
      for (final id in views.pageIds)
        for (final entries in views.page(id)!.sourceSync.values)
          for (final entry in entries)
            if (!views.page(id)!.actions.containsKey(entry.action) &&
                declaredFlowIds.contains(entry.action))
              entry.action,
    };
    final flows = <String, DeclarativeFlow>{
      for (final id in flowIds) id: DeclarativeFlow.fromDocument(flowsDoc, id),
    };
    for (final contribution in manifest.contributes) {
      final view = contribution.view;
      if (view == null) continue;
      if (views.page(view) == null) {
        throw PluginFailure('VIEW_NOT_FOUND', '贡献引用了未声明页面 $view');
      }
    }
    return ExternalPlugin._(
      manifest: manifest,
      views: views,
      hostVersion: hostVersion,
      flows: Map.unmodifiable(flows),
    );
  }

  static Future<ExternalPlugin> loadDirectory(
    Directory directory, {
    String hostVersion = kHostProtocolVersion,
  }) async {
    final manifestFile = FileWrapper.path(directory, 'manifest.json');
    final rawManifest = jsonDecode(await manifestFile.readAsString());
    final manifest = ExternalPluginManifest.parse(rawManifest);
    final flowsFile = FileWrapper.path(directory, manifest.flowsEntry);
    final viewsFile = FileWrapper.path(directory, manifest.viewsEntry);
    return fromJson(
      manifestSource: await manifestFile.readAsString(),
      flowsSource: await flowsFile.readAsString(),
      viewsSource: await viewsFile.readAsString(),
      hostVersion: hostVersion,
    );
  }

  PluginContribution contributionFor(String slot) {
    for (final contribution in manifest.contributes) {
      if (contribution.slot == slot) return contribution;
    }
    throw PluginFailure('CONTRIBUTION_NOT_FOUND', '插件未贡献槽位 $slot');
  }

  /// v2 页面动作：执行指定只读 flow 并返回输出，由宿主合并到当前页面数据，不直接写保险库。
  Future<Map<String, Object?>> runFlow(
    String flowId, {
    required HostBroker broker,
    required PromptHandler prompts,
    CaptchaHandler? captcha,
    int maxRequests = 16,
    Map<String, Object?>? initialVars,
    FlowStepObserver? onStep,
  }) async {
    final flow = _flows[flowId];
    if (flow == null) {
      throw PluginFailure('FLOW_NOT_FOUND', '未找到页面动作流程 $flowId');
    }
    final result = await flow.run(
      broker: broker,
      pluginId: manifest.id,
      prompts: prompts,
      captcha: captcha,
      maxRequests: maxRequests,
      initialVars: initialVars,
      onStep: onStep,
    );
    return result.outputs;
  }

  Future<PluginPageResult> runContribution({
    required String slot,
    required HostBroker broker,
    required PromptHandler prompts,
    CaptchaHandler? captcha,
    int maxRequests = 16,
  }) async {
    final contribution = contributionFor(slot);
    final flowId = contribution.flow;
    final viewId = contribution.view;
    if (flowId == null || viewId == null) {
      throw PluginFailure('CONTRIBUTION_NOT_RUNNABLE', '槽位 $slot 不是可运行页面贡献');
    }
    final flow = _flows[flowId]!;
    final result = await flow.run(
      broker: broker,
      pluginId: manifest.id,
      prompts: prompts,
      captcha: captcha,
      maxRequests: maxRequests,
    );
    return PluginPageResult(
      definition: views.page(viewId)!,
      data: result.outputs,
    );
  }
}

/// 入口名已限定为单层相对 JSON 文件；不拼接任意路径。
abstract final class FileWrapper {
  static File path(Directory directory, String relativeName) {
    if (relativeName.contains('/') ||
        relativeName.contains('\\') ||
        relativeName.contains('..')) {
      throw const PluginFailure('MANIFEST_ENTRY_INVALID', '入口须为包目录内的单层文件名');
    }
    return File('${directory.path}${Platform.pathSeparator}$relativeName');
  }
}
