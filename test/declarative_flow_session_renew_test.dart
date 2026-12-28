import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) =>
      throw StateError('unused');
}

class _Session implements HostSessionBridge {
  Map<String, Object?> _fields({String authState = 'signedIn'}) => {
    'authState': authState,
    'authPhoneMasked': authState == 'signedIn' ? '138****8000' : '',
    'authLastAtText': '刚刚',
    'authLastAtIso': '2026-12-29T09:00:00.000',
    'needsReauth': authState != 'signedIn',
    'authenticated': authState == 'signedIn' ? '1' : '',
  };

  @override
  Map<String, Object?> fieldsFor(String pluginId) => _fields();

  @override
  Future<Map<String, Object?>> activate(
    String pluginId,
    String identifier,
  ) async => _fields();

  @override
  Future<Map<String, Object?>> verify(String pluginId) async => _fields();

  @override
  Future<Map<String, Object?>> logout(String pluginId) async =>
      _fields(authState: 'signedOut');
}

/// 合成续期桥：记录宿主实际拿到了什么，并按需返回未登录状态。
class _Renewal implements HostSessionCaptchaRenewal {
  _Renewal({this.authState = 'signedIn'});

  final String authState;
  int calls = 0;
  Uint8List? seenImage;
  String? seenHint;
  String? seenAnswer;

  @override
  Future<Map<String, Object?>> renewWithCaptcha(
    String pluginId, {
    Uint8List? imageBytes,
    required String hint,
    required HostCaptchaPrompt prompt,
  }) async {
    calls++;
    seenImage = imageBytes;
    seenHint = hint;
    seenAnswer = await prompt(
      imageBytes ?? Uint8List.fromList(const [7, 8, 9]),
      hint,
    );
    return {
      'authState': authState,
      'authPhoneMasked': authState == 'signedIn' ? '138****8000' : '',
      'authLastAtText': authState == 'signedIn' ? '刚刚' : '尚未',
      'authLastAtIso': '2026-12-29T09:00:00.000',
      'needsReauth': authState != 'signedIn',
      'authenticated': authState == 'signedIn' ? '1' : '',
    };
  }
}

class _RenewResult {
  _RenewResult(this.outputs, this.broker);
  final Map<String, Object?> outputs;
  final HostBroker broker;
}

Future<_RenewResult> _run(
  List<Map<String, Object?>> steps, {
  Map<String, Object?> initialVars = const {},
  HostSessionCaptchaRenewal? renewal,
  CaptchaHandler? captcha,
  List<Map<String, Object?>> permissions = const [
    {
      'capability': 'network.request',
      'origins': ['https://school.example'],
    },
  ],
}) async {
  final plugin = ExternalPlugin.fromJson(
    manifestSource: jsonEncode({
      'schemaVersion': 1,
      'id': 'org.example.renew',
      'name': 'Renew',
      'version': '0.1.0',
      'hostRange': '>=1.0.0 <2.0.0',
      'license': 'MIT',
      'permissions': permissions,
      'dependencies': <Object?>[],
      'entry': {'flows': 'flows.json', 'views': 'views.json'},
      'contributes': [
        {'slot': 'ui.page', 'flow': 'main', 'view': 'home'},
      ],
    }),
    flowsSource: jsonEncode({
      'schemaVersion': 2,
      'flows': {
        'main': {'id': 'main', 'steps': steps},
      },
    }),
    viewsSource: jsonEncode({
      'schemaVersion': 1,
      'pages': {
        'home': {
          'title': '结果',
          'root': {'type': 'text', 'value': 'ok'},
        },
      },
    }),
  );
  final broker = HostBroker(
    transport: _NoTransport(),
    session: _Session(),
    sessionRenewal: renewal,
    grants: {
      plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
    },
  );
  final outputs = await plugin.runFlow(
    'main',
    broker: broker,
    prompts: (_) async => const {},
    captcha: captcha,
    initialVars: initialVars,
  );
  return _RenewResult(outputs, broker);
}

Map<String, Object?> _renewStep({String? image, String? hint, String? saveAs}) {
  final step = <String, Object?>{'id': 'renew', 'op': 'session_renew_captcha'};
  if (image != null) step['image'] = image;
  if (hint != null) step['hint'] = hint;
  if (saveAs != null) step['saveAs'] = saveAs;
  return step;
}

void main() {
  test('session_renew_captcha 已注册为 v2 操作码，v1 不认', () {
    expect(kFlowOperationsV2.contains('session_renew_captcha'), isTrue);
    expect(kFlowOperationsV1.contains('session_renew_captcha'), isFalse);
  });

  test('宿主未提供续期桥：报 SESSION_RENEW_UNSUPPORTED 且不伪造成功', () async {
    await expectLater(
      _run([_renewStep()], captcha: (_) async => 'ab12'),
      throwsA(
        isA<PluginFailure>().having(
          (error) => error.code,
          'code',
          'SESSION_RENEW_UNSUPPORTED',
        ),
      ),
    );
  });

  test('插件已取到验证码图：宿主拿到同一张图并回写会话字段', () async {
    final renewal = _Renewal();
    final bytes = base64Encode(const [3, 1, 4, 1, 5]);
    final result = await _run(
      [
        _renewStep(image: 'captchaImage', hint: '请输入图形验证码'),
        {
          'id': 'emitMasked',
          'op': 'emit',
          'input': 'authPhoneMasked',
          'saveAs': 'masked',
        },
        {
          'id': 'emitAuth',
          'op': 'emit',
          'input': 'authState',
          'saveAs': 'auth',
        },
      ],
      initialVars: {'captchaImage': bytes},
      renewal: renewal,
      captcha: (challenge) async {
        expect(challenge.hint, '请输入图形验证码');
        expect(challenge.imageBytes, base64Decode(bytes));
        return 'ab12';
      },
    );
    expect(renewal.calls, 1);
    expect(renewal.seenImage, base64Decode(bytes));
    expect(renewal.seenHint, '请输入图形验证码');
    expect(renewal.seenAnswer, 'ab12');
    expect(result.outputs['masked'], '138****8000');
    expect(result.outputs['auth'], 'signedIn');
    final trace = result.broker.trace
        .where((row) => row['type'] == 'session_renew_captcha')
        .toList();
    expect(trace, hasLength(1));
    expect(trace.single['ok'], isTrue);
    expect(jsonEncode(trace.single).contains('ab12'), isFalse);
  });

  test('未声明 image 时交给宿主自己取图，saveAs 缺省为 authPhoneMasked', () async {
    final renewal = _Renewal();
    final result = await _run(
      [
        _renewStep(),
        {
          'id': 'emitMasked',
          'op': 'emit',
          'input': 'authPhoneMasked',
          'saveAs': 'masked',
        },
      ],
      renewal: renewal,
      captcha: (challenge) async {
        expect(challenge.hint, '请输入图中验证码');
        return 'ZZ99';
      },
    );
    expect(renewal.calls, 1);
    expect(renewal.seenImage, isNull);
    expect(result.outputs['masked'], '138****8000');
  });

  test('image 变量不是有效 base64：报 FLOW_CAPTCHA_INVALID', () async {
    await expectLater(
      _run(
        [_renewStep(image: 'captchaImage')],
        initialVars: {'captchaImage': 'not-base64!!'},
        renewal: _Renewal(),
        captcha: (_) async => 'ab12',
      ),
      throwsA(
        isA<PluginFailure>().having(
          (error) => error.code,
          'code',
          'FLOW_CAPTCHA_INVALID',
        ),
      ),
    );
  });

  test('image 变量缺失：报 FLOW_VARIABLE_MISSING', () async {
    await expectLater(
      _run(
        [_renewStep(image: 'captchaImage')],
        renewal: _Renewal(),
        captcha: (_) async => 'ab12',
      ),
      throwsA(
        isA<PluginFailure>().having(
          (error) => error.code,
          'code',
          'FLOW_VARIABLE_MISSING',
        ),
      ),
    );
  });

  test('宿主没有验证码处理器：报 FLOW_CAPTCHA_UNAVAILABLE', () async {
    await expectLater(
      _run([_renewStep()], renewal: _Renewal()),
      throwsA(
        isA<PluginFailure>().having(
          (error) => error.code,
          'code',
          'FLOW_CAPTCHA_UNAVAILABLE',
        ),
      ),
    );
  });

  test('用户取消输入：报 FLOW_CAPTCHA_CANCELLED，续期桥拿不到答案', () async {
    final renewal = _Renewal();
    await expectLater(
      _run([_renewStep()], renewal: renewal, captcha: (_) async => null),
      throwsA(
        isA<PluginFailure>().having(
          (error) => error.code,
          'code',
          'FLOW_CAPTCHA_CANCELLED',
        ),
      ),
    );
    expect(renewal.seenAnswer, isNull);
  });

  test('续期后仍未登录：报 SESSION_RENEW_CAPTCHA_FAILED', () async {
    await expectLater(
      _run(
        [_renewStep()],
        renewal: _Renewal(authState: 'reauthRequired'),
        captcha: (_) async => 'ab12',
      ),
      throwsA(
        isA<PluginFailure>().having(
          (error) => error.code,
          'code',
          'SESSION_RENEW_CAPTCHA_FAILED',
        ),
      ),
    );
  });

  test('未获会话授权：报 PERMISSION_DENIED', () async {
    await expectLater(
      _run(
        [_renewStep()],
        renewal: _Renewal(),
        captcha: (_) async => 'ab12',
        permissions: const [],
      ),
      throwsA(
        isA<PluginFailure>().having(
          (error) => error.code,
          'code',
          'PERMISSION_DENIED',
        ),
      ),
    );
  });

  test('解析期校验：未知键、hint 超长、saveAs 非法都报 FLOW_INVALID', () async {
    final cases = <Map<String, Object?>>[
      {..._renewStep(), 'account': '20210001'},
      _renewStep(hint: List.filled(65, 'x').join()),
      {..._renewStep(), 'saveAs': '1bad'},
    ];
    for (final step in cases) {
      await expectLater(
        _run([step], renewal: _Renewal(), captcha: (_) async => 'ab12'),
        throwsA(
          isA<PluginFailure>().having(
            (error) => error.code,
            'code',
            'FLOW_INVALID',
          ),
        ),
      );
    }
  });
}
