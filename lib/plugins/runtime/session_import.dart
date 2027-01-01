/// 应用内 WebView 统一身份认证 → 插件会话的导入工具。
///
/// 学校教务走统一身份认证后只有 Cookie 生效：用户在应用内浏览器登录一次，
/// 宿主把该站点的 `Cookie` 头（形如 `a=1; b=2`）转成插件会话 Cookie，插件随后
/// 用既有会话直接抓数据，不必再收集账号密码。
///
/// 这个库只做「Cookie 头文本 → 持久化 Cookie」的纯转换：不联网、不落盘、
/// 不读凭据。真正的注入由 `IoSessionNetworkTransport.restorePersistentCookies`
/// 完成，来源与作用域仍受插件清单声明的精确源约束。
library;

import 'dart:convert';

import '../contracts/plugin_manifest.dart';
import 'plugin_session_store.dart';

/// 导入 Cookie 的默认有效期。
///
/// 统一身份认证票据的服务端有效期由学校决定，宿主只给一个保守上限：7 天与
/// 插件会话的上限一致，过期后由页面重新引导登录。
const Duration kSessionImportCookieTtl = Duration(days: 7);

/// Cookie 名允许的字符集合（RFC 6265 token），与持久化层的校验同一口径。
final RegExp _cookieNamePattern = RegExp(r"^[A-Za-z0-9!#$%&'*+\-.^_`|~]+$");

/// 把浏览器读到的 `Cookie` 头解析成可写入插件会话的 Cookie 列表。
///
/// 每一项都绑定 [origin]：`domain` 取该源的 host（小写），`path` 固定 `/`，
/// `hostOnly` 恒为 true，因此导入的 Cookie 不会扩散到子域；`secure` 按源的
/// scheme 决定；`expiresAt` 取 `now + ttl`（缺省 7 天）。
///
/// 非法项与空项只跳过、不整批失败：浏览器 Cookie 头里常年混着空项、残缺项与
/// 站点自定义字段，任何一项不认识就整批拒绝会让登录永远导不进来。跳过的情形
/// 是「没有 `=`」「名字不是合法 token」「名字超过 256 字」「值为空」「值含换行」，
/// 以及「值超过 [kPluginSessionCookieMaxValueBytes]」；同名 Cookie 只保留最后
/// 一次出现的值，因为浏览器会按路径从宽到窄排列，越靠后越具体。
///
/// [origin] 不是 HTTPS 源时抛 `PluginFailure(SESSION_IMPORT_ORIGIN_INVALID)`：
/// 明文源上的 Cookie 不该被当成登录凭据导入会话。
List<PersistedSessionCookie> parseSessionCookieHeader(
  String header, {
  required Uri origin,
  DateTime? now,
  Duration ttl = kSessionImportCookieTtl,
  int maxCookies = kPluginSessionStoreMaxCookies,
}) {
  final host = origin.host.trim().toLowerCase();
  if (origin.scheme != 'https' || host.isEmpty || origin.userInfo.isNotEmpty) {
    throw const PluginFailure(
      'SESSION_IMPORT_ORIGIN_INVALID',
      '会话导入只接受不带用户信息的 HTTPS 源',
    );
  }
  if (ttl <= Duration.zero) {
    throw ArgumentError.value(ttl, 'ttl', '会话导入的有效期必须为正');
  }
  final expiresAt = (now ?? DateTime.now()).add(ttl);
  final limit = maxCookies < 1 ? 1 : maxCookies;
  final byName = <String, PersistedSessionCookie>{};
  for (final raw in header.split(';')) {
    final item = raw.trim();
    if (item.isEmpty) continue;
    final separator = item.indexOf('=');
    if (separator <= 0) continue;
    final name = item.substring(0, separator).trim();
    final value = item.substring(separator + 1).trim();
    if (name.length > 256 || !_cookieNamePattern.hasMatch(name)) continue;
    if (value.isEmpty) continue;
    if (value.contains('\r') || value.contains('\n')) continue;
    if (utf8.encode(value).length > kPluginSessionCookieMaxValueBytes) continue;
    if (!byName.containsKey(name) && byName.length >= limit) continue;
    byName[name] = PersistedSessionCookie(
      name: name,
      value: value,
      domain: host,
      path: '/',
      hostOnly: true,
      secure: origin.scheme == 'https',
      expiresAt: expiresAt,
    );
  }
  final cookies = byName.values.toList()
    ..sort((a, b) => a.name.compareTo(b.name));
  return List.unmodifiable(cookies);
}

/// 清单里 `session.import` 声明的精确源（按声明顺序去重）。
///
/// 空列表表示插件没有要求导入会话，UI 不显示统一身份认证入口。
List<String> sessionImportOrigins(ExternalPluginManifest manifest) {
  final origins = <String>[];
  for (final permission in manifest.permissions) {
    if (permission.capability != PluginCapability.importSession) continue;
    for (final origin in permission.origins) {
      if (!origins.contains(origin)) origins.add(origin);
    }
  }
  return List.unmodifiable(origins);
}

/// 应用内浏览器要打开的认证入口。
///
/// 优先用清单的 `authEntry`：校本认证入口常常带 `service` 参数，一步跳到目标
/// 系统，比先打业务域名少一跳。没有声明时回落到第一个导入源的根路径，由站点
/// 自身的登录跳转完成认证。两者都没有（未声明 `session.import`）时返回 null。
Uri? sessionImportEntryUri(ExternalPluginManifest manifest) {
  final declared = manifest.authEntry;
  if (declared != null) {
    final uri = Uri.tryParse(declared);
    if (uri != null) return uri;
  }
  final origins = sessionImportOrigins(manifest);
  if (origins.isEmpty) return null;
  final uri = Uri.tryParse(origins.first);
  if (uri == null || uri.host.isEmpty) return null;
  return Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: '/',
  );
}
