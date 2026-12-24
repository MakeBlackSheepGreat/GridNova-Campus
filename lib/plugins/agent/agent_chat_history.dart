/// AI 对话会话历史：本地 JSON 文件持久化（不含任何 API Key）。
///
/// 会话文件位于应用支持目录下的 `gridnova_campus/agent_chats/`，
/// 与 API Key 安全存储和保险库分离；仅在用户对话中写入。
library;

import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'agent_types.dart';

const int kAgentChatHistoryMaxSessions = 100;
const int kAgentChatHistoryMaxMessages = 400;
const int kAgentChatHistoryMaxTextChars = 200000;

class AgentChatImageRecord {
  const AgentChatImageRecord({
    required this.id,
    required this.name,
    required this.mimeType,
  });

  final String id;
  final String name;
  final String mimeType;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'mimeType': mimeType,
  };

  static AgentChatImageRecord? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final name = raw['name'];
    final mimeType = raw['mimeType'];
    if (id is! String ||
        id.isEmpty ||
        name is! String ||
        mimeType is! String ||
        !AgentImageAttachment.supportedMimeTypes.contains(mimeType)) {
      return null;
    }
    return AgentChatImageRecord(id: id, name: name, mimeType: mimeType);
  }
}

class AgentChatMessageRecord {
  const AgentChatMessageRecord({
    required this.role,
    required this.text,
    this.reasoning = '',
    this.annotations = const [],
    this.serverToolCalls = const [],
    this.toolsUsed = const [],
    this.images = const [],
    this.createdAt,
  });

  final String role;
  final String text;
  final String reasoning;
  final List<Map<String, Object?>> annotations;
  final List<Map<String, Object?>> serverToolCalls;
  final List<String> toolsUsed;
  final List<AgentChatImageRecord> images;
  final DateTime? createdAt;

  Map<String, Object?> toJson() => {
    'role': role,
    'text': text,
    if (reasoning.isNotEmpty) 'reasoning': reasoning,
    if (annotations.isNotEmpty)
      'annotations': _boundedMapList(annotations, maxBytes: 24000),
    if (serverToolCalls.isNotEmpty)
      'serverToolCalls': _boundedMapList(serverToolCalls, maxBytes: 48000),
    if (toolsUsed.isNotEmpty) 'toolsUsed': toolsUsed,
    if (images.isNotEmpty)
      'images': [for (final image in images) image.toJson()],
    if (createdAt != null) 'createdAt': createdAt!.toUtc().toIso8601String(),
  };

  static AgentChatMessageRecord? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final role = raw['role'];
    final text = raw['text'];
    if (role is! String ||
        (role != 'user' && role != 'assistant') ||
        text is! String) {
      return null;
    }
    final reasoning = raw['reasoning'];
    final annotations = _mapList(raw['annotations']);
    final serverToolCalls = _mapList(raw['serverToolCalls']);
    final rawTools = raw['toolsUsed'];
    final toolsUsed = rawTools is List
        ? rawTools.whereType<String>().take(32).toList(growable: false)
        : const <String>[];
    final rawImages = raw['images'];
    final images = <AgentChatImageRecord>[];
    if (rawImages is List) {
      for (final item in rawImages.take(4)) {
        final parsed = AgentChatImageRecord.fromJson(item);
        if (parsed != null) images.add(parsed);
      }
    }
    final createdAt = raw['createdAt'];
    return AgentChatMessageRecord(
      role: role,
      text: text,
      reasoning: reasoning is String ? reasoning : '',
      annotations: annotations,
      serverToolCalls: serverToolCalls,
      toolsUsed: toolsUsed,
      images: List.unmodifiable(images),
      createdAt: createdAt is String ? DateTime.tryParse(createdAt) : null,
    );
  }
}

List<Map<String, Object?>> _mapList(Object? raw) => raw is List
    ? raw
          .whereType<Map>()
          .take(24)
          .map((item) => item.cast<String, Object?>())
          .toList(growable: false)
    : const [];

List<Map<String, Object?>> _boundedMapList(
  List<Map<String, Object?>> values, {
  required int maxBytes,
}) {
  try {
    if (utf8.encode(jsonEncode(values)).length <= maxBytes) return values;
  } catch (_) {
    return const [];
  }
  // 超限元数据整体丢弃，保持消息正文与会话记录可读。
  return const [];
}

class AgentChatSessionRecord {
  const AgentChatSessionRecord({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    required this.messages,
  });

  final String id;
  final String title;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<AgentChatMessageRecord> messages;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'messages': [for (final message in messages) message.toJson()],
  };

  static AgentChatSessionRecord? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final title = raw['title'];
    final created = raw['createdAt'];
    final updated = raw['updatedAt'];
    if (id is! String ||
        id.isEmpty ||
        title is! String ||
        created is! String ||
        updated is! String) {
      return null;
    }
    final createdAt = DateTime.tryParse(created);
    final updatedAt = DateTime.tryParse(updated);
    if (createdAt == null || updatedAt == null) return null;
    final rawMessages = raw['messages'];
    final messages = <AgentChatMessageRecord>[];
    if (rawMessages is List) {
      for (final item in rawMessages.take(kAgentChatHistoryMaxMessages)) {
        final parsed = AgentChatMessageRecord.fromJson(item);
        if (parsed != null) messages.add(parsed);
      }
    }
    return AgentChatSessionRecord(
      id: id,
      title: title.trim().isEmpty ? '新对话' : title,
      createdAt: createdAt,
      updatedAt: updatedAt,
      messages: List.unmodifiable(messages),
    );
  }
}

abstract interface class AgentChatHistoryStore {
  Future<List<AgentChatSessionRecord>> loadSessions();
  Future<void> saveSessions(List<AgentChatSessionRecord> sessions);
}

/// 测试/无文件系统的宿主使用。
class MemoryAgentChatHistoryStore implements AgentChatHistoryStore {
  List<AgentChatSessionRecord> _sessions = const [];

  @override
  Future<List<AgentChatSessionRecord>> loadSessions() async =>
      List.unmodifiable(_sessions);

  @override
  Future<void> saveSessions(List<AgentChatSessionRecord> sessions) async {
    _sessions = List.unmodifiable(sessions);
  }
}

/// 文件实现：`gridnova_campus/agent_chats/chats.json`，原子替换写入。
class FileAgentChatHistoryStore implements AgentChatHistoryStore {
  FileAgentChatHistoryStore(this.directory);

  final Directory directory;
  final Map<String, Future<void>> _tails = {};

  File get _file => File(
    '${directory.path}${Platform.pathSeparator}agent_chats'
    '${Platform.pathSeparator}chats.json',
  );

  @override
  Future<List<AgentChatSessionRecord>> loadSessions() async {
    final file = _file;
    if (!await file.exists()) return const [];
    try {
      final raw = jsonDecode(await file.readAsString());
      if (raw is! Map ||
          raw['format'] != 'gridnova.agent-chat-history' ||
          raw['formatVersion'] != 1 ||
          raw['sessions'] is! List) {
        return const [];
      }
      final sessions = <AgentChatSessionRecord>[];
      for (final item in (raw['sessions'] as List).take(
        kAgentChatHistoryMaxSessions,
      )) {
        final parsed = AgentChatSessionRecord.fromJson(item);
        if (parsed != null) sessions.add(parsed);
      }
      return List.unmodifiable(sessions);
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> saveSessions(List<AgentChatSessionRecord> sessions) {
    final previous = _tails['chat'] ?? Future<void>.value();
    final next = previous.catchError((_) {}).then((_) async {
      final trimmed = sessions.length > kAgentChatHistoryMaxSessions
          ? sessions.sublist(0, kAgentChatHistoryMaxSessions)
          : sessions;
      final encoded = jsonEncode({
        'format': 'gridnova.agent-chat-history',
        'formatVersion': 1,
        'sessions': [
          for (final session in trimmed)
            AgentChatSessionRecord(
              id: session.id,
              title: session.title,
              createdAt: session.createdAt,
              updatedAt: session.updatedAt,
              messages: session.messages.length > kAgentChatHistoryMaxMessages
                  ? session.messages.sublist(
                      session.messages.length - kAgentChatHistoryMaxMessages,
                    )
                  : session.messages,
            ).toJson(),
        ],
      });
      if (utf8.encode(encoded).length > kAgentChatHistoryMaxTextChars) {
        // 超限时保留最近会话，仍保证 JSON 可写。
        final kept = trimmed.length > 20 ? trimmed.sublist(0, 20) : trimmed;
        final compact = jsonEncode({
          'format': 'gridnova.agent-chat-history',
          'formatVersion': 1,
          'sessions': [for (final item in kept) item.toJson()],
        });
        await _write(compact);
        return;
      }
      await _write(encoded);
    });
    _tails['chat'] = next;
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

class DeviceAgentChatHistoryStore implements AgentChatHistoryStore {
  DeviceAgentChatHistoryStore({Directory? directory}) : _directory = directory;
  final Directory? _directory;

  Future<Directory> _resolve() async {
    if (_directory != null) return _directory;
    final base = await getApplicationSupportDirectory();
    return Directory('${base.path}${Platform.pathSeparator}gridnova_campus');
  }

  @override
  Future<List<AgentChatSessionRecord>> loadSessions() async =>
      FileAgentChatHistoryStore(await _resolve()).loadSessions();

  @override
  Future<void> saveSessions(List<AgentChatSessionRecord> sessions) async =>
      FileAgentChatHistoryStore(await _resolve()).saveSessions(sessions);
}
