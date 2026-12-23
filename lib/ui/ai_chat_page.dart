/// DeepSeek 风格 AI 对话页：欢迎建议、气泡消息、多轮上下文、深度思考开关与
/// DeepSeek 官方 API（BYOK）密钥配置入口。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../plugins/agent/agent_http_transport.dart';
import '../plugins/agent/agent_key_vault.dart';
import '../plugins/agent/agent_loop.dart';
import '../plugins/agent/agent_providers.dart';
import '../plugins/agent/agent_security.dart';
import '../plugins/agent/agent_types.dart';
import 'agent_workbench_page.dart';

const String deepSeekChatEndpoint = 'https://api.deepseek.com/chat/completions';
const String deepSeekApiKeysUrl = 'https://platform.deepseek.com/api_keys';
const String deepSeekDocsUrl = 'https://api-docs.deepseek.com/zh-cn/guides/';

/// DeepSeek 官方 API 提供的对话模型（名称取自官方文档）。
class DeepSeekChatModel {
  const DeepSeekChatModel(this.id, this.label, this.description);
  final String id;
  final String label;
  final String description;
}

const List<DeepSeekChatModel> deepSeekChatModels = [
  DeepSeekChatModel('deepseek-flash', 'DeepSeek V4.1 Flash', '快速回答与日常任务'),
  DeepSeekChatModel('deepseek-v4-pro', 'DeepSeek V4 Pro', '复杂推理与长文任务'),
];

const List<String> aiChatSuggestions = [
  '帮我制定一份期末复习计划',
  '用简单的话解释一下绩点加权平均',
  '帮我写一段课堂展示的开场白',
  '把这周的待办按优先级排个序',
];

class AiChatPage extends StatefulWidget {
  const AiChatPage({super.key, this.client, this.keyVault, this.initialModel});

  /// 测试/宿主可注入模型客户端与密钥仓库；生产为空时使用 DeepSeek 官方 API。
  final AgentModelClient? client;
  final AgentKeyVault? keyVault;
  final String? initialModel;

  @override
  State<AiChatPage> createState() => _AiChatPageState();
}

enum _ChatRole { user, assistant }

class _ChatMessage {
  _ChatMessage({
    required this.role,
    required this.text,
    this.pending = false,
  });
  final _ChatRole role;
  String text;
  String reasoning = '';
  bool reasoningExpanded = false;
  bool error = false;
  bool pending;
}

class _AiChatPageState extends State<AiChatPage> {
  late AgentKeyVault _keyVault;
  late String _modelId;
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final List<_ChatMessage> _messages = [];
  bool _deepThinking = false;
  bool _hasKey = false;
  bool _busy = false;
  AgentCancellation? _cancellation;

  @override
  void initState() {
    super.initState();
    _keyVault = widget.keyVault ?? DeviceAgentKeyVault();
    final requested = widget.initialModel ?? deepSeekChatModels.first.id;
    _modelId = deepSeekChatModels.any((m) => m.id == requested)
        ? requested
        : deepSeekChatModels.first.id;
    _loadKeyStatus();
  }

  @override
  void dispose() {
    _cancellation?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  DeepSeekChatModel get _model => deepSeekChatModels.firstWhere(
    (m) => m.id == _modelId,
    orElse: () => deepSeekChatModels.first,
  );

  String get _shortModelLabel =>
      _modelId == 'deepseek-flash' ? 'DeepSeek Flash' : 'DeepSeek V4 Pro';

  Future<void> _loadKeyStatus() async {
    if (widget.client != null) {
      if (mounted) setState(() => _hasKey = true);
      return;
    }
    String? key;
    try {
      key = await _keyVault.read(AgentProvider.deepseek);
    } catch (_) {
      key = null;
    }
    if (!mounted) return;
    setState(() => _hasKey = key != null && key.trim().isNotEmpty);
  }

  AgentModelClient _client() {
    if (widget.client != null) return widget.client!;
    return ProviderAgentClient(
      adapter: OpenAiChatAdapter(
        baseUrl: deepSeekChatEndpoint,
        provider: AgentProvider.deepseek,
        thinking: _deepThinking,
        reasoningEffort: _deepThinking ? 'high' : null,
      ),
      transport: IoAgentHttpTransport(
        timeout: const Duration(seconds: 120),
        maxResponseBytes: 4 * 1024 * 1024,
      ),
      keys: VaultAgentApiKeyProvider(_keyVault),
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty || _busy) return;
    if (widget.client == null && !_hasKey) {
      await _openKeySheet();
      if (!mounted || !_hasKey) return;
    }
    final history = <AgentMessage>[];
    for (final message in _messages) {
      if (message.pending || message.error) continue;
      history.add(
        message.role == _ChatRole.user
            ? AgentUserMessage(message.text)
            : AgentAssistantMessage(text: message.text),
      );
    }
    final userMessage = _ChatMessage(role: _ChatRole.user, text: text);
    final reply = _ChatMessage(
      role: _ChatRole.assistant,
      text: '',
      pending: true,
    );
    final cancellation = AgentCancellation();
    setState(() {
      _messages.add(userMessage);
      _messages.add(reply);
      _busy = true;
      _cancellation = cancellation;
      _input.clear();
    });
    _scrollToBottom();
    try {
      final loop = AgentLoop(
        client: _client(),
        tools: AgentToolRegistry.fromTools(const []),
        security: HostSecurityPipeline(
          classifier: LexicalSafetyClassifier(),
          taskPreset: 'general_chat',
        ),
      );
      final run = await loop.run(
        config: AgentConfig(
          provider: AgentProvider.deepseek,
          model: _modelId,
          budget: const AgentBudget(
            maxSteps: 2,
            maxToolCalls: 0,
            maxTokens: 40000,
            timeout: Duration(seconds: 120),
          ),
          maxOutputTokens: 4096,
        ),
        userInput: text,
        history: history,
        cancellation: cancellation,
        onDelta: (textDelta, reasoningDelta) {
          if (!mounted) return;
          setState(() {
            if (reasoningDelta.isNotEmpty) {
              reply.reasoning += reasoningDelta;
              if (reply.text.isEmpty) reply.reasoningExpanded = true;
            }
            if (textDelta.isNotEmpty) {
              reply.text += textDelta;
              reply.reasoningExpanded = false;
            }
          });
          _scrollToBottom();
        },
      );
      if (!mounted) return;
      setState(() {
        reply.pending = false;
        if (run.finalReasoning != null && run.finalReasoning!.isNotEmpty) {
          reply.reasoning = run.finalReasoning!;
        }
        reply.reasoningExpanded = false;
        if (run.status == AgentRunStatus.blocked) {
          reply.text = run.blockMessage ?? '该请求已被宿主安全策略终止。';
          reply.error = true;
        } else if (run.status == AgentRunStatus.cancelled) {
          if (reply.text.trim().isEmpty) reply.text = '已停止生成。';
        } else {
          final out = run.finalText?.trim() ?? '';
          if (out.isNotEmpty) reply.text = out;
          if (reply.text.trim().isEmpty) reply.text = '本次没有返回文本内容。';
        }
      });
    } on AgentException catch (error) {
      if (!mounted) return;
      setState(() {
        reply.pending = false;
        reply.error = true;
        reply.text = _friendlyError(error);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        reply.pending = false;
        reply.error = true;
        reply.text = '请求未完成，请检查网络与 DeepSeek API Key 后重试。';
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _cancellation = null;
        });
      }
      _scrollToBottom();
    }
  }

  String _friendlyError(AgentException error) {
    switch (error.code) {
      case 'API_KEY_MISSING':
        return '尚未配置 DeepSeek API Key，请点下方提示完成配置。';
      case 'PROVIDER_HTTP_401':
        return 'DeepSeek API Key 无效或已失效，请重新配置。';
      case 'PROVIDER_HTTP_402':
        return 'DeepSeek 账户余额不足，请在开放平台充值后重试。';
      case 'PROVIDER_HTTP_422':
        return '请求参数无效，请调整输入后重试。';
      case 'PROVIDER_HTTP_429':
        return '请求过于频繁，请稍等片刻再试。';
    }
    if (error.code.startsWith('PROVIDER_HTTP_5')) {
      return 'DeepSeek 服务暂时不可用，请稍后重试。';
    }
    return '${error.code}：${error.message}';
  }

  void _stop() {
    _cancellation?.cancel();
  }

  void _newChat() {
    if (_busy) _cancellation?.cancel();
    setState(() {
      _messages.clear();
      _busy = false;
      _cancellation = null;
    });
  }

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('已复制到剪贴板')));
  }

  Future<void> _launch(String url, {String? fallbackHint}) async {
    var ok = false;
    try {
      ok = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      ok = false;
    }
    if (!ok && mounted && fallbackHint != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(fallbackHint)));
    }
  }

  Future<void> _openKeySheet() async {
    var initialKey = '';
    try {
      initialKey = await _keyVault.read(AgentProvider.deepseek) ?? '';
    } catch (_) {
      // 读取失败时按空密钥处理，仍允许用户重新填写。
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => _DeepSeekKeySheet(
        initialKey: initialKey,
        onSave: _saveKey,
        onOpenUrl: _launch,
      ),
    );
  }

  Future<bool> _saveKey(String raw) async {
    final value = raw.trim();
    if (value.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('请输入 DeepSeek API Key')));
      }
      return false;
    }
    try {
      await _keyVault.write(AgentProvider.deepseek, value);
      if (!mounted) return false;
      setState(() => _hasKey = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('DeepSeek API Key 已保存到本机安全存储')),
      );
      return true;
    } catch (_) {
      if (!mounted) return false;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('API Key 保存失败，请稍后重试')));
      return false;
    }
  }

  Future<void> _openModelSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final model in deepSeekChatModels)
                ListTile(
                  leading: Icon(
                    model.id == _modelId
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: model.id == _modelId
                        ? Theme.of(sheetContext).colorScheme.primary
                        : null,
                  ),
                  title: Text(model.label),
                  subtitle: Text(model.description),
                  onTap: () {
                    setState(() => _modelId = model.id);
                    Navigator.of(sheetContext).pop();
                  },
                ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  void _openWorkbench() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const AgentWorkbenchPage()));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: const Row(
          children: [
            _BrandBadge(radius: 14),
            SizedBox(width: 10),
            Text('AI 助手'),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: _busy ? null : _openModelSheet,
            icon: const Icon(Icons.auto_awesome_rounded, size: 16),
            label: Text(_shortModelLabel, style: const TextStyle(fontSize: 12)),
          ),
          IconButton(
            tooltip: '新对话',
            onPressed: _newChat,
            icon: const Icon(Icons.edit_square),
          ),
          IconButton(
            tooltip: '模型与工具设置',
            onPressed: _openWorkbench,
            icon: const Icon(Icons.tune_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: _messages.isEmpty
                  ? _WelcomeView(modelLabel: _model.label, onPick: _send)
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      itemCount: _messages.length,
                      itemBuilder: (context, index) =>
                          _buildMessage(context, _messages[index], scheme),
                    ),
            ),
            _buildComposer(context, scheme),
          ],
        ),
      ),
    );
  }

  Widget _buildMessage(
    BuildContext context,
    _ChatMessage message,
    ColorScheme scheme,
  ) {
    if (message.role == _ChatRole.user) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.78,
          ),
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomLeft: Radius.circular(18),
              bottomRight: Radius.circular(6),
            ),
          ),
          child: SelectableText(
            message.text,
            style: TextStyle(
              color: scheme.onPrimaryContainer,
              fontSize: 15,
              height: 1.45,
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _BrandBadge(radius: 12),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (message.reasoning.isNotEmpty) ...[
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => setState(
                      () => message.reasoningExpanded =
                          !message.reasoningExpanded,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.auto_awesome_rounded,
                            size: 15,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            message.pending && message.text.isEmpty
                                ? '正在深度思考…'
                                : '已深度思考',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            message.reasoningExpanded
                                ? Icons.expand_less_rounded
                                : Icons.expand_more_rounded,
                            size: 18,
                            color: scheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (message.reasoningExpanded)
                    Container(
                      margin: const EdgeInsets.only(top: 6, bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest.withValues(
                          alpha: 0.45,
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: SelectableText(
                        message.reasoning,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.55,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
                if (message.pending)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '正在生成…',
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                if (message.error)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: scheme.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: SelectableText(
                      message.text,
                      style: TextStyle(
                        color: scheme.onErrorContainer,
                        height: 1.45,
                      ),
                    ),
                  ),
                if (!message.error && message.text.isNotEmpty)
                  SelectableText(
                    message.text,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.55,
                      color: scheme.onSurface,
                    ),
                  ),
                if (!message.pending &&
                    !message.error &&
                    message.text.isNotEmpty)
                  IconButton(
                    tooltip: '复制',
                    visualDensity: VisualDensity.compact,
                    iconSize: 16,
                    onPressed: () => _copy(message.text),
                    icon: Icon(
                      Icons.copy_rounded,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildComposer(BuildContext context, ColorScheme scheme) {
    final needsKey = widget.client == null && !_hasKey;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.4)),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (needsKey)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: scheme.primaryContainer.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _openKeySheet,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.key_rounded,
                          size: 18,
                          color: scheme.onPrimaryContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '尚未配置 DeepSeek API Key · 点此配置',
                            style: TextStyle(color: scheme.onPrimaryContainer),
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: scheme.onPrimaryContainer,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: _ToneChip(
              label: '深度思考',
              icon: Icons.lightbulb_outline_rounded,
              selected: _deepThinking,
              onTap: _busy
                  ? null
                  : () => setState(() => _deepThinking = !_deepThinking),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: scheme.outlineVariant),
            ),
            padding: const EdgeInsets.fromLTRB(16, 4, 6, 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    enabled: !_busy,
                    minLines: 1,
                    maxLines: 5,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    decoration: const InputDecoration(
                      hintText: '给 AI 助手发送消息',
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filled(
                  tooltip: _busy ? '停止生成' : '发送',
                  onPressed: _busy ? _stop : () => _send(),
                  icon: Icon(
                    _busy ? Icons.stop_rounded : Icons.arrow_upward_rounded,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WelcomeView extends StatelessWidget {
  const _WelcomeView({required this.modelLabel, required this.onPick});

  final String modelLabel;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _BrandBadge(radius: 28),
            const SizedBox(height: 18),
            Text(
              'Hi，我是 AI 助手',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '当前模型 $modelLabel · 可问学习、写作、计划或任何问题',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 26),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                for (final prompt in aiChatSuggestions)
                  ActionChip(
                    avatar: const Icon(Icons.auto_awesome_outlined, size: 16),
                    label: Text(prompt),
                    shape: const StadiumBorder(),
                    onPressed: () => onPick(prompt),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ToneChip extends StatelessWidget {
  const _ToneChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = selected ? scheme.onPrimaryContainer : scheme.onSurface;
    return Material(
      color: selected ? scheme.primaryContainer : scheme.surface,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? scheme.primary : scheme.outlineVariant,
        ),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: foreground),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(fontSize: 13, color: foreground)),
            ],
          ),
        ),
      ),
    );
  }
}

class _BrandBadge extends StatelessWidget {
  const _BrandBadge({required this.radius});

  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [scheme.primary, scheme.primary.withValues(alpha: 0.7)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.auto_awesome_rounded,
        size: radius * 1.05,
        color: scheme.onPrimary,
      ),
    );
  }
}

class _DeepSeekKeySheet extends StatefulWidget {
  const _DeepSeekKeySheet({
    required this.initialKey,
    required this.onSave,
    required this.onOpenUrl,
  });

  final String initialKey;
  final Future<bool> Function(String raw) onSave;
  final Future<void> Function(String url, {String? fallbackHint}) onOpenUrl;

  @override
  State<_DeepSeekKeySheet> createState() => _DeepSeekKeySheetState();
}

class _DeepSeekKeySheetState extends State<_DeepSeekKeySheet> {
  late final TextEditingController _controller;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialKey);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('配置 DeepSeek API Key', style: theme.textTheme.titleLarge),
            const SizedBox(height: 10),
            Text(
              'DeepSeek 官方 API 使用 API Key 授权，未提供第三方应用的账号登录或 OAuth。'
              '请在 DeepSeek 开放平台登录后创建 API Key，再粘贴到下方；密钥只保存在本机安全存储。',
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _controller,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'DeepSeek API Key',
                hintText: 'sk-...',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                TextButton.icon(
                  onPressed: () => widget.onOpenUrl(
                    deepSeekApiKeysUrl,
                    fallbackHint: '无法打开浏览器，请手动访问 platform.deepseek.com',
                  ),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('打开开放平台'),
                ),
                TextButton(
                  onPressed: () => widget.onOpenUrl(deepSeekDocsUrl),
                  child: const Text('查看官方文档'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving
                    ? null
                    : () async {
                        final navigator = Navigator.of(context);
                        setState(() => _saving = true);
                        final saved = await widget.onSave(_controller.text);
                        if (!mounted) return;
                        if (saved) {
                          navigator.pop();
                        } else {
                          setState(() => _saving = false);
                        }
                      },
                child: const Text('保存并开始对话'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
