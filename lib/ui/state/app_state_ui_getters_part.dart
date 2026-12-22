part of 'app_state.dart';

extension AppStateUiGettersPart on AppState {
  bool get showLocation => _repository?.document.settings.showLocation ?? true;

  /// 是否显示网格分隔线。
  bool get showDivider => _repository?.document.settings.showDivider ?? true;

  /// 课程卡片透明度。
  double get cardOpacity => _repository?.document.settings.cardOpacity ?? 1.0;

  // ── 课表布局 ──────────────────────────────────────────

  /// 列间距（px）。
  double get columnGap => _repository?.document.settings.columnGap ?? 2.0;

  /// 时间列是否显示具体时间。
  bool get showTimeInGutter =>
      _repository?.document.settings.showTimeInGutter ?? true;

  /// 星期栏是否显示具体日期。
  bool get showDateInWeekRow =>
      _repository?.document.settings.showDateInWeekRow ?? true;

  /// 卡片内容是否垂直居中。
  bool get centerCardContent =>
      _repository?.document.settings.centerCardContent ?? true;

  /// 地点是否单独占一行。
  bool get locationOnOwnLine =>
      _repository?.document.settings.locationOnOwnLine ?? true;

  /// 是否合并相邻小课。
  bool get mergeAdjacentSessions =>
      _repository?.document.settings.mergeAdjacentSessions ?? false;

  /// 课表里是否显示考试。
  bool get showExamInTimetable =>
      _repository?.document.settings.showExamInTimetable ?? true;

  /// 是否显示冲突角标。
  bool get showConflictBadge =>
      _repository?.document.settings.showConflictBadge ?? true;

  /// 卡片边框宽度。
  double get cardBorderWidth =>
      _repository?.document.settings.cardBorderWidth ?? 1.3;

  /// 长表模式。
  bool get longTableMode =>
      _repository?.document.settings.longTableMode ?? false;

  /// 只显示自定义课程。
  bool get showCustomCoursesOnly =>
      _repository?.document.settings.showCustomCoursesOnly ?? false;

  /// 当前课程配色方案。
  CoursePalette get coursePalette =>
      CoursePalette.fromName(_repository?.document.settings.coursePalette);

  /// 当前 MD3 主题。
  Md3Theme get md3Theme =>
      Md3Theme.fromName(_repository?.document.settings.md3Theme);

  /// 自定义种子色（null 表示用预设主题的种子）。
  Color? get customSeedColorValue {
    final v = _repository?.document.settings.customSeedColor;
    return v == null ? null : Color(v);
  }

  // ── 交互 ──────────────────────────────────────────────

  bool get hapticFeedback =>
      _repository?.document.settings.hapticFeedback ?? true;
  double get hapticIntensity =>
      _repository?.document.settings.hapticIntensity ?? 0.5;
  double get animationSpeed =>
      _repository?.document.settings.animationSpeed ?? 1.0;
  String get pageTransition =>
      _repository?.document.settings.pageTransition ?? 'slide';
  bool get glassEffect => _repository?.document.settings.glassEffect ?? false;
  double get glassBlur => _repository?.document.settings.glassBlur ?? 18.0;
  double get glassOpacity =>
      _repository?.document.settings.glassOpacity ?? 0.72;
  double get swipeThreshold =>
      _repository?.document.settings.swipeThreshold ?? 200.0;
  bool get bounceEffect => _repository?.document.settings.bounceEffect ?? true;
  bool get longPressMenu =>
      _repository?.document.settings.longPressMenu ?? true;
  bool get pullToRefresh =>
      _repository?.document.settings.pullToRefresh ?? true;
  bool get showScrollIndicator =>
      _repository?.document.settings.showScrollIndicator ?? true;

  // ── 通知 ──────────────────────────────────────────────

  bool get notificationsEnabled =>
      _repository?.document.settings.notificationsEnabled ?? false;
  int get notifyBeforeMinutes =>
      _repository?.document.settings.notifyBeforeMinutes ?? 20;
  bool get notifyOnExamDay =>
      _repository?.document.settings.notifyOnExamDay ?? false;
  bool get eventReminders =>
      _repository?.document.settings.eventReminders ?? false;
  List<ReminderSpec> get plannedReminders => _repository == null
      ? const []
      : ReminderService.plan(_repository!, DateTime.now());
  int get notifyExamBeforeMinutes =>
      _repository?.document.settings.notifyExamBeforeMinutes ?? 60;
  bool get quietHoursEnabled =>
      _repository?.document.settings.quietHoursEnabled ?? false;
  int get quietHoursStart =>
      _repository?.document.settings.quietHoursStart ?? 23;
  int get quietHoursEnd => _repository?.document.settings.quietHoursEnd ?? 7;
  bool get exactAlarmEnabled =>
      _repository?.document.settings.exactAlarmEnabled ?? false;
  bool get batteryOptimizationIgnored =>
      _repository?.document.settings.batteryOptimizationIgnored ?? false;
  bool get liveUpdatesEnabled =>
      _repository?.document.settings.liveUpdatesEnabled ?? true;
  bool get calendarExportEnabled =>
      _repository?.document.settings.calendarExportEnabled ?? false;

  // ── 沉浸模式 ────────────────────────────────────────
  //
  // 这是**瞬时**状态，不进 vault：退出应用或切页就恢复。
  // 用户不会希望「下次打开还看不见底栏」。

  /// 是否处于沉浸模式（隐藏状态栏 / 顶栏 / 底栏）。
  bool get immersive => _immersive;
}
