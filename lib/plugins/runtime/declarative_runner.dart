/// 正式声明式插件运行编排：运行 flow → 收集中性 outputs → 宿主试算预览 →
/// 用户显式确认后事务式写回。插件代码不直接持有 AppState 或 Vault。
library;

import '../../ui/state/app_state.dart';
import 'declarative_flow.dart';
import 'declarative_import.dart';
import 'external_plugin.dart';
import 'host_broker.dart';
import 'plugin_manifest.dart';
import 'plugin_storage.dart';

class DeclarativeRunPreview {
  DeclarativeRunPreview._({
    required this.pluginId,
    required this.pageTitle,
    required this.outputs,
    required this.writeback,
  });
  final String pluginId;
  final String pageTitle;
  final Map<String, Object?> outputs;
  final DeclarativeWritebackResult writeback;
  bool get isEmpty => writeback.totalAdded == 0 && writeback.updated == 0;
}

class DeclarativePluginRunner {
  DeclarativePluginRunner({
    required this.plugin,
    required this.state,
    required this.transport,
    required this.grant,
    required this.prompts,
    this.captcha,
    this.slot = 'source.adapter',
    this.storage,
  });

  final ExternalPlugin plugin;
  final AppState state;
  final NetworkTransport transport;
  final PluginGrant grant;
  final PromptHandler prompts;
  final CaptchaHandler? captcha;
  final String slot;
  final PluginStorage? storage;
  DeclarativeRunPreview? _pending;

  DeclarativeRunPreview? get pending => _pending;

  /// 运行流程并生成写回预览；不会修改 AppState，直到调用 commit 且 confirmed=true。
  Future<DeclarativeRunPreview> run({int maxRequests = 16}) async {
    _pending = null;
    final broker = HostBroker(
      transport: transport,
      grants: {plugin.manifest.id: grant},
      storage: storage,
    );
    final page = await plugin.runContribution(
      slot: slot,
      broker: broker,
      prompts: prompts,
      captcha: captcha,
      maxRequests: maxRequests,
    );
    final preview = await state.applyDeclarativeImport(
      sourceId: plugin.manifest.id,
      outputs: page.data,
      dryRun: true,
    );
    final result = DeclarativeRunPreview._(
      pluginId: plugin.manifest.id,
      pageTitle: page.definition.title,
      outputs: Map<String, Object?>.unmodifiable(page.data),
      writeback: preview,
    );
    _pending = result;
    return result;
  }

  /// 仅提交本 runner 最近一次成功运行的预览；用户确认不能由插件/模型代替。
  Future<DeclarativeWritebackResult> commit(
    DeclarativeRunPreview preview, {
    required bool confirmed,
  }) async {
    if (!confirmed) {
      throw const DeclarativeImportException(
        'WRITEBACK_CONFIRMATION_REQUIRED',
        '写回数据须由用户显式确认',
      );
    }
    if (!identical(preview, _pending) ||
        preview.pluginId != plugin.manifest.id) {
      throw const DeclarativeImportException(
        'WRITEBACK_PREVIEW_STALE',
        '写回预览已过期或被新的运行替换，请重新运行并确认',
      );
    }
    final result = await state.applyDeclarativeImport(
      sourceId: preview.pluginId,
      outputs: preview.outputs,
      dryRun: false,
    );
    _pending = null;
    return result;
  }

  void discard() {
    _pending = null;
  }
}
