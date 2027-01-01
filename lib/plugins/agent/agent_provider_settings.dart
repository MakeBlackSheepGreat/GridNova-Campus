/// AI 工作台多提供商设置：可保存多条 API 配置（同一提供商可以有多套端点/模型），
/// 每条配置有稳定 id，API Key 由 agent_key_vault 按 id 单独保存。
///
/// 文件位于应用支持目录 `gridnova_campus/agent_chats/providers.json`，
/// 只保存模型/协议/公开端点与配置名，不保存 API Key；损坏或未知值回到安全默认值。
///
/// 兼容策略：旧版「每个提供商一份」的 `profiles` 映射继续原样写出并可被读取，
/// 新增 `apiProfiles`（配置列表）与 `activeProfileId`（当前选中项）两个键；
/// 旧文件升级为「列表里的一条」时 id 取提供商名，重复升级结果一致。
library;

import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'agent_types.dart';

const String kAgentProviderSettingsFormat = 'gridnova.agent-provider-settings';
const int kAgentProviderSettingsVersion = 1;
const String openAiChatEndpoint = 'https://api.openai.com/v1/chat/completions';
const String anthropicMessagesEndpoint =
    'https://api.anthropic.com/v1/messages';
const String deepSeekChatEndpoint = 'https://api.deepseek.com/chat/completions';
const String deepSeekAnthropicMessagesEndpoint =
    'https://api.deepseek.com/anthropic/v1/messages';

/// 配置名的长度上限：列表行只放一行文字，过长会被截断。
const int kAgentProviderConfigLabelMaxLength = 60;

enum AgentProviderProtocol {
  openAiChat('OpenAI Chat'),
  anthropicMessages('Anthropic Messages');

  const AgentProviderProtocol(this.label);
  final String label;
}

/// 提供商在界面上的名字：配置名兜底、列表副标题都用它，避免各处写法不一。
String agentProviderLabel(AgentProvider provider) => switch (provider) {
  AgentProvider.openai => 'OpenAI 兼容',
  AgentProvider.anthropic => 'Anthropic',
  AgentProvider.deepseek => 'DeepSeek 官方 API',
};

/// 配置 id 只允许字母、数字、下划线与短横：它同时是密钥库里的键名与文件名。
final RegExp _agentProviderConfigIdPattern = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

/// 生成一条不与现有 id 冲突的新配置 id：优先用提供商名，重复时依次加后缀。
String newAgentProviderConfigId(
  AgentProvider provider,
  Iterable<String> usedIds,
) {
  final used = usedIds.toSet();
  final base = provider.name;
  if (!used.contains(base)) return base;
  var index = 2;
  while (used.contains('$base-$index')) {
    index += 1;
  }
  return '$base-$index';
}

class AgentProviderProfile {
  const AgentProviderProfile({
    required this.provider,
    required this.protocol,
    required this.model,
    required this.baseUrl,
    this.deepThinking = false,
  });

  final AgentProvider provider;
  final AgentProviderProtocol protocol;
  final String model;
  final String baseUrl;
  final bool deepThinking;

  AgentProviderProfile copyWith({
    AgentProviderProtocol? protocol,
    String? model,
    String? baseUrl,
    bool? deepThinking,
  }) => AgentProviderProfile(
    provider: provider,
    protocol: protocol ?? this.protocol,
    model: model ?? this.model,
    baseUrl: baseUrl ?? this.baseUrl,
    deepThinking: deepThinking ?? this.deepThinking,
  );

  Map<String, Object?> toJson() => {
    'protocol': protocol.name,
    'model': model,
    'baseUrl': baseUrl,
    'deepThinking': deepThinking,
  };

  static AgentProviderProfile? fromJson(AgentProvider provider, Object? raw) {
    if (raw is! Map) return null;
    final rawProtocol = raw['protocol'];
    final model = raw['model'];
    final baseUrl = raw['baseUrl'];
    final deepThinking = raw['deepThinking'];
    final protocol = AgentProviderProtocol.values
        .where((item) => item.name == rawProtocol)
        .firstOrNull;
    if (protocol == null || model is! String || baseUrl is! String) return null;
    final candidate = AgentProviderProfile(
      provider: provider,
      protocol: protocol,
      model: model,
      baseUrl: baseUrl,
      deepThinking: deepThinking is bool ? deepThinking : false,
    );
    return validateAgentProviderProfile(candidate) == null ? candidate : null;
  }
}

/// 一条已保存的 API 配置：id 稳定、可读的名字 [label] 与一份提供商档案。
///
/// 同一条配置里的 provider/protocol/model/baseUrl/deepThinking 就是一个完整的
/// 调用端点；API Key 不进这份 JSON，由密钥库按 [id] 单独保存。
class AgentProviderConfig {
  const AgentProviderConfig({
    required this.id,
    required this.profile,
    this.label = '',
  });

  final String id;
  final AgentProviderProfile profile;
  final String label;

  AgentProvider get provider => profile.provider;
  AgentProviderProtocol get protocol => profile.protocol;
  String get model => profile.model;
  String get baseUrl => profile.baseUrl;
  bool get deepThinking => profile.deepThinking;

  /// 列表行与折叠头用的展示名：用户没起名时回落到「提供商 · 模型」。
  String get displayLabel {
    final named = label.trim();
    if (named.isNotEmpty) return named;
    return '${agentProviderLabel(provider)} · ${model.trim()}';
  }

  AgentProviderConfig copyWith({AgentProviderProfile? profile, String? label}) =>
      AgentProviderConfig(
        id: id,
        profile: profile ?? this.profile,
        label: label ?? this.label,
      );

  Map<String, Object?> toJson() => {
    'id': id,
    'label': label,
    'provider': profile.provider.name,
    ...profile.toJson(),
  };

  static AgentProviderConfig? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final rawId = raw['id'];
    if (rawId is! String) return null;
    final id = rawId.trim();
    if (!_agentProviderConfigIdPattern.hasMatch(id)) return null;
    final provider = AgentProvider.values
        .where((item) => item.name == raw['provider'])
        .firstOrNull;
    if (provider == null) return null;
    final profile = AgentProviderProfile.fromJson(provider, raw);
    if (profile == null) return null;
    final rawLabel = raw['label'];
    var label = rawLabel is String ? rawLabel.trim() : '';
    if (label.length > kAgentProviderConfigLabelMaxLength) {
      label = label.substring(0, kAgentProviderConfigLabelMaxLength);
    }
    return AgentProviderConfig(id: id, profile: profile, label: label);
  }
}

class AgentProviderSettings {
  AgentProviderSettings._(this._configs, this._activeId);

  final List<AgentProviderConfig> _configs;
  final String _activeId;

  static const Map<AgentProvider, AgentProviderProfile> _builtinProfiles = {
    AgentProvider.openai: AgentProviderProfile(
      provider: AgentProvider.openai,
      protocol: AgentProviderProtocol.openAiChat,
      model: 'gpt-4o-mini',
      baseUrl: openAiChatEndpoint,
    ),
    AgentProvider.anthropic: AgentProviderProfile(
      provider: AgentProvider.anthropic,
      protocol: AgentProviderProtocol.anthropicMessages,
      model: 'claude-3-5-haiku-latest',
      baseUrl: anthropicMessagesEndpoint,
    ),
    AgentProvider.deepseek: AgentProviderProfile(
      provider: AgentProvider.deepseek,
      protocol: AgentProviderProtocol.openAiChat,
      model: 'deepseek-flash',
      baseUrl: deepSeekChatEndpoint,
    ),
  };

  static AgentProviderSettings defaults() => AgentProviderSettings._(
    List<AgentProviderConfig>.unmodifiable([
      for (final provider in AgentProvider.values)
        AgentProviderConfig(
          id: provider.name,
          profile: _builtinProfiles[provider]!,
        ),
    ]),
    AgentProvider.openai.name,
  );

  /// 已保存的配置列表（按写入顺序，至少一条）。
  List<AgentProviderConfig> get configs => _configs;

  /// 当前选中的配置 id。
  String get activeProfileId => _activeId;

  AgentProviderConfig? configById(String id) =>
      _configs.where((config) => config.id == id).firstOrNull;

  /// 当前选中项；id 意外失效时回落到第一条，界面永远有可编辑对象。
  AgentProviderConfig get activeConfig =>
      configById(_activeId) ?? _configs.first;

  /// 某个提供商的配置：优先当前选中项，其次列表里该提供商的第一条。
  AgentProviderConfig? configFor(AgentProvider provider) {
    final active = configById(_activeId);
    if (active != null && active.provider == provider) return active;
    return _configs.where((config) => config.provider == provider).firstOrNull;
  }

  /// 旧版入口：按提供商取一份档案（多配置下返回当前/第一条）。
  AgentProviderProfile profileFor(AgentProvider provider) =>
      configFor(provider)?.profile ?? _builtinProfiles[provider]!;

  AgentProviderSettings withActive(String id) =>
      configById(id) == null ? this : AgentProviderSettings._(_configs, id);

  /// 写入一条配置：id 已存在则替换，否则追加到列表末尾。
  AgentProviderSettings withConfig(AgentProviderConfig config) {
    final index = _configs.indexWhere((item) => item.id == config.id);
    if (index < 0) {
      return AgentProviderSettings._(
        List<AgentProviderConfig>.unmodifiable([..._configs, config]),
        _activeId,
      );
    }
    final next = [..._configs];
    next[index] = config;
    return AgentProviderSettings._(
      List<AgentProviderConfig>.unmodifiable(next),
      _activeId,
    );
  }

  /// 删除一条配置；只剩一条时不删（返回自身）。
  AgentProviderSettings withoutConfig(String id) {
    if (_configs.length <= 1) return this;
    final next = _configs
        .where((config) => config.id != id)
        .toList(growable: false);
    if (next.length == _configs.length) return this;
    final keepActive =
        _activeId != id && next.any((config) => config.id == _activeId);
    return AgentProviderSettings._(
      List<AgentProviderConfig>.unmodifiable(next),
      keepActive ? _activeId : next.first.id,
    );
  }

  /// 兼容入口：按提供商写入一份档案（当前选中项优先，其次该提供商第一条）。
  AgentProviderSettings withProfile(AgentProviderProfile profile) {
    final target = configFor(profile.provider);
    if (target != null) {
      return withConfig(target.copyWith(profile: profile));
    }
    final id = newAgentProviderConfigId(
      profile.provider,
      _configs.map((config) => config.id),
    );
    return withConfig(AgentProviderConfig(id: id, profile: profile));
  }

  /// 文档正文：旧键 `profiles`（提供商 → 档案）保持原义，新键跟在后面。
  Map<String, Object?> toJson() {
    final legacy = <String, Object?>{};
    for (final provider in AgentProvider.values) {
      final config = configFor(provider);
      if (config != null) legacy[provider.name] = config.profile.toJson();
    }
    return {
      'profiles': legacy,
      'apiProfiles': [
        for (final config in _configs) config.toJson(),
      ],
      'activeProfileId': _activeId,
    };
  }

  /// 读取：能识别三种输入——整份文档、旧版 provider 映射、任意损坏值。
  static AgentProviderSettings fromJson(Object? raw) {
    if (raw is! Map) return defaults();
    final listRaw = raw['apiProfiles'];
    if (listRaw is List) {
      final configs = <AgentProviderConfig>[];
      final ids = <String>{};
      for (final item in listRaw) {
        final config = AgentProviderConfig.fromJson(item);
        if (config == null || !ids.add(config.id)) continue;
        configs.add(config);
      }
      if (configs.isNotEmpty) {
        final activeId = raw['activeProfileId'];
        return _normalized(configs, activeId is String ? activeId : null);
      }
    }
    // 旧格式：`profiles` 是「提供商 → 档案」映射，升级时每个提供商成为一条配置，
    // id 直接取提供商名，于是重复升级得到的列表与 id 完全一致。
    final legacyRaw = raw['profiles'] is Map
        ? raw['profiles'] as Map
        : <Object?, Object?>{};
    final configs = <AgentProviderConfig>[
      for (final provider in AgentProvider.values)
        AgentProviderConfig(
          id: provider.name,
          profile:
              AgentProviderProfile.fromJson(provider, legacyRaw[provider.name]) ??
              _builtinProfiles[provider]!,
        ),
    ];
    return _normalized(configs, null);
  }

  static AgentProviderSettings _normalized(
    List<AgentProviderConfig> configs,
    String? activeId,
  ) {
    if (configs.isEmpty) return defaults();
    final list = List<AgentProviderConfig>.unmodifiable(configs);
    final active =
        activeId != null && list.any((config) => config.id == activeId)
        ? activeId
        : list.first.id;
    return AgentProviderSettings._(list, active);
  }
}

/// 返回人类可读错误；合法时返回 null。
String? validateAgentProviderProfile(AgentProviderProfile profile) {
  final model = profile.model.trim();
  if (model.isEmpty) return '请填写模型名称';
  if (model.length > 120) return '模型名称过长';
  final rawUrl = profile.baseUrl.trim();
  if (rawUrl.isEmpty) return '请填写完整接口地址';
  final uri = Uri.tryParse(rawUrl);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasFragment) {
    return '接口地址须为不含凭据与片段的 HTTPS URL';
  }
  return null;
}

abstract interface class AgentProviderSettingsStore {
  Future<AgentProviderSettings> load();
  Future<void> save(AgentProviderSettings settings);
}

class MemoryAgentProviderSettingsStore implements AgentProviderSettingsStore {
  MemoryAgentProviderSettingsStore([AgentProviderSettings? initial])
    : _value = initial ?? AgentProviderSettings.defaults();

  AgentProviderSettings _value;

  @override
  Future<AgentProviderSettings> load() async => _value;

  @override
  Future<void> save(AgentProviderSettings settings) async {
    _value = settings;
  }
}

class FileAgentProviderSettingsStore implements AgentProviderSettingsStore {
  FileAgentProviderSettingsStore(this.directory);

  final Directory directory;
  final Map<String, Future<void>> _tails = {};

  File get _file => File(
    '${directory.path}${Platform.pathSeparator}agent_chats'
    '${Platform.pathSeparator}providers.json',
  );

  @override
  Future<AgentProviderSettings> load() async {
    final file = _file;
    if (!await file.exists()) return AgentProviderSettings.defaults();
    try {
      final raw = jsonDecode(await file.readAsString());
      if (raw is! Map ||
          raw['format'] != kAgentProviderSettingsFormat ||
          raw['formatVersion'] != kAgentProviderSettingsVersion) {
        return AgentProviderSettings.defaults();
      }
      // 旧文件只有 `profiles`（映射）；新文件同时带 `apiProfiles`（列表）。
      if (raw['profiles'] is! Map && raw['apiProfiles'] is! List) {
        return AgentProviderSettings.defaults();
      }
      return AgentProviderSettings.fromJson(raw);
    } catch (_) {
      return AgentProviderSettings.defaults();
    }
  }

  @override
  Future<void> save(AgentProviderSettings settings) {
    final previous = _tails['providers'] ?? Future<void>.value();
    final next = previous.catchError((_) {}).then((_) async {
      final encoded = jsonEncode({
        'format': kAgentProviderSettingsFormat,
        'formatVersion': kAgentProviderSettingsVersion,
        ...settings.toJson(),
      });
      final file = _file;
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(encoded, flush: true);
      if (await file.exists()) await file.delete();
      await tmp.rename(file.path);
    });
    _tails['providers'] = next;
    return next;
  }
}

class DeviceAgentProviderSettingsStore implements AgentProviderSettingsStore {
  DeviceAgentProviderSettingsStore({Directory? directory})
    : _directory = directory;

  final Directory? _directory;

  Future<Directory> _resolve() async {
    if (_directory != null) return _directory;
    final base = await getApplicationSupportDirectory();
    return Directory('${base.path}${Platform.pathSeparator}gridnova_campus');
  }

  @override
  Future<AgentProviderSettings> load() async =>
      FileAgentProviderSettingsStore(await _resolve()).load();

  @override
  Future<void> save(AgentProviderSettings settings) async =>
      FileAgentProviderSettingsStore(await _resolve()).save(settings);
}
