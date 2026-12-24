/// AI 对话页工具偏好：本地 JSON 持久化（不含 API Key）。
///
/// 文件位于应用支持目录 `gridnova_campus/agent_chats/preferences.json`，
/// 与历史会话、密钥存储分离；损坏/非本格式回到安全默认值。
library;

import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

const String kAgentChatPreferencesFormat = 'gridnova.agent-chat-preferences';
const int kAgentChatPreferencesVersion = 1;

class AgentChatPreferences {
  const AgentChatPreferences({
    this.webSearch = false,
    this.campusTools = false,
  });

  /// DeepSeek 官方服务端联网工具；默认开启以贴近 DeepSeek App 体验。
  final bool webSearch;

  /// 校园受控工具；默认关闭，用户明确打开后才向模型暴露。
  final bool campusTools;

  AgentChatPreferences copyWith({bool? webSearch, bool? campusTools}) =>
      AgentChatPreferences(
        webSearch: webSearch ?? this.webSearch,
        campusTools: campusTools ?? this.campusTools,
      );

  Map<String, Object?> toJson() => {
    'webSearch': webSearch,
    'campusTools': campusTools,
  };

  static AgentChatPreferences fromJson(Object? raw) {
    if (raw is! Map) return const AgentChatPreferences();
    final web = raw['webSearch'];
    final campus = raw['campusTools'];
    return AgentChatPreferences(
      webSearch: web is bool ? web : false,
      campusTools: campus is bool ? campus : false,
    );
  }
}

abstract interface class AgentChatPreferencesStore {
  Future<AgentChatPreferences> load();
  Future<void> save(AgentChatPreferences preferences);
}

class MemoryAgentChatPreferencesStore implements AgentChatPreferencesStore {
  MemoryAgentChatPreferencesStore([AgentChatPreferences? initial])
    : _value = initial ?? const AgentChatPreferences();

  AgentChatPreferences _value;

  @override
  Future<AgentChatPreferences> load() async => _value;

  @override
  Future<void> save(AgentChatPreferences preferences) async {
    _value = preferences;
  }
}

class FileAgentChatPreferencesStore implements AgentChatPreferencesStore {
  FileAgentChatPreferencesStore(this.directory);

  final Directory directory;
  final Map<String, Future<void>> _tails = {};

  File get _file => File(
    '${directory.path}${Platform.pathSeparator}agent_chats'
    '${Platform.pathSeparator}preferences.json',
  );

  @override
  Future<AgentChatPreferences> load() async {
    final file = _file;
    if (!await file.exists()) return const AgentChatPreferences();
    try {
      final raw = jsonDecode(await file.readAsString());
      if (raw is! Map ||
          raw['format'] != kAgentChatPreferencesFormat ||
          raw['formatVersion'] != kAgentChatPreferencesVersion ||
          raw['preferences'] is! Map) {
        return const AgentChatPreferences();
      }
      return AgentChatPreferences.fromJson(raw['preferences']);
    } catch (_) {
      return const AgentChatPreferences();
    }
  }

  @override
  Future<void> save(AgentChatPreferences preferences) {
    final previous = _tails['preferences'] ?? Future<void>.value();
    final next = previous.catchError((_) {}).then((_) async {
      final encoded = jsonEncode({
        'format': kAgentChatPreferencesFormat,
        'formatVersion': kAgentChatPreferencesVersion,
        'preferences': preferences.toJson(),
      });
      await _write(encoded);
    });
    _tails['preferences'] = next;
    return next;
  }

  Future<void> _write(String encoded) async {
    final file = _file;
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(encoded, flush: true);
    if (await file.exists()) await file.delete();
    await tmp.rename(file.path);
  }
}

class DeviceAgentChatPreferencesStore implements AgentChatPreferencesStore {
  DeviceAgentChatPreferencesStore({Directory? directory})
    : _directory = directory;

  final Directory? _directory;

  Future<Directory> _resolve() async {
    if (_directory != null) return _directory;
    final base = await getApplicationSupportDirectory();
    return Directory('${base.path}${Platform.pathSeparator}gridnova_campus');
  }

  @override
  Future<AgentChatPreferences> load() async =>
      FileAgentChatPreferencesStore(await _resolve()).load();

  @override
  Future<void> save(AgentChatPreferences preferences) async =>
      FileAgentChatPreferencesStore(await _resolve()).save(preferences);
}
