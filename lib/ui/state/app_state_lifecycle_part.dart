part of 'app_state.dart';

extension AppStateLifecyclePart on AppState {
  Future<void> init() async {
    if (_vault == null) {
      _dataDir = await _resolveDir();
      _vault = Vault(directory: _dataDir!);
    }
    _vaultState = await _vault!.init();
    await _recordOpen();
    _vaultState = _vault!.state;

    // 关键：保险库能自动打开时，必须在这里把文档接进状态层，
    // 否则界面会读到全空的数据（有数据但 UI 显示"没有登录"）。
    if (_vaultState == VaultState.unlocked && _vault!.document != null) {
      _repository = Repository(_vault!.document!);
      final cleaned = _ensureDefaults();
      await _bindPluginFlags();
      _selectedWeek = currentWeek;
      if (cleaned) {
        // 启动时补默认值后回写。失败不阻塞启动，但要留痕——
        // 静默吞掉的话，下次启动又会重新补一遍，永远发现不了问题。
        try {
          await _vault!.save();
        } catch (e) {
          debugPrint('[vault] 启动时保存默认值失败: $e');
        }
      }
    }

    await restorePluginSessionsFor(this);
    _initialized = true;
    notifyStateChanged();
    _startLiveUpdateMonitor();

    _scheduleUpdateCheck();
    _startupTimer = Timer(const Duration(seconds: 3), () {
      if (!_initialized) return;
      // 启动就重排提醒：系统重启会清空所有 alarm，
      // 每次启动重排一遍最省心。
      rescheduleReminders();
    });
  }

  /// 重排上课与考试提醒。
  ///
  /// 在同步完成后、设置变更后、启动时各调一次。
  /// 失败静默——提醒排不上不该影响主流程。
  Future<int> rescheduleReminders() async {
    final repo = _repository;
    if (repo == null) return 0;
    try {
      final n = await ReminderService.reschedule(repo: repo);
      await refreshLiveUpdate();
      await refreshScheduledLiveUpdates();
      reminderScheduleStatus = await PlatformBridge.reminderStatus();
      notifyStateChanged();
      debugPrint('[reminders] 已排 $n 条');
      return n;
    } catch (e) {
      debugPrint('[reminders] 排程失败: $e');
      reminderScheduleStatus = ReminderScheduleStatus.unavailable;
      notifyStateChanged();
      return 0;
    }
  }

  Future<ReminderScheduleStatus> refreshReminderStatus() async {
    reminderScheduleStatus = await PlatformBridge.reminderStatus();
    notifyStateChanged();
    return reminderScheduleStatus;
  }

  // 仅在本机记录，备份、跨设备迁移和切换账号都不带走这个数字。
  Future<void> _recordOpen() async {
    final file = File('${_vault!.directory.path}/open_count');
    try {
      if (_openCount == 0 && await file.exists()) {
        final saved = int.tryParse(await file.readAsString());
        if (saved != null && saved > 0) _openCount = saved;
      }
    } on IOException {
      /* 统计不可用时仍允许进入应用。 */
    }
    final count = ++_openCount;
    final previous = _counterWrite;
    _counterWrite = () async {
      if (previous != null) await previous;
      try {
        final pending = File('${file.path}.tmp');
        await pending.writeAsString('$count', flush: true);
        await pending.rename(file.path);
      } on FileSystemException {
        /* 保留本次进程内的计数。 */
      }
    }();
    await _counterWrite;
  }

  void onForeground() {
    if (!_initialized) return;
    unawaited(_recordOpen());
    unawaited(refreshLiveUpdate());
    unawaited(refreshScheduledLiveUpdates());
    notifyStateChanged();
  }

  void _startLiveUpdateMonitor() {
    _liveUpdateTimer?.cancel();
    unawaited(refreshLiveUpdate());
    unawaited(refreshScheduledLiveUpdates());
    _liveUpdateTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      unawaited(refreshLiveUpdate());
    });
  }

  Future<void> refreshScheduledLiveUpdates({DateTime? now}) async {
    final repo = _repository;
    final enabled = repo?.document.settings.liveUpdatesEnabled ?? false;
    final updates = enabled && repo != null
        ? LiveUpdateService.upcomingCourses(repo, now ?? DateTime.now())
        : const <LiveCourseUpdate>[];
    await PlatformBridge.scheduleLiveUpdates(
      updates
          .map(
            (update) => LiveUpdateSpec(
              key: update.key,
              title: update.title,
              subtitle: update.subtitle,
              startedAt: update.startedAt,
              endsAt: update.endsAt,
            ),
          )
          .toList(),
    );
  }

  Future<void> refreshLiveUpdate({DateTime? now}) async {
    final repo = _repository;
    final enabled = repo?.document.settings.liveUpdatesEnabled ?? false;
    final update = enabled && repo != null
        ? LiveUpdateService.activeCourse(repo, now ?? DateTime.now())
        : null;
    if (_liveUpdateInitialized && update?.key == _activeLiveUpdateKey) return;
    _liveUpdateInitialized = true;
    _activeLiveUpdateKey = update?.key;
    if (update == null) {
      await PlatformBridge.stopLiveUpdate();
      return;
    }
    final started = await PlatformBridge.startLiveUpdate(
      title: update.title,
      subtitle: update.subtitle,
      startedAt: update.startedAt,
      endsAt: update.endsAt,
    );
    if (!started) _activeLiveUpdateKey = null;
  }

  Future<Directory> _resolveDir() async {
    Directory base;
    try {
      base = await getApplicationSupportDirectory();
    } catch (_) {
      // 极端情况下（桌面容器权限异常）退回当前目录，保证不崩。
      base = Directory.current;
    }
    final dir = Directory(
      '${base.path}${Platform.pathSeparator}gridnova_campus',
    );
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  // ───────────────────────────────────────────────────────────
  // 解锁
  // ───────────────────────────────────────────────────────────

  /// 首次创建保险库：生成设备密钥并写入空文档。不需要密码。
  Future<bool> createVault() async {
    final v = _vault;
    if (v == null) return false;
    _setBusy(true);
    try {
      await v.create();
      _repository = Repository(v.document!);
      // 启动时把配色方案同步到全局，colorForSeed 才能立刻生效。
      activePalette = CoursePalette.fromName(
        v.document!.settings.coursePalette,
      );
      cardTextMode = v.document!.settings.cardTextMode;
      globalAnimationSpeed = v.document!.settings.animationSpeed;
      globalHapticIntensity = v.document!.settings.hapticIntensity;
      activeMd3Theme = Md3Theme.fromName(v.document!.settings.md3Theme);
      final seed = v.document!.settings.customSeedColor;
      customSeedColor = seed == null ? null : Color(seed);
      // 自定义样式优先于预设主题
      final ctId = v.document!.settings.activeCustomThemeId;
      if (ctId != null) {
        for (final s in v.document!.settings.customThemes) {
          if (s.id == ctId) {
            activeCustomTheme = s;
            break;
          }
        }
      }
      _vaultState = VaultState.unlocked;
      _seedDefaultSemester();
      await _bindPluginFlags();
      await v.save();
      await resetPluginSessionsForVaultChange(this);
      _selectedWeek = currentWeek;
      _scheduleUpdateCheck();
      return true;
    } catch (e) {
      _statusMessage = '创建失败：$e';
      return false;
    } finally {
      _setBusy(false);
    }
  }

  /// 用本机设备密钥打开保险库。
  Future<OpenResult> openVault() async {
    final v = _vault;
    if (v == null) return OpenResult.fail(OpenFailure.unknown);
    _setBusy(true);
    try {
      final result = await v.open();
      if (result.ok) {
        _repository = Repository(v.document!);
        _vaultState = VaultState.unlocked;
        _ensureDefaults();
        await _bindPluginFlags();
        _scheduleUpdateCheck();
        await restorePluginSessionsFor(this);
        final sem = semester;
        _selectedWeek = sem != null && sem.id == browsing.semesterId
            ? _selectedWeek.clamp(1, sem.totalWeeks)
            : currentWeek;
      } else {
        _vaultState = VaultState.locked;
        _statusMessage = result.failure?.label;
      }
      return result;
    } finally {
      _setBusy(false);
    }
  }

  void lock() {
    if (_vaultState != VaultState.unlocked) return;
    _activeLiveUpdateKey = null;
    unawaited(PlatformBridge.stopLiveUpdate());
    _updateCheckTimer?.cancel();
    browsing.semesterId = semester?.id;
    _vault?.lock();
    _vaultState = VaultState.locked;
    _repository = null;
    _pluginSessionsRestored = false;
    clearPluginSessionRuntimeFor(this);
    _statusMessage = null;
    notifyStateChanged();
  }

  /// 首次创建时只建立一个中性当前学期；不预置任何学校数据源或账号。
  void _seedDefaultSemester() {
    final repo = _repository;
    if (repo == null) return;

    final now = DateTime.now();
    final year = now.month >= 8 ? now.year : now.year - 1;
    final idx = now.month >= 8 ? 1 : 2;
    final sem = Semester(
      id: '$year-${year + 1}-$idx',
      name: '$year-${year + 1}学年${idx == 1 ? '第一' : '第二'}学期',
      startDate: idx == 1 ? DateTime(year, 9, 1) : DateTime(year + 1, 2, 23),
      totalWeeks: 20,
    );
    repo.document.semesters.add(sem);
    repo.document.settings = repo.document.settings.copyWith(
      activeSemesterId: sem.id,
    );
    repo.invalidateIndex();
  }

  /// 当前数据结构版本。
  ///
  /// 每加一条启动期迁移就 +1。已经跑到这个版本的库直接跳过 [_ensureDefaults]，
  /// 不再每次冷启动都全量扫 sources / sessions / courses——数据量大了以后
  /// 这个扫描是启动耗时里最不值得的一段。
  static const int _migrationVersion = 3;

  bool _ensureDefaults() {
    final repo = _repository;
    if (repo == null) return false;
    if (repo.document.settings.migrationVersion >= _migrationVersion) {
      return false;
    }
    repo.document.sources.removeWhere((s) => s.id.isEmpty);

    // 一次性清理旧版调课残留。
    //
    // v4.25.0 之前的调课直接改原记录的 weeks，生成 id 形如
    // `<原 id>~adjw<周次>`。新版改成「另存一条带 adjustedFrom 的本地
    // 记录」，旧记录没有 adjustedFrom，新版既认不出也撤不掉，留着
    // 会和同步重建的原记录重复显示（同一格两门课）。
    //
    // 删掉即可——原记录由下次同步重建，调课记录用户重新调一次就行。
    final staleAdjusted = repo.document.sessions
        .where((s) => s.id.contains('~adjw'))
        .length;
    if (staleAdjusted > 0) {
      repo.document.sessions.removeWhere((s) => s.id.contains('~adjw'));
      repo.invalidateIndex();
    }

    // 一次性纠正「默认不显示周末」的旧值。
    //
    // 早期构造函数默认 false、fromJson 默认 true，两处不一致，
    // 新建保险库的用户拿到的是不显示周末。这里统一打开一次，
    // 之后用户主动关掉就不会再被改动。
    var migrated = false;

    // 一次性关掉「液态玻璃」。
    //
    // 这个效果的默认值原来是 true，于是所有人的保险库里都存了一份
    // glassEffect: true。光改默认值只影响新用户，老用户还是毛玻璃。
    //
    // 玻璃本身在低端机上有真实代价（模糊是 GPU 密集操作，滑动掉帧），
    // 而它带来的视觉收益并不明显——默认应该是关的，想要的人自己去
    // 「设置 → 外观 → 玻璃质感」打开。
    if (repo.document.settings.glassEffect) {
      repo.document.settings = repo.document.settings.copyWith(
        glassEffect: false,
      );
      migrated = true;
    }
    if (!repo.document.settings.weekendDefaultFixed) {
      repo.document.settings = repo.document.settings.copyWith(
        showWeekend: true,
        weekendDefaultFixed: true,
      );
      migrated = true;
    }

    // 标记迁移完成，下次启动直接跳过。
    if (!migrated) {
      repo.document.settings = repo.document.settings.copyWith(
        migrationVersion: _migrationVersion,
      );
      return true;
    }
    return migrated;
  }

  void _setBusy(bool value) {
    _busy = value;
    notifyStateChanged();
  }
}
