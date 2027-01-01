part of 'app_state.dart';

extension AppStatePreferencesPart on AppState {
  Future<void> updateInteraction({
    bool? hapticFeedback,
    double? hapticIntensity,
    double? animationSpeed,
    String? pageTransition,
    bool? glassEffect,
    double? glassBlur,
    double? glassOpacity,
    double? swipeThreshold,
    bool? bounceEffect,
    bool? longPressMenu,
    bool? pullToRefresh,
    bool? immersiveOnTap,
    String? browserOpenMode,
    int? mcpPort,
    bool? mcpAllowLan,
    bool? longPressVoice,
    bool? showScrollIndicator,
    bool? notificationsEnabled,
    int? notifyBeforeMinutes,
    bool? notifyOnExamDay,
    bool? eventReminders,
    int? notifyExamBeforeMinutes,
    bool? quietHoursEnabled,
    int? quietHoursStart,
    int? quietHoursEnd,
    bool? exactAlarmEnabled,
    bool? batteryOptimizationIgnored,
    bool? liveUpdatesEnabled,
    bool? calendarExportEnabled,
  }) async {
    final repo = _repository;
    if (repo == null) return;
    final before = repo.document.clone();
    final previousSettings = repo.document.settings;
    repo.document.settings = previousSettings.copyWith(
      hapticFeedback: hapticFeedback,
      hapticIntensity: hapticIntensity,
      animationSpeed: animationSpeed,
      pageTransition: pageTransition,
      glassEffect: glassEffect,
      glassBlur: glassBlur,
      glassOpacity: glassOpacity,
      swipeThreshold: swipeThreshold,
      bounceEffect: bounceEffect,
      longPressMenu: longPressMenu,
      pullToRefresh: pullToRefresh,
      immersiveOnTap: immersiveOnTap,
      browserOpenMode: browserOpenMode,
      mcpPort: mcpPort,
      mcpAllowLan: mcpAllowLan,
      longPressVoice: longPressVoice,
      showScrollIndicator: showScrollIndicator,
      notificationsEnabled: notificationsEnabled,
      notifyBeforeMinutes: notifyBeforeMinutes,
      notifyOnExamDay: notifyOnExamDay,
      eventReminders: eventReminders,
      notifyExamBeforeMinutes: notifyExamBeforeMinutes,
      quietHoursEnabled: quietHoursEnabled,
      quietHoursStart: quietHoursStart,
      quietHoursEnd: quietHoursEnd,
      exactAlarmEnabled: exactAlarmEnabled,
      batteryOptimizationIgnored: batteryOptimizationIgnored,
      liveUpdatesEnabled: liveUpdatesEnabled,
      calendarExportEnabled: calendarExportEnabled,
    );
    // 同步到全局，让 scaleDuration / hapticClick 立刻用新值
    _syncGlobalAppearance(repo.document.settings);

    // 通知相关设置变了就重排提醒：
    // 开关、提前量、免打扰都会影响排程结果
    final touchedNotification =
        notificationsEnabled != null ||
        notifyBeforeMinutes != null ||
        notifyOnExamDay != null ||
        eventReminders != null ||
        notifyExamBeforeMinutes != null ||
        quietHoursEnabled != null ||
        quietHoursStart != null ||
        quietHoursEnd != null;
    final ok = await commitApplied(
      before,
      afterSuccess: () async {
        if (touchedNotification) {
          await rescheduleReminders();
        }
        if (liveUpdatesEnabled != null) {
          await refreshLiveUpdate();
          await refreshScheduledLiveUpdates();
        }
      },
    );
    if (!ok) {
      // 外观全局变量不在文档里，回滚后要跟着退回旧值再通知一次。
      _syncGlobalAppearance(previousSettings);
      notifyStateChanged();
    }
  }

  /// 把设置里的外观/反馈数值同步到全局变量，让渲染立刻用新值。
  void _syncGlobalAppearance(AppSettings s) {
    globalAnimationSpeed = s.animationSpeed;
    globalHapticIntensity = s.hapticIntensity;
    pageTransition = s.pageTransition;
    showScrollIndicator = s.showScrollIndicator;
    bounceEffect = s.bounceEffect;
  }

  /// 强制重算主题并重建整棵树。
  ///
  /// `AppTheme` 的颜色是静态字段，只有 `main.dart` 的 `Consumer`
  /// 重建时才会重新执行 `AppTheme.apply()`。页面内部的 `setState`
  /// 不会触发它——所以主题页的「预览」按钮改了全局变量却看不到效果。
  ///
  /// 调这个方法来主动通知上层。
  void refreshTheme() {
    notifyStateChanged();
  }

  /// 是否启用预测性返回手势。
  bool get predictiveBack =>
      _repository?.document.settings.predictiveBack ?? true;

  /// 用户保存的自定义样式。
  List<CustomThemeStyle> get customThemes =>
      _repository?.document.settings.customThemes ?? const [];

  /// 当前选中的自定义样式（null 表示用预设）。
  CustomThemeStyle? get currentCustomTheme {
    final id = _repository?.document.settings.activeCustomThemeId;
    if (id == null) return null;
    for (final s in customThemes) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// 保存一套自定义样式（新增或覆盖同名）。
  Future<void> saveCustomTheme(CustomThemeStyle style) async {
    final repo = _repository;
    if (repo == null) return;
    final before = repo.document.clone();
    final previousTheme = activeCustomTheme;
    final list = [...repo.document.settings.customThemes];
    final idx = list.indexWhere((s) => s.id == style.id);
    if (idx >= 0) {
      list[idx] = style;
    } else {
      list.add(style);
    }
    repo.document.settings = repo.document.settings.copyWith(
      customThemes: list,
      activeCustomThemeId: style.id,
    );
    // 同步到全局，AppTheme.apply 下一帧就会用新参数
    activeCustomTheme = style;
    if (!await commitApplied(before)) {
      activeCustomTheme = previousTheme;
      notifyStateChanged();
    }
  }

  /// 切换到某套自定义样式。
  Future<void> selectCustomTheme(CustomThemeStyle style) async {
    final repo = _repository;
    if (repo == null) return;
    final before = repo.document.clone();
    final previousTheme = activeCustomTheme;
    repo.document.settings = repo.document.settings.copyWith(
      activeCustomThemeId: style.id,
    );
    activeCustomTheme = style;
    if (!await commitApplied(before)) {
      activeCustomTheme = previousTheme;
      notifyStateChanged();
    }
  }

  /// 删除一套自定义样式。
  Future<void> deleteCustomTheme(String id) async {
    final repo = _repository;
    if (repo == null) return;
    final before = repo.document.clone();
    final previousTheme = activeCustomTheme;
    final list = repo.document.settings.customThemes
        .where((s) => s.id != id)
        .toList();
    final wasActive = repo.document.settings.activeCustomThemeId == id;
    repo.document.settings = repo.document.settings.copyWith(
      customThemes: list,
      clearActiveCustomTheme: wasActive,
    );
    if (wasActive) activeCustomTheme = null;
    if (!await commitApplied(before)) {
      activeCustomTheme = previousTheme;
      notifyStateChanged();
    }
  }

  /// 切换 MD3 主题风格。
  Future<void> setMd3Theme(Md3Theme theme) async {
    final repo = _repository;
    if (repo == null) return;
    final before = repo.document.clone();
    final previousMd3 = activeMd3Theme;
    final previousSeed = customSeedColor;
    final previousTheme = activeCustomTheme;
    repo.document.settings = repo.document.settings.copyWith(
      md3Theme: theme.name,
      clearCustomSeed: true,
    );
    activeMd3Theme = theme;
    customSeedColor = null;
    activeCustomTheme = null;
    if (!await commitApplied(before)) {
      activeMd3Theme = previousMd3;
      customSeedColor = previousSeed;
      activeCustomTheme = previousTheme;
      notifyStateChanged();
    }
  }

  /// 设置自定义种子色。传 null 表示恢复预设主题。
  Future<void> setCustomSeed(Color? seed) async {
    final repo = _repository;
    if (repo == null) return;
    final before = repo.document.clone();
    final previousSeed = customSeedColor;
    repo.document.settings = repo.document.settings.copyWith(
      customSeedColor: seed?.toARGB32(),
      clearCustomSeed: seed == null,
    );
    customSeedColor = seed;
    if (!await commitApplied(before)) {
      customSeedColor = previousSeed;
      notifyStateChanged();
    }
  }

  /// 切换预测性返回手势。
  Future<void> setPredictiveBack(bool on) async {
    final repo = _repository;
    if (repo == null) return;
    final before = repo.document.clone();
    repo.document.settings = repo.document.settings.copyWith(
      predictiveBack: on,
    );
    await commitApplied(before);
  }

  /// 课表背景图路径。
  String? get backgroundImagePath =>
      _repository?.document.settings.backgroundImagePath;

  /// 背景图不透明度。
  double get backgroundImageOpacity =>
      _repository?.document.settings.backgroundImageOpacity ?? 0.18;

  /// 背景图模糊半径。
  double get backgroundImageBlur =>
      _repository?.document.settings.backgroundImageBlur ?? 0.0;

  /// 选择并保存课表背景图。
  ///
  /// 图片复制到应用私有目录，只把路径记进设置——
  /// 直接存进保险库会让每次同步都重写几 MB 的加密文件。
  Future<bool> pickBackgroundImage() async {
    final repo = _repository;
    if (repo == null) return false;

    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 2000,
      imageQuality: 88,
    );
    if (picked == null) return false;

    final dir = await getApplicationSupportDirectory();
    final target = File('${dir.path}/timetable_bg.jpg');
    await File(picked.path).copy(target.path);

    // 换图后旧文件可能残留，这里直接覆盖同名文件，不需要额外清理。
    final before = repo.document.clone();
    repo.document.settings = repo.document.settings.copyWith(
      backgroundImagePath: target.path,
    );
    return commitApplied(before);
  }

  /// 移除背景图。
  Future<void> clearBackgroundImage() async {
    final repo = _repository;
    if (repo == null) return;
    final before = repo.document.clone();
    repo.document.settings = repo.document.settings.copyWith(
      clearBackgroundImage: true,
    );
    await commitApplied(before);
  }

  /// 调整背景图不透明度 / 模糊。
  Future<void> updateBackgroundImage({double? opacity, double? blur}) async {
    final repo = _repository;
    if (repo == null) return;
    final before = repo.document.clone();
    repo.document.settings = repo.document.settings.copyWith(
      backgroundImageOpacity: opacity,
      backgroundImageBlur: blur,
    );
    await commitApplied(before);
  }

  /// 当前卡片文字颜色模式。
  String get cardTextModeValue =>
      _repository?.document.settings.cardTextMode ?? 'auto';

  /// 切换卡片文字颜色模式（auto / dark / light）。
  Future<void> setCardTextMode(String mode) async {
    final repo = _repository;
    if (repo == null) return;
    final before = repo.document.clone();
    final previousMode = cardTextMode;
    repo.document.settings = repo.document.settings.copyWith(
      cardTextMode: mode,
    );
    cardTextMode = mode;
    if (!await commitApplied(before)) {
      cardTextMode = previousMode;
      notifyStateChanged();
    }
  }

  /// 切换配色方案。
  Future<void> setCoursePalette(CoursePalette p) async {
    final repo = _repository;
    if (repo == null) return;
    final before = repo.document.clone();
    final previousPalette = activePalette;
    repo.document.settings = repo.document.settings.copyWith(
      coursePalette: p.name,
    );
    // 全局变量同步，colorForSeed 立刻用新色板。
    activePalette = p;
    if (!await commitApplied(before)) {
      activePalette = previousPalette;
      notifyStateChanged();
    }
  }

  /// 切换当前查看的学期。
  /// 切换当前查看的学期。
  Future<void> selectSemester(String semesterId) async {
    final repo = _repository;
    if (repo == null) return;
    final before = repo.document.clone();
    final previousWeek = _selectedWeek;
    repo.document.settings = repo.document.settings.copyWith(
      activeSemesterId: semesterId,
    );
    _selectedWeek = currentWeek;
    // 诊断：确认选中学期与数据是否对得上
    final sessions = repo.sessionsOf(semesterId);
    debugPrint('[semester] 切到 $semesterId，该学期 session 数 = ${sessions.length}');
    if (!await commitApplied(before)) {
      // 周次是纯界面状态，回滚后跟着退回去。
      _selectedWeek = previousWeek;
      notifyStateChanged();
    }
  }

  /// 新增自定义课程并立即保存。
  Future<bool> addCustomCourse({
    required String name,
    String? teacher,
    String? location,
    required int weekday,
    required int startSlot,
    required int endSlot,
    Set<int> weeks = const {},
  }) async {
    final repo = _repository;
    final sem = semester;
    if (repo == null || sem == null || _vault == null) return false;
    if (name.trim().isEmpty) return false;
    final historyBefore = ScheduleEditSnapshot.capture(repo.document);
    final before = repo.document.clone();

    repo.addCustomCourse(
      semesterId: sem.id,
      name: name.trim(),
      teacher: teacher,
      location: location,
      weekday: weekday,
      startSlot: startSlot,
      endSlot: endSlot,
      weeks: weeks,
    );
    _repository = Repository(repo.document);
    return commitApplied(
      before,
      afterSuccess: () async {
        _recordEdit(
          kind: ScheduleEditKind.customCourseAdd,
          title: '添加自定义课程',
          detail: name.trim(),
          before: historyBefore,
          after: ScheduleEditSnapshot.capture(repo.document),
        );
        notifyStateChanged();
        await rescheduleReminders();
        await _refreshCalendar();
      },
    );
  }

  /// 删除自定义课程。
  Future<bool> removeCustomCourse(String courseId) async {
    final repo = _repository;
    if (repo == null || _vault == null) return false;
    final course = repo.courseById(courseId);
    if (course == null ||
        course.provenance?.sourceId != Repository.customSourceId) {
      return false;
    }
    final historyBefore = ScheduleEditSnapshot.capture(repo.document);
    final before = repo.document.clone();
    if (!repo.removeCustomCourse(courseId)) return false;
    _repository = Repository(repo.document);
    return commitApplied(
      before,
      afterSuccess: () async {
        _recordEdit(
          kind: ScheduleEditKind.customCourseRemove,
          title: '删除自定义课程',
          detail: course.name,
          before: historyBefore,
          after: ScheduleEditSnapshot.capture(repo.document),
        );
        notifyStateChanged();
        await rescheduleReminders();
        await _refreshCalendar();
      },
    );
  }

  /// 当前学期的自定义课程。
  List<Course> get customCourses => _courseQueries.customCourses;

  /// 保存设置到保险库。
  ///
  /// 文档变更由调用方就地完成，这里只接管落盘段（通知顺序与失败路径统一）。
  Future<void> persistSettings() async {
    final repo = _repository;
    if (repo == null) return;
    await commitApplied(repo.document.clone());
  }

  /// 更新外观设置。
  /// 保存插件发现仓库与自动检查策略；只改插件市场配置，不触碰业务数据。
  Future<void> updatePluginMarketConfig(String encoded) async {
    final repo = _repository;
    if (repo == null) return;
    final before = repo.document.clone();
    repo.document.settings = repo.document.settings.copyWith(
      pluginMarketConfig: encoded,
    );
    await commitApplied(before);
  }

  Future<void> updateAppearance({
    String? themeMode,
    double? fontScale,
    double? courseFontSize,
    double? locationFontSize,
    bool? showLocation,
    bool? showDivider,
    double? cardOpacity,
    double? columnGap,
    bool? showTimeInGutter,
    bool? showDateInWeekRow,
    bool? centerCardContent,
    bool? locationOnOwnLine,
    bool? mergeAdjacentSessions,
    bool? showExamInTimetable,
    bool? showConflictBadge,
    double? cardBorderWidth,
    bool? longTableMode,
    bool? showCustomCoursesOnly,
    bool? smartWeekend,
    String? timetableViewMode,
  }) async {
    final repo = _repository;
    if (repo == null) return;
    final before = repo.document.clone();
    repo.document.settings = repo.document.settings.copyWith(
      themeMode: themeMode,
      fontScale: fontScale,
      courseFontSize: courseFontSize,
      locationFontSize: locationFontSize,
      showLocation: showLocation,
      showDivider: showDivider,
      cardOpacity: cardOpacity,
      columnGap: columnGap,
      showTimeInGutter: showTimeInGutter,
      showDateInWeekRow: showDateInWeekRow,
      centerCardContent: centerCardContent,
      locationOnOwnLine: locationOnOwnLine,
      mergeAdjacentSessions: mergeAdjacentSessions,
      showExamInTimetable: showExamInTimetable,
      showConflictBadge: showConflictBadge,
      cardBorderWidth: cardBorderWidth,
      longTableMode: longTableMode,
      showCustomCoursesOnly: showCustomCoursesOnly,
      smartWeekend: smartWeekend,
      timetableViewMode: timetableViewMode,
    );
    await commitApplied(before);
  }
}
