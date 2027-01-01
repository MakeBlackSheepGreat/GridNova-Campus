part of 'app_state.dart';

/// 会话被宿主中止的原因。区分「凭据过期」与「插件侧原因」，界面据此给出
/// 可执行提示，而不是让登录态无声消失。
enum _PluginSessionBlock {
  none,
  uninstalled,
  disabled,
  permissionChanged,
  noOrigins,
}

class _PluginSessionMemory {
  const _PluginSessionMemory({
    required this.maskedIdentifier,
    required this.activatedAt,
    required this.expiresAt,
    required this.pendingVerification,
    this.block = _PluginSessionBlock.none,
  });

  final String maskedIdentifier;
  final DateTime activatedAt;
  final DateTime expiresAt;
  final bool pendingVerification;
  final _PluginSessionBlock block;

  bool get isBlocked => block != _PluginSessionBlock.none;

  bool isExpired(DateTime now) => !expiresAt.isAfter(now);

  _PluginSessionMemory copyWith({
    bool? pendingVerification,
    _PluginSessionBlock? block,
  }) => _PluginSessionMemory(
    maskedIdentifier: maskedIdentifier,
    activatedAt: activatedAt,
    expiresAt: expiresAt,
    pendingVerification: pendingVerification ?? this.pendingVerification,
    block: block ?? this.block,
  );
}

class _PluginSessionBinding {
  const _PluginSessionBinding({
    required this.publisherKeyId,
    required this.source,
    required this.fingerprint,
    required this.allowedOrigins,
  });

  final String publisherKeyId;

  /// 已归一的来源身份（本地包恒为 `local://bundle`），仅用于展示与诊断，
  /// 不参与会话身份判定。
  final String source;

  /// 会话身份指纹：只覆盖插件 id 与发布者密钥。
  final String fingerprint;
  final Set<String> allowedOrigins;
}

/// 一次身份探测的结果：可用时带绑定，不可用时带原因。
class _PluginSessionProbe {
  const _PluginSessionProbe({this.binding, this.block = _PluginSessionBlock.none});

  final _PluginSessionBinding? binding;
  final _PluginSessionBlock block;

  bool get usable => binding != null && block == _PluginSessionBlock.none;
}

enum _PluginSessionDecision { restore, suspend, delete }

Future<void> restorePluginSessionsFor(AppState state) =>
    state.restorePluginSessions();

Future<void> reconcilePluginSessionsFor(AppState state) =>
    state.reconcilePluginSessions();

Future<void> refreshPluginTransportPolicyFor(AppState state) =>
    state.refreshPluginTransportPolicy();

Future<void> resetPluginSessionsForVaultChange(AppState state) =>
    state.resetPluginSessionsForVaultChange();

void clearPluginSessionRuntimeFor(AppState state) =>
    state.clearPluginSessionRuntime();

Future<void> handlePluginSessionCookieChangeFor(
  AppState state,
  String sessionKey,
) => state.handlePluginSessionCookieChange(sessionKey);

extension AppStatePluginSessionPart on AppState {
  /// 按已安装、已启用、当前授权有效的插件范围重建 TLS 例外策略。
  ///
  /// 每次重建先落严格策略并关闭例外会话客户端，再异步读取商店与授权记录。
  /// 只有插件、发布者、来源、完整权限快照全部与记录匹配的精确源才会重新进入
  /// 策略；任何一步失败都保持严格校验。
  Future<void> refreshPluginTransportPolicy() {
    final future = _refreshPluginTransportPolicy();
    _pluginTransportPolicyRefresh = future;
    return future;
  }

  @visibleForTesting
  Future<void> get pluginTransportPolicyPendingRefresh =>
      _pluginTransportPolicyRefresh ?? Future<void>.value();

  Future<void> _refreshPluginTransportPolicy() async {
    if (_disposed) return;
    final transport = _pluginSessionTransport;
    if (transport == null) return;
    final generation = ++_pluginTransportPolicyRevision;
    final previousSessions = _pluginTransportPolicySessions;

    // 先失败关闭，避免停用、卸载或撤回授权后的异步重建窗口继续复用旧连接。
    transport.updateTlsExceptionPolicy(HostTlsExceptionPolicy.strict);

    final store = _pluginStore ?? _pluginStoreOverride;
    if (store == null) {
      _pluginTransportPolicySessions = const {};
      return;
    }

    final approvedBySession = <String, Set<String>>{};
    final exceptionsBySession = <String, Set<String>>{};
    final activeSessions = <String>{};
    try {
      final installed = await store.listInstalled();
      for (final item in installed) {
        if (generation != _pluginTransportPolicyRevision || _disposed) return;
        if (!item.enabled) continue;
        final ExternalPlugin plugin;
        try {
          plugin = await store.describeInstalled(item.pluginId);
        } catch (_) {
          continue;
        }
        final publisherKeyId = plugin.publisherKeyId?.trim() ?? '';
        final source = plugin.source?.trim() ?? '';
        final permissions = plugin.manifest.permissions;
        if (publisherKeyId.isEmpty || source.isEmpty || permissions.isEmpty) {
          continue;
        }
        var authorized = false;
        try {
          authorized = await store.consentStore.hasRuntimeAuthorization(
            pluginId: plugin.manifest.id,
            publisherKeyId: publisherKeyId,
            source: source,
            permissions: permissions,
          );
        } catch (_) {
          authorized = false;
        }
        if (!authorized) continue;

        final approvedOrigins = networkRequestOrigins(permissions);
        if (approvedOrigins.isEmpty) continue;
        final exceptions = await store.consentStore.tlsExceptionOriginsFor(
          pluginId: plugin.manifest.id,
          publisherKeyId: publisherKeyId,
          source: source,
          permissions: permissions,
        );
        if (generation != _pluginTransportPolicyRevision || _disposed) return;
        final sessionKey = '${plugin.manifest.id}#session';
        activeSessions.add(sessionKey);
        approvedBySession[sessionKey] = approvedOrigins;
        if (exceptions.isNotEmpty) exceptionsBySession[sessionKey] = exceptions;
      }
    } catch (_) {
      if (generation == _pluginTransportPolicyRevision && !_disposed) {
        transport.updateTlsExceptionPolicy(HostTlsExceptionPolicy.strict);
        _pluginTransportPolicySessions = const {};
      }
      return;
    }
    if (generation != _pluginTransportPolicyRevision || _disposed) return;

    try {
      transport.updateTlsExceptionPolicy(
        HostTlsExceptionPolicy.forSessions(
          approvedOriginsBySession: approvedBySession,
          exceptionsBySession: exceptionsBySession,
        ),
      );
      _pluginTransportPolicySessions = Set.unmodifiable(activeSessions);
    } catch (_) {
      transport.updateTlsExceptionPolicy(HostTlsExceptionPolicy.strict);
      _pluginTransportPolicySessions = const {};
    }
    for (final sessionKey in previousSessions.difference(activeSessions)) {
      transport.clearSession(sessionKey);
    }
  }

  /// 当前安装范围内是否已保存某个精确源的自签证书例外。
  Future<bool> hasPluginTlsException(String pluginId, String origin) async {
    final store = _pluginStore ?? _pluginStoreOverride;
    if (store == null) return false;
    final plugin = await store.describeInstalled(pluginId);
    final normalized = normalizeHttpsOrigin(origin);
    return store.consentStore.hasTlsExceptionConsent(
      pluginId: pluginId,
      publisherKeyId: plugin.publisherKeyId,
      source: plugin.source,
      permissions: plugin.manifest.permissions,
      origin: normalized,
    );
  }

  /// 在插件仍启用且当前安装范围已获运行授权时，保存单个精确源的 TLS 例外。
  ///
  /// 这是供用户确认后调用的持久化接口；普通网络请求不调用它，也不会因此弹窗。
  Future<bool> authorizePluginTlsException(
    String pluginId,
    String origin,
  ) async {
    final store = _pluginStore ?? _pluginStoreOverride;
    if (store == null || _disposed) return false;
    final normalized = normalizeHttpsOrigin(origin);
    final binding = await _resolvePluginBinding(
      store,
      pluginId,
      requireConsent: true,
    );
    if (binding == null) return false;
    final plugin = await store.describeInstalled(pluginId);
    final permissions = plugin.manifest.permissions;
    if (!networkRequestOrigins(permissions).contains(normalized)) return false;
    await store.consentStore.rememberTlsExceptionConsent(
      pluginId: pluginId,
      publisherKeyId: binding.publisherKeyId,
      source: binding.source,
      permissions: permissions,
      origin: normalized,
    );
    await refreshPluginTransportPolicy();
    return !_disposed &&
        pluginSessionTransport.tlsExceptionPolicy
            .originsForSession('$pluginId#session')
            .contains(normalized);
  }

  /// 撤回单个精确源的 TLS 例外，并立即重建为严格策略。
  Future<void> revokePluginTlsException(String pluginId, String origin) async {
    final store = _pluginStore ?? _pluginStoreOverride;
    if (store == null) return;
    final normalized = normalizeHttpsOrigin(origin);
    try {
      final plugin = await store.describeInstalled(pluginId);
      await store.consentStore.revokeTlsExceptionConsent(
        pluginId: pluginId,
        publisherKeyId: plugin.publisherKeyId,
        source: plugin.source,
        permissions: plugin.manifest.permissions,
        origin: normalized,
      );
    } finally {
      await refreshPluginTransportPolicy();
    }
  }

  /// 仅进程内或安全恢复的脱敏认证状态；待验证态不显示已登录。
  ///
  /// 被宿主中止（插件停用、授权范围变化）时 `authState` 仍为 `signedOut`
  /// ——制品据此展示登录卡；中止原因通过 [authBlockReason] 与
  /// [authBlockedText] 单独给出，避免把「需要重新确认权限」误报成「登录过期」。
  Map<String, Object?> pluginSessionFields(String pluginId) {
    final entry = _pluginSessionMemory[pluginId];
    final now = _pluginSessionNow();
    if (entry == null) {
      return const {
        'authState': 'signedOut',
        'authPhoneMasked': '',
        // A-05：基准 _ago(null) 返回「尚未」；未登录时账号行只显示「尚未登录」，
        // 这里给同一口径，避免制品拿空串拼出「校园统一身份 · 认证」。
        'authLastAtText': '尚未',
        'authLastAtIso': '',
        'needsReauth': false,
        'sessionRestorePending': false,
        'authBlockReason': '',
        'authBlockedText': '',
        'authenticated': '',
      };
    }
    final expired = entry.isExpired(now);
    final blocked = entry.isBlocked;
    final signedIn = !expired && !blocked && !entry.pendingVerification;
    return {
      'authState': signedIn
          ? 'signedIn'
          : (blocked
                ? 'signedOut'
                : (expired || entry.pendingVerification
                      ? 'reauthRequired'
                      : 'signedOut')),
      'authPhoneMasked': entry.maskedIdentifier,
      'authLastAtText': _formatRelativeSessionTime(entry.activatedAt, now),
      'authLastAtIso': entry.activatedAt.toIso8601String(),
      'needsReauth': !blocked && (expired || entry.pendingVerification),
      'sessionRestorePending': entry.pendingVerification && !expired,
      'authBlockReason': blocked ? entry.block.name : '',
      'authBlockedText': _pluginSessionBlockText(entry.block),
      'authenticated': signedIn ? '1' : '',
    };
  }

  /// 声明式页面通用上下文：当前学期、推荐同步模式与上次同步时间。
  Map<String, Object?> pluginHostContext(String pluginId) {
    final current = semester;
    final last = _repository?.document.lastSuccessfulSyncAt;
    return {
      ...pluginSessionFields(pluginId),
      'activeSemesterId': current?.id ?? '',
      'activeSemesterName': current?.name ?? '',
      'activeSemesterStartDate': current == null
          ? ''
          : _formatIsoDate(current.startDate),
      'activeSemesterTotalWeeks': current?.totalWeeks ?? 20,
      'recommendedFull': _recommendedFull,
      'hasSuccessfulSync': last != null,
      // G-04：基准要求「设置里关掉下拉刷新时，页面下拉什么都不做」。插件页拿不到
      // 设置值就写不出这个开关；把它放进宿主上下文，插件用 `pullRefreshSkipField`
      // 指向本字段即可静默跳过。
      'pullToRefresh': pullToRefresh,
      'lastSuccessfulSyncText': last == null
          ? '暂无成功同步记录'
          : '上次同步成功 ${_formatLocalMinute(last)}',
      'lastSuccessfulSyncAt': last?.toIso8601String() ?? '',
      // 校历页的「点学期卡看月历」需要月份入参；宿主此前不提供这个变量，
      // 导致插件 pickMonth 流程第一步就缺输入、点击后没有任何变化。
      // 用当前学期开学月作为默认月份（YYYY-MM），没有学期时回落到本月。
      'calendarMonth': _currentCalendarMonth(current, DateTime.now()),
      // A-17：源卡需要「上次成功 N 分钟前」独立行。按源暴露一份文本，
      // 变量名用 lastSuccess_<id>，旧记录的 kind 值也兼容。
      ..._perSourceLastSuccessTexts(),
    };
  }

  String _currentCalendarMonth(Semester? semester, DateTime now) {
  // 校历默认看「当前月」，而不是学期开学月——开学月通常是几个月前，
  // 一进来看到 8 月容易让人以为校历停在过去。
  final source = now;
  String two(int value) => value.toString().padLeft(2, '0');
  return '${source.year.toString().padLeft(4, '0')}-${two(source.month)}';
}

Map<String, Object?> _perSourceLastSuccessTexts() {
    final now = DateTime.now();
    final out = <String, Object?>{};
    for (final source in _repository?.document.sources ?? const <SourceAccount>[]) {
      if (source.lastSyncAt == null) {
        out['lastSuccess_${source.id}'] = '';
        if (source.kind != source.id) out['lastSuccess_${source.kind}'] = '';
        continue;
      }
      final text = '上次成功 ${_formatRelativeSessionTime(source.lastSyncAt, now)}';
      out['lastSuccess_${source.id}'] = text;
      if (source.kind != source.id) out['lastSuccess_${source.kind}'] = text;
    }
    return out;
  }

  /// A-05 口径核对入口：脱敏公式（与源卡渲染同一个函数）。
  @visibleForTesting
  String pluginSessionMaskForTest(String raw) => _maskSessionIdentifier(raw);

  /// A-05 口径核对入口：相对时间文案（null→尚未，超过 24 小时给「N 天前」）。
  @visibleForTesting
  String pluginSessionRelativeTimeForTest(DateTime? at, DateTime now) =>
      _formatRelativeSessionTime(at, now);

  bool get _recommendedFull {
    if (_repository == null) return true;
    return gradesFor(null).isEmpty &&
        examsFor(null).isEmpty &&
        planCourses.isEmpty &&
        courses.isEmpty &&
        sessions.isEmpty;
  }

  Map<String, Object?> activatePluginSession(
    String pluginId,
    String identifier,
  ) {
    final fields = activatePluginSessionInMemory(pluginId, identifier);
    if (!_disposed) {
      unawaited(_enqueueSessionWrite(() => _persistPluginSessionNow(pluginId)));
    }
    return fields;
  }

  Map<String, Object?> activatePluginSessionInMemory(
    String pluginId,
    String identifier,
  ) {
    if (_disposed) return pluginSessionFields(pluginId);
    final now = _pluginSessionNow();
    _pluginSessionMemory[pluginId] = _PluginSessionMemory(
      maskedIdentifier: _maskSessionIdentifier(identifier),
      activatedAt: now,
      expiresAt: now.add(pluginSessionMaxTtl),
      pendingVerification: false,
    );
    return pluginSessionFields(pluginId);
  }

  Future<Map<String, Object?>> activatePluginSessionPersisted(
    String pluginId,
    String identifier,
  ) async {
    activatePluginSession(pluginId, identifier);
    await flushPluginSessionWrites();
    return pluginSessionFields(pluginId);
  }

  Map<String, Object?> verifyPluginSession(String pluginId) {
    final entry = _pluginSessionMemory[pluginId];
    final now = _pluginSessionNow();
    if (entry == null) return pluginSessionFields(pluginId);
    if (entry.isExpired(now)) {
      _markSessionExpired(pluginId, entry);
      return pluginSessionFields(pluginId);
    }
    if (!entry.pendingVerification) return pluginSessionFields(pluginId);
    final transport = _pluginSessionTransport;
    if (transport == null ||
        !transport.hasUnexpiredCookies('$pluginId#session', now: now)) {
      _markSessionExpired(pluginId, entry);
      return pluginSessionFields(pluginId);
    }
    _pluginSessionMemory[pluginId] = entry.copyWith(pendingVerification: false);
    return pluginSessionFields(pluginId);
  }

  Future<Map<String, Object?>> verifyPluginSessionPersisted(
    String pluginId,
  ) async {
    await _pluginSessionWriteTail;
    final entry = _pluginSessionMemory[pluginId];
    final now = _pluginSessionNow();
    if (_disposed || entry == null) return pluginSessionFields(pluginId);
    if (entry.isExpired(now)) {
      _markSessionExpired(pluginId, entry);
      await _removePersistedSession(pluginId);
      return pluginSessionFields(pluginId);
    }
    if (!entry.pendingVerification) return pluginSessionFields(pluginId);
    final transport = _pluginSessionTransport;
    if (transport == null ||
        !transport.hasUnexpiredCookies('$pluginId#session', now: now)) {
      _markSessionExpired(pluginId, entry);
      await _removePersistedSession(pluginId);
      return pluginSessionFields(pluginId);
    }
    final store = _sessionStore();
    final pluginStore = this.pluginStore;
    final vault = _vault;
    if (store == null || pluginStore == null || vault == null) {
      _clearRuntimeSession(pluginId);
      return pluginSessionFields(pluginId);
    }
    final probe = await _probePluginSession(pluginStore, pluginId);
    final binding = await PluginSessionStore.computeVaultBinding(
      vault.directory,
    );
    final records = await store.load();
    final record = records[pluginId];
    if (record == null) {
      _clearRuntimeSession(pluginId);
      return pluginSessionFields(pluginId);
    }
    final legacy =
        probe.usable &&
        record.fingerprint != probe.binding!.fingerprint &&
        await _matchesLegacySessionFingerprint(pluginStore, record);
    final decision = _decideSession(
      record,
      probe: probe,
      vaultBinding: binding,
      now: now,
      legacyFingerprint: legacy,
    );
    if (decision == _PluginSessionDecision.delete) {
      _clearRuntimeSession(pluginId);
      await _removePersistedSession(pluginId);
      return pluginSessionFields(pluginId);
    }
    if (decision == _PluginSessionDecision.suspend) {
      _suspendRuntimeSession(pluginId, record, probe.block);
      return pluginSessionFields(pluginId);
    }
    if (legacy) {
      try {
        await store.put(
          record.copyWith(
            fingerprint: pluginSessionFingerprint(
              pluginId: pluginId,
              publisherKeyId: record.publisherKeyId,
            ),
            source: pluginSourceIdentity(record.source),
          ),
        );
      } catch (_) {}
    }
    _pluginSessionMemory[pluginId] = entry.copyWith(pendingVerification: false);
    return pluginSessionFields(pluginId);
  }

  Map<String, Object?> logoutPluginSessionInMemory(String pluginId) {
    _pluginSessionMemory.remove(pluginId);
    _pluginSessionTransport?.clearSession('$pluginId#session');
    return pluginSessionFields(pluginId);
  }

  Future<Map<String, Object?>> logoutPluginSession(String pluginId) async {
    logoutPluginSessionInMemory(pluginId);
    final store = _sessionStore();
    if (store != null && !_disposed) {
      await _enqueueSessionWrite(() async {
        try {
          await store.remove(pluginId);
        } catch (_) {
          try {
            await store.clear();
          } catch (_) {}
        }
      });
    }
    return pluginSessionFields(pluginId);
  }

  Future<void> flushPluginSessionWrites() => _pluginSessionWriteTail;

  void clearPluginSessionRuntime() {
    _pluginTransportPolicyRevision++;
    _pluginTransportPolicySessions = const {};
    _pluginSessionMemory.clear();
    _pluginSessionTransport?.updateTlsExceptionPolicy(
      HostTlsExceptionPolicy.strict,
    );
    _pluginSessionTransport?.clearAllSessions();
  }

  Future<void> resetPluginSessionsForVaultChange() async {
    _pluginSessionsRestored = true;
    clearPluginSessionRuntime();
    final store = _sessionStore();
    if (store != null) {
      try {
        await store.clear();
      } catch (_) {}
    }
    _pluginSessionStore = null;
  }

  Future<void> restorePluginSessions() async {
    if (_disposed) return;
    final vault = _vault;
    if (vault == null || _vaultState != VaultState.unlocked) return;
    _pluginSessionsRestored = false;
    clearPluginSessionRuntime();
    if (!await PluginSessionStore.hasStoreFile(vault.directory)) {
      _pluginSessionsRestored = true;
      return;
    }
    final store = _sessionStore();
    if (store == null) return;
    final records = await store.load();
    if (records.isEmpty) {
      _pluginSessionsRestored = true;
      return;
    }
    final binding = await PluginSessionStore.computeVaultBinding(
      vault.directory,
    );
    if (binding == null) {
      try {
        await store.clear();
      } catch (_) {}
      _pluginSessionsRestored = true;
      return;
    }
    final pluginStore = this.pluginStore;
    if (pluginStore == null) return;
    final now = _pluginSessionNow();
    final removed = <String>[];
    final migrated = <PluginSessionRecord>[];
    for (final record in records.values) {
      final pluginId = record.pluginId;
      final probe = await _probePluginSession(pluginStore, pluginId);
      final legacy =
          probe.usable &&
          record.fingerprint != probe.binding!.fingerprint &&
          await _matchesLegacySessionFingerprint(pluginStore, record);
      if (probe.usable && !record.expiresAt.isAfter(now)) {
        // 凭据自身过期：留一条只读提示（「登录已过期」），记录照旧清理。
        _pluginSessionMemory[pluginId] = _PluginSessionMemory(
          maskedIdentifier: record.maskedIdentifier,
          activatedAt: record.activatedAt,
          expiresAt: record.expiresAt,
          pendingVerification: false,
        );
        removed.add(pluginId);
        continue;
      }
      final decision = _decideSession(
        record,
        probe: probe,
        vaultBinding: binding,
        now: now,
        legacyFingerprint: legacy,
      );
      if (decision == _PluginSessionDecision.delete) {
        _clearRuntimeSession(pluginId);
        removed.add(pluginId);
        continue;
      }
      if (decision == _PluginSessionDecision.suspend) {
        _suspendRuntimeSession(pluginId, record, probe.block);
        continue;
      }
      final info = probe.binding!;
      final restored = pluginSessionTransport.restorePersistentCookies(
        record.sessionKey,
        record.cookies,
        allowedOrigins: info.allowedOrigins,
        now: now,
      );
      if (restored == 0) {
        _pluginSessionMemory[pluginId] = _PluginSessionMemory(
          maskedIdentifier: record.maskedIdentifier,
          activatedAt: record.activatedAt,
          expiresAt: now,
          pendingVerification: false,
        );
        removed.add(pluginId);
        continue;
      }
      _pluginSessionMemory[pluginId] = _PluginSessionMemory(
        maskedIdentifier: record.maskedIdentifier,
        activatedAt: record.activatedAt,
        expiresAt: record.expiresAt,
        pendingVerification: true,
      );
      if (legacy) migrated.add(record);
    }
    for (final record in migrated) {
      // 旧指纹就地迁移为「插件 id + 发布者」身份，之后不再随升级变化。
      try {
        await store.put(
          record.copyWith(
            fingerprint: pluginSessionFingerprint(
              pluginId: record.pluginId,
              publisherKeyId: record.publisherKeyId,
            ),
            source: pluginSourceIdentity(record.source),
          ),
        );
      } catch (_) {}
    }
    if (removed.isNotEmpty) {
      try {
        await store.removeMany(removed);
      } catch (_) {}
    }
    _pluginSessionsRestored = true;
  }

  Future<void> reconcilePluginSessions() async {
    if (_disposed || !_pluginSessionsRestored) return;
    final vault = _vault;
    final pluginStore = this.pluginStore;
    if (vault == null ||
        _vaultState != VaultState.unlocked ||
        pluginStore == null) {
      return;
    }
    final store = _sessionStore();
    if (store == null) return;
    final binding = await PluginSessionStore.computeVaultBinding(
      vault.directory,
    );
    final records = await store.load();
    final candidates = <String>{..._pluginSessionMemory.keys, ...records.keys};
    if (candidates.isEmpty) return;
    final now = _pluginSessionNow();
    final removed = <String>[];
    for (final pluginId in candidates) {
      final probe = await _probePluginSession(pluginStore, pluginId);
      final stored = records[pluginId];
      final memory = _pluginSessionMemory[pluginId];
      if (stored != null) {
        var record = stored;
        final legacy =
            probe.usable &&
            record.fingerprint != probe.binding!.fingerprint &&
            await _matchesLegacySessionFingerprint(pluginStore, record);
        final decision = _decideSession(
          record,
          probe: probe,
          vaultBinding: binding,
          now: now,
          legacyFingerprint: legacy,
        );
        if (decision == _PluginSessionDecision.delete) {
          _clearRuntimeSession(pluginId);
          removed.add(pluginId);
          continue;
        }
        if (decision == _PluginSessionDecision.suspend) {
          _suspendRuntimeSession(pluginId, record, probe.block);
          continue;
        }
        final info = probe.binding!;
        if (legacy) {
          // 迁移旧指纹：一次改写，后续升级不再触发身份变化。
          final migrated = record.copyWith(
            fingerprint: pluginSessionFingerprint(
              pluginId: pluginId,
              publisherKeyId: record.publisherKeyId,
            ),
            source: pluginSourceIdentity(record.source),
          );
          try {
            await store.put(migrated);
            record = migrated;
          } catch (_) {}
        }
        if (!pluginSessionTransport.hasUnexpiredCookies(
          '$pluginId#session',
          now: now,
        )) {
          pluginSessionTransport.restorePersistentCookies(
            record.sessionKey,
            record.cookies,
            allowedOrigins: info.allowedOrigins,
            now: now,
          );
        }
        if (memory == null || memory.isBlocked) {
          _pluginSessionMemory[pluginId] = _PluginSessionMemory(
            maskedIdentifier: record.maskedIdentifier,
            activatedAt: record.activatedAt,
            expiresAt: record.expiresAt,
            pendingVerification: true,
          );
        }
      } else if (!probe.usable) {
        _clearRuntimeSession(pluginId);
        continue;
      }
      if (memory != null && memory.isExpired(now)) {
        _pluginSessionTransport?.clearSession('$pluginId#session');
        if (stored != null) removed.add(pluginId);
        continue;
      }
      if (memory != null && memory.pendingVerification) {
        final transport = _pluginSessionTransport;
        if (transport == null ||
            !transport.hasUnexpiredCookies('$pluginId#session', now: now)) {
          _markSessionExpired(pluginId, memory);
          if (stored != null) removed.add(pluginId);
        }
      }
    }
    if (removed.isNotEmpty) {
      try {
        await store.removeMany(removed);
      } catch (_) {}
    }
  }

  Future<void> handlePluginSessionCookieChange(String sessionKey) async {
    if (_disposed) return;
    final pluginId = _pluginIdFromSessionKey(sessionKey);
    if (pluginId == null || !_pluginSessionMemory.containsKey(pluginId)) {
      return;
    }
    await _enqueueSessionWrite(() => _persistPluginSessionNow(pluginId));
  }

  PluginSessionStore? _sessionStore() {
    final vault = _vault;
    if (vault == null) return null;
    final existing = _pluginSessionStore;
    if (existing != null && existing.directory.path == vault.directory.path) {
      return existing;
    }
    final created = PluginSessionStore(
      directory: vault.directory,
      keyStore: vault.keyStore,
      crypto: vault.crypto,
      maxSessionTtl: pluginSessionMaxTtl,
    );
    _pluginSessionStore = created;
    return created;
  }

  /// 探测插件的会话可用性：可用时返回绑定，不可用时返回原因。
  ///
  /// 与旧实现的关键差别：停用与授权缺失不再混同为「不可用即删除」，而是
  /// 各自带上原因，由调用方决定挂起还是清理；来源只经归一后用于展示，
  /// 会话身份只由插件 id + 发布者决定。
  Future<_PluginSessionProbe> _probePluginSession(
    PluginStoreService store,
    String pluginId,
  ) async {
    try {
      final installed = await store.listInstalled();
      final item = installed
          .where((candidate) => candidate.pluginId == pluginId)
          .firstOrNull;
      if (item == null) {
        return const _PluginSessionProbe(block: _PluginSessionBlock.uninstalled);
      }
      if (!item.enabled) {
        return const _PluginSessionProbe(block: _PluginSessionBlock.disabled);
      }
      final plugin = await store.describeInstalled(pluginId);
      final publisherKeyId = plugin.publisherKeyId?.trim() ?? '';
      final source = plugin.source?.trim() ?? '';
      if (publisherKeyId.isEmpty || source.isEmpty) {
        // 合成/未带安装身份的注入插件没有可绑定的身份。
        return const _PluginSessionProbe(block: _PluginSessionBlock.uninstalled);
      }
      final permissions = plugin.manifest.permissions;
      final origins = <String>{};
      for (final permission in permissions) {
        if (permission.capability == PluginCapability.networkRequest ||
            permission.capability == PluginCapability.browserSession) {
          origins.addAll(permission.origins.map(normalizeHttpsOrigin));
        }
      }
      if (origins.isEmpty) {
        return const _PluginSessionProbe(block: _PluginSessionBlock.noOrigins);
      }
      final consented = await store.consentStore.hasRuntimeAuthorization(
        pluginId: pluginId,
        publisherKeyId: publisherKeyId,
        source: source,
        permissions: permissions,
      );
      if (!consented) {
        return const _PluginSessionProbe(
          block: _PluginSessionBlock.permissionChanged,
        );
      }
      return _PluginSessionProbe(
        binding: _PluginSessionBinding(
          publisherKeyId: publisherKeyId,
          source: pluginSourceIdentity(source),
          fingerprint: pluginSessionFingerprint(
            pluginId: pluginId,
            publisherKeyId: publisherKeyId,
          ),
          allowedOrigins: Set.unmodifiable(origins),
        ),
      );
    } catch (_) {
      return const _PluginSessionProbe(block: _PluginSessionBlock.uninstalled);
    }
  }

  Future<_PluginSessionBinding?> _resolvePluginBinding(
    PluginStoreService store,
    String pluginId, {
    required bool requireConsent,
  }) async {
    // 保留旧签名：探测本身已包含授权检查，故 requireConsent 只影响是否
    // 允许在授权缺失时继续（当前所有调用方都需要授权）。
    final probe = await _probePluginSession(store, pluginId);
    if (!requireConsent && probe.block == _PluginSessionBlock.permissionChanged) {
      return null;
    }
    return probe.binding;
  }

  /// 会话记录与当前插件状态比对的结论。
  ///
  /// 只有硬性身份不符（卸载、发布者变化、保险库切换、超 TTL）才删除记录；
  /// 插件停用或授权范围变化只挂起——记录留在磁盘上，条件恢复后仍可用原
  /// Cookie 继续，不必重新收短信。
  _PluginSessionDecision _decideSession(
    PluginSessionRecord record, {
    required _PluginSessionProbe probe,
    required String? vaultBinding,
    required DateTime now,
    required bool legacyFingerprint,
  }) {
    if (record.sessionKey != '${record.pluginId}#session') {
      return _PluginSessionDecision.delete;
    }
    if (vaultBinding == null || record.vaultBinding != vaultBinding) {
      return _PluginSessionDecision.delete;
    }
    if (record.activatedAt.isAfter(now.add(const Duration(minutes: 5))) ||
        record.expiresAt.difference(record.activatedAt) > pluginSessionMaxTtl) {
      return _PluginSessionDecision.delete;
    }
    switch (probe.block) {
      case _PluginSessionBlock.uninstalled:
      case _PluginSessionBlock.noOrigins:
        return _PluginSessionDecision.delete;
      case _PluginSessionBlock.disabled:
      case _PluginSessionBlock.permissionChanged:
        return _PluginSessionDecision.suspend;
      case _PluginSessionBlock.none:
        break;
    }
    final binding = probe.binding;
    if (binding == null) return _PluginSessionDecision.suspend;
    if (record.publisherKeyId != binding.publisherKeyId) {
      return _PluginSessionDecision.delete;
    }
    if (record.fingerprint != binding.fingerprint && !legacyFingerprint) {
      return _PluginSessionDecision.delete;
    }
    if (!record.expiresAt.isAfter(now)) {
      return _PluginSessionDecision.delete;
    }
    return _PluginSessionDecision.restore;
  }

  /// 升级前的会话记录把授权指纹（含来源与权限快照）当作身份。来源归一后
  /// 两套指纹不再相等，这里按「同一发布者 + 同一权限范围 + 记录里保存的
  /// 原始来源」重算一次，命中即视为同一身份并就地迁移。
  Future<bool> _matchesLegacySessionFingerprint(
    PluginStoreService store,
    PluginSessionRecord record,
  ) async {
    try {
      final plugin = await store.describeInstalled(record.pluginId);
      if ((plugin.publisherKeyId?.trim() ?? '') != record.publisherKeyId) {
        return false;
      }
      // 旧指纹按未归一的原始来源计算；新口径按归一来源计算。两种都试，
      // 覆盖「升级前写入、来源未变」与「来源已归一」两类历史记录。
      for (final normalizeSource in const [false, true]) {
        if (pluginConsentFingerprint(
              pluginId: record.pluginId,
              publisherKeyId: record.publisherKeyId,
              source: record.source,
              permissions: plugin.manifest.permissions,
              normalizeSource: normalizeSource,
            ) ==
            record.fingerprint) {
          return true;
        }
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// 挂起：清掉内存 Cookie 但保留磁盘记录，界面显示原因。
  void _suspendRuntimeSession(
    String pluginId,
    PluginSessionRecord record,
    _PluginSessionBlock block,
  ) => _markSessionBlocked(
    pluginId,
    block,
    maskedIdentifier: record.maskedIdentifier,
    activatedAt: record.activatedAt,
    expiresAt: record.expiresAt,
  );

  void _markSessionBlocked(
    String pluginId,
    _PluginSessionBlock block, {
    required String maskedIdentifier,
    required DateTime activatedAt,
    required DateTime expiresAt,
  }) {
    _pluginSessionTransport?.clearSession('$pluginId#session');
    _pluginSessionMemory[pluginId] = _PluginSessionMemory(
      maskedIdentifier: maskedIdentifier,
      activatedAt: activatedAt,
      expiresAt: expiresAt,
      pendingVerification: false,
      block: block,
    );
  }

  Future<void> _persistPluginSessionNow(String pluginId) async {
    if (_disposed) return;
    final entry = _pluginSessionMemory[pluginId];
    final store = _sessionStore();
    final vault = _vault;
    if (entry == null || store == null || vault == null) return;
    final now = _pluginSessionNow();
    if (entry.isExpired(now)) {
      _markSessionExpired(pluginId, entry);
      await _removePersistedSession(pluginId);
      return;
    }
    final pluginStore = this.pluginStore;
    if (pluginStore == null) return;
    final probe = await _probePluginSession(pluginStore, pluginId);
    switch (probe.block) {
      case _PluginSessionBlock.disabled:
      case _PluginSessionBlock.permissionChanged:
        // 插件本身还在，只是暂时不可用：挂起并留盘，恢复条件后仍可续用。
        _markSessionBlocked(
          pluginId,
          probe.block,
          maskedIdentifier: entry.maskedIdentifier,
          activatedAt: entry.activatedAt,
          expiresAt: entry.expiresAt,
        );
        return;
      case _PluginSessionBlock.uninstalled:
        // 未安装：不写入新记录，也不删已有关联（由 reconcile 判定）。
        _clearRuntimeSession(pluginId);
        return;
      case _PluginSessionBlock.noOrigins:
        _clearRuntimeSession(pluginId);
        await _removePersistedSession(pluginId);
        return;
      case _PluginSessionBlock.none:
        break;
    }
    final binding = probe.binding!;
    final vaultBinding = await PluginSessionStore.computeVaultBinding(
      vault.directory,
    );
    if (vaultBinding == null) {
      _clearRuntimeSession(pluginId);
      await _removePersistedSession(pluginId);
      return;
    }
    final transport = _pluginSessionTransport;
    final cookies = transport == null
        ? const <PersistedSessionCookie>[]
        : transport.exportPersistentCookies(
            '$pluginId#session',
            allowedOrigins: binding.allowedOrigins,
            now: now,
            // 登录页发的多为会话级 Cookie：不导出的话重启与每次插件升级都
            // 要重新收短信。导出范围仍限于该插件已授权的精确源，到期按宿主
            // TTL 截断，恢复后仍要服务端复核。
            includeSessionOnly: true,
            sessionOnlyRetention: pluginSessionMaxTtl,
          );
    if (cookies.isEmpty) {
      // 没有可落盘的凭据：保持运行时会话可用，清掉磁盘记录以免恢复出假登录。
      debugPrint('[session] $pluginId 无可持久化 Cookie，跳过落盘');
      await _removePersistedSession(pluginId);
      return;
    }
    debugPrint(
      '[session] $pluginId 落盘 ${cookies.length} 条 Cookie'
      '（其中会话级 ${cookies.where((c) => c.sessionOnly).length} 条）',
    );
    final record = PluginSessionRecord(
      pluginId: pluginId,
      sessionKey: '$pluginId#session',
      // 会话身份只含插件 id 与发布者：升级、回滚与来源标签变化都不再失效。
      fingerprint: binding.fingerprint,
      publisherKeyId: binding.publisherKeyId,
      source: binding.source,
      vaultBinding: vaultBinding,
      maskedIdentifier: entry.maskedIdentifier,
      activatedAt: entry.activatedAt,
      expiresAt: entry.expiresAt,
      cookies: cookies,
    );
    // 内容没变就不重写：一次同步会连续触发多次 Cookie 变更回调，每次都整份
    // 重新加密落盘既是无谓开销，也白白多消耗闪存寿命。
    if (await _isPersistedRecordUnchanged(store, record)) return;
    try {
      await store.put(record);
    } catch (_) {
      _clearRuntimeSession(pluginId);
      await _removePersistedSession(pluginId);
    }
  }

  Future<bool> _isPersistedRecordUnchanged(
    PluginSessionStore store,
    PluginSessionRecord record,
  ) async {
    try {
      final existing = (await store.load())[record.pluginId];
      if (existing == null) return false;
      if (existing.fingerprint != record.fingerprint ||
          existing.publisherKeyId != record.publisherKeyId ||
          existing.source != record.source ||
          existing.vaultBinding != record.vaultBinding ||
          existing.maskedIdentifier != record.maskedIdentifier ||
          existing.activatedAt != record.activatedAt ||
          existing.expiresAt != record.expiresAt ||
          existing.cookies.length != record.cookies.length) {
        return false;
      }
      for (var i = 0; i < record.cookies.length; i++) {
        final a = existing.cookies[i];
        final b = record.cookies[i];
        if (a.name != b.name ||
            a.value != b.value ||
            a.domain != b.domain ||
            a.path != b.path ||
            a.hostOnly != b.hostOnly ||
            a.secure != b.secure ||
            a.sessionOnly != b.sessionOnly ||
            !a.expiresAt.isAtSameMomentAs(b.expiresAt)) {
          return false;
        }
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  void _markSessionExpired(String pluginId, _PluginSessionMemory entry) {
    _pluginSessionMemory[pluginId] = _PluginSessionMemory(
      maskedIdentifier: entry.maskedIdentifier,
      activatedAt: entry.activatedAt,
      expiresAt: _pluginSessionNow(),
      pendingVerification: false,
    );
    _pluginSessionTransport?.clearSession('$pluginId#session');
  }

  void _clearRuntimeSession(String pluginId) {
    _pluginSessionMemory.remove(pluginId);
    _pluginSessionTransport?.clearSession('$pluginId#session');
  }

  Future<void> _removePersistedSession(String pluginId) async {
    final store = _sessionStore();
    if (store == null) return;
    try {
      await store.remove(pluginId);
    } catch (_) {
      try {
        await store.clear();
      } catch (_) {}
    }
  }

  Future<void> _enqueueSessionWrite(Future<void> Function() action) {
    final next = _pluginSessionWriteTail.then((_) async {
      if (_disposed) return;
      try {
        await action();
      } catch (_) {}
    });
    _pluginSessionWriteTail = next;
    return next;
  }
}

String? _pluginIdFromSessionKey(String sessionKey) {
  if (!sessionKey.endsWith('#session')) return null;
  final pluginId = sessionKey.substring(0, sessionKey.length - 8);
  // 插件 id 判定走契约层原语（UI 层 → 通用插件能力层的既定方向），不再
  // 在本层复制 id 正则。
  if (!isValidPluginId(pluginId)) return null;
  return pluginId;
}

/// 会话被中止时给用户的一句话原因；空字符串表示没有中止原因。
String _pluginSessionBlockText(_PluginSessionBlock block) => switch (block) {
  _PluginSessionBlock.none => '',
  _PluginSessionBlock.uninstalled => '插件已卸载或安装不完整，登录状态随之失效',
  _PluginSessionBlock.disabled => '插件已停用；重新启用后原登录状态可继续使用',
  _PluginSessionBlock.permissionChanged =>
    '插件更新的权限范围有变化，需重新确认权限；确认后原登录状态可继续使用',
  _PluginSessionBlock.noOrigins => '插件未声明可访问的源，无法保存登录状态',
};

String _maskSessionIdentifier(String raw) {
  final text = raw.trim();
  // A-05：基准 _maskPhone 对空值给「校园账号」——比 *** 可读，也不会把
  // 「没有标识」画成「有标识但被遮住」。
  if (text.isEmpty) return '校园账号';
  final digits = text.replaceAll(RegExp(r'[^0-9]'), '');
  if (RegExp(r'^\+?[0-9]{7,20}$').hasMatch(text) && digits.length >= 7) {
    return '${digits.substring(0, 3)}****${digits.substring(digits.length - 4)}';
  }
  if (text.length <= 2) return '***';
  return '${text.substring(0, 1)}***${text.substring(text.length - 1)}';
}

/// A-05 相对时间：刚刚 / N 分钟前 / N 小时前 / N 天前。超过 24 小时不再落绝对
/// 时间，缺失时间回「尚未」（对齐基准 `_ago`）。
String _formatRelativeSessionTime(DateTime? at, DateTime now) {
  if (at == null) return '尚未';
  final diff = now.difference(at);
  if (diff.isNegative || diff.inSeconds < 60) return '刚刚';
  if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
  if (diff.inHours < 24) return '${diff.inHours} 小时前';
  return '${diff.inDays} 天前';
}

String _formatLocalMinute(DateTime value) {
  final local = value.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${local.year.toString().padLeft(4, '0')}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}

String _formatIsoDate(DateTime value) {
  final local = value.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${local.year.toString().padLeft(4, '0')}-${two(local.month)}-${two(local.day)}';
}
