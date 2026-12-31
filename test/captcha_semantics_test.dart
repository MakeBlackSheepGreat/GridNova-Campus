import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_storage.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

/// 复现 `xbsy_cxJsxsMenuList.html` 在会话失效时的真实响应：整页被重定向到
/// 统一身份认证登录页，页内含 `name="dynamicCode"` 的短信登录表单，
/// 以及 `name="captcha"` + `<img src="captcha" id="imgCode">` 的密码登录验证码位。
const String _casLoginPage = '''
<html><body>
<form id="dynamicLoginForm" action="/authserver/login" method="post">
<input type="text" name="username" placeholder="请输入工号/学号">
<input type="text" name="dynamicCode" placeholder="请输入短信动态码">
<input type="hidden" name="execution" value="e1s1">
<input type="hidden" name="lm" value="dynamicLogin">
</form>
<li class="phoneLi">
<input type="text" name="captcha" placeholder="请输入图片验证码">
<img src="captcha" id="imgCode" class="imgCode fl">
</li>
</body></html>
''';

class _ScriptedTransport implements NetworkTransport {
  _ScriptedTransport(this.reply);
  final TransportResponse Function(TransportRequest request) reply;
  final List<Uri> calls = [];
  @override
  Future<TransportResponse> send(TransportRequest request) async {
    calls.add(request.url);
    return reply(request);
  }
}

ExternalPlugin _plugin(String version) {
  const dir = 'third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2';
  final base = Directory('$dir/$version');
  return ExternalPlugin.fromJson(
    manifestSource: File('${base.path}/manifest.json').readAsStringSync(),
    flowsSource: File('${base.path}/flows.json').readAsStringSync(),
    viewsSource: File('${base.path}/views.json').readAsStringSync(),
  );
}

void main() {
  test('会话失效时判为登录过期而不是图形验证码', () async {
    final plugin = _plugin('0.4.1');
    final storage = MemoryPluginStorage();
    final transport = _ScriptedTransport(
      (_) => TransportResponse(
        status: 200,
        body: _casLoginPage,
        finalUri: Uri.parse(
          'https://cas.swust.edu.cn/authserver/login?service=https%3A%2F%2Fjwxt.swust.edu.cn%2Fsso%2Fzfiotlogin',
        ),
      ),
    );
    final broker = HostBroker(
      transport: transport,
      grants: {
        plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
      },
      storage: storage,
    );
    Object? err;
    try {
      await plugin.runFlow(
        'syncJwglxtGrades',
        broker: broker,
        prompts: (_) async => const <String, String>{},
      );
    } catch (e) {
      err = e;
    }
    // 流程本轮无法继续（探测页是登录页，后续接口拿不到真实数据），但在此之前
    // 必须已经把「会话失效」的语义写进状态，而不是写「需要图形验证码」。
    expect(err, isNotNull);
    expect(
      await storage.read(plugin.manifest.id, 'detail_jwglxt'),
      '登录状态已失效，请重新验证手机号',
    );
    // 0.4.0 及以前：登录页里的 `<img src="captcha" id="imgCode">` 会命中验证码正则，
    // 被误判成「教务要求图形验证码」。0.4.1 起该标志必须是 false。
    expect(await storage.read(plugin.manifest.id, 'captcha_jwglxt'), isFalse);
    expect(
      transport.calls.where((u) => u.path.contains('captcha')),
      isEmpty,
      reason: '会话失效时不应再去取验证码图片',
    );
  });
}