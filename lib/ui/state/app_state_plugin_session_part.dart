part of 'app_state.dart';

class _PluginSessionMemory {
  const _PluginSessionMemory({
    required this.maskedIdentifier,
    required this.activatedAt,
  });

  final String maskedIdentifier;
  final DateTime activatedAt;
}

extension AppStatePluginSessionPart on AppState {
  /// 仅进程内的插件认证状态；不持久化，应用重启或 dispose 后回到 signedOut。
  Map<String, Object?> pluginSessionFields(String pluginId) {
    final entry = _pluginSessionMemory[pluginId];
    final signedIn = entry != null;
    return {
      'authState': signedIn ? 'signedIn' : 'signedOut',
      'authPhoneMasked': entry?.maskedIdentifier ?? '',
      'authLastAtText': entry == null
          ? ''
          : _formatRelativeSessionTime(entry.activatedAt, DateTime.now()),
      'authLastAtIso': entry?.activatedAt.toIso8601String() ?? '',
      'needsReauth': false,
      'authenticated': signedIn ? '1' : '',
    };
  }

  /// 声明式页面通用上下文：当前学期、推荐同步模式与上次同步时间。
  Map<String, Object?> pluginHostContext(String pluginId) {
    final current = semester;
    final last = _repository?.document.lastSuccessfulSyncAt;
    return {
      ...pluginSessionFields(pluginId),
      'activeSemesterId': current?.id ?? '',
      'activeSemesterName': current?.name ?? '',
      'activeSemesterStartDate': current == null
          ? ''
          : _formatIsoDate(current.startDate),
      'activeSemesterTotalWeeks': current?.totalWeeks ?? 20,
      'recommendedFull': _recommendedFull,
      'hasSuccessfulSync': last != null,
      'lastSuccessfulSyncText': last == null
          ? '暂无成功同步记录'
          : '上次同步成功 ${_formatLocalMinute(last)}',
      'lastSuccessfulSyncAt': last?.toIso8601String() ?? '',
    };
  }

  bool get _recommendedFull {
    if (_repository == null) return true;
    return gradesFor(null).isEmpty &&
        examsFor(null).isEmpty &&
        planCourses.isEmpty &&
        courses.isEmpty &&
        sessions.isEmpty;
  }

  Map<String, Object?> activatePluginSession(
    String pluginId,
    String identifier,
  ) {
    _pluginSessionMemory[pluginId] = _PluginSessionMemory(
      maskedIdentifier: _maskSessionIdentifier(identifier),
      activatedAt: DateTime.now(),
    );
    return pluginSessionFields(pluginId);
  }

  Future<Map<String, Object?>> logoutPluginSession(String pluginId) async {
    _pluginSessionMemory.remove(pluginId);
    _pluginSessionTransport?.clearSession('$pluginId#session');
    return pluginSessionFields(pluginId);
  }
}

String _maskSessionIdentifier(String raw) {
  final text = raw.trim();
  final digits = text.replaceAll(RegExp(r'[^0-9]'), '');
  if (RegExp(r'^\+?[0-9]{7,20}$').hasMatch(text) && digits.length >= 7) {
    return '${digits.substring(0, 3)}****${digits.substring(digits.length - 4)}';
  }
  if (text.length <= 2) return '***';
  return '${text.substring(0, 1)}***${text.substring(text.length - 1)}';
}

String _formatRelativeSessionTime(DateTime at, DateTime now) {
  final diff = now.difference(at);
  if (diff.isNegative || diff.inSeconds < 60) return '刚刚';
  if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
  if (diff.inHours < 24) return '${diff.inHours} 小时前';
  return _formatLocalMinute(at);
}

String _formatLocalMinute(DateTime value) {
  final local = value.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${local.year.toString().padLeft(4, '0')}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}

String _formatIsoDate(DateTime value) {
  final local = value.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${local.year.toString().padLeft(4, '0')}-${two(local.month)}-${two(local.day)}';
}
