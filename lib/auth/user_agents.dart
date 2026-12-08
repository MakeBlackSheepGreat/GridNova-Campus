/// 浏览器标识池。
///
/// 每次同步随机挑一个真实浏览器的 UA，让请求流量看起来像正常学生
/// 用浏览器访问教务系统，而不是固定指纹的脚本。
///
/// 两点必须说清楚：
///
/// 1. **移动端与桌面端不能混用**。CAS 的服务端会根据 UA 决定渲染哪种
///    登录表单——只有移动端 UA 才会出手机号 + 短信验证码的界面。
///    业务页面（课表 / 成绩）反过来要桌面 UA 才返回完整 HTML。
///    所以这里分成两个池，不能只用一个。
///
/// 2. **同一会话内必须固定**。CAS 认证会种下 Cookie，后续请求如果
///    换了 UA，部分系统会判定会话异常。所以随机是在「每次同步开始时
///    选一次」，而不是「每个请求都换」。
library;

import 'dart:math';

/// 移动端 UA 池（Android / iOS 主流浏览器）。
const List<String> _mobileAgents = [
  // Chrome on Android
  'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
  'Mozilla/5.0 (Linux; Android 13; SM-S918B) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/130.0.0.0 Mobile Safari/537.36',
  'Mozilla/5.0 (Linux; Android 14; NX302J) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/129.0.0.0 Mobile Safari/537.36',
  'Mozilla/5.0 (Linux; Android 12; V2118A) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/128.0.0.0 Mobile Safari/537.36',
  'Mozilla/5.0 (Linux; Android 13; 2211133C) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/127.0.0.0 Mobile Safari/537.36',

  // Edge on Android
  'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36 '
      'EdgA/131.0.0.0',
  'Mozilla/5.0 (Linux; Android 13; SM-S918B) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/130.0.0.0 Mobile Safari/537.36 '
      'EdgA/130.0.0.0',

  // Safari on iOS
  'Mozilla/5.0 (iPhone; CPU iPhone OS 17_6 like Mac OS X) '
      'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.6 '
      'Mobile/15E148 Safari/604.1',
  'Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) '
      'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 '
      'Mobile/15E148 Safari/604.1',
  'Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) '
      'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 '
      'Mobile/15E148 Safari/604.1',

  // Firefox on Android
  'Mozilla/5.0 (Android 14; Mobile; rv:132.0) Gecko/132.0 '
      'Firefox/132.0',
  'Mozilla/5.0 (Android 13; Mobile; rv:131.0) Gecko/131.0 '
      'Firefox/131.0',

  // 微信内置浏览器（校园里最常见的入口之一）
  'Mozilla/5.0 (Linux; Android 13; SM-S918B) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/122.0.0.0 Mobile Safari/537.36 '
      'XWEB/1220093 MMWEBSDK/20240404 MicroMessenger/8.0.49.2600',
];

/// 桌面端 UA 池（Windows / macOS 主流浏览器）。
const List<String> _desktopAgents = [
  // Chrome on Windows
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36',
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/129.0.0.0 Safari/537.36',

  // Edge on Windows
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36 '
      'Edg/131.0.0.0',
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36 '
      'Edg/130.0.0.0',

  // Chrome on macOS
  'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
      'AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 '
      'Safari/537.36',
  'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
      'AppleWebKit/537.36 (KHTML, like Gecko) Chrome/129.0.0.0 '
      'Safari/537.36',

  // Safari on macOS
  'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
      'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.6 '
      'Safari/605.1.15',
  'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
      'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 '
      'Safari/605.1.15',

  // Firefox on Windows
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:132.0) '
      'Gecko/20100101 Firefox/132.0',
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:131.0) '
      'Gecko/20100101 Firefox/131.0',
];

final _random = Random();

/// 随机挑一个移动端 UA。
String randomMobileUserAgent() =>
    _mobileAgents[_random.nextInt(_mobileAgents.length)];

/// 随机挑一个桌面端 UA。
String randomDesktopUserAgent() =>
    _desktopAgents[_random.nextInt(_desktopAgents.length)];

/// 当前这一轮同步用的 UA 组合。
///
/// 在同步开始时调用一次 [SyncUserAgents.roll]，整轮同步复用同一组，
/// 避免同一会话内 UA 变化触发服务端的会话异常判定。
class SyncUserAgents {
  const SyncUserAgents._({required this.mobile, required this.desktop});

  final String mobile;
  final String desktop;

  /// 随机生成一组。
  factory SyncUserAgents.roll() => SyncUserAgents._(
    mobile: randomMobileUserAgent(),
    desktop: randomDesktopUserAgent(),
  );

  /// 固定组合，用于测试（保证断言稳定）。
  static const fixed = SyncUserAgents._(
    mobile:
        'Mozilla/5.0 (Linux; Android 13; NX302J) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36',
    desktop:
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
  );

  /// 池子里有多少种移动端 UA（测试用）。
  static int get mobileCount => _mobileAgents.length;

  /// 池子里有多少种桌面端 UA（测试用）。
  static int get desktopCount => _desktopAgents.length;
}
