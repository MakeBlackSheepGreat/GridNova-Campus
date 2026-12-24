part of 'app_state.dart';

extension AppStateBackupPart on AppState {
  Future<bool> updateSettings(AppSettings settings) async {
    final repo = _repository;
    if (repo == null) return false;
    final previous = repo.document.settings;
    repo.updateSettings(settings);
    try {
      await _vault?.save();
    } catch (_) {
      repo.updateSettings(previous);
      notifyStateChanged();
      return false;
    }
    await rescheduleReminders();
    await _refreshCalendar();
    notifyStateChanged();
    return true;
  }

  /// 保存应用更新偏好。与学校数据无关，不触发提醒/日历重排。
  Future<bool> updateUpdatePreferences({
    bool? autoCheckUpdates,
    String? updateSource,
  }) async {
    final repo = _repository;
    if (repo == null) return false;
    final previous = repo.document.settings;
    repo.updateSettings(
      previous.copyWith(
        autoCheckUpdates: autoCheckUpdates,
        updateSource: updateSource,
      ),
    );
    try {
      await _vault?.save();
    } catch (_) {
      repo.updateSettings(previous);
      notifyStateChanged();
      return false;
    }
    notifyStateChanged();
    return true;
  }

  Future<void> toggleWeekend(bool value) async {
    final repo = _repository;
    if (repo == null) return;
    repo.updateSettings(repo.document.settings.copyWith(showWeekend: value));
    await _vault?.save();
    notifyStateChanged();
  }

  /// 手动固定的周次。null 表示按开学日期自动推算。
  int? get manualWeek => _repository?.document.settings.manualWeek;

  Future<void> setManualWeek(int? week) async {
    final repo = _repository;
    if (repo == null) return;
    repo.updateSettings(
      week == null
          ? repo.document.settings.copyWith(clearManualWeek: true)
          : repo.document.settings.copyWith(manualWeek: week),
    );
    _selectedWeek = currentWeek;
    await _vault?.save();
    notifyStateChanged();
  }

  /// 导出**明文**备份。用户自己保管，可用于本机重装后恢复。
  /// 明文备份的 JSON 文本（未解锁时为 null）。
  ///
  /// 只给内容，不落盘——Android 上写应用私有目录用户拿不到，
  /// 必须由 UI 层经 SAF 保存到用户选的位置。
  String? exportBackupText() => _vault?.exportPlaintextText();

  Future<bool> exportBackup(String path) async =>
      (await _vault?.exportPlaintext(path)) ?? false;

  Future<Uint8List?> exportMigrationBytes(String password) =>
      _vault?.exportMigrationBytes(password) ?? Future.value(null);

  Future<VaultDocument?> previewMigrationBytes(
    Uint8List bytes,
    String password,
  ) => _vault?.previewMigrationBytes(bytes, password) ?? Future.value(null);

  Future<bool> importMigrationBytes(Uint8List bytes, String password) async {
    if (busy) return false;
    _setBusy(true);
    try {
      final ok = await _vault?.importMigrationBytes(bytes, password) ?? false;
      if (ok) {
        final document = _vault?.document;
        if (document == null) return false;
        _repository = Repository(document);
        _vaultState = VaultState.unlocked;
        _ensureDefaults();
        await _bindPluginFlags();
        await resetPluginSessionsForVaultChange(this);
        browsing = BrowsingState();
        _selectedWeek = currentWeek;
        _scheduleUpdateCheck();
        await rescheduleReminders();
      }
      return ok;
    } finally {
      _setBusy(false);
    }
  }

  /// 从 JSON 文本导入备份。
  Future<bool> importBackupText(String text) => importBackup(null, text: text);

  /// 导入明文备份，并用本机设备密钥重新加密，数据从此绑定本机。
  /// 从备份恢复。
  ///
  /// [path] 与 [text] 二选一：前者给有真实路径的平台用，
  /// 后者给 SAF 返回 content:// URI 的 Android 用。
  Future<bool> importBackup(String? path, {String? text}) async {
    if (busy || (path == null && text == null)) {
      return false;
    }
    _setBusy(true);
    try {
      final ok = text != null
          ? (await _vault?.importPlaintextText(text)) ?? false
          : (await _vault?.importPlaintext(path!)) ?? false;
      if (ok) {
        final document = _vault?.document;
        if (document == null) return false;
        _repository = Repository(document);
        _vaultState = VaultState.unlocked;
        _ensureDefaults();
        await _bindPluginFlags();
        await resetPluginSessionsForVaultChange(this);
        browsing = BrowsingState();
        _selectedWeek = currentWeek;
        _scheduleUpdateCheck();
        await rescheduleReminders();
      }
      return ok;
    } finally {
      _setBusy(false);
    }
  }

  Future<void> destroyVault() async {
    _updateCheckTimer?.cancel();
    await _vault?.destroy();
    await resetPluginSessionsForVaultChange(this);
    await _counterWrite;
    _openCount = 0;
    if (_vault != null) {
      for (final name in ['open_count', 'open_count.tmp']) {
        final file = File('${_vault!.directory.path}/$name');
        if (await file.exists()) await file.delete();
      }
    }
    browsing = BrowsingState();
    await PlatformBridge.cancelReminders();
    _vaultState = VaultState.empty;
    _repository = null;
    await appPlugins.detachStore();
    notifyStateChanged();
  }

  void clearStatus() {
    _statusMessage = null;
  }
}
