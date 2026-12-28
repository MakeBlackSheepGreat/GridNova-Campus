import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

const fixtureDir = 'prototypes/p1_runtime/fixtures/demo_school';
const syntheticPhone = '13800000000';
const syntheticOtp = '246810';
const htmlMarker = 'SYNTHETIC_SESSION_MARKER';

Map<String, Object?> readFixture(String name) =>
    (jsonDecode(File('$fixtureDir/$name').readAsStringSync()) as Map)
        .cast<String, Object?>();

ExternalPlugin loadFixtureSync() => ExternalPlugin.fromJson(
  manifestSource: File('$fixtureDir/manifest.json').readAsStringSync(),
  flowsSource: File('$fixtureDir/flows.json').readAsStringSync(),
  viewsSource: File('$fixtureDir/views.json').readAsStringSync(),
);

String writeJson(Object value) => jsonEncode(value);

Matcher failsWith(String code) =>
    throwsA(isA<PluginFailure>().having((error) => error.code, 'code', code));

Future<PluginPageResult> runFixture({
  required ExternalPlugin plugin,
  required SyntheticSchoolTransport transport,
  PluginGrant? grant,
  Map<String, String>? answers,
  int maxRequests = 16,
}) async {
  final broker = HostBroker(
    transport: transport,
    grants: {
      plugin.manifest.id:
          grant ?? PluginGrant.allRequestedForFixture(plugin.manifest),
    },
  );
  return plugin.runContribution(
    slot: 'source.adapter',
    broker: broker,
    prompts: (fields) async => {
      for (final field in fields)
        field.name:
            (answers ??
            const {'phone': syntheticPhone, 'otp': syntheticOtp})[field.kind]!,
    },
    maxRequests: maxRequests,
  );
}

void main() {
  group('P1 声明式插件：合成校务系统端到端', () {
    test('完整流程输出课程行，轨迹不含手机号、验证码、Cookie 或原始 HTML', () async {
      final plugin = await ExternalPlugin.loadDirectory(Directory(fixtureDir));
      final transport = SyntheticSchoolTransport();
      final broker = HostBroker(
        transport: transport,
        grants: {
          plugin.manifest.id: PluginGrant.allRequestedForFixture(
            plugin.manifest,
          ),
        },
      );
      final asked = <String>[];
      final result = await plugin.runContribution(
        slot: 'source.adapter',
        broker: broker,
        prompts: (fields) async {
          final replies = <String, String>{};
          for (final field in fields) {
            asked.add(field.kind);
            replies[field.name] = field.kind == 'phone'
                ? syntheticPhone
                : syntheticOtp;
          }
          return replies;
        },
      );
      expect(asked, ['phone', 'otp']);
      expect(result.definition.title, '演示课表');
      expect(result.definition.root, isA<ListViewSpec>());
      final rows = result.data['courses'] as List;
      expect(rows, hasLength(2));
      expect(rows.first, {'course': '高等数学', 'time': '周一 1-2节', 'room': 'A101'});
      expect(rows.last, {'course': '大学物理', 'time': '周三 3-4节', 'room': 'B203'});
      expect(transport.authenticated, isTrue);

      final trace = jsonEncode(broker.trace);
      expect(trace, isNot(contains(syntheticPhone)));
      expect(trace, isNot(contains(syntheticOtp)));
      expect(trace, isNot(contains(htmlMarker)));
      expect(trace, isNot(contains('Cookie')));
      expect(trace, isNot(contains('session')));
      expect(
        broker.trace.where((event) => event['type'] == 'request'),
        hasLength(3),
      );
    });

    test('验证码错误时停在宿主 HTTP 校验，不返回半成品数据', () async {
      final plugin = await ExternalPlugin.loadDirectory(Directory(fixtureDir));
      final transport = SyntheticSchoolTransport();
      final broker = HostBroker(
        transport: transport,
        grants: {
          plugin.manifest.id: PluginGrant.allRequestedForFixture(
            plugin.manifest,
          ),
        },
      );
      await expectLater(
        plugin.runContribution(
          slot: 'source.adapter',
          broker: broker,
          prompts: (fields) async => {
            for (final field in fields)
              field.name: field.kind == 'phone' ? syntheticPhone : '000000',
          },
        ),
        failsWith('FLOW_HTTP_STATUS'),
      );
      expect(transport.authenticated, isFalse);
      expect(transport.requests, hasLength(2));
    });

    test('畸形输入在进入网络前被字段类型拦截', () async {
      final plugin = await ExternalPlugin.loadDirectory(Directory(fixtureDir));
      final transport = SyntheticSchoolTransport();
      await expectLater(
        runFixture(
          plugin: plugin,
          transport: transport,
          answers: {'phone': 'not-a-phone', 'otp': syntheticOtp},
        ),
        failsWith('FLOW_PROMPT_INVALID'),
      );
      expect(transport.requests, isEmpty);
    });

    test('请求预算与解析错误使用稳定错误码', () async {
      final plugin = await ExternalPlugin.loadDirectory(Directory(fixtureDir));
      await expectLater(
        runFixture(
          plugin: plugin,
          transport: SyntheticSchoolTransport(),
          maxRequests: 2,
        ),
        failsWith('FLOW_BUDGET_EXCEEDED'),
      );
      final emptyTableTransport = SyntheticSchoolTransport(
        htmlResponse: '<html><body>维护中</body></html>',
      );
      await expectLater(
        runFixture(plugin: plugin, transport: emptyTableTransport),
        failsWith('PARSER_TABLE_NOT_FOUND'),
      );
    });

    testWidgets('宿主用声明式节点渲染列表与卡片', (tester) async {
      final plugin = loadFixtureSync();
      final result = await runFixture(
        plugin: plugin,
        transport: SyntheticSchoolTransport(),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: DeclarativePage(
            definition: result.definition,
            data: result.data,
          ),
        ),
      );
      expect(find.text('演示课表'), findsOneWidget);
      expect(find.text('高等数学'), findsOneWidget);
      expect(find.text('周一 1-2节'), findsOneWidget);
      expect(find.text('A101'), findsOneWidget);
      expect(find.byType(Card), findsNWidgets(2));
    });
  });

  group('P1 清单与权限边界', () {
    test('版本范围和宿主兼容性按清单检查', () async {
      final plugin = await ExternalPlugin.loadDirectory(Directory(fixtureDir));
      expect(plugin.manifest.supportsHost('1.0.0'), isTrue);
      expect(plugin.manifest.supportsHost('1.9.9'), isTrue);
      expect(plugin.manifest.supportsHost('2.0.0'), isFalse);
      expect(SemVerRange.parse('^1.2.0').allows(SemVer.parse('1.9.0')), isTrue);
      expect(
        SemVerRange.parse('^1.2.0').allows(SemVer.parse('2.0.0')),
        isFalse,
      );
      expect(SemVerRange.parse('~1.2.0').allows(SemVer.parse('1.2.9')), isTrue);
      expect(
        SemVerRange.parse('~1.2.0').allows(SemVer.parse('1.3.0')),
        isFalse,
      );
      await expectLater(
        ExternalPlugin.loadDirectory(
          Directory(fixtureDir),
          hostVersion: '2.0.0',
        ),
        failsWith('MANIFEST_HOST_INCOMPATIBLE'),
      );
    });

    test('未获授权的网络能力与跨源请求在传输层前被拦截', () async {
      final manifest = readFixture('manifest.json');
      final flows = readFixture('flows.json');
      final views = readFixture('views.json');
      final plugin = ExternalPlugin.fromJson(
        manifestSource: writeJson(manifest),
        flowsSource: writeJson(flows),
        viewsSource: writeJson(views),
      );
      final transport = SyntheticSchoolTransport();
      final noGrant = HostBroker(transport: transport, grants: {});
      await expectLater(
        plugin.runContribution(
          slot: 'source.adapter',
          broker: noGrant,
          prompts: (_) async => {'phone': syntheticPhone},
        ),
        failsWith('PERMISSION_DENIED'),
      );
      expect(transport.requests, isEmpty);

      final trace = flows['flows'] as Map<String, Object?>;
      final flow = trace['loginAndFetch'] as Map<String, Object?>;
      final steps = flow['steps'] as List;
      final firstRequest = steps[1] as Map<String, Object?>;
      firstRequest['url'] = 'https://other.demo.invalid/api/otp/request';
      final otherOrigin = ExternalPlugin.fromJson(
        manifestSource: writeJson(manifest),
        flowsSource: writeJson(flows),
        viewsSource: writeJson(views),
      );
      final broker = HostBroker(
        transport: transport,
        grants: {
          plugin.manifest.id: PluginGrant.allRequestedForFixture(
            plugin.manifest,
          ),
        },
      );
      await expectLater(
        otherOrigin.runContribution(
          slot: 'source.adapter',
          broker: broker,
          prompts: (fields) async => {
            for (final field in fields) field.name: syntheticPhone,
          },
        ),
        failsWith('PERMISSION_ORIGIN_DENIED'),
      );
      expect(transport.requests, isEmpty);
      expect(broker.trace.last['code'], 'PERMISSION_ORIGIN_DENIED');
    });

    test('明文 URL、通配源、未知能力与越界入口被清单校验拦下', () async {
      Map<String, Object?> permissionOf(Map<String, Object?> source) =>
          (source['permissions'] as List).first as Map<String, Object?>;
      final http = readFixture('manifest.json');
      permissionOf(http)['origins'] = ['http://jw.demo.invalid'];
      expect(
        () => ExternalPluginManifest.parse(http),
        failsWith('PERMISSION_ORIGIN_INVALID'),
      );
      final wildcard = readFixture('manifest.json');
      permissionOf(wildcard)['origins'] = ['https://*.demo.invalid'];
      expect(
        () => ExternalPluginManifest.parse(wildcard),
        failsWith('PERMISSION_ORIGIN_INVALID'),
      );
      final unknown = readFixture('manifest.json');
      permissionOf(unknown)['capability'] = 'filesystem.write';
      expect(
        () => ExternalPluginManifest.parse(unknown),
        failsWith('PERMISSION_UNKNOWN'),
      );
      final traversal = readFixture('manifest.json');
      (traversal['entry'] as Map<String, Object?>)['flows'] = '../flows.json';
      expect(
        () => ExternalPluginManifest.parse(traversal),
        failsWith('MANIFEST_ENTRY_INVALID'),
      );
      expect(
        () => ExternalPluginManifest.parse({
          ...readFixture('manifest.json'),
          'schemaVersion': 3,
        }),
        failsWith('MANIFEST_SCHEMA_UNSUPPORTED'),
      );
      final selfDependency = readFixture('manifest.json');
      selfDependency['dependencies'] = [
        {'id': 'org.demo.timetable', 'range': '^1.0.0'},
      ];
      expect(
        () => ExternalPluginManifest.parse(selfDependency),
        failsWith('MANIFEST_DEPENDENCY_INVALID'),
      );
      final badDependency = readFixture('manifest.json');
      badDependency['dependencies'] = [
        {'id': 'org.demo.base', 'range': 'latest'},
      ];
      expect(
        () => ExternalPluginManifest.parse(badDependency),
        failsWith('MANIFEST_DEPENDENCY_INVALID'),
      );
      final declared = readFixture('manifest.json');
      declared['dependencies'] = [
        {'id': 'org.demo.base', 'range': '^1.0.0'},
      ];
      expect(
        ExternalPluginManifest.parse(declared).dependencies.single.id,
        'org.demo.base',
      );
    });

    test('未声明的脚本操作、执行字段和视图节点全部拒绝', () async {
      final manifest = readFixture('manifest.json');
      final flows = readFixture('flows.json');
      final views = readFixture('views.json');
      ExternalPlugin build() => ExternalPlugin.fromJson(
        manifestSource: writeJson(manifest),
        flowsSource: writeJson(flows),
        viewsSource: writeJson(views),
      );
      build();
      final flow =
          (flows['flows'] as Map<String, Object?>)['loginAndFetch']
              as Map<String, Object?>;
      final steps = flow['steps'] as List;
      final originalSteps = jsonDecode(jsonEncode(steps)) as List;
      void restoreSteps() =>
          flow['steps'] = jsonDecode(jsonEncode(originalSteps));
      (steps[0] as Map<String, Object?>)['op'] = 'eval';
      expect(build, failsWith('FLOW_UNKNOWN_OP'));
      restoreSteps();
      final currentSteps = flow['steps'] as List;
      (currentSteps[1] as Map<String, Object?>)['script'] = 'return fetch(...)';
      expect(build, failsWith('FLOW_INVALID'));
      restoreSteps();
      final originalViews = jsonDecode(jsonEncode(views));
      ((views['pages'] as Map<String, Object?>)['timetable']
          as Map<String, Object?>)['root'] = {
        'type': 'webview',
        'url': 'https://jw.demo.invalid',
      };
      expect(build, failsWith('VIEW_TYPE_UNSUPPORTED'));
      expect(originalViews, isNot(equals(views)));
    });
  });
}

/// 仅存在于测试内的合成站点；Cookie/会话状态从未离开传输层。
class SyntheticSchoolTransport implements NetworkTransport {
  SyntheticSchoolTransport({
    String? htmlResponse,
    this.expectedOtp = syntheticOtp,
  }) : _html = htmlResponse ?? _defaultHtml;

  static const _defaultHtml =
      '<html><body><div data-marker="$htmlMarker"></div>'
      '<table id="timetable"><thead><tr><th>课程</th><th>时间</th><th>地点</th></tr></thead>'
      '<tbody><tr><td>高等数学</td><td>周一 1-2节</td><td>A101</td></tr>'
      '<tr><td>大学物理</td><td>周三 3-4节</td><td>B203</td></tr></tbody></table></body></html>';

  final String _html;
  final String expectedOtp;
  final List<TransportRequest> requests = [];
  final Set<String> _authenticatedSessions = {};
  final Map<String, String> _otpBySession = {};
  static const _cookie = 'SYNTHETIC_COOKIE_DO_NOT_LOG';

  bool get authenticated => _authenticatedSessions.isNotEmpty;

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    requests.add(request);
    final path = request.url.path;
    if (request.method == 'POST' && path == '/api/otp/request') {
      if (request.jsonBody?['phone'] != syntheticPhone) {
        return const TransportResponse(status: 400, body: '{"ok":false}');
      }
      _otpBySession[request.sessionKey] = expectedOtp;
      // 模拟 Set-Cookie 的服务端会话；该值只留在传输层，从未进入 trace。
      return const TransportResponse(
        status: 200,
        body: '{"ok":true,"cookie":"$_cookie"}',
      );
    }
    if (request.method == 'POST' && path == '/api/otp/verify') {
      if (request.jsonBody?['phone'] == syntheticPhone &&
          request.jsonBody?['otp'] == _otpBySession[request.sessionKey]) {
        _authenticatedSessions.add(request.sessionKey);
        _otpBySession.remove(request.sessionKey);
        return const TransportResponse(status: 200, body: '{"ok":true}');
      }
      return const TransportResponse(status: 401, body: '{"ok":false}');
    }
    if (request.method == 'GET' && path == '/api/timetable') {
      if (!_authenticatedSessions.contains(request.sessionKey)) {
        return const TransportResponse(status: 403, body: 'login required');
      }
      return TransportResponse(status: 200, body: _html);
    }
    return const TransportResponse(status: 404, body: 'not found');
  }
}
