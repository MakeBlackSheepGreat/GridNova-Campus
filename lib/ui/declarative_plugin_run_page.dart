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
  DeclarativePluginRunner? _runner;
  DeclarativeRunPreview? _preview;
  bool _loadStarted = false;
  bool _loading = true;
  bool _busy = false;
  bool _starting = false;
  bool _committing = false;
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
      if (!mounted) return;
      setState(() {
        _plugin = plugin;
        _transport = transport;
        _grant = widget.grantOverride;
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

  Future<bool> _askPermission(ExternalPlugin plugin) async {
    if (widget.grantOverride != null) return true;
    final permissions = plugin.manifest.permissions;
    if (permissions.isEmpty) {
      _grant = PluginGrant.fromManifestApproved(plugin.manifest);
      return true;
    }
    final consentStore = _resolveConsentStore(plugin);
    if (consentStore == null && _grant != null) return true;
    Future<bool> prompt() async {
      if (!mounted) return false;
      final approved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('允许运行「${plugin.manifest.name}」？'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('插件只会通过宿主代理访问下列能力与源；Cookie 由宿主会话管理。'),
                const SizedBox(height: 10),
                if (permissions.isEmpty) const Text('该插件未申请任何宿主权限。'),
                for (final p in permissions) ...[
                  Text(
                    '• ${p.capability.wireName}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  for (final origin in p.origins) Text('  $origin'),
                ],
              ],
            ),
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
      return approved == true;
    }

    final approved = consentStore != null
        ? await consentStore.ensureConsent(
            pluginId: plugin.manifest.id,
            publisherKeyId: plugin.publisherKeyId,
            source: plugin.source,
            permissions: permissions,
            prompt: prompt,
            kind: 'run',
          )
        : await prompt();
    if (!approved) {
      _grant = null;
      return false;
    }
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
      if (!await _askPermission(plugin)) return;
      if (!mounted) return;
      setState(() {
        _busy = true;
        _error = null;
        _result = null;
        _preview = null;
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
        setState(() {
          _runner = runner;
          _preview = preview;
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

  Future<void> _commit() async {
    final runner = _runner;
    final preview = _preview;
    if (runner == null || preview == null || _committing) return;
    setState(() {
      _committing = true;
      _error = null;
    });
    try {
      final saved = await runner.commit(preview, confirmed: true);
      if (!mounted) return;
      setState(() {
        _runner = null;
        _preview = null;
        _result =
            '已写回：课程 +${saved.addedCourses}，时段 +${saved.addedSessions}，成绩 +${saved.addedGrades}，考试 +${saved.addedExams}，更新 ${saved.updated}';
      });
    } catch (error) {
      if (mounted) setState(() => _error = _friendly(error));
    } finally {
      if (mounted) setState(() => _committing = false);
    }
  }

  void _discard() {
    _runner?.discard();
    setState(() {
      _runner = null;
      _preview = null;
      _error = null;
    });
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
                    '运行后先生成预览，确认前不会写入课程、成绩或日程。',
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
                  FilledButton.icon(
                    onPressed: _busy ? null : _run,
                    icon: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.play_arrow_rounded),
                    label: Text(_busy ? '正在运行并生成预览…' : '运行并生成预览'),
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
                  if (_preview != null) ...[
                    const SizedBox(height: 14),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '写回预览 · ${_preview!.pageTitle}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '课程 +${_preview!.writeback.addedCourses} · 时段 +${_preview!.writeback.addedSessions}',
                            ),
                            Text(
                              '成绩 +${_preview!.writeback.addedGrades} · 考试 +${_preview!.writeback.addedExams} · 更新 ${_preview!.writeback.updated}',
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                TextButton(
                                  onPressed: _committing ? null : _discard,
                                  child: const Text('放弃预览'),
                                ),
                                const Spacer(),
                                FilledButton(
                                  onPressed: _committing ? null : _commit,
                                  child: Text(_committing ? '写回中…' : '确认写回'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  if (_result != null) ...[
                    const SizedBox(height: 12),
                    Card(
                      color: Theme.of(context).colorScheme.primaryContainer,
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
