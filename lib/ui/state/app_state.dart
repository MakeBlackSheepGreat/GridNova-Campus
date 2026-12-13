/// 全局应用状态。
///
/// 只做三件事：持有保险库、暴露聚合后的只读视图、把用户操作翻译成仓库调用。
/// UI 不允许直接改 [VaultDocument]，所有写操作都经过这里再落盘。
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/campus_time.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../mcp/calendar_mcp_server.dart';
import '../../mcp/mcp_host.dart';
import '../../school/degree_courses.dart';
import '../../school/school.dart';
import '../../school/swust_school.dart';
import '../../auth/unified_auth.dart';
import '../../debug/debug_recorder.dart';
import '../../data/vault.dart';
import '../theme.dart';
import '../../fetch/adapter.dart';
import '../../fetch/registry.dart';
import '../../net/session.dart';
import '../../sync/sync_engine.dart';
import '../../sync/reminder_service.dart';
import '../../sync/calendar_sync.dart';
import '../../data/schedule_resolver.dart';
import '../../platform/platform_bridge.dart';
import '../../sync/widget_snapshot.dart';
import 'browsing_state.dart';
import 'domain_ui_state.dart';

export 'browsing_state.dart';

class AppState extends ChangeNotifier {
  final ScheduleUiState _scheduleUi = ScheduleUiState();
  final SyncUiState _syncUi = SyncUiState();
  final ReminderUiState _reminderUi = ReminderUiState();
  final CalendarUiState _calendarUi = CalendarUiState();
  final AccountUiState _accountUi = AccountUiState();
  final AppearanceUiState _appearanceUi = AppearanceUiState();

  BrowsingState get browsing => _scheduleUi.browsing;
  set browsing(BrowsingState value) => _scheduleUi.browsing = value;
  bool get _busy => _syncUi.busy;
  set _busy(bool value) => _syncUi.busy = value;
  String? get _statusMessage => _accountUi.statusMessage;
  set _statusMessage(String? value) => _accountUi.statusMessage = value;
  int get _selectedWeek => _scheduleUi.selectedWeek;
  set _selectedWeek(int value) => _scheduleUi.selectedWeek = value;
  SyncOutcome? get _lastSync => _syncUi.lastSync;
  set _lastSync(SyncOutcome? value) => _syncUi.lastSync = value;
  SyncProgress? get _syncProgress => _syncUi.progress;
  set _syncProgress(SyncProgress? value) => _syncUi.progress = value;
  ReminderScheduleStatus get reminderScheduleStatus =>
      _reminderUi.scheduleStatus;
  set reminderScheduleStatus(ReminderScheduleStatus value) =>
      _reminderUi.scheduleStatus = value;
  String? get calendarWarning => _calendarUi.warning;
  set calendarWarning(String? value) => _calendarUi.warning = value;
  bool get _immersive => _appearanceUi.immersive;
  set _immersive(bool value) => _appearanceUi.immersive = value;

  Timer? _startupTimer;
  Timer? _widgetUpdateTimer;

  void refreshHomeWidgets() {
    _widgetUpdateTimer?.cancel();
    _widgetUpdateTimer = Timer(const Duration(milliseconds: 350), () {
      final repo = _repository;
      unawaited(
        PlatformBridge.updateWidgets(
          repo == null
              ? WidgetSnapshot.cleared
              : WidgetSnapshot.fromRepository(repo).encode(),
        ),
      );
    });
  }

  void selectGradesSegment(int index) {
    if (index == browsing.segment) return;
    browsing.segment = index;
    notifyListeners();
  }

  AppState({Vault? vault, CalendarSync? calendarSync})
    : _vault = vault,
      _calendarSync = calendarSync ?? CalendarSync();
  final CalendarSync _calendarSync;
  Future<int> exportCalendar({required bool enabled}) async {
    final repo = _repository;
    if (repo == null) return -2;
    final id = repo.activeSemester?.id;
    final result = enabled
        ? await _calendarSync.export(repo, id)
        : (await _calendarSync.clear() ? 1 : -1);
    if (!identical(repo.document, _repository?.document)) return -2;
    if (result > 0 || !enabled) {
      final previous = repo.document.settings;
      repo.document.settings = previous.copyWith(
        calendarExportEnabled: enabled,
        calendarSemesterId: id,
      );
      try {
        await _vault?.save();
        calendarWarning = null;
      } catch (_) {
        repo.document.settings = previous;
        calendarWarning = '系统日历已更改，保存偏好失败，请重试';
        notifyListeners();
        return -3;
      }
      notifyListeners();
    }
    return result;
  }

  Future<void> _refreshCalendar() async {
    final repo = _repository;
    if (repo == null ||
        !repo.document.settings.calendarExportEnabled ||
        repo.document.settings.calendarSemesterId == null) {
      return;
    }
    final n = await _calendarSync.export(
      repo,
      repo.document.settings.calendarSemesterId,
      allowEmpty: true,
    );
    if (!identical(repo.document, _repository?.document)) return;
    calendarWarning = n < 0 ? (n == -1 ? '日历权限已失效，请重新授权' : '日历更新失败，请重试') : null;
  }

  Vault? _vault;
  Vault? get vault => _vault;

  VaultState _vaultState = VaultState.empty;
  VaultState get vaultState => _vaultState;

  Repository? _repository;
  Repository? get repository => _repository;

  /// 当前学校档案。
  ///
  /// 作息、校历、节假日、学分规则、常用入口都从这里取——页面不再直接
  /// 引用 `swustCalendar` / `swustHolidays` 这些常量。换学校时只需在
  /// [SchoolRegistry] 里换一个实现，页面一行不用动。
  SchoolProfile get school => SchoolRegistry.instance.fallback;

  /// 全部课程（含自定义）。
  ///
  /// 导出和统计要用；页面层一般不直接读它，走 sessionsAt / courseOf。
  List<Course> get courses => _repository?.document.courses ?? const [];

  /// 全部时段。
  List<CourseSession> get sessions =>
      _repository?.document.sessions ?? const [];

  bool get busy => _busy;

  /// 最近一次操作的状态文案，供界面提示。
  String? get statusMessage => _statusMessage;

  int get selectedWeek => _selectedWeek;

  bool _initialized = false;
  bool get initialized => _initialized;

  /// 同步进度。
  SyncOutcome? get lastSync => _lastSync;
  SyncProgress? get syncProgress => _syncProgress;

  Directory? _dataDir;
  Directory? get dataDir => _dataDir;

  // ───────────────────────────────────────────────────────────
  // 生命周期
  // ───────────────────────────────────────────────────────────

  Future<void> init() async {
    registerBuiltinSchools();
    registerBuiltinAdapters();
    // 学位课名单是静态数据，读一次全局可用。没有内置文件时退化成空
    // 目录，成绩页也就不标「学位课」——不猜。
    await DegreeCourseCatalog.load();
    if (_vault == null) {
      _dataDir = await _resolveDir();
      _vault = Vault(directory: _dataDir!);
    }
    _vaultState = await _vault!.init();
    _vaultState = _vault!.state;

    // 关键：保险库能自动打开时，必须在这里把文档接进状态层，
    // 否则界面会读到全空的数据（有数据但 UI 显示"没有登录"）。
    if (_vaultState == VaultState.unlocked && _vault!.document != null) {
      _repository = Repository(_vault!.document!);
      final cleaned = _ensureDefaults();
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

    _initialized = true;
    notifyListeners();

    // 每周首次启动做一次静默轻量同步。
    //
    // 延后 3 秒而不是首帧后立刻跑：
    //   1. 不阻塞首屏渲染与用户操作
    //   2. 避免和测试里临时目录的创建/清理竞争
    // 失败静默——用户没有主动触发，不该弹错误。
    _startupTimer = Timer(const Duration(seconds: 3), () {
      if (!_initialized) return;
      // 启动就重排提醒：系统重启会清空所有 alarm，
      // 每次启动重排一遍最省心。
      rescheduleReminders();
      _maybeAutoSync();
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
      reminderScheduleStatus = await PlatformBridge.reminderStatus();
      notifyListeners();
      debugPrint('[reminders] 已排 $n 条');
      return n;
    } catch (e) {
      debugPrint('[reminders] 排程失败: $e');
      reminderScheduleStatus = ReminderScheduleStatus.unavailable;
      notifyListeners();
      return 0;
    }
  }

  Future<ReminderScheduleStatus> refreshReminderStatus() async {
    reminderScheduleStatus = await PlatformBridge.reminderStatus();
    notifyListeners();
    return reminderScheduleStatus;
  }

  /// 每周首次启动的静默轻量同步。
  ///
  /// 只在「这一周还没自动同步过」时跑一次，避免频繁请求学校服务器。
  /// 失败静默——用户没有主动触发，不该弹错误。
  Future<void> _maybeAutoSync() async {
    final repo = _repository;
    if (repo == null) return;
    if (!isAuthenticated) return; // 没登录就不必尝试
    if (busy || _syncProgress != null) return;

    final now = DateTime.now();
    final sem = repo.semesterOf(now);
    if (sem == null) return;

    final marker = '${sem.id}:${sem.weekOf(now)}';
    if (repo.document.settings.lastAutoSyncWeek == marker) {
      // 这一周已经同步过
      return;
    }

    // 先记录标记再同步：即使同步失败，也不要在这一周反复重试，
    // 否则每次启动都打一轮请求，反而增加服务器压力。
    repo.document.settings = repo.document.settings.copyWith(
      lastAutoSyncWeek: marker,
    );
    try {
      await _vault?.save();
      if (!identical(repo, _repository)) return;
      await sync(full: false); // 轻量：只刷当前学期
    } catch (e) {
      debugPrint('[auto-sync] 静默同步失败: $e');
    }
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
      _seedDefaultSources();
      await v.save();
      _selectedWeek = currentWeek;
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
    browsing.semesterId = semester?.id;
    _vault?.lock();
    _vaultState = VaultState.locked;
    _repository = null;
    _lastSync = null;
    _statusMessage = null;
    notifyListeners();
  }

  /// 首次创建时预置四套教务系统，减少配置负担（默认全部关闭，等用户登录后再启用）。
  void _seedDefaultSources() {
    final repo = _repository;
    if (repo == null) return;
    if (repo.document.sources.isNotEmpty) return;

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

    for (final kind in SourceKind.values) {
      // 新教务（课表/成绩/考试）与实验教务（实验课表）默认打开，
      // 老教务只作补充，默认关闭。
      final on = kind == SourceKind.jwglxt || kind == SourceKind.aexp;
      repo.upsertSource(defaultAccountFor(kind).copyWith(enabled: on));
    }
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
    for (final kind in SourceKind.values) {
      if (repo.document.sources.every((s) => s.kind != kind)) {
        repo.upsertSource(defaultAccountFor(kind).copyWith(enabled: false));
      }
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

    // 一次性清理历史遗留：老教务（matrix）早期也尝试过提供课表，
    // 但那是通用表格解析器猜出来的，会把菜单、统计表误当成课程。
    // 实验教务（aexp）不同——实验课只存在于它那里，必须保留。
    const timetableOnlyKinds = {'jwglxt', 'aexp'};
    final staleSourceIds = repo.document.sources
        .where((s) => !timetableOnlyKinds.contains(s.kind.name))
        .map((s) => s.id)
        .toSet();
    if (staleSourceIds.isNotEmpty) {
      final removedSessions = repo.document.sessions
          .where((s) => staleSourceIds.contains(s.provenance?.sourceId))
          .length;
      if (removedSessions > 0) {
        repo.document.sessions.removeWhere(
          (s) => staleSourceIds.contains(s.provenance?.sourceId),
        );
        repo.document.courses.removeWhere(
          (c) => staleSourceIds.contains(c.provenance?.sourceId),
        );
        repo.invalidateIndex();
        return true;
      }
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
    notifyListeners();
  }

  // ───────────────────────────────────────────────────────────
  // 视图数据
  // ───────────────────────────────────────────────────────────

  Semester? get semester => _repository?.activeSemester;

  /// 当前作息。
  ///
  /// 兜底值取学校档案的默认作息，不再硬编码 `Schedule.swust`——
  /// 否则换学校时这条兜底会悄悄把作息拉回西科的时间表。
  Schedule get schedule => _repository?.schedule ?? school.defaultSchedule;

  int get currentWeek => _repository?.currentWeek() ?? 1;

  int get totalWeeks => semester?.totalWeeks ?? 20;

  bool get showWeekend => _repository?.document.settings.showWeekend ?? true;
  List<AdjustmentHistoryEntry> adjustmentHistoryFor(CourseSession session) {
    final repo = _repository;
    if (repo == null) return const [];
    final source =
        parseAdjustment(session.adjustedFrom)?.source ?? session.slotKey;
    return repo.document.adjustmentHistory
        .where(
          (entry) =>
              entry.semesterId == session.semesterId &&
              entry.sourceSlotKey == source,
        )
        .toList()
      ..sort((a, b) => b.changedAt.compareTo(a.changedAt));
  }

  bool isSessionInProgress(CourseSession session, {DateTime? now}) {
    final repo = repository;
    if (repo == null) return false;
    final at = now ?? DateTime.now();
    final semester = repo.semesterOf(at);
    if (semester == null ||
        semester.id != session.semesterId ||
        session.weekday != at.weekday ||
        !session.inWeek(semester.weekOf(at))) {
      return false;
    }
    final start = repo.startOfSession(at, session);
    if (start == null) return false;
    final endSlot = schedule.slotAt(session.endSlot);
    final endTime = endSlot.endTime;
    final end = DateTime(
      at.year,
      at.month,
      at.day,
      endTime.hour,
      endTime.minute,
    );
    return !at.isBefore(start) && at.isBefore(end);
  }

  String get timetableViewMode =>
      _repository?.document.settings.timetableViewMode ?? 'comfortable';
  int get selectedTimetableDay => _scheduleUi.selectedDay;
  void selectTimetableDay(int day) {
    if (day < 1 || day > 7 || day == _scheduleUi.selectedDay) return;
    _scheduleUi.selectedDay = day;
    notifyListeners();
  }

  bool get smartWeekend => _repository?.document.settings.smartWeekend ?? false;

  bool get showWeekendInGrid {
    final repo = repository;
    final sem = semester;
    if (repo == null || sem == null || !smartWeekend) return showWeekend;
    for (final day in [6, 7]) {
      if (repo
          .effectiveSessions(sem.id)
          .any(
            (session) => session.weekday == day && session.inWeek(selectedWeek),
          )) {
        return true;
      }
      final date = sem.dateOf(selectedWeek, day);
      if (repo.document.exams.any((exam) {
        final examDate = exam.examDate;
        return examDate != null &&
            examDate.year == date.year &&
            examDate.month == date.month &&
            examDate.day == date.day;
      })) {
        return true;
      }
      if (repo.document.calendarEvents.any((event) {
        return event.startAt.year == date.year &&
            event.startAt.month == date.month &&
            event.startAt.day == date.day;
      })) {
        return true;
      }
    }
    return false;
  }

  String displayCourseName(Course course) =>
      _repository?.document.settings.courseAliases[course.id]
              ?.trim()
              .isNotEmpty ==
          true
      ? _repository!.document.settings.courseAliases[course.id]!.trim()
      : course.name;

  Future<void> setCourseAlias(Course course, String? alias) async {
    final repo = _repository;
    if (repo == null) return;
    final aliases = Map<String, String>.from(
      repo.document.settings.courseAliases,
    );
    final value = alias?.trim() ?? '';
    if (value.isEmpty || value == course.name.trim()) {
      aliases.remove(course.id);
    } else {
      aliases[course.id] = value;
    }
    repo.document.settings = repo.document.settings.copyWith(
      courseAliases: aliases,
    );
    await _vault?.save();
    notifyListeners();
  }

  String get themeMode => _repository?.document.settings.themeMode ?? 'light';

  /// 切换明暗模式（light / dark / system）。
  Future<void> setThemeMode(String mode) async {
    await updateAppearance(themeMode: mode);
  }

  /// 全局字号缩放。
  double get fontScale => _repository?.document.settings.fontScale ?? 1.0;

  /// 课表课程名字号。
  double get courseFontSize =>
      _repository?.document.settings.courseFontSize ?? 11.0;

  /// 课表地点字号。
  double get locationFontSize =>
      _repository?.document.settings.locationFontSize ?? 9.5;

  /// 是否在格子里显示地点。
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

  /// 开关是否允许通过点课表空白处进入沉浸。
  /// 当前设置。没有库时给一份默认值，界面不用到处判空。
  AppSettings get settings =>
      _repository?.document.settings ?? const AppSettings();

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
          notifyListeners();
          await _vault?.save();
          await rescheduleReminders();
        },
      ),
    );
  }

  Future<void> stopMcp() async {
    await McpHost.instance.stop();
    notifyListeners();
  }

  /// AI 解析引擎名字（`rules` / `needle`）。
  String get aiEngine => _repository?.document.settings.aiEngine ?? 'rules';

  /// 选中的本地模型 id。空串表示用默认（FunctionGemma）。
  String get aiModelId => _repository?.document.settings.aiModel ?? '';

  /// 长按 AI 球是否直接开始语音输入。
  /// 本地调课记录的来源标识。
  ///
  /// 同步时 `applyBundle` 会按 sourceId 清掉旧课表再重建，用这个
  /// 假 sourceId 打标，调课记录就不会被同步冲掉。
  static const localAdjustSource = 'local-adjust';

  /// 调课：把某一次课调整到别的时间 / 地点。
  ///
  /// 教务临时调课（「本周三第 3-4 节改到周五第 5-6 节」）常常只发在
  /// 班级群里，教务系统查不到。群反馈 #22 要的就是让用户自己记下来。
  ///
  /// ## 为什么不去改原记录
  ///
  /// 同步时 `Repository.applyBundle` 会先把该数据源的 sessions 整体
  /// `removeWhere` 掉再重建，本地对原记录的 weeks 改动一定会被抓取
  /// 结果覆盖回去——用户调完课，下次同步就白调了。
  ///
  /// 所以这里只**新增**一条带 `adjustedFrom` 的本地记录，原记录原样
  /// 不动；显示时由 [sessionsAtWeek] 把原记录被顶掉的那一周过滤掉。
  /// 同步重建原记录也没关系，过滤是每次渲染现算的。
  ///
  /// [onlyThisWeek] 为 true 时只影响 [week] 这一周，为 false 时该周
  /// 及之后都按新时间。
  Future<void> adjustSession({
    required CourseSession session,
    required int week,
    required bool onlyThisWeek,
    required int weekday,
    required int startSlot,
    required int endSlot,
    int? repeatThroughWeek,
    String? location,
  }) async {
    final repo = _repository;
    final sem = semester;
    if (repo == null || sem == null) return;
    final doc = repo.document;

    // 键里用 slotKey（不含 weeks），同步重建后仍能对上。
    final source =
        parseAdjustment(session.adjustedFrom)?.source ?? session.slotKey;
    final rangeKey = onlyThisWeek
        ? '$week'
        : repeatThroughWeek == null
        ? '$week+'
        : '$week-$repeatThroughWeek';
    final key = '$source#$rangeKey';
    final originals = repo
        .sessionsOf(sem.id)
        .where((s) => s.adjustedFrom == null && s.slotKey == source);
    if (repeatThroughWeek != null &&
        (repeatThroughWeek < week || repeatThroughWeek > sem.totalWeeks)) {
      return;
    }
    final weeks = <int>{
      for (
        var w = week;
        w <= (repeatThroughWeek ?? (onlyThisWeek ? week : sem.totalWeeks));
        w++
      )
        if (repeatThroughWeek != null || originals.any((s) => s.inWeek(w))) w,
    };
    if (weeks.isEmpty) return;

    final previousSessions = List<CourseSession>.of(doc.sessions);
    final previousHistory = List<AdjustmentHistoryEntry>.of(
      doc.adjustmentHistory,
    );
    final replacedAdjustments = doc.sessions.where((item) {
      if (item.semesterId != sem.id || item.adjustedFrom == null) return false;
      final existing = parseAdjustment(item.adjustedFrom);
      return existing?.source == source &&
          existing?.week == week &&
          (item.adjustedFrom == key ||
              (!onlyThisWeek && existing?.recurring == true));
    }).toList();
    if (replacedAdjustments.isNotEmpty) {
      doc.adjustmentHistory.add(
        AdjustmentHistoryEntry(
          id: 'ah-${DateTime.now().microsecondsSinceEpoch}',
          semesterId: sem.id,
          sourceSlotKey: source,
          startWeek: week,
          previousAdjustments: replacedAdjustments,
          changedAt: DateTime.now(),
        ),
      );
      if (doc.adjustmentHistory.length > 100) {
        doc.adjustmentHistory.removeAt(0);
      }
    }
    // 同一格同一周重复调课时，先清掉旧的那条，避免叠成一堆。
    doc.sessions.removeWhere((x) {
      if (x.semesterId != sem.id || x.adjustedFrom == null) return false;
      final existing = parseAdjustment(x.adjustedFrom);
      return x.adjustedFrom == key ||
          (!onlyThisWeek &&
              existing?.source == source &&
              existing?.week == week &&
              existing?.recurring == true);
    });

    doc.sessions.add(
      CourseSession(
        // id 由 key 派生，重复调课不会产生多条。
        id: 'adj-${key.hashCode}',
        courseId: session.courseId,
        semesterId: session.semesterId,
        weekday: weekday,
        startSlot: startSlot,
        endSlot: endSlot,
        weeks: weeks,
        location: location ?? session.location,
        teacher: session.teacher,
        topic: session.topic,
        provenance: Provenance(
          sourceId: localAdjustSource,
          fetchedAt: DateTime.now(),
        ),
        adjustedFrom: key,
      ),
    );

    repo.invalidateIndex();
    try {
      await _vault?.save();
    } catch (_) {
      doc.sessions
        ..clear()
        ..addAll(previousSessions);
      doc.adjustmentHistory
        ..clear()
        ..addAll(previousHistory);
      repo.invalidateIndex();
      _repository = Repository(doc);
      notifyListeners();
      return;
    }
    await rescheduleReminders();
    await _refreshCalendar();
    notifyListeners();
  }

  /// 调课记录的原时间，用于在详情里说明「这节是从哪调来的」。
  ///
  /// 返回 (原星期, 原始节, 原结束节, 起始周, 是否该周及之后)。
  /// 不是调课记录或格式对不上时返回 null。
  (int, int, int, int, bool)? originOfAdjusted(CourseSession session) {
    final af = session.adjustedFrom;
    if (af == null) return null;
    final parsed = parseAdjustment(af);
    if (parsed == null) return null;
    final slotKey = parsed.source;
    final from = parsed.week;
    final open = parsed.recurring;
    // slotKey 形如 `courseId|weekday|startSlot|endSlot`。
    // courseId 本身可能含 `|`，所以从右往左切三段。
    final parts = slotKey.split('|');
    if (parts.length < 4) return null;
    final tail = parts.sublist(parts.length - 3);
    final weekday = int.tryParse(tail[0]);
    final startSlot = int.tryParse(tail[1]);
    final endSlot = int.tryParse(tail[2]);
    if (weekday == null || startSlot == null || endSlot == null) return null;
    return (weekday, startSlot, endSlot, from, open);
  }

  /// 撤销某条调课记录。
  Future<void> removeAdjustment(CourseSession adjusted) async {
    final repo = _repository;
    if (repo == null) return;
    final key = adjusted.adjustedFrom;
    if (key == null) return;
    final previousSessions = List<CourseSession>.of(repo.document.sessions);
    repo.document.sessions.removeWhere(
      (x) => x.semesterId == adjusted.semesterId && x.adjustedFrom == key,
    );
    repo.invalidateIndex();
    try {
      await _vault?.save();
    } catch (_) {
      repo.document.sessions
        ..clear()
        ..addAll(previousSessions);
      repo.invalidateIndex();
      _repository = Repository(repo.document);
      notifyListeners();
      return;
    }
    await rescheduleReminders();
    await _refreshCalendar();
    notifyListeners();
  }

  Future<bool> restoreAdjustmentHistory(String historyId) async {
    final repo = _repository;
    if (repo == null) return false;
    final doc = repo.document;
    final index = doc.adjustmentHistory.indexWhere(
      (entry) => entry.id == historyId,
    );
    if (index < 0) return false;
    final entry = doc.adjustmentHistory[index];
    final previousSessions = List<CourseSession>.of(doc.sessions);
    final previousHistory = List<AdjustmentHistoryEntry>.of(
      doc.adjustmentHistory,
    );
    doc.sessions.removeWhere((item) {
      if (item.semesterId != entry.semesterId || item.adjustedFrom == null) {
        return false;
      }
      final rule = parseAdjustment(item.adjustedFrom);
      return rule?.source == entry.sourceSlotKey &&
          rule?.week == entry.startWeek;
    });
    doc.sessions.addAll(entry.previousAdjustments);
    doc.adjustmentHistory.removeAt(index);
    repo.invalidateIndex();
    try {
      await _vault?.save();
    } catch (_) {
      doc.sessions
        ..clear()
        ..addAll(previousSessions);
      doc.adjustmentHistory
        ..clear()
        ..addAll(previousHistory);
      repo.invalidateIndex();
      _repository = Repository(doc);
      notifyListeners();
      return false;
    }
    await rescheduleReminders();
    await _refreshCalendar();
    notifyListeners();
    return true;
  }

  /// 数据被外部改过之后，让界面重建一次。
  ///
  /// 调试页注入演示数据时会用到——它直接往 document 里塞记录，
  /// 绕过了 AppState 的正常写入路径，所以得手动通知一次。
  void refreshUi() => notifyListeners();

  /// 底栏是否显示 AI 悬浮球。默认关闭。
  bool get showAiOrb => _repository?.document.settings.showAiOrb ?? false;

  bool get longPressVoice =>
      _repository?.document.settings.longPressVoice ?? true;

  bool get immersiveOnTap =>
      _repository?.document.settings.immersiveOnTap ?? false;

  /// 切换沉浸模式。
  void toggleImmersive() {
    if (!_immersive) {
      // 进沉浸前先确认开关打开——否则点空白处不该有任何反应。
      if (!immersiveOnTap) return;
    }
    _immersive = !_immersive;
    notifyListeners();
  }

  /// 强制退出沉浸（切页、返回等场景用）。
  void exitImmersive() {
    if (!_immersive) return;
    _immersive = false;
    notifyListeners();
  }

  /// 统一更新交互/通知类设置。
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
  }) async {
    final repo = _repository;
    if (repo == null) return;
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
      aiEngine: aiEngine,
      aiModel: aiModel,
      mcpPort: mcpPort,
      mcpAllowLan: mcpAllowLan,
      longPressVoice: longPressVoice,
      showAiOrb: showAiOrb,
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
    globalAnimationSpeed = repo.document.settings.animationSpeed;
    globalHapticIntensity = repo.document.settings.hapticIntensity;
    pageTransition = repo.document.settings.pageTransition;
    showScrollIndicator = repo.document.settings.showScrollIndicator;
    bounceEffect = repo.document.settings.bounceEffect;
    try {
      await _vault?.save();
    } catch (_) {
      repo.document.settings = previousSettings;
      globalAnimationSpeed = previousSettings.animationSpeed;
      globalHapticIntensity = previousSettings.hapticIntensity;
      pageTransition = previousSettings.pageTransition;
      showScrollIndicator = previousSettings.showScrollIndicator;
      bounceEffect = previousSettings.bounceEffect;
      notifyListeners();
      return;
    }
    notifyListeners();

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
    if (touchedNotification) {
      await rescheduleReminders();
    }
  }

  /// 强制重算主题并重建整棵树。
  ///
  /// `AppTheme` 的颜色是静态字段，只有 `main.dart` 的 `Consumer`
  /// 重建时才会重新执行 `AppTheme.apply()`。页面内部的 `setState`
  /// 不会触发它——所以主题页的「预览」按钮改了全局变量却看不到效果。
  ///
  /// 调这个方法来主动通知上层。
  void refreshTheme() {
    notifyListeners();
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
    notifyListeners();
    await _vault?.save();
  }

  /// 切换到某套自定义样式。
  Future<void> selectCustomTheme(CustomThemeStyle style) async {
    final repo = _repository;
    if (repo == null) return;
    repo.document.settings = repo.document.settings.copyWith(
      activeCustomThemeId: style.id,
    );
    activeCustomTheme = style;
    notifyListeners();
    await _vault?.save();
  }

  /// 删除一套自定义样式。
  Future<void> deleteCustomTheme(String id) async {
    final repo = _repository;
    if (repo == null) return;
    final list = repo.document.settings.customThemes
        .where((s) => s.id != id)
        .toList();
    final wasActive = repo.document.settings.activeCustomThemeId == id;
    repo.document.settings = repo.document.settings.copyWith(
      customThemes: list,
      clearActiveCustomTheme: wasActive,
    );
    if (wasActive) activeCustomTheme = null;
    notifyListeners();
    await _vault?.save();
  }

  /// 切换 MD3 主题风格。
  Future<void> setMd3Theme(Md3Theme theme) async {
    final repo = _repository;
    if (repo == null) return;
    repo.document.settings = repo.document.settings.copyWith(
      md3Theme: theme.name,
      clearCustomSeed: true,
    );
    activeMd3Theme = theme;
    customSeedColor = null;
    activeCustomTheme = null;
    notifyListeners();
    await _vault?.save();
  }

  /// 设置自定义种子色。传 null 表示恢复预设主题。
  Future<void> setCustomSeed(Color? seed) async {
    final repo = _repository;
    if (repo == null) return;
    repo.document.settings = repo.document.settings.copyWith(
      customSeedColor: seed?.toARGB32(),
      clearCustomSeed: seed == null,
    );
    customSeedColor = seed;
    notifyListeners();
    await _vault?.save();
  }

  /// 切换预测性返回手势。
  Future<void> setPredictiveBack(bool on) async {
    final repo = _repository;
    if (repo == null) return;
    repo.document.settings = repo.document.settings.copyWith(
      predictiveBack: on,
    );
    notifyListeners();
    await _vault?.save();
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
    repo.document.settings = repo.document.settings.copyWith(
      backgroundImagePath: target.path,
    );
    notifyListeners();
    await _vault?.save();
    return true;
  }

  /// 移除背景图。
  Future<void> clearBackgroundImage() async {
    final repo = _repository;
    if (repo == null) return;
    repo.document.settings = repo.document.settings.copyWith(
      clearBackgroundImage: true,
    );
    notifyListeners();
    await _vault?.save();
  }

  /// 调整背景图不透明度 / 模糊。
  Future<void> updateBackgroundImage({double? opacity, double? blur}) async {
    final repo = _repository;
    if (repo == null) return;
    repo.document.settings = repo.document.settings.copyWith(
      backgroundImageOpacity: opacity,
      backgroundImageBlur: blur,
    );
    notifyListeners();
    await _vault?.save();
  }

  /// 当前卡片文字颜色模式。
  String get cardTextModeValue =>
      _repository?.document.settings.cardTextMode ?? 'auto';

  /// 切换卡片文字颜色模式（auto / dark / light）。
  Future<void> setCardTextMode(String mode) async {
    final repo = _repository;
    if (repo == null) return;
    repo.document.settings = repo.document.settings.copyWith(
      cardTextMode: mode,
    );
    cardTextMode = mode;
    notifyListeners();
    await _vault?.save();
  }

  /// 切换配色方案。
  Future<void> setCoursePalette(CoursePalette p) async {
    final repo = _repository;
    if (repo == null) return;
    repo.document.settings = repo.document.settings.copyWith(
      coursePalette: p.name,
    );
    // 全局变量同步，colorForSeed 立刻用新色板。
    activePalette = p;
    notifyListeners();
    await _vault?.save();
  }

  /// 切换当前查看的学期。
  /// 切换当前查看的学期。
  Future<void> selectSemester(String semesterId) async {
    final repo = _repository;
    if (repo == null) return;
    repo.document.settings = repo.document.settings.copyWith(
      activeSemesterId: semesterId,
    );
    _selectedWeek = currentWeek;
    // 诊断：确认选中学期与数据是否对得上
    final sessions = repo.sessionsOf(semesterId);
    debugPrint('[semester] 切到 $semesterId，该学期 session 数 = ${sessions.length}');
    notifyListeners();
    await _vault?.save();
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
    final vault = _vault;
    if (repo == null || sem == null || vault == null) return false;
    if (name.trim().isEmpty) return false;

    final courseId = repo.addCustomCourse(
      semesterId: sem.id,
      name: name.trim(),
      teacher: teacher,
      location: location,
      weekday: weekday,
      startSlot: startSlot,
      endSlot: endSlot,
      weeks: weeks,
    );
    try {
      await vault.save();
    } catch (_) {
      repo.removeCustomCourse(courseId);
      _repository = Repository(repo.document);
      notifyListeners();
      return false;
    }
    _repository = Repository(repo.document);
    notifyListeners();
    await rescheduleReminders();
    await _refreshCalendar();
    return true;
  }

  /// 删除自定义课程。
  Future<bool> removeCustomCourse(String courseId) async {
    final repo = _repository;
    final vault = _vault;
    if (repo == null || vault == null) return false;
    final course = repo.courseById(courseId);
    if (course == null ||
        course.provenance?.sourceId != Repository.customSourceId) {
      return false;
    }
    final sessions = repo.document.sessions
        .where((s) => s.courseId == courseId)
        .toList();
    if (!repo.removeCustomCourse(courseId)) return false;
    try {
      await vault.save();
    } catch (_) {
      repo.document.courses.add(course);
      repo.document.sessions.addAll(sessions);
      repo.invalidateIndex();
      _repository = Repository(repo.document);
      notifyListeners();
      return false;
    }
    _repository = Repository(repo.document);
    notifyListeners();
    await rescheduleReminders();
    await _refreshCalendar();
    return true;
  }

  /// 当前学期的自定义课程。
  List<Course> get customCourses {
    final repo = _repository;
    final sem = semester;
    if (repo == null || sem == null) return const [];
    return repo.customCoursesOf(sem.id);
  }

  /// 保存设置到保险库。
  Future<void> persistSettings() async {
    notifyListeners();
    await _vault?.save();
  }

  /// 更新外观设置。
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
    notifyListeners();
    await _vault?.save();
  }

  // ── 培养方案 / 学分统计 ──────────────────────────────

  /// 培养方案里的全部课程（含未修的）。
  List<PlanCourse> get planCourses =>
      _repository?.document.planCourses ?? const [];

  /// 学分要求节点。
  List<PlanRequirement> get planRequirements =>
      _repository?.document.planRequirements ?? const [];

  // ── 自建日历 ────────────────────────────────────────

  /// 用户自建的日历事件。
  List<CalendarEvent> get calendarEvents =>
      _repository?.document.calendarEvents ?? const [];

  /// 是否有任何考试数据。
  bool get hasAnyExam => (_repository?.document.exams ?? const []).isNotEmpty;

  /// 新建一个日历事件。
  Future<bool> addCalendarEvent({
    String? existingId,
    required String title,
    required DateTime startAt,
    required DateTime endAt,
    String? location,
    int? remindBeforeMinutes,
    String? relatedExamId,
    DateTime? relatedExamAt,
    bool? completed,
  }) async {
    final repo = _repository;
    if (repo == null || title.trim().isEmpty || !endAt.isAfter(startAt)) {
      return false;
    }
    final list = repo.document.calendarEvents;
    final index = list.indexWhere((e) => e.id == existingId);
    if (existingId != null && index < 0) return false;
    final old = index < 0 ? null : list[index];
    final event = CalendarEvent(
      id: existingId ?? 'ce-${DateTime.now().microsecondsSinceEpoch}',
      note: old?.note,
      title: title.trim(),
      startAt: startAt,
      endAt: endAt,
      location: (location == null || location.trim().isEmpty)
          ? null
          : location.trim(),
      remindBeforeMinutes: remindBeforeMinutes,
      relatedExamId: relatedExamId ?? old?.relatedExamId,
      relatedExamAt: relatedExamAt ?? old?.relatedExamAt,
      completed: completed ?? old?.completed ?? false,
    );
    if (index < 0) {
      list.add(event);
    } else {
      list[index] = event;
    }
    try {
      await _vault!.save();
    } catch (_) {
      final current = list.indexOf(event);
      if (current >= 0) {
        if (old == null) {
          list.removeAt(current);
        } else {
          list[current] = old;
        }
      }
      return false;
    }
    notifyListeners();
    if (remindBeforeMinutes != null || old?.remindBeforeMinutes != null) {
      await rescheduleReminders();
    }
    return true;
  }

  Future<bool> setCalendarEventCompleted(String id, bool completed) async {
    final event = calendarEvents.where((item) => item.id == id).firstOrNull;
    if (event == null) return false;
    return addCalendarEvent(
      existingId: event.id,
      title: event.title,
      startAt: event.startAt,
      endAt: event.endAt,
      location: event.location,
      remindBeforeMinutes: event.remindBeforeMinutes,
      relatedExamId: event.relatedExamId,
      relatedExamAt: event.relatedExamAt,
      completed: completed,
    );
  }

  /// 删除一个自建日历事件。
  Future<void> removeCalendarEvent(String id) async {
    final repo = _repository;
    if (repo == null) return;
    final removed = repo.document.calendarEvents
        .where((e) => e.id == id)
        .map((e) => e.remindBeforeMinutes)
        .toList();
    final previous = repo.document.calendarEvents
        .where((e) => e.id == id)
        .toList();
    repo.document.calendarEvents.removeWhere((e) => e.id == id);
    try {
      await _vault?.save();
    } catch (_) {
      repo.document.calendarEvents.addAll(previous);
      notifyListeners();
      return;
    }
    notifyListeners();
    // 删掉的日程如果排过提醒，必须重排一次把它撤掉，
    // 否则闹钟还在原生侧挂着，到点照样响。
    if (removed.any((m) => m != null)) await rescheduleReminders();
  }

  /// 是否拿到了培养方案数据。
  bool get hasPlan => planCourses.isNotEmpty;

  /// 计划内课程（培养方案要求修读的）。
  ///
  /// 教务系统里 `SFJHKC` 标记是否属于培养方案。计划外的课程是
  /// 跨专业选修、通识任选之类，不计入毕业学分要求，
  /// 所以「需修学分」只算计划内。
  List<PlanCourse> get _planOnly => planCourses.where((c) => c.inPlan).toList();

  /// 已修学分。
  ///
  /// 算**全部**已修课程，不只计划内——转专业、跨专业选修修到的课
  /// 也是实打实的学分，只是可能抵不了本专业的毕业要求。
  ///
  /// 与成绩页的「已获学分」应当一致（都是 57.0）。
  double get earnedCredit => planCourses
      .where((c) => c.completed)
      .fold(0.0, (sum, c) => sum + (c.credit ?? 0));

  /// 培养方案总学分（计划内）。
  double get planTotalCredit =>
      _planOnly.fold(0.0, (sum, c) => sum + (c.planCredit ?? c.credit ?? 0));

  /// 计划外已修学分（跨专业选修等，不计入毕业要求）。
  double get extraCredit => planCourses
      .where((c) => !c.inPlan && c.completed)
      .fold(0.0, (sum, c) => sum + (c.credit ?? 0));

  /// 必修已修学分。
  double get earnedRequiredCredit => planCourses
      .where((c) => c.completed && (c.courseType ?? '').contains('必修'))
      .fold(0.0, (sum, c) => sum + (c.credit ?? 0));

  /// 选修已修学分（含限选 / 任选）。
  double get earnedElectiveCredit => planCourses
      .where(
        (c) =>
            c.completed &&
            !(c.courseType ?? '').contains('必修') &&
            (c.courseType ?? '').isNotEmpty,
      )
      .fold(0.0, (sum, c) => sum + (c.credit ?? 0));

  /// 必修总学分。
  double get planRequiredCredit => _planOnly
      .where((c) => (c.courseType ?? '').contains('必修'))
      .fold(0.0, (sum, c) => sum + (c.planCredit ?? c.credit ?? 0));

  /// 选修总学分。
  double get planElectiveCredit => _planOnly
      .where(
        (c) =>
            !(c.courseType ?? '').contains('必修') &&
            (c.courseType ?? '').isNotEmpty,
      )
      .fold(0.0, (sum, c) => sum + (c.planCredit ?? c.credit ?? 0));

  /// 未修学分。
  double get remainingCredit =>
      (planTotalCredit - earnedCredit).clamp(0.0, double.infinity);

  /// 当前强调色。
  ///
  /// 从 MD3 色板取，不再读设置里的 accentColor 字段
  ///（那个字段在 v2.0 之后已废弃并删除）。
  Color get accentColor => AppTheme.accent;

  StudentProfile get profile =>
      _repository?.document.profile ?? const StudentProfile();

  List<SourceAccount> get sources => _repository?.document.sources ?? const [];

  bool get hasTimetable =>
      (_repository?.sessionsOf(semester?.id ?? '').isNotEmpty) ?? false;

  /// 某周某天的课程，已按节次排序。
  /// 指定周次的某天课程。
  ///
  /// 翻页动画需要同时渲染相邻两周，所以不能只读 _selectedWeek。
  List<CourseSession> sessionsAtWeek(int week, int weekday) {
    final sem = semester;
    final repo = _repository;
    if (sem == null || repo == null) return const [];

    return repo.sessionsAt(sem.id, week, weekday);
  }

  List<CourseSession> sessionsAt(int weekday) {
    final sem = semester;
    if (sem == null) return const [];
    return _repository?.sessionsAt(sem.id, _selectedWeek, weekday) ?? const [];
  }

  List<CourseSession> get todaySessions =>
      repository?.sessionsOn(DateTime.now()) ?? const [];

  List<UpcomingClass> remainingClassesToday(DateTime now) {
    final repo = repository;
    final sem = repo?.semesterOf(now);
    if (repo == null || sem == null) return const [];
    final result = <UpcomingClass>[];
    for (final session in repo.sessionsOn(now)) {
      final course = repo.courseById(session.courseId);
      final start = repo.startOfSession(now, session);
      if (course == null || start == null || !start.isAfter(now)) continue;
      result.add((
        course: course,
        session: session,
        semester: sem,
        week: sem.weekOf(now),
        startsAt: start,
      ));
    }
    return result..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  Course? courseOf(CourseSession session) =>
      _repository?.courseById(session.courseId);

  /// 从所有已缓存学期找最近一次开课，同一时间的冲突课一起展示。
  List<UpcomingClass> nextClasses({DateTime? now}) {
    final repo = repository;
    if (repo == null) return const [];
    final current = now ?? DateTime.now();
    final next = <UpcomingClass>[];
    for (final sem in repo.semesters) {
      final currentWeek = sem.weekOf(current);
      if (sem.totalWeeks < 1 || currentWeek > sem.totalWeeks) continue;
      final from = currentWeek == 0 ? 1 : currentWeek;
      for (final session in repo.effectiveSessions(sem.id)) {
        final course = repo.courseById(session.courseId);
        if (course == null) continue;
        for (var week = from; week <= sem.totalWeeks; week++) {
          if (!session.inWeek(week)) continue;
          final day = sem.dateOf(week, session.weekday);
          if (repo.semesterOf(day)?.id != sem.id) continue;
          final start = repo.startOfSession(day, session);
          if (start == null || !start.isAfter(current)) continue;
          if (next.isEmpty || start.isBefore(next.first.startsAt)) next.clear();
          if (next.isEmpty || start == next.first.startsAt) {
            next.add((
              course: course,
              session: session,
              semester: sem,
              week: week,
              startsAt: start,
            ));
          }
          break;
        }
      }
    }
    return next;
  }

  List<Semester> get semesters => _repository?.semesters ?? const [];

  AcademicStats get currentStats {
    final sem = semester;
    if (sem == null) {
      return const AcademicStats(
        courseCount: 0,
        totalCredit: 0,
        earnedCredit: 0,
        gpa: 0,
        weightedAverage: 0,
        failedCount: 0,
      );
    }
    return _repository?.statsOf(sem.id) ??
        const AcademicStats(
          courseCount: 0,
          totalCredit: 0,
          earnedCredit: 0,
          gpa: 0,
          weightedAverage: 0,
          failedCount: 0,
        );
  }

  AcademicStats get cumulativeStats =>
      _repository?.cumulativeStats() ??
      const AcademicStats(
        courseCount: 0,
        totalCredit: 0,
        earnedCredit: 0,
        gpa: 0,
        weightedAverage: 0,
        failedCount: 0,
      );

  /// 按学期取统计。[semesterId] 为 null 表示全部修读记录。
  AcademicStats statsFor(String? semesterId) {
    final repo = _repository;
    if (repo == null) {
      return const AcademicStats(
        courseCount: 0,
        totalCredit: 0,
        earnedCredit: 0,
        gpa: 0,
        weightedAverage: 0,
        failedCount: 0,
      );
    }
    if (semesterId == null) return repo.cumulativeStats();
    return repo.statsOf(semesterId);
  }

  /// 按学期取成绩列表。[semesterId] 为 null 表示全部。
  List<GradeRecord> gradesFor(String? semesterId) {
    final repo = _repository;
    if (repo == null) return const [];
    if (semesterId == null) return repo.document.grades;
    return repo.gradesOf(semesterId);
  }

  /// 所有**真的有成绩**的学期，按时间倒序。用于成绩页的学期下拉。
  List<Semester> get semestersWithGrades {
    final repo = _repository;
    if (repo == null) return const [];
    final ids = repo.document.grades.map((g) => g.semesterId).toSet();
    final list = repo.document.semesters
        .where((s) => ids.contains(s.id))
        .toList();
    list.sort((a, b) => b.startDate.compareTo(a.startDate));
    return list;
  }

  /// 按学期取考试。[semesterId] 为 null 表示全部。
  List<ExamRecord> examsFor(String? semesterId) {
    final repo = _repository;
    if (repo == null) return const [];
    if (semesterId == null) return repo.document.exams;
    return repo.document.exams
        .where((e) => e.semesterId == semesterId)
        .toList();
  }

  /// 所有**真的有考试**的学期，按时间倒序。
  List<Semester> get semestersWithExams {
    final repo = _repository;
    if (repo == null) return const [];
    final ids = repo.document.exams.map((e) => e.semesterId).toSet();
    final list = repo.document.semesters
        .where((s) => ids.contains(s.id))
        .toList();
    list.sort((a, b) => b.startDate.compareTo(a.startDate));
    return list;
  }

  List<GradeRecord> get grades {
    final sem = semester;
    if (sem == null) return const [];
    return _repository?.gradesOf(sem.id) ?? const [];
  }

  List<ExamRecord> get exams {
    final sem = semester;
    if (sem == null) return const [];
    final list = _repository?.examsOf(sem.id) ?? const <ExamRecord>[];
    return [...list]..sort((a, b) {
      final ad = a.startsAt;
      final bd = b.startsAt;
      if (ad == null && bd == null) return 0;
      if (ad == null) return 1;
      if (bd == null) return -1;
      return ad.compareTo(bd);
    });
  }

  /// 未来 21 天及正在进行的考试。
  List<ExamRecord> get upcomingExams {
    final now = DateTime.now();
    final limit = now.add(const Duration(days: 21));
    return exams.where((e) {
      final t = e.startsAt;
      if (t == null) return false;
      return t.isBefore(limit) &&
          (t.isAfter(now) || e.phaseAt(now) == ExamPhase.ongoing);
    }).toList();
  }

  List<SessionConflict> get conflicts {
    final sem = semester;
    if (sem == null) return const [];
    return _repository?.conflictsOf(sem.id) ?? const [];
  }

  // ───────────────────────────────────────────────────────────
  // 操作
  // ───────────────────────────────────────────────────────────

  void selectWeek(int week) {
    final w = week.clamp(1, totalWeeks);
    if (w == _selectedWeek) return;
    _selectedWeek = w;
    notifyListeners();
  }

  void nextWeek() => selectWeek(_selectedWeek + 1);

  void prevWeek() => selectWeek(_selectedWeek - 1);

  /// 「今天」落在哪个学期里（可能没有）。
  ///
  /// 注意不能拿 [currentWeek] 判断——它被 clamp 在 1..totalWeeks，
  /// 过去的学期永远会返回 totalWeeks，看起来「像」在当前周。
  Semester? get _semesterOfToday => _repository?.semesterOf(DateTime.now());

  /// 当前查看的学期里，「今天」对应第几周；不在该学期范围内返回 null。
  ///
  /// 和 [currentWeek] 的区别：这个不做 clamp。用于区分
  /// 「本周」和「本学期的最后一周」。
  int? get realWeekInActiveSemester {
    final sem = semester;
    if (sem == null) return null;
    return _repository?.weekOn(sem);
  }

  bool canReturnToToday(int week) {
    final today = _semesterOfToday;
    return today != null &&
        (today.id != semester?.id || week != realWeekInActiveSemester);
  }

  /// 回到「本周」。
  ///
  /// 如果当前查看的不是今天所在的学期，先切回那个学期再跳周次——
  /// 否则在历史学期点「回本周」会落到那个学期的最后一周
  /// （因为 currentWeek 会把超范围的周次 clamp 到 totalWeeks）。
  Future<void> goToCurrentWeek() async {
    final repo = _repository;
    final today = _semesterOfToday;

    if (repo != null && today != null && today.id != semester?.id) {
      await setActiveSemester(today.id);
      // setActiveSemester 已经把 _selectedWeek 设成新学期的当前周
      return;
    }

    selectWeek(currentWeek);
  }

  Future<void> setActiveSemester(String id) async {
    final repo = _repository;
    if (repo == null) return;
    repo.setActiveSemester(id);
    _selectedWeek = repo.currentWeek();
    await _vault?.save();
    notifyListeners();
  }

  Future<void> updateSemester(Semester updated) async {
    final repo = _repository;
    if (repo == null) return;
    final list = repo.document.semesters;
    final idx = list.indexWhere((e) => e.id == updated.id);
    final previous = idx >= 0 ? list[idx] : null;
    if (idx >= 0) {
      list[idx] = updated;
    } else {
      list.add(updated);
    }
    repo.invalidateIndex();
    try {
      await _vault?.save();
    } catch (_) {
      if (previous == null) {
        list.removeWhere((item) => item.id == updated.id);
      } else {
        list[idx] = previous;
      }
      repo.invalidateIndex();
      notifyListeners();
      return;
    }
    await rescheduleReminders();
    await _refreshCalendar();
    notifyListeners();
  }

  Future<bool> updateSettings(AppSettings settings) async {
    final repo = _repository;
    if (repo == null) return false;
    final previous = repo.document.settings;
    repo.updateSettings(settings);
    try {
      await _vault?.save();
    } catch (_) {
      repo.updateSettings(previous);
      notifyListeners();
      return false;
    }
    await rescheduleReminders();
    await _refreshCalendar();
    notifyListeners();
    return true;
  }

  Future<void> toggleWeekend(bool value) async {
    final repo = _repository;
    if (repo == null) return;
    repo.updateSettings(repo.document.settings.copyWith(showWeekend: value));
    await _vault?.save();
    notifyListeners();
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
    notifyListeners();
  }

  // ── 统一身份认证 ────────────────────────────────────────

  /// 校园统一身份（手机号 + 会话）。
  CampusAccount get campus =>
      _repository?.document.campus ?? const CampusAccount();

  /// 是否持有可用的会话 Cookie。
  /// 是否已经成功同步过至少一次。
  ///
  /// 用来决定默认同步范围：首次必须全量（否则历史学期是空的），
  /// 之后默认轻量（只刷当前学期，快得多）。
  bool get hasSyncedBefore => sources.any((s) => s.lastSyncAt != null);

  /// 推荐使用的同步范围。
  bool get recommendedFull => !hasSyncedBefore;
  bool get isAuthenticated => campus.hasSession;

  /// 上次认证时间。
  DateTime? get lastAuthAt => campus.lastAuthAt;

  /// 请求下发短信动态码。这会真的给该手机号发一条短信。
  Future<SmsSendResult> sendSmsCode(String phone) async {
    final session = AcademicSession();
    DebugRecorder.attach(session);
    try {
      final auth = UnifiedAuthService(session: session);
      final result = await auth.sendSmsCode(phone);
      if (result.ok) {
        _statusMessage = result.message ?? '动态码已发送';
        notifyListeners();
      }
      return result;
    } finally {
      session.close();
    }
  }

  /// 手机号 + 短信动态码登录。
  ///
  /// 成功后会话 Cookie 会保存进保险库，之后访问任何校内系统都不需要再登录。
  Future<UnifiedAuthResult> loginWithSms({
    required String phone,
    required String code,
  }) async {
    final v = _vault;
    final repo = _repository;
    if (v == null || repo == null) {
      return UnifiedAuthResult.failure('保险库未解锁');
    }

    _busy = true;
    _syncProgress = const SyncProgress(
      sourceId: 'auth',
      sourceLabel: '统一身份认证',
      progress: 0,
      message: '正在登录',
    );
    notifyListeners();

    final session = AcademicSession();
    DebugRecorder.attach(session);
    try {
      final auth = UnifiedAuthService(session: session);

      // 用主教务系统的 service 完成认证；其余系统稍后按需换票据。
      final result = await auth.loginWithSms(
        phone: phone.trim(),
        code: code.trim(),
        service: CasServices.jwglxt,
        onProgress: (p, m) {
          _syncProgress = SyncProgress(
            sourceId: 'auth',
            sourceLabel: '统一身份认证',
            progress: p,
            message: m,
          );
          notifyListeners();
        },
      );

      if (result.ok) {
        repo.document.campus = CampusAccount(
          phone: phone.trim(),
          cookies: session.jar.toJson(),
          lastAuthAt: DateTime.now(),
          smsAvailable: true,
          rememberedServices: {
            ...repo.document.campus.rememberedServices,
            'jwglxt',
          },
        );
        // 登录成功后默认启用新教务系统，用户立刻能看到课表。
        final jwxt = repo.document.sources
            .where((s) => s.kind == SourceKind.jwglxt)
            .firstOrNull;
        if (jwxt != null && !jwxt.enabled) {
          repo.upsertSource(jwxt.copyWith(enabled: true, clearError: true));
        }
        await v.save();
        _statusMessage = '登录成功，可以开始同步了';
      } else {
        _statusMessage = result.message;
      }
      return result;
    } finally {
      session.close();
      _busy = false;
      _syncProgress = null;
      notifyListeners();
    }
  }

  /// 校验现有会话是否还有效。无效时返回 false，界面应引导重新登录。
  Future<bool> checkSession() async {
    final repo = _repository;
    if (repo == null || !repo.document.campus.hasSession) return false;
    final session = SyncEngine.sessionFrom(repo.document.campus);
    try {
      final auth = UnifiedAuthService(session: session);
      final ok = await auth.isSessionAlive(CasServices.jwglxt);
      if (ok) {
        repo.document.campus = repo.document.campus.copyWith(
          cookies: session.jar.toJson(),
        );
        await _vault?.save();
      }
      return ok;
    } finally {
      session.close();
    }
  }

  /// 退出统一身份认证并清除本地会话。
  Future<void> signOut() async {
    final repo = _repository;
    if (repo == null) return;
    final session = SyncEngine.sessionFrom(repo.document.campus);
    try {
      await UnifiedAuthService(session: session).logout();
    } catch (_) {
      // 最佳努力：服务端登出失败也要清本地会话，忽略。
    }
    session.close();
    repo.document.campus = repo.document.campus.copyWith(clearSession: true);
    await _vault?.save();
    _lastSync = null;
    _statusMessage = '已退出登录';
    notifyListeners();
  }

  // ── 数据源 ──────────────────────────────────────────────

  Future<void> saveSource(SourceAccount account) async {
    final repo = _repository;
    if (repo == null) return;
    repo.upsertSource(account);
    await _vault?.save();
    notifyListeners();
  }

  Future<void> removeSource(String id) async {
    final repo = _repository;
    if (repo == null) return;
    final source = repo.sourceById(id);
    if (source == null) return;
    final courses = repo.document.courses
        .where((course) => course.provenance?.sourceId == id)
        .toList();
    final courseIds = courses.map((course) => course.id).toSet();
    final sessions = repo.document.sessions
        .where(
          (session) =>
              courseIds.contains(session.courseId) ||
              session.provenance?.sourceId == id,
        )
        .toList();
    repo.removeSource(id);
    try {
      await _vault?.save();
    } catch (_) {
      repo.document.sources.add(source);
      repo.document.courses.addAll(courses);
      repo.document.sessions.addAll(sessions);
      repo.invalidateIndex();
      _repository = Repository(repo.document);
      notifyListeners();
      return;
    }
    await rescheduleReminders();
    await _refreshCalendar();
    notifyListeners();
  }

  Future<void> toggleSource(String id, bool enabled) async {
    final repo = _repository;
    if (repo == null) return;
    final s = repo.sourceById(id);
    if (s == null) return;
    repo.upsertSource(s.copyWith(enabled: enabled));
    await _vault?.save();
    notifyListeners();
  }

  /// 手动清理某数据源的抓取结果（保留账号配置）。
  Future<void> clearSourceData(String id) async {
    final repo = _repository;
    if (repo == null) return;
    final s = repo.sourceById(id);
    if (s == null) return;
    final courses = repo.document.courses
        .where((course) => course.provenance?.sourceId == id)
        .toList();
    final courseIds = courses.map((course) => course.id).toSet();
    final sessions = repo.document.sessions
        .where(
          (session) =>
              courseIds.contains(session.courseId) ||
              session.provenance?.sourceId == id,
        )
        .toList();
    repo.removeSource(id);
    repo.upsertSource(s);
    try {
      await _vault?.save();
    } catch (_) {
      repo.document.courses.addAll(courses);
      repo.document.sessions.addAll(sessions);
      repo.invalidateIndex();
      _repository = Repository(repo.document);
      notifyListeners();
      return;
    }
    await rescheduleReminders();
    await _refreshCalendar();
    notifyListeners();
  }

  /// 同步全部启用的数据源。
  Future<SyncOutcome?> sync({
    CaptchaPrompt? onCaptcha,
    bool full = true,
  }) async {
    if (busy || _syncProgress != null) return null;
    final v = _vault;
    final repo = _repository;
    if (v == null || repo == null || !v.isUnlocked) {
      _statusMessage = '保险库未解锁';
      notifyListeners();
      return null;
    }

    _syncProgress = const SyncProgress(
      sourceId: '',
      sourceLabel: '',
      progress: 0,
      message: '准备同步',
    );
    notifyListeners();

    try {
      final engine = SyncEngine(vault: v);
      final outcome = await engine.syncAll(
        semester: repo.semesterOf(DateTime.now()),
        onCaptcha: onCaptcha,
        full: full,
        onProgress: (p) {
          _syncProgress = p;
          notifyListeners();
        },
      );
      if (!identical(v.document, repo.document)) return null;
      _lastSync = outcome;
      _repository = Repository(repo.document);
      await rescheduleReminders();
      if (outcome.allOk) await _refreshCalendar();
      _statusMessage = outcome.summary;
      return outcome;
    } catch (e) {
      _statusMessage = '同步失败：$e';
      return null;
    } finally {
      _syncProgress = null;
      notifyListeners();
    }
  }

  /// 同步单个数据源。
  Future<SourceSyncResult?> syncOne(
    String sourceId, {
    CaptchaPrompt? onCaptcha,
  }) async {
    if (busy || _syncProgress != null) return null;
    final v = _vault;
    final repo = _repository;
    if (v == null || repo == null || !v.isUnlocked) return null;
    final account = repo.sourceById(sourceId);
    if (account == null) return null;

    _syncProgress = SyncProgress(
      sourceId: sourceId,
      sourceLabel: account.label,
      progress: 0,
      message: '准备同步',
    );
    notifyListeners();

    try {
      final engine = SyncEngine(vault: v);
      final result = await engine.syncSource(
        account,
        semester: repo.semesterOf(DateTime.now()),
        onCaptcha: onCaptcha,
        onProgress: (p) {
          _syncProgress = p;
          notifyListeners();
        },
      );
      if (!identical(v.document, repo.document)) return null;
      _lastSync = SyncOutcome([result]);
      _repository = Repository(repo.document);
      await rescheduleReminders();
      if (result.ok) await _refreshCalendar();
      _statusMessage = result.ok
          ? '${result.sourceLabel}：${result.message ?? "完成"}'
          : '${result.sourceLabel}：${result.message}';
      return result;
    } catch (e) {
      _statusMessage = '同步失败：$e';
      return null;
    } finally {
      _syncProgress = null;
      notifyListeners();
    }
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
    if (busy || _syncProgress != null) return false;
    _setBusy(true);
    try {
      final ok = await _vault?.importMigrationBytes(bytes, password) ?? false;
      if (ok) {
        final document = _vault?.document;
        if (document == null) return false;
        _repository = Repository(document);
        _vaultState = VaultState.unlocked;
        _ensureDefaults();
        _lastSync = null;
        browsing = BrowsingState();
        _selectedWeek = currentWeek;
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
    if (busy || _syncProgress != null || (path == null && text == null)) {
      return false;
    }
    _setBusy(true);
    try {
      final ok = text != null
          ? (await _vault?.importPlaintextText(text)) ?? false
          : (await _vault?.importPlaintext(path!)) ?? false;
      if (ok) {
        final v = _vault;
        if (v != null && v.document != null) {
          _repository = Repository(v.document!);
          _vaultState = VaultState.unlocked;
          _ensureDefaults();
          _lastSync = null;
          browsing = BrowsingState();
          _selectedWeek = currentWeek;
          await rescheduleReminders();
        }
      }
      return ok;
    } finally {
      _setBusy(false);
    }
  }

  Future<void> destroyVault() async {
    await _vault?.destroy();
    browsing = BrowsingState();
    await PlatformBridge.cancelReminders();
    _vaultState = VaultState.empty;
    _repository = null;
    _lastSync = null;
    notifyListeners();
  }

  void clearStatus() {
    _statusMessage = null;
  }

  @override
  void dispose() {
    _startupTimer?.cancel();
    _vault?.dispose();
    super.dispose();
  }
}
