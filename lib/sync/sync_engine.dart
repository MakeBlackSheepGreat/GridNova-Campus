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
}

/// 整体同步结果。
class SyncOutcome {
  SyncOutcome(this.results);

  final List<SourceSyncResult> results;

  bool get allOk => results.isNotEmpty && results.every((r) => r.ok);
  bool get anyOk => results.any((r) => r.ok);

  /// 任意一个结果要求重新登录。
  bool get needsLogin => results.any((r) => r.needsLogin);

  int get totalRecords => results.fold(0, (a, r) => a + r.recordCount);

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
    if (ok == results.length) return '同步完成，共 $totalRecords 条记录';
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
    bool full = true,
  }) async {
    final label = account.label;
    void report(double p, String msg) {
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
    }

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

    try {
      final adapter = _registry.create(account.kind);

      report(0.05, '校验统一身份认证');
      final auth = UnifiedAuthService(session: activeSession);
      final ensured = await auth.ensureService(adapter.casService);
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
        full: full,
      );

      report(0.92, '合并数据');

      // 抓取结果为空时**绝不合并**。
      //
      // merge 会先按 sourceId 清掉旧记录再写入，所以拿一份空 bundle 去合并，
      // 等于把上次同步成功的数据整片删掉——一次网络抖动就会清空课表。
      // 这里宁可保留旧数据，只把状态标成"部分成功"。
      if (bundle.isEmpty) {
        repository.upsertSource(
          account.copyWith(
            status: SyncStatus.partial,
            lastError: '本次未取到新数据，已保留上次结果',
          ),
        );
        await _saveOrWarn([], context: '保存同步状态');
        report(1.0, '未取到新数据');
        return SourceSyncResult(
          sourceId: account.id,
          sourceLabel: label,
          ok: false,
          message: '本次未取到新数据，已保留上次结果',
          recordCount: 0,
        );
      }

      final mergeReport = repository.merge(bundle, sourceId: account.id);
      repository.upsertSource(
        account.copyWith(
          status: SyncStatus.success,
          lastSyncAt: DateTime.now(),
          clearError: true,
        ),
      );

      // 回写会话（可能刷新了业务系统的 Cookie）。
      final doc = vault.document!;
      doc.campus = doc.campus.copyWith(cookies: activeSession.jar.toJson());
      final saved = await _saveOrWarn(bundle.warnings, context: '保存同步结果');

      report(1.0, '完成');
      return SourceSyncResult(
        sourceId: account.id,
        sourceLabel: label,
        ok: true,
        message: saved
            ? mergeReport.summary
            : '${mergeReport.summary}（但保存失败，数据未落盘）',
        report: mergeReport,
        recordCount: mergeReport.totalAdded,
      );
    } catch (e) {
      final message = e is FetchException ? e.message : e.toString();
      final needsLogin =
          e is FetchException &&
          (e.kind == FetchErrorKind.forbidden || e.kind == FetchErrorKind.auth);
      if (vault.isUnlocked) {
        repository.upsertSource(
          account.copyWith(
            status: needsLogin ? SyncStatus.authRequired : SyncStatus.failed,
            lastError: message,
          ),
        );
        await _saveOrWarn([], context: '保存失败状态');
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

    /// true = 全量（遍历历史学期），false = 轻量（只抓当前学期）。
    bool full = true,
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
        .where((s) => s.enabled)
        .toList();
    if (targets.isEmpty) return SyncOutcome(const []);

    final session = sessionFrom(repository.document.campus);
    final results = <SourceSyncResult>[];
    try {
      for (var i = 0; i < targets.length; i++) {
        final result = await syncSource(
          targets[i],
          semester: semester,
          session: session,
          onCaptcha: onCaptcha,
          onProgress: onProgress,
          index: i,
          total: targets.length,
          full: full,
        );
        results.add(result);
        if (!vault.isUnlocked) break;
      }
    } finally {
      // 统一回写一次最新会话。
      if (vault.isUnlocked) {
        final doc = vault.document;
        if (doc != null) {
          doc.campus = doc.campus.copyWith(cookies: session.jar.toJson());
          await _saveOrWarn([], context: '保存会话');
        }
      }
      session.close();
    }
    return SyncOutcome(results);
  }
}
