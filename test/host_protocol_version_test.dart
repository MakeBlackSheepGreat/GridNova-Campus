import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_marketplace.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_store_service.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_version.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_package.dart';

Map<String, Object?> _manifest(String hostRange) => {
  'schemaVersion': 1,
  'id': 'org.example.host',
  'name': '宿主协议',
  'version': '0.1.0',
  'hostRange': hostRange,
  'license': 'MIT',
  'permissions': <Object?>[],
  'dependencies': <Object?>[],
  'entry': {'flows': 'flows.json', 'views': 'views.json'},
  'contributes': [
    {'slot': 'ui.page', 'flow': 'main', 'view': 'home'},
  ],
};

const _flows = {
  'schemaVersion': 2,
  'flows': {
    'main': {
      'id': 'main',
      'steps': [
        {'id': 'seed', 'op': 'set', 'value': 'ready', 'saveAs': 'status'},
      ],
    },
  },
};

const _views = {
  'schemaVersion': 1,
  'pages': {
    'home': {
      'title': '页面',
      'root': {'type': 'text', 'value': 'ok'},
    },
  },
};

ExternalPlugin _plugin(String hostRange, {String? hostVersion}) =>
    ExternalPlugin.fromJson(
      manifestSource: jsonEncode(_manifest(hostRange)),
      flowsSource: jsonEncode(_flows),
      viewsSource: jsonEncode(_views),
      hostVersion: hostVersion ?? kHostProtocolVersion,
    );

PluginPackage _package(String hostRange, {String? hostVersion}) =>
    PluginPackage.fromSources(
      manifest: _manifest(hostRange),
      flows: _flows,
      views: _views,
      hostVersion: hostVersion ?? kHostProtocolVersion,
    );

void main() {
  test('宿主协议版本集中为 1.26.0 并被商店与市场默认采用', () {
    expect(kHostProtocolVersion, '1.26.0');
    final root = Directory.systemTemp.createTempSync('host_protocol');
    addTearDown(() => root.deleteSync(recursive: true));
    expect(PluginStoreService(rootDirectory: root).hostVersion, '1.26.0');
    expect(
      PluginMarketplace(
        rootDirectory: root,
        trustedPublishers: const {},
      ).hostVersion,
      '1.26.0',
    );
  });

  test('默认宿主版本兼容原始包并接受声明 1.1.0~1.26.0 下限的插件', () {
    expect(_plugin('>=1.0.0 <2.0.0').manifest.hostRange, '>=1.0.0 <2.0.0');
    expect(_plugin('>=1.1.0 <2.0.0').manifest.version, '0.1.0');
    expect(_plugin('>=1.2.0 <2.0.0').manifest.version, '0.1.0');
    expect(_plugin('>=1.3.0 <2.0.0').manifest.version, '0.1.0');
    expect(_plugin('>=1.4.0 <2.0.0').manifest.version, '0.1.0');
    expect(_plugin('>=1.5.0 <2.0.0').manifest.version, '0.1.0');
    expect(_plugin('>=1.5.1 <2.0.0').manifest.version, '0.1.0');
    expect(_plugin('>=1.6.0 <2.0.0').manifest.version, '0.1.0');
    expect(_plugin('>=1.7.0 <2.0.0').manifest.version, '0.1.0');
    expect(_plugin('>=1.8.0 <2.0.0').manifest.version, '0.1.0');
    expect(_plugin('>=1.9.0 <2.0.0').manifest.version, '0.1.0');
    expect(_plugin('>=1.10.0 <2.0.0').manifest.version, '0.1.0');
    expect(_plugin('>=1.11.0 <2.0.0').manifest.version, '0.1.0');
    expect(_plugin('>=1.12.0 <2.0.0').manifest.version, '0.1.0');
    expect(_plugin('>=1.13.0 <2.0.0').manifest.version, '0.1.0');
    expect(_plugin('>=1.14.0 <2.0.0').manifest.version, '0.1.0');
    expect(_plugin('>=1.15.0 <2.0.0').manifest.version, '0.1.0');
    expect(_plugin('>=1.16.0 <2.0.0').manifest.version, '0.1.0');
    expect(_plugin('>=1.17.0 <2.0.0').manifest.version, '0.1.0');
    expect(_plugin('>=1.19.0 <2.0.0').manifest.version, '0.1.0');
    expect(_plugin('>=1.20.0 <2.0.0').manifest.version, '0.1.0');
    expect(_plugin('>=1.21.0 <2.0.0').manifest.version, '0.1.0');
    expect(_plugin('>=1.22.0 <2.0.0').manifest.version, '0.1.0');
    expect(_plugin('>=1.23.0 <2.0.0').manifest.version, '0.1.0');
    expect(_plugin('>=1.24.0 <2.0.0').manifest.version, '0.1.0');
    expect(_plugin('>=1.25.0 <2.0.0').manifest.version, '0.1.0');
    expect(_plugin('>=1.26.0 <2.0.0').manifest.version, '0.1.0');
    expect(
      () => _plugin('>=1.0.0 <1.1.0'),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'MANIFEST_HOST_INCOMPATIBLE',
        ),
      ),
    );
  });

  test('显式传入旧宿主版本仍按该版本判定', () {
    expect(
      () => _plugin('>=1.1.0 <2.0.0', hostVersion: '1.0.0'),
      throwsA(isA<PluginFailure>()),
    );
    expect(
      () => _plugin('>=1.12.0 <2.0.0', hostVersion: '1.11.0'),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'MANIFEST_HOST_INCOMPATIBLE',
        ),
      ),
    );
    expect(
      _plugin('>=1.0.0 <1.1.0', hostVersion: '1.0.0').hostVersion,
      '1.0.0',
    );
  });

  test('制品解析默认按 1.26.0 校验，不等同于无上限放行', () {
    final package = _package('>=1.1.0 <2.0.0');
    expect(package.hostRange, '>=1.1.0 <2.0.0');
    final restored = PluginPackage.fromArtifactJson(package.toJson());
    expect(restored.digest, package.digest);
    expect(restored.version, '0.1.0');
    final future = _package('>=1.27.0 <2.0.0', hostVersion: '1.27.0');
    expect(
      () => PluginPackage.fromArtifactJson(future.toJson()),
      throwsA(
        isA<PluginSdkException>().having(
          (failure) => failure.code,
          'code',
          'MANIFEST_HOST_INCOMPATIBLE',
        ),
      ),
    );
  });

  test('插件包解析为运行时对象时沿用默认协议版本', () {
    final plugin = _package('>=1.1.0 <2.0.0').toExternalPlugin();
    expect(plugin.hostVersion, '1.26.0');
    final future = _package('>=1.27.0 <2.0.0', hostVersion: '1.27.0');
    expect(() => future.toExternalPlugin(), throwsA(isA<PluginSdkException>()));
  });
}
