part of 'app_state.dart';

class _PluginSessionMemory {
  const _PluginSessionMemory({
    required this.maskedIdentifier,
    required this.activatedAt,
    required this.expiresAt,
    required this.pendingVerification,
  });

  final String maskedIdentifier;
  final DateTime activatedAt;
  final DateTime expiresAt;
  final bool pendingVerification;

  bool isExpired(DateTime now) => !expiresAt.isAfter(now);

  _PluginSessionMemory copyWith({bool? pendingVerification}) =>
      _PluginSessionMemory(
        maskedIdentifier: maskedIdentifier,
        activatedAt: activatedAt,
        expiresAt: expiresAt,
        pendingVerification: pendingVerification ?? this.pendingVerification,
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
  final String source;
  final String fingerprint;
  final Set<String> allowedOrigins;
}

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
        'authenticated': '',
      };
    }
    final expired = entry.isExpired(now);
    final signedIn = !expired && !entry.pendingVerification;
    return {
      'authState': signedIn
          ? 'signedIn'
          : (expired || entry.pendingVerification
                ? 'reauthRequired'
                : 'signedOut'),
      'authPhoneMasked': entry.maskedIdentifier,
      'authLastAtText': _formatRelativeSessionTime(entry.activatedAt, now),
      'authLastAtIso': entry.activatedAt.toIso8601String(),
      'needsReauth': expired || entry.pendingVerification,
      'sessionRestorePending': entry.pendingVerification && !expired,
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
    final bindingInfo = await _resolvePluginBinding(
      pluginStore,
      pluginId,
      requireConsent: true,
    );
    final binding = await PluginSessionStore.computeVaultBinding(
      vault.directory,
    );
    final records = await store.load();
    final record = records[pluginId];
    if (bindingInfo == null ||
        binding == null ||
        record == null ||
        record.sessionKey != '$pluginId#session' ||
        record.vaultBinding != binding ||
        record.fingerprint != bindingInfo.fingerprint ||
        record.publisherKeyId != bindingInfo.publisherKeyId ||
        record.source != bindingInfo.source ||
        record.expiresAt.difference(record.activatedAt) > pluginSessionMaxTtl) {
      _clearRuntimeSession(pluginId);
      await _removePersistedSession(pluginId);
      return pluginSessionFields(pluginId);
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
    for (final record in records.values) {
      final pluginId = record.pluginId;
      final info = await _resolvePluginBinding(
        pluginStore,
        pluginId,
        requireConsent: true,
      );
      final identityValid =
          info != null &&
          record.sessionKey == '$pluginId#session' &&
          record.vaultBinding == binding &&
          record.fingerprint == info.fingerprint &&
          record.publisherKeyId == info.publisherKeyId &&
          record.source == info.source &&
          !record.activatedAt.isAfter(now.add(const Duration(minutes: 5))) &&
          record.expiresAt.difference(record.activatedAt) <=
              pluginSessionMaxTtl &&
          info.allowedOrigins.isNotEmpty;
      if (!identityValid) {
        removed.add(pluginId);
        continue;
      }
      if (!record.expiresAt.isAfter(now)) {
        _pluginSessionMemory[pluginId] = _PluginSessionMemory(
          maskedIdentifier: record.maskedIdentifier,
          activatedAt: record.activatedAt,
          expiresAt: record.expiresAt,
          pendingVerification: false,
        );
        removed.add(pluginId);
        continue;
      }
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
      final info = await _resolvePluginBinding(
        pluginStore,
        pluginId,
        requireConsent: true,
      );
      final record = records[pluginId];
      final memory = _pluginSessionMemory[pluginId];
      final identityValid =
          info != null &&
          binding != null &&
          (record == null ||
              (record.sessionKey == '$pluginId#session' &&
                  record.vaultBinding == binding &&
                  record.fingerprint == info.fingerprint &&
                  record.publisherKeyId == info.publisherKeyId &&
                  record.source == info.source &&
                  record.expiresAt.difference(record.activatedAt) <=
                      pluginSessionMaxTtl));
      if (!identityValid) {
        _clearRuntimeSession(pluginId);
        if (record != null) removed.add(pluginId);
        continue;
      }
      if (memory != null && memory.isExpired(now)) {
        _pluginSessionTransport?.clearSession('$pluginId#session');
        if (record != null) removed.add(pluginId);
        continue;
      }
      if (memory != null && memory.pendingVerification) {
        final transport = _pluginSessionTransport;
        if (transport == null ||
            !transport.hasUnexpiredCookies('$pluginId#session', now: now)) {
          _markSessionExpired(pluginId, memory);
          if (record != null) removed.add(pluginId);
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

  Future<_PluginSessionBinding?> _resolvePluginBinding(
    PluginStoreService store,
    String pluginId, {
    required bool requireConsent,
  }) async {
    try {
      final installed = await store.listInstalled();
      final item = installed
          .where((candidate) => candidate.pluginId == pluginId)
          .firstOrNull;
      if (item == null || !item.enabled) return null;
      final plugin = await store.describeInstalled(pluginId);
      final publisherKeyId = plugin.publisherKeyId?.trim() ?? '';
      final source = plugin.source?.trim() ?? '';
      if (publisherKeyId.isEmpty || source.isEmpty) return null;
      final permissions = plugin.manifest.permissions;
      if (requireConsent) {
        final consented = await store.consentStore.hasRuntimeAuthorization(
          pluginId: pluginId,
          publisherKeyId: publisherKeyId,
          source: source,
          permissions: permissions,
        );
        if (!consented) return null;
      }
      final origins = <String>{};
      for (final permission in permissions) {
        if (permission.capability == PluginCapability.networkRequest ||
            permission.capability == PluginCapability.browserSession) {
          origins.addAll(permission.origins.map(normalizeHttpsOrigin));
        }
      }
      return _PluginSessionBinding(
        publisherKeyId: publisherKeyId,
        source: source,
        fingerprint: pluginConsentFingerprint(
          pluginId: pluginId,
          publisherKeyId: publisherKeyId,
          source: source,
          permissions: permissions,
        ),
        allowedOrigins: Set.unmodifiable(origins),
      );
    } catch (_) {
      return null;
    }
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
    List<InstalledPlugin> installed;
    try {
      installed = await pluginStore.listInstalled();
    } catch (_) {
      _clearRuntimeSession(pluginId);
      await _removePersistedSession(pluginId);
      return;
    }
    final item = installed
        .where((candidate) => candidate.pluginId == pluginId)
        .firstOrNull;
    if (item == null) {
      await _removePersistedSession(pluginId);
      return;
    }
    if (!item.enabled) {
      _clearRuntimeSession(pluginId);
      await _removePersistedSession(pluginId);
      return;
    }
    ExternalPlugin plugin;
    try {
      plugin = await pluginStore.describeInstalled(pluginId);
    } catch (_) {
      _clearRuntimeSession(pluginId);
      await _removePersistedSession(pluginId);
      return;
    }
    final publisherKeyId = plugin.publisherKeyId?.trim() ?? '';
    final source = plugin.source?.trim() ?? '';
    if (publisherKeyId.isEmpty || source.isEmpty) {
      // 合成/未带安装身份的注入插件不做持久化，避免无身份会话。
      return;
    }
    final permissions = plugin.manifest.permissions;
    final consented = await pluginStore.consentStore.hasRuntimeAuthorization(
      pluginId: pluginId,
      publisherKeyId: publisherKeyId,
      source: source,
      permissions: permissions,
    );
    if (!consented) {
      _clearRuntimeSession(pluginId);
      await _removePersistedSession(pluginId);
      return;
    }
    final binding = await PluginSessionStore.computeVaultBinding(
      vault.directory,
    );
    final origins = <String>{};
    for (final permission in permissions) {
      if (permission.capability == PluginCapability.networkRequest ||
          permission.capability == PluginCapability.browserSession) {
        origins.addAll(permission.origins.map(normalizeHttpsOrigin));
      }
    }
    if (binding == null || origins.isEmpty) {
      _clearRuntimeSession(pluginId);
      await _removePersistedSession(pluginId);
      return;
    }
    final transport = _pluginSessionTransport;
    final cookies = transport == null
        ? const <PersistedSessionCookie>[]
        : transport.exportPersistentCookies(
            '$pluginId#session',
            allowedOrigins: origins,
            now: now,
          );
    if (cookies.isEmpty) {
      await _removePersistedSession(pluginId);
      return;
    }
    final record = PluginSessionRecord(
      pluginId: pluginId,
      sessionKey: '$pluginId#session',
      fingerprint: pluginConsentFingerprint(
        pluginId: pluginId,
        publisherKeyId: publisherKeyId,
        source: source,
        permissions: permissions,
      ),
      publisherKeyId: publisherKeyId,
      source: source,
      vaultBinding: binding,
      maskedIdentifier: entry.maskedIdentifier,
      activatedAt: entry.activatedAt,
      expiresAt: entry.expiresAt,
      cookies: cookies,
    );
    try {
      await store.put(record);
    } catch (_) {
      _clearRuntimeSession(pluginId);
      await _removePersistedSession(pluginId);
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
