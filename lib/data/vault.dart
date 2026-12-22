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

import 'crypto.dart';
import 'device_key_store.dart';
import 'models.dart';

import 'app_settings.dart';
export 'app_settings.dart';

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

  /// 旧版附件/培养方案解析结果的原始 JSON；默认核心不解析其结构，仅原样保留以兼容升级。
  Map<String, dynamic>? pdfPlan;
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
    if (pdfPlan != null) 'pdfPlan': pdfPlan,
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
      pdfPlan: json['pdfPlan'] is Map
          ? Map<String, dynamic>.from(json['pdfPlan'] as Map)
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
