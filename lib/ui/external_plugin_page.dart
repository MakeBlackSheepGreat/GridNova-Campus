/// 外部声明式插件的页面入口：读取已安装插件的视图，按宿主组件渲染；
/// v2 页面动作可执行插件声明的只读 flow，并把输出合并回当前页面数据。
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../plugins/marketplace/plugin_store_service.dart';
import '../plugins/runtime/declarative_import.dart';
import '../plugins/runtime/declarative_page.dart';
import '../plugins/runtime/declarative_runner.dart';
import '../plugins/runtime/declarative_views.dart';
import '../plugins/runtime/external_plugin.dart';
import '../plugins/runtime/host_broker.dart';
import '../plugins/runtime/io_session_network_transport.dart';
import '../plugins/runtime/plugin_consent.dart';
import '../plugins/runtime/plugin_data_snapshot.dart';
import '../plugins/runtime/plugin_manifest.dart';
import '../plugins/runtime/plugin_storage.dart';
import 'state/app_state.dart';
import 'plugin_manager_page.dart';
import 'widgets/plugin_interaction_dialogs.dart';

class ExternalPluginPage extends StatefulWidget {
  const ExternalPluginPage({
    super.key,
    required this.pluginId,
    this.viewId,
    this.store,
    this.pluginOverride,
    this.grantOverride,
    this.consentStoreOverride,
    this.storageOverride,
  });
  final String pluginId;
  final String? viewId;
  final PluginStoreService? store;
  final ExternalPlugin? pluginOverride;
  final PluginGrant? grantOverride;
  final PluginConsentStore? consentStoreOverride;
  final PluginStorage? storageOverride;

  @override
  State<ExternalPluginPage> createState() => _ExternalPluginPageState();
}

class _ExternalPluginPageState extends State<ExternalPluginPage> {
  static const Set<String> _hostResultFields = {
    'hasSyncResult',
    'syncResultStatus',
    'syncResultSummary',
    'syncResultChanges',
    'syncResultNeedsLogin',
    'syncResultOffline',
    'syncSummary',
    'sourceSyncResults',
  };

  bool _started = false;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  PageDefinition? _page;
  PageDefinition? _rootPage;
  final List<PageDefinition> _history = <PageDefinition>[];
  ExternalPlugin? _plugin;
  Map<String, Object?> _data = const {};
  bool _authorized = true;
  IoSessionNetworkTransport? _transport;
  bool _ownsTransport = false;
  PluginStorage? _storage;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _load();
    }
  }

  @override
  void dispose() {
    if (_ownsTransport) _transport?.close();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final appState = context.read<AppState>();
      final store = widget.store ?? appState.pluginStore;
      final plugin =
          widget.pluginOverride ?? await store?.loadActive(widget.pluginId);
      if (plugin == null) throw StateError('plugin unavailable');
      final requestedView = widget.viewId;
      final PageDefinition? page;
      if (requestedView != null) {
        page = plugin.views.page(requestedView);
      } else {
        PluginContribution? contribution;
        for (final c in plugin.manifest.contributes) {
          if (c.slot == 'ui.page') {
            contribution = c;
            break;
          }
        }
        if (contribution == null) throw StateError('no ui.page');
        final view = contribution.view;
        if (view == null) throw StateError('no ui.page view');
        page = plugin.views.page(view);
      }
      if (page == null) throw StateError('page missing');
      var authorized = true;
      if (widget.grantOverride == null &&
          plugin.manifest.permissions.isNotEmpty) {
        final consentStore = _resolveConsentStore(plugin, store);
        if (consentStore == null) {
          authorized = false;
        } else {
          try {
            authorized = await consentStore.hasRuntimeAuthorization(
              pluginId: plugin.manifest.id,
              publisherKeyId: plugin.publisherKeyId,
              source: plugin.source,
              permissions: plugin.manifest.permissions,
            );
          } catch (_) {
            authorized = false;
          }
        }
      }
      if (!mounted) return;
      final baseData = <String, Object?>{
        if (plugin.manifest.permissions.any(
          (p) => p.capability == PluginCapability.dataRead,
        ))
          ...buildPluginDataSnapshot(appState),
        'syncBusy': false,
        'hasSyncResult': false,
        'syncResultSummary': '',
        'syncResultChanges': '',
        'syncResultStatus': '',
        'syncResultNeedsLogin': false,
        'syncResultOffline': false,
        ...appState.pluginHostContext(plugin.manifest.id),
      };
      setState(() {
        _plugin = plugin;
        _page = page;
        _rootPage = page;
        _history.clear();
        _data = baseData;
        _authorized = authorized;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '插件页面不可用：请确认插件已启用且与当前宿主兼容';
        });
      }
    }
  }

  String _friendly(Object error) {
    if (error is PluginFailure) {
      if (error.code == 'FLOW_ASSERTION_FAILED') return error.message;
      return '${error.code}：${error.message}';
    }
    if (error is DeclarativeImportException) {
      return '${error.code}：${error.message}';
    }
    return '页面动作未能完成，请稍后重试';
  }

  Future<PluginGrant?> _ensureGrant(ExternalPlugin plugin) async {
    if (widget.grantOverride != null) return widget.grantOverride;
    final permissions = plugin.manifest.permissions;
    if (permissions.isEmpty) {
      return PluginGrant.fromManifestApproved(plugin.manifest);
    }
    final consentStore = _resolveConsentStore(plugin);
    var authorized = false;
    if (consentStore != null) {
      try {
        authorized = await consentStore.hasRuntimeAuthorization(
          pluginId: plugin.manifest.id,
          publisherKeyId: plugin.publisherKeyId,
          source: plugin.source,
          permissions: permissions,
        );
      } catch (_) {
        authorized = false;
      }
    }
    if (!authorized) {
      if (mounted && _authorized) {
        setState(() => _authorized = false);
      }
      return null;
    }
    if (mounted && !_authorized) {
      setState(() => _authorized = true);
    }
    return PluginGrant.fromManifestApproved(plugin.manifest);
  }

  PluginConsentStore? _resolveConsentStore(
    ExternalPlugin plugin, [
    PluginStoreService? store,
  ]) {
    if (widget.consentStoreOverride != null) {
      return widget.consentStoreOverride;
    }
    if (widget.pluginOverride != null &&
        widget.store == null &&
        (plugin.publisherKeyId == null || plugin.source == null)) {
      // 注入的合成插件没有安装身份，不借用无关的全局商店目录。
      return null;
    }
    final resolved =
        store ?? widget.store ?? context.read<AppState>().pluginStore;
    return resolved?.consentStore;
  }

  String _sourceSyncLabel(PageDefinition page, SourceSyncEntry entry) {
    final explicit = entry.label?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    var index = 0;
    for (final entries in page.sourceSync.values) {
      for (final candidate in entries) {
        index++;
        if (candidate.action == entry.action &&
            candidate.sourceId == entry.sourceId &&
            candidate.enabledField == entry.enabledField) {
          return '数据源 $index';
        }
      }
    }
    return '数据源';
  }

  Future<void> _refreshAuthorization() async {
    final plugin = _plugin;
    if (plugin == null || !mounted) return;
    if (widget.grantOverride != null || plugin.manifest.permissions.isEmpty) {
      if (mounted && !_authorized) setState(() => _authorized = true);
      return;
    }
    final consentStore = _resolveConsentStore(plugin);
    var authorized = false;
    if (consentStore != null) {
      try {
        authorized = await consentStore.hasRuntimeAuthorization(
          pluginId: plugin.manifest.id,
          publisherKeyId: plugin.publisherKeyId,
          source: plugin.source,
          permissions: plugin.manifest.permissions,
        );
      } catch (_) {
        authorized = false;
      }
    }
    if (!mounted) return;
    setState(() {
      _authorized = authorized;
    });
  }

  Future<void> _openPluginManager() async {
    final store = widget.store ?? context.read<AppState>().pluginStore;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => PluginManagerPage(store: store)),
    );
    if (!mounted) return;
    await _refreshAuthorization();
  }

  Future<bool> _preflightAction(String action) async {
    final plugin = _plugin;
    final page = _page;
    if (plugin == null || page == null) return false;
    if (!page.actions.containsKey(action) &&
        !page.sourceSync.containsKey(action)) {
      return true;
    }
    final grant = await _ensureGrant(plugin);
    return grant != null;
  }

  Future<void> _runAction(String action, DeclarativeActionSource source) =>
      _runActionWithSeedChecked(action, const {}, source: source);

  Future<void> _runActionWithSeed(
    String action,
    Map<String, Object?> seed,
  ) async {
    await _runActionWithSeedChecked(action, seed);
  }

  Future<void> _runExplicitLoginFollowUp(String action) {
    return _runActionWithSeedChecked(
      action,
      const {},
      source: DeclarativeActionSource.followUp,
    );
  }

  Future<void> _runActionFollowUpChain(
    List<String> actions, {
    int index = 0,
  }) async {
    if (index >= actions.length || !mounted) return;
    await _runActionWithSeedChecked(
      actions[index],
      const {},
      source: DeclarativeActionSource.followUp,
    );
    if (!mounted) return;
    await _runActionFollowUpChain(actions, index: index + 1);
  }

  Future<void> _runAutomaticOnLoadRefresh(String action) {
    return _runActionWithSeedChecked(
      action,
      const {},
      source: DeclarativeActionSource.onLoad,
      onLoadRefresh: true,
    );
  }

  /// 下拉刷新只执行页面声明的那一个动作 id；授权仍由 `_runActionWithSeedChecked`
  /// 内部按插件单次解析，数据源组在组内复用自己的 grant，不额外弹授权确认。
  Future<void> _runPullRefresh(String action) async {
    if (!mounted) return;
    await _runActionWithSeedChecked(
      action,
      const {},
      source: DeclarativeActionSource.user,
    );
  }

  Map<String, Object?> _stripHostResultFields(Map<String, Object?> outputs) => {
    for (final entry in outputs.entries)
      if (!_hostResultFields.contains(entry.key)) entry.key: entry.value,
  };

  Map<String, Object?> _preservedRefreshFields() {
    final keys = <String>{
      ..._hostResultFields,
      for (final key in _data.keys)
        if (key.endsWith('StatusLabel') || key.endsWith('StatusTone')) key,
    };
    return {
      for (final key in keys)
        if (_data.containsKey(key)) key: _data[key],
    };
  }

  Future<bool> _runActionWithSeedChecked(
    String action,
    Map<String, Object?> seed, {
    bool fromSourceSync = false,
    PluginGrant? groupGrant,
    _ActionOutcome? outcome,
    DeclarativeActionSource source = DeclarativeActionSource.user,
    bool onLoadRefresh = false,
    bool updateGlobalSyncTime = true,
  }) async {
    final plugin = _plugin;
    final page = _page;
    if (plugin == null || page == null || (!fromSourceSync && _busy)) {
      return false;
    }
    final targetView = page.routes[action];
    if (targetView != null) {
      final target = plugin.views.page(targetView);
      if (target == null) {
        _showMessage('目标页面不存在');
        outcome?.summary = '目标页面不存在';
        return false;
      }
      setState(() {
        if (action == 'back') {
          _page = _popPageStack() ?? target;
        } else {
          if (target.id != page.id) _history.add(page);
          _page = target;
        }
        _data = {..._data, ..._seedForPage(seed)};
      });
      outcome
        ?..ok = true
        ..summary = '';
      return true;
    }
    if (!fromSourceSync) {
      final groupEntries = page.sourceSync[action];
      if (groupEntries != null) {
        if (source == DeclarativeActionSource.onLoad ||
            source == DeclarativeActionSource.onTick) {
          const denied = '自动动作不允许写回';
          if (!onLoadRefresh) _showMessage(denied);
          outcome?.summary = denied;
          return false;
        }
        final result = await _runSourceSyncGroup(page, action, seed);
        outcome?.copyFrom(result);
        return result.ok;
      }
    }
    final flowId = page.actions[action];
    if (flowId == null) {
      _showMessage('该按钮尚未绑定插件动作');
      outcome?.summary = '该按钮尚未绑定插件动作';
      return false;
    }
    final appState = context.read<AppState>();
    final dataDir = appState.dataDir;
    if (!fromSourceSync) setState(() => _busy = true);
    var succeeded = false;
    final resultSyncBusy = fromSourceSync;
    try {
      final grant = groupGrant ?? await _ensureGrant(plugin);
      if (grant == null) {
        outcome?.summary = '未授权运行';
        return false;
      }
      if (!mounted) return false;
      final hostBefore = appState.pluginHostContext(plugin.manifest.id);
      if (mounted) {
        setState(() {
          _data = {..._data, ...hostBefore, 'syncBusy': true};
        });
      }
      final safeSeed = _seedForPage(seed);
      final initialVars = <String, Object?>{
        ..._data,
        ...seed,
        ...hostBefore,
        'syncBusy': true,
      };
      final transport = _transport ??= widget.pluginOverride != null
          ? (() {
              _ownsTransport = true;
              return IoSessionNetworkTransport();
            })()
          : appState.pluginSessionTransport;
      final storage = _storage ??=
          widget.storageOverride ??
          (dataDir == null
              ? MemoryPluginStorage()
              : FilePluginStorage(
                  Directory(
                    '${dataDir.path}${Platform.pathSeparator}plugin_state',
                  ),
                ));
      final outputs = await plugin.runFlow(
        flowId,
        broker: HostBroker(
          transport: transport,
          grants: {plugin.manifest.id: grant},
          storage: storage,
          calendar: _AppStateCalendarBridge(appState),
          session: _AppStateSessionBridge(appState, plugin),
        ),
        prompts: (fields) async {
          final values = await showPluginPromptDialog(context, fields);
          if (values == null) {
            throw const PluginFailure('FLOW_PROMPT_CANCELLED', '用户取消了输入');
          }
          return values;
        },
        captcha: (challenge) => showPluginCaptchaDialog(context, challenge),
        maxRequests: 16,
        initialVars: initialVars,
      );
      if (!mounted) return false;
      final hasDataRead = plugin.manifest.permissions.any(
        (p) => p.capability == PluginCapability.dataRead,
      );
      final isWriteback = outputs['writeback'] == true;
      if (isWriteback && onLoadRefresh) {
        return false;
      }
      var writebackCommitted = false;
      Map<String, Object?> resultFields = const {};
      if (isWriteback) {
        if (!grant.capabilities.contains(PluginCapability.dataWrite)) {
          const denied = PluginFailure(
            'PERMISSION_DENIED',
            '插件未获 data.write 授权',
          );
          final hostAfter = appState.pluginHostContext(plugin.manifest.id);
          if (mounted) {
            setState(() {
              _data = {
                ..._data,
                ...safeSeed,
                ...outputs,
                ...hostAfter,
                ..._writebackFailureFields(denied),
                'syncBusy': resultSyncBusy,
              };
            });
            if (!fromSourceSync) _showMessage(_friendly(denied));
          }
          outcome
            ?..ok = false
            ..summary = _friendly(denied);
          return false;
        }
        if (source != DeclarativeActionSource.user) {
          const denied = PluginFailure(
            'WRITEBACK_AUTOMATIC_DENIED',
            '自动动作不允许写回',
          );
          resultFields = _writebackFailureFields(denied);
          if (mounted && !fromSourceSync) _showMessage(_friendly(denied));
        } else {
          final transaction = DeclarativeWritebackTransaction(state: appState);
          final DeclarativeWritebackPreview preview;
          try {
            preview = await transaction.preview(
              pluginId: plugin.manifest.id,
              outputs: outputs,
            );
          } catch (error) {
            resultFields = _writebackFailureFields(error);
            if (mounted) {
              final hostAfter = appState.pluginHostContext(plugin.manifest.id);
              setState(() {
                _data = {
                  ..._data,
                  ...safeSeed,
                  ...outputs,
                  ...hostAfter,
                  ...resultFields,
                  'syncBusy': resultSyncBusy,
                };
              });
              if (!fromSourceSync) _showMessage(_friendly(error));
            }
            outcome
              ?..ok = false
              ..summary = _friendly(error)
              ..needsLogin = _isLoginError(error)
              ..offline = _isOfflineError(error);
            return false;
          }
          if (!mounted) return false;
          try {
            final saved = await _commitAutoSave(
              appState,
              transaction,
              preview,
              updateGlobalSyncTime: updateGlobalSyncTime,
            );
            if (!saved.saved) {
              throw const DeclarativeImportException(
                'WRITEBACK_NOT_SAVED',
                '写回结果未保存',
              );
            }
            resultFields = _writebackSuccessFields(saved);
            writebackCommitted = true;
          } catch (error) {
            resultFields = _writebackFailureFields(error);
            if (!fromSourceSync && mounted) _showMessage(_friendly(error));
          }
        }
      }
      if (!mounted) return false;
      final refreshed = hasDataRead
          ? buildPluginDataSnapshot(appState)
          : const <String, Object?>{};
      final hostAfter = appState.pluginHostContext(plugin.manifest.id);
      final safeOutputs = onLoadRefresh
          ? _stripHostResultFields(outputs)
          : outputs;
      final preservedRefresh = onLoadRefresh
          ? _preservedRefreshFields()
          : const <String, Object?>{};
      setState(() {
        _data = isWriteback
            ? {
                ..._data,
                ...outputs,
                ...safeSeed,
                ...refreshed,
                ...hostAfter,
                ...resultFields,
                'syncBusy': resultSyncBusy,
              }
            : {
                ..._data,
                ...refreshed,
                ...safeSeed,
                ...safeOutputs,
                ...hostAfter,
                ...preservedRefresh,
                'syncBusy': resultSyncBusy,
              };
      });
      succeeded = isWriteback ? writebackCommitted : true;
      if (outcome != null) {
        final outputSummaryRaw = outputs['syncSummary'];
        final outputSummary = outputSummaryRaw is String
            ? outputSummaryRaw.trim()
            : '';
        final writebackSummaryRaw = resultFields['syncResultSummary'];
        final writebackSummary = writebackSummaryRaw is String
            ? writebackSummaryRaw.trim()
            : '';
        if (succeeded) {
          outcome
            ..ok = true
            ..summary = isWriteback
                ? (writebackSummary.isNotEmpty ? writebackSummary : '已写回')
                : (outputSummary.isNotEmpty ? outputSummary : writebackSummary);
        } else {
          outcome
            ..ok = false
            ..summary = isWriteback
                ? (writebackSummary.isNotEmpty ? writebackSummary : '写回失败')
                : (writebackSummary.isNotEmpty
                      ? writebackSummary
                      : outputSummary)
            ..needsLogin =
                resultFields['syncResultNeedsLogin'] == true ||
                outputs['needsLogin'] == true ||
                outputs['needsReauth'] == true
            ..offline =
                resultFields['syncResultOffline'] == true ||
                outputs['offline'] == true;
        }
      }
      if (succeeded &&
          !fromSourceSync &&
          (source == DeclarativeActionSource.user ||
              source == DeclarativeActionSource.onLoad ||
              source == DeclarativeActionSource.followUp)) {
        final nextAction = _selectFollowUpAction(outputs, appState, page);
        final configuredChain =
            page.actionFollowUps[action] ?? const <String>[];
        if (nextAction != null) {
          if (nextAction != action) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _runExplicitLoginFollowUp(nextAction);
            });
          }
        } else if (configuredChain.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            final merged = <String>[
              ...configuredChain,
              if (source == DeclarativeActionSource.user &&
                  page.actionReloadOnLoad.contains(action) &&
                  page.onLoad != null &&
                  page.onLoad!.isNotEmpty &&
                  !configuredChain.contains(page.onLoad))
                page.onLoad!,
            ];
            unawaited(_runActionFollowUpChain(merged));
          });
        } else if (source == DeclarativeActionSource.user &&
            (page.actionReloadOnLoad.isEmpty ||
                page.actionReloadOnLoad.contains(action))) {
          final onLoad = page.onLoad;
          if (onLoad != null && onLoad.isNotEmpty && onLoad != action) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _runAutomaticOnLoadRefresh(onLoad);
            });
          }
        }
      }
    } catch (error) {
      if (mounted && !fromSourceSync && !onLoadRefresh) {
        _showMessage(_friendly(error));
      }
      outcome
        ?..ok = false
        ..summary = _friendly(error)
        ..needsLogin = _isLoginError(error)
        ..offline = _isOfflineError(error);
      if (fromSourceSync && mounted) {
        final hostAfter = appState.pluginHostContext(plugin.manifest.id);
        setState(() {
          _data = {
            ..._data,
            ..._writebackFailureFields(error),
            ...hostAfter,
            'syncBusy': true,
          };
        });
      }
    } finally {
      if (mounted) {
        if (fromSourceSync) {
          if (_data['syncBusy'] != true) {
            setState(() => _data = {..._data, 'syncBusy': true});
          }
        } else {
          setState(() {
            _busy = false;
            if (_data['syncBusy'] == true) {
              _data = {..._data, 'syncBusy': false};
            }
          });
        }
      }
    }
    return succeeded;
  }

  Future<_ActionOutcome> _runSourceSyncGroup(
    PageDefinition page,
    String groupAction,
    Map<String, Object?> seed,
  ) async {
    final plugin = _plugin;
    if (plugin == null) return _ActionOutcome();
    final appState = context.read<AppState>();
    final entries = page.sourceSync[groupAction] ?? const <SourceSyncEntry>[];
    final enabled = <SourceSyncEntry>[];
    final seenActions = <String>{};
    final seenSources = <String>{};
    for (final entry in entries) {
      if (_data[entry.enabledField] != true) continue;
      if (!seenActions.add(entry.action)) continue;
      if (!seenSources.add(entry.sourceId)) continue;
      enabled.add(entry);
    }
    if (enabled.isEmpty) {
      if (mounted) {
        setState(() {
          _data = {
            ..._data,
            'sourceSyncResults': const <Object?>[],
            'syncBusy': false,
          };
        });
      }
      _showMessage('没有启用的数据源');
      return _ActionOutcome(summary: '没有启用的数据源');
    }
    setState(() {
      _busy = true;
      _data = {..._data, 'syncBusy': true};
    });
    final results = <Map<String, Object?>>[];
    final detailLines = <String>[];
    final detailItems = <({String label, String status, String summary})>[];
    try {
      final grant = await _ensureGrant(plugin);
      if (grant == null) return _ActionOutcome(summary: '未授权运行');
      if (!mounted) return _ActionOutcome();
      for (var index = 0; index < enabled.length; index++) {
        if (!mounted) break;
        final entry = enabled[index];
        final recursive =
            entry.action == groupAction ||
            page.sourceSync.containsKey(entry.action) ||
            page.routes.containsKey(entry.action);
        final _ActionOutcome outcome;
        if (recursive) {
          outcome = _ActionOutcome(summary: '不支持递归的数据源动作');
        } else if (!page.actions.containsKey(entry.action)) {
          outcome = _ActionOutcome(summary: '该数据源动作未绑定流程');
        } else {
          final runOutcome = _ActionOutcome();
          final priorAllOk = results.every((item) => item['ok'] == true);
          final isLast = index == enabled.length - 1;
          await _runActionWithSeedChecked(
            entry.action,
            seed,
            fromSourceSync: true,
            groupGrant: grant,
            outcome: runOutcome,
            updateGlobalSyncTime: priorAllOk && isLast,
          );
          outcome = runOutcome;
        }
        final summary = outcome.summary.trim();
        results.add({
          'sourceId': entry.sourceId,
          'action': entry.action,
          'ok': outcome.ok,
          'summary': summary,
          'needsLogin': outcome.needsLogin,
          'offline': outcome.offline,
        });
        final status = _sourceSyncShortStatus(outcome);
        final label = _sourceSyncLabel(page, entry);
        detailItems.add((label: label, status: status.label, summary: summary));
        detailLines.add(
          '$label：${status.label}'
          '${summary.isEmpty ? '' : '（$summary）'}',
        );
        if (mounted) {
          setState(() {
            _data = {
              ..._data,
              'sourceSyncResults': List<Map<String, Object?>>.unmodifiable([
                ...results,
              ]),
              '${entry.sourceId}StatusLabel': status.label,
              '${entry.sourceId}StatusTone': status.tone,
              'syncBusy': true,
            };
          });
        }
      }
      final okCount = results.where((item) => item['ok'] == true).length;
      final allOk = results.isNotEmpty && okCount == results.length;
      final anyOk = okCount > 0;
      final needsLogin = results.any((item) => item['needsLogin'] == true);
      final offline =
          results.isNotEmpty &&
          okCount == 0 &&
          results.every((item) => item['offline'] == true);
      final String summary;
      if (results.isEmpty) {
        summary = '同步未完成';
      } else if (allOk) {
        summary = '同步完成：$okCount 个数据源已保存';
      } else if (anyOk) {
        summary = '$okCount/${results.length} 个数据源同步成功，其余未保存';
      } else if (needsLogin) {
        summary = '需要重新登录：${results.length} 个数据源未保存';
      } else if (offline) {
        summary = '网络不可用：${results.length} 个数据源未保存';
      } else {
        summary = '同步失败：${results.length} 个数据源未保存';
      }
      final hostAfter = appState.pluginHostContext(plugin.manifest.id);
      if (mounted) {
        setState(() {
          _busy = false;
          _data = {
            ..._data,
            ...hostAfter,
            'hasSyncResult': true,
            'syncResultStatus': allOk ? 'success' : 'failed',
            'syncResultSummary': summary,
            'syncResultChanges': detailLines.join('\n'),
            'syncSummary': summary,
            'syncResultNeedsLogin': needsLogin,
            'syncResultOffline': offline,
            'sourceSyncResults': List<Map<String, Object?>>.unmodifiable([
              ...results,
            ]),
            'syncBusy': false,
          };
        });
      }
      _showSyncFeedback(summary, detailItems);
      return _ActionOutcome(
        ok: allOk,
        summary: summary,
        needsLogin: needsLogin,
        offline: offline,
      );
    } catch (error) {
      final message = _friendly(error);
      if (mounted) {
        setState(() {
          _data = {
            ..._data,
            'hasSyncResult': true,
            'syncResultStatus': 'failed',
            'syncResultSummary': '同步失败：$message',
            'syncResultChanges': detailLines.join('\n'),
            'syncSummary': '同步失败：$message',
            'syncResultNeedsLogin': _isLoginError(error),
            'syncResultOffline': _isOfflineError(error),
            'sourceSyncResults': List<Map<String, Object?>>.unmodifiable([
              ...results,
            ]),
            'syncBusy': false,
          };
        });
      }
      if (detailItems.isEmpty) {
        _showMessage(message);
      } else {
        _showSyncFeedback('同步失败：$message', detailItems);
      }
      return _ActionOutcome(
        ok: false,
        summary: message,
        needsLogin: _isLoginError(error),
        offline: _isOfflineError(error),
      );
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          if (_data['syncBusy'] == true) {
            _data = {..._data, 'syncBusy': false};
          }
        });
      }
    }
  }

  ({String label, String tone}) _sourceSyncShortStatus(_ActionOutcome outcome) {
    if (outcome.ok) return (label: '同步成功', tone: 'success');
    if (outcome.needsLogin) return (label: '需要重新登录', tone: 'warning');
    return (label: '同步失败', tone: 'danger');
  }

  Future<DeclarativeWritebackResult> _commitAutoSave(
    AppState appState,
    DeclarativeWritebackTransaction transaction,
    DeclarativeWritebackPreview preview, {
    required bool updateGlobalSyncTime,
  }) async {
    final previousSyncAt = appState.repository?.document.lastSuccessfulSyncAt;
    final saved = await transaction.commit(preview, confirmed: true);
    if (!updateGlobalSyncTime && appState.repository != null) {
      final document = appState.repository!.document;
      if (document.lastSuccessfulSyncAt != previousSyncAt) {
        document.lastSuccessfulSyncAt = previousSyncAt;
        try {
          await appState.vault?.save();
        } catch (_) {
          // 数据本体已提交；时间戳恢复失败不会把已写回结果改判为失败。
        }
        appState.refreshUi();
      }
    }
    return saved;
  }

  String? _selectFollowUpAction(
    Map<String, Object?> outputs,
    AppState appState,
    PageDefinition page,
  ) {
    final recommended =
        appState.pluginHostContext(_plugin!.manifest.id)['recommendedFull'] ==
        true;
    String? nonEmpty(Object? value) {
      if (value is! String) return null;
      final trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    }

    final fallback = nonEmpty(outputs['afterLoginAction']);
    final selected = recommended
        ? (nonEmpty(outputs['afterLoginFullAction']) ?? fallback)
        : (nonEmpty(outputs['afterLoginWeeklyAction']) ?? fallback);
    if (selected == null ||
        (!page.actions.containsKey(selected) &&
            !page.sourceSync.containsKey(selected))) {
      return null;
    }
    return selected;
  }

  Map<String, Object?> _writebackSuccessFields(
    DeclarativeWritebackResult saved,
  ) {
    final extras = <String>[
      if (saved.addedPlanCourses > 0) '培养方案课程 ${saved.addedPlanCourses}',
      if (saved.addedPlanRequirements > 0)
        '学分要求 ${saved.addedPlanRequirements}',
      if (saved.profileUpdated) '学籍信息已更新',
    ];
    final summary =
        '已写回：课程 +${saved.addedCourses}，时段 +${saved.addedSessions}，'
        '成绩 +${saved.addedGrades}，考试 +${saved.addedExams}，更新 ${saved.updated}';
    final changes =
        '课程 +${saved.addedCourses} · 时段 +${saved.addedSessions} · '
        '成绩 +${saved.addedGrades} · 考试 +${saved.addedExams} · 更新 ${saved.updated}';
    return {
      'syncBusy': false,
      'hasSyncResult': true,
      'syncResultStatus': 'success',
      'syncResultSummary': extras.isEmpty
          ? summary
          : '$summary，${extras.join('，')}',
      'syncResultChanges': extras.isEmpty
          ? changes
          : '$changes · ${extras.join(' · ')}',
      'syncResultNeedsLogin': false,
      'syncResultOffline': false,
    };
  }

  Map<String, Object?> _writebackFailureFields(Object error) => {
    'syncBusy': false,
    'hasSyncResult': true,
    'syncResultStatus': 'failed',
    'syncResultSummary': '写回失败：${_friendly(error)}',
    'syncResultChanges': '',
    'syncResultNeedsLogin': _isLoginError(error),
    'syncResultOffline': _isOfflineError(error),
  };

  bool _isLoginError(Object error) {
    if (error is! PluginFailure || error.code != 'FLOW_HTTP_STATUS') {
      return false;
    }
    final match = RegExp(r'返回状态\s+(401|403)').firstMatch(error.message);
    return match != null;
  }

  bool _isOfflineError(Object error) {
    if (error is! PluginFailure) return false;
    return const {
      'SESSION_TRANSPORT_NETWORK',
      'SESSION_TRANSPORT_TIMEOUT',
      'SESSION_TRANSPORT_TLS',
      'SESSION_TRANSPORT_HTTP',
    }.contains(error.code);
  }

  Map<String, Object?> _seedForPage(Map<String, Object?> seed) {
    final out = <String, Object?>{};
    for (final entry in seed.entries) {
      if (_isSensitiveSeedKey(entry.key) || _isReservedHostKey(entry.key)) {
        continue;
      }
      out[entry.key] = entry.value;
    }
    return out;
  }

  bool _isSensitiveSeedKey(String key) {
    final normalized = key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (normalized.isEmpty) return true;
    const tokens = [
      'phone',
      'mobile',
      'otp',
      'captcha',
      'password',
      'passwd',
      'pwd',
      'secret',
      'token',
      'cookie',
      'authorization',
      'dynamiccode',
      'smscode',
      'verificationcode',
      'authcode',
      'logincode',
      'username',
      'account',
      'credential',
    ];
    if (tokens.any(normalized.contains)) return true;
    return const {'code', 'verifycode', 'validcode'}.contains(normalized);
  }

  bool _isReservedHostKey(String key) {
    final normalized = key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    return const {
      'authstate',
      'authphonemasked',
      'authlastattext',
      'authlastatiso',
      'needsreauth',
      'authenticated',
      'activesemesterid',
      'activesemestername',
      'activesemesterstartdate',
      'activesemestertotalweeks',
      'recommendedfull',
      'hassuccessfulsync',
      'lastsuccessfulsynctext',
      'lastsuccessfulsyncat',
      'syncbusy',
      'hassyncresult',
      'syncresultsummary',
      'syncresultchanges',
      'syncresultstatus',
      'syncresultneedslogin',
      'syncresultoffline',
      'writeback',
      'semesters',
      'courses',
      'sessions',
      'grades',
      'exams',
    }.contains(normalized);
  }

  void _showSyncFeedback(
    String summary,
    List<({String label, String status, String summary})> items,
  ) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.removeCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(summary),
        action: items.isEmpty
            ? null
            : SnackBarAction(
                label: '详情',
                onPressed: () {
                  if (mounted) _showSyncDetailsSheet(items);
                },
              ),
      ),
    );
  }

  Future<void> _showSyncDetailsSheet(
    List<({String label, String status, String summary})> items,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.72;
        final theme = Theme.of(sheetContext);
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '同步详情',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text('本次各数据源的实际结果', style: theme.textTheme.bodySmall),
                  const SizedBox(height: 14),
                  for (final item in items) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  item.label,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                item.status,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: item.status == '同步成功'
                                      ? theme.colorScheme.primary
                                      : theme.colorScheme.error,
                                ),
                              ),
                            ],
                          ),
                          if (item.summary.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              item.summary,
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _showMessage(String text) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.removeCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(text)));
  }

  PageDefinition? _popPageStack() {
    final current = _page;
    final plugin = _plugin;
    if (current == null || plugin == null) return null;
    if (_history.isNotEmpty) {
      return _history.removeLast();
    }
    final declaredBack = current.routes['back'];
    if (declaredBack != null && current.id != _rootPage?.id) {
      final target = plugin.views.page(declaredBack);
      if (target != null && target.id != current.id) {
        return target;
      }
    }
    return null;
  }

  bool _handleInternalSystemBack() {
    final target = _popPageStack();
    if (target == null) return false;
    setState(() {
      _page = target;
      _data = {..._data};
    });
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (page == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('插件页面')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(_error ?? '页面不可用'),
          ),
        ),
      );
    }
    final tickerEnabled = TickerMode.valuesOf(context).enabled;
    final route = ModalRoute.of(context);
    final isRouteCurrent = route?.isCurrent ?? true;
    final canInterceptBack =
        tickerEnabled &&
        isRouteCurrent &&
        (_history.isNotEmpty ||
            (page.routes['back'] != null && page.id != _rootPage?.id));
    return PopScope<void>(
      canPop: !canInterceptBack,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop || !mounted) return;
        final currentRoute = ModalRoute.of(context);
        if (!TickerMode.valuesOf(context).enabled ||
            (currentRoute != null && !currentRoute.isCurrent)) {
          return;
        }
        _handleInternalSystemBack();
      },
      child: Stack(
        children: [
          DeclarativePage(
            definition: page,
            data: _data,
            onActionWithSource: _runAction,
            onSeededAction: _runActionWithSeed,
            onSeededActionChecked: _runActionWithSeedChecked,
            onBeforeAction: _preflightAction,
            onPullRefresh: _runPullRefresh,
          ),
          if (_busy)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(minHeight: 2),
            ),
          if (!_authorized && _plugin!.manifest.permissions.isNotEmpty)
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: SafeArea(
                top: false,
                child: Card(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline_rounded, size: 18),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text('该插件尚未获得本机运行授权，请前往插件管理页启用后使用。'),
                        ),
                        TextButton(
                          onPressed: _openPluginManager,
                          child: const Text('去插件管理启用'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ActionOutcome {
  _ActionOutcome({
    this.ok = false,
    this.summary = '',
    this.needsLogin = false,
    this.offline = false,
  });

  bool ok;
  String summary;
  bool needsLogin;
  bool offline;

  void copyFrom(_ActionOutcome other) {
    ok = other.ok;
    summary = other.summary;
    needsLogin = other.needsLogin;
    offline = other.offline;
  }
}

class _AppStateSessionBridge implements HostSessionBridge {
  _AppStateSessionBridge(this.state, this.plugin);

  final AppState state;
  final ExternalPlugin plugin;

  @override
  Map<String, Object?> fieldsFor(String pluginId) =>
      state.pluginSessionFields(pluginId);

  @override
  Future<Map<String, Object?>> activate(String pluginId, String identifier) {
    if (plugin.publisherKeyId == null || plugin.source == null) {
      return Future.value(
        state.activatePluginSessionInMemory(pluginId, identifier),
      );
    }
    return state.activatePluginSessionPersisted(pluginId, identifier);
  }

  @override
  Future<Map<String, Object?>> verify(String pluginId) {
    if (plugin.publisherKeyId == null || plugin.source == null) {
      return Future.value(state.verifyPluginSession(pluginId));
    }
    return state.verifyPluginSessionPersisted(pluginId);
  }

  @override
  Future<Map<String, Object?>> logout(String pluginId) {
    if (plugin.publisherKeyId == null || plugin.source == null) {
      return Future.value(state.logoutPluginSessionInMemory(pluginId));
    }
    return state.logoutPluginSession(pluginId);
  }
}

class _AppStateCalendarBridge implements HostCalendarBridge {
  _AppStateCalendarBridge(this.state);

  final AppState state;

  @override
  Future<Map<String, Object?>> addEvent(Map<String, Object?> args) async {
    return _saveEvent(args, existing: null);
  }

  @override
  Future<Map<String, Object?>> updateEvent(Map<String, Object?> args) async {
    final existingId = (args['existingId'] ?? '').toString().trim();
    final existing = existingId.isEmpty
        ? null
        : state.calendarEvents
              .where((event) => event.id == existingId)
              .firstOrNull;
    if (existingId.isEmpty || existing == null) {
      return const {'ok': false, 'error': 'EVENT_NOT_FOUND'};
    }
    return _saveEvent(args, existing: existing);
  }

  Future<Map<String, Object?>> _saveEvent(
    Map<String, Object?> args, {
    required CalendarEvent? existing,
  }) async {
    final title = args.containsKey('title')
        ? (args['title'] ?? '').toString().trim()
        : (existing?.title ?? '');
    final rawStart = args['startAt'];
    final start = rawStart == null
        ? existing?.startAt
        : DateTime.tryParse(rawStart.toString());
    DateTime? end;
    if (args.containsKey('endAt')) {
      end = DateTime.tryParse((args['endAt'] ?? '').toString());
    } else if (existing != null && start != null) {
      end = start.add(existing.endAt.difference(existing.startAt));
    }
    if (title.isEmpty || start == null || end == null || !end.isAfter(start)) {
      return const {'ok': false, 'error': 'INVALID_EVENT'};
    }
    final relatedExamId = args.containsKey('relatedExamId')
        ? (args['relatedExamId'] ?? '').toString().trim()
        : (existing?.relatedExamId ?? '');
    final relatedExamAt = args.containsKey('relatedExamAt')
        ? DateTime.tryParse((args['relatedExamAt'] ?? '').toString())
        : existing?.relatedExamAt;
    final location = args.containsKey('location')
        ? (args['location'] ?? '').toString().trim()
        : existing?.location;
    final remindBeforeMinutes = args.containsKey('remindBeforeMinutes')
        ? int.tryParse((args['remindBeforeMinutes'] ?? '').toString())
        : existing?.remindBeforeMinutes;
    final completed = args.containsKey('completed')
        ? args['completed'] == true
        : existing?.completed;
    final ok = await state.addCalendarEvent(
      existingId: existing?.id,
      title: title,
      startAt: start,
      endAt: end,
      location: location,
      remindBeforeMinutes: remindBeforeMinutes,
      relatedExamId: relatedExamId.isEmpty ? null : relatedExamId,
      relatedExamAt: relatedExamAt,
      completed: completed,
    );
    return ok
        ? const {'ok': true}
        : const {'ok': false, 'error': 'PERSISTENCE_FAILED'};
  }

  @override
  Future<bool> removeEvent(String id) async {
    final trimmed = id.trim();
    if (trimmed.isEmpty) return false;
    await state.removeCalendarEvent(trimmed);
    return true;
  }
}
