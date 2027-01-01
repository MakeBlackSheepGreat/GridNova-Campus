import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_marketplace.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_store_service.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_consent.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_session_store.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

const String _pluginId = 'org.demo.session';
const String _publisher = 'ed25519:0123456789abcdef';
const String _source = 'https://github.com/demo/plugins';
const String _origin = 'https://school.example';
const String _cookieSecret = 'synthetic-cookie-secret';

ExternalPlugin _plugin({
  String publisher = _publisher,
  String source = _source,
  String version = '0.1.0',
  List<Map<String, Object?>>? permissions,
}) {
  final manifest = {
    'schemaVersion': 2,
    'id': _pluginId,
    'name': '合成会话插件',
    'description': 'D-32 合成夹具',
    'functionType': 'page',
    'category': 'tools',
    'version': version,
    'hostRange': '>=1.0.0 <2.0.0',
    'license': 'MIT',
    'permissions':
        permissions ??
        [
          {
            'capability': 'network.request',
            'origins': [_origin],
          },
        ],
    'dependencies': <Object?>[],
    'entry': {'flows': 'flows.json', 'views': 'views.json'},
    'contributes': [
      {'slot': 'ui.page', 'flow': 'load', 'view': 'home'},
    ],
  };
  final flows = {
    'schemaVersion': 2,
    'flows': {
      'load': {
        'id': 'load',
        'steps': [
          {'id': 'noop', 'op': 'set', 'value': true, 'saveAs': 'ok'},
        ],
      },
    },
  };
  final views = {
    'schemaVersion': 2,
    'pages': {
      'home': {
        'title': '合成会话页',
        'root': {'type': 'text', 'value': 'ok'},
      },
    },
  };
  return ExternalPlugin.fromJson(
    manifestSource: jsonEncode(manifest),
    flowsSource: jsonEncode(flows),
    viewsSource: jsonEncode(views),
  ).withInstallIdentity(publisherKeyId: publisher, source: source);
}

class _SessionPluginStore extends PluginStoreService {
  _SessionPluginStore({
    required super.rootDirectory,
    required ExternalPlugin plugin,
    bool enabled = true,
  }) : _plugin = plugin,
       _enabled = enabled,
       _installed = InstalledPlugin(
         pluginId: plugin.manifest.id,
         activeVersion: plugin.manifest.version,
         enabled: enabled,
         versions: [plugin.manifest.version],
         previousVersion: null,
         source: plugin.source,
       );

  ExternalPlugin _plugin;
  bool _enabled;
  InstalledPlugin? _installed;

  void replacePlugin(ExternalPlugin plugin, {bool? enabled}) {
    _plugin = plugin;
    if (enabled != null) _enabled = enabled;
    _installed = InstalledPlugin(
      pluginId: plugin.manifest.id,
      activeVersion: plugin.manifest.version,
      enabled: _enabled,
      versions: [plugin.manifest.version],
      previousVersion: null,
      source: plugin.source,
    );
  }

  @override
  Future<List<InstalledPlugin>> listInstalled() async =>
      _installed == null ? const [] : [_installed!];

  @override
  Future<InstalledPlugin?> installed(String pluginId) async =>
      _installed?.pluginId == pluginId ? _installed : null;

  @override
  Future<ExternalPlugin> describeInstalled(String pluginId) async {
    if (_installed == null || _installed!.pluginId != pluginId) {
      throw const MarketException('PLUGIN_NOT_INSTALLED', '插件尚未安装');
    }
    return _plugin;
  }

  @override
  Future<ExternalPlugin> loadActive(String pluginId) async {
    if (_installed == null || !_installed!.enabled) {
      throw const MarketException('PLUGIN_DISABLED', '插件当前处于停用状态');
    }
    return _plugin;
  }

  @override
  Future<void> setEnabled(String pluginId, bool enabled) async {
    _enabled = enabled;
    final existing = _installed;
    if (existing != null) {
      _installed = InstalledPlugin(
        pluginId: existing.pluginId,
        activeVersion: existing.activeVersion,
        enabled: enabled,
        versions: existing.versions,
        previousVersion: existing.previousVersion,
        source: existing.source,
      );
    }
    revision.value++;
  }

  @override
  Future<void> uninstall(String pluginId, {bool purgeData = false}) async {
    _installed = null;
    await consentStore.revokePlugin(pluginId);
    revision.value++;
  }
}

Future<void> _seedConsent(
  PluginStoreService store,
  ExternalPlugin plugin,
) async {
  await store.consentStore.remember(
    pluginId: plugin.manifest.id,
    publisherKeyId: plugin.publisherKeyId,
    source: plugin.source,
    permissions: plugin.manifest.permissions,
    kind: 'page',
  );
}

PersistedSessionCookie _cookie(
  DateTime expiresAt, {
  String value = _cookieSecret,
  String domain = 'school.example',
}) => PersistedSessionCookie(
  name: 'sid',
  value: value,
  domain: domain,
  path: '/',
  hostOnly: true,
  secure: true,
  expiresAt: expiresAt,
);

AppState _makeState({
  required Directory directory,
  required KeyStore keyStore,
  required CryptoService crypto,
  required PluginStoreService store,
  required DateTime Function() now,
  Duration maxTtl = const Duration(days: 7),
}) => AppState(
  vault: Vault(directory: directory, keyStore: keyStore, crypto: crypto),
  pluginStore: store,
  pluginSessionNow: now,
  pluginSessionMaxTtl: maxTtl,
);

Future<AppState> _startState({
  required Directory directory,
  required KeyStore keyStore,
  required CryptoService crypto,
  required PluginStoreService store,
  required DateTime Function() now,
  bool createVault = true,
  Duration maxTtl = const Duration(days: 7),
}) async {
  final state = _makeState(
    directory: directory,
    keyStore: keyStore,
    crypto: crypto,
    store: store,
    now: now,
    maxTtl: maxTtl,
  );
  await state.init();
  if (createVault) {
    expect(await state.createVault(), isTrue);
  }
  return state;
}

Future<void> _seedPersistentCookieAndActivate(
  AppState state,
  DateTime now, {
  Duration cookieTtl = const Duration(days: 2),
  String phone = '13800000000',
}) async {
  final restored = state.pluginSessionTransport.restorePersistentCookies(
    '$_pluginId#session',
    [_cookie(now.add(cookieTtl))],
    allowedOrigins: const {_origin},
    now: now,
  );
  expect(restored, 1);
  final fields = await state.activatePluginSessionPersisted(_pluginId, phone);
  expect(fields['authState'], 'signedIn');
  expect(fields['authenticated'], '1');
}

Directory _storeRoot(Directory directory) =>
    Directory('${directory.path}${Platform.pathSeparator}plugin_store');

File _sessionFile(Directory directory) => File(
  '${directory.path}${Platform.pathSeparator}${PluginSessionStore.fileName}',
);

Future<void> _waitFor(bool Function() predicate, {int attempts = 80}) async {
  for (var i = 0; i < attempts; i++) {
    if (predicate()) return;
    await Future<void>.delayed(const Duration(milliseconds: 25));
  }
  fail('等待会话状态超时');
}

class _StubSessionBridge implements HostSessionBridge {
  _StubSessionBridge({required this.verifyFields});
  final Map<String, Object?> verifyFields;
  int activateCalls = 0;
  int verifyCalls = 0;
  int logoutCalls = 0;

  @override
  Map<String, Object?> fieldsFor(String pluginId) => verifyFields;

  @override
  Map<String, Object?> activate(String pluginId, String identifier) {
    activateCalls++;
    return {'authState': 'signedOut'};
  }

  @override
  Map<String, Object?> verify(String pluginId) {
    verifyCalls++;
    return verifyFields;
  }

  @override
  Future<Map<String, Object?>> logout(String pluginId) async {
    logoutCalls++;
    return {'authState': 'signedOut'};
  }
}

class _NoopTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) async =>
      const TransportResponse(status: 200, body: '{}');
}

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('plugin_session_test_');
  });

  tearDown(() async {
    for (var i = 0; i < 10; i++) {
      try {
        if (await dir.exists()) await dir.delete(recursive: true);
        break;
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
  });

  test('独立会话文件加密落盘，损坏/错误密钥失败关闭且拒绝超 TTL 记录', () async {
    final keyStore = InMemoryKeyStore();
    final crypto = CryptoService();
    final now = DateTime.utc(2026, 12, 24, 10);
    final store = PluginSessionStore(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
    );
    final record = PluginSessionRecord(
      pluginId: _pluginId,
      sessionKey: '$_pluginId#session',
      fingerprint: 'sha256:${'a' * 64}',
      publisherKeyId: _publisher,
      source: _source,
      vaultBinding: 'b' * 64,
      maskedIdentifier: '138****0000',
      activatedAt: now,
      expiresAt: now.add(const Duration(days: 2)),
      cookies: [_cookie(now.add(const Duration(days: 1)))],
    );
    await store.put(record);
    final file = _sessionFile(dir);
    expect(await file.exists(), isTrue);
    final rawText = utf8.decode(await file.readAsBytes(), allowMalformed: true);
    expect(rawText, isNot(contains(_cookieSecret)));
    expect(rawText, isNot(contains('138****0000')));

    final reopened = PluginSessionStore(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
    );
    final loaded = await reopened.load();
    expect(loaded[_pluginId]?.cookies.single.value, _cookieSecret);
    expect(loaded[_pluginId]?.maskedIdentifier, '138****0000');

    final wrongKey = PluginSessionStore(
      directory: dir,
      keyStore: InMemoryKeyStore(),
      crypto: CryptoService(),
    );
    expect(await wrongKey.load(), isEmpty);

    await expectLater(
      store.put(
        PluginSessionRecord(
          pluginId: _pluginId,
          sessionKey: '$_pluginId#session',
          fingerprint: 'sha256:${'a' * 64}',
          publisherKeyId: _publisher,
          source: _source,
          vaultBinding: 'b' * 64,
          maskedIdentifier: '138****0000',
          activatedAt: now,
          expiresAt: now.add(const Duration(days: 8)),
          cookies: [_cookie(now.add(const Duration(days: 1)))],
        ),
      ),
      throwsA(anything),
    );

    await file.writeAsBytes([1, 2, 3, 4, 5], flush: true);
    final corrupt = PluginSessionStore(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
    );
    expect(await corrupt.load(), isEmpty);
  });

  test('跨重启恢复只进入待验证，服务端 verify 后才 signedIn；再次重启继续待验证', () async {
    final keyStore = InMemoryKeyStore();
    final crypto = CryptoService();
    var now = DateTime.utc(2026, 12, 24, 10);
    final plugin = _plugin();
    final store1 = _SessionPluginStore(
      rootDirectory: _storeRoot(dir),
      plugin: plugin,
    );
    final state1 = await _startState(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
      store: store1,
      now: () => now,
    );
    await _seedConsent(store1, plugin);
    await _seedPersistentCookieAndActivate(state1, now);
    expect(await _sessionFile(dir).exists(), isTrue);
    final persisted = await PluginSessionStore(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
    ).load();
    expect(persisted[_pluginId]?.fingerprint, startsWith('sha256:'));
    state1.dispose();

    now = now.add(const Duration(hours: 1));
    final store2 = _SessionPluginStore(
      rootDirectory: _storeRoot(dir),
      plugin: plugin,
    );
    final state2 = await _startState(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
      store: store2,
      now: () => now,
      createVault: false,
    );
    var fields = state2.pluginSessionFields(_pluginId);
    expect(fields['authState'], 'reauthRequired');
    expect(fields['needsReauth'], isTrue);
    expect(fields['sessionRestorePending'], isTrue);
    expect(fields['authenticated'], '');
    expect(fields['authPhoneMasked'], '138****0000');
    expect(
      state2.pluginSessionTransport.hasUnexpiredCookies(
        '$_pluginId#session',
        now: now,
      ),
      isTrue,
    );
    expect(
      await PluginSessionStore(
        directory: dir,
        keyStore: keyStore,
        crypto: crypto,
      ).load(),
      contains(_pluginId),
    );

    fields = await state2.verifyPluginSessionPersisted(_pluginId);
    expect(fields['authState'], 'signedIn');
    expect(fields['needsReauth'], isFalse);
    expect(fields['sessionRestorePending'], isFalse);
    expect(fields['authenticated'], '1');
    state2.dispose();

    final store3 = _SessionPluginStore(
      rootDirectory: _storeRoot(dir),
      plugin: plugin,
    );
    final state3 = await _startState(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
      store: store3,
      now: () => now,
      createVault: false,
    );
    fields = state3.pluginSessionFields(_pluginId);
    expect(fields['authState'], 'reauthRequired');
    expect(fields['sessionRestorePending'], isTrue);
    state3.dispose();
  });

  test('会话/Cookie 过期失败关闭并引导重验；无 Cookie 时不写记录', () async {
    final keyStore = InMemoryKeyStore();
    final crypto = CryptoService();
    var now = DateTime.utc(2026, 12, 24, 10);
    final plugin = _plugin();

    final store1 = _SessionPluginStore(
      rootDirectory: _storeRoot(dir),
      plugin: plugin,
    );
    final state1 = await _startState(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
      store: store1,
      now: () => now,
    );
    await _seedConsent(store1, plugin);
    await _seedPersistentCookieAndActivate(
      state1,
      now,
      cookieTtl: const Duration(hours: 2),
    );
    expect(await _sessionFile(dir).exists(), isTrue);
    state1.dispose();

    now = now.add(const Duration(hours: 3));
    final store2 = _SessionPluginStore(
      rootDirectory: _storeRoot(dir),
      plugin: plugin,
    );
    final state2 = await _startState(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
      store: store2,
      now: () => now,
      createVault: false,
    );
    final expiredCookieFields = state2.pluginSessionFields(_pluginId);
    expect(expiredCookieFields['authState'], 'reauthRequired');
    expect(expiredCookieFields['needsReauth'], isTrue);
    expect(expiredCookieFields['sessionRestorePending'], isFalse);
    expect(expiredCookieFields['authenticated'], '');
    expect(
      state2.pluginSessionTransport.hasUnexpiredCookies(
        '$_pluginId#session',
        now: now,
      ),
      isFalse,
    );
    expect(
      await PluginSessionStore(
        directory: dir,
        keyStore: keyStore,
        crypto: crypto,
      ).load(),
      isEmpty,
    );
    state2.dispose();

    final store3 = _SessionPluginStore(
      rootDirectory: _storeRoot(dir),
      plugin: plugin,
    );
    final state3 = await _startState(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
      store: store3,
      now: () => now,
      createVault: false,
      maxTtl: const Duration(minutes: 30),
    );
    final noCookieFields = await state3.activatePluginSessionPersisted(
      _pluginId,
      '13800000000',
    );
    expect(noCookieFields['authState'], 'signedIn');
    expect(
      await _sessionFile(dir).exists(),
      isFalse,
      reason: '没有可落盘的 Cookie 时不得写出空记录',
    );
    state3.dispose();

    final store4 = _SessionPluginStore(
      rootDirectory: _storeRoot(dir),
      plugin: plugin,
    );
    final state4 = await _startState(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
      store: store4,
      now: () => now.add(const Duration(minutes: 31)),
      createVault: false,
      maxTtl: const Duration(minutes: 30),
    );
    expect(state4.pluginSessionFields(_pluginId)['authState'], 'signedOut');
    state4.dispose();
  });

  test('持久记录达到宿主会话 TTL 后重启清除，只保留脱敏重验提示', () async {
    final keyStore = InMemoryKeyStore();
    final crypto = CryptoService();
    var now = DateTime.utc(2026, 12, 24, 10);
    final plugin = _plugin();
    const ttl = Duration(minutes: 30);

    final store1 = _SessionPluginStore(
      rootDirectory: _storeRoot(dir),
      plugin: plugin,
    );
    final state1 = await _startState(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
      store: store1,
      now: () => now,
      maxTtl: ttl,
    );
    await _seedConsent(store1, plugin);
    await _seedPersistentCookieAndActivate(
      state1,
      now,
      cookieTtl: const Duration(days: 2),
    );
    expect(await _sessionFile(dir).exists(), isTrue);
    state1.dispose();

    now = now.add(const Duration(minutes: 31));
    final store2 = _SessionPluginStore(
      rootDirectory: _storeRoot(dir),
      plugin: plugin,
    );
    final state2 = await _startState(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
      store: store2,
      now: () => now,
      createVault: false,
      maxTtl: ttl,
    );
    final expired = state2.pluginSessionFields(_pluginId);
    expect(expired['authState'], 'reauthRequired');
    expect(expired['needsReauth'], isTrue);
    expect(expired['sessionRestorePending'], isFalse);
    expect(expired['authenticated'], '');
    expect(expired['authPhoneMasked'], '138****0000');
    expect(
      state2.pluginSessionTransport.hasUnexpiredCookies(
        '$_pluginId#session',
        now: now,
      ),
      isFalse,
    );
    expect(await _sessionFile(dir).exists(), isFalse);
    state2.dispose();

    final store3 = _SessionPluginStore(
      rootDirectory: _storeRoot(dir),
      plugin: plugin,
    );
    final state3 = await _startState(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
      store: store3,
      now: () => now,
      createVault: false,
      maxTtl: ttl,
    );
    expect(state3.pluginSessionFields(_pluginId)['authState'], 'signedOut');
    state3.dispose();
  });

  test('同权限版本更新或回滚不清除待验证会话，重启仍要求服务端复核', () async {
    final keyStore = InMemoryKeyStore();
    final crypto = CryptoService();
    var now = DateTime.utc(2026, 12, 24, 10);
    final plugin = _plugin();
    final store1 = _SessionPluginStore(
      rootDirectory: _storeRoot(dir),
      plugin: plugin,
    );
    final state1 = await _startState(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
      store: store1,
      now: () => now,
    );
    await _seedConsent(store1, plugin);
    await _seedPersistentCookieAndActivate(state1, now);
    state1.dispose();

    final store2 = _SessionPluginStore(
      rootDirectory: _storeRoot(dir),
      plugin: plugin,
    );
    final state2 = await _startState(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
      store: store2,
      now: () => now,
      createVault: false,
    );
    expect(
      state2.pluginSessionFields(_pluginId)['sessionRestorePending'],
      isTrue,
    );

    store2.replacePlugin(_plugin(version: '0.2.0'));
    await state2.reconcilePluginSessions();
    var fields = state2.pluginSessionFields(_pluginId);
    expect(fields['authState'], 'reauthRequired');
    expect(fields['sessionRestorePending'], isTrue);
    expect(
      await PluginSessionStore(
        directory: dir,
        keyStore: keyStore,
        crypto: crypto,
      ).load(),
      contains(_pluginId),
    );

    store2.replacePlugin(plugin);
    await state2.reconcilePluginSessions();
    fields = state2.pluginSessionFields(_pluginId);
    expect(fields['authState'], 'reauthRequired');
    expect(fields['sessionRestorePending'], isTrue);
    state2.dispose();

    final store3 = _SessionPluginStore(
      rootDirectory: _storeRoot(dir),
      plugin: plugin,
    );
    final state3 = await _startState(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
      store: store3,
      now: () => now,
      createVault: false,
    );
    fields = state3.pluginSessionFields(_pluginId);
    expect(fields['authState'], 'reauthRequired');
    expect(fields['sessionRestorePending'], isTrue);
    expect(
      await PluginSessionStore(
        directory: dir,
        keyStore: keyStore,
        crypto: crypto,
      ).load(),
      contains(_pluginId),
    );
    state3.dispose();
  });

  test('相同内容重复触发不重写会话文件，文件修改时间保持不变', () async {
    final keyStore = InMemoryKeyStore();
    final crypto = CryptoService();
    final now = DateTime.utc(2026, 12, 24, 10);
    final plugin = _plugin();
    final store = _SessionPluginStore(
      rootDirectory: _storeRoot(dir),
      plugin: plugin,
    );
    final state = await _startState(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
      store: store,
      now: () => now,
    );
    await _seedConsent(store, plugin);
    await _seedPersistentCookieAndActivate(state, now);
    final file = _sessionFile(dir);
    expect(await file.exists(), isTrue);
    final firstStamp = (await file.stat()).modified;
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    // 同一份 Cookie 再触发两次落盘：内容未变，不应重写。
    await state.activatePluginSessionPersisted(_pluginId, '13800000000');
    await state.activatePluginSessionPersisted(_pluginId, '13800000000');
    expect((await file.stat()).modified, firstStamp);
    state.dispose();
  });

  test('会话级 Cookie 的标记随记录往返，恢复时仍按到期时间截断', () async {
    final keyStore = InMemoryKeyStore();
    final crypto = CryptoService();
    final now = DateTime.utc(2026, 12, 24, 10);
    final vault = Vault(directory: dir, keyStore: keyStore, crypto: crypto);
    await vault.create();
    vault.dispose();
    final store = PluginSessionStore(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
    );
    final binding = await PluginSessionStore.computeVaultBinding(dir);
    expect(binding, isNotNull);
    await store.put(
      PluginSessionRecord(
        pluginId: _pluginId,
        sessionKey: '$_pluginId#session',
        fingerprint: pluginSessionFingerprint(
          pluginId: _pluginId,
          publisherKeyId: _publisher,
        ),
        publisherKeyId: _publisher,
        source: 'local://bundle',
        vaultBinding: binding!,
        maskedIdentifier: '138****0000',
        activatedAt: now,
        expiresAt: now.add(const Duration(days: 7)),
        cookies: [
          PersistedSessionCookie(
            name: 'SESSION',
            value: 'opaque',
            domain: 'school.example',
            path: '/',
            hostOnly: true,
            secure: true,
            expiresAt: now.add(const Duration(days: 7)),
            sessionOnly: true,
          ),
        ],
      ),
    );
    final reloaded = (await PluginSessionStore(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
    ).load())[_pluginId];
    expect(reloaded, isNotNull);
    expect(reloaded!.cookies.single.sessionOnly, isTrue);
    expect(reloaded.cookies.single.name, 'SESSION');
  });

  test('停用插件时保留会话记录并挂起，重新启用后恢复待验证态', () async {
    final keyStore = InMemoryKeyStore();
    final crypto = CryptoService();
    final now = DateTime.utc(2026, 12, 24, 10);
    final plugin = _plugin();
    final store = _SessionPluginStore(
      rootDirectory: _storeRoot(dir),
      plugin: plugin,
    );
    final state = await _startState(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
      store: store,
      now: () => now,
    );
    await _seedConsent(store, plugin);
    await _seedPersistentCookieAndActivate(state, now);
    await state.verifyPluginSessionPersisted(_pluginId);
    expect(state.pluginSessionFields(_pluginId)['authState'], 'signedIn');

    await store.setEnabled(_pluginId, false);
    await _waitFor(
      () => state.pluginSessionFields(_pluginId)['authState'] == 'signedOut',
    );
    final disabled = state.pluginSessionFields(_pluginId);
    expect(disabled['authBlockReason'], 'disabled');
    expect(disabled['authenticated'], '');
    expect((disabled['authBlockedText'] as String).isNotEmpty, isTrue);
    expect(
      state.pluginSessionTransport.hasUnexpiredCookies('$_pluginId#session'),
      isFalse,
      reason: '挂起期间不得把 Cookie 加载进传输层',
    );
    expect(
      await PluginSessionStore(
        directory: dir,
        keyStore: keyStore,
        crypto: crypto,
      ).load(),
      contains(_pluginId),
      reason: '停用是可逆操作，不得删除加密会话记录',
    );

    await store.setEnabled(_pluginId, true);
    await state.reconcilePluginSessions();
    final resumed = state.pluginSessionFields(_pluginId);
    expect(resumed['authBlockReason'], '');
    expect(resumed['sessionRestorePending'], isTrue);
    expect(
      state.pluginSessionTransport.hasUnexpiredCookies(
        '$_pluginId#session',
        now: now,
      ),
      isTrue,
      reason: '重新启用后应回灌原 Cookie',
    );
    await state.verifyPluginSessionPersisted(_pluginId);
    expect(state.pluginSessionFields(_pluginId)['authState'], 'signedIn');
    state.dispose();
  });

  test('权限范围变化或撤回授权时保留记录并挂起，重新授权后沿用原 Cookie', () async {
    final keyStore = InMemoryKeyStore();
    final crypto = CryptoService();
    final now = DateTime.utc(2026, 12, 24, 10);
    final plugin = _plugin();
    final store = _SessionPluginStore(
      rootDirectory: _storeRoot(dir),
      plugin: plugin,
    );
    final state = await _startState(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
      store: store,
      now: () => now,
    );
    await _seedConsent(store, plugin);
    await _seedPersistentCookieAndActivate(state, now);
    await state.verifyPluginSessionPersisted(_pluginId);

    final widened = _plugin(
      version: '0.2.0',
      permissions: [
        {
          'capability': 'network.request',
          'origins': [_origin, 'https://other.example'],
        },
      ],
    );
    store.replacePlugin(widened);
    await state.reconcilePluginSessions();
    var fields = state.pluginSessionFields(_pluginId);
    expect(fields['authState'], 'signedOut');
    expect(fields['authBlockReason'], 'permissionChanged');
    expect(
      state.pluginSessionTransport.hasUnexpiredCookies('$_pluginId#session'),
      isFalse,
    );
    expect(
      await PluginSessionStore(
        directory: dir,
        keyStore: keyStore,
        crypto: crypto,
      ).load(),
      contains(_pluginId),
      reason: '权限变化只挂起，不得删除加密会话记录',
    );

    // 用户重新确认权限后，原 Cookie 直接复用，不需要再收一次短信。
    await _seedConsent(store, widened);
    await state.reconcilePluginSessions();
    fields = state.pluginSessionFields(_pluginId);
    expect(fields['authBlockReason'], '');
    expect(fields['sessionRestorePending'], isTrue);
    await state.verifyPluginSessionPersisted(_pluginId);
    expect(state.pluginSessionFields(_pluginId)['authState'], 'signedIn');
    state.dispose();
  });

  test('本地安装包换文件名（来源标签变化）不清除会话记录', () async {
    final keyStore = InMemoryKeyStore();
    final crypto = CryptoService();
    final now = DateTime.utc(2026, 12, 24, 10);
    const firstSource = 'local://bundle/cn.demo-0.5.4.zip';
    const secondSource = 'local://bundle/cn.demo-0.5.5.zip';
    final first = _plugin(source: firstSource, version: '0.5.4');
    final store = _SessionPluginStore(
      rootDirectory: _storeRoot(dir),
      plugin: first,
    );
    final state = await _startState(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
      store: store,
      now: () => now,
    );
    await _seedConsent(store, first);
    await _seedPersistentCookieAndActivate(state, now);
    await state.verifyPluginSessionPersisted(_pluginId);
    expect(state.pluginSessionFields(_pluginId)['authState'], 'signedIn');

    // 只换包名与版本，不重新确认授权：这正是升级真实路径。
    final updated = _plugin(source: secondSource, version: '0.5.5');
    store.replacePlugin(updated);
    expect(
      await store.consentStore.hasRuntimeAuthorization(
        pluginId: _pluginId,
        publisherKeyId: updated.publisherKeyId,
        source: secondSource,
        permissions: updated.manifest.permissions,
      ),
      isTrue,
      reason: '本地来源应按插件身份归一，换文件名不算授权范围变化',
    );
    await state.reconcilePluginSessions();
    final fields = state.pluginSessionFields(_pluginId);
    expect(fields['authState'], 'signedIn', reason: '升级不应打断已登录会话');
    expect(fields['authenticated'], '1');
    expect(fields['authBlockReason'], '');
    expect(
      await PluginSessionStore(
        directory: dir,
        keyStore: keyStore,
        crypto: crypto,
      ).load(),
      contains(_pluginId),
    );
    await state.verifyPluginSessionPersisted(_pluginId);
    expect(state.pluginSessionFields(_pluginId)['authState'], 'signedIn');
    state.dispose();
  });

  test('升级前写入的旧指纹会话记录就地迁移而不是删除', () async {
    final keyStore = InMemoryKeyStore();
    final crypto = CryptoService();
    final now = DateTime.utc(2026, 12, 24, 10);
    const legacySource = 'local://bundle/cn.demo-0.5.3.zip';
    final plugin = _plugin(source: legacySource);
    final store = _SessionPluginStore(
      rootDirectory: _storeRoot(dir),
      plugin: plugin,
    );
    final state = await _startState(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
      store: store,
      now: () => now,
    );
    await _seedConsent(store, plugin);
    await _seedPersistentCookieAndActivate(state, now);
    final binding = await PluginSessionStore.computeVaultBinding(dir);
    expect(binding, isNotNull);
    // 复刻升级前的记录形态：指数字段是含来源与权限的授权指纹。
    final legacyStore = PluginSessionStore(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
    );
    await legacyStore.put(
      PluginSessionRecord(
        pluginId: _pluginId,
        sessionKey: '$_pluginId#session',
        fingerprint: pluginConsentFingerprint(
          pluginId: _pluginId,
          publisherKeyId: plugin.publisherKeyId,
          source: legacySource,
          permissions: plugin.manifest.permissions,
        ),
        publisherKeyId: plugin.publisherKeyId!,
        source: legacySource,
        vaultBinding: binding!,
        maskedIdentifier: '138****0000',
        activatedAt: now.subtract(const Duration(minutes: 5)),
        expiresAt: now.add(const Duration(days: 6)),
        cookies: [_cookie(now.add(const Duration(days: 2)))],
      ),
    );
    state.dispose();

    final store2 = _SessionPluginStore(
      rootDirectory: _storeRoot(dir),
      plugin: plugin,
    );
    final state2 = await _startState(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
      store: store2,
      now: () => now,
      createVault: false,
    );
    expect(state2.pluginSessionFields(_pluginId)['sessionRestorePending'], isTrue);
    final migrated = (await PluginSessionStore(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
    ).load())[_pluginId];
    expect(migrated, isNotNull);
    expect(
      migrated!.fingerprint,
      pluginSessionFingerprint(
        pluginId: _pluginId,
        publisherKeyId: plugin.publisherKeyId,
      ),
      reason: '迁移后指纹只含插件与发布者',
    );
    expect(migrated.source, 'local://bundle');
    state2.dispose();
  });

  test('卸载、发布者变化与保险库切换仍清除会话记录', () async {
    final keyStore = InMemoryKeyStore();
    final crypto = CryptoService();
    final now = DateTime.utc(2026, 12, 24, 10);
    final plugin = _plugin();

    Future<void> persistForCase({
      required Directory caseDir,
      required ExternalPlugin casePlugin,
    }) async {
      final store = _SessionPluginStore(
        rootDirectory: _storeRoot(caseDir),
        plugin: casePlugin,
      );
      final state = await _startState(
        directory: caseDir,
        keyStore: keyStore,
        crypto: crypto,
        store: store,
        now: () => now,
      );
      await _seedConsent(store, casePlugin);
      await _seedPersistentCookieAndActivate(state, now);
      state.dispose();
    }

    final cases = <String, Future<void> Function(Directory, ExternalPlugin)>{
      'uninstalled': (caseDir, basePlugin) async {
        await persistForCase(caseDir: caseDir, casePlugin: basePlugin);
        final store = _SessionPluginStore(
          rootDirectory: _storeRoot(caseDir),
          plugin: basePlugin,
        ).._installed = null;
        final state = await _startState(
          directory: caseDir,
          keyStore: keyStore,
          crypto: crypto,
          store: store,
          now: () => now,
          createVault: false,
        );
        expect(state.pluginSessionFields(_pluginId)['authState'], 'signedOut');
        state.dispose();
      },
      'publisher-changed': (caseDir, basePlugin) async {
        await persistForCase(caseDir: caseDir, casePlugin: basePlugin);
        final changed = _plugin(publisher: 'ed25519:fedcba9876543210');
        final store = _SessionPluginStore(
          rootDirectory: _storeRoot(caseDir),
          plugin: changed,
        );
        await _seedConsent(store, changed);
        final state = await _startState(
          directory: caseDir,
          keyStore: keyStore,
          crypto: crypto,
          store: store,
          now: () => now,
          createVault: false,
        );
        expect(state.pluginSessionFields(_pluginId)['authState'], 'signedOut');
        expect(
          state.pluginSessionTransport.hasUnexpiredCookies('$_pluginId#session'),
          isFalse,
        );
        state.dispose();
      },
    };

    for (final entry in cases.entries) {
      final caseDir = Directory(
        '${dir.path}${Platform.pathSeparator}${entry.key}',
      );
      await caseDir.create(recursive: true);
      await entry.value(caseDir, plugin);
      expect(
        await PluginSessionStore(
          directory: caseDir,
          keyStore: keyStore,
          crypto: crypto,
        ).load(),
        isEmpty,
        reason: '${entry.key} 必须清除旧会话记录',
      );
    }

    final switchDir = Directory(
      '${dir.path}${Platform.pathSeparator}switch_vault',
    );
    await switchDir.create(recursive: true);
    await persistForCase(caseDir: switchDir, casePlugin: plugin);
    final otherVaultDir = Directory(
      '${dir.path}${Platform.pathSeparator}other_vault',
    );
    await otherVaultDir.create(recursive: true);
    final otherVault = Vault(
      directory: otherVaultDir,
      keyStore: keyStore,
      crypto: crypto,
    );
    await otherVault.create();
    await File(
      '${otherVaultDir.path}${Platform.pathSeparator}${Vault.fileName}',
    ).copy('${switchDir.path}${Platform.pathSeparator}${Vault.fileName}');
    otherVault.dispose();
    final store = _SessionPluginStore(
      rootDirectory: _storeRoot(switchDir),
      plugin: plugin,
    );
    final state = await _startState(
      directory: switchDir,
      keyStore: keyStore,
      crypto: crypto,
      store: store,
      now: () => now,
      createVault: false,
    );
    expect(state.pluginSessionFields(_pluginId)['authState'], 'signedOut');
    expect(
      state.pluginSessionTransport.hasUnexpiredCookies('$_pluginId#session'),
      isFalse,
    );
    state.dispose();
    expect(
      await PluginSessionStore(
        directory: switchDir,
        keyStore: keyStore,
        crypto: crypto,
      ).load(),
      isEmpty,
    );
  });

  test('停用触发插件商店监听即时挂起，logout 清空 Cookie 与持久记录，重启 signedOut', () async {
    final keyStore = InMemoryKeyStore();
    final crypto = CryptoService();
    var now = DateTime.utc(2026, 12, 24, 10);
    final plugin = _plugin();
    final store1 = _SessionPluginStore(
      rootDirectory: _storeRoot(dir),
      plugin: plugin,
    );
    final state1 = await _startState(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
      store: store1,
      now: () => now,
    );
    await _seedConsent(store1, plugin);
    await _seedPersistentCookieAndActivate(state1, now);
    await state1.verifyPluginSessionPersisted(_pluginId);
    expect(state1.pluginSessionFields(_pluginId)['authState'], 'signedIn');

    await store1.setEnabled(_pluginId, false);
    expect(
      await store1.consentStore.hasRuntimeAuthorization(
        pluginId: _pluginId,
        publisherKeyId: plugin.publisherKeyId,
        source: plugin.source,
        permissions: plugin.manifest.permissions,
      ),
      isTrue,
    );
    await _waitFor(
      () => state1.pluginSessionFields(_pluginId)['authState'] == 'signedOut',
    );
    expect(
      state1.pluginSessionFields(_pluginId)['authBlockReason'],
      'disabled',
    );
    expect(
      state1.pluginSessionTransport.hasUnexpiredCookies('$_pluginId#session'),
      isFalse,
    );
    expect(
      await PluginSessionStore(
        directory: dir,
        keyStore: keyStore,
        crypto: crypto,
      ).load(),
      contains(_pluginId),
      reason: '停用只挂起，记录留待重新启用后恢复',
    );
    state1.dispose();

    final store2 = _SessionPluginStore(
      rootDirectory: _storeRoot(dir),
      plugin: plugin,
    );
    final state2 = await _startState(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
      store: store2,
      now: () => now,
      createVault: false,
    );
    await _seedConsent(store2, plugin);
    await _seedPersistentCookieAndActivate(state2, now);
    await state2.verifyPluginSessionPersisted(_pluginId);
    final cleared = await state2.logoutPluginSession(_pluginId);
    expect(cleared['authState'], 'signedOut');
    expect(cleared['authenticated'], '');
    expect(
      state2.pluginSessionTransport.hasUnexpiredCookies('$_pluginId#session'),
      isFalse,
    );
    expect(
      await PluginSessionStore(
        directory: dir,
        keyStore: keyStore,
        crypto: crypto,
      ).load(),
      isEmpty,
    );
    for (final name in [
      PluginSessionStore.fileName,
      PluginSessionStore.backupName,
      PluginSessionStore.tmpName,
    ]) {
      expect(
        await File('${dir.path}${Platform.pathSeparator}$name').exists(),
        isFalse,
        reason: 'logout 必须删除 $name',
      );
    }
    state2.dispose();

    final store3 = _SessionPluginStore(
      rootDirectory: _storeRoot(dir),
      plugin: plugin,
    );
    final state3 = await _startState(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
      store: store3,
      now: () => now,
      createVault: false,
    );
    expect(state3.pluginSessionFields(_pluginId)['authState'], 'signedOut');
    expect(
      state3.pluginSessionTransport.hasUnexpiredCookies('$_pluginId#session'),
      isFalse,
    );
    state3.dispose();
  });

  test('持久化失败按失败关闭清理运行时会话与 Cookie', () async {
    final keyStore = InMemoryKeyStore();
    final crypto = CryptoService();
    final now = DateTime.utc(2026, 12, 24, 10);
    final plugin = _plugin();
    final store = _SessionPluginStore(
      rootDirectory: _storeRoot(dir),
      plugin: plugin,
    );
    final state = await _startState(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
      store: store,
      now: () => now,
    );
    await _seedConsent(store, plugin);
    final tmpBlock = Directory(
      '${dir.path}${Platform.pathSeparator}${PluginSessionStore.tmpName}',
    );
    await tmpBlock.create(recursive: true);
    final restored = state.pluginSessionTransport.restorePersistentCookies(
      '$_pluginId#session',
      [_cookie(now.add(const Duration(days: 1)))],
      allowedOrigins: const {_origin},
      now: now,
    );
    expect(restored, 1);
    final fields = await state.activatePluginSessionPersisted(
      _pluginId,
      '13800000000',
    );
    expect(fields['authState'], 'signedOut');
    expect(fields['authenticated'], '');
    expect(
      state.pluginSessionTransport.hasUnexpiredCookies('$_pluginId#session'),
      isFalse,
    );
    expect(await _sessionFile(dir).exists(), isFalse);
    state.dispose();
    await tmpBlock.delete(recursive: true);
  });

  test('HostBroker verifySession 仅在待验证提升成功后返回，失败关闭上抛', () async {
    final grant = PluginGrant.fromApproved(
      PluginCapability.networkRequest,
      const [_origin],
    );
    final success = _StubSessionBridge(
      verifyFields: {'authState': 'signedIn', 'authPhoneMasked': '138****0000'},
    );
    final broker = HostBroker(
      transport: _NoopTransport(),
      grants: {_pluginId: grant},
      session: success,
    );
    final fields = await broker.verifySession(_pluginId);
    expect(fields['authState'], 'signedIn');
    expect(success.verifyCalls, 1);
    expect(broker.trace.last['type'], 'session_verify');

    final failure = _StubSessionBridge(
      verifyFields: {
        'authState': 'reauthRequired',
        'authPhoneMasked': '138****0000',
      },
    );
    final failingBroker = HostBroker(
      transport: _NoopTransport(),
      grants: {_pluginId: grant},
      session: failure,
    );
    await expectLater(
      failingBroker.verifySession(_pluginId),
      throwsA(
        isA<PluginFailure>().having(
          (error) => error.code,
          'code',
          'SESSION_VERIFY_FAILED',
        ),
      ),
    );

    final denied = HostBroker(
      transport: _NoopTransport(),
      grants: {
        _pluginId: PluginGrant.fromApproved(
          PluginCapability.storagePlugin,
          const [],
        ),
      },
      session: success,
    );
    await expectLater(
      denied.verifySession(_pluginId),
      throwsA(
        isA<PluginFailure>().having(
          (error) => error.code,
          'code',
          'PERMISSION_DENIED',
        ),
      ),
    );
  });
}
