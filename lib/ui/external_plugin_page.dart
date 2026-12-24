/// 外部声明式插件的页面入口：读取已安装插件的视图，按宿主组件渲染；
/// v2 页面动作可执行插件声明的只读 flow，并把输出合并回当前页面数据。
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../plugins/marketplace/plugin_store_service.dart';
import '../plugins/runtime/declarative_page.dart';
import '../plugins/runtime/declarative_views.dart';
import '../plugins/runtime/external_plugin.dart';
import '../plugins/runtime/host_broker.dart';
import '../plugins/runtime/io_session_network_transport.dart';
import '../plugins/runtime/plugin_data_snapshot.dart';
import '../plugins/runtime/plugin_manifest.dart';
import '../plugins/runtime/plugin_storage.dart';
import 'state/app_state.dart';
import 'widgets/plugin_interaction_dialogs.dart';

class ExternalPluginPage extends StatefulWidget {
  const ExternalPluginPage({
    super.key,
    required this.pluginId,
    this.viewId,
    this.store,
    this.pluginOverride,
    this.grantOverride,
    this.storageOverride,
  });
  final String pluginId;
  final String? viewId;
  final PluginStoreService? store;
  final ExternalPlugin? pluginOverride;
  final PluginGrant? grantOverride;
  final PluginStorage? storageOverride;

  @override
  State<ExternalPluginPage> createState() => _ExternalPluginPageState();
}

class _ExternalPluginPageState extends State<ExternalPluginPage> {
  bool _started = false;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  PageDefinition? _page;
  ExternalPlugin? _plugin;
  Map<String, Object?> _data = const {};
  PluginGrant? _grant;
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
        page = plugin.views.page(contribution.view);
      }
      if (page == null) throw StateError('page missing');
      if (!mounted) return;
      setState(() {
        _plugin = plugin;
        _page = page;
        if (plugin.manifest.permissions.any(
          (p) => p.capability == PluginCapability.dataRead,
        )) {
          _data = buildPluginDataSnapshot(appState);
        }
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
    return '页面动作未能完成，请稍后重试';
  }

  Future<PluginGrant?> _ensureGrant(ExternalPlugin plugin) async {
    if (_grant != null) return _grant;
    if (widget.grantOverride != null) return _grant = widget.grantOverride;
    final permissions = plugin.manifest.permissions;
    if (permissions.isEmpty) {
      return _grant = PluginGrant.fromManifestApproved(plugin.manifest);
    }
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('允许运行「${plugin.manifest.name}」的页面动作？'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('该动作只会通过宿主代理访问下列能力与源；Cookie 由宿主会话管理。'),
            const SizedBox(height: 10),
            for (final p in permissions) ...[
              Text(
                '• ${p.capability.wireName}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              for (final origin in p.origins) Text('  $origin'),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('暂不运行'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('同意并运行'),
          ),
        ],
      ),
    );
    if (approved != true) return null;
    return _grant = PluginGrant.fromManifestApproved(plugin.manifest);
  }

  Future<void> _runAction(String action) =>
      _runActionWithSeed(action, const {});

  Future<void> _runActionWithSeed(
    String action,
    Map<String, Object?> seed,
  ) async {
    await _runActionWithSeedChecked(action, seed);
  }

  Future<bool> _runActionWithSeedChecked(
    String action,
    Map<String, Object?> seed,
  ) async {
    final plugin = _plugin;
    final page = _page;
    if (plugin == null || page == null || _busy) return false;
    final targetView = page.routes[action];
    if (targetView != null) {
      final target = plugin.views.page(targetView);
      if (target == null) {
        _showMessage('目标页面不存在');
        return false;
      }
      setState(() {
        _page = target;
        _data = {..._data, ...seed};
      });
      return true;
    }
    final flowId = page.actions[action];
    if (flowId == null) {
      _showMessage('该按钮尚未绑定插件动作');
      return false;
    }
    final appState = context.read<AppState>();
    final dataDir = appState.dataDir;
    setState(() => _busy = true);
    var succeeded = false;
    try {
      final grant = await _ensureGrant(plugin);
      if (grant == null) return false;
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
        initialVars: {..._data, ...seed},
      );
      if (!mounted) return false;
      final refreshed = buildPluginDataSnapshot(appState);
      setState(() => _data = {..._data, ...refreshed, ...seed, ...outputs});
      succeeded = true;
      final onLoad = page.onLoad;
      if (onLoad != null && onLoad.isNotEmpty && onLoad != action) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _runAction(onLoad);
        });
      }
    } catch (error) {
      if (mounted) _showMessage(_friendly(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    return succeeded;
  }

  void _showMessage(String text) {
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text(text)));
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
    return Stack(
      children: [
        DeclarativePage(
          definition: page,
          data: _data,
          onAction: _runAction,
          onSeededAction: _runActionWithSeed,
          onSeededActionChecked: _runActionWithSeedChecked,
        ),
        if (_busy)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(minHeight: 2),
          ),
      ],
    );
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
