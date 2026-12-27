# 宿主会话默认值与自签证书白名单（S-48 离线切片）

> 日期：2026-12-28（本地）。范围：离线实现与合成回归，**未上模拟器、未触碰真实账号、认证材料或用户数据**；未读取 `output/` 与 `docs/probe/captures/`。

## 目标

对齐 v5.1.1 `AcademicSession` 的宿主 HTTP 会话默认值，并把「只对指定域放行自签证书」从学校专属规则改造成通用、可审计的插件声明式机制：清单 `permissions[].origins` 是唯一来源，宿主不内置域名，不提供全局忽略证书的开关。

## 改动

- `lib/plugins/runtime/io_session_network_transport.dart`
  - 常量：`kHostHttpRequestTimeout`(25s)、`kHostHttpIdleTimeout`(30s)、`kHostHttpDefaultUserAgent`（桌面形态，含 `GridNova-Campus/1.0`，不含学校字样）。
  - 构造参数：`idleTimeout`、`autoUncompress`、`bypassSystemProxy`（`findProxy = (uri) => 'DIRECT'`）、`defaultUserAgent`、`onResponse`、`onTlsExceptionAccepted`、`tlsExceptionPolicy`。
  - `HostHttpResponseTrace` / `HostHttpResponseObserver`：脱敏响应摘要（方法、最终地址、状态码、重定向次数、字节数、耗时）；最终地址经 `redactTraceUri` 去掉 query 与 fragment，钩子异常被吞掉，不影响请求与 Cookie 状态。
  - `HostTlsExceptionPolicy`：`strict` 默认值；`forSessions(approvedOrigins:, exceptionsBySession:)` 要求每个例外源 ∈ 已批准源，否则 `TLS_EXCEPTION_ORIGIN_NOT_APPROVED`；非精确源（通配符/带路径/非 HTTPS/含用户信息）沿用 `normalizeHttpsOrigin` 抛 `PERMISSION_ORIGIN_INVALID`；`auditView` 只读审计视图。
  - `HostTlsHandshakeGuard`：把「在途请求目标」与「会话级策略」绑定，`accept(cert, host, port)` 只在会话键与 host/port 同时命中时返回 true；无在途请求返回 false。共享 `HttpClient` 一次握手会同时服务同 host:port 的多条在途请求，因此同 host:port 上只要有任一 target 未授权就整体拒绝（fail-closed）。`HostTlsTarget.origin` 统一规范化默认端口 443。
  - `updateTlsExceptionPolicy` 就地替换策略，不重建 `HttpClient`，因此不清空 Cookie 会话；`inFlightTlsTargets` 供诊断断言。
- `test/io_session_transport_defaults_test.dart`（新增，7 条）
- `docs/PLUGIN_RUNTIME_V2.md`：`request` 小节补默认值、摘要钩子、证书例外边界与残留。

## 验证

- `flutter test --no-pub test/io_session_transport_defaults_test.dart test/io_session_network_transport_test.dart test/io_session_redirect_policy_test.dart test/http_charset_test.dart` → **36/36 通过**。
- `flutter analyze --no-pub lib/plugins/runtime/io_session_network_transport.dart test/io_session_transport_defaults_test.dart` → **No issues found**。
- `dart format` 两文件无改动。
- 证书分支覆盖：`_FakeCertificate implements X509Certificate` 合成证书 + `HostTlsHandshakeGuard`，验证允许源放行、未声明 host、错端口、其它会话一律拒绝，以及**同 host:port 上并行出现 allowed + denied 两个 target 时整体拒绝且不写审计放行记录**；严格策略下 transport 不安装 `badCertificateCallback`（`null`），放行策略安装后对未在途 host 仍返回 `false`。**仓库内不保留任何私钥/证书文件**。
- 摘要脱敏覆盖：请求 `/ok?token=SECRET_TRACE_TOKEN_9f3c&next=%2Fhome#SECRET_TRACE_TOKEN_9f3c`，断言 `trace.finalUri` 无 query/fragment、等值 `$base/ok`，且 `trace.toString()` 不含该 marker。

## 未覆盖

- 未做真实 TLS 端到端回环（合成证书需要私钥材料，按仓库规则不入库；如需补齐应在运行时临时生成到临时目录，或由 CI 注入）。
- 宿主 UI 尚未接线「按源确认自签证书并持久化」：目前所有调用方都构造默认 `strict` 策略，行为等价完全严格校验。

## 接入所需最小改动（不含协议变更）

本切片不需要新的协议号、flow/view 操作码或清单 schema 字段，原因是例外源集合可直接由既有 `PluginGrant.origins` 推导。宿主接线仍需以下三步，建议由拥有 `lib/ui/state/app_state.dart` 的主线切片完成：

1. 从已批准 `PluginGrant` 取插件网络源集合，作为 `approvedOrigins`。
2. 新增宿主侧「该源使用自签证书」的用户确认记录（持久化在宿主设置，按插件 id + 精确源），默认全空。
3. 会话键映射到插件（`<pluginId>#session`）后构造 `HostTlsExceptionPolicy.forSessions` 并调用 `transport.updateTlsExceptionPolicy`；撤销时传回 `strict`。

若后续要求「清单声明即自动放行自签证书」，那属于权限模型变更，需要新协议号与 schema 字段，宜在 `1.21` 合并后按 `1.22` 切片处理。
