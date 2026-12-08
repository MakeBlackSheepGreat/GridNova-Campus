/// 西南科技大学统一身份认证（金智 CAS / authserver）客户端。
///
/// ## 为什么所有抓取都必须走这里
///
/// 实测结论（2026-12）：学校四套教务系统（新教务 jwxt、老教务 matrix、
/// 实验教务 sjjx、一站式大厅 soa）**都没有独立的账号密码**，任何入口都会
/// 302 到：
///
/// ```
/// http://cas.swust.edu.cn/authserver/login?service=<业务系统回调地址>
/// ```
///
/// 也就是说，只要在这里登录一次，就能凭同一份会话为**任意** service 换票据，
/// 从而进入全部业务系统。这是本项目认证层的唯一入口。
///
/// ## 登录方式由「声明的设备类型」决定
///
/// | User-Agent | 页面大小 | 可用登录方式 |
/// | --- | --- | --- |
/// | PC（Windows Chrome） | 31 KB | 微信扫码、钉钉扫码、账号密码、手机动态码 |
/// | 移动（Android Chrome） | 7 KB | 仅手机号 + 短信动态码 |
///
/// 微信/钉钉扫码依赖微信/钉钉客户端完成回调，本地软件无法自己走完，
/// 因此本客户端**统一采用移动端 UA，走手机号 + 短信动态码**。
/// 认证结束后，业务系统的请求再切回 PC UA 以拿到桌面版页面。
///
/// ## 已实测的接口
///
/// | 用途 | 方法 | 路径 | 参数 / 返回 |
/// | --- | --- | --- | --- |
/// | 查询短信登录是否可用 | GET | `/authserver/getMobileSmsLoginSetting` | → `{"success":true,"bind":true}` |
/// | 发送短信 | POST | `/authserver/getDynamicCode` | `mobile=<手机号>` → `{"success":true,"msg":"动态码已发送"}` |
/// | 提交登录 | POST | `/authserver/login` | 见 [loginWithSms] |
/// | 注销 | GET | `/authserver/logout` | — |
library;

import 'dart:convert';

import 'package:html/dom.dart' as dom;

import '../fetch/adapter.dart';
import '../fetch/parsers.dart';
import '../debug/debug_recorder.dart';
import '../net/session.dart';
import 'user_agents.dart';

/// CAS 站点常量。
class CasConfig {
  const CasConfig._();

  /// 认证中心根地址。
  static const String origin = 'http://cas.swust.edu.cn';

  /// 登录页路径。
  static const String loginPath = '/authserver/login';

  /// 注销路径。
  static const String logoutPath = '/authserver/logout';

  /// 查询短信登录开关。
  static const String smsSettingPath = '/authserver/getMobileSmsLoginSetting';

  /// 请求下发短信动态码。
  static const String smsCodePath = '/authserver/getDynamicCode';

  /// 移动端 UA：只有它才会让服务端渲染出手机号登录表单。
  ///
  /// 从 [user_agents.dart] 的池子里取。默认是固定值，
  /// 每次同步开始时由 SyncEngine 调 [rollUserAgents] 换成随机的一组。
  static String mobileUserAgent =
      'Mozilla/5.0 (Linux; Android 13; NX302J) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';

  /// 桌面端 UA：业务系统用它拿桌面版页面。
  static String desktopUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36';

  /// 换一组随机的浏览器标识。
  ///
  /// 在**每次同步开始时**调用一次，整轮同步复用同一组——
  /// 同一会话内换 UA 会让部分系统判定会话异常。
  static void rollUserAgents() {
    final ua = SyncUserAgents.roll();
    mobileUserAgent = ua.mobile;
    desktopUserAgent = ua.desktop;
  }
}

/// 短信发送结果。
class SmsSendResult {
  const SmsSendResult({required this.ok, this.message, this.bound});

  final bool ok;
  final String? message;

  /// 该手机号是否已在系统绑定。
  final bool? bound;

  static SmsSendResult failure(String message, {bool? bound}) =>
      SmsSendResult(ok: false, message: message, bound: bound);
}

/// 登录结果。
class UnifiedAuthResult {
  const UnifiedAuthResult({
    required this.ok,
    this.message,
    this.ticket,
    this.serviceUrl,
    this.needCaptcha = false,
    this.offline = false,
  });

  final bool ok;
  final String? message;

  /// CAS 回写的 ST 票据（`?ticket=ST-...`）。
  final String? ticket;

  /// 最终落地的业务系统地址。
  final String? serviceUrl;

  final bool needCaptcha;

  /// 网络不可达（通常是不在校园网内、未连 VPN）。
  ///
  /// 必须和「会话过期」区分开：前者重登也没用，只会白费一条短信验证码。
  final bool offline;

  static UnifiedAuthResult success({String? ticket, String? serviceUrl}) =>
      UnifiedAuthResult(ok: true, ticket: ticket, serviceUrl: serviceUrl);

  static UnifiedAuthResult failure(
    String message, {
    bool needCaptcha = false,
    bool offline = false,
  }) => UnifiedAuthResult(
    ok: false,
    message: message,
    needCaptcha: needCaptcha,
    offline: offline,
  );
}

/// 统一身份认证服务。
///
/// 一个 [UnifiedAuthService] 绑定一个 [AcademicSession]（即一个 Cookie 罐）。
/// 登录成功后，会话里同时持有 CAS 的票据 Cookie 与目标业务系统的会话 Cookie，
/// 后续抓取直接复用，不需要再次登录。
class UnifiedAuthService {
  UnifiedAuthService({required this.session});

  final AcademicSession session;

  static Uri get _loginUri =>
      Uri.parse('${CasConfig.origin}${CasConfig.loginPath}');

  /// 构造带 service 的登录地址。
  static Uri loginUriFor(String service) =>
      _loginUri.replace(queryParameters: {'service': service});

  /// 打开登录页并取出 `execution`。
  ///
  /// 返回 null 表示页面结构异常。
  Future<String?> openLoginPage(String service) async {
    final res = await session.get(
      loginUriFor(service),
      followRedirects: true,
      userAgentOverride: CasConfig.mobileUserAgent,
    );
    if (!res.isOk) {
      throw FetchException(
        '统一身份认证不可达（HTTP ${res.statusCode}）',
        kind: FetchErrorKind.network,
      );
    }
    return _extractExecution(parseHtml(res.body), res.body);
  }

  /// 查询短信登录是否对当前会话开放。
  Future<bool> smsLoginAvailable() async {
    try {
      final res = await session.get(
        Uri.parse('${CasConfig.origin}${CasConfig.smsSettingPath}'),
        userAgentOverride: CasConfig.mobileUserAgent,
      );
      final json = res.json;
      if (json is Map && json['success'] == true) {
        return json['bind'] == true;
      }
    } catch (_) {
      // 最佳努力：清理旧会话失败不影响新登录，忽略。
    }
    return false;
  }

  /// 请求下发短信动态码。
  ///
  /// 注意：这会真的给该手机号发一条短信。界面必须先让用户确认手机号。
  Future<SmsSendResult> sendSmsCode(String phone) async {
    if (!_isValidPhone(phone)) {
      return SmsSendResult.failure('手机号格式不正确');
    }
    try {
      final res = await session.postForm(
        Uri.parse('${CasConfig.origin}${CasConfig.smsCodePath}'),
        {'mobile': phone},
        userAgentOverride: CasConfig.mobileUserAgent,
      );
      final json = res.json;
      if (json is Map) {
        final success = json['success'] == true;
        final msg = (json['msg'] as String?)?.trim() ?? '';
        return SmsSendResult(
          ok: success,
          message: msg.isEmpty ? (success ? '动态码已发送' : '发送失败') : msg,
          bound: success ? true : false,
        );
      }
      return SmsSendResult.failure('短信接口返回了非预期内容');
    } catch (e) {
      return SmsSendResult.failure('请求失败：$e');
    }
  }

  /// 手机号 + 短信动态码登录，并进入 [service]。
  ///
  /// 成功后 [session] 内同时持有 CAS 与业务系统的 Cookie。
  Future<UnifiedAuthResult> loginWithSms({
    required String phone,
    required String code,
    required String service,
    void Function(double, String)? onProgress,
  }) async {
    if (!_isValidPhone(phone)) {
      return UnifiedAuthResult.failure('手机号格式不正确');
    }
    if (code.trim().isEmpty) {
      return UnifiedAuthResult.failure('请输入短信动态码');
    }

    try {
      onProgress?.call(0.15, '打开统一身份认证');
      final execution = await openLoginPage(service) ?? 'e1s1';

      onProgress?.call(0.45, '提交登录');
      final res = await session.postForm(
        _loginUri,
        {
          'username': phone.trim(),
          'dynamicCode': code.trim(),
          'execution': execution,
          '_eventId': 'submit',
          'lm': 'dynamicLogin',
          'geolocation': '',
        },
        headers: {
          'Referer': loginUriFor(service).toString(),
          'Origin': CasConfig.origin,
        },
        userAgentOverride: CasConfig.mobileUserAgent,
      );

      return _interpretLogin(res, service, onProgress);
    } catch (e) {
      final msg = e is FetchException ? e.message : e.toString();
      return UnifiedAuthResult.failure('登录请求失败：$msg');
    }
  }

  /// 账号密码登录（部分账号仍保留密码，作为备用通道）。
  Future<UnifiedAuthResult> loginWithPassword({
    required String username,
    required String password,
    required String service,
    CaptchaPrompt? onCaptcha,
    void Function(double, String)? onProgress,
  }) async {
    try {
      onProgress?.call(0.15, '打开统一身份认证');
      final page = await session.get(
        loginUriFor(service),
        followRedirects: true,
        userAgentOverride: CasConfig.mobileUserAgent,
      );
      final doc = parseHtml(page.body);
      final execution = _extractExecution(doc, page.body);

      String captcha = '';
      final captchaSrc = _captchaSource(doc);
      if (captchaSrc != null) {
        if (onCaptcha == null) {
          return UnifiedAuthResult.failure('该账号需要图形验证码', needCaptcha: true);
        }
        final imgUrl = page.url.resolve(captchaSrc);
        final img = await session.get(
          imgUrl,
          userAgentOverride: CasConfig.mobileUserAgent,
        );
        final answer = await onCaptcha(
          CaptchaChallenge(
            imageBytes: img.bytes,
            id: 'cas',
            hint: '请输入统一身份认证的图形验证码',
          ),
        );
        if (answer == null || answer.trim().isEmpty) {
          return UnifiedAuthResult.failure('已取消验证码输入');
        }
        captcha = answer.trim();
      }

      onProgress?.call(0.45, '提交登录');
      final res = await session.postForm(
        _loginUri,
        {
          'username': username,
          'password': password,
          'execution': execution,
          '_eventId': 'submit',
          'lm': 'usernameLogin',
          'geolocation': '',
          if (captcha.isNotEmpty) 'captcha': captcha,
        },
        headers: {
          'Referer': loginUriFor(service).toString(),
          'Origin': CasConfig.origin,
        },
        userAgentOverride: CasConfig.mobileUserAgent,
      );

      return _interpretLogin(res, service, onProgress);
    } catch (e) {
      final msg = e is FetchException ? e.message : e.toString();
      return UnifiedAuthResult.failure('登录请求失败：$msg');
    }
  }

  /// 复用已有会话，直接为 [service] 换取访问能力。
  ///
  /// 如果会话仍有效，CAS 会 302 带 ticket 回到业务系统；否则返回登录页。
  Future<UnifiedAuthResult> ensureService(String service) async {
    try {
      final res = await session.get(
        loginUriFor(service),
        followRedirects: true,
        userAgentOverride: CasConfig.mobileUserAgent,
      );
      // 诊断：记录 CAS 到底把请求送到了哪里。
      await DebugRecorder.recordJson('cas-ensure', {
        'service': service,
        'landedHost': res.url.host,
        'landedPath': res.url.path,
        'status': res.statusCode,
        'length': res.body.length,
        'isLoginPage': _looksLikeLoginPage(res.body),
        'landed': _landedOnService(res, service),
      });
      if (_landedOnService(res, service)) {
        // AEXP 的会话建立比 CAS 复杂（需要依次加载 stuIndex/stuLeft，
        // 再发一次无参 index.action 初始化模块上下文），全部交给
        // AexpAdapter.fetchAll 处理。这里只确认 CAS 票据已兑换成功，
        // 不做业务探针——否则会因为缺少初始化步骤而误判为失败。
        return UnifiedAuthResult.success(serviceUrl: res.url.toString());
      }
      if (_looksLikeLoginPage(res.body)) {
        return UnifiedAuthResult.failure('会话已失效，需要重新登录');
      }
      // 业务系统首页未必含关键词，保守地认为成功。
      return UnifiedAuthResult.success(serviceUrl: res.url.toString());
    } catch (e) {
      // 区分「网络不可达」和「会话过期」。
      //
      // 最常见的是不在校园网内、忘了开 atrust（学校的 VPN）。
      // 这种情况下重新验证手机号毫无意义，只会白费一条短信验证码，
      // 所以单独标出来，让上层给出「请连校园网」的提示。
      if (_isNetworkError(e)) {
        return UnifiedAuthResult.failure(
          '连不上学校服务器，请确认已连接校园网或开启 atrust',
          offline: true,
        );
      }
      return UnifiedAuthResult.failure('校验会话失败：$e');
    }
  }

  /// 判断异常是否是网络层问题（而非服务端拒绝）。
  bool _isNetworkError(Object e) {
    final text = e.toString().toLowerCase();
    return text.contains('socketexception') ||
        text.contains('failed host lookup') ||
        text.contains('connection refused') ||
        text.contains('connection reset') ||
        text.contains('connection closed') ||
        text.contains('network is unreachable') ||
        text.contains('no route to host') ||
        text.contains('timeout') ||
        text.contains('timed out') ||
        text.contains('handshake');
  }

  /// 判断当前会话是否仍然有效（对任意 service 都成立即可）。
  Future<bool> isSessionAlive(String service) async {
    final r = await ensureService(service);
    return r.ok;
  }

  /// 注销。
  Future<void> logout() async {
    try {
      await session.get(
        Uri.parse('${CasConfig.origin}${CasConfig.logoutPath}'),
        followRedirects: true,
        userAgentOverride: CasConfig.mobileUserAgent,
      );
    } catch (_) {
      // 最佳努力：失败不阻塞主流程，忽略。
    }
    session.jar.removeAll();
  }

  // ───────────────────────────────────────────────────────────
  // 内部
  // ───────────────────────────────────────────────────────────

  UnifiedAuthResult _interpretLogin(
    HttpResult res,
    String service,
    void Function(double, String)? onProgress,
  ) {
    // 1) 302 到业务系统并携带 ticket —— 典型成功路径。
    if (res.statusCode == 302 || res.statusCode == 303) {
      final loc = res.header('location');
      if (loc.isNotEmpty) {
        final ticket = RegExp(r'ticket=([^&]+)').firstMatch(loc)?.group(1);
        if (ticket != null && ticket.isNotEmpty) {
          onProgress?.call(0.8, '认证通过，进入业务系统');
          return UnifiedAuthResult.success(ticket: ticket, serviceUrl: loc);
        }
        if (loc.contains('login') || loc.toLowerCase().contains('error')) {
          return UnifiedAuthResult.failure(_errorText(res.body) ?? '账号或动态码不正确');
        }
        return UnifiedAuthResult.success(serviceUrl: loc);
      }
    }

    final body = res.body;

    // 2) 仍停留在登录页 —— 失败，取错误文案。
    if (_looksLikeLoginPage(body)) {
      final err = _errorText(body);
      final needCaptcha = err?.contains('验证码') ?? false;
      return UnifiedAuthResult.failure(
        err ?? '登录未通过，请检查手机号与动态码',
        needCaptcha: needCaptcha,
      );
    }

    // 3) 已经落到业务系统页面 —— 成功。
    if (res.isOk) {
      onProgress?.call(1.0, '登录成功');
      return UnifiedAuthResult.success(serviceUrl: res.url.toString());
    }

    return UnifiedAuthResult.failure('登录结果无法判定（HTTP ${res.statusCode}）');
  }

  bool _landedOnService(HttpResult res, String service) {
    final target = Uri.tryParse(service);
    if (target == null) return false;

    // 仍然停在 CAS 就是失败，无论页面长什么样。
    if (res.url.host == 'cas.swust.edu.cn') return false;

    // 落到了目标域就算建立成功。
    //
    // 注意不能再用「页面里有没有登录表单」来判断：
    // AEXP 的 /aexp/stuIndex.jsp 未登录时也是 200，而且它自己的登录页
    // 也带 username/password 字段——两者都会造成误判。
    // 只要 CAS 把请求送到了业务域，就说明票据已被接受。
    if (res.url.host == target.host) return true;

    return !_looksLikeLoginPage(res.body);
  }

  bool _looksLikeLoginPage(String body) {
    if (body.isEmpty) return false;
    final hasDynamic = body.contains('dynamicCode');
    final hasPassword = body.contains('name="password"');
    final hasLm = body.contains('name="lm"');
    return (hasDynamic || hasPassword) && hasLm;
  }

  String _extractExecution(dom.Document doc, String html) {
    // 1) 已渲染的 value
    for (final input in doc.querySelectorAll('input[name="execution"]')) {
      final v = input.attributes['value']?.trim();
      if (v != null && v.isNotEmpty && !v.contains(r'$')) return v;
    }
    // 2) 正则兜底（页面里的静态表单值）
    final m = RegExp(
      r'name=["'
      ']execution["'
      '][^>]*value=["'
      ']([^"'
      ']+)["'
      ']',
    ).firstMatch(html);
    if (m != null && !m.group(1)!.contains(r'$')) return m.group(1)!;
    // 3) 该部署的短信表单固定是 e1s1（实测）
    return 'e1s1';
  }

  String? _captchaSource(dom.Document doc) {
    for (final img in doc.querySelectorAll('img')) {
      final src = img.attributes['src'] ?? '';
      if (src.isEmpty) continue;
      final id = (img.attributes['id'] ?? '').toLowerCase();
      final cls = (img.attributes['class'] ?? '').toLowerCase();
      if (src.contains('captcha') ||
          id.contains('code') ||
          cls.contains('code')) {
        return src;
      }
    }
    return null;
  }

  String? _errorText(String body) {
    if (body.isEmpty) return null;
    final doc = parseHtml(body);
    for (final sel in [
      '#msg',
      '.alert-danger',
      '.error',
      '#errorDiv',
      '.authError',
      '#errormsg',
      '#mobileError',
      '.auth_error',
      '.error-msg',
    ]) {
      final t = doc.querySelector(sel)?.text.trim();
      if (t != null && t.isNotEmpty) return t;
    }
    for (final el in doc.querySelectorAll('span,div,p,li')) {
      final t = normalizeText(el.text);
      if (t.length <= 40 &&
          (t.contains('动态码') ||
              t.contains('手机号') ||
              t.contains('不存在') ||
              t.contains('错误') ||
              t.contains('失效') ||
              t.contains('超过'))) {
        return t;
      }
    }
    return null;
  }

  static bool _isValidPhone(String phone) {
    return RegExp(r'^1[3-9]\d{9}$').hasMatch(phone.trim());
  }
}

/// CAS 提供的服务地址常量。
class CasServices {
  const CasServices._();

  /// 新教务系统（正方 jwglxt）。
  static const String jwglxt = 'https://jwxt.swust.edu.cn/sso/zfiotlogin';

  /// 老教务系统（矩阵 ColdFusion 学生门户）。
  static const String matrix =
      'https://matrix.dean.swust.edu.cn/acadmicManager/index.cfm?event=studentPortal:DEFAULT_EVENT';

  /// 实验教务系统（正方 AEXP）。
  ///
  /// 注意：**不能**用 `stuIndex.jsp` 当探针——那是个 frameset 外壳，
  /// 未登录时同样返回 200，会被误判成"会话已建立"。
  /// `/swust/` 才是真正的受保护入口，未登录必 302 回 CAS。
  static const String aexp = 'https://sjjx.dean.swust.edu.cn/swust/';

  /// 实验教务里真正的业务入口（换完票据后访问）。
  static const String aexpHome =
      'https://sjjx.dean.swust.edu.cn/aexp/stuIndex.jsp';

  /// 一站式服务大厅。
  static const String soa = 'https://soa.swust.edu.cn/';

  /// 按教务系统种类取对应的 service 地址。
  static String forKind(String kindName) {
    switch (kindName) {
      case 'jwglxt':
        return jwglxt;
      case 'matrix':
        return matrix;
      case 'aexp':
        return aexp;
      default:
        return jwglxt;
    }
  }
}

/// JSON 编解码辅助（供调试输出使用）。
String prettyJson(Object? value) {
  try {
    return const JsonEncoder.withIndent('  ').convert(value);
  } catch (_) {
    return value.toString();
  }
}
