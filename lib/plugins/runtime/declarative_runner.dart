/// 正式声明式插件运行编排：运行 flow → 收集中性 outputs → 宿主试算预览 →
/// 用户显式确认后事务式写回。插件代码不直接持有 AppState 或 Vault。
library;

import 'dart:convert';

import '../../ui/state/app_state.dart';
import 'declarative_flow.dart';
import 'declarative_import.dart';
import 'external_plugin.dart';
import 'host_broker.dart';
import '../contracts/plugin_manifest.dart';
import 'plugin_storage.dart';

class DeclarativeRunPreview {
  DeclarativeRunPreview._({
    required this.pluginId,
    required this.sourceId,
    required this.pageTitle,
    required this.outputs,
    required this.writeback,
  });
  final String pluginId;
  final String sourceId;
  final String pageTitle;
  final Map<String, Object?> outputs;
  final DeclarativeWritebackResult writeback;
  bool get isEmpty => !writeback.hasChanges;
}

/// 供声明式页面 action 复用的事务式写回：先 dryRun 预览，确认后才提交。
class DeclarativeWritebackPreview {
  DeclarativeWritebackPreview._({
    required this.pluginId,
    required this.sourceId,
    required this.outputs,
    required this.writeback,
    required this.stateStamp,
    required this.sessionStamp,
  });
  final String pluginId;
  final String sourceId;
  final Map<String, Object?> outputs;
  final DeclarativeWritebackResult writeback;
  final String stateStamp;
  final String sessionStamp;
}

class DeclarativeWritebackTransaction {
  DeclarativeWritebackTransaction({required this.state});

  final AppState state;
  DeclarativeWritebackPreview? _pending;

  DeclarativeWritebackPreview? get pending => _pending;

  Future<DeclarativeWritebackPreview> preview({
    required String pluginId,
    required Map<String, Object?> outputs,
  }) async {
    final stateStamp = _documentStamp();
    final sessionStamp = _sessionStamp(pluginId);
    final sourceId = DeclarativeImportMapper.effectiveSourceId(
      pluginId: pluginId,
      outputs: outputs,
    );
    final result = await state.applyDeclarativeImport(
      sourceId: sourceId,
      outputs: outputs,
      dryRun: true,
    );
    if (_documentStamp() != stateStamp ||
        _sessionStamp(pluginId) != sessionStamp) {
      throw const DeclarativeImportException(
        'WRITEBACK_PREVIEW_STALE',
        '预览期间本地数据或登录状态已变化，请重新运行并确认',
      );
    }
    final preview = DeclarativeWritebackPreview._(
      pluginId: pluginId,
      sourceId: sourceId,
      outputs: Map<String, Object?>.unmodifiable(outputs),
      writeback: result,
      stateStamp: stateStamp,
      sessionStamp: sessionStamp,
    );
    _pending = preview;
    return preview;
  }

  Future<DeclarativeWritebackResult> commit(
    DeclarativeWritebackPreview preview, {
    required bool confirmed,
  }) async {
    if (!confirmed) {
      throw const DeclarativeImportException(
        'WRITEBACK_CONFIRMATION_REQUIRED',
        '写回数据须由用户显式确认',
      );
    }
    if (!identical(preview, _pending)) {
      throw const DeclarativeImportException(
        'WRITEBACK_PREVIEW_STALE',
        '写回预览已过期或被新的运行替换，请重新运行并确认',
      );
    }
    if (_sessionStamp(preview.pluginId) != preview.sessionStamp) {
      throw const DeclarativeImportException(
        'WRITEBACK_ACCOUNT_CHANGED',
        '确认前登录账号或会话状态已变化，已取消写回，请重新同步',
      );
    }
    if (_documentStamp() != preview.stateStamp) {
      throw const DeclarativeImportException(
        'WRITEBACK_PREVIEW_STALE',
        '本地数据在预览后发生变化，请重新运行并确认',
      );
    }
    final result = await state.applyDeclarativeImport(
      sourceId: preview.sourceId,
      outputs: preview.outputs,
      dryRun: false,
    );
    _pending = null;
    return result;
  }

  void discard() {
    _pending = null;
  }

  String _documentStamp() {
    final doc = state.repository?.document;
    return doc == null ? 'no-vault' : jsonEncode(doc.toJson());
  }

  String _sessionStamp(String pluginId) =>
      jsonEncode(state.pluginSessionFields(pluginId));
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
  String? _pendingStateStamp;
  String? _pendingSessionStamp;

  DeclarativeRunPreview? get pending => _pending;

  /// 运行流程并生成写回预览；不会修改 AppState，直到调用 commit 且 confirmed=true。
  Future<DeclarativeRunPreview> run({int maxRequests = 16}) async {
    _pending = null;
    _pendingStateStamp = null;
    _pendingSessionStamp = null;
    final stateStamp = _documentStamp();
    final sessionStamp = _sessionStamp(plugin.manifest.id);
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
    final sourceId = DeclarativeImportMapper.effectiveSourceId(
      pluginId: plugin.manifest.id,
      outputs: page.data,
    );
    final preview = await state.applyDeclarativeImport(
      sourceId: sourceId,
      outputs: page.data,
      dryRun: true,
    );
    if (_documentStamp() != stateStamp ||
        _sessionStamp(plugin.manifest.id) != sessionStamp) {
      throw const DeclarativeImportException(
        'WRITEBACK_PREVIEW_STALE',
        '预览期间本地数据或登录状态已变化，请重新运行并确认',
      );
    }
    final result = DeclarativeRunPreview._(
      pluginId: plugin.manifest.id,
      sourceId: sourceId,
      pageTitle: page.definition.title,
      outputs: Map<String, Object?>.unmodifiable(page.data),
      writeback: preview,
    );
    _pending = result;
    _pendingStateStamp = stateStamp;
    _pendingSessionStamp = sessionStamp;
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
    if (!grant.capabilities.contains(PluginCapability.dataWrite)) {
      throw const DeclarativeImportException(
        'PERMISSION_DENIED',
        '插件未获 data.write 授权',
      );
    }
    if (!identical(preview, _pending) ||
        preview.pluginId != plugin.manifest.id) {
      throw const DeclarativeImportException(
        'WRITEBACK_PREVIEW_STALE',
        '写回预览已过期或被新的运行替换，请重新运行并确认',
      );
    }
    if (_sessionStamp(plugin.manifest.id) != _pendingSessionStamp) {
      _pending = null;
      _pendingStateStamp = null;
      _pendingSessionStamp = null;
      throw const DeclarativeImportException(
        'WRITEBACK_ACCOUNT_CHANGED',
        '确认前登录账号或会话状态已变化，已取消写回，请重新同步',
      );
    }
    if (_documentStamp() != _pendingStateStamp) {
      _pending = null;
      _pendingStateStamp = null;
      _pendingSessionStamp = null;
      throw const DeclarativeImportException(
        'WRITEBACK_PREVIEW_STALE',
        '本地数据在预览后发生变化，已取消写回，请重新同步',
      );
    }
    final result = await state.applyDeclarativeImport(
      sourceId: preview.sourceId,
      outputs: preview.outputs,
      dryRun: false,
    );
    _pending = null;
    _pendingStateStamp = null;
    _pendingSessionStamp = null;
    return result;
  }

  void discard() {
    _pending = null;
    _pendingStateStamp = null;
    _pendingSessionStamp = null;
  }

  String _documentStamp() {
    final doc = state.repository?.document;
    return doc == null ? 'no-vault' : jsonEncode(doc.toJson());
  }

  String _sessionStamp(String pluginId) =>
      jsonEncode(state.pluginSessionFields(pluginId));
}
