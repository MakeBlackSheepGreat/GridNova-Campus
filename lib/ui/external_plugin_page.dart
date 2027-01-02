/// 外部声明式插件的页面入口：读取已安装插件的视图，按宿主组件渲染；
/// v2 页面动作可执行插件声明的只读 flow，并把输出合并回当前页面数据。
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../platform/platform_bridge.dart';
import '../plugins/browser/in_app_browser_page.dart';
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
import '../plugins/contracts/plugin_manifest.dart';
import '../plugins/runtime/plugin_session_store.dart';
import '../plugins/runtime/plugin_storage.dart';
import '../plugins/runtime/session_import.dart';
import '../school/school_profile.dart';
import '../sync/sync_changes.dart';
import 'state/app_state.dart';
import 'plugin_manager_page.dart';
import 'theme.dart';
import 'widgets/empty_state.dart';
import 'widgets/plugin_interaction_dialogs.dart';
import 'widgets/plugin_surface_card.dart';
import 'widgets/theme_page_kit.dart';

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
    @visibleForTesting this.transportOverride,
  });
  final String pluginId;
  final String? viewId;
  final PluginStoreService? store;
  final ExternalPlugin? pluginOverride;
  final PluginGrant? grantOverride;
  final PluginConsentStore? consentStoreOverride;
  final PluginStorage? storageOverride;
  final NetworkTransport? transportOverride;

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
    'sourceSyncDatasetResults',
    'syncResultWarnings',
    'syncOverall',
    'syncCurrentSource',
  };

  /// 宿主写入插件存储命名空间的最近一批数据源结果，用于跨页面重进恢复。
  static const String _persistedSourceResultsKey = 'host.sourceSync.last';

  bool _started = false;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  /// 页面 onLoad 流程失败的可读原因。首屏没有别的东西可看，失败只沉到
  /// snackbar 等于静默：集合停在空态、用户只会以为「数据没了」。
  String? _onLoadError;
  PageDefinition? _page;
  PageDefinition? _rootPage;
  final List<PageDefinition> _history = <PageDefinition>[];
  ExternalPlugin? _plugin;
  Map<String, Object?> _data = const {};
  bool _authorized = true;
  NetworkTransport? _transport;
  bool _ownsTransport = false;
  PluginStorage? _storage;

  /// 统一身份认证流程是否正在走「浏览器 → 导入」（防重复点击）。
  bool _sessionImportBusy = false;
  bool _reauthBusy = false;

  /// 本次页面里已经成功导入过会话：入口收起，除非插件回报登录态失效。
  bool _sessionImportSatisfied = false;

  /// 面板动作执行期间的实时进度总线：流程的 onStep 把「已完成/总数」写进这里，
  /// 声明了 progressField/progressTextField 的 formSheet 边跑边渲染进度条 +
  /// 文案；只更新 ValueNotifier，不重建整页。
  final DeclarativePageProgressController _progress =
      DeclarativePageProgressController();

  /// 数据源组同步的整体进度总线：组内每完成一个源推进一次，
  /// 页面数据只从这些 ValueNotifier 取 `syncOverall`/`syncCurrentSource`，
  /// 不再为进度多触发一次整页 setState。
  final SourceSyncProgressController _sourceSyncProgress =
      SourceSyncProgressController();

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
    final transport = _transport;
    if (_ownsTransport && transport is IoSessionNetworkTransport) {
      transport.close();
    }
    _progress.dispose();
    _sourceSyncProgress.dispose();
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
          ...buildPluginDataSnapshot(
            appState,
            pluginId: plugin.manifest.id,
            schoolProfileOverride: _manifestSchoolProfile(plugin),
          ),
        // 多学校安装时按 pluginId 绑定档案；缺省才回落到唯一档案。
        ...<String, Object?>{},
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
        _onLoadError = null;
      });
      unawaited(_restorePersistedSourceResults(plugin, appState.dataDir));
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '插件页面不可用：请确认插件已启用且与当前宿主兼容';
        });
      }
    }
  }

  /// 当前安装清单自带的学校档案（`school.profile` 贡献）。
  ///
  /// 注册表由插件商店异步重建，装完/启用后到刷新落地之间有窗口；这里把清单
  /// 档案直接交给快照构建，避免那个窗口里渲染出空校历（「装完必须重启」）。
  SchoolProfile? _manifestSchoolProfile(ExternalPlugin plugin) {
    for (final contribution in plugin.manifest.contributes) {
      final profile = contribution.schoolProfile;
      if (contribution.slot == 'school.profile' && profile != null) {
        return profile;
      }
    }
    return null;
  }

  /// onLoad 流程失败上报：常驻横幅 + 重试入口，直到下一次 onLoad 成功。
  void _reportOnLoadFailure(String reason) {
    if (!mounted) return;
    final message = '页面数据加载失败：$reason';
    setState(() => _onLoadError = message);
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..removeCurrentSnackBar()
      ..showMaterialBanner(
        MaterialBanner(
          content: Text(message),
          leading: const Icon(Icons.error_outline_rounded, size: 20),
          actions: <Widget>[
            TextButton(onPressed: _retryOnLoad, child: const Text('重试')),
          ],
        ),
      );
  }

  /// 重试当前页声明的 onLoad；页面本身没有 onLoad 时回落到重新加载插件页面。
  void _retryOnLoad() {
    final page = _page;
    ScaffoldMessenger.maybeOf(context)?.hideCurrentMaterialBanner();
    final action = page?.onLoad;
    if (action == null || action.isEmpty) {
      _retryLoad();
      return;
    }
    unawaited(_runAction(action, DeclarativeActionSource.onLoad));
  }

  void _clearOnLoadFailure() {
    if (_onLoadError == null) return;
    ScaffoldMessenger.maybeOf(context)?.hideCurrentMaterialBanner();
    if (mounted) setState(() => _onLoadError = null);
  }

  /// 加载失败后的可重试入口：回到加载态重新解析插件页面。
  void _retryLoad() {
    ScaffoldMessenger.maybeOf(context)?.hideCurrentMaterialBanner();
    setState(() {
      _loading = true;
      _error = null;
      _onLoadError = null;
    });
    _load();
  }

  String _friendly(Object error) {
    if (error is PluginFailure) {
      if (error.code == 'FLOW_ASSERTION_FAILED' ||
          error.code == 'FLOW_ASSERTION_NEEDS_LOGIN') {
        return error.message;
      }
      // H-26：插件本地状态写入/读取失败原本直接抛「STORAGE_LIMIT：…」这种
      // 错误码文案，用户看不懂。业务文案仍由制品自己声明（宿主不写业务中文），
      // 这里只把存储层错误码换成一句能读懂的通用说明。
      final storageText = _storageFailureText(error.code);
      if (storageText != null) return storageText;
      return '${error.code}：${error.message}';
    }
    if (error is DeclarativeImportException) {
      return '${error.code}：${error.message}';
    }
    return '页面动作未能完成，请稍后重试';
  }

  /// 存储层错误码 → 可读文案；非存储类错误返回 null 交给调用方沿用原始写法。
  static String? _storageFailureText(String code) => switch (code) {
    'STORAGE_LIMIT' => '本地存储空间不足，保存失败，请清理后再试',
    'STORAGE_CORRUPT' => '本地插件数据已损坏，保存失败，请在插件管理里重置后重试',
    'STORAGE_UNAVAILABLE' => '本机未启用插件存储，保存失败',
    'STORAGE_KEY_INVALID' => '存储键无效，保存失败',
    _ => null,
  };

  /// 插件存储：注入优先，其次按数据目录落在 `plugin_state` 下。
  PluginStorage _resolveStorage(Directory? dataDir) => _storage ??=
      widget.storageOverride ??
      (dataDir == null
          ? MemoryPluginStorage()
          : FilePluginStorage(
              Directory('${dataDir.path}${Platform.pathSeparator}plugin_state'),
            ));

  /// 跨页面重进恢复最近一批数据源结果：宿主只保存按源聚合后的失败优先状态，
  /// 避免卡片回落到最后一次单数据集写回留下的成功状态。
  Future<void> _restorePersistedSourceResults(
    ExternalPlugin plugin,
    Directory? dataDir,
  ) async {
    final List<Map<String, Object?>> rows;
    try {
      final raw = await _resolveStorage(
        dataDir,
      ).read(plugin.manifest.id, _persistedSourceResultsKey);
      if (raw is! Map) return;
      final stored = raw['sources'];
      if (stored is! List || stored.isEmpty) return;
      rows = [
        for (final row in stored)
          if (row is Map)
            {
              for (final entry in row.entries)
                entry.key.toString(): entry.value,
            },
      ];
    } catch (_) {
      return;
    }
    if (rows.isEmpty || !mounted) return;
    setState(() {
      _data = {
        ..._data,
        'sourceSyncResults': List<Map<String, Object?>>.unmodifiable(rows),
        // 页面用它决定「最近同步详情」入口是否可见；插件自己不会写这个字段。
        'hasSourceSyncResult': true,
      };
    });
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

  /// 宿主中止会话的原因（插件停用、授权范围变化等）；空表示没有中止。
  String get _authBlockReason => (_data['authBlockReason'] as String?) ?? '';

  /// 权限范围变化后由用户在本页确认，随后会话恢复原 Cookie。
  Future<void> _reauthorizePlugin() async {
    final plugin = _plugin;
    if (plugin == null || _reauthBusy) return;
    final appState = context.read<AppState>();
    final store = widget.store ?? appState.pluginStore;
    if (store == null) return;
    setState(() => _reauthBusy = true);
    try {
      final granted = await store.reauthorizeInstalled(plugin.manifest.id);
      if (!mounted) return;
      if (!granted) {
        _showMessage('重新确认失败：请到插件管理页检查插件状态');
        return;
      }
      await _refreshAuthorization();
      if (!mounted) return;
      await _load();
    } finally {
      if (mounted) setState(() => _reauthBusy = false);
    }
  }

  Future<void> _openPluginManager() async {
    final store = widget.store ?? context.read<AppState>().pluginStore;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => PluginManagerPage(store: store)),
    );
    if (!mounted) return;
    await _refreshAuthorization();
  }

  /// 插件声明的会话导入源（`session.import`）；空列表表示不需要导入会话。
  List<String> get _sessionImportOrigins {
    final plugin = _plugin;
    if (plugin == null) return const [];
    return sessionImportOrigins(plugin.manifest);
  }

  /// 统一身份认证入口是否显示：插件声明了 `session.import`，且本页还没有导入
  /// 成功；插件回报登录态失效时无条件重新显示，否则用户没有地方重新登录。
  bool get _showsSessionImport {
    if (_loading || _page == null) return false;
    if (_sessionImportOrigins.isEmpty) return false;
    if (_data['syncResultNeedsLogin'] == true || _data['needsReauth'] == true) {
      return true;
    }
    return !_sessionImportSatisfied;
  }

  /// 统一身份认证登录：在应用内浏览器走一次学校认证，返回后把该源的 Cookie
  /// 导入插件会话，插件随后就能用会话直接抓数据。
  ///
  /// 宿主不收集账号密码：用户在内置浏览器里看到的就是学校自己的登录页，只取
  /// `session.import` 声明的精确源的 Cookie 注入会话。
  Future<void> _startSessionImport() async {
    final plugin = _plugin;
    if (plugin == null || _sessionImportBusy) return;
    final origins = sessionImportOrigins(plugin.manifest);
    final entry = sessionImportEntryUri(plugin.manifest);
    if (origins.isEmpty || entry == null) return;
    if (!PlatformBridge.supported) {
      // 导出走 Android 系统 WebView 的 CookieManager：桌面端内置浏览器能打开
      // 认证页，但宿主没有读 Cookie 的通道，静默失败会让人一直点按钮。
      _showMessage('该平台暂不支持从内置浏览器导出会话');
      return;
    }
    setState(() => _sessionImportBusy = true);
    var imported = 0;
    String? failure;
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => InAppBrowserPage(initialUri: entry),
        ),
      );
      if (!mounted) return;
      imported = await _importSessionCookies(plugin, origins);
      if (imported == 0) {
        failure = '没有读到登录凭据：请确认已在页面内完成统一身份认证';
      }
    } catch (error) {
      failure = _friendly(error);
    } finally {
      if (mounted) setState(() => _sessionImportBusy = false);
    }
    if (!mounted) return;
    if (failure != null) {
      _showMessage(failure);
      return;
    }
    setState(() => _sessionImportSatisfied = true);
    _showMessage('已导入 $imported 项登录凭据');
    final onLoad = _page?.onLoad;
    if (onLoad != null && onLoad.isNotEmpty) {
      await _runAutomaticOnLoadRefresh(onLoad);
    }
  }

  /// 逐个导入源读取内置浏览器的 Cookie，解析后一次性注入插件会话。
  ///
  /// 必须攒成一批再调 [restorePersistentCookies]：它按会话整体替换 Cookie 罐，
  /// 逐个源调用会把上一个源刚导入的删掉。
  Future<int> _importSessionCookies(
    ExternalPlugin plugin,
    List<String> origins,
  ) async {
    // 传输层在第一个 await 之前取：读完 Cookie 之后再碰 context 会踩
    // use_build_context_synchronously，而且那时页面也可能已经退出。
    final transport = context.read<AppState>().pluginSessionTransport;
    final now = DateTime.now();
    final cookies = <PersistedSessionCookie>[];
    for (final origin in origins) {
      final header = await PlatformBridge.webviewCookie(origin);
      if (header == null) continue;
      cookies.addAll(
        parseSessionCookieHeader(header, origin: Uri.parse(origin), now: now),
      );
    }
    if (cookies.isEmpty) return 0;
    return transport.restorePersistentCookies(
      '${plugin.manifest.id}#session',
      cookies,
      allowedOrigins: origins,
      now: now,
    );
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

  /// 单次流程成功后的后续链：优先登录指定动作，其次声明的 followUp 链，最后回落到 onLoad 刷新。
  /// `sourceSync` 组内的单源运行不进入这里：组的 followUp 由
  /// `_scheduleSourceSyncGroupFollowUps` 在整批成功后统一排一次。
  void _scheduleFollowUpsAfterSuccess({
    required AppState appState,
    required PageDefinition page,
    required String action,
    required DeclarativeActionSource source,
    Map<String, Object?>? outputs,
  }) {
    final nextAction = outputs == null
        ? null
        : _selectFollowUpAction(outputs, appState, page);
    final configuredChain = page.actionFollowUps[action] ?? const <String>[];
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

  /// 数据源组成功后只执行组声明的 followUp 链，且只执行一次。
  /// 组没有单一 `outputs`，也不并入 onLoad 刷新：组内每个源已经各自完成读取与写回，
  /// 追加 onLoad 会让同一批同步多跑一轮流程。
  void _scheduleSourceSyncGroupFollowUps({
    required PageDefinition page,
    required String action,
  }) {
    final configuredChain = page.actionFollowUps[action] ?? const <String>[];
    if (configuredChain.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_runActionFollowUpChain(configuredChain));
    });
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
    String? flowIdOverride,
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
      // 路由子页同样要跑自己声明的 onLoad。
      //
      // 学分、登录与同步、校历、门户、培养方案都是 route 目标页，各自声明了
      // onLoad（refreshCredit / refreshSources / refreshCalendar / refresh /
      // refreshPlanState）。过去切页后直接 return，这些流程一次都不会执行，
      // 于是学分页的 creditCoursesView76、门户页的 jwServices 永远为空，页面
      // 只剩空态文案。返回上一页（back）不重跑，避免来回切换反复发请求。
      final routeOnLoad = target.onLoad;
      if (action != 'back' && routeOnLoad != null && routeOnLoad.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _page?.id != target.id) return;
          unawaited(_runAutomaticOnLoadRefresh(routeOnLoad));
        });
      }
      return true;
    }
    if (!fromSourceSync) {
      final groupEntries = page.sourceSync[action];
      if (groupEntries != null) {
        if (source == DeclarativeActionSource.onLoad ||
            source == DeclarativeActionSource.onTick ||
            source == DeclarativeActionSource.autoRun ||
            source == DeclarativeActionSource.segment) {
          const denied = '自动动作不允许写回';
          // 自动自愈动作失败要静默：用户没点任何东西，不该弹提示。
          if (!onLoadRefresh &&
              source != DeclarativeActionSource.autoRun &&
              source != DeclarativeActionSource.segment) {
            _showMessage(denied);
          }
          outcome?.summary = denied;
          return false;
        }
        final result = await _runSourceSyncGroup(
          page,
          action,
          seed,
          userInitiated: source == DeclarativeActionSource.user,
        );
        outcome?.copyFrom(result);
        if (result.ok || result.anySaved) {
          _scheduleSourceSyncGroupFollowUps(page: page, action: action);
        }
        return result.ok;
      }
    }
    final flowId = flowIdOverride ?? page.actions[action];
    if (flowId == null) {
      const message = '该按钮尚未绑定插件动作';
      if (source == DeclarativeActionSource.onLoad) {
        _reportOnLoadFailure(message);
      } else {
        _showMessage(message);
      }
      outcome?.summary = message;
      return false;
    }
    final appState = context.read<AppState>();
    final dataDir = appState.dataDir;
    if (!fromSourceSync) setState(() => _busy = true);
    var succeeded = false;
    final resultSyncBusy = fromSourceSync;
    // 面板声明了进度变量时，本次动作每一步都实时写回，结束后清空。
    final progressSpec = _sheetProgressFor(action);
    if (progressSpec != null) _progress.begin(action);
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
          ? (widget.transportOverride ??
                (() {
                  _ownsTransport = true;
                  return IoSessionNetworkTransport();
                })())
          : (widget.transportOverride ?? appState.pluginSessionTransport);
      final storage = _resolveStorage(dataDir);
      Future<Map<String, Object?>> runOnce(Set<String> attemptedOrigins) {
        final trackedTransport = _TlsOriginTrackingTransport(
          transport,
          attemptedOrigins,
        );
        return plugin.runFlow(
          flowId,
          broker: HostBroker(
            transport: trackedTransport,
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
          maxRequests: plugin.manifest.requestBudget ?? 16,
          initialVars: initialVars,
          onStep: progressSpec == null
              ? null
              : (completed, total, stepId) {
                  _publishFlowProgress(
                    action: action,
                    spec: progressSpec,
                    completed: completed,
                    total: total,
                  );
                },
        );
      }

      Map<String, Object?> outputs;
      final firstAttemptOrigins = <String>{};
      try {
        outputs = await runOnce(firstAttemptOrigins);
      } on PluginFailure catch (failure) {
        final origin = _uniqueTlsFailureOrigin(failure, firstAttemptOrigins);
        if (origin == null) rethrow;
        if (await _hasRecordedTlsException(appState, origin)) {
          final retryOrigins = <String>{};
          try {
            outputs = await runOnce(retryOrigins);
          } on PluginFailure catch (retryFailure) {
            if (_uniqueTlsFailureOrigin(retryFailure, retryOrigins) != null) {
              throw PluginFailure(
                retryFailure.code,
                '${retryFailure.message}（已重试一次仍失败）',
              );
            }
            rethrow;
          }
        } else {
          if (!mounted || fromSourceSync || onLoadRefresh) rethrow;
          if (source != DeclarativeActionSource.user) rethrow;
          if (mounted) setState(() => _busy = false);
          final confirmed = await showPluginTlsExceptionDialog(
            context,
            origin: origin,
            pluginName: plugin.manifest.name,
          );
          if (!mounted) return false;
          if (confirmed != true) rethrow;
          final granted = await _grantTlsException(appState, origin, transport);
          if (!granted) {
            throw const PluginFailure(
              'TLS_EXCEPTION_NOT_ACTIVE',
              '该站点的自签证书例外未生效，已保持严格校验',
            );
          }
          if (mounted) setState(() => _busy = true);
          final retryOrigins = <String>{};
          try {
            outputs = await runOnce(retryOrigins);
          } on PluginFailure catch (retryFailure) {
            if (_uniqueTlsFailureOrigin(retryFailure, retryOrigins) != null) {
              throw PluginFailure(
                retryFailure.code,
                '${retryFailure.message}（已重试一次仍失败）',
              );
            }
            rethrow;
          }
        }
      }
      if (!mounted) return false;
      final hasDataRead = plugin.manifest.permissions.any(
        (p) => p.capability == PluginCapability.dataRead,
      );
      final isWriteback = outputs['writeback'] == true;
      if (isWriteback &&
          (onLoadRefresh ||
              source == DeclarativeActionSource.autoRun ||
              source == DeclarativeActionSource.segment)) {
        return false;
      }
      var writebackCommitted = false;
      Map<String, Object?> resultFields = const {};
      // 插件声明的 warning / confirmedEmpty：warning 让「部分失败」也能算成功，
      // confirmedEmpty 让「合法空」不触发 IMPORT_EMPTY；两者都不写回时也不能
      // 把上一次的数据清空。
      final warnings = DeclarativeImportMapper.warningsFrom(outputs);
      final confirmedEmpty = DeclarativeImportMapper.confirmedEmptyFrom(
        outputs,
      );
      final holdsRecords = DeclarativeImportMapper.declaresRecords(outputs);
      // 只有「输出里确实声明了记录键、但一条都没有」才算本次没取到数据；
      // 一个记录键都不输出的流程（会话/日历类写回）不走这条通道。
      final declaresRecordIntent = DeclarativeImportMapper.declaresRecordIntent(
        outputs,
      );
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
        } else if (!holdsRecords && !confirmedEmpty && declaresRecordIntent) {
          // 声明了记录键却一条都没有、也没显式确认「本次确实为空」：跳过写回、
          // 保留上次结果，按部分成功呈现，而不是把旧数据清空或整源判失败。
          // 一个记录键都不输出的流程（会话/日历类写回）不在此列，仍走写回事务。
          resultFields = _retainedEmptyFields(warnings);
          if (outcome != null) {
            outcome.retainedEmpty = true;
            outcome.warnings = warnings;
          }
          if (!fromSourceSync) _showMessage('本次未取到新数据，已保留上次结果');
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
            // 变更明细要在提交前抓「现在」，提交后再抓一次做 diff；两边都用
            // 预览算出的 sourceId，才能只比对本次这个数据源。
            final beforeDocument = appState.repository?.document;
            final beforeSnapshot = beforeDocument == null
                ? null
                : SyncSnapshot.capture(beforeDocument, preview.sourceId);
            final saved = await _commitAutoSave(
              appState,
              transaction,
              preview,
              // 带 warning 的一批不算「干净成功」：不推进全局同步时间。
              updateGlobalSyncTime: updateGlobalSyncTime && warnings.isEmpty,
            );
            if (!saved.saved) {
              throw const DeclarativeImportException(
                'WRITEBACK_NOT_SAVED',
                '写回结果未保存',
              );
            }
            resultFields = _writebackSuccessFields(saved);
            if (warnings.isNotEmpty) {
              resultFields = {
                ...resultFields,
                ..._warningResultFields(warnings, saved),
              };
            }
            if (outcome != null) {
              outcome.warnings = warnings;
              outcome.records = saved.totalAdded + saved.updated;
              final afterDocument = appState.repository?.document;
              if (beforeSnapshot != null && afterDocument != null) {
                outcome.changes = beforeSnapshot.changesTo(
                  SyncSnapshot.capture(afterDocument, preview.sourceId),
                );
              }
            }
            writebackCommitted = true;
          } catch (error) {
            resultFields = _writebackFailureFields(error);
            if (!fromSourceSync && mounted) _showMessage(_friendly(error));
          }
        }
      }
      if (!mounted) return false;
      final refreshed = hasDataRead
          ? buildPluginDataSnapshot(
              appState,
              pluginId: plugin.manifest.id,
              schoolProfileOverride: _manifestSchoolProfile(plugin),
            )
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
      if (succeeded &&
          (source == DeclarativeActionSource.onLoad ||
              source == DeclarativeActionSource.autoRun)) {
        _clearOnLoadFailure();
      }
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
      // 组内单源（`fromSourceSync`）只负责自己那一次运行：followUp 归组级统一编排，
      // 这里再排会让同一批同步多派生一轮流程，产生额外的预览/提交事务。
      if (succeeded &&
          !fromSourceSync &&
          (source == DeclarativeActionSource.user ||
              source == DeclarativeActionSource.onLoad ||
              source == DeclarativeActionSource.followUp)) {
        _scheduleFollowUpsAfterSuccess(
          appState: appState,
          page: page,
          action: action,
          source: source,
          outputs: outputs,
        );
      }
      if (succeeded &&
          !fromSourceSync &&
          !onLoadRefresh &&
          source == DeclarativeActionSource.user) {
        // 成功侧此前完全静默：面板动作常带 closeOnSuccess，面板一关就再没有任何
        // 结果可见。文案优先取制品声明的信息变量，宿主不写业务中文。
        _showMessage(_successMessage(action, outputs));
      }
    } catch (error) {
      if (source == DeclarativeActionSource.autoRun ||
          source == DeclarativeActionSource.segment) {
        // 自愈动作由宿主自动触发，失败只记日志：没有用户操作就没有可解释的
        // 上下文，弹横幅只会让人以为页面坏了。下一次数据更新或重新进入页面
        // 仍会再试一次。
        debugPrint('[autorun] $action 失败：${_friendly(error)}');
      } else if (source == DeclarativeActionSource.onLoad) {
        // onLoad 失败必须留在页面上：首屏只有空集合，snackbar 一闪就没了，
        // 用户看到的是「数据凭空消失」。
        _reportOnLoadFailure(_friendly(error));
      } else if (mounted && !fromSourceSync && !onLoadRefresh) {
        final message = _friendly(error);
        // 流程异常时没有任何输出可合并，面板上的错误变量只能由宿主写回；
        // 不写回的话 errorTextField 永远渲染不出失败原因。
        final errorField = _sheetFeedbackFor(action)?.errorField;
        if (errorField != null) {
          setState(() {
            _data = {..._data, errorField: message};
          });
        }
        _showMessage(message);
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
      if (progressSpec != null) _progress.end(action);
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

  /// 同一页面同时只允许一组数据源同步。两次同步并发打同一套教务会把
  /// 先建立的会话踢掉（实测返回 901），所以第二次调用直接返回、不发请求。
  bool _sourceSyncRunning = false;

  /// 上一次整组同步失败的时间。失败后短时间内不允许立刻重跑：
  /// 教务侧对高频请求会加图形验证码，手动连点或被脚本连点都会触发。
  DateTime? _lastSyncFailureAt;

  static const Duration _syncRetryCooldown = Duration(seconds: 30);

  Future<_ActionOutcome> _runSourceSyncGroup(
    PageDefinition page,
    String groupAction,
    Map<String, Object?> seed, {
    bool userInitiated = false,
  }) async {
    final plugin = _plugin;
    if (plugin == null) return _ActionOutcome();
    if (_sourceSyncRunning) {
      _showMessage('已有同步在进行，请等待本次完成');
      return _ActionOutcome(summary: '已有同步在进行');
    }
    // 冷却只拦自动重试：用户自己点的同步始终放行，避免刚失败一次就点不动。
    final lastFailure = _lastSyncFailureAt;
    if (!userInitiated &&
        lastFailure != null &&
        DateTime.now().difference(lastFailure) < _syncRetryCooldown) {
      _showMessage('上次同步刚失败，请稍后再试');
      return _ActionOutcome(summary: '上次同步刚失败，请稍后再试');
    }
    _sourceSyncRunning = true;
    final appState = context.read<AppState>();
    final entries = page.sourceSync[groupAction] ?? const <SourceSyncEntry>[];
    final enabled = <SourceSyncEntry>[];
    // 同一数据源可以拆成多个独立数据集动作（课表/成绩/培养方案/学籍），
    // 每个动作各自读、各自写回；只折叠完全相同的「数据源 + 动作」声明。
    final seenEntries = <String>{};
    for (final entry in entries) {
      if (_data[entry.enabledField] != true) continue;
      if (!seenEntries.add('${entry.sourceId}\u0000${entry.action}')) continue;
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
    // 组级进度从 0 起算：源总数一开始就定下来，组内每完成一个源推进一格。
    _sourceSyncProgress.begin(enabled.length);
    final results = <Map<String, Object?>>[];
    final detailLines = <String>[];
    final failedLabels = <String>[];
    // 同一数据源在登录失效 / 断网后，后续数据集动作直接跳过，避免重复弹验证码；
    // 其他数据源继续执行。
    final blockedSources = <String, _ActionOutcome>{};
    final detailItems = <PluginSyncDetailItem>[];
    final collectedChanges = <SyncChange>[];
    var collectedRecords = 0;
    final tallies = <String, _SourceSyncTally>{};
    final sourceOrder = <String>[];
    try {
      final grant = await _ensureGrant(plugin);
      if (grant == null) return _ActionOutcome(summary: '未授权运行');
      if (!mounted) return _ActionOutcome();
      for (var index = 0; index < enabled.length; index++) {
        if (!mounted) break;
        final entry = enabled[index];
        _sourceSyncProgress.enter(index, entry.sourceId);
        final recursive =
            entry.action == groupAction ||
            page.sourceSync.containsKey(entry.action) ||
            page.routes.containsKey(entry.action);
        final entryFlowId =
            page.actions[entry.action] ??
            (plugin.hasFlow(entry.action) ? entry.action : null);
        final blockedBy = blockedSources[entry.sourceId];
        final _ActionOutcome outcome;
        var skipped = false;
        if (blockedBy != null) {
          skipped = true;
          outcome = _ActionOutcome(
            summary: blockedBy.needsLogin
                ? '同一数据源登录状态已失效，已跳过'
                : '同一数据源网络不可用，已跳过',
            needsLogin: blockedBy.needsLogin,
            offline: blockedBy.offline,
          );
        } else if (recursive) {
          outcome = _ActionOutcome(summary: '不支持递归的数据源动作');
        } else if (entryFlowId == null) {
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
            flowIdOverride: entryFlowId,
          );
          outcome = runOutcome;
          if (!outcome.ok && (outcome.needsLogin || outcome.offline)) {
            blockedSources[entry.sourceId] = outcome;
          }
        }
        final summary = outcome.summary.trim();
        final label = _sourceSyncLabel(page, entry);
        final status = skipped
            ? (label: '已跳过', tone: 'warning')
            : outcome.retainedEmpty
            ? (label: '部分成功', tone: 'warning')
            : _sourceSyncShortStatus(outcome);
        collectedChanges.addAll(outcome.changes);
        collectedRecords += outcome.records;
        final tally = tallies.putIfAbsent(entry.sourceId, () {
          sourceOrder.add(entry.sourceId);
          return _SourceSyncTally();
        })..record(outcome);
        results.add({
          'sourceId': entry.sourceId,
          'action': entry.action,
          'label': label,
          'statusLabel': status.label,
          'statusTone': status.tone,
          'skipped': skipped,
          'ok': outcome.ok || outcome.retainedEmpty,
          'summary': summary,
          'needsLogin': outcome.needsLogin,
          'offline': outcome.offline,
          'warnings': List<String>.unmodifiable(outcome.warnings),
          'retainedEmpty': outcome.retainedEmpty,
        });
        detailItems.add((
          label: label,
          status: status.label,
          summary: summary,
          tone: status.tone,
          warnings: outcome.warnings,
        ));
        if (!outcome.ok) failedLabels.add(label);
        detailLines.add(
          '$label：${status.label}'
          '${summary.isEmpty ? '' : '（$summary）'}',
        );
        // 这个源已经出结果：进度推进一格，当前源停在它上面。
        _sourceSyncProgress.advance(index + 1);
        if (mounted) {
          final aggregate = _sourceSyncAggregateStatus(tally);
          final sourceRows = _sourceSyncAggregateRows(
            sourceOrder,
            tallies,
            results,
          );
          setState(() {
            _data = {
              ..._data,
              'sourceSyncResults': List<Map<String, Object?>>.unmodifiable(
                sourceRows,
              ),
              'sourceSyncDatasetResults':
                  List<Map<String, Object?>>.unmodifiable([...results]),
              '${entry.sourceId}StatusLabel': aggregate.label,
              '${entry.sourceId}StatusTone': aggregate.tone,
              ..._sourceSyncProgress.pageFields.value,
          'hasSourceSyncResult': true,
              'syncBusy': true,
            };
          });
        }
      }
      var fullOkSources = 0;
      var partialSources = 0;
      var failedSources = 0;
      for (final sourceId in sourceOrder) {
        final tally = tallies[sourceId]!;
        if (tally.allOk) {
          fullOkSources++;
        } else if (tally.anyOk) {
          partialSources++;
        } else {
          failedSources++;
        }
        final aggregate = _sourceSyncAggregateStatus(tally);
        if (mounted) {
          setState(() {
            _data = {
              ..._data,
              '${sourceId}StatusLabel': aggregate.label,
              '${sourceId}StatusTone': aggregate.tone,
            };
          });
        }
      }
      final sourceCount = sourceOrder.length;
      final allOk = sourceCount > 0 && fullOkSources == sourceCount;
      final anyOk = results.any((item) => item['ok'] == true);
      // 有 warning 或有数据集保留上次结果的一批不算「干净成功」：整体按部分完成
      // 呈现，全局同步时间也不推进。
      final warned = results.any(
        (item) => (item['warnings'] as List?)?.isNotEmpty == true,
      );
      final retainedAny = results.any((item) => item['retainedEmpty'] == true);
      final allClean = allOk && !warned && !retainedAny;
      final needsLogin = results.any((item) => item['needsLogin'] == true);
      final offline =
          results.isNotEmpty &&
          !anyOk &&
          results.every((item) => item['offline'] == true);
      final String summary;
      if (sourceCount == 0) {
        summary = '同步未完成';
      } else if (allOk) {
        summary = warned || retainedAny
            ? '同步部分完成：$sourceCount 个数据源已保存，部分数据未取到'
            : '同步完成：$sourceCount 个数据源已保存';
      } else if (partialSources > 0) {
        final parts = <String>[
          if (fullOkSources > 0) '$fullOkSources 个数据源已保存',
          '$partialSources 个数据源部分保存',
          if (failedSources > 0) '$failedSources 个数据源未保存',
        ];
        final failedHint = failedLabels.isEmpty
            ? ''
            : '（未保存：${failedLabels.take(3).join('、')}'
                  '${failedLabels.length > 3 ? ' 等 ${failedLabels.length} 项' : ''}）';
        summary = '同步部分完成：${parts.join('，')}$failedHint';
      } else if (anyOk) {
        // 基准原句：「N/M 个数据源同步成功，共 K 条记录」，K 取本批写回的记录数。
        summary =
            '$fullOkSources/$sourceCount 个数据源同步成功，共 $collectedRecords 条记录';
      } else if (needsLogin) {
        summary = '需要重新登录：$sourceCount 个数据源未保存';
      } else if (offline) {
        // 基准原句：全部连不上时不要引导重新登录（重登也没用），直接指向校园网 / atrust。
        summary = '连不上学校服务器，请确认已连校园网或开启 atrust';
      } else {
        summary = '同步失败：$sourceCount 个数据源未保存';
      }
      final sourceRows = _sourceSyncAggregateRows(
        sourceOrder,
        tallies,
        results,
      );
      // 带 warning / 保留上次结果的一批即使全部写回成功也只算部分完成。
      final resultStatus = allClean
          ? 'success'
          : (anyOk ? 'partial' : 'failed');
      final hostAfter = appState.pluginHostContext(plugin.manifest.id);
      // 整批收尾：进度固定为 1，当前源清空；值从同一次重建里落进页面数据。
      _sourceSyncProgress.finish();
      _sourceSyncRunning = false;
      _lastSyncFailureAt = allClean ? null : DateTime.now();
      if (mounted) {
        setState(() {
          _busy = false;
          _data = {
            ..._data,
            ...hostAfter,
            'hasSyncResult': true,
            'syncResultStatus': resultStatus,
            'syncResultWarnings': List<String>.unmodifiable([
              for (final item in results)
                ...?(item['warnings'] as List?)?.cast<String>(),
            ]),
            'syncResultSummary': summary,
            'syncResultChanges': detailLines.join('\n'),
            'syncSummary': summary,
            'syncResultNeedsLogin': needsLogin,
            'syncResultOffline': offline,
            'sourceSyncResults': List<Map<String, Object?>>.unmodifiable(
              sourceRows,
            ),
            'sourceSyncDatasetResults': List<Map<String, Object?>>.unmodifiable(
              [...results],
            ),
            ..._sourceSyncProgress.pageFields.value,
          'hasSourceSyncResult': true,
            'syncBusy': false,
          };
        });
      }
      // 存储写入不阻塞本批结果：文件 I/O 失败或变慢都不影响已经完成的同步反馈。
      unawaited(
        _persistSourceSyncResults(
          plugin: plugin,
          dataDir: appState.dataDir,
          rows: sourceRows,
        ),
      );
      _showSyncFeedback(
        summary,
        detailItems,
        changes: collectedChanges,
        records: collectedRecords,
      );
      await _refreshAfterSourceSyncGroup(page, groupAction);
      return _ActionOutcome(
        ok: allClean,
        anySaved: anyOk,
        summary: summary,
        needsLogin: needsLogin,
        offline: offline,
      );
    } catch (error) {
      final message = _friendly(error);
      _sourceSyncProgress.finish();
      _sourceSyncRunning = false;
      _lastSyncFailureAt = DateTime.now();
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
            ..._sourceSyncProgress.pageFields.value,
          'hasSourceSyncResult': true,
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
      // 任何退出路径（含提前 return / 抛异常）都不把整体进度留在半途：整批结束即 1。
      _sourceSyncProgress.finish();
      if (mounted) {
        setState(() {
          _busy = false;
          _data = {
            ..._data,
            ..._sourceSyncProgress.pageFields.value,
          'hasSourceSyncResult': true,
            if (_data['syncBusy'] == true) 'syncBusy': false,
          };
        });
      }
    }
  }

  ({String label, String tone}) _sourceSyncShortStatus(_ActionOutcome outcome) {
    if (outcome.ok) {
      // 写回成功但有 warning：数据是新的，但有一部分没取到。
      return outcome.warnings.isEmpty
          ? (label: '同步成功', tone: 'success')
          : (label: '部分成功', tone: 'warning');
    }
    if (outcome.needsLogin) return (label: '需要重新登录', tone: 'warning');
    return (label: '同步失败', tone: 'danger');
  }

  /// 一个数据源下所有数据集动作的合并状态：全部成功才显示成功，
  /// 有成功有失败显示部分成功，全失败按失败原因区分登录失效与普通失败。
  ({String label, String tone}) _sourceSyncAggregateStatus(
    _SourceSyncTally tally,
  ) {
    if (tally.allOk) {
      return tally.hasWarnings || tally.hasRetained
          ? (label: '部分成功', tone: 'warning')
          : (label: '同步成功', tone: 'success');
    }
    if (tally.anyOk) return (label: '部分成功', tone: 'warning');
    if (tally.needsLogin) return (label: '需要重新登录', tone: 'warning');
    if (tally.offline) return (label: '网络不可用', tone: 'warning');
    return (label: '同步失败', tone: 'danger');
  }

  /// 数据源卡片用的聚合行：一个数据源一行，`ok` 只有该源全部数据集成功才为真。
  /// 失败优先，避免「任意一项成功即成功」把部分失败显示成整体成功。
  List<Map<String, Object?>> _sourceSyncAggregateRows(
    List<String> sourceOrder,
    Map<String, _SourceSyncTally> tallies,
    List<Map<String, Object?>> datasetRows,
  ) {
    final rows = <Map<String, Object?>>[];
    for (final sourceId in sourceOrder) {
      final tally = tallies[sourceId];
      if (tally == null) continue;
      final aggregate = _sourceSyncAggregateStatus(tally);
      final dataset = datasetRows.where((row) => row['sourceId'] == sourceId);
      // 同一数据源下多个数据集各自产出「已写回：…」整句，直接拼会出现重复，
      // 交给 mergeWritebackSummaries 合成一条。
      String summaryOf(bool ok) => mergeWritebackSummaries(
        dataset
            .where((row) => (row['ok'] == true) == ok)
            .map((row) => (row['summary'] as String?) ?? '')
            .where((summary) => summary.isNotEmpty)
            .toList(),
      );
      rows.add({
        'sourceId': sourceId,
        'label': aggregate.label,
        'ok': tally.allOk,
        'partial': tally.anyOk && !tally.allOk,
        'summary': tally.allOk ? summaryOf(true) : summaryOf(false),
        'needsLogin': tally.needsLogin,
        'offline': tally.offline,
      });
    }
    return rows;
  }

  Future<void> _persistSourceSyncResults({
    required ExternalPlugin plugin,
    required Directory? dataDir,
    required List<Map<String, Object?>> rows,
  }) async {
    try {
      await _resolveStorage(dataDir).write(
        plugin.manifest.id,
        _persistedSourceResultsKey,
        {'at': DateTime.now().toUtc().toIso8601String(), 'sources': rows},
      );
    } catch (_) {
      // 结果已写入页面与保险库；聚合状态持久化失败不影响本次同步结果。
    }
  }

  /// 整批同步结束后重跑一次页面 onLoad，让快照派生字段（成绩、绩点、统计）
  /// 立即反映刚写回的数据；onLoad 自身是数据源组时跳过，避免重复同步。
  Future<void> _refreshAfterSourceSyncGroup(
    PageDefinition page,
    String groupAction,
  ) async {
    if (!mounted) return;
    final onLoad = page.onLoad;
    if (onLoad == null || onLoad.isEmpty) return;
    if (onLoad == groupAction || page.sourceSync.containsKey(onLoad)) return;
    await _runAutomaticOnLoadRefresh(onLoad);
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

  /// 写回成功但带 warning：状态降为 `partial`，摘要指向同步详情。
  Map<String, Object?> _warningResultFields(
    List<String> warnings,
    DeclarativeWritebackResult saved,
  ) => {
    'syncResultStatus': 'partial',
    'syncResultSummary': '部分数据未取到，请查看同步详情',
    'syncResultWarnings': List<String>.unmodifiable(warnings),
    'syncResultChanges':
        '已写回：课程 +${saved.addedCourses} · 时段 +${saved.addedSessions}'
        ' · 成绩 +${saved.addedGrades} · 考试 +${saved.addedExams} · 更新 ${saved.updated}，'
        '另有 ${warnings.length} 项未取到',
  };

  /// 一条记录都没取到且未确认空：跳过写回、保留上次数据，按部分成功呈现。
  Map<String, Object?> _retainedEmptyFields(List<String> warnings) => {
    'syncBusy': false,
    'hasSyncResult': true,
    'syncResultStatus': 'partial',
    'syncResultSummary': '本次未取到新数据，已保留上次结果',
    'syncResultChanges': '',
    'syncResultWarnings': List<String>.unmodifiable(warnings),
    'syncResultNeedsLogin': false,
    'syncResultOffline': false,
  };

  /// 页面内表单面板（formSheet）声明的反馈变量。
  ///
  /// 制品把用户可见的成功/失败文案声明成页面变量（如 `infoTextField: smsInfo`、
  /// `errorTextField: smsError`），面板自己只负责渲染；流程异常时没有任何输出可
  /// 合并，必须由宿主把文案写回这些变量，否则面板上的错误行永远是空的。
  ({String? infoField, String? errorField})? _sheetFeedbackFor(String action) {
    final page = _page;
    if (page == null) return null;
    for (final sheet in _formSheetsFor(page.root, action)) {
      return (infoField: sheet.infoTextField, errorField: sheet.errorTextField);
    }
    return null;
  }

  /// 声明了实时进度的表单面板：动作执行期间由流程 onStep 写回这些变量。
  ///
  /// 面板只声明 progressField/progressTextField 就有进度条 + 文案；动作结束
  /// 后宿主清空实时值，面板回到流程输出与页面数据的原值。
  ({
    String? progressField,
    String? progressTextField,
    String progressTextTemplate,
  })?
  _sheetProgressFor(String action) {
    final page = _page;
    if (page == null) return null;
    for (final sheet in _formSheetsFor(page.root, action)) {
      if (sheet.progressField == null && sheet.progressTextField == null) {
        continue;
      }
      return (
        progressField: sheet.progressField,
        progressTextField: sheet.progressTextField,
        progressTextTemplate: sheet.progressTextTemplate,
      );
    }
    return null;
  }

  /// 把一步流程进度换算成面板变量并发布：进度条取 0..1，文案按模板替换
  /// （`{{completed}}`/`{{total}}`/`{{percent}}`）。
  void _publishFlowProgress({
    required String action,
    required ({
      String? progressField,
      String? progressTextField,
      String progressTextTemplate,
    })
    spec,
    required int completed,
    required int total,
  }) {
    final ratio = total <= 0 ? 0.0 : (completed / total).clamp(0.0, 1.0);
    final fields = <String, Object?>{};
    final progressField = spec.progressField;
    if (progressField != null) fields[progressField] = ratio;
    final textField = spec.progressTextField;
    if (textField != null) {
      final percent = (ratio * 100).round();
      fields[textField] = spec.progressTextTemplate
          .replaceAll('{{completed}}', '$completed')
          .replaceAll('{{total}}', '$total')
          .replaceAll('{{percent}}', '$percent');
    }
    _progress.publish(action, fields);
  }

  /// 深度优先找出声明了该动作的表单面板，取第一份命中的声明。
  Iterable<V2FormSheetSpec> _formSheetsFor(ViewNode root, String action) sync* {
    final pending = <ViewNode>[root];
    while (pending.isNotEmpty) {
      final node = pending.removeLast();
      if (node is V2FormSheetSpec &&
          node.actions.any((entry) => entry.action == action)) {
        yield node;
      }
      pending.addAll(_containedNodes(node));
    }
  }

  /// 子节点表统一走 `v2ContainedNodes`（与解析期遍历同一份定义）；新增容器
  /// 节点类型时只需在那里补一条，这里不必再跟一遍。
  List<ViewNode> _containedNodes(ViewNode node) => v2ContainedNodes(node);

  /// 成功提示文案：优先用制品声明的信息变量（流程已 emit 进页面数据），其次流程
  /// 输出里的摘要字段，最后退回通用文案，避免把业务中文硬编码在宿主里。
  String _successMessage(String action, Map<String, Object?> outputs) {
    final infoField = _sheetFeedbackFor(action)?.infoField;
    if (infoField != null) {
      final value = _data[infoField];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    for (final key in const ['syncSummary', 'message', 'summary']) {
      final value = outputs[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return '操作已完成';
  }

  bool _isLoginError(Object error) {
    if (error is! PluginFailure) return false;
    // 插件用 `errorKind: needsLogin` 显式标记的登录态断言：这是唯一「断言失败
    // 即登录失效」的可靠来源，真实教务失效常常是 200 + 登录页。
    if (error.code == 'FLOW_ASSERTION_NEEDS_LOGIN') return true;
    if (error.code == 'FLOW_HTTP_STATUS') {
      return RegExp(r'返回状态\s+(401|403)').hasMatch(error.message);
    }
    // 未标记来源的普通断言只按登录态文案兜底判定，避免把所有断言失败都当成
    // 登录失效（那会让「页面结构变了」也跳到重新登录）。
    if (error.code == 'FLOW_ASSERTION_FAILED') {
      return _loginStateHints.any(error.message.contains);
    }
    return false;
  }

  /// 未显式标记来源时，只有这些文案才被认作登录态失效。
  static const List<String> _loginStateHints = [
    '登录状态已失效',
    '会话已失效',
    '请重新验证手机号',
    '需要重新登录',
    '请先登录',
    'login_slogin',
  ];

  bool _isOfflineError(Object error) {
    if (error is! PluginFailure) return false;
    return const {
      'SESSION_TRANSPORT_NETWORK',
      'SESSION_TRANSPORT_TIMEOUT',
      'SESSION_TRANSPORT_TLS',
      'SESSION_TRANSPORT_HTTP',
    }.contains(error.code);
  }

  Future<bool> _hasRecordedTlsException(
    AppState appState,
    String origin,
  ) async {
    try {
      if (await appState.hasPluginTlsException(_plugin!.manifest.id, origin)) {
        return true;
      }
    } catch (_) {}
    try {
      final plugin = _plugin!;
      final store = widget.store ?? appState.pluginStore;
      final consentStore = widget.consentStoreOverride ?? store?.consentStore;
      if (consentStore == null) return false;
      return await consentStore.hasTlsExceptionConsent(
        pluginId: plugin.manifest.id,
        publisherKeyId: plugin.publisherKeyId,
        source: plugin.source,
        permissions: plugin.manifest.permissions,
        origin: origin,
      );
    } catch (_) {
      return false;
    }
  }

  Future<bool> _grantTlsException(
    AppState appState,
    String origin,
    NetworkTransport transport,
  ) async {
    final granted = await appState.authorizePluginTlsException(
      _plugin!.manifest.id,
      origin,
    );
    if (granted &&
        transport is IoSessionNetworkTransport &&
        !identical(transport, appState.pluginSessionTransport)) {
      transport.updateTlsExceptionPolicy(
        appState.pluginSessionTransport.tlsExceptionPolicy,
      );
    }
    if (granted) return true;
    try {
      final store = widget.store ?? appState.pluginStore;
      final plugin = _plugin!;
      await store?.consentStore.rememberTlsExceptionConsent(
        pluginId: plugin.manifest.id,
        publisherKeyId: plugin.publisherKeyId,
        source: plugin.source,
        permissions: plugin.manifest.permissions,
        origin: origin,
      );
      await appState.refreshPluginTransportPolicy();
      return await appState.hasPluginTlsException(plugin.manifest.id, origin);
    } catch (_) {
      return false;
    }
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
    List<PluginSyncDetailItem> items, {
    List<SyncChange> changes = const [],
    int records = 0,
  }) {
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
                  if (mounted) {
                    _showSyncDetailsSheet(
                      items,
                      changes: changes,
                      records: records,
                    );
                  }
                },
              ),
      ),
    );
  }

  /// 同步变更 sheet：标题与副标题优先用制品声明的文案，缺省走宿主兜底文案。
  Future<void> _showSyncDetailsSheet(
    List<PluginSyncDetailItem> items, {
    List<SyncChange> changes = const [],
    int records = 0,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return PluginSyncDetailsSheet(
          items: items,
          changes: changes,
          records: records,
          title:
              _declaredSyncText(const [
                'syncDetailTitle',
                'syncSheetTitle',
              ], fallback: '同步详情') ??
              '同步详情',
          subtitle: _declaredSyncText(const [
            'syncDetailSubtitle',
            'syncSheetSubtitle',
          ]),
        );
      },
    );
  }

  /// 制品可声明的 sheet 文案变量：取第一条非空值，缺省返回 [fallback]。
  String? _declaredSyncText(List<String> keys, {String? fallback}) {
    for (final key in keys) {
      final value = _data[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return fallback;
  }

  /// 统一身份认证入口卡片：一行说明 + 登录按钮 + 「稍后」收起。
  ///
  /// 卡片贴在 AppBar 下沿而不是塞进插件页自己的标题栏：标题由声明式页面渲染，
  /// 宿主只补一条入口，不去改插件声明的视图结构。
  Widget _sessionImportCard(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PluginSurfaceCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.verified_user_outlined, size: 18, color: scheme.primary),
            const SizedBox(width: kIconTextGap),
            const Expanded(
              child: Text(
                '统一身份认证：在应用内登录一次，插件即可直接读取教务数据',
                style: TextStyle(fontSize: 13, height: 1.35),
              ),
            ),
            IconButton(
              tooltip: '稍后再说',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close_rounded, size: 18),
              onPressed: _sessionImportBusy
                  ? null
                  : () => setState(() => _sessionImportSatisfied = true),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: _sessionImportBusy ? null : _startSessionImport,
            icon: const Icon(Icons.login_rounded, size: 18),
            label: Text(_sessionImportBusy ? '正在读取登录凭据…' : '统一身份认证登录'),
          ),
        ),
      ],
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
      return const ThemePageScaffold(
        title: '插件页面',
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (page == null) {
      return ThemePageScaffold(
        title: '插件页面',
        body: EmptyState(
          icon: Icons.extension_off_rounded,
          title: '插件页面打不开',
          message: _error ?? '页面不可用',
          actionLabel: '重试',
          onAction: _retryLoad,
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
          ThemePageBackdrop(
            child: Theme(
              data: Theme.of(context).copyWith(
                scaffoldBackgroundColor: Colors.transparent,
                appBarTheme: Theme.of(context).appBarTheme.copyWith(
                  backgroundColor: Colors.transparent,
                  surfaceTintColor: Colors.transparent,
                  elevation: 0,
                  scrolledUnderElevation: 0,
                  centerTitle: true,
                  titleTextStyle: AppTheme.titleLarge.copyWith(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
              child: DeclarativePage(
                definition: page,
                data: _data,
                onActionWithSource: _runAction,
                onSeededAction: _runActionWithSeed,
                onSeededActionChecked: _runActionWithSeedChecked,
                onBeforeAction: _preflightAction,
                onPullRefresh: _runPullRefresh,
                progressController: _progress,
                isBusy: () => _busy,
              ),
            ),
          ),
          if (_busy)
            Positioned(
              // 顶部进度条要让开状态栏，否则会压在时钟与信号图标上。
              top: MediaQuery.paddingOf(context).top,
              left: 0,
              right: 0,
              child: const LinearProgressIndicator(minHeight: 2),
            ),
          if (_showsSessionImport)
            Positioned(
              // 贴在 AppBar 下沿：插件页标题由声明式页面渲染，宿主入口不压标题。
              top: MediaQuery.paddingOf(context).top + kToolbarHeight + 4,
              left: 12,
              right: 12,
              child: SafeArea(top: false, child: _sessionImportCard(context)),
            ),
          if (!_authorized && _plugin!.manifest.permissions.isNotEmpty)
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: SafeArea(
                top: false,
                child: PluginSurfaceCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline_rounded, size: 18),
                      const SizedBox(width: kIconTextGap),
                      Expanded(
                        child: Text(_authBlockReason == 'permissionChanged'
                            ? '插件更新后的权限范围有变化，需重新确认权限；确认后原登录状态可继续使用。'
                            : '该插件尚未获得本机运行授权，请前往插件管理页启用后使用。'),
                      ),
                      if (_authBlockReason == 'permissionChanged')
                        TextButton(
                          onPressed: _reauthBusy ? null : _reauthorizePlugin,
                          child: const Text('重新确认权限'),
                        )
                      else
                        TextButton(
                          onPressed: _openPluginManager,
                          child: const Text('去插件管理启用'),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 数据源组同步的整体进度总线（对齐 5.1.1 `SyncProgress` 的 index/total/overall）。
///
/// 组同步按声明顺序串行跑多个数据源，整体进度按「已完成源数 / 源总数」折算：
/// 进组前归零，每进入一个源换一次当前源，每完成一个源推进一格，整批结束固定为 1。
/// 进度只推进 [ValueNotifier]，页面数据从 [pageFields] 取
/// `syncOverall`/`syncCurrentSource`，不为进度额外触发整页 setState。
class SourceSyncProgressController {
  /// 0..1 的整批进度，单调不减；整批结束为 1。
  final ValueNotifier<double> overall = ValueNotifier<double>(0);

  /// 正在同步（或刚同步完）的数据源 id；整批结束后清空。
  final ValueNotifier<String?> currentSource = ValueNotifier<String?>(null);

  /// 页面数据字段视图，供声明式面板直接合并。
  final ValueNotifier<Map<String, Object?>> pageFields =
      ValueNotifier<Map<String, Object?>>(const <String, Object?>{
        'syncOverall': 0.0,
        'syncCurrentSource': null,
      });

  int _total = 0;

  /// 本批数据源总数；没有在跑的批次时为 0。
  int get total => _total;

  /// 开始一批组同步：进度归零，当前源清空。
  void begin(int total) {
    _total = total < 0 ? 0 : total;
    overall.value = 0;
    currentSource.value = null;
    _publish();
  }

  /// 进入第 [index] 个源（0 基）：进度停在已完成的源数上。
  void enter(int index, String sourceId) {
    currentSource.value = sourceId;
    overall.value = _ratio(index);
    _publish();
  }

  /// 第 [completed] 个源完成：进度推进到 completed / total。
  void advance(int completed) {
    overall.value = _ratio(completed);
    _publish();
  }

  /// 整批结束：进度固定为 1，当前源清空。
  void finish() {
    overall.value = 1;
    currentSource.value = null;
    _publish();
  }

  double _ratio(int done) {
    if (_total <= 0) return 0;
    return (done / _total).clamp(0.0, 1.0);
  }

  void _publish() {
    pageFields.value = Map<String, Object?>.unmodifiable(<String, Object?>{
      'syncOverall': overall.value,
      'syncCurrentSource': currentSource.value,
    });
  }

  void dispose() {
    overall.dispose();
    currentSource.dispose();
    pageFields.dispose();
  }
}

/// 单个数据源下多个数据集动作的汇总计数。
class _SourceSyncTally {
  int total = 0;
  int ok = 0;
  int warned = 0;
  bool needsLogin = false;
  bool offline = false;
  int retained = 0;

  bool get allOk => total > 0 && ok == total;
  bool get anyOk => ok > 0;

  /// 有数据集成功但带 warning：整体按「部分成功」呈现，且不算干净的成功。
  bool get hasWarnings => warned > 0;

  /// 有数据集没取到新数据、保留了上次结果。
  bool get hasRetained => retained > 0;

  void record(_ActionOutcome outcome) {
    total++;
    if (outcome.warnings.isNotEmpty) warned++;
    if (outcome.ok) {
      ok++;
      return;
    }
    // 保留上次结果不是失败：数据没被破坏，只是本次没更新。
    if (outcome.retainedEmpty) {
      retained++;
      ok++;
      return;
    }
    needsLogin = needsLogin || outcome.needsLogin;
    offline = offline || outcome.offline;
  }
}

class _ActionOutcome {
  _ActionOutcome({
    this.ok = false,
    this.summary = '',
    this.needsLogin = false,
    this.offline = false,
    this.anySaved = false,
  });

  bool ok;
  String summary;
  bool needsLogin;
  bool offline;

  /// 组批次里至少有一个数据集成功写回（部分成功时为真）。
  bool anySaved;

  /// 本次动作声明的 warning（部分数据未取到，但已写入的部分有效）。
  List<String> warnings = const [];

  /// 本次写回读到的记录条数，供同步变更 sheet 的副标题使用。
  int records = 0;

  /// 本次写回前后按 [SyncSnapshot] 比对出的变更明细。
  List<SyncChange> changes = const [];

  /// 没有拿到任何新记录：写回被跳过，上一次的数据保持不动。
  bool retainedEmpty = false;

  void copyFrom(_ActionOutcome other) {
    ok = other.ok;
    summary = other.summary;
    needsLogin = other.needsLogin;
    offline = other.offline;
    anySaved = other.anySaved;
    warnings = other.warnings;
    records = other.records;
    changes = other.changes;
    retainedEmpty = other.retainedEmpty;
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

String? _uniqueTlsFailureOrigin(
  PluginFailure failure,
  Set<String> attemptedOrigins,
) {
  if (failure.code != 'SESSION_TRANSPORT_TLS') return null;
  return attemptedOrigins.length == 1 ? attemptedOrigins.single : null;
}

class _TlsOriginTrackingTransport implements NetworkTransport {
  _TlsOriginTrackingTransport(this.inner, this.attemptedOrigins);

  final NetworkTransport inner;
  final Set<String> attemptedOrigins;

  @override
  Future<TransportResponse> send(TransportRequest request) {
    final uri = request.url;
    if (uri.scheme == 'https' && uri.host.isNotEmpty && uri.userInfo.isEmpty) {
      final port = uri.port == 443 ? '' : ':${uri.port}';
      attemptedOrigins.add('https://${uri.host.toLowerCase()}$port');
    }
    return inner.send(request);
  }
}

/// 同步详情 sheet 的一行：数据集 label、状态文案、摘要与色调，外加该行的 warning。
typedef PluginSyncDetailItem = ({
  String label,
  String status,
  String summary,
  String tone,
  List<String> warnings,
});

/// 同步变更 sheet 的内容：标题/副标题、无变更文案、warning 分区、变更明细与
/// 各数据集结果。
///
/// 标题与副标题由制品声明（缺省用宿主兜底文案）；变更明细来自 [SyncSnapshot]
/// 的前后比对，每条显示「新增/移除/更新」标记与旧值→新值。
class PluginSyncDetailsSheet extends StatelessWidget {
  const PluginSyncDetailsSheet({
    super.key,
    required this.items,
    this.changes = const [],
    this.records = 0,
    this.title = '同步详情',
    this.subtitle,
  });

  final List<PluginSyncDetailItem> items;
  final List<SyncChange> changes;
  final int records;
  final String title;
  final String? subtitle;

  /// 无变更且无 warning 时的首行文案。
  static const String noChangesText = '课表、成绩和考试无变化';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.72;
    final warnings = <String>[for (final item in items) ...item.warnings];
    final subtitleText =
        subtitle ?? '本次同步读取 $records 条记录，发现 ${changes.length} 项变化。';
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
                title,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(subtitleText, style: theme.textTheme.bodySmall),
              if (changes.isEmpty) ...[
                const SizedBox(height: 12),
                Text(noChangesText, style: theme.textTheme.bodyMedium),
              ],
              if (warnings.isNotEmpty) ...[
                const SizedBox(height: 16),
                _sectionTitle(theme, '未取到的数据'),
                const SizedBox(height: 8),
                for (final warning in warnings) _warningRow(theme, warning),
              ],
              if (changes.isNotEmpty) ...[
                const SizedBox(height: 16),
                _sectionTitle(theme, '变更明细'),
                const SizedBox(height: 8),
                for (final change in changes) _changeRow(theme, change),
              ],
              if (items.isNotEmpty) ...[
                const SizedBox(height: 16),
                _sectionTitle(theme, '各数据集结果'),
                const SizedBox(height: 8),
                for (final item in items) _itemRow(theme, item),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(ThemeData theme, String text) => Text(
    text,
    style: theme.textTheme.titleSmall?.copyWith(
      fontWeight: FontWeight.w700,
      color: theme.colorScheme.onSurfaceVariant,
    ),
  );

  /// warning 行：取「：」前的文本作标题（没有冒号时整条都是标题），正文次级色。
  Widget _warningRow(ThemeData theme, String warning) {
    final title = _warningTitle(warning);
    final detail = _warningDetail(warning);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(kDecorRadius),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.warning_amber_rounded,
            size: 18,
            color: theme.colorScheme.tertiary,
          ),
          const SizedBox(width: kIconTextGap),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.tertiary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (detail.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(detail, style: theme.textTheme.bodySmall),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _warningTitle(String warning) {
    final index = _warningSeparator(warning);
    return index < 0 ? warning : warning.substring(0, index);
  }

  static String _warningDetail(String warning) {
    final index = _warningSeparator(warning);
    if (index < 0) return '';
    return warning.substring(index + 1).trim();
  }

  static int _warningSeparator(String warning) {
    final full = warning.indexOf('：');
    if (full >= 0) return full;
    return warning.indexOf(':');
  }

  /// 一条变更：新增/移除/更新标记 + 旧值「原来」→ 新值「现在」。
  Widget _changeRow(ThemeData theme, SyncChange change) {
    final marker = change.before == null
        ? '新增'
        : (change.after == null ? '移除' : '更新');
    final before = change.before;
    final after = change.after;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.45,
        ),
        borderRadius: BorderRadius.circular(kDecorRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                margin: const EdgeInsets.only(top: 1, right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: switch (marker) {
                    '新增' => theme.colorScheme.primary.withValues(alpha: 0.16),
                    '移除' => theme.colorScheme.error.withValues(alpha: 0.16),
                    _ => theme.colorScheme.tertiary.withValues(alpha: 0.16),
                  },
                  borderRadius: BorderRadius.circular(kBadgeRadius),
                ),
                child: Text(
                  marker,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  '${change.category} · ${change.title}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (before != null && before.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '原来 $before',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (after != null && after.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              '现在 $after',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 一个数据集的执行结果：失败用错误图标 + `message ?? '同步失败'`。
  Widget _itemRow(ThemeData theme, PluginSyncDetailItem item) {
    final color = switch (item.tone) {
      'success' => theme.colorScheme.primary,
      'warning' => theme.colorScheme.tertiary,
      _ => theme.colorScheme.error,
    };
    final icon = switch (item.tone) {
      'success' => Icons.check_circle_outline,
      'warning' => Icons.warning_amber_rounded,
      _ => Icons.error_outline,
    };
    final detail = item.summary.trim().isEmpty ? '同步失败' : item.summary;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, size: 20, color: color),
      title: Text(
        item.label,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(detail, style: theme.textTheme.bodySmall),
      trailing: Text(
        item.status,
        style: theme.textTheme.bodySmall?.copyWith(color: color),
      ),
    );
  }
}

/// 把同一数据源下多个数据集动作的摘要合并成一句。
///
/// 每个数据集动作都会产出「已写回：课程 +A，时段 +B，成绩 +C，考试 +D，更新 E」这样的整句，
/// 直接按「；」拼接会得到多段重复（真机持久化样本里新教务一源就有 5 段「已写回」+ 1 段校历说明）：
///
/// ```
/// 已写回：课程 +11，时段 +52，成绩 +0，考试 +0，更新 24；已写回：…；校历接口未返回学期，…
/// ```
///
/// 处理：先把每段按「；」拆开，把「已写回」句式按数值累加成一句，其余段落去重后附在后面。
/// 去掉段首多余的标点（真机会出现「；，学籍信息已更新」这种拼接残留）。
String _trimLeadingSeparators(String raw) =>
    raw.trim().replaceFirst(RegExp(r'^[，,、；;。\s]+'), '').trim();

String mergeWritebackSummaries(List<String> summaries) {
  final segments = <String>[
    for (final summary in summaries)
      ...summary.split('；').map((part) => part.trim()).where((p) => p.isNotEmpty),
  ];
  if (segments.isEmpty) return '';
  final pattern = RegExp(
    r'^已写回[：:]\s*课程 \+(\d+)[，,]\s*时段 \+(\d+)[，,]\s*成绩 \+(\d+)[，,]'
    r'\s*考试 \+(\d+)[，,]\s*更新 (\d+)(.*)$',
  );
  final totals = List<int>.filled(5, 0);
  var writebacks = 0;
  final extras = <String>[];
  for (final segment in segments) {
    final match = pattern.firstMatch(segment);
    if (match == null) {
      final cleaned = _trimLeadingSeparators(segment);
      if (cleaned.isNotEmpty && !extras.contains(cleaned)) extras.add(cleaned);
      continue;
    }
    writebacks++;
    for (var i = 0; i < 5; i++) {
      totals[i] += int.tryParse(match.group(i + 1) ?? '') ?? 0;
    }
    final tail = _trimLeadingSeparators(match.group(6) ?? '');
    if (tail.isNotEmpty && !extras.contains(tail)) extras.add(tail);
  }
  final parts = <String>[
    if (writebacks > 0)
      '已写回：课程 +${totals[0]}，时段 +${totals[1]}，成绩 +${totals[2]}，'
          '考试 +${totals[3]}，更新 ${totals[4]}',
    ...extras,
  ];
  return parts.join('；');
}

