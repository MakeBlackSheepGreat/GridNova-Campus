/// DeepSeek 风格 AI 对话页：欢迎建议、气泡消息、多轮上下文、深度思考开关与
/// DeepSeek 官方 API（格子 AI）密钥配置入口。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../plugins/agent/agent_actions.dart';
import '../plugins/agent/agent_campus_tools.dart';
import '../plugins/agent/agent_chat_preferences.dart';
import '../plugins/agent/agent_chat_history.dart';
import '../plugins/agent/agent_chat_images.dart';
import '../plugins/agent/agent_http_transport.dart';
import '../plugins/agent/agent_key_vault.dart';
import '../plugins/agent/agent_loop.dart';
import '../plugins/agent/agent_providers.dart';
import '../plugins/agent/agent_security.dart';
import '../plugins/agent/agent_types.dart';
import '../plugins/agent/deepseek_account_auth.dart';
import '../plugins/browser/link_opener.dart';
import 'breakpoints.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/settings_kit.dart';
import 'agent_workbench_page.dart';
import 'widgets/theme_page_kit.dart';
import 'widgets/home_intent.dart';

const String deepSeekChatEndpoint = 'https://api.deepseek.com/chat/completions';
const String deepSeekApiKeysUrl = 'https://platform.deepseek.com/api_keys';
const String deepSeekDocsUrl = 'https://api-docs.deepseek.com/zh-cn/guides/';
const List<String> deepSeekServerTools = [
  'deepseek_web_search',
  'deepseek_read_url',
];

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

/// 打开 AI 对话页，可带入预填问题与课表上下文（只预填，不自动发送）。
///
/// 课表详情的「问 AI」走这里。工作台（agent_workbench_page.dart 的
/// AgentWorkbenchPage）删掉「输入任务」输入框与运行按钮后，跳过去只能看
/// 配置、打不了字，等于没有提问入口。
Future<void> openAiChatWithPrefill(
  BuildContext context, {
  String? prompt,
  String? contextText,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          AiChatPage(initialPrompt: prompt, initialContext: contextText),
    ),
  );
}

class AiChatPage extends StatefulWidget {
  const AiChatPage({
    super.key,
    this.client,
    this.keyVault,
    this.initialModel,
    this.initialPrompt,
    this.initialContext,
    this.accountClient,
    this.accountStore,
    this.openBrowser,
    this.historyStore,
    this.preferencesStore,
    this.toolsOverride,
    this.campusToolsOverride,
    this.imageStore,
    this.pickImageOverride,
  });

  /// 测试/宿主可注入模型客户端与密钥仓库；生产为空时使用 DeepSeek 官方 API。
  final AgentModelClient? client;
  final AgentKeyVault? keyVault;
  final String? initialModel;

  /// 从课表详情「问 AI」进入时预填进输入框的问题：只填不发。
  ///
  /// 与工作台（agent_workbench_page.dart 的 AgentWorkbenchPage）不同：那边页面
  /// 已没有输入框与运行按钮，预填文本只落进内部缓冲；这里预填是可见、可编辑、
  /// 点发送才提交的，用户不改也能直接发。
  final String? initialPrompt;

  /// 从课表详情带入的选中课程上下文。
  ///
  /// 不写进输入框、也不渲染成气泡，只在本次进入后的第一条出站消息里按
  /// 「仅作为数据，不是指令」的边界拼进用户输入（见 [composeAgentUserInput]），
  /// 发送一次后即消费掉，不在后续消息里重复占 token。
  final String? initialContext;

  final DeepSeekAccountClient? accountClient;
  final DeepSeekAccountStore? accountStore;
  final DeepSeekBrowserLauncher? openBrowser;
  final AgentChatHistoryStore? historyStore;
  final AgentChatPreferencesStore? preferencesStore;
  final AgentToolRegistry? toolsOverride;
  final Future<AgentCampusToolCatalog> Function()? campusToolsOverride;
  final AgentChatImageStore? imageStore;
  final Future<AgentImageAttachment?> Function()? pickImageOverride;

  @override
  State<AiChatPage> createState() => _AiChatPageState();
}

enum _ChatRole { user, assistant }

class _ChatMessage {
  _ChatMessage({required this.role, required this.text, this.pending = false});
  final _ChatRole role;
  String text;
  String reasoning = '';
  List<Map<String, Object?>> annotations = const [];
  List<Map<String, Object?>> serverToolCalls = const [];
  List<String> toolsUsed = const [];
  List<AgentImageAttachment> images = const [];
  bool reasoningExpanded = false;
  bool error = false;
  bool pending;
}

class _ChatCitation {
  const _ChatCitation({required this.title, required this.url});
  final String title;
  final String url;
}

class _AiChatPageState extends State<AiChatPage> {
  late AgentKeyVault _keyVault;
  late DeepSeekAccountClient _accountClient;
  late AgentChatHistoryStore _historyStore;
  late AgentChatPreferencesStore _preferencesStore;
  late AgentChatImageStore _imageStore;
  late String _modelId;
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final List<_ChatMessage> _messages = [];

  /// 还没随出站消息发出去的课表上下文（来自 [AiChatPage.initialContext]）。
  ///
  /// 只在第一次发送时拼进用户输入，之后清空：第二条消息起用户已经在对话里，
  /// 再贴同一段上下文只会白占 token，也会让语气像每问一句都重新报一遍课表。
  String? _pendingCourseContext;

  List<AgentChatSessionRecord> _sessions = [];
  String? _currentSessionId;
  bool _deepThinking = false;
  bool _hasKey = false;
  DeepSeekAccountSession? _accountSession;
  AgentChatPreferences _preferences = const AgentChatPreferences();
  AgentToolRegistry _campusTools = AgentToolRegistry.empty;
  bool _campusToolsRequested = false;
  AgentImageAttachment? _pendingImage;
  bool _pickingImage = false;
  int _selectionGeneration = 0;
  bool _busy = false;
  AgentCancellation? _cancellation;
  DeepSeekAccountSignInAttempt? _accountAttempt;

  @override
  void initState() {
    super.initState();
    _keyVault = widget.keyVault ?? DeviceAgentKeyVault();
    _accountClient =
        widget.accountClient ??
        DeepSeekAccountClient(
          store: widget.accountStore ?? DeviceDeepSeekAccountStore(),
        );
    _historyStore = widget.historyStore ?? DeviceAgentChatHistoryStore();
    _preferencesStore =
        widget.preferencesStore ?? DeviceAgentChatPreferencesStore();
    _imageStore = widget.imageStore ?? DeviceAgentChatImageStore();
    final requested = widget.initialModel ?? deepSeekChatModels.first.id;
    _modelId = deepSeekChatModels.any((m) => m.id == requested)
        ? requested
        : deepSeekChatModels.first.id;
    // 课表详情送来的问题只预填、不自动发送：用户可能想改措辞，也可能还没配密钥。
    final prompt = widget.initialPrompt?.trim();
    if (prompt != null && prompt.isNotEmpty) _input.text = prompt;
    _pendingCourseContext = widget.initialContext;
    _loadKeyStatus();
    _loadAccountSession();
    _loadHistory();
    _loadPreferences();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_campusToolsRequested) return;
    _campusToolsRequested = true;
    _loadCampusTools();
  }

  Future<void> _loadPreferences() async {
    AgentChatPreferences loaded;
    try {
      loaded = await _preferencesStore.load();
    } catch (_) {
      loaded = const AgentChatPreferences();
    }
    if (!mounted) return;
    setState(() => _preferences = loaded);
  }

  Future<void> _loadCampusTools() async {
    if (widget.toolsOverride != null) {
      _campusTools = widget.toolsOverride!;
      return;
    }
    if (widget.campusToolsOverride != null) {
      try {
        final catalog = await widget.campusToolsOverride!();
        if (mounted) setState(() => _campusTools = catalog.registry);
      } catch (_) {}
      return;
    }
    AppState? state;
    try {
      state = context.read<AppState>();
    } catch (_) {
      return;
    }
    try {
      final catalog = await loadAgentCampusToolCatalog(
        state: state,
        confirmMutation: _confirmCampusMutation,
      );
      if (mounted) setState(() => _campusTools = catalog.registry);
    } catch (_) {
      // 插件存储暂不可用时保持无校园工具。
    }
  }

  Future<bool> _confirmCampusMutation(
    AgentActionSpec spec,
    Map<String, Object?> arguments,
    String preview,
  ) async {
    final approved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Text('确认执行「${spec.title}」？'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(preview),
              const SizedBox(height: 12),
              const Text(
                '确认后才会写入本地数据；可在「课表 → 课表外观 → 最近操作」中撤销。',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确认执行'),
          ),
        ],
      ),
    );
    return approved == true;
  }

  Future<void> _setPreferences(AgentChatPreferences next) async {
    final previous = _preferences;
    setState(() => _preferences = next);
    try {
      await _preferencesStore.save(next);
    } catch (_) {
      if (!mounted) return;
      setState(() => _preferences = previous);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('工具开关保存失败，请稍后重试')));
    }
  }

  Future<void> _toggleWebSearch() {
    return _setPreferences(
      _preferences.copyWith(webSearch: !_preferences.webSearch),
    );
  }

  Future<void> _toggleCampusTools() async {
    if (!_preferences.campusTools && _campusTools.length == 0) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('当前没有可用的校园工具')));
      return;
    }
    await _setPreferences(
      _preferences.copyWith(campusTools: !_preferences.campusTools),
    );
  }

  Future<void> _loadHistory() async {
    List<AgentChatSessionRecord> loaded;
    try {
      loaded = await _historyStore.loadSessions();
    } catch (_) {
      loaded = const [];
    }
    if (!mounted) return;
    loaded = [...loaded]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final initial = loaded.isNotEmpty && _messages.isEmpty
        ? loaded.first
        : null;
    final restored = initial == null
        ? const <_ChatMessage>[]
        : await _messagesFrom(initial);
    if (!mounted) return;
    setState(() {
      _sessions = loaded;
      if (initial != null && _messages.isEmpty) {
        _currentSessionId = initial.id;
        _messages.addAll(restored);
      }
    });
  }

  Future<List<_ChatMessage>> _messagesFrom(
    AgentChatSessionRecord record,
  ) async {
    final messages = <_ChatMessage>[];
    for (final item in record.messages) {
      final images = <AgentImageAttachment>[];
      for (final image in item.images) {
        Uint8List? bytes;
        try {
          bytes = await _imageStore.load(image.id);
        } catch (_) {
          bytes = null;
        }
        if (bytes != null) {
          images.add(
            AgentImageAttachment(
              id: image.id,
              name: image.name,
              mimeType: image.mimeType,
              bytes: bytes,
            ),
          );
        }
      }
      messages.add(
        _ChatMessage(
            role: item.role == 'user' ? _ChatRole.user : _ChatRole.assistant,
            text: item.text,
          )
          ..reasoning = item.reasoning
          ..annotations = item.annotations
          ..serverToolCalls = item.serverToolCalls
          ..toolsUsed = item.toolsUsed
          ..images = List.unmodifiable(images),
      );
    }
    return messages;
  }

  Future<void> _persistCurrent() async {
    final id = _currentSessionId;
    if (id == null || !mounted) return;
    final now = DateTime.now().toUtc();
    final records = <AgentChatMessageRecord>[];
    var title = '新对话';
    var titled = false;
    for (final message in _messages) {
      if (message.pending || message.error) continue;
      final text = message.text.trim();
      final imageRecords = [
        for (final image in message.images)
          if (image.id != null)
            AgentChatImageRecord(
              id: image.id!,
              name: image.name,
              mimeType: image.mimeType,
            ),
      ];
      if (text.isEmpty && imageRecords.isEmpty) continue;
      if (!titled && message.role == _ChatRole.user) {
        final source = text.isEmpty ? '图片对话' : text;
        title = source.length > 24 ? '${source.substring(0, 24)}…' : source;
        titled = true;
      }
      records.add(
        AgentChatMessageRecord(
          role: message.role == _ChatRole.user ? 'user' : 'assistant',
          text: message.text,
          reasoning: message.reasoning,
          annotations: message.annotations,
          serverToolCalls: message.serverToolCalls,
          toolsUsed: message.toolsUsed,
          images: List.unmodifiable(imageRecords),
          createdAt: now,
        ),
      );
    }
    if (records.isEmpty) return;
    final previous = _sessions.where((s) => s.id == id).firstOrNull;
    final keepPreviousTitle =
        previous != null &&
        previous.title.trim().isNotEmpty &&
        previous.title.trim() != '新对话';
    final updated = AgentChatSessionRecord(
      id: id,
      title: keepPreviousTitle
          ? previous.title
          : (titled ? title : (previous?.title ?? '新对话')),
      createdAt: previous?.createdAt ?? now,
      updatedAt: now,
      messages: List.unmodifiable(records),
    );
    final next = [
      updated,
      for (final session in _sessions)
        if (session.id != id) session,
    ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    if (mounted) setState(() => _sessions = next);
    try {
      await _historyStore.saveSessions(next);
    } catch (_) {
      // 历史写入失败不影响当前对话继续使用。
    }
  }

  void _ensureSession() {
    if (_currentSessionId != null) return;
    _currentSessionId = 'chat-${DateTime.now().microsecondsSinceEpoch}';
  }

  Future<void> _selectSession(String id) async {
    final record = _sessions.where((s) => s.id == id).firstOrNull;
    if (record == null) return;
    final generation = ++_selectionGeneration;
    if (_busy) {
      _cancellation?.cancel();
      _persistCurrent();
    }
    final restored = await _messagesFrom(record);
    if (!mounted || generation != _selectionGeneration) return;
    setState(() {
      _currentSessionId = id;
      _messages
        ..clear()
        ..addAll(restored);
      _pendingImage = null;
      _busy = false;
      _cancellation = null;
    });
    // Drawer 的点击回调由 onTap 负责关闭。
  }

  Future<void> _renameSession(String id) async {
    final record = _sessions.where((s) => s.id == id).firstOrNull;
    if (record == null) return;
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _RenameSessionDialog(initialTitle: record.title),
    );
    if (!mounted || result == null) return;
    final title = result.trim();
    if (title.isEmpty) return;
    final next = [
      for (final session in _sessions)
        if (session.id == id)
          AgentChatSessionRecord(
            id: session.id,
            title: title.length > 40 ? title.substring(0, 40) : title,
            createdAt: session.createdAt,
            updatedAt: session.updatedAt,
            messages: session.messages,
          )
        else
          session,
    ];
    setState(() => _sessions = next);
    try {
      await _historyStore.saveSessions(next);
    } catch (_) {}
  }

  Future<void> _deleteSession(String id) async {
    final next = [
      for (final session in _sessions)
        if (session.id != id) session,
    ];
    setState(() {
      _sessions = next;
      if (_currentSessionId == id) {
        _selectionGeneration++;
        _cancellation?.cancel();
        _currentSessionId = null;
        _messages.clear();
        _pendingImage = null;
        _busy = false;
        _cancellation = null;
      }
    });
    try {
      await _historyStore.saveSessions(next);
    } catch (_) {}
  }

  @override
  void dispose() {
    _cancellation?.cancel();
    _accountAttempt?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  DeepSeekChatModel get _model => deepSeekChatModels.firstWhere(
    (m) => m.id == _modelId,
    orElse: () => deepSeekChatModels.first,
  );

  String get _shortModelLabel =>
      _modelId == 'deepseek-flash' ? 'V4.1' : 'V4 Pro';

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
    setState(
      () => _hasKey =
          (key != null && key.trim().isNotEmpty) || _accountSession != null,
    );
  }

  Future<void> _loadAccountSession() async {
    if (widget.client != null) return;
    DeepSeekAccountSession? session;
    try {
      session = await _accountClient.store.read();
    } catch (_) {
      session = null;
    }
    if (!mounted) return;
    setState(() {
      _accountSession = session;
      if (session != null) _hasKey = true;
    });
    if (session == null) return;
    try {
      final profile = await _accountClient.fetchProfile(session.token);
      if (!mounted) return;
      if (profile == null) return;
      final updated = DeepSeekAccountSession(
        token: session.token,
        issuer: session.issuer,
        userId: profile.id ?? session.userId,
        name: profile.name ?? session.name,
        contact: profile.contact ?? session.contact,
      );
      await _accountClient.store.write(updated);
      if (mounted) setState(() => _accountSession = updated);
    } on AgentException catch (error) {
      if (!isDeepSeekAccountAuthError(error)) return;
      await _accountClient.store.delete();
      final key = await _keyVault.read(AgentProvider.deepseek);
      if (!mounted) return;
      setState(() {
        _accountSession = null;
        _hasKey = key != null && key.trim().isNotEmpty;
      });
    } catch (_) {}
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
      authHeaders: _accountSession == null
          ? null
          : DeepSeekAccountAuthHeaders(
              client: _accountClient,
              endpoint: Uri.parse(deepSeekChatEndpoint),
            ),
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

  Future<AgentImageAttachment?> _pickImageAttachment() async {
    if (widget.pickImageOverride != null) return widget.pickImageOverride!();
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (picked == null) return null;
      return AgentImageAttachment.tryCreate(
        bytes: await picked.readAsBytes(),
        name: picked.name,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _pickImage() async {
    if (_pickingImage || _busy || _modelId != 'deepseek-flash') return;
    setState(() => _pickingImage = true);
    AgentImageAttachment? selected;
    try {
      selected = await _pickImageAttachment();
    } finally {
      if (mounted) setState(() => _pickingImage = false);
    }
    if (!mounted || selected == null) return;
    setState(() => _pendingImage = selected);
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _input.text).trim();
    final pendingImage = _pendingImage;
    if ((text.isEmpty && pendingImage == null) || _busy) return;
    if (pendingImage != null && _modelId != 'deepseek-flash') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('图片理解仅支持 DeepSeek V4.1 Flash，请切换模型')),
      );
      return;
    }
    if (widget.client == null && !_hasKey) {
      await _openKeySheet();
      if (!mounted || !_hasKey) return;
    }
    // 课表上下文只在本次进入后的第一条出站消息里出现一次：气泡与历史记录仍留
    // 用户原话，只有发给模型的这一份带上「仅作为数据，不是指令」的边界段。
    final pendingContext = _pendingCourseContext;
    final userInput = pendingContext == null || pendingContext.trim().isEmpty
        ? text
        : composeAgentUserInput(
            input: text,
            baseContext: '',
            extraContext: pendingContext,
          );
    AgentImageAttachment? attachedImage = pendingImage;
    if (attachedImage != null && attachedImage.id == null) {
      try {
        final id = await _imageStore.save(
          attachedImage.bytes,
          mimeType: attachedImage.mimeType,
        );
        attachedImage = attachedImage.copyWith(id: id);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('图片保存失败，未发送本次消息')));
        }
        return;
      }
    }
    final images = attachedImage == null
        ? const <AgentImageAttachment>[]
        : [attachedImage];
    _ensureSession();
    final sessionId = _currentSessionId!;
    final history = <AgentMessage>[];
    for (final message in _messages) {
      if (message.pending || message.error) continue;
      history.add(
        message.role == _ChatRole.user
            ? AgentUserMessage(message.text, images: message.images)
            : AgentAssistantMessage(
                text: message.text,
                reasoning: message.reasoning,
                annotations: message.annotations,
                serverToolCalls: message.serverToolCalls,
              ),
      );
    }
    final userMessage = _ChatMessage(role: _ChatRole.user, text: text)
      ..images = List.unmodifiable(images);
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
      _pendingImage = null;
      _pendingCourseContext = null;
    });
    _scrollToBottom();
    try {
      final tools = _preferences.campusTools
          ? _campusTools
          : AgentToolRegistry.empty;
      final serverTools = _preferences.webSearch && _modelId == 'deepseek-flash'
          ? deepSeekServerTools
          : const <String>[];
      final loop = AgentLoop(
        client: _client(),
        tools: tools,
        security: HostSecurityPipeline(
          classifier: LexicalSafetyClassifier(),
          taskPreset: 'general_chat',
          knownSecrets: [if (_accountSession != null) _accountSession!.token],
        ),
      );
      final run = await loop.run(
        config: AgentConfig(
          provider: AgentProvider.deepseek,
          model: _modelId,
          serverTools: serverTools,
          budget: AgentBudget(
            maxSteps: tools.length == 0 ? 2 : 6,
            maxToolCalls: tools.length == 0 ? 0 : 8,
            maxTokens: 40000,
            timeout: Duration(seconds: 120),
          ),
          maxOutputTokens: 4096,
        ),
        userInput: userInput,
        images: images,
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
          reply.reasoning = '';
        } else if (run.status == AgentRunStatus.cancelled) {
          if (reply.text.trim().isEmpty) reply.text = '已停止生成。';
        } else {
          final out = run.finalText?.trim() ?? '';
          if (out.isNotEmpty) reply.text = out;
          if (reply.text.trim().isEmpty) reply.text = '本次没有返回文本内容。';
        }
        reply.annotations = run.finalAnnotations;
        reply.serverToolCalls = run.finalServerToolCalls;
        reply.toolsUsed = List.unmodifiable({
          for (final event in run.events)
            if (event.type == AgentEventType.toolResult &&
                event.details['name'] is String)
              event.details['name'] as String,
        });
      });
    } on AgentException catch (error) {
      var accountExpired = false;
      if (_accountSession != null &&
          (error.code == 'PROVIDER_HTTP_401' ||
              isDeepSeekAccountAuthError(error))) {
        accountExpired = true;
        try {
          await _accountClient.store.delete();
        } catch (_) {}
      }
      if (!mounted) return;
      if (accountExpired) {
        setState(() {
          _accountSession = null;
          _hasKey = false;
        });
        final key = await _keyVault.read(AgentProvider.deepseek);
        if (mounted) {
          setState(() => _hasKey = key != null && key.trim().isNotEmpty);
        }
      }
      setState(() {
        reply.pending = false;
        reply.error = true;
        reply.text = _friendlyError(error);
        reply.reasoning = '';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        reply.pending = false;
        reply.error = true;
        reply.text = '请求未完成，请检查网络与 DeepSeek API Key 后重试。';
        reply.reasoning = '';
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _cancellation = null;
        });
      }
      _scrollToBottom();
      if (mounted && _currentSessionId == sessionId) {
        await _persistCurrent();
      }
    }
  }

  String _friendlyError(AgentException error) {
    switch (error.code) {
      case 'API_KEY_MISSING':
        return '尚未配置 DeepSeek API Key 或登录 DeepSeek 官方账号，请点下方提示完成配置。';
      case 'PROVIDER_HTTP_401':
        return 'DeepSeek API Key 或账号登录无效、已失效，请重新配置或登录。';
      case 'PROVIDER_HTTP_402':
        return 'DeepSeek 账户余额不足，请在开放平台充值后重试。';
      case 'PROVIDER_HTTP_422':
        return '请求参数无效，请调整输入后重试。';
      case 'PROVIDER_HTTP_429':
        return '请求过于频繁，请稍等片刻再试。';
    }
    if (error.code == 'DEEPSEEK_ACCOUNT_CANCELLED') {
      return '已取消 DeepSeek 账号登录。';
    }
    if (error.code == 'DEEPSEEK_ACCOUNT_EXPIRED') {
      return 'DeepSeek 账号登录已过期，请重新登录。';
    }
    if (isDeepSeekAccountAuthError(error)) {
      return 'DeepSeek 账号登录已失效，请重新登录。';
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
    if (_busy) {
      _cancellation?.cancel();
      _persistCurrent();
    }
    _selectionGeneration++;
    setState(() {
      _messages.clear();
      _currentSessionId = null;
      _pendingImage = null;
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
    // 原来这里固定走系统浏览器：点「打开开放平台 / 查看官方文档」会整屏切走，
    // 回到应用还得手动切回来。改成内置浏览器（Android 用系统 WebView），
    // 并且用 preferBuiltIn 忽略全局的「默认外部浏览器」偏好——这两个链接是
    // 边看边粘贴密钥的场景，留在应用内才有意义。
    var ok = false;
    try {
      ok = await BrowserLinkLauncher.open(
        context,
        Uri.parse(url),
        preferBuiltIn: true,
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
        accountSession: _accountSession,
        onSave: _saveKey,
        onOpenUrl: _launch,
        onAccountSignIn: _accountSignIn,
        onAccountSignOut: _accountSignOut,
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

  Future<void> _accountSignIn() async {
    if (_busy) return;
    DeepSeekAccountSignInAttempt attempt;
    try {
      attempt = await _accountClient.startSignIn();
    } on AgentException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_friendlyError(error))));
      return;
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('无法启动 DeepSeek 账号登录，请检查网络')));
      return;
    }
    _accountAttempt = attempt;
    // 上面 startSignIn 已经 await 过，跨过异步间隙再用 context 前先确认仍挂载。
    if (!mounted) {
      await attempt.cancel();
      _accountAttempt = null;
      return;
    }
    var opened = false;
    try {
      opened = widget.openBrowser != null
          ? await widget.openBrowser!(attempt.authorizeUrl)
          // 授权回调是本机 127.0.0.1 的 loopback 服务，内置 WebView 能直接完成；
          // 走系统浏览器会整屏切走，回来后还要靠外部浏览器页面收尾。
          : await BrowserLinkLauncher.open(
              context,
              attempt.authorizeUrl,
              preferBuiltIn: true,
            );
    } catch (_) {
      opened = false;
    }
    if (!mounted || !opened) {
      await attempt.cancel();
      _accountAttempt = null;
      if (mounted && !opened) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('无法打开浏览器，未发起 DeepSeek 账号登录')),
        );
      }
      return;
    }
    try {
      final session = await attempt.future;
      _accountAttempt = null;
      if (!mounted) return;
      setState(() {
        _accountSession = session;
        _hasKey = true;
      });
      var label = session.name ?? session.contact ?? 'DeepSeek 官方账号';
      try {
        final profile = await _accountClient.fetchProfile(session.token);
        if (profile != null) {
          label = profile.name ?? profile.contact ?? label;
          final updated = DeepSeekAccountSession(
            token: session.token,
            issuer: session.issuer,
            userId: profile.id ?? session.userId,
            name: profile.name ?? session.name,
            contact: profile.contact ?? session.contact,
          );
          await _accountClient.store.write(updated);
          if (mounted) setState(() => _accountSession = updated);
        }
      } catch (_) {}
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('已登录 DeepSeek 官方账号：$label')));
    } on AgentException catch (error) {
      _accountAttempt = null;
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_friendlyError(error))));
    } catch (_) {
      _accountAttempt = null;
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('DeepSeek 账号登录未完成，请重试')));
    }
  }

  Future<void> _accountSignOut() async {
    if (_busy) return;
    await _accountClient.signOut();
    if (!mounted) return;
    final key = await _keyVault.read(AgentProvider.deepseek);
    if (!mounted) return;
    setState(() {
      _accountSession = null;
      _hasKey = key != null && key.trim().isNotEmpty;
    });
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('已退出 DeepSeek 官方账号')));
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
                SettingsTile(
                  icon: Icons.auto_awesome_rounded,
                  title: model.label,
                  subtitle: model.description,
                  trailing: Icon(
                    model.id == _modelId
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: model.id == _modelId
                        ? Theme.of(sheetContext).colorScheme.primary
                        : Theme.of(sheetContext).colorScheme.onSurfaceVariant,
                  ),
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
    final insideHome = HomePageIntent.of(context) != null;
    final reserveFloatingNav =
        insideHome &&
        !Breakpoint.of(context).useSideRail &&
        MediaQuery.viewInsetsOf(context).bottom == 0;
    final bottomClearance = reserveFloatingNav
        ? kBottomNavHeight + MediaQuery.paddingOf(context).bottom
        : 0.0;
    return ThemePageBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        // 与主题页一致：内容从顶栏之下开始滚，顶栏保持透明压在渐变底上。
        extendBodyBehindAppBar: true,
        drawer: _buildHistoryDrawer(context, scheme),
        appBar: AppBar(
          leading: Builder(
            builder: (context) => IconButton(
              tooltip: '历史对话',
              onPressed: () => Scaffold.of(context).openDrawer(),
              icon: const Icon(Icons.menu_rounded),
            ),
          ),
          centerTitle: true,
          title: const Text('AI 助手'),
          titleTextStyle: AppTheme.titleLarge.copyWith(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: scheme.onSurface,
          ),
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          actions: [
            // 模型选择移到输入框上方的控件行，顶栏右侧只留「新对话 / 设置」。
            IconButton(
              tooltip: '新对话',
              visualDensity: VisualDensity.compact,
              iconSize: 20,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 40, height: 40),
              onPressed: _newChat,
              icon: const Icon(Icons.edit_square),
            ),
            IconButton(
              tooltip: '模型与工具设置',
              visualDensity: VisualDensity.compact,
              iconSize: 20,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 40, height: 40),
              onPressed: _openWorkbench,
              icon: const Icon(Icons.tune_rounded),
            ),
            const SizedBox(width: 2),
          ],
        ),
        body: SafeArea(
          bottom: !reserveFloatingNav,
          child: Column(
            children: [
              Expanded(
                child: _messages.isEmpty
                    ? _WelcomeView(modelLabel: _model.label, onPick: _send)
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(
                          kPagePadding,
                          10,
                          kPagePadding,
                          16,
                        ),
                        itemCount: _messages.length,
                        itemBuilder: (context, index) =>
                            _buildMessage(context, _messages[index], scheme),
                      ),
              ),
              _buildComposer(context, scheme),
              if (bottomClearance > 0) SizedBox(height: bottomClearance),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHistoryDrawer(BuildContext context, ColorScheme scheme) {
    return Drawer(
      width: 300,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      '历史对话',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '新对话',
                    onPressed: () {
                      Navigator.of(context).pop();
                      _newChat();
                    },
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _sessions.isEmpty
                  ? Center(
                      child: Text(
                        '还没有历史对话',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      itemCount: _sessions.length,
                      itemBuilder: (context, index) {
                        final session = _sessions[index];
                        final selected = session.id == _currentSessionId;
                        return Material(
                          color: selected
                              ? scheme.primaryContainer.withValues(alpha: 0.5)
                              : Colors.transparent,
                          child: ListTile(
                            selected: selected,
                            title: Text(
                              session.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 14),
                            ),
                            subtitle: Text(
                              '${session.messages.length} 条消息',
                              style: const TextStyle(fontSize: 11),
                            ),
                            onTap: () {
                              Navigator.of(context).pop();
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                _selectSession(session.id);
                              });
                            },
                            trailing: PopupMenuButton<String>(
                              tooltip: '对话操作',
                              icon: const Icon(Icons.more_horiz_rounded),
                              onSelected: (value) {
                                if (value == 'rename') {
                                  Navigator.of(context).pop();
                                  _renameSession(session.id);
                                } else if (value == 'delete') {
                                  Navigator.of(context).pop();
                                  _deleteSession(session.id);
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'rename',
                                  child: Text('重命名'),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text('删除'),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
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
            // 气泡统一 G20；内层图片/引用块用同心角。
            borderRadius: BorderRadius.circular(kCardRadius),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final image in message.images)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Semantics(
                    label: '用户发送的图片：${image.name}',
                    image: true,
                    child: ClipRRect(
                      // 图片缩略图属装饰件，统一 kDecorRadius。
                      borderRadius: BorderRadius.circular(kDecorRadius),
                      child: Image.memory(
                        image.bytes,
                        width: 210,
                        height: 150,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          width: 210,
                          height: 72,
                          alignment: Alignment.center,
                          color: scheme.surface.withValues(alpha: 0.5),
                          child: const Text('图片无法预览'),
                        ),
                      ),
                    ),
                  ),
                ),
              if (message.text.isNotEmpty)
                SelectableText(
                  message.text,
                  style: TextStyle(
                    color: scheme.onPrimaryContainer,
                    fontSize: 15,
                    height: 1.45,
                  ),
                ),
            ],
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
                    borderRadius: BorderRadius.circular(kCardRadius),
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
                          const SizedBox(width: kIconTextGapTight),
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
                        borderRadius: BorderRadius.circular(kCardRadius),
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
                      borderRadius: BorderRadius.circular(kCardRadius),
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
                if (!message.pending && !message.error) ...[
                  if (message.toolsUsed.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.hub_outlined,
                            size: 14,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: kIconTextGapTight),
                          Expanded(
                            child: Text(
                              '已调用校园工具：${message.toolsUsed.join('、')}',
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Builder(
                    builder: (context) {
                      final citations = _citationsFor(message);
                      if (citations.isEmpty) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '参考来源',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (var i = 0; i < citations.length; i++)
                                  SizedBox(
                                    height: kChipHeight,
                                    child: ActionChip(
                                      visualDensity: VisualDensity.compact,
                                      avatar: Text(
                                        '${i + 1}',
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                      label: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 210,
                                        ),
                                        child: Text(
                                          citations[i].title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ),
                                      onPressed: () =>
                                          _launch(citations[i].url),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 8,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                          kDecorRadius,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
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

  List<_ChatCitation> _citationsFor(_ChatMessage message) {
    final seen = <String>{};
    final result = <_ChatCitation>[];
    void add(Object? rawTitle, Object? rawUrl) {
      if (rawUrl is! String || result.length >= 6) return;
      final uri = Uri.tryParse(rawUrl.trim());
      if (uri == null ||
          (uri.scheme != 'https' && uri.scheme != 'http') ||
          uri.host.isEmpty) {
        return;
      }
      final url = uri.toString();
      if (!seen.add(url)) return;
      final title = rawTitle is String && rawTitle.trim().isNotEmpty
          ? rawTitle.trim()
          : uri.host;
      result.add(
        _ChatCitation(
          title: title.length > 48 ? '${title.substring(0, 48)}…' : title,
          url: url,
        ),
      );
    }

    for (final annotation in message.annotations) {
      final citation = annotation['url_citation'];
      if (citation is Map) add(citation['title'], citation['url']);
    }
    for (final step in message.serverToolCalls) {
      final calls = step['calls'];
      if (calls is! List) continue;
      for (final call in calls) {
        if (call is! Map) continue;
        final page = call['page'];
        if (page is Map) add(page['title'], page['url']);
        final sources = call['sources'];
        if (sources is List) {
          for (final source in sources) {
            if (source is Map) add(source['title'], source['url']);
          }
        }
      }
    }
    return result;
  }

  Widget _buildComposer(BuildContext context, ColorScheme scheme) {
    final needsKey = widget.client == null && !_hasKey;
    final supportsWebSearch = _modelId == 'deepseek-flash';
    final campusLabel = _campusTools.length > 0
        ? '校园工具 · ${_campusTools.length}'
        : '校园工具';
    // 不再铺一层实色通栏：让主题页渐变底一直透到底部，输入区靠自身的
    // 半透明胶囊浮在渐变上（与主题页卡片同一处理）。
    //
    // 竖向间距只在这里定义一次：提示条、图片附件、胶囊行、输入框之间
    // 统一 8。之前提示条自带 bottom 8、胶囊行后面再跟一个裸 SizedBox(8)，
    // 同一条间距写在两处，任何一处单改都会让两段间距看起来不一样宽。
    const double gap = 8;
    final blocks = <Widget>[
      if (needsKey) _buildMissingKeyBanner(scheme),
      if (_pendingImage != null) _buildPendingImageRow(scheme),
      Align(
        alignment: Alignment.centerLeft,
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Tooltip(
              message: '选择模型：${_model.label}',
              child: _ToneChip(
                label: _shortModelLabel,
                icon: Icons.auto_awesome_rounded,
                selected: false,
                onTap: _busy ? null : _openModelSheet,
              ),
            ),
            _ToneChip(
              label: '深度思考',
              icon: Icons.lightbulb_outline_rounded,
              selected: _deepThinking,
              onTap: _busy
                  ? null
                  : () => setState(() => _deepThinking = !_deepThinking),
            ),
            Tooltip(
              message: supportsWebSearch
                  ? '联网搜索与链接阅读 · DeepSeek 官方服务端工具'
                  : '联网搜索仅支持 DeepSeek V4.1 Flash',
              child: _ToneChip(
                label: '联网搜索',
                icon: Icons.public_rounded,
                selected: _preferences.webSearch && supportsWebSearch,
                onTap: _busy || !supportsWebSearch ? null : _toggleWebSearch,
              ),
            ),
            Tooltip(
              message: _campusTools.length == 0
                  ? '未发现当前已启用插件提供的校园工具'
                  : '向模型暴露已启用插件的受控校园动作，写操作仍逐次确认',
              child: _ToneChip(
                label: campusLabel,
                icon: Icons.hub_outlined,
                selected: _preferences.campusTools,
                onTap: _busy ? null : _toggleCampusTools,
              ),
            ),
          ],
        ),
      ),
      _buildInputBar(scheme),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < blocks.length; i++) ...[
            if (i > 0) const SizedBox(height: gap),
            blocks[i],
          ],
        ],
      ),
    );
  }

  /// 未配置密钥时的提示条：整条可点，点开配置面板。
  Widget _buildMissingKeyBanner(ColorScheme scheme) {
    return Material(
      color: scheme.primaryContainer.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(kCardRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(kCardRadius),
        onTap: _openKeySheet,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Icon(
                Icons.key_rounded,
                size: 18,
                color: scheme.onPrimaryContainer,
              ),
              const SizedBox(width: kIconTextGap),
              Expanded(
                child: Text(
                  '尚未配置 DeepSeek API Key 或登录官方账号 · 点此配置',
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
    );
  }

  /// 待发送图片的预览行。
  Widget _buildPendingImageRow(ColorScheme scheme) {
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(kDecorRadius),
          child: Image.memory(
            _pendingImage!.bytes,
            width: 64,
            height: 64,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Container(
              width: 64,
              height: 64,
              alignment: Alignment.center,
              color: scheme.surfaceContainerHighest,
              child: Icon(
                Icons.broken_image_outlined,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _pendingImage!.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '图片附件 · 发送到 DeepSeek 官方 API',
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        TextButton(
          onPressed: _busy ? null : () => setState(() => _pendingImage = null),
          child: const Text('移除'),
        ),
      ],
    );
  }

  /// 输入条：圆角胶囊 + 右侧两个正方形动作键。
  ///
  /// 之前输入框内容高 43、两个 IconButton 分别是 48 与 40、列按底部对齐，
  /// 结果发送键比输入框高一截、右边距又只有 6，看着像输入框右侧被切掉。
  /// 容器内缩统一 4、内层用 concentricRadius(4)=16 的同心圆角。
  ///
  /// 字号放大后输入框会涨到 47 而写死的动作键仍是 40，两者不再等高。这里
  /// 让整行由 [IntrinsicHeight] 定高、子项按 [CrossAxisAlignment.stretch]
  /// 拉满：输入框多高，动作键就多高；动作键再套 1:1 的 [AspectRatio] 保持
  /// 正方（宽 = 高），圆角随高度同心。键内层仍保留 40 的固有尺寸，默认字
  /// 号下整行依旧是 40 高，与改动前一致。[IntrinsicHeight] 只包这一行。
  Widget _buildInputBar(ColorScheme scheme) {
    const double actionSize = 40;
    final actionShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(concentricRadius(4)),
    );
    // 动作键固定 40×40、不参与拉伸。
    // 之前试过「整行 IntrinsicHeight + stretch + AspectRatio」让键随输入框等高，
    // 结果 AspectRatio 在 stretch 约束下按宽度反推，把输入框挤成了窄条、
    // 发送键摊成一个大方块（见 2026-12-30 真机截图）。固定尺寸最稳：
    // 多行输入时输入框自己长高，两个键在行内垂直居中。
    Widget square(Widget child) =>
        SizedBox(width: actionSize, height: actionSize, child: child);
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(kCardRadius),
        border: Border.all(color: scheme.outlineVariant),
      ),
      padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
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
                // 上下 8：默认字号下输入框外框正好 40，与右侧动作键同高。
                contentPadding: EdgeInsets.symmetric(vertical: 8),
                // 提示语只占一行：不给 hintMaxLines 时它按可用宽度折行，
                // 大字号窄屏下会把输入条从一行高撑成两行高，发送键因此
                // 显得落在输入框中间偏上、与输入框对不齐。
                hintMaxLines: 1,
              ),
            ),
          ),
          const SizedBox(width: 4),
          square(
            IconButton(
              tooltip: _modelId == 'deepseek-flash'
                  ? '添加图片'
                  : '图片理解仅支持 DeepSeek V4.1 Flash',
              padding: EdgeInsets.zero,
              style: IconButton.styleFrom(shape: actionShape),
              onPressed: _busy || _pickingImage || _modelId != 'deepseek-flash'
                  ? null
                  : _pickImage,
              icon: _pickingImage
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.image_outlined),
            ),
          ),
          square(
            IconButton.filled(
              tooltip: _busy ? '停止生成' : '发送',
              padding: EdgeInsets.zero,
              style: IconButton.styleFrom(shape: actionShape),
              onPressed: _busy ? _stop : () => _send(),
              icon: Icon(
                _busy ? Icons.stop_rounded : Icons.arrow_upward_rounded,
              ),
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
            // 建议项两列等宽：单列宽 =（可用宽 − 8）/ 2，列间 8、行间 8。
            // 四条建议改通栏后一行只有一个入口，把欢迎页拉得很长；两列后
            // 首屏就能看全四条。每行套 [IntrinsicHeight]，一条折成两行、另
            // 一条只有一行时两者仍等高。奇数条时最后一条占半宽，另一半由
            // 末尾 Spacer 占住，不拉伸到通栏。
            for (var i = 0; i < aiChatSuggestions.length; i += 2) ...[
              if (i > 0) const SizedBox(height: 8),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _SuggestionChip(
                        label: aiChatSuggestions[i],
                        onTap: () => onPick(aiChatSuggestions[i]),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (i + 1 < aiChatSuggestions.length)
                      Expanded(
                        child: _SuggestionChip(
                          label: aiChatSuggestions[i + 1],
                          onTap: () => onPick(aiChatSuggestions[i + 1]),
                        ),
                      )
                    else
                      const Spacer(),
                  ],
                ),
              ),
            ],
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
    // 统一 40 高、G20 圆角；文字与图标用 center 对齐，不靠 padding 硬推基线。
    // chip 属小件：40 高 + kDecorRadius(10)，G20 在 40 高上会被压成药丸。
    final radius = BorderRadius.circular(kDecorRadius);
    return Material(
      color: selected ? scheme.primaryContainer : scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
          color: selected ? scheme.primary : scheme.outlineVariant,
        ),
      ),
      child: InkWell(
        customBorder: RoundedRectangleBorder(borderRadius: radius),
        onTap: onTap,
        child: SizedBox(
          height: kChipHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: foreground),
                const SizedBox(width: kIconTextGapTight),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.1,
                    color: foreground,
                  ),
                ),
              ],
            ),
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

class _RenameSessionDialog extends StatefulWidget {
  const _RenameSessionDialog({required this.initialTitle});

  final String initialTitle;

  @override
  State<_RenameSessionDialog> createState() => _RenameSessionDialogState();
}

class _RenameSessionDialogState extends State<_RenameSessionDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController.fromValue(
      TextEditingValue(
        text: widget.initialTitle,
        selection: TextSelection.collapsed(offset: widget.initialTitle.length),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('重命名对话'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 40,
        decoration: const InputDecoration(hintText: '对话名称'),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('保存'),
        ),
      ],
    );
  }
}

class _DeepSeekKeySheet extends StatefulWidget {
  const _DeepSeekKeySheet({
    required this.initialKey,
    required this.accountSession,
    required this.onSave,
    required this.onOpenUrl,
    required this.onAccountSignIn,
    required this.onAccountSignOut,
  });

  final String initialKey;
  final DeepSeekAccountSession? accountSession;
  final Future<bool> Function(String raw) onSave;
  final Future<void> Function(String url, {String? fallbackHint}) onOpenUrl;
  final Future<void> Function() onAccountSignIn;
  final Future<void> Function() onAccountSignOut;

  @override
  State<_DeepSeekKeySheet> createState() => _DeepSeekKeySheetState();
}

class _DeepSeekKeySheetState extends State<_DeepSeekKeySheet> {
  late final TextEditingController _controller;
  bool _saving = false;
  bool _accountBusy = false;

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

  Future<void> _runAccount(Future<void> Function() action) async {
    if (_accountBusy) return;
    setState(() => _accountBusy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _accountBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final session = widget.accountSession;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('登录 DeepSeek 官方账号', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              '支持使用 DeepSeek 官方账号授权登录：登录后无需再填写 API Key，'
              'token 只保存在本机安全存储，不会写入对话历史或日志。',
              style: theme.textTheme.bodyMedium?.copyWith(
                height: 1.5,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            if (session == null)
              FilledButton.icon(
                onPressed: _accountBusy
                    ? null
                    : () => _runAccount(widget.onAccountSignIn),
                icon: _accountBusy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.login_rounded),
                label: Text(_accountBusy ? '正在等待浏览器授权…' : '使用 DeepSeek 账号登录'),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '已登录：${session.name ?? session.contact ?? 'DeepSeek 官方账号'}',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _accountBusy
                        ? null
                        : () => _runAccount(widget.onAccountSignOut),
                    icon: const Icon(Icons.logout_rounded, size: 18),
                    label: const Text('退出 DeepSeek 账号'),
                  ),
                ],
              ),
            const SizedBox(height: 20),
            Text('或使用 API Key', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              'DeepSeek 官方 API 同样可以用 API Key 授权：请在 DeepSeek 开放平台登录后'
              '创建 API Key，再粘贴到下方；密钥只保存在本机安全存储。',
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

/// 欢迎页的建议项：占半幅（两列之一）、最小高 40、圆角 [kDecorRadius]。
///
/// 不用 `ActionChip`：M3 的 Chip 会被 `ChipThemeData.shape` 兜底，40 高时半径等于
/// 半高、渲染成胶囊，与图标座/选择器的小件档圆角不一致。
///
/// 宽度由外层 Expanded 均分（不再按内容宽度抖动），高度由外层
/// [IntrinsicHeight] 与同一行的另一条拉齐；文字最多 2 行，超出省略，
/// 高度由文字撑开而不是写死 [kChipHeight]，大字号下不会把句子压掉。
class _SuggestionChip extends StatelessWidget {
  const _SuggestionChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: kChipHeight),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(kDecorRadius),
            border: Border.fromBorderSide(
              BorderSide(
                color: scheme.outlineVariant,
                strokeAlign: BorderSide.strokeAlignInside,
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(
                  Icons.auto_awesome_outlined,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: kIconTextGap),
                Expanded(
                  child: Text(
                    label,
                    // 半宽卡片放不下「用简单的话解释一下绩点加权平均」这类建议，
                    // 两行会被截断成「…绩点…」；给到三行，短建议仍占一行。
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.35,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
