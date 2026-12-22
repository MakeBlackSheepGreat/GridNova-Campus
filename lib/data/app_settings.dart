/// 应用级设置与自定义主题参数（独立于保险库 I/O）。
library;

import '../core/campus_time.dart';

/// 应用级设置（随保险库一起加密，不单独落明文）。
/// 一套自定义 MD3 主题样式。
///
/// 用户可以从预设出发微调，也可以从零配一套，存下来随时切回。
/// 只存参数不存推导结果——色板由 [Md3Scheme.fromSeed] 在运行时算，
/// 这样以后调整推导算法，所有已存样式都会跟着更新。
class CustomThemeStyle {
  const CustomThemeStyle({
    required this.id,
    required this.name,
    required this.seed,
    this.neutralChroma = 0.06,
    this.primaryChromaScale = 1.0,
    this.darkBias = 0.0,
  });

  /// 稳定 id（时间戳派生），用于选中与删除。
  final String id;

  /// 用户起的名字。
  final String name;

  /// 种子色 ARGB。
  final int seed;

  /// 中性色的色度（0 = 纯灰，0.12 = 明显带色相）。
  final double neutralChroma;

  /// 强调色饱和度倍率（0.5 = 更灰，1.5 = 更艳）。
  final double primaryChromaScale;

  /// 明暗偏移（-0.1 = 整体更亮，+0.1 = 更暗）。
  final double darkBias;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'seed': seed,
    'neutralChroma': neutralChroma,
    'primaryChromaScale': primaryChromaScale,
    'darkBias': darkBias,
  };

  factory CustomThemeStyle.fromJson(Map<String, dynamic> json) =>
      CustomThemeStyle(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '未命名',
        seed: (json['seed'] as num?)?.toInt() ?? 0xFF4C8DFF,
        neutralChroma: (json['neutralChroma'] as num?)?.toDouble() ?? 0.06,
        primaryChromaScale:
            (json['primaryChromaScale'] as num?)?.toDouble() ?? 1.0,
        darkBias: (json['darkBias'] as num?)?.toDouble() ?? 0.0,
      );

  CustomThemeStyle copyWith({
    String? name,
    int? seed,
    double? neutralChroma,
    double? primaryChromaScale,
    double? darkBias,
  }) => CustomThemeStyle(
    id: id,
    name: name ?? this.name,
    seed: seed ?? this.seed,
    neutralChroma: neutralChroma ?? this.neutralChroma,
    primaryChromaScale: primaryChromaScale ?? this.primaryChromaScale,
    darkBias: darkBias ?? this.darkBias,
  );
}

List<String> _stringList(dynamic raw, List<String> fallback) => raw is List
    ? raw.map((value) => value.toString()).toSet().toList()
    : List<String>.of(fallback);

class AppSettings {
  const AppSettings({
    this.activeSemesterId = '',
    this.manualWeek,
    // 默认显示周末。
    //
    // 之前构造函数是 false、fromJson 是 true，两处不一致：
    // 新建保险库走构造函数 → 不显示周末；读已有数据走 fromJson → 显示。
    // 结果同一份设置在不同路径下表现不同。
    // 周末本来就有课，默认显示更符合预期。
    this.showWeekend = true,
    this.smartWeekend = false,
    this.timetableViewMode = 'comfortable',
    this.courseAliases = const {},
    this.themeMode = 'light',
    this.schedule = Schedule.defaults,
    this.density = 'standard',
    this.fontScale = 1.0,
    this.courseFontSize = 11.0,
    this.locationFontSize = 9.5,
    this.showLocation = true,
    this.showDivider = true,
    this.cardOpacity = 1.0,
    this.onboardingSeen = false,
    // ── 课表布局 ──
    this.columnGap = 2.0,
    this.showTimeInGutter = true,
    this.showDateInWeekRow = true,
    this.centerCardContent = true,
    this.locationOnOwnLine = true,
    this.mergeAdjacentSessions = false,
    this.showExamInTimetable = true,
    this.showConflictBadge = true,
    this.cardBorderWidth = 1.3,
    this.longTableMode = false,
    this.showCustomCoursesOnly = false,
    this.coursePalette = 'standard',
    this.cardTextMode = 'auto',
    this.backgroundImagePath,
    this.backgroundImageOpacity = 0.18,
    this.backgroundImageBlur = 0.0,
    this.md3Theme = 'defaultBlue',
    this.customSeedColor,
    this.predictiveBack = true,
    this.weekendDefaultFixed = false,
    this.customThemes = const [],
    this.activeCustomThemeId,
    // ── 交互 ──
    this.hapticFeedback = true,
    this.hapticIntensity = 0.5,
    this.animationSpeed = 1.0,
    this.pageTransition = 'slide',
    // 液态玻璃默认开启且用强档。
    //
    // 之前默认关闭、模糊 18、不透明度 0.72——即使开了也几乎看不出来，
    // 因为 0.72 的底色太实，背后的模糊透不上来。
    // 现在默认开启，模糊 28、不透明度 0.55，透得明显。
    // 默认用规范区间的中间偏浓：
    // 模糊 20（M3E 规范 16~24），不透明度 0.78（规范 72%~86%）。
    // 之前是 28 / 0.55——模糊过大导致背景完全糊成一片，
    // 不透明度又太低，玻璃几乎透明，两者叠加反而看不出材质。
    this.glassEffect = false,
    this.glassBlur = 20.0,
    this.glassOpacity = 0.78,
    this.swipeThreshold = 200.0,
    this.bounceEffect = true,
    this.longPressMenu = true,
    this.pullToRefresh = true,
    // 点课表空白处进入沉浸：隐藏系统状态栏、顶栏、底栏。
    this.immersiveOnTap = false,
    this.aiEngine = 'rules',
    this.aiModel = '',
    this.browserOpenMode = 'builtIn',
    this.mcpPort = 8765,
    this.mcpAllowLan = false,
    this.migrationVersion = 0,
    this.longPressVoice = true,
    this.showAiOrb = false,
    this.showScrollIndicator = true,
    // ── 通知 ──
    this.notificationsEnabled = false,
    this.notifyBeforeMinutes = 20,
    this.notifyOnExamDay = false,
    this.eventReminders = false,
    this.notifyExamBeforeMinutes = 60,
    this.quietHoursEnabled = false,
    this.quietHoursStart = 23,
    this.quietHoursEnd = 7,
    this.exactAlarmEnabled = false,
    this.batteryOptimizationIgnored = false,
    this.liveUpdatesEnabled = true,
    // ── 日历 ──
    this.calendarExportEnabled = false,
    this.calendarSemesterId,
    this.calendarId,
    this.lastAutoSyncWeek,
    this.hubItemOrder = const [
      'calendar',
      'campusLinks',
      'innovation',
      'shuttle',
      'contacts',
      'facilities',
    ],
    this.hubHiddenItems = const [],
    this.hubPinnedItems = const [],
    // ── 应用更新 ──
    this.autoCheckUpdates = true,
    this.updateSource = 'auto',
    this.pluginMarketConfig = '{}',
    this.pluginFlags = const {},
  });

  /// 当前展示的学期 id。
  final String activeSemesterId;

  /// 手动指定的当前周（null 表示按日期自动推算）。
  final int? manualWeek;

  /// 课表是否显示周末两列。
  final bool showWeekend;
  final bool smartWeekend;

  /// comfortableWeek, compactWeek, or day.
  final String timetableViewMode;

  /// Per-course display labels. Official course names remain unchanged.
  final Map<String, String> courseAliases;

  /// dark / light / system。
  final String themeMode;

  /// 作息时间表（可被用户覆盖）。
  final Schedule schedule;

  /// standard / compact。
  final String density;

  /// 全局字号缩放（0.85 ~ 1.30）。
  final double fontScale;

  /// 课表格子里课程名的字号。
  final double courseFontSize;

  /// 课表格子里地点的字号。
  final double locationFontSize;

  /// 格子里是否显示上课地点。
  final bool showLocation;

  /// 是否显示网格分隔虚线。
  final bool showDivider;

  /// 课程卡片透明度（0.3 ~ 1.0）。
  final double cardOpacity;

  /// 是否已读过首次启动的说明。
  final bool onboardingSeen;

  // ── 课表布局 ──────────────────────────────────────────

  /// 列间距（0 ~ 8px）。格子之间的横向留白。
  final double columnGap;

  /// 时间列是否显示具体时间（08:00 / 08:45）。
  final bool showTimeInGutter;

  /// 星期栏是否显示具体日期（11/30）。
  final bool showDateInWeekRow;

  /// 课程卡片内容是否垂直居中。
  final bool centerCardContent;

  /// 上课地点是否单独占一行。
  ///
  /// 关闭后地点会和课程名合并显示，课程名很长时地点可能被挤掉。
  final bool locationOnOwnLine;

  /// 是否合并相邻小课（同天、同地点、同课程名的连续节次）。
  final bool mergeAdjacentSessions;

  /// 课表里是否展示考试。
  final bool showExamInTimetable;

  /// 是否显示重课/冲突角标。
  final bool showConflictBadge;

  /// 卡片外边框宽度（0 表示不显示边框）。
  final double cardBorderWidth;

  /// 长表模式：整表可滚动，每节高度固定，不再压满一屏。
  final bool longTableMode;

  /// 只显示自定义课程（用于核对手动添加的安排）。
  final bool showCustomCoursesOnly;

  /// 课程配色方案名（CoursePalette.name）。
  final String coursePalette;

  /// 课程卡片文字颜色模式。
  ///
  /// auto = 跟随配色自动（默认）；dark = 统一深色；light = 统一浅色。
  /// 有些配色（如素纸）在特定屏幕上对比度不够，允许手动指定。
  final String cardTextMode;

  /// 课表背景图的本地路径（null 表示不用背景图）。
  ///
  /// 存的是应用私有目录里的绝对路径——图片本身不放进保险库，
  /// 否则每次同步都要重写几 MB 的加密文件。
  final String? backgroundImagePath;

  /// 背景图不透明度（0.05 ~ 0.5），太高会影响课程卡片可读性。
  final double backgroundImageOpacity;

  /// 背景图模糊半径（0 ~ 20），越大越不抢视线。
  final double backgroundImageBlur;

  /// MD3 主题风格名（Md3Theme.name）。
  final String md3Theme;

  /// 自定义种子色 ARGB。非 null 时优先于 [md3Theme]。
  final int? customSeedColor;

  /// 用户保存的自定义主题样式。
  final List<CustomThemeStyle> customThemes;

  /// 当前选中的自定义样式 id（null 表示用预设主题）。
  final String? activeCustomThemeId;

  // ── 交互 ──────────────────────────────────────────────

  /// 是否开启震动反馈。
  final bool hapticFeedback;

  /// 震动强度，0.0 ~ 1.0 无级调节。
  ///
  /// 之前是三档字符串（light/medium/heavy），但 Android 的
  /// HapticFeedback 只有 lightImpact / mediumImpact / heavyImpact
  /// 三档，中间值无法表达。改用 VibrationEffect 的 amplitude
  /// 才能真正无级——见 hapticBuzz()。
  final double hapticIntensity;

  /// 动画速度倍率（0.5 = 快一倍，2.0 = 慢一倍）。
  final double animationSpeed;

  /// 页面转场：slide / fade / scale / none。
  final String pageTransition;

  /// 是否开启液态玻璃效果（毛玻璃背景）。
  final bool glassEffect;

  /// 玻璃模糊半径。
  final double glassBlur;

  /// 玻璃不透明度。
  final double glassOpacity;

  /// 横滑切换周的触发速度阈值（像素/秒）。
  final double swipeThreshold;

  /// 是否开启边界回弹。
  final bool bounceEffect;

  /// 长按是否弹出快捷菜单。
  final bool longPressMenu;

  /// 是否开启下拉刷新。
  final bool pullToRefresh;

  /// 点课表空白处是否进入沉浸模式。
  ///
  /// 沉浸时隐藏系统状态栏、周次头（顶栏）和底部导航栏，
  /// 让课表占满整屏。再点一次空白处恢复。
  ///
  /// 默认关闭——这是个偏好，不该默认接管用户的点击行为。
  final bool immersiveOnTap;

  /// 已执行过的迁移版本号。
  ///
  /// 启动时的数据纠错（补默认数据源、清历史遗留课程）全部跑完一次后，
  /// 把值写到这里；下次启动看到版本够了就直接跳过，不再每次全量扫一遍。
  final int migrationVersion;

  /// AI 解析引擎：`rules`（规则）/ `needle`（模型，实验性）。
  final String aiEngine;

  /// 选中的本地模型 id（见 kLocalModels）。空串表示用默认模型。
  ///
  /// 和 [aiEngine] 分开：引擎决定「用规则还是用模型」，模型决定
  /// 「用哪个模型文件」。两者是独立的两级选择。
  final String aiModel;

  /// 链接默认打开方式：`builtIn`（系统默认，内置浏览器）或 `external`（外部浏览器）。
  final String browserOpenMode;

  /// MCP 服务端口。默认 8765。
  final int mcpPort;

  /// 是否允许局域网访问。默认关——只让本机进程连。
  final bool mcpAllowLan;

  /// 长按 AI 球是否直接开始语音输入。
  final bool longPressVoice;

  /// 底栏中间那颗 AI 悬浮球是否显示。
  ///
  /// 默认**关闭**：AI 球占着底栏最显眼的位置，但大部分用户只是
  /// 用它看课表。想要的人自己去设置里打开。
  final bool showAiOrb;

  /// 是否显示滚动条。
  final bool showScrollIndicator;

  // ── 通知 ──────────────────────────────────────────────

  /// 是否开启上课提醒。
  final bool notificationsEnabled;

  /// 上课前多少分钟提醒。
  final int notifyBeforeMinutes;

  /// 考试当天是否提醒。
  final bool notifyOnExamDay;
  final bool eventReminders;

  /// 考试前多少分钟提醒。
  final int notifyExamBeforeMinutes;

  /// 是否开启免打扰时段。
  final bool quietHoursEnabled;

  /// 免打扰开始小时（0-23）。
  final int quietHoursStart;

  /// 免打扰结束小时（0-23）。
  final int quietHoursEnd;

  /// 是否已申请精确闹钟权限。
  final bool exactAlarmEnabled;

  /// 是否已加入电池优化白名单。
  final bool batteryOptimizationIgnored;

  /// 是否启用 Android 16 实时活动。
  final bool liveUpdatesEnabled;

  // ── 日历 ──────────────────────────────────────────────

  /// 是否已导出到日历。
  final bool calendarExportEnabled;
  final String? calendarSemesterId;

  /// 导出到的日历 id。
  final String? calendarId;

  /// 本地自然周周一的日期，记录已发起的自动同步。
  ///
  /// 用来判断这一周是否已经自动同步过——每周只在首次启动时跑一次，
  /// 避免频繁请求学校服务器。
  final String? lastAutoSyncWeek;

  /// 综合页卡片顺序与显示偏好，旧保险库自动使用默认顺序。
  final List<String> hubItemOrder;
  final List<String> hubHiddenItems;
  final List<String> hubPinnedItems;

  /// 是否已把「默认不显示周末」的旧值纠正过来。
  ///
  /// 早期版本构造函数默认 false、fromJson 默认 true，两处不一致，
  /// 导致新建的保险库不显示周末。这个标记保证只纠正一次——
  /// 用户之后主动关掉周末不应该被再次打开。
  final bool weekendDefaultFixed;

  /// 是否启用预测性返回手势（Android 13+）。
  ///
  /// 开启后返回手势会有跟手的预览动画。默认开启，
  /// 但个别机型（尤其国产 ROM）上可能与侧滑冲突，允许关掉。
  final bool predictiveBack;

  /// 启动时是否自动检查新版本（只查公开发行版元数据，不上报数据）。
  final bool autoCheckUpdates;

  /// `auto` / `atomgit` / `github`，与 [UpdateSourcePreference] 对应。
  final String updateSource;

  /// 插件发现仓库与自动更新检查策略的 JSON；缺省为空对象，由市场模型提供兼容默认值。
  final String pluginMarketConfig;

  /// 插件启用与选项覆盖，键由 [FlagKeys] 生成；只保存显式用户覆盖。
  /// 缺省为空，由内核 defaults 与 ToggleSpec.defaultValue 提供默认行为。
  final Map<String, bool> pluginFlags;

  AppSettings copyWith({
    String? activeSemesterId,
    int? manualWeek,
    bool clearManualWeek = false,
    bool? showWeekend,
    bool? smartWeekend,
    String? timetableViewMode,
    Map<String, String>? courseAliases,
    String? themeMode,
    Schedule? schedule,
    String? density,
    double? fontScale,
    double? courseFontSize,
    double? locationFontSize,
    bool? showLocation,
    bool? showDivider,
    double? cardOpacity,
    bool? onboardingSeen,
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
    String? coursePalette,
    String? cardTextMode,
    String? backgroundImagePath,
    bool clearBackgroundImage = false,
    double? backgroundImageOpacity,
    double? backgroundImageBlur,
    String? md3Theme,
    int? customSeedColor,
    bool clearCustomSeed = false,
    bool? predictiveBack,
    bool? weekendDefaultFixed,
    List<CustomThemeStyle>? customThemes,
    String? activeCustomThemeId,
    bool clearActiveCustomTheme = false,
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
    int? migrationVersion,
    String? aiEngine,
    String? aiModel,
    String? browserOpenMode,
    int? mcpPort,
    bool? mcpAllowLan,
    bool? longPressVoice,
    bool? showAiOrb,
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
    String? calendarSemesterId,
    String? calendarId,
    bool clearCalendarIntegration = false,
    String? lastAutoSyncWeek,
    List<String>? hubItemOrder,
    List<String>? hubHiddenItems,
    List<String>? hubPinnedItems,
    bool? autoCheckUpdates,
    String? updateSource,
    String? pluginMarketConfig,
    Map<String, bool>? pluginFlags,
  }) => AppSettings(
    activeSemesterId: activeSemesterId ?? this.activeSemesterId,
    manualWeek: clearManualWeek ? null : (manualWeek ?? this.manualWeek),
    showWeekend: showWeekend ?? this.showWeekend,
    smartWeekend: smartWeekend ?? this.smartWeekend,
    timetableViewMode: timetableViewMode ?? this.timetableViewMode,
    courseAliases: courseAliases ?? this.courseAliases,
    themeMode: themeMode ?? this.themeMode,
    schedule: schedule ?? this.schedule,
    fontScale: fontScale ?? this.fontScale,
    courseFontSize: courseFontSize ?? this.courseFontSize,
    locationFontSize: locationFontSize ?? this.locationFontSize,
    showLocation: showLocation ?? this.showLocation,
    showDivider: showDivider ?? this.showDivider,
    cardOpacity: cardOpacity ?? this.cardOpacity,
    onboardingSeen: onboardingSeen ?? this.onboardingSeen,
    density: density ?? this.density,
    columnGap: columnGap ?? this.columnGap,
    showTimeInGutter: showTimeInGutter ?? this.showTimeInGutter,
    showDateInWeekRow: showDateInWeekRow ?? this.showDateInWeekRow,
    centerCardContent: centerCardContent ?? this.centerCardContent,
    locationOnOwnLine: locationOnOwnLine ?? this.locationOnOwnLine,
    mergeAdjacentSessions: mergeAdjacentSessions ?? this.mergeAdjacentSessions,
    showExamInTimetable: showExamInTimetable ?? this.showExamInTimetable,
    showConflictBadge: showConflictBadge ?? this.showConflictBadge,
    cardBorderWidth: cardBorderWidth ?? this.cardBorderWidth,
    longTableMode: longTableMode ?? this.longTableMode,
    showCustomCoursesOnly: showCustomCoursesOnly ?? this.showCustomCoursesOnly,
    coursePalette: coursePalette ?? this.coursePalette,
    cardTextMode: cardTextMode ?? this.cardTextMode,
    backgroundImagePath: clearBackgroundImage
        ? null
        : (backgroundImagePath ?? this.backgroundImagePath),
    backgroundImageOpacity:
        backgroundImageOpacity ?? this.backgroundImageOpacity,
    backgroundImageBlur: backgroundImageBlur ?? this.backgroundImageBlur,
    md3Theme: md3Theme ?? this.md3Theme,
    customSeedColor: clearCustomSeed
        ? null
        : (customSeedColor ?? this.customSeedColor),
    predictiveBack: predictiveBack ?? this.predictiveBack,
    weekendDefaultFixed: weekendDefaultFixed ?? this.weekendDefaultFixed,
    customThemes: customThemes ?? this.customThemes,
    activeCustomThemeId: clearActiveCustomTheme
        ? null
        : (activeCustomThemeId ?? this.activeCustomThemeId),
    hapticFeedback: hapticFeedback ?? this.hapticFeedback,
    hapticIntensity: hapticIntensity ?? this.hapticIntensity,
    animationSpeed: animationSpeed ?? this.animationSpeed,
    pageTransition: pageTransition ?? this.pageTransition,
    glassEffect: glassEffect ?? this.glassEffect,
    glassBlur: glassBlur ?? this.glassBlur,
    glassOpacity: glassOpacity ?? this.glassOpacity,
    swipeThreshold: swipeThreshold ?? this.swipeThreshold,
    bounceEffect: bounceEffect ?? this.bounceEffect,
    longPressMenu: longPressMenu ?? this.longPressMenu,
    pullToRefresh: pullToRefresh ?? this.pullToRefresh,
    immersiveOnTap: immersiveOnTap ?? this.immersiveOnTap,
    migrationVersion: migrationVersion ?? this.migrationVersion,
    aiEngine: aiEngine ?? this.aiEngine,
    aiModel: aiModel ?? this.aiModel,
    browserOpenMode: browserOpenMode ?? this.browserOpenMode,
    mcpPort: mcpPort ?? this.mcpPort,
    mcpAllowLan: mcpAllowLan ?? this.mcpAllowLan,
    longPressVoice: longPressVoice ?? this.longPressVoice,
    showAiOrb: showAiOrb ?? this.showAiOrb,
    showScrollIndicator: showScrollIndicator ?? this.showScrollIndicator,
    notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
    notifyBeforeMinutes: notifyBeforeMinutes ?? this.notifyBeforeMinutes,
    notifyOnExamDay: notifyOnExamDay ?? this.notifyOnExamDay,
    eventReminders: eventReminders ?? this.eventReminders,
    notifyExamBeforeMinutes:
        notifyExamBeforeMinutes ?? this.notifyExamBeforeMinutes,
    quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
    quietHoursStart: quietHoursStart ?? this.quietHoursStart,
    quietHoursEnd: quietHoursEnd ?? this.quietHoursEnd,
    exactAlarmEnabled: exactAlarmEnabled ?? this.exactAlarmEnabled,
    batteryOptimizationIgnored:
        batteryOptimizationIgnored ?? this.batteryOptimizationIgnored,
    liveUpdatesEnabled: liveUpdatesEnabled ?? this.liveUpdatesEnabled,
    calendarExportEnabled: calendarExportEnabled ?? this.calendarExportEnabled,
    calendarSemesterId:
        clearCalendarIntegration || calendarExportEnabled == false
        ? null
        : calendarSemesterId ?? this.calendarSemesterId,
    calendarId: clearCalendarIntegration ? null : calendarId ?? this.calendarId,
    lastAutoSyncWeek: lastAutoSyncWeek ?? this.lastAutoSyncWeek,
    hubItemOrder: hubItemOrder ?? this.hubItemOrder,
    hubHiddenItems: hubHiddenItems ?? this.hubHiddenItems,
    hubPinnedItems: hubPinnedItems ?? this.hubPinnedItems,
    autoCheckUpdates: autoCheckUpdates ?? this.autoCheckUpdates,
    updateSource: updateSource ?? this.updateSource,
    pluginMarketConfig: pluginMarketConfig ?? this.pluginMarketConfig,
    pluginFlags: pluginFlags ?? this.pluginFlags,
  );

  Map<String, dynamic> toJson() => {
    'activeSemesterId': activeSemesterId,
    'manualWeek': manualWeek,
    'showWeekend': showWeekend,
    'smartWeekend': smartWeekend,
    'timetableViewMode': timetableViewMode,
    'courseAliases': courseAliases,
    'themeMode': themeMode,
    'schedule': schedule.toJson(),
    'density': density,
    'fontScale': fontScale,
    'courseFontSize': courseFontSize,
    'locationFontSize': locationFontSize,
    'showLocation': showLocation,
    'showDivider': showDivider,
    'cardOpacity': cardOpacity,
    'onboardingSeen': onboardingSeen,
    'columnGap': columnGap,
    'showTimeInGutter': showTimeInGutter,
    'showDateInWeekRow': showDateInWeekRow,
    'centerCardContent': centerCardContent,
    'locationOnOwnLine': locationOnOwnLine,
    'mergeAdjacentSessions': mergeAdjacentSessions,
    'showExamInTimetable': showExamInTimetable,
    'showConflictBadge': showConflictBadge,
    'cardBorderWidth': cardBorderWidth,
    'longTableMode': longTableMode,
    'showCustomCoursesOnly': showCustomCoursesOnly,
    'coursePalette': coursePalette,
    'cardTextMode': cardTextMode,
    'backgroundImagePath': backgroundImagePath,
    'backgroundImageOpacity': backgroundImageOpacity,
    'backgroundImageBlur': backgroundImageBlur,
    'md3Theme': md3Theme,
    'customSeedColor': customSeedColor,
    'predictiveBack': predictiveBack,
    'weekendDefaultFixed': weekendDefaultFixed,
    'customThemes': customThemes.map((e) => e.toJson()).toList(),
    'activeCustomThemeId': activeCustomThemeId,
    'hapticFeedback': hapticFeedback,
    'hapticIntensity': hapticIntensity,
    'animationSpeed': animationSpeed,
    'pageTransition': pageTransition,
    'glassEffect': glassEffect,
    'glassBlur': glassBlur,
    'glassOpacity': glassOpacity,
    'swipeThreshold': swipeThreshold,
    'bounceEffect': bounceEffect,
    'longPressMenu': longPressMenu,
    'pullToRefresh': pullToRefresh,
    'immersiveOnTap': immersiveOnTap,
    'migrationVersion': migrationVersion,
    'aiEngine': aiEngine,
    'aiModel': aiModel,
    'browserOpenMode': browserOpenMode,
    'mcpPort': mcpPort,
    'mcpAllowLan': mcpAllowLan,
    'longPressVoice': longPressVoice,
    'showAiOrb': showAiOrb,
    'showScrollIndicator': showScrollIndicator,
    'notificationsEnabled': notificationsEnabled,
    'notifyBeforeMinutes': notifyBeforeMinutes,
    'notifyOnExamDay': notifyOnExamDay,
    'eventReminders': eventReminders,
    'independentReminders': true,
    'notifyExamBeforeMinutes': notifyExamBeforeMinutes,
    'quietHoursEnabled': quietHoursEnabled,
    'quietHoursStart': quietHoursStart,
    'quietHoursEnd': quietHoursEnd,
    'exactAlarmEnabled': exactAlarmEnabled,
    'batteryOptimizationIgnored': batteryOptimizationIgnored,
    'liveUpdatesEnabled': liveUpdatesEnabled,
    'calendarExportEnabled': calendarExportEnabled,
    if (calendarSemesterId != null) 'calendarSemesterId': calendarSemesterId,
    'calendarId': calendarId,
    'lastAutoSyncWeek': lastAutoSyncWeek,
    'hubItemOrder': hubItemOrder,
    'hubHiddenItems': hubHiddenItems,
    'hubPinnedItems': hubPinnedItems,
    'autoCheckUpdates': autoCheckUpdates,
    'updateSource': updateSource,
    'pluginMarketConfig': pluginMarketConfig,
    'pluginFlags': pluginFlags,
  };

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
    activeSemesterId: json['activeSemesterId'] as String? ?? '',
    manualWeek: (json['manualWeek'] as num?)?.toInt(),
    showWeekend: json['showWeekend'] as bool? ?? true,
    smartWeekend: json['smartWeekend'] as bool? ?? false,
    timetableViewMode: switch (json['timetableViewMode']) {
      'compactWeek' => 'compactWeek',
      'day' => 'day',
      _ => 'comfortable',
    },
    courseAliases: json['courseAliases'] is Map
        ? (json['courseAliases'] as Map).map(
            (key, value) => MapEntry(key.toString(), value.toString()),
          )
        : const {},
    themeMode: json['themeMode'] as String? ?? 'light',
    // accentColor 是 v2.0 之前的字段，现在颜色完全由 MD3 色板决定。
    // 老保险库里仍有这个 key，读到这里直接丢弃，不报错。
    // 缺 schedule 字段时使用中性默认作息；学校专属作息由第三方插件覆盖。
    schedule: json['schedule'] == null
        ? Schedule.defaults
        : Schedule.fromJson((json['schedule'] as Map).cast<String, dynamic>()),
    density: json['density'] as String? ?? 'standard',
    fontScale: (json['fontScale'] as num?)?.toDouble() ?? 1.0,
    courseFontSize: (json['courseFontSize'] as num?)?.toDouble() ?? 11.0,
    locationFontSize: (json['locationFontSize'] as num?)?.toDouble() ?? 9.5,
    showLocation: json['showLocation'] as bool? ?? true,
    showDivider: json['showDivider'] as bool? ?? true,
    cardOpacity: (json['cardOpacity'] as num?)?.toDouble() ?? 1.0,
    onboardingSeen: json['onboardingSeen'] as bool? ?? false,
    columnGap: (json['columnGap'] as num?)?.toDouble() ?? 2.0,
    showTimeInGutter: json['showTimeInGutter'] as bool? ?? true,
    showDateInWeekRow: json['showDateInWeekRow'] as bool? ?? true,
    centerCardContent: json['centerCardContent'] as bool? ?? true,
    locationOnOwnLine: json['locationOnOwnLine'] as bool? ?? true,
    mergeAdjacentSessions: json['mergeAdjacentSessions'] as bool? ?? false,
    showExamInTimetable: json['showExamInTimetable'] as bool? ?? true,
    showConflictBadge: json['showConflictBadge'] as bool? ?? true,
    cardBorderWidth: (json['cardBorderWidth'] as num?)?.toDouble() ?? 1.3,
    longTableMode: json['longTableMode'] as bool? ?? false,
    showCustomCoursesOnly: json['showCustomCoursesOnly'] as bool? ?? false,
    coursePalette: json['coursePalette'] as String? ?? 'standard',
    cardTextMode: json['cardTextMode'] as String? ?? 'auto',
    backgroundImagePath: json['backgroundImagePath'] as String?,
    backgroundImageOpacity:
        (json['backgroundImageOpacity'] as num?)?.toDouble() ?? 0.18,
    backgroundImageBlur:
        (json['backgroundImageBlur'] as num?)?.toDouble() ?? 0.0,
    md3Theme: json['md3Theme'] as String? ?? 'defaultBlue',
    customSeedColor: (json['customSeedColor'] as num?)?.toInt(),
    predictiveBack: json['predictiveBack'] as bool? ?? true,
    weekendDefaultFixed: json['weekendDefaultFixed'] as bool? ?? false,
    customThemes:
        (json['customThemes'] as List?)
            ?.map(
              (e) =>
                  CustomThemeStyle.fromJson((e as Map).cast<String, dynamic>()),
            )
            .toList() ??
        const [],
    activeCustomThemeId: json['activeCustomThemeId'] as String?,
    hapticFeedback: json['hapticFeedback'] as bool? ?? true,
    hapticIntensity: (json['hapticIntensity'] as num?)?.toDouble() ?? 0.5,
    animationSpeed: (json['animationSpeed'] as num?)?.toDouble() ?? 1.0,
    pageTransition: json['pageTransition'] as String? ?? 'slide',
    glassEffect: json['glassEffect'] as bool? ?? false,
    glassBlur: (json['glassBlur'] as num?)?.toDouble() ?? 20.0,
    glassOpacity: (json['glassOpacity'] as num?)?.toDouble() ?? 0.78,
    swipeThreshold: (json['swipeThreshold'] as num?)?.toDouble() ?? 200.0,
    bounceEffect: json['bounceEffect'] as bool? ?? true,
    longPressMenu: json['longPressMenu'] as bool? ?? true,
    pullToRefresh: json['pullToRefresh'] as bool? ?? true,
    immersiveOnTap: json['immersiveOnTap'] as bool? ?? false,
    migrationVersion: json['migrationVersion'] as int? ?? 0,
    aiEngine: json['aiEngine'] as String? ?? 'rules',
    aiModel: json['aiModel'] as String? ?? '',
    browserOpenMode: json['browserOpenMode'] == 'external'
        ? 'external'
        : 'builtIn',
    mcpPort: (json['mcpPort'] as num?)?.toInt() ?? 8765,
    mcpAllowLan: json['mcpAllowLan'] as bool? ?? false,
    longPressVoice: json['longPressVoice'] as bool? ?? true,
    showAiOrb: json['showAiOrb'] as bool? ?? false,
    showScrollIndicator: json['showScrollIndicator'] as bool? ?? true,
    notificationsEnabled: json['notificationsEnabled'] as bool? ?? false,
    notifyBeforeMinutes: (json['notifyBeforeMinutes'] as num?)?.toInt() ?? 20,
    notifyOnExamDay:
        (json['independentReminders'] == true ||
            json['notificationsEnabled'] == true) &&
        (json['notifyOnExamDay'] as bool? ?? true),
    eventReminders:
        json['eventReminders'] as bool? ??
        (json['notificationsEnabled'] == true),
    notifyExamBeforeMinutes:
        (json['notifyExamBeforeMinutes'] as num?)?.toInt() ?? 60,
    quietHoursEnabled: json['quietHoursEnabled'] as bool? ?? false,
    quietHoursStart: (json['quietHoursStart'] as num?)?.toInt() ?? 23,
    quietHoursEnd: (json['quietHoursEnd'] as num?)?.toInt() ?? 7,
    exactAlarmEnabled: json['exactAlarmEnabled'] as bool? ?? false,
    batteryOptimizationIgnored:
        json['batteryOptimizationIgnored'] as bool? ?? false,
    liveUpdatesEnabled: json['liveUpdatesEnabled'] as bool? ?? true,
    calendarExportEnabled: json['calendarExportEnabled'] as bool? ?? false,
    calendarSemesterId: json['calendarSemesterId'] as String?,
    calendarId: json['calendarId'] as String?,
    lastAutoSyncWeek: json['lastAutoSyncWeek'] as String?,
    hubItemOrder: _stringList(json['hubItemOrder'], const [
      'calendar',
      'campusLinks',
      'innovation',
      'shuttle',
      'contacts',
      'facilities',
    ]),
    hubHiddenItems: _stringList(json['hubHiddenItems'], const []),
    hubPinnedItems: _stringList(json['hubPinnedItems'], const []),
    autoCheckUpdates: json['autoCheckUpdates'] as bool? ?? true,
    pluginMarketConfig: json['pluginMarketConfig'] is String
        ? json['pluginMarketConfig'] as String
        : '{}',
    updateSource: switch (json['updateSource']) {
      'atomgit' => 'atomgit',
      'github' => 'github',
      _ => 'auto',
    },
    pluginFlags: json['pluginFlags'] is Map
        ? {
            for (final entry in (json['pluginFlags'] as Map).entries)
              if (entry.key is String && entry.value is bool)
                entry.key as String: entry.value as bool,
          }
        : const {},
  );
}
