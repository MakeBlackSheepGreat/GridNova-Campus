part of 'app_state.dart';

extension AppStateMcpPart on AppState {
  // ───────────────────────────────────────────────────────────
  // MCP（把日程能力外接给应用外的 AI）
  // ───────────────────────────────────────────────────────────

  /// 启动 MCP 服务。
  ///
  /// 数据读写直接走当前的 Repository——外部 AI 建完日程，
  /// 这边的界面立刻能看到，不用重新同步。
  Future<McpSession?> startMcp({int port = 8765, bool lan = false}) async {
    final repo = _repository;
    if (repo == null) return null;
    return McpHost.instance.start(
      port: port,
      lan: lan,
      buildServer: () => CalendarMcpServer(
        repository: () => repo,
        schedule: () => repo.document.settings.schedule,
        onChanged: () async {
          notifyStateChanged();
          await _vault?.save();
          await rescheduleReminders();
        },
      ),
    );
  }

  Future<void> stopMcp() async {
    await McpHost.instance.stop();
    notifyStateChanged();
  }

  /// 普通链接默认打开方式：builtIn（默认）或 external。
  String get browserOpenMode =>
      _repository?.document.settings.browserOpenMode ?? 'builtIn';

  Future<bool> setBrowserOpenMode(String mode) async {
    if (mode != 'builtIn' && mode != 'external') return false;
    await updateInteraction(browserOpenMode: mode);
    return browserOpenMode == mode;
  }
}
