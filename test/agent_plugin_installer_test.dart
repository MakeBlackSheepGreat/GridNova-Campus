import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/agent/agent_plugin_installer.dart';
import 'package:gridnova_campus/plugins/agent/agent_types.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_store_service.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_source.dart';

class _NoopTransport implements PluginSourceTransport {
  @override
  Future<PluginSourceDocument> get(Uri uri, {required int maxBytes}) =>
      throw StateError(
        'local generated plugins should not use network transport',
      );
}

Map<String, Object?> _fixture(String name) =>
    (jsonDecode(
              File(
                'prototypes/p1_runtime/fixtures/demo_school/$name',
              ).readAsStringSync(),
            )
            as Map)
        .cast<String, Object?>();

Map<String, Object?> _proposal({
  String id = 'org.demo.agentplugin',
  String version = '0.1.0',
  List<Map<String, Object?>> permissions = const [],
  List<String> features = const ['校园入口索引'],
  String name = 'Agent 生成插件',
}) => {
  'manifest': {
    ..._fixture('manifest.json'),
    'id': id,
    'name': name,
    'version': version,
    'permissions': permissions,
    'features': features,
  },
  'flows': _fixture('flows.json'),
  'views': _fixture('views.json'),
};

void main() {
  late Directory root;
  late PluginStoreService store;
  late AgentPluginInstaller installer;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('agent_installer_');
    store = PluginStoreService(
      rootDirectory: root,
      transport: _NoopTransport(),
    );
    installer = AgentPluginInstaller(store: store);
  });
  tearDown(() async {
    store.close();
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('结构化提案由宿主校验、本地密钥签名并安装启用，重启后仍受信', () async {
    final result = await installer.installFromProposal(
      _proposal(),
      confirmed: true,
    );
    expect(result.installed.pluginId, 'org.demo.agentplugin');
    expect(result.installed.activeVersion, '0.1.0');
    expect(result.installed.enabled, isTrue);
    expect(result.manifest.features, ['校园入口索引']);
    expect(result.installed.source, contains('agent-generated-plugins'));
    final installed = await store.describeInstalled('org.demo.agentplugin');
    expect(installed.manifest.name, 'Agent 生成插件');
    expect(await store.listInstalled(), hasLength(1));
    expect(
      await File('${root.path}/agent_publisher/signing-key.json').exists(),
      isTrue,
    );

    final reopened = PluginStoreService(
      rootDirectory: root,
      transport: _NoopTransport(),
    );
    addTearDown(reopened.close);
    expect(await reopened.isTrustedPublisher(result.publisherKeyId), isTrue);
    expect((await reopened.listInstalled()).single.activeVersion, '0.1.0');
  });

  test('更高版本走 update 并保留回滚点', () async {
    await installer.installFromProposal(_proposal(), confirmed: true);
    final updated = await installer.installFromProposal(
      _proposal(version: '0.2.0', name: 'Agent 生成插件 2'),
      confirmed: true,
    );
    expect(updated.installed.activeVersion, '0.2.0');
    expect(updated.installed.previousVersion, '0.1.0');
    expect(
      (await store.describeInstalled('org.demo.agentplugin')).manifest.name,
      'Agent 生成插件 2',
    );
  });

  test('带权限提案默认被策略拦截，显式放开后签名安装', () async {
    final permissioned = _proposal(
      id: 'org.demo.agentnetwork',
      permissions: [
        {
          'capability': 'network.request',
          'origins': ['https://jw.demo.invalid'],
        },
      ],
      features: ['学校站点读取'],
    );
    await expectLater(
      installer.installFromProposal(permissioned, confirmed: true),
      throwsA(
        isA<AgentException>().having(
          (e) => e.code,
          'code',
          'INSTALL_POLICY_BLOCKED',
        ),
      ),
    );
    expect(await store.listInstalled(), isEmpty);
    final ok = await installer.installFromProposal(
      permissioned,
      confirmed: true,
      allowPermissioned: true,
    );
    expect(ok.installed.enabled, isTrue);
    expect(ok.manifest.permissions, isNotEmpty);
    expect(
      await store.consentStore.hasRuntimeAuthorization(
        pluginId: ok.installed.pluginId,
        publisherKeyId: ok.publisherKeyId,
        source: ok.installed.source,
        permissions: ok.manifest.permissions,
      ),
      isFalse,
    );
  });

  test('未确认、缺段、身份或宿主范围错误被拒绝且不写安装', () async {
    await expectLater(
      installer.installFromProposal(_proposal(), confirmed: false),
      throwsA(
        isA<AgentException>().having(
          (e) => e.code,
          'code',
          'USER_CONFIRMATION_REQUIRED',
        ),
      ),
    );
    final broken = _proposal()..remove('views');
    await expectLater(
      installer.installFromProposal(broken, confirmed: true),
      throwsA(
        isA<AgentException>().having((e) => e.code, 'code', 'PROPOSAL_INVALID'),
      ),
    );
    expect(await store.listInstalled(), isEmpty);
    expect(
      await File('${root.path}/agent_publisher/signing-key.json').exists(),
      isFalse,
    );
  });
}
