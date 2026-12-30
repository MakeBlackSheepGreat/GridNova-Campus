/// 新版教务（jwglxt 9.x）登录与抓取链路在声明式运行时上的回归测试。
///
/// 覆盖宿主必须提供的五项能力：请求 URL/请求头的 `{{var}}` 插值、`extract`
/// `format: json` 的点路径与数组下标、`crypto rsa_pkcs1_v1_5` 的 base64 公钥与
/// base64 密文、`storage_read/storage_write` 的 token 复用，以及 `captcha` 与表单
/// 登录的配合。
///
/// 全部为合成夹具：合成域名、合成账号口令、合成验证码、合成成绩；不联网，
/// 不含任何真实账号、Cookie、学号或成绩。
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_storage.dart';

const String kFixtureHost = 'https://jwxt.example.edu';
const String kSyntheticAccount = 'S2024001';
const String kSyntheticPassword = 'SyntheticPass123';
const String kSyntheticCaptcha = 'A1b2';
const String kSyntheticToken = 'synth-tok-001';

/// 合成 1024 位 RSA 公钥（modulus/exponent 均为 base64，与教务端点同形）。
const String kFixtureModulus =
    'lA3oZvfK/sr3IbZx7D7vBgY/pGSrQu8/LXx1PC+yirGVFjL/vBxPEbSlZi1dwNfX+biXY7kNrU+y'
    'pYxw/e6nM7jnZDbvu1ucxktqqV+AXs6qzq6HxjldqO+4MX5IAORymMr7WIy/IXHJTN0V7GFC+z6'
    'VhCeanahETJFJuwID3qE=';
const String kFixtureExponent = 'AQAB';

/// 仅供测试解密验证用的合成私钥指数；生产侧流程永远拿不到它。
const String kFixturePrivateExponent =
    'd1rS7Rd8JXW4TwxGwP5nMQMekUe6rQY0d1XrKO8GzzqkBrZsZdiogYyQ/lM6TnlzGlUObo1DkmE6'
    'kq0qdfvL++t1wFAHYj+P8cBO1isd+jv4eebu526eooKxINx6MG/53+q9osvXPW2wj00nnXXwt1J9'
    'GMXdMg2AkMa1IDZ4URU=';

/// 合成验证码图（不是合法 PNG，运行时只做 base64 解码与体积校验）。
const List<int> kSyntheticCaptchaBytes = [
  0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a,
  0x00, 0x6a, 0x77, 0x67, 0x6c, 0x78, 0x74, 0x0b,
];

const List<String> kSyntheticCourseNames = ['合成课程甲', '合成课程乙'];

Map<String, Object?> _manifestJson() => {
  'schemaVersion': 1,
  'id': 'org.example.jwglxt.synthetic',
  'name': '新版教务合成夹具',
  'version': '0.1.0',
  'hostRange': '>=1.0.0 <2.0.0',
  'license': 'MIT',
  'permissions': [
    {
      'capability': 'network.request',
      'origins': [kFixtureHost],
    },
    {'capability': 'storage.plugin'},
  ],
  'dependencies': [],
  'entry': {'flows': 'flows.json', 'views': 'views.json'},
  'contributes': [
    {'slot': 'ui.page', 'flow': 'main', 'view': 'home'},
  ],
};

Map<String, Object?> _viewsJson() => {
  'schemaVersion': 2,
  'pages': {
    'home': {
      'title': '成绩',
      'actions': {
        'login': 'main',
        'reuse': 'reuse',
        'skip': 'captchaSkip',
        'redirect': 'login302',
      },
      'root': {'type': 'text', 'value': 'ok'},
    },
  },
};

/// 成绩端点：`items` + 一个嵌套 `meta` 对象，用来验证点路径与数组下标。
Map<String, Object?> _gradePayload() => {
  'meta': {'xnm': '2024', 'xqmmc': '秋'},
  'items': [
    {'kcmc': kSyntheticCourseNames[0], 'kch': 'SYN101', 'xf': '3.0', 'jd': '3.60'},
    {'kcmc': kSyntheticCourseNames[1], 'kch': 'SYN102', 'xf': '2.5', 'jd': '4.10'},
  ],
  'totalResult': 2,
};

class _JwglxtTransport implements NetworkTransport {
  final List<TransportRequest> requests = <TransportRequest>[];
  String? loginPasswordField;
  String? loginAccountField;
  String? loginCaptchaField;
  String? loginFlagField;
  String? decryptedPassword;

  TransportRequest requestTo(String path) =>
      requests.firstWhere((request) => request.url.path == path);

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    requests.add(request);
    switch (request.url.path) {
      case '/xtgl/login_getPublicKey.html':
        return TransportResponse(
          status: 200,
          body: jsonEncode({
            'modulus': kFixtureModulus,
            'exponent': kFixtureExponent,
          }),
        );
      case '/xtgl/login_yzmImage.html':
        return TransportResponse(
          status: 200,
          body: '',
          bodyBytes: Uint8List.fromList(kSyntheticCaptchaBytes),
        );
      case '/xtgl/login_slogin.html':
        final form = request.formBody ?? const <String, String>{};
        loginAccountField = form['yhm'];
        loginPasswordField = form['mm'];
        loginCaptchaField = form['yzm'];
        loginFlagField = form['mmsfjm'];
        decryptedPassword = _pkcs1v15Decrypt(form['mm'] ?? '');
        return TransportResponse(
          status: 200,
          body:
              '<html><body><a data-session-token="$kSyntheticToken">ok</a>'
              '</body></html>',
        );
      case '/cjcx/cjcx_cxXsgrcj.html':
        return TransportResponse(status: 200, body: jsonEncode(_gradePayload()));
    }
    return TransportResponse(status: 404, body: 'synthetic-miss');
  }
}

BigInt _bigIntFromBytes(List<int> bytes) {
  var result = BigInt.zero;
  for (final byte in bytes) {
    result = (result << 8) | BigInt.from(byte);
  }
  return result;
}

Uint8List _bytesFromBigInt(BigInt value, int length) {
  final out = Uint8List(length);
  var remaining = value;
  for (var i = length - 1; i >= 0; i--) {
    out[i] = (remaining & BigInt.from(0xff)).toInt();
    remaining = remaining >> 8;
  }
  return out;
}

/// 用合成私钥把表单里的 base64 密文解开，验证 PKCS#1 v1.5 填充与明文。
String? _pkcs1v15Decrypt(String cipherBase64) {
  if (cipherBase64.isEmpty) return null;
  final cipher = base64Decode(cipherBase64);
  final modulus = _bigIntFromBytes(base64Decode(kFixtureModulus));
  final exponent = _bigIntFromBytes(base64Decode(kFixturePrivateExponent));
  final plain = _bytesFromBigInt(
    _bigIntFromBytes(cipher).modPow(exponent, modulus),
    cipher.length,
  );
  if (plain.length < 11 || plain[0] != 0 || plain[1] != 2) return null;
  final separator = plain.indexOf(0, 2);
  if (separator < 0) return null;
  return utf8.decode(plain.sublist(separator + 1));
}

ExternalPlugin _plugin() => ExternalPlugin.fromJson(
  manifestSource: jsonEncode(_manifestJson()),
  flowsSource: jsonEncode({
    'schemaVersion': 2,
    'flows': {
      'main': {'id': 'main', 'steps': _mainSteps()},
      'reuse': {'id': 'reuse', 'steps': _reuseSteps()},
      'captchaSkip': {'id': 'captchaSkip', 'steps': _captchaSkipSteps()},
      'login302': {'id': 'login302', 'steps': _login302Steps()},
    },
  }),
  viewsSource: jsonEncode(_viewsJson()),
);

HostBroker _broker(ExternalPlugin plugin, _JwglxtTransport transport) =>
    HostBroker(
      transport: transport,
      storage: MemoryPluginStorage(),
      grants: {
        plugin.manifest.id: PluginGrant.allRequestedForFixture(plugin.manifest),
      },
    );

List<Map<String, Object?>> _mainSteps() => [
  {
    'id': 'ask',
    'op': 'prompt',
    'fields': [
      {'name': 'account', 'label': '学号', 'kind': 'text', 'secret': false},
      {'name': 'password', 'label': '密码', 'kind': 'text', 'secret': true},
    ],
  },
  {
    'id': 'publicKey',
    'op': 'request',
    'method': 'GET',
    'url': '$kFixtureHost/xtgl/login_getPublicKey.html',
    'responseType': 'json',
    'saveAs': 'pubKey',
  },
  {
    'id': 'readModulus',
    'op': 'extract',
    'input': 'pubKey',
    'format': 'json',
    'path': 'modulus',
    'saveAs': 'modulus',
  },
  {
    'id': 'readExponent',
    'op': 'extract',
    'input': 'pubKey',
    'format': 'json',
    'path': 'exponent',
    'saveAs': 'exponent',
  },
  {
    'id': 'encryptPassword',
    'op': 'crypto',
    'algorithm': 'rsa_pkcs1_v1_5',
    'input': '{{password}}',
    'modulus': '{{modulus}}',
    'exponent': '{{exponent}}',
    'encoding': 'base64',
    'saveAs': 'cipher',
  },
  {
    'id': 'captchaImage',
    'op': 'request',
    'method': 'GET',
    'url': '$kFixtureHost/xtgl/login_yzmImage.html',
    'responseType': 'base64',
    'saveAs': 'captchaImage',
  },
  {
    'id': 'captcha',
    'op': 'captcha',
    'image': 'captchaImage',
    'hint': '请输入图中验证码',
    'saveAs': 'captchaText',
  },
  {
    'id': 'login',
    'op': 'request',
    'method': 'POST',
    'url': '$kFixtureHost/xtgl/login_slogin.html',
    'responseType': 'html',
    'saveAs': 'loginPage',
    'headers': {'Referer': '$kFixtureHost/jw-base/'},
    'form': {
      'yhm': '{{account}}',
      'mm': '{{cipher}}',
      'yzm': '{{captchaText}}',
      'mmsfjm': '1',
    },
  },
  {
    'id': 'readToken',
    'op': 'extract',
    'input': 'loginPage',
    'format': 'regex',
    'pattern': 'data-session-token="([^"]+)"',
    'group': 1,
    'saveAs': 'token',
  },
  {'id': 'setTerm', 'op': 'set', 'value': '2024', 'saveAs': 'xnm'},
  {
    'id': 'queryGrades',
    'op': 'request',
    'method': 'POST',
    'url': '$kFixtureHost/cjcx/cjcx_cxXsgrcj.html?doType=query&xnm={{xnm}}',
    'responseType': 'json',
    'saveAs': 'gradeResp',
    'headers': {
      'Referer': '$kFixtureHost/jw-base/',
      'X-Session-Token': '{{token}}',
    },
    'form': {'queryModel.showCount': '100', 'queryModel.currentPage': '0'},
  },
  {
    'id': 'readTerm',
    'op': 'extract',
    'input': 'gradeResp',
    'format': 'json',
    'path': 'meta.xnm',
    'saveAs': 'metaTerm',
  },
  {
    'id': 'readFirstCourse',
    'op': 'extract',
    'input': 'gradeResp',
    'format': 'json',
    'path': 'items.0.kcmc',
    'saveAs': 'firstCourse',
  },
  {
    'id': 'mapGrades',
    'op': 'map_records',
    'input': 'gradeResp',
    'items': 'items',
    'saveAs': 'grades',
    'fields': {
      'courseName': {'path': 'kcmc', 'type': 'string'},
      'credit': {'path': 'xf', 'type': 'double'},
      'gradePoint': {'path': 'jd', 'type': 'double'},
    },
  },
  {'id': 'emitGrades', 'op': 'emit', 'input': 'grades', 'saveAs': 'grades'},
  {
    'id': 'emitToken',
    'op': 'emit',
    'input': 'token',
    'saveAs': 'sessionToken',
  },
  {'id': 'emitCipher', 'op': 'emit', 'input': 'cipher', 'saveAs': 'cipher'},
  {
    'id': 'emitFirst',
    'op': 'emit',
    'input': 'firstCourse',
    'saveAs': 'firstCourse',
  },
  {'id': 'emitMeta', 'op': 'emit', 'input': 'metaTerm', 'saveAs': 'metaTerm'},
  {
    'id': 'saveToken',
    'op': 'storage_write',
    'key': 'sessionToken',
    'input': 'token',
  },
];

List<Map<String, Object?>> _reuseSteps() => [
  {
    'id': 'loadToken',
    'op': 'storage_read',
    'key': 'sessionToken',
    'default': '',
    'saveAs': 'storedToken',
  },
  {
    'id': 'emitToken',
    'op': 'emit',
    'input': 'storedToken',
    'saveAs': 'sessionToken',
  },
];

List<Map<String, Object?>> _captchaSkipSteps() => [
  {'id': 'setFlag', 'op': 'set', 'value': '', 'saveAs': 'needCaptcha'},
  {
    'id': 'captcha',
    'op': 'captcha',
    'image': 'captchaImage',
    'whenVar': 'needCaptcha',
    'saveAs': 'captchaText',
  },
  {
    'id': 'emitCaptcha',
    'op': 'emit',
    'input': 'captchaText',
    'saveAs': 'captchaText',
  },
];

/// 登录成功后教务常以 302 跳首页：`followRedirects: false` + `onHttpError: continue`
/// 才能把 302 当「成功」读，而不是被「非 2xx 即失败」打断。
List<Map<String, Object?>> _login302Steps() => [
  {
    'id': 'postLogin',
    'op': 'request',
    'method': 'POST',
    'url': '$kFixtureHost/xtgl/login_slogin.html',
    'responseType': 'text',
    'saveAs': 'loginBody',
    'saveStatusAs': 'loginStatus',
    'followRedirects': false,
    'onHttpError': 'continue',
    'form': {'yhm': '{{account}}', 'mm': '{{cipher}}', 'mmsfjm': '1'},
  },
  {'id': 'checkStatus', 'op': 'assert', 'input': 'loginStatus', 'equals': 302},
  {
    'id': 'emitStatus',
    'op': 'emit',
    'input': 'loginStatus',
    'saveAs': 'loginStatus',
  },
];

/// 302 登录夹具：表单里不需要真口令，只看运行时是否把非 2xx 状态交给流程判断。
class _RedirectTransport implements NetworkTransport {
  final List<TransportRequest> requests = <TransportRequest>[];
  @override
  Future<TransportResponse> send(TransportRequest request) async {
    requests.add(request);
    return TransportResponse(
      status: 302,
      body: '',
      headers: const {'location': '/xtgl/index_initMenu.html'},
    );
  }
}

void main() {
  test('公钥 → RSA 加密 → 表单登录 → 成绩查询 → map_records 全链路', () async {
    final transport = _JwglxtTransport();
    final plugin = _plugin();
    final broker = _broker(plugin, transport);
    final result = await plugin.runContribution(
      slot: 'ui.page',
      broker: broker,
      prompts: (_) async => {
        'account': kSyntheticAccount,
        'password': kSyntheticPassword,
      },
      captcha: (FlowCaptchaChallenge challenge) async {
        expect(challenge.imageBytes, Uint8List.fromList(kSyntheticCaptchaBytes));
        expect(challenge.hint, '请输入图中验证码');
        return kSyntheticCaptcha;
      },
    );
    final data = result.data;

    // 1) crypto rsa_pkcs1_v1_5：modulus/exponent 直接吃 base64，输出是 base64 密文。
    final cipher = data['cipher']! as String;
    final cipherBytes = base64Decode(cipher);
    expect(cipherBytes, hasLength(128));
    expect(cipher, isNot(contains(kSyntheticPassword)));
    expect(transport.loginPasswordField, cipher);
    // 用合成私钥解回 PKCS#1 v1.5 明文，证明「RSA → base64」与前端 hex2b64 等价。
    expect(transport.decryptedPassword, kSyntheticPassword);

    // 2) captcha 与表单登录配合：图片字节进、答案回填到 yzm。
    expect(transport.loginAccountField, kSyntheticAccount);
    expect(transport.loginCaptchaField, kSyntheticCaptcha);
    expect(transport.loginFlagField, '1');

    // 3) request.headers 支持变量插值：静态 Referer 与变量拼出的会话头。
    final login = transport.requestTo('/xtgl/login_slogin.html');
    expect(login.method, 'POST');
    expect(login.headers['Referer'], '$kFixtureHost/jw-base/');
    final grades = transport.requestTo('/cjcx/cjcx_cxXsgrcj.html');
    expect(grades.headers['Referer'], '$kFixtureHost/jw-base/');
    expect(grades.headers['X-Session-Token'], kSyntheticToken);
    expect(grades.formBody?['queryModel.showCount'], '100');

    // 4) request.url 支持 {{var}} 插值并拼进 query。
    expect(grades.url.queryParameters['doType'], 'query');
    expect(grades.url.queryParameters['xnm'], '2024');
    expect(grades.url.toString(), contains('xnm=2024'));

    // 5) extract format=json：点路径与数组下标，且来源不限 map_records。
    expect(data['metaTerm'], '2024');
    expect(data['firstCourse'], kSyntheticCourseNames[0]);

    // 6) map_records 把中文键映射成业务字段。
    final rows = (data['grades']! as List).cast<Map<String, Object?>>();
    expect(rows, hasLength(2));
    expect(rows[0], {
      'courseName': kSyntheticCourseNames[0],
      'credit': 3.0,
      'gradePoint': 3.6,
    });
    expect(rows[1], {
      'courseName': kSyntheticCourseNames[1],
      'credit': 2.5,
      'gradePoint': 4.1,
    });

    // 7) 同一次 flow 内变量跨步骤传递：regex 提取的 token 既 emit 又写进存储。
    expect(data['sessionToken'], kSyntheticToken);

    // 8) 合成数据边界：口令不以明文出现在输出与轨迹里。
    expect(jsonEncode(data), isNot(contains(kSyntheticPassword)));
    expect(jsonEncode(broker.trace), isNot(contains(kSyntheticPassword)));
    final recordedOps = broker.trace.map((entry) => entry['type']).toSet();
    expect(recordedOps, containsAll(<String>['request', 'crypto', 'captcha']));
  });

  test('storage_write/storage_read 保存并复用登录态 token', () async {
    final transport = _JwglxtTransport();
    final plugin = _plugin();
    final broker = _broker(plugin, transport);
    await plugin.runContribution(
      slot: 'ui.page',
      broker: broker,
      prompts: (_) async => {
        'account': kSyntheticAccount,
        'password': kSyntheticPassword,
      },
      captcha: (_) async => kSyntheticCaptcha,
    );
    final reuse = await plugin.runFlow(
      'reuse',
      broker: broker,
      prompts: (_) async => const <String, String>{},
    );
    expect(reuse['sessionToken'], kSyntheticToken);
    // 复用路径不再触网：只有第一轮登录链路的 4 个请求。
    expect(transport.requests, hasLength(4));
  });

  test('captcha whenVar 为假时整步跳过，未提供处理器时明确失败', () async {
    final transport = _JwglxtTransport();
    final plugin = _plugin();
    final broker = _broker(plugin, transport);
    var prompted = false;
    final skipped = await plugin.runFlow(
      'captchaSkip',
      broker: broker,
      prompts: (_) async => const <String, String>{},
      captcha: (_) async {
        prompted = true;
        return kSyntheticCaptcha;
      },
    );
    expect(prompted, isFalse);
    expect(skipped['captchaText'], '');
    expect(transport.requests, isEmpty);

    await expectLater(
      plugin.runContribution(
        slot: 'ui.page',
        broker: _broker(plugin, _JwglxtTransport()),
        prompts: (_) async => {
          'account': kSyntheticAccount,
          'password': kSyntheticPassword,
        },
      ),
      throwsA(
        isA<PluginFailure>().having(
          (PluginFailure failure) => failure.code,
          'code',
          'FLOW_CAPTCHA_UNAVAILABLE',
        ),
      ),
    );
  });

  test('登录 302 分支：followRedirects false + onHttpError continue 可读状态码', () async {
    final transport = _RedirectTransport();
    final plugin = _plugin();
    final broker = HostBroker(
      transport: transport,
      storage: MemoryPluginStorage(),
      grants: {
        plugin.manifest.id: PluginGrant.allRequestedForFixture(plugin.manifest),
      },
    );
    final out = await plugin.runFlow(
      'login302',
      broker: broker,
      prompts: (_) async => const <String, String>{},
      initialVars: const {'account': kSyntheticAccount, 'cipher': 'c3ludGg='},
    );
    expect(out['loginStatus'], 302);
    expect(transport.requests, hasLength(1));
    expect(transport.requests.single.formBody?['mmsfjm'], '1');
  });
}
