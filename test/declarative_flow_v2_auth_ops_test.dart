import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/flow_crypto.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

class _AuthTransport implements NetworkTransport {
  _AuthTransport(this.responses);
  final Map<String, TransportResponse> responses;
  @override
  Future<TransportResponse> send(TransportRequest request) async {
    final hit = responses[request.url.path];
    if (hit == null) {
      return const TransportResponse(status: 404, body: 'missing');
    }
    return hit;
  }
}

Map<String, Object?> _manifest() => {
  'schemaVersion': 1,
  'id': 'org.example.authops',
  'name': 'Auth ops 合成插件',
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
  _AuthTransport transport, {
  Map<String, String> answers = const {},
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
    prompts: (_) async => answers,
    captcha: captcha,
  );
  return result.data;
}

void main() {
  test('flow v2 HTML/JSON/正则提取、emit 与 assert 经合成页面和接口执行', () async {
    final html =
        '<form><input name="execution" value="e1s1"><input name="csrftoken" value="tok-42"></form>';
    final transport = _AuthTransport({
      '/cas': TransportResponse(status: 200, body: html),
      '/api': const TransportResponse(
        status: 200,
        body: '{"data":{"items":[{"name":"高等数学"}]}}',
      ),
    });
    final out = await _run([
      {
        'id': 'getPage',
        'op': 'request',
        'method': 'GET',
        'url': 'https://school.example/cas',
        'responseType': 'html',
        'saveAs': 'page',
      },
      {
        'id': 'exec',
        'op': 'extract',
        'input': 'page',
        'format': 'html',
        'selector': 'input[name="execution"]',
        'attribute': 'value',
        'saveAs': 'execution',
      },
      {
        'id': 'token',
        'op': 'extract',
        'input': 'page',
        'format': 'regex',
        'pattern': 'csrftoken" value="([^"]+)',
        'group': 1,
        'saveAs': 'csrf',
      },
      {
        'id': 'getApi',
        'op': 'request',
        'method': 'GET',
        'url': 'https://school.example/api',
        'responseType': 'json',
        'saveAs': 'api',
      },
      {
        'id': 'course',
        'op': 'extract',
        'input': 'api',
        'format': 'json',
        'path': 'data.items.0.name',
        'saveAs': 'course',
      },
      {
        'id': 'checkExec',
        'op': 'assert',
        'input': 'execution',
        'equals': 'e1s1',
      },
      {
        'id': 'checkCourse',
        'op': 'assert',
        'input': 'course',
        'contains': '数学',
      },
      {
        'id': 'outExec',
        'op': 'emit',
        'input': 'execution',
        'saveAs': 'executionOut',
      },
      {'id': 'outToken', 'op': 'emit', 'input': 'csrf', 'saveAs': 'csrfOut'},
      {'id': 'outCourse', 'op': 'emit', 'input': 'course', 'saveAs': 'course'},
    ], transport);
    expect(out, {
      'executionOut': 'e1s1',
      'csrfOut': 'tok-42',
      'course': '高等数学',
    });
  });

  test('断言失败返回稳定错误且不产生半成品输出', () async {
    final transport = _AuthTransport({
      '/bad': const TransportResponse(status: 200, body: '{"msg":"密码错误"}'),
    });
    await expectLater(
      _run([
        {
          'id': 'getBad',
          'op': 'request',
          'method': 'GET',
          'url': 'https://school.example/bad',
          'responseType': 'json',
          'saveAs': 'resp',
        },
        {
          'id': 'msg',
          'op': 'extract',
          'input': 'resp',
          'format': 'json',
          'path': 'msg',
          'saveAs': 'msg',
        },
        {'id': 'mustFail', 'op': 'assert', 'input': 'msg', 'equals': '登录成功'},
        {'id': 'emit', 'op': 'emit', 'input': 'msg', 'saveAs': 'out'},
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

  test('flow crypto RSA 公钥加密/AES-CBC 预处理输出可逆或结构正确且不泄露明文', () async {
    final modulus = base64Encode(List<int>.generate(128, (i) => i + 1));
    const key = '0123456789abcdef';
    const iv = 'fedcba9876543210';
    const password = 'synthetic-password';
    final transport = _AuthTransport({
      '/key': TransportResponse(
        status: 200,
        body: jsonEncode({'modulus': modulus, 'exponent': 'AQAB'}),
      ),
    });
    final out = await _run(
      [
        {
          'id': 'ask',
          'op': 'prompt',
          'fields': [
            {'name': 'password', 'label': '密码', 'kind': 'text', 'secret': true},
          ],
        },
        {
          'id': 'key',
          'op': 'request',
          'method': 'GET',
          'url': 'https://school.example/key',
          'responseType': 'json',
          'saveAs': 'pub',
        },
        {
          'id': 'mod',
          'op': 'extract',
          'input': 'pub',
          'format': 'json',
          'path': 'modulus',
          'saveAs': 'modulus',
        },
        {
          'id': 'exp',
          'op': 'extract',
          'input': 'pub',
          'format': 'json',
          'path': 'exponent',
          'saveAs': 'exponent',
        },
        {
          'id': 'rsa',
          'op': 'crypto',
          'algorithm': 'rsa_pkcs1_v1_5',
          'input': '{{password}}',
          'modulus': '{{modulus}}',
          'exponent': '{{exponent}}',
          'encoding': 'base64',
          'saveAs': 'rsaCipher',
        },
        {'id': 'emitRsa', 'op': 'emit', 'input': 'rsaCipher', 'saveAs': 'rsa'},
        {
          'id': 'aes',
          'op': 'crypto',
          'algorithm': 'aes_128_cbc_pkcs7',
          'input': '{{password}}',
          'key': key,
          'iv': iv,
          'encoding': 'base64',
          'saveAs': 'aesCipher',
        },
        {'id': 'emitAes', 'op': 'emit', 'input': 'aesCipher', 'saveAs': 'aes'},
      ],
      transport,
      answers: {'password': password},
    );
    final rsa = base64Decode(out['rsa']! as String);
    expect(rsa, hasLength(128));
    expect(out['rsa'], isNot(contains(password)));
    final algorithm = AesCbc.with128bits(macAlgorithm: MacAlgorithm.empty);
    final box = await algorithm.encrypt(
      utf8.encode(password),
      secretKey: SecretKey(utf8.encode(key)),
      nonce: utf8.encode(iv),
    );
    expect(out['aes'], base64Encode(box.cipherText));
    final clear = await algorithm.decrypt(
      SecretBox(box.cipherText, nonce: utf8.encode(iv), mac: Mac.empty),
      secretKey: SecretKey(utf8.encode(key)),
    );
    expect(utf8.decode(clear), password);
  });

  test('非法提取/密码学参数在解析阶段拒绝', () {
    DeclarativeFlow parse(Object? step) => DeclarativeFlow.fromDocument({
      'schemaVersion': 2,
      'flows': {
        'f': {
          'id': 'f',
          'steps': [step],
        },
      },
    }, 'f');
    expect(
      () => parse({
        'id': 'x',
        'op': 'extract',
        'input': 'a',
        'format': 'regex',
        'pattern': '(',
        'saveAs': 'b',
      }),
      throwsA(isA<PluginFailure>()),
    );
    expect(
      () => parse({
        'id': 'x',
        'op': 'crypto',
        'algorithm': 'aes_128_cbc_pkcs7',
        'input': '{{p}}',
        'encoding': 'base64',
        'saveAs': 'b',
      }),
      throwsA(isA<PluginFailure>()),
    );
    expect(
      () => parse({'id': 'x', 'op': 'assert', 'input': 'a'}),
      throwsA(isA<PluginFailure>()),
    );
    expect(
      () => flowRsaEncrypt(
        plain: 'x',
        modulus: 'AAAA',
        exponent: 'AQAB',
        encoding: 'base64',
      ),
      throwsA(isA<PluginFailure>()),
    );
  });

  test('验证码图片经宿主回调挑战，回调结果进入变量但不进入轨迹；取消与缺失处理器有稳定错误', () async {
    final bytes = Uint8List.fromList([137, 80, 78, 71, 1, 2, 3]);
    final transport = _AuthTransport({
      '/captcha.png': TransportResponse(
        status: 200,
        body: '',
        bodyBytes: bytes,
      ),
    });
    final steps = [
      {
        'id': 'img',
        'op': 'request',
        'method': 'GET',
        'url': 'https://school.example/captcha.png',
        'responseType': 'base64',
        'saveAs': 'image',
      },
      {
        'id': 'askCaptcha',
        'op': 'captcha',
        'image': 'image',
        'hint': '请输入图中验证码',
        'saveAs': 'code',
      },
      {'id': 'out', 'op': 'emit', 'input': 'code', 'saveAs': 'codeOut'},
    ];
    FlowCaptchaChallenge? seen;
    final out = await _run(
      steps,
      transport,
      captcha: (challenge) async {
        seen = challenge;
        return 'Ab12';
      },
    );
    expect(seen?.imageBytes, bytes);
    expect(seen?.hint, '请输入图中验证码');
    expect(out, {'codeOut': 'Ab12'});
    await expectLater(
      _run(steps, transport),
      throwsA(
        isA<PluginFailure>().having(
          (e) => e.code,
          'code',
          'FLOW_CAPTCHA_UNAVAILABLE',
        ),
      ),
    );
    await expectLater(
      _run(steps, transport, captcha: (_) async => null),
      throwsA(
        isA<PluginFailure>().having(
          (e) => e.code,
          'code',
          'FLOW_CAPTCHA_CANCELLED',
        ),
      ),
    );
  });
}
