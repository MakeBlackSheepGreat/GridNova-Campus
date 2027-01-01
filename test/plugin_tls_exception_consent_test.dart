import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_store_service.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_consent.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_package.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_signing.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_source.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

const String _pluginId = 'org.demo.tls';
const String _publisher = 'ed25519:abcdef0123456789';
const String _source = 'local://bundle/tls-demo.zip';
const List<Map<String, Object?>> _permissions = [
  {
    'capability': 'network.request',
    'origins': ['https://school.example', 'https://tls.example'],
  },
  {
    'capability': 'browser.session',
    'origins': ['https://browser.example'],
  },
  {'capability': 'data.write', 'origins': <Object?>[]},
];

Map<String, Object?> _manifest({
  String version = '0.1.0',
  List<Map<String, Object?>> permissions = _permissions,
}) => {
  'schemaVersion': 2,
  'id': _pluginId,
  'name': 'TLS 例外回归',
  'description': '合成插件 TLS 例外授权生命周期',
  'functionType': 'page',
  'category': 'tools',
  'version': version,
  'hostRange': '>=1.0.0 <2.0.0',
  'license': 'MIT',
  'permissions': permissions,
  'dependencies': <Object?>[],
  'entry': {'flows': 'flows.json', 'views': 'views.json'},
  'contributes': [
    {'slot': 'ui.page', 'flow': 'load', 'view': 'home'},
  ],
};

Map<String, Object?> _flows() => {
  'schemaVersion': 2,
  'flows': {
    'load': {
      'id': 'load',
      'steps': [
        {'id': 'seed', 'op': 'set', 'value': 'ready', 'saveAs': 'status'},
      ],
    },
  },
};

Map<String, Object?> _views() => {
  'schemaVersion': 2,
  'pages': {
    'home': {
      'title': 'TLS',
      'root': {
        'type': 'column',
        'children': [
          {
            'type': 'styledText',
            'value': {'field': 'status'},
            'style': 'body',
          },
        ],
      },
    },
  },
};

ExternalPlugin _plugin({
  String version = '0.1.0',
  List<Map<String, Object?>> permissions = _permissions,
}) => ExternalPlugin.fromJson(
  manifestSource: jsonEncode(
    _manifest(version: version, permissions: permissions),
  ),
  flowsSource: jsonEncode(_flows()),
  viewsSource: jsonEncode(_views()),
).withInstallIdentity(publisherKeyId: _publisher, source: _source);

Future<(PublisherKeyPair, ResolvedPluginCandidate)> _signedCandidate({
  PublisherKeyPair? key,
  String version = '0.1.0',
  List<Map<String, Object?>> permissions = _permissions,
}) async {
  final publisherKey = key ?? await PublisherKeyPair.generate();
  final package = PluginPackage.fromSources(
    manifest: _manifest(version: version, permissions: permissions),
    flows: _flows(),
    views: _views(),
  );
  final candidate = ResolvedPluginCandidate(
    source: const PluginSourceRef(
      provider: PluginSourceProvider.github,
      owner: 'demo',
      repo: 'plugins',
    ),
    descriptorUri: Uri.parse(
      'https://raw.githubusercontent.com/demo/plugins/main/publisher.json',
    ),
    artifactUri: Uri.parse(
      'https://raw.githubusercontent.com/demo/plugins/main/plugin.gnplugin',
    ),
    package: package,
    signature: await publisherKey.sign(package),
    publisher: PublisherDescriptor.fromKey(publisherKey.publicKey),
  );
  return (publisherKey, candidate);
}

Directory _tempDir(String prefix) {
  final dir = Directory.systemTemp.createTempSync(prefix);
  addTearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });
  return dir;
}

class _CapturingTransport implements NetworkTransport {
  TransportRequest? request;

  @override
  Future<TransportResponse> send(TransportRequest value) async {
    request = value;
    return const TransportResponse(status: 200, body: '{}');
  }
}

void main() {
  test('TLS 例外按插件、发布者、来源、权限快照和精确 network.request 源隔离', () async {
    final dir = _tempDir('plugin_tls_consent_unit_');
    final store = PluginConsentStore(dir);
    final plugin = _plugin();
    final permissions = plugin.manifest.permissions;

    await store.rememberInstallConsent(
      pluginId: _pluginId,
      publisherKeyId: _publisher,
      source: _source,
      permissions: permissions,
    );
    expect(
      await store.hasTlsExceptionConsent(
        pluginId: _pluginId,
        publisherKeyId: _publisher,
        source: _source,
        permissions: permissions,
        origin: 'https://school.example',
      ),
      isFalse,
      reason: '安装授权和清单声明都不能自动成为 TLS 例外',
    );
    expect(
      await store.tlsExceptionOriginsFor(
        pluginId: _pluginId,
        publisherKeyId: _publisher,
        source: _source,
        permissions: permissions,
      ),
      isEmpty,
    );

    await store.rememberTlsExceptionConsent(
      pluginId: _pluginId,
      publisherKeyId: _publisher,
      source: _source,
      permissions: permissions,
      origin: 'https://School.Example',
    );
    expect(
      await PluginConsentStore(dir).tlsExceptionOriginsFor(
        pluginId: _pluginId,
        publisherKeyId: _publisher,
        source: _source,
        permissions: permissions,
      ),
      {'https://school.example'},
    );
    for (final mismatch in [
      (publisher: 'ed25519:ffffffffffffffff', source: _source),
      (publisher: _publisher, source: 'https://github.com/other/plugins'),
    ]) {
      expect(
        await store.hasTlsExceptionConsent(
          pluginId: _pluginId,
          publisherKeyId: mismatch.publisher,
          source: mismatch.source,
          permissions: permissions,
          origin: 'https://school.example',
        ),
        isFalse,
      );
    }

    await expectLater(
      store.rememberTlsExceptionConsent(
        pluginId: _pluginId,
        publisherKeyId: _publisher,
        source: _source,
        permissions: permissions,
        origin: 'https://browser.example',
      ),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'TLS_EXCEPTION_ORIGIN_NOT_APPROVED',
        ),
      ),
      reason: 'browserSession 的源不能充当 network.request TLS 例外',
    );

    await store.remember(
      pluginId: _pluginId,
      publisherKeyId: _publisher,
      source: _source,
      permissions: permissions,
      kind: 'page',
    );
    expect(
      await store.hasTlsExceptionConsent(
        pluginId: _pluginId,
        publisherKeyId: _publisher,
        source: _source,
        permissions: permissions,
        origin: 'https://tls.example',
      ),
      isFalse,
      reason: '旧运行记录没有 TLS purpose/scope，不能升级为例外',
    );

    await store.retainAuthorizationFor(
      pluginId: _pluginId,
      publisherKeyId: _publisher,
      source: _source,
      permissions: permissions,
    );
    expect(
      await store.tlsExceptionOriginsFor(
        pluginId: _pluginId,
        publisherKeyId: _publisher,
        source: _source,
        permissions: permissions,
      ),
      {'https://school.example'},
      reason: '同范围启停或回滚保留一次性确认结果',
    );

    final expanded = [
      {
        'capability': 'network.request',
        'origins': [
          'https://school.example',
          'https://tls.example',
          'https://new.example',
        ],
      },
      {
        'capability': 'browser.session',
        'origins': ['https://browser.example'],
      },
      {'capability': 'data.write', 'origins': <Object?>[]},
    ];
    await store.retainAuthorizationFor(
      pluginId: _pluginId,
      publisherKeyId: _publisher,
      source: _source,
      permissions: _plugin(permissions: expanded).manifest.permissions,
    );
    expect(
      await store.tlsExceptionOriginsFor(
        pluginId: _pluginId,
        publisherKeyId: _publisher,
        source: _source,
        permissions: _plugin(permissions: expanded).manifest.permissions,
      ),
      isEmpty,
      reason: '权限快照变化后旧例外立即失效',
    );

    await store.revokePlugin(_pluginId);
    expect(
      await store.tlsExceptionOriginsFor(
        pluginId: _pluginId,
        publisherKeyId: _publisher,
        source: _source,
        permissions: permissions,
      ),
      isEmpty,
    );
  });

  test('AppState 默认严格，确认后才启用精确源，停用/撤回/卸载/权限变化立即严格', () async {
    final root = _tempDir('plugin_tls_consent_lifecycle_');
    final service = PluginStoreService(
      rootDirectory: Directory('${root.path}${Platform.pathSeparator}host'),
    );
    final state = AppState(pluginStore: service);
    addTearDown(() {
      state.dispose();
      service.close();
    });
    final first = await _signedCandidate();
    final key = first.$1;
    await service.installOrUpdate(
      first.$2,
      userApproved: true,
      permissionsConfirmed: true,
    );
    expect(state.pluginStore, isNotNull);
    await state.refreshPluginTransportPolicy();

    expect(state.pluginSessionTransport.tlsExceptionPolicy.isStrict, isTrue);
    expect(
      state.pluginSessionTransport.tlsExceptionPolicy.auditView,
      isEmpty,
      reason: '清单声明的 network.request 源不会自动放行自签证书',
    );
    expect(
      await state.authorizePluginTlsException(
        _pluginId,
        'https://browser.example',
      ),
      isFalse,
    );
    expect(
      await state.authorizePluginTlsException(
        _pluginId,
        'https://other.example',
      ),
      isFalse,
    );
    expect(
      await state.authorizePluginTlsException(
        _pluginId,
        'https://school.example',
      ),
      isTrue,
    );
    expect(state.pluginSessionTransport.tlsExceptionPolicy.auditView, {
      '$_pluginId#session': {'https://school.example'},
    });

    await service.setEnabled(_pluginId, false);
    await state.refreshPluginTransportPolicy();
    expect(state.pluginSessionTransport.tlsExceptionPolicy.isStrict, isTrue);
    await service.setEnabled(_pluginId, true);
    await state.refreshPluginTransportPolicy();
    expect(
      state.pluginSessionTransport.tlsExceptionPolicy.auditView,
      {
        '$_pluginId#session': {'https://school.example'},
      },
      reason: '同范围重新启用复用一次性确认记录',
    );

    final expanded = [
      {
        'capability': 'network.request',
        'origins': [
          'https://school.example',
          'https://tls.example',
          'https://new.example',
        ],
      },
      {
        'capability': 'browser.session',
        'origins': ['https://browser.example'],
      },
      {'capability': 'data.write', 'origins': <Object?>[]},
    ];
    final second = await _signedCandidate(
      key: key,
      version: '0.1.1',
      permissions: expanded,
    );
    await service.installOrUpdate(
      second.$2,
      userApproved: true,
      permissionsConfirmed: true,
    );
    await state.refreshPluginTransportPolicy();
    expect(
      state.pluginSessionTransport.tlsExceptionPolicy.isStrict,
      isTrue,
      reason: '权限指纹变化后旧 TLS 例外不能沿用',
    );

    await state.authorizePluginTlsException(_pluginId, 'https://new.example');
    await service.revokeConsent(_pluginId);
    await state.refreshPluginTransportPolicy();
    expect(state.pluginSessionTransport.tlsExceptionPolicy.isStrict, isTrue);
    expect(
      await state.hasPluginTlsException(_pluginId, 'https://new.example'),
      isFalse,
    );

    final installed = await service.loadActive(_pluginId);
    await service.consentStore.rememberInstallConsent(
      pluginId: _pluginId,
      publisherKeyId: installed.publisherKeyId,
      source: installed.source,
      permissions: installed.manifest.permissions,
    );
    await state.refreshPluginTransportPolicy();
    expect(
      state.pluginSessionTransport.tlsExceptionPolicy.isStrict,
      isTrue,
      reason: '撤回后重新授权运行不会恢复已清除的 TLS 例外',
    );

    await service.uninstall(_pluginId);
    await state.refreshPluginTransportPolicy();
    expect(state.pluginSessionTransport.tlsExceptionPolicy.isStrict, isTrue);

    final agentInstall = await _signedCandidate(key: key, version: '0.1.2');
    await service.installOrUpdate(
      agentInstall.$2,
      userApproved: true,
      permissionsConfirmed: false,
    );
    await state.refreshPluginTransportPolicy();
    expect(
      state.pluginSessionTransport.tlsExceptionPolicy.isStrict,
      isTrue,
      reason: 'Agent 安装未取得安装权限确认时没有运行授权，TLS 保持严格',
    );
  });

  test('HostBroker 把当前能力的批准源随请求交给传输层逐跳复核', () async {
    final plugin = _plugin();
    final transport = _CapturingTransport();
    final broker = HostBroker(
      transport: transport,
      grants: {
        plugin.manifest.id: PluginGrant.fromApprovedPermissions([
          const PermissionRequest(
            capability: PluginCapability.networkRequest,
            origins: ['https://school.example'],
          ),
        ]),
      },
    );
    await broker.request(
      pluginId: plugin.manifest.id,
      capability: PluginCapability.networkRequest,
      method: 'GET',
      url: Uri.parse('https://school.example/data'),
    );
    expect(transport.request?.approvedOrigins, {'https://school.example'});
  });
}
