/// 同步引擎：把数据源变成数据。
///
/// ## 关键变化（对齐学校的真实认证方式）
///
/// 学校四套教务系统都没有独立账号密码，统一由 CAS 认证。因此同步不再"逐个系统登录"，
/// 而是：
///
///   1. 从保险库取出 [CampusAccount] 里保存的会话 Cookie；
///   2. **一个会话贯穿全部数据源**——CAS 一次认证后，为每个 service 换票据；
///   3. 逐个系统抓取；
///   4. 把刷新后的 Cookie 回写保险库。
///
/// 这正是"登录一次，短时间内畅行无阻"的实现方式。
library;

import '../auth/unified_auth.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../data/vault.dart';
import '../fetch/adapter.dart';
import '../fetch/registry.dart';
import '../debug/debug_recorder.dart';
import '../net/session.dart';
import 'sync_changes.dart';
import 'document_checkpoint.dart';

/// 同步进度。
class SyncProgress {
  const SyncProgress({
    required this.sourceId,
    required this.sourceLabel,
    required this.progress,
    required this.message,
    this.index = 0,
    this.total = 1,
  });

  final String sourceId;
  final String sourceLabel;
  final double progress;
  final String message;
  final int index;
  final int total;

  /// 总体进度（多个数据源时按数量加权）。
  double get overall => total <= 0 ? progress : (index + progress) / total;
}

/// 单个数据源的同步结果。
class SourceSyncResult {
  const SourceSyncResult({
    required this.sourceId,
    required this.sourceLabel,
    required this.ok,
    this.message,
    this.report,
    this.needsCaptcha = false,
    this.needsLogin = false,
    this.recordCount = 0,
    this.changes = const [],
  });

  final String sourceId;
  final String sourceLabel;
  final bool ok;
  final String? message;
  final MergeReport? report;
  final bool needsCaptcha;

  /// 需要重新走统一身份认证。
  final bool needsLogin;

  final int recordCount;
  final List<SyncChange> changes;
}

/// 整体同步结果。
class SyncOutcome {
  SyncOutcome(this.results);

  final List<SourceSyncResult> results;

  bool get allOk =>
      results.isNotEmpty &&
      results.every((r) => r.ok && (r.report?.warnings.isEmpty ?? true));
  bool get anyOk => results.any((r) => r.ok);

  /// 任意一个结果要求重新登录。
  bool get needsLogin => results.any((r) => r.needsLogin);

  int get totalRecords => results.fold(0, (a, r) => a + r.recordCount);

  int get changeCount =>
      results.fold(0, (count, result) => count + result.changes.length);

  /// 是否全部因网络不可达而失败。
  ///
  /// 与「会话过期」区分：这种情况下重新登录毫无意义，
  /// 提示应该指向校园网 / atrust，而不是手机号验证。
  bool get offline =>
      results.isNotEmpty &&
      results.every((r) => !r.ok) &&
      results.every(
        (r) =>
            (r.message ?? '').contains('校园网') ||
            (r.message ?? '').contains('atrust') ||
            (r.message ?? '').contains('连不上'),
      );

  String get summary {
    if (results.isEmpty) return '没有启用的数据源';
    if (offline) return '连不上学校服务器，请确认已连校园网或开启 atrust';
    if (needsLogin) return '登录状态已失效，请重新验证手机号';
    final ok = results.where((r) => r.ok).length;
    if (ok == results.length) {
      if (!allOk) return '部分数据未取到，读取 $totalRecords 条记录，$changeCount 项变更';
      return '同步完成，读取 $totalRecords 条记录，$changeCount 项变更';
    }
    if (ok == 0) return '同步失败：${results.first.message ?? "未知错误"}';
    return '$ok/${results.length} 个数据源同步成功，共 $totalRecords 条记录';
  }
}

class SyncEngine {
  SyncEngine({required this.vault, AdapterRegistry? registry})
    : _registry = registry ?? AdapterRegistry.instance {
    registerBuiltinAdapters(_registry);
  }

  final Vault vault;
  final AdapterRegistry _registry;

  Repository? get repo {
    final doc = vault.document;
    return doc == null ? null : Repository(doc);
  }

  /// 用保险库里保存的 Cookie 构造会话。
  static AcademicSession sessionFrom(CampusAccount campus) {
    final jar = CookieJar();
    if (campus.cookies.isNotEmpty) {
      jar.loadJson(campus.cookies);
    }
    final session = AcademicSession(jar: jar);
    // debug 版把全部往返记录到外部目录，正式版这里什么也不做。
    DebugRecorder.attach(session);
    return session;
  }

  /// 把会话 Cookie 回写保险库。
  Future<void> persistSession(AcademicSession session, {String? phone}) async {
    final doc = vault.document;
    if (doc == null) return;
    doc.campus = doc.campus.copyWith(
      phone: phone ?? doc.campus.phone,
      cookies: session.jar.toJson(),
      lastAuthAt: DateTime.now(),
    );
    await vault.save();
  }

  /// 保存保险库，失败时记录下来而不是静默吞掉。
  ///
  /// 之前这里有 4 处 `try { await vault.save(); } catch (_) {}`，
  /// 保存失败时界面照样显示「同步完成」，但数据根本没落盘——
  /// 用户下次打开就发现白同步了。这类静默失败最难排查。
  ///
  /// 现在失败会：记一条 warning 给上层展示，并在 debug 下打印原因。
  /// 返回值表示是否保存成功。
  Future<bool> _saveOrWarn(
    List<String> warnings, {
    String context = '保存数据',
  }) async {
    if (!vault.isUnlocked) return false;
    try {
      await vault.save();
      return true;
    } catch (e, st) {
      warnings.add('$context失败：$e');
      assert(() {
        // ignore: avoid_print
        print('[vault] $context 失败: $e\n$st');
        return true;
      }());
      return false;
    }
  }

  /// 同步单个数据源。
  Future<SourceSyncResult> syncSource(
    SourceAccount account, {
    Semester? semester,
    AcademicSession? session,
    CaptchaPrompt? onCaptcha,
    void Function(SyncProgress)? onProgress,
    int index = 0,
    int total = 1,
    SyncScope scope = SyncScope.full,
  }) async {
    final label = account.label;
    void report(double p, String msg) {
      try {
        onProgress?.call(
          SyncProgress(
            sourceId: account.id,
            sourceLabel: label,
            progress: p.clamp(0, 1),
            message: msg,
            index: index,
            total: total,
          ),
        );
      } catch (e) {
        // 进度回调属于界面通知，失败不应中断同步或把已保存结果标成失败。
        assert(() {
          // ignore: avoid_print
          print('[sync] 进度回调失败: $e');
          return true;
        }());
      }
    }

    SourceSyncResult stale() => SourceSyncResult(
      sourceId: account.id,
      sourceLabel: label,
      ok: false,
      message: '本地数据已切换，请重新同步',
    );

    final repository = repo;
    if (repository == null) {
      return SourceSyncResult(
        sourceId: account.id,
        sourceLabel: label,
        ok: false,
        message: '保险库已锁定',
      );
    }

    final activeSession = session ?? sessionFrom(repository.document.campus);
    final ownSession = session == null;
    SyncDocumentCheckpoint? pendingMerge;

    try {
      final adapter = _registry.create(account.kind);

      report(0.05, '校验统一身份认证');
      final auth = UnifiedAuthService(session: activeSession);
      final ensured = await auth.ensureService(adapter.casService);
      if (!identical(vault.document, repository.document)) {
        return stale();
      }
      if (!ensured.ok) {
        // 网络不通时不要引导用户重新登录——重登也没用，
        // 只会白费一条短信验证码。给一条能直接解决问题的提示。
        if (ensured.offline) {
          report(1.0, '网络不可达');
          return SourceSyncResult(
            sourceId: account.id,
            sourceLabel: label,
            ok: false,
            message: ensured.message ?? '连不上学校服务器，请检查校园网',
          );
        }
        // 认证失败发生在抓取前，也要更新旧的成功标记。保留历史成功时间。
        repository.upsertSource(
          account.copyWith(
            status: SyncStatus.authRequired,
            lastError: '需要重新验证手机号',
          ),
        );
        final saved = await _saveOrWarn([], context: '保存认证状态');
        if (!saved) repository.upsertSource(account);
        if (!identical(vault.document, repository.document)) return stale();
        report(1.0, '需要重新登录');
        return SourceSyncResult(
          sourceId: account.id,
          sourceLabel: label,
          ok: false,
          message: ensured.message ?? '登录状态已失效',
          needsLogin: true,
        );
      }

      report(0.35, '抓取数据');
      final ctx = FetchContext(
        account: account,
        session: activeSession,
        onCaptcha: onCaptcha,
        onProgress: (p, m) => report(0.35 + p * 0.55, m),
      );
      final bundle = await adapter.fetchAll(
        ctx,
        semester: semester,
        scope: scope,
      );

      report(0.92, '合并数据');

      // 等待网络期间可能已经锁定或导入了另一份数据。
      if (!identical(vault.document, repository.document)) {
        return stale();
      }
      if (bundle.isEmpty && !bundle.confirmedEmpty) {
        final checkpoint = SyncDocumentCheckpoint.capture(repository.document);
        repository.upsertSource(
          account.copyWith(
            status: SyncStatus.partial,
            lastError: '本次未取到新数据，已保留上次结果',
          ),
        );
        final saved = await _saveOrWarn([], context: '保存同步状态');
        if (!saved || !identical(vault.document, repository.document)) {
          checkpoint.restore(repository.document);
          repository.invalidateIndex();
        }
        if (!identical(vault.document, repository.document)) {
          return stale();
        }
        report(1.0, '未取到新数据');
        return SourceSyncResult(
          sourceId: account.id,
          sourceLabel: label,
          ok: false,
          message: '本次未取到新数据，已保留上次结果',
          recordCount: 0,
        );
      }

      // 轻量抓取没有取校历，推算日期不能覆盖本地校历或用户设置。
      if (scope != SyncScope.full || account.kind == SourceKind.aexp) {
        final known = repository.document.semesters.map((s) => s.id).toSet();
        bundle.semesters.removeWhere((s) => known.contains(s.id));
      }
      final checkpoint = SyncDocumentCheckpoint.capture(repository.document);
      pendingMerge = checkpoint;
      final before = SyncSnapshot.capture(repository.document, account.id);
      final mergeReport = bundle.isEmpty
          ? null
          : repository.merge(bundle, sourceId: account.id);
      final changes = before.changesTo(
        SyncSnapshot.capture(repository.document, account.id),
      );
      final partial = bundle.warnings.isNotEmpty;
      repository.upsertSource(
        account.copyWith(
          status: partial ? SyncStatus.partial : SyncStatus.success,
          lastSyncAt: partial ? null : DateTime.now(),
          lastError: partial ? '部分数据未取到，请查看同步详情' : null,
          clearError: !partial,
        ),
      );

      // 回写会话（可能刷新了业务系统的 Cookie）。
      final doc = vault.document!;
      doc.campus = doc.campus.copyWith(cookies: activeSession.jar.toJson());
      final saved = await _saveOrWarn(bundle.warnings, context: '保存同步结果');
      pendingMerge = null;

      if (!identical(vault.document, repository.document)) {
        checkpoint.restore(repository.document);
        repository.invalidateIndex();
        return stale();
      }
      if (!saved) {
        checkpoint.restore(repository.document);
        repository.invalidateIndex();
        repository.upsertSource(
          account.copyWith(
            status: SyncStatus.failed,
            lastError: '保存同步结果失败，请重试',
          ),
        );
      }
      report(1.0, saved ? '完成' : '保存失败');
      return SourceSyncResult(
        sourceId: account.id,
        sourceLabel: label,
        ok: saved,
        message: saved
            ? (changes.isEmpty ? '课表、成绩和考试无变化' : '${changes.length} 项变更')
            : '保存同步结果失败，请重试',
        report: mergeReport,
        recordCount: saved ? bundle.totalRecords : 0,
        changes: saved ? changes : const [],
      );
    } catch (e) {
      final message = e is FetchException ? e.message : e.toString();
      final needsLogin =
          e is FetchException &&
          (e.kind == FetchErrorKind.forbidden || e.kind == FetchErrorKind.auth);
      final rollback = pendingMerge;
      pendingMerge = null;
      if (rollback != null) {
        rollback.restore(repository.document);
        repository.invalidateIndex();
      }
      if (identical(vault.document, repository.document)) {
        final statusCheckpoint = SyncDocumentCheckpoint.capture(
          repository.document,
        );
        repository.upsertSource(
          account.copyWith(
            status: needsLogin ? SyncStatus.authRequired : SyncStatus.failed,
            lastError: message,
          ),
        );
        final saved = await _saveOrWarn([], context: '保存失败状态');
        if (!saved || !identical(vault.document, repository.document)) {
          statusCheckpoint.restore(repository.document);
          repository.invalidateIndex();
        }
      }
      return SourceSyncResult(
        sourceId: account.id,
        sourceLabel: label,
        ok: false,
        message: message,
        needsLogin: needsLogin,
      );
    } finally {
      if (ownSession) activeSession.close();
    }
  }

  /// 同步所有启用的数据源。全部数据源共享同一个认证会话。
  Future<SyncOutcome> syncAll({
    Semester? semester,
    CaptchaPrompt? onCaptcha,
    void Function(SyncProgress)? onProgress,
    SyncScope scope = SyncScope.full,
  }) async {
    // 每轮同步换一组随机浏览器标识。
    //
    // 整轮复用同一组：CAS 认证会种 Cookie，同一会话内换 UA
    // 会让部分系统判定会话异常。随机只在「每轮开始时」发生。
    CasConfig.rollUserAgents();

    final repository = repo;
    if (repository == null) {
      return SyncOutcome([
        const SourceSyncResult(
          sourceId: '',
          sourceLabel: '保险库',
          ok: false,
          message: '保险库已锁定，请先解锁',
        ),
      ]);
    }

    final targets = repository.document.sources
        .where((s) => s.enabled && scope.includes(s.kind))
        .toList();
    if (targets.isEmpty) return SyncOutcome(const []);

    final session = sessionFrom(repository.document.campus);
    final results = <SourceSyncResult>[];
    try {
      for (var i = 0; i < targets.length; i++) {
        if (!identical(vault.document, repository.document)) break;
        final result = await syncSource(
          targets[i],
          semester: semester,
          session: session,
          onCaptcha: onCaptcha,
          onProgress: onProgress,
          index: i,
          total: targets.length,
          scope: scope,
        );
        results.add(result);
        if (!identical(vault.document, repository.document)) break;
      }
    } finally {
      // 统一回写一次最新会话。
      if (identical(vault.document, repository.document)) {
        final doc = vault.document;
        if (doc != null) {
          final previousCampus = doc.campus;
          doc.campus = doc.campus.copyWith(cookies: session.jar.toJson());
          final saved = await _saveOrWarn([], context: '保存会话');
          if (!saved && identical(vault.document, repository.document)) {
            doc.campus = previousCampus;
          }
        }
      }
      session.close();
    }
    return SyncOutcome(results);
  }
}
