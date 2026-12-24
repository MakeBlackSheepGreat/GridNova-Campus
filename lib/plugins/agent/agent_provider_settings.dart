/// AI 工作台多提供商设置：每个 BYOK 提供商可覆盖协议、模型名与完整端点 URL。
///
/// 文件位于应用支持目录 `gridnova_campus/agent_chats/providers.json`，
/// 只保存模型/协议/公开端点，不保存 API Key；损坏或未知值回到安全默认值。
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

enum AgentProviderProtocol {
  openAiChat('OpenAI Chat'),
  anthropicMessages('Anthropic Messages');

  const AgentProviderProtocol(this.label);
  final String label;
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

class AgentProviderSettings {
  AgentProviderSettings._(this._profiles);

  final Map<AgentProvider, AgentProviderProfile> _profiles;

  static AgentProviderSettings defaults() => AgentProviderSettings._({
    AgentProvider.openai: const AgentProviderProfile(
      provider: AgentProvider.openai,
      protocol: AgentProviderProtocol.openAiChat,
      model: 'gpt-4o-mini',
      baseUrl: openAiChatEndpoint,
    ),
    AgentProvider.anthropic: const AgentProviderProfile(
      provider: AgentProvider.anthropic,
      protocol: AgentProviderProtocol.anthropicMessages,
      model: 'claude-3-5-haiku-latest',
      baseUrl: anthropicMessagesEndpoint,
    ),
    AgentProvider.deepseek: const AgentProviderProfile(
      provider: AgentProvider.deepseek,
      protocol: AgentProviderProtocol.openAiChat,
      model: 'deepseek-flash',
      baseUrl: deepSeekChatEndpoint,
    ),
  });

  AgentProviderProfile profileFor(AgentProvider provider) =>
      _profiles[provider] ?? defaults()._profiles[provider]!;

  AgentProviderSettings withProfile(AgentProviderProfile profile) =>
      AgentProviderSettings._({..._profiles, profile.provider: profile});

  Map<String, Object?> toJson() => {
    for (final entry in _profiles.entries) entry.key.name: entry.value.toJson(),
  };

  static AgentProviderSettings fromJson(Object? raw) {
    final result = defaults();
    if (raw is! Map) return result;
    final profiles = <AgentProvider, AgentProviderProfile>{};
    for (final provider in AgentProvider.values) {
      final parsed = AgentProviderProfile.fromJson(
        provider,
        raw[provider.name],
      );
      profiles[provider] = parsed ?? result.profileFor(provider);
    }
    return AgentProviderSettings._(profiles);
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
          raw['formatVersion'] != kAgentProviderSettingsVersion ||
          raw['profiles'] is! Map) {
        return AgentProviderSettings.defaults();
      }
      return AgentProviderSettings.fromJson(raw['profiles']);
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
        'profiles': settings.toJson(),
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
