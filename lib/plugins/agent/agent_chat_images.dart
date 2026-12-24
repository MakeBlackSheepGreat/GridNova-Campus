/// AI 对话图片附件存储：应用私有目录保存原始字节，不进入历史 JSON 与日志。
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

abstract interface class AgentChatImageStore {
  Future<String> save(Uint8List bytes, {required String mimeType});
  Future<Uint8List?> load(String id);
}

class MemoryAgentChatImageStore implements AgentChatImageStore {
  final Map<String, Uint8List> _images = {};
  int _nextId = 0;

  @override
  Future<String> save(Uint8List bytes, {required String mimeType}) async {
    final id = 'mem-${++_nextId}';
    _images[id] = Uint8List.fromList(bytes);
    return id;
  }

  @override
  Future<Uint8List?> load(String id) async => _images[id];
}

/// 文件实现：`<directory>/agent_chats/images/<id>.img`。
class FileAgentChatImageStore implements AgentChatImageStore {
  FileAgentChatImageStore(this.directory);

  final Directory directory;
  static final RegExp _idPattern = RegExp(r'^[a-zA-Z0-9_-]{1,80}$');
  int _sequence = 0;

  File _file(String id) => File(
    '${directory.path}${Platform.pathSeparator}agent_chats'
    '${Platform.pathSeparator}images${Platform.pathSeparator}$id.img',
  );

  @override
  Future<String> save(Uint8List bytes, {required String mimeType}) async {
    final id =
        'img-${DateTime.now().microsecondsSinceEpoch}-${_sequence++}-${bytes.length}';
    final file = _file(id);
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    if (await file.exists()) await file.delete();
    await tmp.rename(file.path);
    return id;
  }

  @override
  Future<Uint8List?> load(String id) async {
    if (!_idPattern.hasMatch(id)) return null;
    final file = _file(id);
    if (!await file.exists()) return null;
    try {
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }
}

class DeviceAgentChatImageStore implements AgentChatImageStore {
  DeviceAgentChatImageStore({Directory? directory}) : _directory = directory;
  final Directory? _directory;

  Future<Directory> _resolve() async {
    if (_directory != null) return _directory;
    final base = await getApplicationSupportDirectory();
    return Directory('${base.path}${Platform.pathSeparator}gridnova_campus');
  }

  @override
  Future<String> save(Uint8List bytes, {required String mimeType}) async {
    return FileAgentChatImageStore(
      await _resolve(),
    ).save(bytes, mimeType: mimeType);
  }

  @override
  Future<Uint8List?> load(String id) async {
    return FileAgentChatImageStore(await _resolve()).load(id);
  }
}
