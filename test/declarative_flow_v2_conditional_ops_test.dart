import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';

/// 条件触发批次（A-13）：`assert.onFail: continue` 与 `captcha.whenVar`。
///
/// 真实教务是「先请求，被重定向到登录页或返回验证码页时才需要输码」，所以宿主
/// 必须让流程自己判断「这一轮要不要验证码」，而不是无条件弹窗。
class _Transport implements NetworkTransport {
  _Transport(this.responses);
  final Map<String, TransportResponse> responses;
  final List<String> requested = <String>[];

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    requested.add(request.url.path);
    final hit = responses[request.url.path];
    if (hit == null) {
      return const TransportResponse(status: 404, body: 'missing');
    }
    return hit;
  }
}

Map<String, Object?> _manifest() => {
  'schemaVersion': 1,
  'id': 'org.example.conditionalops',
  'name': '条件触发合成插件',
  'version': '0.1.0',
  'hostRange': '>=1.0.0 <2.0.0',
  'license': 'MIT',
  'permissions': [
    {
      'capability': 'network.request',
      'origins': ['https://school.example'],
    },
  ],
  'dependencies': [],
  'entry': {'flows': 'flows.json', 'views': 'views.json'},
  'contributes': [
    {'slot': 'ui.page', 'flow': 'main', 'view': 'home'},
  ],
};

Map<String, Object?> _views() => {
  'schemaVersion': 1,
  'pages': {
    'home': {
      'title': '结果',
      'root': {'type': 'text', 'value': 'ok'},
    },
  },
};

Future<Map<String, Object?>> _run(
  List<Map<String, Object?>> steps,
  _Transport transport, {
  CaptchaHandler? captcha,
}) async {
  final plugin = ExternalPlugin.fromJson(
    manifestSource: jsonEncode(_manifest()),
    flowsSource: jsonEncode({
      'schemaVersion': 2,
      'flows': {
        'main': {'id': 'main', 'steps': steps},
      },
    }),
    viewsSource: jsonEncode(_views()),
  );
  final broker = HostBroker(
    transport: transport,
    grants: {
      plugin.manifest.id: PluginGrant.allRequestedForFixture(plugin.manifest),
    },
  );
  final result = await plugin.runContribution(
    slot: 'ui.page',
    broker: broker,
    prompts: (_) async => const <String, String>{},
    captcha: captcha,
  );
  return result.data;
}

DeclarativeFlow _parse(Object? step) => DeclarativeFlow.fromDocument({
  'schemaVersion': 2,
  'flows': {
    'f': {
      'id': 'f',
      'steps': [step],
    },
  },
}, 'f');

const _imageBytes = [137, 80, 78, 71, 1, 2, 3];

void main() {
  group('assert.onFail: continue', () {
    test('断言失败不中断：后续步骤仍执行，失败标记写成 false', () async {
      final transport = _Transport({
        '/probe': const TransportResponse(
          status: 200,
          body: '<html>正常页面</html>',
        ),
      });
      final out = await _run([
        {
          'id': 'probe',
          'op': 'request',
          'method': 'GET',
          'url': 'https://school.example/probe',
          'responseType': 'html',
          'saveAs': 'page',
        },
        {
          'id': 'checkNeed',
          'op': 'assert',
          'input': 'page',
          'contains': 'captchaImg',
          'onFail': 'continue',
          'saveOkAs': 'needCaptcha',
        },
        {'id': 'mark', 'op': 'set', 'value': 'reached', 'saveAs': 'reached'},
        {
          'id': 'outFlag',
          'op': 'emit',
          'input': 'needCaptcha',
          'saveAs': 'needCaptcha',
        },
        {
          'id': 'outNext',
          'op': 'emit',
          'input': 'reached',
          'saveAs': 'reached',
        },
      ], transport);
      expect(out['needCaptcha'], false);
      expect(out['reached'], 'reached', reason: '后续步骤必须继续执行');
    });

    test('断言通过时标记写成 true', () async {
      final transport = _Transport({
        '/probe': const TransportResponse(
          status: 200,
          body: '<html><img id="captchaImg"></html>',
        ),
      });
      final out = await _run([
        {
          'id': 'probe',
          'op': 'request',
          'method': 'GET',
          'url': 'https://school.example/probe',
          'responseType': 'html',
          'saveAs': 'page',
        },
        {
          'id': 'checkNeed',
          'op': 'assert',
          'input': 'page',
          'contains': 'captchaImg',
          'onFail': 'continue',
          'saveOkAs': 'needCaptcha',
        },
        {
          'id': 'outFlag',
          'op': 'emit',
          'input': 'needCaptcha',
          'saveAs': 'needCaptcha',
        },
      ], transport);
      expect(out['needCaptcha'], true);
    });

    test('未声明 saveOkAs 时缺省标记名是步骤 id 加 Ok 后缀', () async {
      final transport = _Transport({
        '/probe': const TransportResponse(
          status: 200,
          body: '<html>正常页面</html>',
        ),
      });
      final out = await _run([
        {
          'id': 'probe',
          'op': 'request',
          'method': 'GET',
          'url': 'https://school.example/probe',
          'responseType': 'html',
          'saveAs': 'page',
        },
        {
          'id': 'checkNeed',
          'op': 'assert',
          'input': 'page',
          'contains': 'captchaImg',
          'onFail': 'continue',
        },
        {
          'id': 'outFlag',
          'op': 'emit',
          'input': 'checkNeedOk',
          'saveAs': 'flag',
        },
      ], transport);
      expect(out['flag'], false);
    });

    test('未声明 onFail 时断言失败仍按原样抛错中断', () async {
      final transport = _Transport({
        '/probe': const TransportResponse(
          status: 200,
          body: '<html>正常页面</html>',
        ),
      });
      await expectLater(
        _run([
          {
            'id': 'probe',
            'op': 'request',
            'method': 'GET',
            'url': 'https://school.example/probe',
            'responseType': 'html',
            'saveAs': 'page',
          },
          {
            'id': 'checkNeed',
            'op': 'assert',
            'input': 'page',
            'contains': 'captchaImg',
          },
        ], transport),
        throwsA(
          isA<PluginFailure>().having(
            (e) => e.code,
            'code',
            'FLOW_ASSERTION_FAILED',
          ),
        ),
      );
    });
  });

  group('captcha.whenVar 条件触发', () {
    test('条件为假时不弹窗、不读图，也不影响后续步骤', () async {
      var calls = 0;
      final transport = _Transport({
        '/probe': const TransportResponse(
          status: 200,
          body: '<html>正常页面</html>',
        ),
        '/img': TransportResponse(
          status: 200,
          body: '',
          bodyBytes: Uint8List.fromList(_imageBytes),
        ),
      });
      final out = await _run(
        [
          {
            'id': 'probe',
            'op': 'request',
            'method': 'GET',
            'url': 'https://school.example/probe',
            'responseType': 'html',
            'saveAs': 'page',
          },
          {
            'id': 'checkNeed',
            'op': 'assert',
            'input': 'page',
            'contains': 'captchaImg',
            'onFail': 'continue',
            'saveOkAs': 'needCaptcha',
          },
          {
            'id': 'askCode',
            'op': 'captcha',
            'image': 'image',
            'hint': '请输入图中验证码',
            'saveAs': 'code',
            'whenVar': 'needCaptcha',
          },
          {'id': 'outCode', 'op': 'emit', 'input': 'code', 'saveAs': 'code'},
        ],
        transport,
        captcha: (_) async {
          calls++;
          return 'Ab12';
        },
      );
      expect(calls, 0, reason: '条件为假时不得弹窗');
      expect(out['code'], '', reason: '跳过后写入空串占位，模板仍可解析');
      expect(transport.requested, isNot(contains('/img')), reason: '不读验证码图');
    });

    test('条件为真时正常弹窗，回调结果进入变量', () async {
      var calls = 0;
      final transport = _Transport({
        '/probe': const TransportResponse(
          status: 200,
          body: '<html><img id="captchaImg"></html>',
        ),
        '/img': TransportResponse(
          status: 200,
          body: '',
          bodyBytes: Uint8List.fromList(_imageBytes),
        ),
      });
      FlowCaptchaChallenge? seen;
      final out = await _run(
        [
          {
            'id': 'probe',
            'op': 'request',
            'method': 'GET',
            'url': 'https://school.example/probe',
            'responseType': 'html',
            'saveAs': 'page',
          },
          {
            'id': 'checkNeed',
            'op': 'assert',
            'input': 'page',
            'contains': 'captchaImg',
            'onFail': 'continue',
            'saveOkAs': 'needCaptcha',
          },
          {
            'id': 'readImage',
            'op': 'request',
            'method': 'GET',
            'url': 'https://school.example/img',
            'responseType': 'base64',
            'saveAs': 'image',
          },
          {
            'id': 'askCode',
            'op': 'captcha',
            'image': 'image',
            'hint': '请输入图中验证码',
            'saveAs': 'code',
            'whenVar': 'needCaptcha',
          },
          {'id': 'outCode', 'op': 'emit', 'input': 'code', 'saveAs': 'code'},
        ],
        transport,
        captcha: (challenge) async {
          calls++;
          seen = challenge;
          return 'Ab12';
        },
      );
      expect(calls, 1, reason: '条件为真时必须弹窗');
      expect(seen?.imageBytes, _imageBytes);
      expect(out['code'], 'Ab12');
    });

    test('条件变量缺失按流程写错处理，报 FLOW_VARIABLE_MISSING', () async {
      final transport = _Transport({});
      await expectLater(
        _run(
          [
            {
              'id': 'askCode',
              'op': 'captcha',
              'image': 'image',
              'hint': '请输入图中验证码',
              'saveAs': 'code',
              'whenVar': 'needCaptcha',
            },
          ],
          transport,
          captcha: (_) async => 'Ab12',
        ),
        throwsA(
          isA<PluginFailure>().having(
            (e) => e.code,
            'code',
            'FLOW_VARIABLE_MISSING',
          ),
        ),
      );
    });
  });

  group('解析期校验', () {
    test('captcha.whenVar 与 saveAs 同名被拒绝', () {
      expect(
        () => _parse({
          'id': 'askCode',
          'op': 'captcha',
          'image': 'image',
          'saveAs': 'code',
          'whenVar': 'code',
        }),
        throwsA(
          isA<PluginFailure>().having((e) => e.code, 'code', 'FLOW_INVALID'),
        ),
      );
    });

    test('captcha.whenVar 非变量名被拒绝', () {
      expect(
        () => _parse({
          'id': 'askCode',
          'op': 'captcha',
          'image': 'image',
          'saveAs': 'code',
          'whenVar': 'Need-Captcha',
        }),
        throwsA(isA<PluginFailure>()),
      );
    });

    test('assert.onFail 只接受 fail/continue', () {
      expect(
        () => _parse({
          'id': 'check',
          'op': 'assert',
          'input': 'page',
          'contains': 'x',
          'onFail': 'ignore',
        }),
        throwsA(
          isA<PluginFailure>().having((e) => e.code, 'code', 'FLOW_INVALID'),
        ),
      );
      expect(
        _parse({
          'id': 'check',
          'op': 'assert',
          'input': 'page',
          'contains': 'x',
          'onFail': 'fail',
        }),
        isNotNull,
      );
    });

    test('assert.saveOkAs 不能与被断言变量同名', () {
      expect(
        () => _parse({
          'id': 'check',
          'op': 'assert',
          'input': 'page',
          'contains': 'x',
          'onFail': 'continue',
          'saveOkAs': 'page',
        }),
        throwsA(isA<PluginFailure>()),
      );
    });

    test('assert.onFail: continue 与 errorKind 互斥（needsLogin 只能靠抛错上报）', () {
      expect(
        () => _parse({
          'id': 'check',
          'op': 'assert',
          'input': 'page',
          'contains': 'x',
          'onFail': 'continue',
          'errorKind': 'needsLogin',
        }),
        throwsA(
          isA<PluginFailure>().having((e) => e.code, 'code', 'FLOW_INVALID'),
        ),
      );
    });
  });
}
