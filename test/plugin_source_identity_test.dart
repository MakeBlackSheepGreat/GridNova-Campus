import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_consent.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_source_identity.dart';

const String _pluginId = 'org.demo.source';
const String _publisher = 'ed25519:abcdef0123456789';
const String _origin = 'https://school.example';

const List<PermissionRequest> _permissions = [
  PermissionRequest(
    capability: PluginCapability.networkRequest,
    origins: [_origin],
  ),
];

Directory _tempDir(String prefix) {
  final dir = Directory.systemTemp.createTempSync(prefix);
  addTearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });
  return dir;
}

void main() {
  group('插件来源身份归一', () {
    test('本地安装包一律归一到同一身份，与文件名和版本无关', () {
      expect(pluginSourceIdentity('local://bundle/cn.demo-0.5.3.zip'), 'local://bundle');
      expect(pluginSourceIdentity('local://bundle/cn.demo-0.5.4.zip'), 'local://bundle');
      expect(pluginSourceIdentity('local://bundle/org.demo.plugin'), 'local://bundle');
      expect(pluginSourceIdentity('local'), 'local://bundle');
    });

    test('托管来源与空来源保持原样', () {
      expect(
        pluginSourceIdentity('https://github.com/demo/plugins'),
        'https://github.com/demo/plugins',
      );
      expect(pluginSourceIdentity('  '), '');
      expect(pluginSourceIdentity(null), '');
    });
  });

  group('授权范围不再随本地包文件名漂移', () {
    test('换包名重新安装仍命中同一授权范围', () async {
      final dir = _tempDir('plugin_source_identity_');
      final store = PluginConsentStore(dir);
      await store.rememberInstallConsent(
        pluginId: _pluginId,
        publisherKeyId: _publisher,
        source: 'local://bundle/cn.demo-0.5.3.zip',
        permissions: _permissions,
      );
      expect(
        await store.hasRuntimeAuthorization(
          pluginId: _pluginId,
          publisherKeyId: _publisher,
          source: 'local://bundle/cn.demo-0.5.4.zip',
          permissions: _permissions,
        ),
        isTrue,
      );
      // 升级路径会按新版本收敛授权范围：同范围必须保留而不是清掉。
      await store.retainAuthorizationFor(
        pluginId: _pluginId,
        publisherKeyId: _publisher,
        source: 'local://bundle/cn.demo-0.5.5.zip',
        permissions: _permissions,
      );
      expect(
        await store.hasRuntimeAuthorization(
          pluginId: _pluginId,
          publisherKeyId: _publisher,
          source: 'local://bundle/cn.demo-0.5.5.zip',
          permissions: _permissions,
        ),
        isTrue,
      );
    });

    test('发布者或权限范围变化仍然拒绝复用授权', () async {
      final dir = _tempDir('plugin_source_identity_');
      final store = PluginConsentStore(dir);
      await store.rememberInstallConsent(
        pluginId: _pluginId,
        publisherKeyId: _publisher,
        source: 'local://bundle/cn.demo-0.5.3.zip',
        permissions: _permissions,
      );
      expect(
        await store.hasRuntimeAuthorization(
          pluginId: _pluginId,
          publisherKeyId: 'ed25519:fedcba9876543210',
          source: 'local://bundle/cn.demo-0.5.3.zip',
          permissions: _permissions,
        ),
        isFalse,
      );
      expect(
        await store.hasRuntimeAuthorization(
          pluginId: _pluginId,
          publisherKeyId: _publisher,
          source: 'local://bundle/cn.demo-0.5.3.zip',
          permissions: const [
            PermissionRequest(
              capability: PluginCapability.networkRequest,
              origins: [_origin, 'https://other.example'],
            ),
          ],
        ),
        isFalse,
      );
    });

    test('升级前按原始来源写入的授权记录继续有效', () async {
      final dir = _tempDir('plugin_source_identity_');
      const legacySource = 'local://bundle/cn.demo-0.5.2.zip';
      // 复刻旧版本写下的记录：指纹按未归一的来源计算。
      final legacyFingerprint = pluginConsentFingerprint(
        pluginId: _pluginId,
        publisherKeyId: _publisher,
        source: legacySource,
        permissions: _permissions,
        purpose: kPluginInstallConsentPurpose,
        normalizeSource: false,
      );
      await File('${dir.path}${Platform.pathSeparator}plugin_consents.json')
          .writeAsString(
        jsonEncode({
          'format': kPluginConsentFormat,
          'formatVersion': kPluginConsentFormatVersion,
          'consents': [
            {
              'pluginId': _pluginId,
              'fingerprint': legacyFingerprint,
              'kind': kPluginInstallConsentKind,
              'approvedAt': '2026-12-31T10:00:00.000Z',
            },
          ],
        }),
      );
      final store = PluginConsentStore(dir);
      expect(
        await store.hasRuntimeAuthorization(
          pluginId: _pluginId,
          publisherKeyId: _publisher,
          source: legacySource,
          permissions: _permissions,
        ),
        isTrue,
      );
      // 历史记录不携带来源信息，只有来源未变时才能重算出同一指纹；
      // 换了包名的旧记录会走「挂起 + 重新确认一次」，不会静默丢登录态。
      expect(
        await store.retainAuthorizationFor(
          pluginId: _pluginId,
          publisherKeyId: _publisher,
          source: legacySource,
          permissions: _permissions,
        ).then(
          (_) => store.hasRuntimeAuthorization(
            pluginId: _pluginId,
            publisherKeyId: _publisher,
            source: legacySource,
            permissions: _permissions,
          ),
        ),
        isTrue,
      );
    });
  });
}
