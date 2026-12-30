import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/io_session_network_transport.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_session_store.dart';
import 'package:gridnova_campus/plugins/runtime/session_import.dart';

const String _pluginId = 'org.demo.campus';
const String _sessionKey = 'org.demo.campus#session';
const String _origin = 'https://jwxt.example.edu.cn';
final Uri _originUri = Uri.parse(_origin);
final DateTime _now = DateTime.utc(2026, 12, 30, 12);

Map<String, Object?> _manifestJson({
  List<Map<String, Object?>>? permissions,
  String? authEntry,
}) {
  return {
    'schemaVersion': 2,
    'id': _pluginId,
    'name': '合成会话插件',
    'description': 'D-33 会话导入夹具',
    'version': '0.2.0',
    'hostRange': '>=1.0.0 <2.0.0',
    'license': 'MIT',
    'permissions': permissions ?? _defaultPermissions,
    'dependencies': <Object?>[],
    'entry': {'flows': 'flows.json', 'views': 'views.json'},
    'contributes': [
      {'slot': 'ui.page', 'flow': 'load', 'view': 'home'},
    ],
    'authEntry': ?authEntry,
  };
}

const List<Map<String, Object?>> _defaultPermissions = [
  {
    'capability': 'session.import',
    'origins': [_origin],
  },
];

ExternalPluginManifest _parseManifest({
  List<Map<String, Object?>>? permissions,
  String? authEntry,
}) {
  return ExternalPluginManifest.parse(
    _manifestJson(permissions: permissions, authEntry: authEntry),
  );
}

void main() {
  group('Cookie 头解析', () {
    test('多对 Cookie 按分号拆分并去空格，绑定源的 host/path/hostOnly/secure', () {
      final cookies = parseSessionCookieHeader(
        'JSESSIONID=abc123; route=1 ; _zhcg=token-9',
        origin: _originUri,
        now: _now,
      );
      expect(cookies.map((c) => c.name), ['JSESSIONID', '_zhcg', 'route']);
      expect(cookies.map((c) => c.value), ['abc123', 'token-9', '1']);
      for (final cookie in cookies) {
        expect(cookie.domain, 'jwxt.example.edu.cn');
        expect(cookie.path, '/');
        expect(cookie.hostOnly, isTrue);
        expect(cookie.secure, isTrue);
        expect(cookie.expiresAt, _now.add(kSessionImportCookieTtl));
      }
    });

    test('默认有效期 7 天，可显式覆盖，非正数被拒绝', () {
      final cookies = parseSessionCookieHeader(
        'a=1',
        origin: _originUri,
        now: _now,
      );
      expect(cookies.single.expiresAt.difference(_now), const Duration(days: 7));
      final shortLived = parseSessionCookieHeader(
        'a=1',
        origin: _originUri,
        now: _now,
        ttl: const Duration(hours: 2),
      );
      expect(
        shortLived.single.expiresAt.difference(_now),
        const Duration(hours: 2),
      );
      expect(
        () => parseSessionCookieHeader(
          'a=1',
          origin: _originUri,
          now: _now,
          ttl: Duration.zero,
        ),
        throwsArgumentError,
      );
    });

    test('空项、残缺项与非法名字只跳过，不影响其余 Cookie', () {
      final cookies = parseSessionCookieHeader(
        ' ; ;=1;noequals; truncated=; bad name=1; a:b=2; ok=1',
        origin: _originUri,
        now: _now,
      );
      expect(cookies.map((c) => c.name), ['ok']);
      expect(cookies.single.value, '1');
    });

    test('空头与纯空项返回空列表', () {
      expect(
        parseSessionCookieHeader('', origin: _originUri, now: _now),
        isEmpty,
      );
      expect(
        parseSessionCookieHeader('   ;  ; ', origin: _originUri, now: _now),
        isEmpty,
      );
    });

    test('超过单值上限的值被跳过，恰好到上限仍保留', () {
      final oversized = 'x' * (kPluginSessionCookieMaxValueBytes + 1);
      final atLimit = 'y' * kPluginSessionCookieMaxValueBytes;
      final cookies = parseSessionCookieHeader(
        'big=$oversized; edge=$atLimit; small=1',
        origin: _originUri,
        now: _now,
      );
      expect(cookies.map((c) => c.name), ['edge', 'small']);
    });

    test('含换行的值被跳过，同一头里其余 Cookie 仍导入', () {
      final cookies = parseSessionCookieHeader(
        'a=1\r\ninjected=2; b=3',
        origin: _originUri,
        now: _now,
      );
      expect(cookies.map((c) => c.name), ['b']);
      expect(cookies.single.value, '3');
    });

    test('同名 Cookie 保留最后一次出现的值', () {
      final cookies = parseSessionCookieHeader(
        'sid=old; sid=new',
        origin: _originUri,
        now: _now,
      );
      expect(cookies.single.name, 'sid');
      expect(cookies.single.value, 'new');
    });

    test('条目数超过会话上限时截断', () {
      final header = [
        for (var i = 0; i < kPluginSessionStoreMaxCookies + 5; i++) 'c$i=$i',
      ].join('; ');
      final cookies = parseSessionCookieHeader(
        header,
        origin: _originUri,
        now: _now,
      );
      expect(cookies.length, kPluginSessionStoreMaxCookies);
    });

    test('非 HTTPS 源拒绝导入', () {
      expect(
        () => parseSessionCookieHeader(
          'a=1',
          origin: Uri.parse('http://jwxt.example.edu.cn'),
          now: _now,
        ),
        throwsA(
          isA<PluginFailure>().having(
            (error) => error.code,
            'code',
            'SESSION_IMPORT_ORIGIN_INVALID',
          ),
        ),
      );
    });
  });

  group('导入后能被会话传输读回', () {
    IoSessionNetworkTransport? transport;

    tearDown(() {
      transport?.close();
      transport = null;
    });

    test('restore 后 exportPersistentCookies 读回同一批 Cookie', () {
      transport = IoSessionNetworkTransport();
      final parsed = parseSessionCookieHeader(
        'JSESSIONID=abc123; route=1',
        origin: _originUri,
        now: _now,
      );
      final restored = transport!.restorePersistentCookies(
        _sessionKey,
        parsed,
        allowedOrigins: const [_origin],
        now: _now,
      );
      expect(restored, 2);
      final exported = transport!.exportPersistentCookies(
        _sessionKey,
        allowedOrigins: const [_origin],
        now: _now,
      );
      expect(exported.length, 2);
      for (final cookie in exported) {
        final source = parsed.firstWhere((item) => item.name == cookie.name);
        expect(cookie.value, source.value);
        expect(cookie.domain, 'jwxt.example.edu.cn');
        expect(cookie.path, '/');
        expect(cookie.hostOnly, isTrue);
        expect(cookie.secure, isTrue);
        expect(cookie.expiresAt.toUtc(), source.expiresAt.toUtc());
      }
    });

    test('源不在授权范围时整批不导入', () {
      transport = IoSessionNetworkTransport();
      final parsed = parseSessionCookieHeader(
        'JSESSIONID=abc123',
        origin: _originUri,
        now: _now,
      );
      expect(
        transport!.restorePersistentCookies(
          _sessionKey,
          parsed,
          allowedOrigins: const ['https://other.example.edu.cn'],
          now: _now,
        ),
        0,
      );
      expect(
        transport!.hasUnexpiredCookies(_sessionKey, now: _now),
        isFalse,
      );
    });

    test('过期 Cookie 不会被恢复，也不会被导出', () {
      transport = IoSessionNetworkTransport();
      final parsed = parseSessionCookieHeader(
        'JSESSIONID=abc123',
        origin: _originUri,
        now: _now,
        ttl: const Duration(minutes: 5),
      );
      final later = _now.add(const Duration(minutes: 6));
      expect(
        transport!.restorePersistentCookies(
          _sessionKey,
          parsed,
          allowedOrigins: const [_origin],
          now: later,
        ),
        0,
      );
      expect(
        transport!.exportPersistentCookies(
          _sessionKey,
          allowedOrigins: const [_origin],
          now: _now,
        ),
        isEmpty,
      );
    });
  });

  group('清单声明与认证入口', () {
    test('session.import 的 wireName 可解析，授权按精确源放行', () {
      expect(
        PluginCapability.fromWire('session.import'),
        PluginCapability.importSession,
      );
      final manifest = _parseManifest();
      expect(sessionImportOrigins(manifest), [_origin]);
      final grant = PluginGrant.fromManifestApproved(manifest);
      expect(grant.allows(PluginCapability.importSession, _origin), isTrue);
    });

    test('session.import 缺少 origins 时被拒绝', () {
      expect(
        () => _parseManifest(
          permissions: [
            {'capability': 'session.import'},
          ],
        ),
        throwsA(
          isA<PluginFailure>().having(
            (error) => error.code,
            'code',
            'PERMISSION_ORIGIN_REQUIRED',
          ),
        ),
      );
    });

    test('合法 authEntry 被接受并原样回写', () {
      const entry =
          'https://cas.example.edu.cn/authserver/login?service=https%3A%2F%2Fjwxt.example.edu.cn%2Fsso';
      final manifest = _parseManifest(authEntry: entry);
      expect(manifest.authEntry, entry);
      expect(sessionImportEntryUri(manifest), Uri.parse(entry));
      expect(manifest.toJson()['authEntry'], entry);
    });

    test('缺省 authEntry 时入口回落到第一个导入源的根路径', () {
      final manifest = _parseManifest();
      expect(manifest.authEntry, isNull);
      expect(sessionImportEntryUri(manifest), Uri.parse('$_origin/'));
    });

    test('没有 session.import 时不提供入口', () {
      final manifest = _parseManifest(
        permissions: [
          {'capability': 'data.read'},
        ],
      );
      expect(sessionImportOrigins(manifest), isEmpty);
      expect(sessionImportEntryUri(manifest), isNull);
    });

    test('非法 authEntry 以稳定错误码被拒绝', () {
      final bad = [
        'http://cas.example.edu.cn/login',
        'https://user:pw@cas.example.edu.cn/login',
        'https://cas.example.edu.cn/login#fragment',
        'https://*.example.edu.cn/login',
        'https://',
        '',
      ];
      for (final value in bad) {
        expect(
          () => _parseManifest(authEntry: value),
          throwsA(
            isA<PluginFailure>().having(
              (error) => error.code,
              'code',
              'MANIFEST_AUTH_ENTRY_INVALID',
            ),
          ),
          reason: value,
        );
      }
      expect(
        () => _parseManifest(authEntry: 'https://a.example.edu/${'x' * 2100}'),
        throwsA(
          isA<PluginFailure>().having(
            (error) => error.code,
            'code',
            'MANIFEST_AUTH_ENTRY_INVALID',
          ),
        ),
      );
    });
  });
}