/// 加密保险库：所有校园数据在磁盘上只以密文形式存在。
///
/// 写入策略（断电安全）：
///   1. 序列化明文 JSON → 加密；
///   2. 写入同目录下的 `vault.sbk.tmp` 并 flush；
///   3. 把现有 `vault.sbk` 轮转为 `vault.sbk.bak`；
///   4. 原子 rename `tmp` → `vault.sbk`。
///
/// 任何一步崩溃，磁盘上都还留有一份可解密的完整文件。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/campus_time.dart';
import '../school/school.dart';
import '../school/degree_courses.dart';
import '../school/swust_school.dart';
import 'crypto.dart';
import 'device_key_store.dart';
import 'models.dart';

/// 缺 `schedule` 字段时的兜底作息，取自当前学校档案。
///
/// `registerBuiltinSchools()` 幂等，重复调用无副作用；
/// 在这里调一次是因为反序列化可能在注册表初始化之前发生。
Schedule _defaultSchedule() {
  registerBuiltinSchools();
  return SchoolRegistry.instance.fallback.defaultSchedule;
}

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
    this.schedule = Schedule.swust,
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
    // 缺 schedule 字段时用学校档案里的默认作息。
    //
    // 这里是数据层，拿不到 AppState，所以直接问注册表要
    // 当前学校（默认西科）的作息——比写死 Schedule.swust 好，
    // 将来换学校时只有这一处需要跟着改档案即可。
    //
    // registerBuiltinSchools() 是幂等的，重复调用无副作用；
    // 在反序列化前调一次，避免「读数据时注册表还是空的」。
    schedule: json['schedule'] == null
        ? _defaultSchedule()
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

/// 保险库内的完整文档。
class VaultDocument {
  VaultDocument({
    this.schemaVersion = 2,
    this.lastSuccessfulSyncAt,
    this.profile = const StudentProfile(),
    this.pdfPlan,
    this.pdfPlanIssue,
    this.campus = const CampusAccount(),
    List<SourceAccount>? sources,
    List<Semester>? semesters,
    List<Course>? courses,
    List<CourseSession>? sessions,
    List<AdjustmentHistoryEntry>? adjustmentHistory,
    List<GradeRecord>? grades,
    List<ExamRecord>? exams,
    List<PlanCourse>? planCourses,
    List<PlanRequirement>? planRequirements,
    List<CalendarEvent>? calendarEvents,
    AppSettings? settings,
  }) : sources = sources ?? <SourceAccount>[],
       semesters = semesters ?? <Semester>[],
       courses = courses ?? <Course>[],
       sessions = sessions ?? <CourseSession>[],
       adjustmentHistory = adjustmentHistory ?? <AdjustmentHistoryEntry>[],
       grades = grades ?? <GradeRecord>[],
       exams = exams ?? <ExamRecord>[],
       planCourses = planCourses ?? <PlanCourse>[],
       planRequirements = planRequirements ?? <PlanRequirement>[],
       calendarEvents = calendarEvents ?? <CalendarEvent>[],
       settings = settings ?? const AppSettings();

  final int schemaVersion;
  DateTime? lastSuccessfulSyncAt;
  StudentProfile profile;
  DegreeCoursePlan? pdfPlan;
  String? pdfPlanIssue;

  /// 学校统一身份：一个手机号 + 一份会话，覆盖全部业务系统。
  CampusAccount campus;

  final List<SourceAccount> sources;
  final List<Semester> semesters;
  final List<Course> courses;
  final List<CourseSession> sessions;
  final List<AdjustmentHistoryEntry> adjustmentHistory;
  final List<GradeRecord> grades;
  final List<ExamRecord> exams;

  /// 培养方案里的全部课程（含未修的）。
  ///
  /// 与 [grades] 的区别：grades 只有已修完的、带成绩的课程；
  /// planCourses 是培养方案的全部课程，包括还没修的。
  final List<PlanCourse> planCourses;

  /// 学分要求节点（学年 / 必修 / 选修 等分组）。
  final List<PlanRequirement> planRequirements;

  /// 用户自建的日历事件（AI 或手动添加）。
  final List<CalendarEvent> calendarEvents;

  AppSettings settings;

  bool get isFirstRun =>
      sources.isEmpty && courses.isEmpty && semesters.isEmpty;

  /// 当期学期。
  Semester? get activeSemester {
    if (semesters.isEmpty) return null;
    final id = settings.activeSemesterId;
    for (final s in semesters) {
      if (s.id == id) return s;
    }
    // 没有指定则取最近开学的一个。
    final sorted = [...semesters]
      ..sort((a, b) => b.startDate.compareTo(a.startDate));
    return sorted.first;
  }

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'lastSuccessfulSyncAt': lastSuccessfulSyncAt?.toIso8601String(),
    'profile': profile.toJson(),
    if (pdfPlan != null) 'pdfPlan': pdfPlan!.toJson(),
    if (pdfPlanIssue != null) 'pdfPlanIssue': pdfPlanIssue,
    'campus': campus.toJson(),
    'sources': sources.map((e) => e.toJson()).toList(),
    'semesters': semesters.map((e) => e.toJson()).toList(),
    'courses': courses.map((e) => e.toJson()).toList(),
    'sessions': sessions.map((e) => e.toJson()).toList(),
    'adjustmentHistory': adjustmentHistory.map((e) => e.toJson()).toList(),
    'grades': grades.map((e) => e.toJson()).toList(),
    'exams': exams.map((e) => e.toJson()).toList(),
    'planCourses': planCourses.map((e) => e.toJson()).toList(),
    'planRequirements': planRequirements.map((e) => e.toJson()).toList(),
    'calendarEvents': calendarEvents.map((e) => e.toJson()).toList(),
    'settings': settings.toJson(),
  };

  factory VaultDocument.fromJson(Map<String, dynamic> json) {
    final doc = VaultDocument(
      lastSuccessfulSyncAt: DateTime.tryParse(
        json['lastSuccessfulSyncAt'] as String? ?? '',
      ),
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
      pdfPlan: json['pdfPlan'] is Map<String, dynamic>
          ? DegreeCoursePlan.fromJson(json['pdfPlan'] as Map<String, dynamic>)
          : null,
      pdfPlanIssue: json['pdfPlanIssue'] as String?,
      profile: json['profile'] == null
          ? const StudentProfile()
          : StudentProfile.fromJson(
              (json['profile'] as Map).cast<String, dynamic>(),
            ),
      campus: json['campus'] == null
          ? const CampusAccount()
          : CampusAccount.fromJson(
              (json['campus'] as Map).cast<String, dynamic>(),
            ),
      sources: _list(
        json['sources'],
      ).map((e) => SourceAccount.fromJson(e)).toList(),
      semesters: _list(
        json['semesters'],
      ).map((e) => Semester.fromJson(e)).toList(),
      courses: _list(json['courses']).map((e) => Course.fromJson(e)).toList(),
      sessions: _list(
        json['sessions'],
      ).map((e) => CourseSession.fromJson(e)).toList(),
      adjustmentHistory: _list(
        json['adjustmentHistory'],
      ).map((e) => AdjustmentHistoryEntry.fromJson(e)).toList(),
      grades: _list(
        json['grades'],
      ).map((e) => GradeRecord.fromJson(e)).toList(),
      exams: _list(json['exams']).map((e) => ExamRecord.fromJson(e)).toList(),
      planCourses: _list(
        json['planCourses'],
      ).map((e) => PlanCourse.fromJson(e)).toList(),
      planRequirements: _list(
        json['planRequirements'],
      ).map((e) => PlanRequirement.fromJson(e)).toList(),
      calendarEvents: _list(
        json['calendarEvents'],
      ).map((e) => CalendarEvent.fromJson(e)).toList(),
      settings: json['settings'] == null
          ? const AppSettings()
          : AppSettings.fromJson(
              (json['settings'] as Map).cast<String, dynamic>(),
            ),
    );

    // 只对旧格式推断一次。新格式显式保存 null，单项刷新不会推进整轮成功时间。
    if (!json.containsKey('lastSuccessfulSyncAt')) {
      final active = doc.sources.where((s) => s.enabled);
      if (active.isNotEmpty &&
          active.every(
            (s) => s.status == SyncStatus.success && s.lastSyncAt != null,
          )) {
        doc.lastSuccessfulSyncAt = active
            .map((s) => s.lastSyncAt!)
            .reduce((a, b) => a.isAfter(b) ? a : b);
      }
    }
    return doc;
  }

  static List<Map<String, dynamic>> _list(dynamic raw) {
    if (raw is! List) return const [];
    return raw.map((e) => (e as Map).cast<String, dynamic>()).toList();
  }

  /// 深拷贝（用于撤销/回滚）。
  VaultDocument clone() => VaultDocument.fromJson(
    jsonDecode(jsonEncode(toJson())) as Map<String, dynamic>,
  );

  /// 外部文件必须包含备份的基本结构，避免将任意 JSON 当作空文档。
  static VaultDocument parseBackup(String text) {
    final data = jsonDecode(text);
    if (data is! Map<String, dynamic> ||
        data['settings'] is! Map ||
        data['semesters'] is! List ||
        data['courses'] is! List ||
        data['sessions'] is! List) {
      throw const FormatException('缺少备份所需的课表或设置');
    }
    final version = data['schemaVersion'] ?? 1;
    if (version is! int || version < 1 || version > 2) {
      throw const FormatException('暂不支持此备份版本');
    }
    for (final key in const [
      'sources',
      'grades',
      'exams',
      'planCourses',
      'planRequirements',
      'calendarEvents',
    ]) {
      if (data.containsKey(key) && data[key] is! List) {
        throw const FormatException('备份中的记录格式有误');
      }
    }
    final doc = VaultDocument.fromJson(data);
    if (doc.settings.schedule.slots.isEmpty ||
        doc.semesters.any((s) => s.totalWeeks < 1)) {
      throw const FormatException('备份中的学期或作息无效');
    }
    return doc;
  }
}

/// 保险库状态。
enum VaultState { empty, locked, unlocked }

/// 打开保险库失败的原因。
enum OpenFailure {
  /// 本机系统密钥库里没有对应的设备密钥（换机、恢复出厂、卸载重装）。
  noDeviceKey('本机没有这把数据密钥'),

  /// 保险库文件不存在。
  missing('还没有本地数据'),

  /// 文件损坏，或者这份文件来自另一台设备（认证标签校验不过）。
  corrupted('文件损坏，或来自另一台设备'),

  unknown('打开失败');

  const OpenFailure(this.label);
  final String label;
}

class OpenResult {
  const OpenResult({required this.ok, this.failure, this.document});

  final bool ok;
  final OpenFailure? failure;
  final VaultDocument? document;

  static OpenResult success(VaultDocument doc) =>
      OpenResult(ok: true, document: doc);
  static OpenResult fail(OpenFailure f) => OpenResult(ok: false, failure: f);
}

/// 保险库服务。
///
/// 密钥来自 [DeviceKeyStore]（系统密钥库），因此**没有解锁密码**：
/// 应用启动即可读出数据；文件被拷到别的设备则读不出来。
class Vault {
  Vault({required this.directory, KeyStore? keyStore, CryptoService? crypto})
    : keyStore = keyStore ?? DeviceKeyStore(),
      _crypto = crypto ?? CryptoService();

  /// 存放保险库的目录（由外部注入，便于测试与多平台适配）。
  final Directory directory;

  /// 设备绑定密钥的来源。
  final KeyStore keyStore;

  final CryptoService _crypto;

  static const String fileName = 'vault.sbk';
  static const String backupName = 'vault.sbk.bak';
  static const String tmpName = 'vault.sbk.tmp';

  MasterKey? _key;
  VaultDocument? _document;
  VaultState _state = VaultState.empty;
  final StreamController<VaultState> _stateController =
      StreamController<VaultState>.broadcast();

  Stream<VaultState> get stateStream => _stateController.stream;
  VaultState get state => _state;
  VaultDocument? get document => _document;
  bool get isUnlocked => _state == VaultState.unlocked;
  CryptoService get crypto => _crypto;

  File get _file => File('${directory.path}${Platform.pathSeparator}$fileName');
  File get _backup =>
      File('${directory.path}${Platform.pathSeparator}$backupName');
  File get _tmp => File('${directory.path}${Platform.pathSeparator}$tmpName');

  /// 磁盘上是否已有保险库文件。
  ///
  /// 三种情况都返回 false：文件不存在、文件太短（写了一半）、读不了。
  /// 对调用方来说「没有可用的库」是同一个结论，所以不区分。
  ///
  /// 但读不了和不存在要分开记日志——前者是权限/IO 问题，用户会看到
  /// 「没有数据」而实际数据还在，排查时这两条线索差别很大。
  Future<bool> exists() async {
    try {
      if (await _file.exists()) {
        final len = await _file.length();
        return len > VaultFormat.headerFixedSize;
      }
      return false;
    } on FileSystemException catch (e) {
      debugPrint('[vault] 检查文件失败：${e.message} (${e.osError?.errorCode})');
      return false;
    } catch (e) {
      debugPrint('[vault] 检查文件失败：$e');
      return false;
    }
  }

  /// 初始化：准备目录，并尝试自动打开。
  ///
  /// 返回值只反映"能不能进去"，不会抛异常。
  Future<VaultState> init() async {
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    // 主文件不可用时，先试着从备份恢复，再决定是不是真的「没有数据」。
    //
    // 以前这里直接判 empty 去显示「创建本地数据」，用户会以为数据
    // 全丢了——实际 vault.sbk.bak 是完整的，只是主文件不在。而
    // 备份恢复写在 open() 里，这条路径根本走不到 open()。
    if (!await exists() && await _backup.exists()) {
      try {
        await _backup.copy(_file.path);
        debugPrint('[vault] 主文件缺失，已从备份恢复');
      } catch (e) {
        debugPrint('[vault] 从备份恢复失败：$e');
      }
    }

    if (!await exists()) {
      // 仍有残缺文件或无法恢复的备份时，提供恢复入口，避免直接创建新库。
      _state = await _file.exists() || await _backup.exists()
          ? VaultState.locked
          : VaultState.empty;
      _emit();
      return _state;
    }

    final result = await open();
    _state = result.ok ? VaultState.unlocked : VaultState.locked;
    _emit();
    return _state;
  }

  /// 首次创建保险库：生成设备密钥并写入空文档。
  Future<VaultDocument> create() async {
    if (_pendingImport != null) await _waitForImports();
    final raw = await keyStore.ensure();
    final key = _crypto.keyFromRaw(raw);
    final doc = VaultDocument();
    _key = key;
    _document = doc;
    await _persist();
    _state = VaultState.unlocked;
    _emit();
    return doc;
  }

  /// 自动打开保险库（无需口令）。
  Future<OpenResult> open() async {
    await _waitForImports();
    final pendingWrite = _pendingWrite;
    if (pendingWrite != null) await pendingWrite;
    if (!await exists()) {
      // 尝试从备份恢复。
      if (await _backup.exists()) {
        try {
          await _backup.copy(_file.path);
        } catch (_) {
          // 最佳努力：失败不阻塞主流程，忽略。
        }
      } else {
        return OpenResult.fail(
          await _file.exists() ? OpenFailure.corrupted : OpenFailure.missing,
        );
      }
    }

    final raw = await keyStore.read();
    if (raw == null) {
      return OpenResult.fail(OpenFailure.noDeviceKey);
    }

    Uint8List bytes;
    try {
      bytes = await _file.readAsBytes();
    } catch (_) {
      return OpenResult.fail(OpenFailure.corrupted);
    }

    SealedPayload payload;
    try {
      payload = VaultFormat.decode(bytes);
    } catch (_) {
      return OpenResult.fail(OpenFailure.corrupted);
    }

    final key = _crypto.keyFromRaw(
      raw,
      salt: payload.salt,
      params: payload.params,
    );

    try {
      final clear = await _crypto.unseal(payload, key);
      final json = jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
      debugPrint('[vault] 解密成功 明文=${clear.length}B 顶层键=${json.keys.join(",")}');
      final doc = VaultDocument.fromJson(json);
      debugPrint(
        '[vault] 反序列化 sources=${doc.sources.length} semesters=${doc.semesters.length} courses=${doc.courses.length} sessions=${doc.sessions.length} cookies=${doc.campus.cookies.length}',
      );
      _key = key;
      _document = doc;
      _state = VaultState.unlocked;
      _emit();
      return OpenResult.success(doc);
    } catch (e, st) {
      debugPrint('[vault] 打开失败: $e');
      debugPrint('[vault] $st');
      // AEAD 认证失败：要么文件被改，要么这个文件是用别的设备密钥加密的。
      key.wipe();
      return OpenResult.fail(OpenFailure.corrupted);
    }
  }

  /// 保存（需要已解锁）。
  Future<void> save() async {
    // 导入尚未落盘时先等待它结束，避免把未提交的新文档快照排进写入队列；
    // 若导入失败回滚，随后保存的才会是回滚后的原文档。
    if (_pendingImport != null) {
      await _waitForImports();
    }
    if (_key == null || _document == null) {
      throw StateError('保险库未解锁');
    }
    await _persist();
  }

  // 同一实例的所有写入共享一个临时文件，按提交顺序轮转备份。
  Future<void>? _pendingWrite;

  // 文档替换类操作（导入）串行执行；等待期间新到的导入会排在队尾。
  Future<void>? _pendingImport;

  Future<void> _waitForImports() async {
    while (_pendingImport != null) {
      final pending = _pendingImport!;
      try {
        await pending;
      } catch (_) {
        // 单个导入的失败由导入调用方自行处理。
      }
    }
  }

  Future<T> _serializeImport<T>(Future<T> Function() action) {
    final previous = _pendingImport;
    final done = Completer<void>();
    _pendingImport = done.future;
    Future<T> run() async {
      try {
        if (previous != null) {
          try {
            await previous;
          } catch (_) {
            // 前一个导入已经结束（无论成败），继续执行本次导入。
          }
        }
        return await action();
      } finally {
        done.complete();
        if (identical(_pendingImport, done.future)) _pendingImport = null;
      }
    }

    return run();
  }

  Future<void> _persist() {
    final key = _key;
    final doc = _document;
    if (key == null || doc == null) throw StateError('保险库未解锁');

    final plain = Uint8List.fromList(utf8.encode(jsonEncode(doc.toJson())));
    final previous = _pendingWrite;
    final write = _crypto.seal(plain, key).then((sealed) async {
      if (previous != null) await previous;
      await _writeBytes(VaultFormat.encode(sealed));
    });
    // 单次失败交给当前调用方，后续保存仍可继续。
    // 即使本次加密提前失败，也要等之前已提交的写入结束。
    _pendingWrite = Future.wait<void>([
      ?previous,
      write,
    ]).then<void>((_) {}, onError: (Object _) {});
    return write;
  }

  Future<void> _writeBytes(Uint8List bytes) async {
    // 1) 写临时文件并落盘
    final raf = await _tmp.open(mode: FileMode.writeOnly);
    try {
      await raf.writeFrom(bytes);
      await raf.flush();
    } finally {
      await raf.close();
    }

    // 2) 旧文件备份。
    //
    // 这里必须用 copy，不能用 rename——rename 之后主文件就没了，
    // 直到下面第 3 步把 tmp rename 过来为止，中间有个窗口期。
    // 进程在这个窗口里被杀（force-stop、低内存回收、系统重启），
    // 目录里就只剩 vault.sbk.bak，主文件凭空消失。
    //
    // 这不是理论风险：2026-12-12 真机上真的丢过一次。Win 上
    // rename 是原子的，但「先搬走旧文件、再搬入新文件」这个
    // 两段式操作整体不是原子的，copy 才能让主文件全程存在。
    if (await _file.exists()) {
      try {
        if (await _backup.exists()) {
          await _backup.delete();
        }
        await _file.copy(_backup.path);
      } catch (_) {
        // 最佳努力：失败不阻塞主流程，忽略。
      }
    }

    // 3) 原子替换
    try {
      await _tmp.rename(_file.path);
    } catch (_) {
      await _tmp.copy(_file.path);
      try {
        await _tmp.delete();
      } catch (_) {
        // 最佳努力：失败不阻塞主流程，忽略。
      }
    }
  }

  /// 导出**明文**备份（便于用户自己保管，或在本机重装后恢复）。
  ///
  /// 注意：明文备份脱离本机也能读，是否导出由用户决定。
  /// 明文 JSON 文本（未解锁时为 null）。
  ///
  /// 只负责「生成内容」，落到哪个路径由调用方决定——Android 上写
  /// 应用私有目录用户是拿不到的，必须走 SAF（见设置页）。
  String? exportPlaintextText() {
    final doc = _document;
    if (doc == null) return null;
    return const JsonEncoder.withIndent('  ').convert(doc.toJson());
  }

  Future<bool> exportPlaintext(String targetPath) async {
    final text = exportPlaintextText();
    if (text == null) return false;
    try {
      await File(targetPath).writeAsString(text, flush: true);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 导入明文备份（覆盖当前数据）。
  ///
  /// 导入后会用**本机设备密钥**重新加密，因此这份数据从此绑定到本机。
  Future<bool> importPlaintext(String sourcePath) async {
    try {
      return await importPlaintextText(await File(sourcePath).readAsString());
    } catch (_) {
      return false;
    }
  }

  /// 从明文 JSON 文本导入（覆盖当前数据）。
  ///
  /// 走这条路径的是「用户从系统文件选择器挑了一个备份」——Android 上
  /// 那是个 content:// URI，拿不到真实路径，只能先读成字符串。
  Future<bool> importPlaintextText(String text) {
    return _serializeImport(() async {
      VaultDocument? original;
      VaultDocument? incoming;
      try {
        incoming = VaultDocument.parseBackup(text);
        // Device-specific calendar integration requires fresh consent on restore.
        incoming.settings = incoming.settings.copyWith(
          calendarExportEnabled: false,
        );
        if (_key == null) {
          final raw = await keyStore.ensure();
          _key = _crypto.keyFromRaw(raw);
        }
        // 等密钥准备完再取回滚基准，避免异步等待期间文档已切换时
        // 把旧文档写回当前保险库。
        original = _document;
        _document = incoming;
        await _persist();
        if (!identical(_document, incoming)) return false;
        _state = VaultState.unlocked;
        _emit();
        return true;
      } catch (_) {
        if (incoming != null && identical(_document, incoming)) {
          _document = original;
        }
        return false;
      }
    });
  }

  Future<Uint8List?> exportMigrationBytes(String password) async {
    if (password.length < 12) {
      throw ArgumentError('迁移口令至少需要 12 个字符');
    }
    final doc = _document;
    if (doc == null) return null;
    final portable = VaultDocument.fromJson(doc.toJson());
    portable.campus = const CampusAccount();
    portable.settings = portable.settings.copyWith(
      calendarExportEnabled: false,
      clearCalendarIntegration: true,
    );
    final key = await _crypto.deriveKey(
      password,
      params: CryptoParams.password,
    );
    try {
      final payload = await _crypto.sealString(
        jsonEncode(portable.toJson()),
        key,
      );
      return VaultFormat.encode(payload);
    } finally {
      key.wipe();
    }
  }

  Future<VaultDocument?> previewMigrationBytes(
    Uint8List bytes,
    String password,
  ) async {
    if (password.length < 12) return null;
    try {
      final payload = VaultFormat.decode(bytes);
      if (payload.params.kdf != KdfAlgorithm.pbkdf2Sha256 ||
          payload.params.iterations < CryptoParams.password.iterations ||
          payload.params.iterations > 1000000 ||
          payload.salt.length < 16 ||
          payload.nonce.length != 12 ||
          payload.mac.length != 16) {
        return null;
      }
      final key = await _crypto.deriveKey(
        password,
        salt: payload.salt,
        params: payload.params,
      );
      try {
        final clear = await _crypto.unseal(payload, key);
        final text = utf8.decode(clear);
        final incoming = VaultDocument.parseBackup(text);
        if (incoming.campus.hasSession || incoming.campus.hasPhone) return null;
        return incoming;
      } finally {
        key.wipe();
      }
    } catch (_) {
      return null;
    }
  }

  Future<bool> importMigrationBytes(Uint8List bytes, String password) async {
    final incoming = await previewMigrationBytes(bytes, password);
    if (incoming == null) return false;
    return _serializeImport(() async {
      VaultDocument? original;
      try {
        original = _document;
        // Keep the destination device's own authenticated session. Credentials
        // are deliberately excluded from migration packages.
        incoming.campus = original?.campus ?? const CampusAccount();
        incoming.settings = incoming.settings.copyWith(
          calendarExportEnabled: false,
          clearCalendarIntegration: true,
        );
        _document = incoming;
        await _persist();
        if (!identical(_document, incoming)) return false;
        _state = VaultState.unlocked;
        _emit();
        return true;
      } catch (_) {
        if (identical(_document, incoming)) _document = original;
        return false;
      }
    });
  }

  /// 导出加密文件（只在本机可解）。
  Future<bool> exportSealed(String targetPath) async {
    try {
      await _waitForImports();
      final pendingWrite = _pendingWrite;
      if (pendingWrite != null) await pendingWrite;
      if (!await exists()) return false;
      await _file.copy(targetPath);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 彻底删除保险库与设备密钥（危险操作，调用方需二次确认）。
  Future<void> destroy() async {
    if (_pendingImport != null) await _waitForImports();
    lock();
    final pendingWrite = _pendingWrite;
    if (pendingWrite != null) await pendingWrite;
    for (final f in [_file, _backup, _tmp]) {
      try {
        if (await f.exists()) await f.delete();
      } catch (_) {
        // 最佳努力：失败不阻塞主流程，忽略。
      }
    }
    await keyStore.delete();
    _state = VaultState.empty;
    _emit();
  }

  /// 清掉内存中的密钥与明文。
  ///
  /// **不用于「自动锁定」**（那个机制已删除，因为它锁了会立刻自动解开）。
  /// 保留它是因为两条真实路径需要：
  ///
  ///   1. [destroy]：销毁数据前先抹掉内存
  ///   2. [dispose]：进程退出时减少密钥在内存里的驻留时间
  void lock() {
    _key?.wipe();
    _key = null;
    _document = null;
    _state = VaultState.locked;
    _emit();
  }

  void _emit() {
    if (!_stateController.isClosed) {
      _stateController.add(_state);
    }
  }

  void dispose() {
    _key?.wipe();
    _stateController.close();
  }
}
