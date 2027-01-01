/// 全局应用状态。
///
/// 只做三件事：持有保险库、暴露聚合后的只读视图、把用户操作翻译成仓库调用。
/// UI 不允许直接改 [VaultDocument]，所有写操作都经过这里再落盘。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/campus_time.dart';
import '../../data/local_data_wipe.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../mcp/calendar_mcp_server.dart';
import '../../mcp/mcp_host.dart';
import '../../data/vault.dart';
import '../theme.dart';
import '../../sync/reminder_service.dart';
import '../../sync/live_update_service.dart';
import '../../sync/calendar_sync.dart';
import '../../data/schedule_resolver.dart';
import '../../platform/platform_bridge.dart';
import '../../school/school_profile.dart';
import '../../sync/widget_snapshot.dart';
import '../../update/update_controller.dart';
import '../../update/update_models.dart';
import 'browsing_state.dart';
import 'schedule_edit_history.dart';
import 'course_queries.dart';
import 'domain_ui_state.dart';
import 'grade_exam_queries.dart';
import 'next_class_queries.dart';
import 'today_schedule_queries.dart';
import 'timetable_commands.dart';
import '../../plugins/app_plugins.dart';
import '../../plugins/marketplace/plugin_store_service.dart';
import '../../plugins/contracts/update_contracts.dart';
import '../../plugins/plugin_kernel.dart' show FlagStore;
import '../../plugins/runtime/declarative_import.dart';
import '../../plugins/runtime/external_plugin.dart';
import '../../plugins/runtime/io_session_network_transport.dart';
import '../../plugins/runtime/plugin_background_scheduler.dart';
import '../../plugins/runtime/plugin_consent.dart';
import '../../plugins/runtime/plugin_data_paths.dart';
import '../../plugins/contracts/plugin_manifest.dart';
import '../../plugins/contracts/plugin_primitives.dart';
import '../../plugins/runtime/plugin_session_store.dart';
import '../../plugins/runtime/plugin_source_identity.dart';

export 'browsing_state.dart';
export 'course_queries.dart';
export 'grade_exam_queries.dart';
export 'next_class_queries.dart';
export 'today_schedule_queries.dart';
export 'timetable_commands.dart';

part 'app_state_preferences_part.dart';
part 'app_state_calendar_part.dart';
part 'app_state_ui_getters_part.dart';
part 'app_state_lifecycle_part.dart';
part 'app_state_backup_part.dart';
part 'app_state_adjustments_part.dart';
part 'app_state_mcp_part.dart';
part 'app_state_semester_part.dart';
part 'app_state_import_part.dart';
part 'app_state_plugin_session_part.dart';
part 'app_state_academic_getters_part.dart';

class AppState extends ChangeNotifier {
  final ScheduleUiState _scheduleUi = ScheduleUiState();
  final SyncUiState _syncUi = SyncUiState();
  final ReminderUiState _reminderUi = ReminderUiState();
  final CalendarUiState _calendarUi = CalendarUiState();
  final AccountUiState _accountUi = AccountUiState();
  final AppearanceUiState _appearanceUi = AppearanceUiState();

  late final GradeExamQueries _gradeExamQueries = GradeExamQueries(
    repository: () => repository,
    activeSemester: () => semester,
  );
  late final TodayScheduleQueries _todayScheduleQueries = TodayScheduleQueries(
    repository: () => repository,
  );
  late final NextClassQueries _nextClassQueries = NextClassQueries(
    repository: () => repository,
  );
  late final CourseQueries _courseQueries = CourseQueries(
    repository: () => repository,
    activeSemester: () => semester,
    selectedWeek: () => selectedWeek,
    schedule: () => schedule,
    showWeekend: () => showWeekend,
    smartWeekend: () => smartWeekend,
  );
  late final TimetableCommands _timetableCommands = TimetableCommands(
    selectedWeek: () => selectedWeek,
    setSelectedWeek: (week) => _selectedWeek = week,
    totalWeeks: () => totalWeeks,
    notify: () => notifyListeners(),
  );

  GradeExamQueries get gradeExamQueries => _gradeExamQueries;
  TodayScheduleQueries get todayScheduleQueries => _todayScheduleQueries;
  NextClassQueries get nextClassQueries => _nextClassQueries;
  CourseQueries get courseQueries => _courseQueries;
  TimetableCommands get timetableCommands => _timetableCommands;

  BrowsingState get browsing => _scheduleUi.browsing;
  set browsing(BrowsingState value) => _scheduleUi.browsing = value;
  bool get _busy => _syncUi.busy;
  set _busy(bool value) => _syncUi.busy = value;
  String? get _statusMessage => _accountUi.statusMessage;
  set _statusMessage(String? value) => _accountUi.statusMessage = value;
  int get _selectedWeek => _scheduleUi.selectedWeek;
  set _selectedWeek(int value) => _scheduleUi.selectedWeek = value;
  ReminderScheduleStatus get reminderScheduleStatus =>
      _reminderUi.scheduleStatus;
  set reminderScheduleStatus(ReminderScheduleStatus value) =>
      _reminderUi.scheduleStatus = value;
  String? get calendarWarning => _calendarUi.warning;
  set calendarWarning(String? value) => _calendarUi.warning = value;
  bool get _immersive => _appearanceUi.immersive;
  set _immersive(bool value) => _appearanceUi.immersive = value;

  Timer? _startupTimer;
  Timer? _updateCheckTimer;
  int _openCount = 0;
  int get openCount => _openCount;
  Future<void>? _counterWrite;
  Timer? _widgetUpdateTimer;
  Timer? _liveUpdateTimer;
  String? _activeLiveUpdateKey;
  bool _liveUpdateInitialized = false;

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

  AppState({
    Vault? vault,
    CalendarSync? calendarSync,
    AppUpdateController? updates,
    PluginStoreService? pluginStore,
    this.pluginSessionMaxTtl = const Duration(days: 7),
    DateTime Function()? pluginSessionNow,
  }) : _vault = vault,
       _calendarSync = calendarSync ?? CalendarSync(),
       _updates = updates,
       _pluginStoreOverride = pluginStore,
       _pluginSessionNow = pluginSessionNow ?? DateTime.now;
  final CalendarSync _calendarSync;
  final AppUpdateController? _updates;
  final PluginStoreService? _pluginStoreOverride;
  final Duration pluginSessionMaxTtl;
  final DateTime Function() _pluginSessionNow;

  /// 应用更新控制器；测试未注入时为 null，不发起任何网络请求。
  AppUpdateController? get updates => _updates;

  /// 解锁后延迟几秒在后台检查一次更新，不阻塞首屏和已有业务。
  void _scheduleUpdateCheck() {
    final updates = _updates;
    final repo = _repository;
    if (updates == null || repo == null) return;
    _updateCheckTimer?.cancel();
    _updateCheckTimer = Timer(const Duration(seconds: 4), () {
      unawaited(_runAutomaticUpdateCheck(updates, repo));
    });
  }

  /// 自动更新策略由已激活的更新插件通过命令应答；宿主只执行检查。
  Future<void> _runAutomaticUpdateCheck(
    AppUpdateController updates,
    Repository repo,
  ) async {
    final bool allowed;
    try {
      allowed = await appPlugins.invokeCommand<bool>(
        UpdatePluginContract.autoCheckAllowed,
      );
    } on StateError {
      return; // 更新插件关闭或启动失败：不发起自动检查。
    }
    final current = _repository;
    if (!allowed || current == null || !identical(current, repo) || busy) {
      return;
    }
    final settings = current.document.settings;
    if (!settings.autoCheckUpdates) return;
    unawaited(
      updates.check(
        preference: UpdateSourcePreference.fromStorage(settings.updateSource),
        automatic: true,
      ),
    );
  }

  Future<int> exportCalendar({required bool enabled}) async {
    final repo = _repository;
    if (repo == null) return -2;
    final id = repo.activeSemester?.id;
    final result = enabled
        ? await _calendarSync.export(repo, id)
        : (await _calendarSync.clear() ? 1 : -1);
    if (!identical(repo.document, _repository?.document)) return -2;
    if (result > 0 || !enabled) {
      final before = repo.document.clone();
      repo.document.settings = repo.document.settings.copyWith(
        calendarExportEnabled: enabled,
        calendarSemesterId: id,
      );
      // 先清掉上次的告警，让统一的 notify 就能显示「无告警」；失败分支再补回。
      calendarWarning = null;
      final ok = await commitApplied(before);
      if (!ok) {
        calendarWarning = '系统日历已更改，保存偏好失败，请重试';
        notifyListeners();
        return -3;
      }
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

  /// MCP 工具在 lib/mcp 里直接改文档，拿不到「改之前」的快照；
  /// 这里在每次工具回调读仓储时顺手留一份，供 onChanged 的落盘失败回滚用。
  VaultDocument? _mcpDocumentBefore;

  /// 全部课程（含自定义）。
  ///
  /// 导出和统计要用；页面层一般不直接读它，走 sessionsAt / courseOf。
  List<Course> get courses => _courseQueries.courses;

  /// 全部时段。
  List<CourseSession> get sessions => _courseQueries.sessions;

  bool get busy => _busy;

  /// 最近一次操作的状态文案，供界面提示。
  String? get statusMessage => _statusMessage;

  int get selectedWeek => _selectedWeek;

  bool _initialized = false;
  bool get initialized => _initialized;

  Directory? _dataDir;
  Directory? get dataDir => _dataDir;

  PluginStoreService? _pluginStore;
  String? _pluginStoreKey;
  bool _pluginStoreOwned = false;
  VoidCallback? _pluginStoreRevisionListener;
  Future<void>? _pluginStoreRefresh;
  IoSessionNetworkTransport? _pluginSessionTransport;
  Future<void>? _pluginTransportPolicyRefresh;
  int _pluginTransportPolicyRevision = 0;
  Set<String> _pluginTransportPolicySessions = const {};
  PluginSessionStore? _pluginSessionStore;
  final Map<String, _PluginSessionMemory> _pluginSessionMemory = {};
  Future<void> _pluginSessionWriteTail = Future<void>.value();
  bool _pluginSessionsRestored = false;
  bool _disposed = false;
  PluginBackgroundScheduler? _pluginBackgroundScheduler;

  /// 启动外部插件的后台同步调度（幂等）；仅在主应用入口 init 后调用。
  void startPluginBackgroundTasks() {
    _pluginBackgroundScheduler ??= PluginBackgroundScheduler(
      storeProvider: () => pluginStore,
      transport: pluginSessionTransport,
      dataDirProvider: () => _dataDir ?? _vault?.directory,
      hostContext: pluginHostContext,
    );
    _pluginBackgroundScheduler!.start();
  }

  /// 应用生命周期内共享的宿主会话传输：各插件仍按 pluginId#session 隔离 Cookie 罐，
  /// 但登录页、同步页和后续后台任务可以复用同一登录态。
  IoSessionNetworkTransport get pluginSessionTransport {
    final existing = _pluginSessionTransport;
    if (existing != null) return existing;
    final created = IoSessionNetworkTransport(
      onSessionChanged: (sessionKey) =>
          handlePluginSessionCookieChangeFor(this, sessionKey),
    );
    _pluginSessionTransport = created;
    unawaited(refreshPluginTransportPolicyFor(this));
    return created;
  }

  /// 插件商店的真实安装/管理服务；随首个可用数据目录懒加载，不阻塞首屏。
  PluginStoreService? get pluginStore {
    if (_disposed) return null;
    final override = _pluginStoreOverride;
    if (override != null) {
      if (identical(_pluginStore, override)) return override;
      _releasePluginStore();
      return _bindPluginStore(override, key: null, owned: false);
    }
    final dir = _dataDir ?? _vault?.directory;
    if (dir == null) return null;
    final root = Directory('${dir.path}${Platform.pathSeparator}plugin_store');
    if (_pluginStore != null && _pluginStoreKey == root.path) {
      return _pluginStore;
    }
    _releasePluginStore();
    return _bindPluginStore(
      PluginStoreService(
        rootDirectory: root,
        pluginStateDirectory: PluginDataPaths.pluginStateDirectory(dir),
        schoolProfileRegistry: SchoolProfileRegistry.instance,
      ),
      key: root.path,
      owned: true,
    );
  }

  PluginStoreService _bindPluginStore(
    PluginStoreService store, {
    required String? key,
    required bool owned,
  }) {
    if (!identical(_pluginStore, store)) {
      if (_pluginStoreRevisionListener != null) {
        _pluginStore?.revision.removeListener(_pluginStoreRevisionListener!);
      }
      void listener() {
        unawaited(reconcilePluginSessionsFor(this));
        unawaited(refreshPluginTransportPolicyFor(this));
      }

      _pluginStoreRevisionListener = listener;
      store.revision.addListener(listener);
    }
    _pluginStore = store;
    _pluginStoreKey = key;
    _pluginStoreOwned = owned;
    _pluginStoreRefresh = _refreshSchoolProfilesQuietly(store);
    unawaited(refreshPluginTransportPolicyFor(this));
    return store;
  }

  /// 首次绑定插件商店时触发的学校档案刷新；测试可在删除临时目录前等待它，
  /// 避免 `_loadTrust` 的建目录/写信任文件与清理并发。
  @visibleForTesting
  Future<void> get pluginStorePendingRefresh =>
      _pluginStoreRefresh ?? Future<void>.value();

  void _releasePluginStore() {
    if (_pluginStoreRevisionListener != null) {
      _pluginStore?.revision.removeListener(_pluginStoreRevisionListener!);
      _pluginStoreRevisionListener = null;
    }
    final store = _pluginStore;
    final owned = _pluginStoreOwned;
    _pluginStore = null;
    _pluginStoreKey = null;
    _pluginStoreOwned = false;
    if (owned) {
      if (identical(
        store?.schoolProfileRegistry,
        SchoolProfileRegistry.instance,
      )) {
        SchoolProfileRegistry.instance.clear();
      }
      store?.close();
    }
  }

  // ───────────────────────────────────────────────────────────
  // 生命周期
  // ───────────────────────────────────────────────────────────

  /// 单一提交事务：捕获前态 → 施加变更 → 落盘 → 失败整卷回填并重绑索引 →
  /// 成功先通知界面再执行副作用。
  ///
  /// 之前 14 个 part 里手抄 33 处同构骨架，回滚粒度出现四种、副作用顺序两种，
  /// 其中几处（如 setActiveSemester）连回滚都没有。所有写路径应只调用这里。
  Future<bool> runCommit(
    void Function() change, {
    Future<void> Function()? afterSuccess,
  }) async {
    final repo = _repository;
    if (repo == null) return false;
    final before = repo.document.clone();
    change();
    return _persistCommit(before, afterSuccess: afterSuccess);
  }

  /// 变更**已经就地施加**后的落盘事务。
  ///
  /// 调用方先 `final before = repo.document.clone();`，再改文档（或复用别处改好的
  /// 文档），最后走这里。与 [runCommit] 共用同一段落盘/回滚代码——回滚粒度只有
  /// 一种：文档整卷快照，不再有逆操作、索引还位这类临时写法。
  ///
  /// 保存失败时文档回到 [before]，内存与磁盘不会分叉；返回值告诉调用方要不要
  /// 继续往下走（返回自己的失败值）。
  Future<bool> commitApplied(
    VaultDocument before, {
    Future<void> Function()? afterSuccess,
  }) => _persistCommit(before, afterSuccess: afterSuccess);

  /// 落盘段：成功先通知界面再执行 [afterSuccess]（提醒/日历/桌面组件），
  /// 失败整卷回填 [before]、重绑仓储索引后通知界面。
  Future<bool> _persistCommit(
    VaultDocument before, {
    Future<void> Function()? afterSuccess,
  }) async {
    if (_repository == null) return false;
    try {
      await _vault?.save();
    } catch (_) {
      _rollbackDocument(before);
      notifyListeners();
      return false;
    }
    notifyListeners();
    if (afterSuccess != null) await afterSuccess();
    return true;
  }

  /// 整卷回填前态并重绑仓储索引。所有回滚路径都只经过这里。
  void _rollbackDocument(VaultDocument before) {
    final repo = _repository;
    if (repo == null) return;
    repo.document.restoreFrom(before);
    repo.invalidateIndex();
    _repository = Repository(repo.document);
  }

  Future<void> _bindPluginFlags() async {
    if (_repository == null) return;
    await appPlugins.useStore(_VaultPluginFlagStore(this));
  }

  Future<bool> _savePluginFlags(Map<String, bool> flags) async {
    final repo = _repository;
    if (repo == null) return false;
    final before = repo.document.clone();
    repo.updateSettings(
      repo.document.settings.copyWith(pluginFlags: Map.unmodifiable(flags)),
    );
    // 原来只回滚 settings、且成功后不通知界面；统一入口后是整卷回滚。
    return commitApplied(before);
  }

  // ───────────────────────────────────────────────────────────
  // 视图数据
  // ───────────────────────────────────────────────────────────

  Semester? get semester => _repository?.activeSemester;

  /// 当前作息；没有仓库时使用中性默认作息。
  Schedule get schedule => _repository?.schedule ?? Schedule.defaults;

  int get currentWeek => _repository?.currentWeek() ?? 1;

  int get totalWeeks => semester?.totalWeeks ?? 20;

  bool get showWeekend => _repository?.document.settings.showWeekend ?? true;
  List<AdjustmentHistoryEntry> adjustmentHistoryFor(CourseSession session) =>
      _courseQueries.adjustmentHistoryFor(session);

  bool isSessionInProgress(CourseSession session, {DateTime? now}) =>
      _courseQueries.isSessionInProgress(session, now: now);

  String get timetableViewMode =>
      _repository?.document.settings.timetableViewMode ?? 'comfortable';
  int get selectedTimetableDay => _scheduleUi.selectedDay;
  void selectTimetableDay(int day) {
    if (day < 1 || day > 7 || day == _scheduleUi.selectedDay) return;
    _scheduleUi.selectedDay = day;
    notifyListeners();
  }

  bool get smartWeekend => _repository?.document.settings.smartWeekend ?? false;

  bool get showWeekendInGrid => _courseQueries.showWeekendInGrid;

  String displayCourseName(Course course) =>
      _courseQueries.displayCourseName(course);

  Future<void> setCourseAlias(Course course, String? alias) async {
    final repo = _repository;
    if (repo == null) return;
    final before = repo.document.clone();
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
    await commitApplied(before);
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

  /// 开关是否允许通过点课表空白处进入沉浸。
  /// 当前设置。没有库时给一份默认值，界面不用到处判空。
  AppSettings get settings =>
      _repository?.document.settings ?? const AppSettings();

  /// 长按 AI 球是否直接开始语音输入。
  /// 本地调课记录的来源标识。
  ///
  /// 同步时 `applyBundle` 会按 sourceId 清掉旧课表再重建，用这个
  /// 假 sourceId 打标，调课记录就不会被同步冲掉。
  static const localAdjustSource = 'local-adjust';

  /// 用户自建的日历事件。
  List<CalendarEvent> get calendarEvents =>
      _repository?.document.calendarEvents ?? const [];

  /// 是否有任何考试数据。
  bool get hasAnyExam => _gradeExamQueries.hasAnyExam;

  /// 新建/更新一个日历事件；真实类成员保留可覆写性，实现位于同库日历 part。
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
  }) => _addCalendarEventImpl(
    existingId: existingId,
    title: title,
    startAt: startAt,
    endAt: endAt,
    location: location,
    remindBeforeMinutes: remindBeforeMinutes,
    relatedExamId: relatedExamId,
    relatedExamAt: relatedExamAt,
    completed: completed,
  );

  // ── 安全写作环：最近编辑历史 / 撤销 / 重做 ─────────────────
  final _editHistory = ScheduleEditHistoryStore();

  List<ScheduleEditEntry> get recentEdits => _editHistory.recentEdits;
  bool get canUndoEdit => _editHistory.canUndo;
  bool get canRedoEdit => _editHistory.canRedo;

  void _recordEdit({
    required ScheduleEditKind kind,
    required String title,
    required String detail,
    required ScheduleEditSnapshot before,
    required ScheduleEditSnapshot after,
  }) => _editHistory.record(
    kind: kind,
    title: title,
    detail: detail,
    before: before,
    after: after,
  );

  void _restoreEditSnapshot(ScheduleEditSnapshot snapshot) {
    final doc = _repository!.document;
    doc.courses
      ..clear()
      ..addAll(snapshot.courses);
    doc.sessions
      ..clear()
      ..addAll(snapshot.sessions);
    doc.adjustmentHistory
      ..clear()
      ..addAll(snapshot.adjustmentHistory);
    doc.calendarEvents
      ..clear()
      ..addAll(snapshot.calendarEvents);
    _repository!.invalidateIndex();
  }

  Future<bool> _applyEditSnapshot(ScheduleEditSnapshot target) async {
    final repo = _repository;
    if (repo == null) return false;
    // 回滚粒度统一成文档整卷快照，不再用 ScheduleEditSnapshot 反推逆状态。
    final before = repo.document.clone();
    _restoreEditSnapshot(target);
    return commitApplied(
      before,
      afterSuccess: () async {
        await rescheduleReminders();
        await _refreshCalendar();
        // 撤销/重做入口的状态在副作用之后才定下来，补一次通知。
        notifyStateChanged();
      },
    );
  }

  Future<bool> undoLastEdit() async {
    final entry = _editHistory.takeUndo();
    if (entry == null) return false;
    final ok = await _applyEditSnapshot(entry.before);
    if (!ok) {
      _editHistory.restoreUndo(entry);
      return false;
    }
    _editHistory.pushRedo(entry);
    notifyListeners();
    return true;
  }

  Future<bool> redoLastEdit() async {
    final entry = _editHistory.takeRedo();
    if (entry == null) return false;
    final ok = await _applyEditSnapshot(entry.after);
    if (!ok) {
      _editHistory.restoreRedo(entry);
      return false;
    }
    _editHistory.pushUndo(entry);
    notifyListeners();
    return true;
  }

  /// 将声明式插件输出写回本地保险库；保留真实类成员以支持测试/宿主覆写，
  /// 具体事务实现位于同库 app_state_import_part.dart。
  Future<DeclarativeWritebackResult> applyDeclarativeImport({
    required String sourceId,
    required Map<String, Object?> outputs,
    bool dryRun = true,
  }) => _applyDeclarativeImportImpl(
    sourceId: sourceId,
    outputs: outputs,
    dryRun: dryRun,
  );

  /// 调课记录的原时间，用于在详情里说明「这节是从哪调来的」。
  ///
  /// 返回 (原星期, 原始节, 原结束节, 起始周, 是否该周及之后)。
  /// 不是调课记录或格式对不上时返回 null。
  (int, int, int, int, bool)? originOfAdjusted(CourseSession session) =>
      _courseQueries.originOfAdjusted(session);

  /// 数据被外部改过之后，让界面重建一次。
  ///
  /// 调试页注入演示数据时会用到——它直接往 document 里塞记录，
  /// 绕过了 AppState 的正常写入路径，所以得手动通知一次。
  void refreshUi() => notifyListeners();

  /// 供同库扩展/part 内偏好方法使用的公开通知入口。
  void notifyStateChanged() => notifyListeners();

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

  // ── 培养方案 / 学分统计 ──────────────────────────────

  /// 培养方案里的全部课程（含未修的）；保留真实类成员以支持测试/宿主覆写，
  /// 其余学分统计 getters 位于同库 app_state_academic_getters_part.dart。
  List<PlanCourse> get planCourses =>
      _repository?.document.planCourses ?? const [];

  /// 当前强调色。
  ///
  /// 从 MD3 色板取，不再读设置里的 accentColor 字段
  ///（那个字段在 v2.0 之后已废弃并删除）。
  Color get accentColor => AppTheme.accent;

  StudentProfile get profile =>
      _repository?.document.profile ?? const StudentProfile();

  List<SourceAccount> get sources => _repository?.document.sources ?? const [];

  bool get hasTimetable => _courseQueries.hasTimetable;

  /// 某周某天的课程，已按节次排序。
  /// 指定周次的某天课程。
  ///
  /// 翻页动画需要同时渲染相邻两周，所以不能只读 _selectedWeek。
  List<CourseSession> sessionsAtWeek(int week, int weekday) =>
      _courseQueries.sessionsAtWeek(week, weekday);

  /// 按学期读取课表时段（内部查询入口）。
  ///
  /// 课表写回按 `semesterId` 分档后，历史学期可查但不进入当前学期视图；
  /// 当前学期的渲染路径仍然走 [sessionsAtWeek]。
  List<CourseSession> sessionsForSemester(String semesterId) =>
      _courseQueries.sessionsForSemester(semesterId);

  /// 按学期读某周某天的课表时段，口径与 [sessionsAtWeek] 一致（含调课）。
  List<CourseSession> sessionsAtWeekForSemester(
    String semesterId,
    int week,
    int weekday,
  ) => _courseQueries.sessionsAtWeekForSemester(semesterId, week, weekday);

  List<CourseSession> sessionsAt(int weekday) =>
      _courseQueries.sessionsAt(weekday);

  List<CourseSession> get todaySessions => _todayScheduleQueries.todaySessions;

  List<UpcomingClass> remainingClassesToday(DateTime now) =>
      _todayScheduleQueries.remainingClassesToday(now);

  Course? courseOf(CourseSession session) => _courseQueries.courseOf(session);

  /// 从所有已缓存学期找最近一次开课，同一时间的冲突课一起展示。
  List<UpcomingClass> nextClasses({DateTime? now}) =>
      _nextClassQueries.nextClasses(now: now);

  List<Semester> get semesters => _repository?.semesters ?? const [];

  AcademicStats get currentStats => _gradeExamQueries.currentStats;

  AcademicStats get cumulativeStats => _gradeExamQueries.cumulativeStats;

  /// 按学期取统计。[semesterId] 为 null 表示全部修读记录。
  AcademicStats statsFor(String? semesterId) =>
      _gradeExamQueries.statsFor(semesterId);

  /// 按学期取成绩列表。[semesterId] 为 null 表示全部。
  List<GradeRecord> gradesFor(String? semesterId) =>
      _gradeExamQueries.gradesFor(semesterId);

  /// 所有**真的有成绩**的学期，按时间倒序。用于成绩页的学期下拉。
  List<Semester> get semestersWithGrades =>
      _gradeExamQueries.semestersWithGrades;

  /// 按学期取考试。[semesterId] 为 null 表示全部。
  List<ExamRecord> examsFor(String? semesterId) =>
      _gradeExamQueries.examsFor(semesterId);

  /// 所有**真的有考试**的学期，按时间倒序。
  List<Semester> get semestersWithExams => _gradeExamQueries.semestersWithExams;

  List<GradeRecord> get grades => _gradeExamQueries.grades;

  List<ExamRecord> get exams => _gradeExamQueries.exams;

  /// 未来 21 天及正在进行的考试。
  List<ExamRecord> get upcomingExams => _gradeExamQueries.upcomingExams;

  List<SessionConflict> get conflicts => _courseQueries.conflicts;

  // ───────────────────────────────────────────────────────────
  // 操作
  // ───────────────────────────────────────────────────────────

  void selectWeek(int week) => _timetableCommands.selectWeek(week);

  void nextWeek() => selectWeek(selectedWeek + 1);

  void prevWeek() => selectWeek(selectedWeek - 1);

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

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _startupTimer?.cancel();
    _updateCheckTimer?.cancel();
    _widgetUpdateTimer?.cancel();
    _liveUpdateTimer?.cancel();
    unawaited(PlatformBridge.stopLiveUpdate());
    _pluginBackgroundScheduler?.stop();
    _pluginBackgroundScheduler = null;
    _releasePluginStore();
    _pluginSessionsRestored = false;
    _pluginSessionStore = null;
    _pluginSessionMemory.clear();
    _pluginSessionTransport?.close();
    _pluginSessionTransport = null;
    _vault?.dispose();
    super.dispose();
  }
}

Future<void> _refreshSchoolProfilesQuietly(PluginStoreService store) async {
  try {
    await store.refreshSchoolProfiles();
  } catch (_) {
    // 档案刷新失败不应阻断首屏或其他插件；下次插件变更会再次重建。
  }
}

/// 把内核开关覆盖写入加密保险库设置，保存失败以异常交回内核回滚。
class _VaultPluginFlagStore implements FlagStore {
  _VaultPluginFlagStore(this._state);

  final AppState _state;

  @override
  Map<String, bool> read() =>
      Map.of(_state._repository?.document.settings.pluginFlags ?? const {});

  @override
  Future<void> write(Map<String, bool> overrides) async {
    final saved = await _state._savePluginFlags(overrides);
    if (!saved) throw StateError('插件开关保存失败');
  }
}
