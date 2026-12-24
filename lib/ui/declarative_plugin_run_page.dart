/// 在应用内运行已安装声明式插件：展示权限确认、动态 Prompt 表单、
/// 验证码图片对话框，先生成写回预览，再由用户显式确认提交。
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../plugins/runtime/declarative_flow.dart';
import '../plugins/runtime/declarative_import.dart';
import '../plugins/runtime/declarative_runner.dart';
import '../plugins/runtime/external_plugin.dart';
import '../plugins/runtime/host_broker.dart';
import '../plugins/runtime/io_session_network_transport.dart';
import '../plugins/runtime/plugin_consent.dart';
import '../plugins/runtime/plugin_manifest.dart';
import '../plugins/runtime/plugin_storage.dart';
import 'plugin_manager_page.dart';
import 'state/app_state.dart';

class DeclarativePluginRunPage extends StatefulWidget {
  const DeclarativePluginRunPage({
    super.key,
    required this.pluginId,
    this.pluginOverride,
    this.transportOverride,
    this.grantOverride,
    this.consentStoreOverride,
  });

  final String pluginId;
  final ExternalPlugin? pluginOverride;
  final NetworkTransport? transportOverride;
  final PluginGrant? grantOverride;
  final PluginConsentStore? consentStoreOverride;

  @override
  State<DeclarativePluginRunPage> createState() =>
      _DeclarativePluginRunPageState();
}

class _DeclarativePluginRunPageState extends State<DeclarativePluginRunPage> {
  ExternalPlugin? _plugin;
  IoSessionNetworkTransport? _ownedTransport;
  NetworkTransport? _transport;
  PluginGrant? _grant;
  bool _loadStarted = false;
  bool _loading = true;
  bool _busy = false;
  bool _starting = false;
  bool _authorized = true;
  String? _loadError;
  String? _error;
  String? _result;
  PluginStorage? _storage;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loadStarted) {
      _loadStarted = true;
      _load();
    }
  }

  @override
  void dispose() {
    _ownedTransport?.close();
    super.dispose();
  }

  Future<void> _load() async {
    final appState = context.read<AppState>();
    final store = widget.pluginOverride == null ? appState.pluginStore : null;
    // 避免在 didChangeDependencies/首帧构建期间同步 setState。
    await Future<void>.delayed(Duration.zero);
    try {
      ExternalPlugin? plugin = widget.pluginOverride;
      if (plugin == null) {
        if (store == null) throw StateError('plugin store unavailable');
        plugin = await store.loadActive(widget.pluginId);
      }
      final NetworkTransport transport;
      if (widget.transportOverride != null) {
        transport = widget.transportOverride!;
      } else if (store != null) {
        transport = appState.pluginSessionTransport;
      } else {
        final ioTransport = IoSessionNetworkTransport();
        transport = ioTransport;
        _ownedTransport = ioTransport;
      }
      var authorized = true;
      if (widget.grantOverride == null &&
          plugin.manifest.permissions.isNotEmpty) {
        PluginConsentStore? consentStore;
        if (widget.consentStoreOverride != null) {
          consentStore = widget.consentStoreOverride;
        } else if (widget.pluginOverride == null ||
            (plugin.publisherKeyId != null && plugin.source != null)) {
          consentStore = appState.pluginStore?.consentStore;
        }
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
      setState(() {
        _plugin = plugin;
        _transport = transport;
        _grant = widget.grantOverride;
        _authorized = authorized;
        _loading = false;
        _loadError = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = '插件尚未安装、已停用或当前宿主不兼容';
        });
      }
    }
  }

  String _friendly(Object error) {
    if (error is PluginFailure) return '${error.code}：${error.message}';
    if (error is DeclarativeImportException) {
      return '${error.code}：${error.message}';
    }
    return '操作未完成，请稍后重试';
  }

  Future<bool> _ensureRunGrant(ExternalPlugin plugin) async {
    if (widget.grantOverride != null) {
      _grant = widget.grantOverride;
      return true;
    }
    final permissions = plugin.manifest.permissions;
    if (permissions.isEmpty) {
      _grant = PluginGrant.fromManifestApproved(plugin.manifest);
      return true;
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
      _grant = null;
      if (mounted && _authorized) setState(() => _authorized = false);
      return false;
    }
    if (mounted && !_authorized) setState(() => _authorized = true);
    _grant = PluginGrant.fromManifestApproved(plugin.manifest);
    return true;
  }

  PluginConsentStore? _resolveConsentStore(ExternalPlugin plugin) {
    if (widget.consentStoreOverride != null) {
      return widget.consentStoreOverride;
    }
    if (widget.pluginOverride != null &&
        (plugin.publisherKeyId == null || plugin.source == null)) {
      return null;
    }
    return context.read<AppState>().pluginStore?.consentStore;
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
      _grant = authorized
          ? PluginGrant.fromManifestApproved(plugin.manifest)
          : null;
    });
  }

  Future<void> _openPluginManager() async {
    final store = context.read<AppState>().pluginStore;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => PluginManagerPage(store: store)),
    );
    if (!mounted) return;
    await _refreshAuthorization();
  }

  Future<Map<String, String>> _collectPrompts(
    List<PromptFieldSpec> fields,
  ) async {
    final values = await showDialog<Map<String, String>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PromptDialog(fields: fields),
    );
    if (values == null) {
      throw const PluginFailure('FLOW_PROMPT_CANCELLED', '用户取消了输入');
    }
    return values;
  }

  Future<String?> _collectCaptcha(FlowCaptchaChallenge challenge) {
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CaptchaDialog(challenge: challenge),
    );
  }

  Future<void> _run() async {
    final plugin = _plugin;
    final transport = _transport;
    if (plugin == null || transport == null || _busy || _starting) return;
    _starting = true;
    try {
      final appState = context.read<AppState>();
      if (!await _ensureRunGrant(plugin)) return;
      if (!mounted) return;
      setState(() {
        _busy = true;
        _error = null;
        _result = null;
      });
      try {
        final dataDir = appState.dataDir;
        final storage = _storage ??= dataDir == null
            ? MemoryPluginStorage()
            : FilePluginStorage(
                Directory(
                  '${dataDir.path}${Platform.pathSeparator}plugin_state',
                ),
              );
        final runner = DeclarativePluginRunner(
          plugin: plugin,
          state: appState,
          transport: transport,
          grant: _grant!,
          prompts: _collectPrompts,
          captcha: _collectCaptcha,
          storage: storage,
        );
        final preview = await runner.run();
        if (!mounted) return;
        if (preview.isEmpty) {
          runner.discard();
          setState(() => _result = '本次同步没有可写回的变更');
          return;
        }
        final saved = await runner.commit(preview, confirmed: true);
        if (!mounted) return;
        final extras = <String>[
          if (saved.addedPlanCourses > 0) '培养方案课程 ${saved.addedPlanCourses}',
          if (saved.addedPlanRequirements > 0)
            '学分要求 ${saved.addedPlanRequirements}',
          if (saved.profileUpdated) '学籍信息已更新',
        ];
        setState(() {
          _result =
              '已写回：课程 +${saved.addedCourses}，时段 +${saved.addedSessions}，'
              '成绩 +${saved.addedGrades}，考试 +${saved.addedExams}，更新 ${saved.updated}'
              '${extras.isEmpty ? '' : '，${extras.join('，')}'}';
        });
      } catch (error) {
        if (mounted) setState(() => _error = _friendly(error));
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    } finally {
      _starting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final plugin = _plugin;
    return Scaffold(
      appBar: AppBar(title: Text(plugin?.manifest.name ?? '运行声明式插件')),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _loadError != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(_loadError!),
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
                children: [
                  Text(
                    plugin!.manifest.description.isEmpty
                        ? plugin.manifest.name
                        : plugin.manifest.description,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '运行后会直接保存同步结果；没有可写入的数据时不会修改现有内容。',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 14),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '权限',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 6),
                          if (plugin.manifest.permissions.isEmpty)
                            const Text('无额外权限'),
                          for (final p in plugin.manifest.permissions)
                            Text(
                              '${p.capability.wireName}: ${p.origins.join(', ')}',
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (!_authorized &&
                      plugin.manifest.permissions.isNotEmpty) ...[
                    Card(
                      color: Theme.of(
                        context,
                      ).colorScheme.surfaceContainerHighest,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('该插件尚未获得本机运行授权，请前往插件管理页启用后使用。'),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: _openPluginManager,
                                child: const Text('去插件管理启用'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  FilledButton.icon(
                    onPressed: _busy ? null : _run,
                    icon: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.play_arrow_rounded),
                    label: Text(_busy ? '正在同步…' : '开始同步'),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Card(
                      color: Theme.of(context).colorScheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: SelectableText(_error!),
                      ),
                    ),
                  ],
                  if (_result != null) ...[
                    const SizedBox(height: 12),
                    Card(
                      color: (_result?.startsWith('已写回') ?? false)
                          ? Theme.of(context).colorScheme.primaryContainer
                          : Theme.of(
                              context,
                            ).colorScheme.surfaceContainerHighest,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(_result!),
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

class _PromptDialog extends StatefulWidget {
  const _PromptDialog({required this.fields});
  final List<PromptFieldSpec> fields;
  @override
  State<_PromptDialog> createState() => _PromptDialogState();
}

class _PromptDialogState extends State<_PromptDialog> {
  late final Map<String, TextEditingController> _controllers = {
    for (final field in widget.fields) field.name: TextEditingController(),
  };
  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('填写插件所需信息'),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final field in widget.fields)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TextField(
                    controller: _controllers[field.name],
                    obscureText: field.secret,
                    keyboardType: field.kind == 'phone'
                        ? TextInputType.phone
                        : (field.kind == 'otp'
                              ? TextInputType.number
                              : TextInputType.text),
                    decoration: InputDecoration(
                      labelText: field.label,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop({
            for (final entry in _controllers.entries)
              entry.key: entry.value.text,
          }),
          child: const Text('继续'),
        ),
      ],
    );
  }
}

class _CaptchaDialog extends StatefulWidget {
  const _CaptchaDialog({required this.challenge});
  final FlowCaptchaChallenge challenge;
  @override
  State<_CaptchaDialog> createState() => _CaptchaDialogState();
}

class _CaptchaDialogState extends State<_CaptchaDialog> {
  final _controller = TextEditingController();
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('请输入验证码'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.challenge.imageBytes.isNotEmpty)
            Image.memory(
              Uint8List.fromList(widget.challenge.imageBytes),
              height: 96,
              errorBuilder: (_, _, _) =>
                  const Icon(Icons.image_not_supported_outlined, size: 48),
            ),
          const SizedBox(height: 8),
          Text(widget.challenge.hint),
          const SizedBox(height: 8),
          TextField(
            controller: _controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: '验证码',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('确认'),
        ),
      ],
    );
  }
}
