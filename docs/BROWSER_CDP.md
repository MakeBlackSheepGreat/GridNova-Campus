# 浏览器配置与受控 CDP 基础（P8 离线检查点）

- 状态：P8 进行中。离线浏览器配置模型与仅回环 WebSocket 的 CDP 客户端已实现；真实 ArkWeb 原生桥、页面工具、Cookie/会话隔离、release 调试端口关闭验证未完成。
- 实现：`lib/plugins/browser/browser_profile.dart`、`cdp_client.dart`；测试 `test/browser_profile_cdp_test.dart`（6 条）。
- 背景：[P1 ArkWeb/CDP 探针](acceptance/P1-probes.md) 已在 Mate XT2 的独立 ArkUI 页面证明安装、截图、Runtime/DOM/Input/Network CDP 可用；本轮客户端测试使用本地合成 WebSocket 服务，不代表已连接真实 ArkWeb。

## 1. BrowserProfile

- 模型字段：id、deviceClass（phone/tablet/desktop）、UA、CH-UA 平台/版本、语言、时区、视口、DPR、maxTouchPoints；提供 `phone/tablet/desktop` 离线模板，仅作配置序列化与一致性边界，不宣称已改变真实 ArkWeb 指纹或已通过第三方风控。
- `consistencyIssues()/validate()`：检查声明字段与 UA 的 Mobile 标识、触屏点数、视口/DPR/语言/时区合法性；模板 headers 生成 User-Agent、Accept-Language、Sec-CH-UA-Mobile/Platform/Platform-Version。异常 `BrowserProfileException`。
- 与 P1 实测差异：探针实际 UA 为 Phone/OpenHarmony/ArkWeb，展开视口 1062×677、DPR3、touchPoints0；当前离线模板使用通用 Android Chrome 值，**没有在生产 WebView 应用这些字段**，也未把它们写成 P1 实测结果。

## 2. CdpClient

- `connect(endpoint)`：仅允许 `ws://` 且无 userinfo/query/fragment、主机为 127.0.0.1/localhost/::1；连接超时映射 `CDP_CONNECT_TIMEOUT`，失败映射 `CDP_CONNECT_FAILED`。不支持远程/明文 http/带令牌 URL。
- `send(method,params,timeout)`：递增 id 关联请求响应，方法名白名单形状；协议 error 映射为 `CDP_PROTOCOL_<code>`（消息截断到 300 字符）；响应超时 `CDP_TIMEOUT` 并移除挂起项；关闭/服务端断开后 `CDP_CLOSED`。
- 事件：`events` 广播流只转发带字符串 method 与对象 params 的事件，不把事件混入请求响应。
- 帧上限：默认 512 KiB，可配置；超限立即以 `CDP_RESPONSE_TOO_LARGE` 使挂起请求失败并关闭 WebSocket，非法 JSON 以 `CDP_MESSAGE_INVALID` 失败。
- 该客户端只适合宿主侧受控诊断/探针桥，不暴露给插件或模型；当前没有把来自网页的文本自动当作工具指令，也没有生产 `BrowserTool`。

## 3. 验证

- `test/browser_profile_cdp_test.dart` **6/6 通过**：三模板字段/请求头；跨字段矛盾及非法值；回环合成服务器上请求响应/事件/协议错误/本地方法校验/关闭后拦截；请求超时/服务端关闭/事件流结束；响应帧超限；非回环/带凭据查询片段端点拦截及端口关闭错误。
- `flutter analyze --no-pub lib/plugins/browser test/browser_profile_cdp_test.dart` 无问题。
- 含 P8 的全量 Flutter 回归 **618/622 通过、4 失败**，失败仍为四条既有用例；本地日志 `build/p8_full_test.log`。

## 4. 尚未完成

- 在正式 Flutter 鸿蒙应用中嵌入极简 ArkWeb 页面/原生插件，建立宿主到渲染进程的本地受控 CDP/原生取数桥；P1 的 HDC fport 外部调试路径不等于应用内 Agent 浏览器。
- 浏览器只读工具（页面快照、可见文本/表格、权限与域范围限制）、Cookie/会话隔离、用户登录/验证码交接、HTTPS 与证书策略、BrowserProfile 在真实 WebView 应用。
- release 构建中远程调试端口关闭及调试构建隔离验证，三折叠外屏紧凑/展开大屏真实浏览器 UI 验收；当前仅完成离线客户端与配置核心。

## 只读取数工具协议（2026-12-22 增补）

- `lib/plugins/browser/browser_tools.dart` 定义 `BrowserReadSession` 宿主接口（snapshot/queryText/readTable）与 `BrowserReadOnlyTools.registry(session)`，生成三个 `ReadOnlyAgentTool`：`browser.snapshot`（无参数，读取页面标题/地址/文本/标题/链接结构）、`browser.queryText` 与 `browser.readTable`（仅一个 selector 字符串）。
- 工具参数严格校验：快照不接受任何字段；查询只接受一个 trim 后非空、≤256 字符且无控制字符的 selector。返回结果 JSON 超过 256 KiB 报 `BROWSER_TOOL_RESULT_TOO_LARGE`；会话原始异常统一为固定 `BROWSER_TOOL_FAILED`，不向模型泄露底层错误或页面正文。
- `test/browser_tools_test.dart` **2/2 通过**：三项工具注册/结构化读数/空白 trim；空/超长/控制字符/多字段/类型错误、会话异常脱敏、超大结果拦截。与现有配置/CDP 测试合并 8/8。当前只有协议与合成替身测试，**尚无正式 ArkWeb BrowserReadSession 实现、没有真实页面取数或 P7 H3/H4 在浏览器工具上的生产装配**；仍不向模型开放真实网页。

### 只读 CDP 会话适配（2026-12-22 增补）

- 新增 lib/plugins/browser/browser_cdp_session.dart 的 CdpBrowserReadSession(CdpClient)：实现 BrowserReadSession.snapshot/queryText/readTable，只发送宿主固定的三个 Runtime.evaluate 脚本，returnByValue=true、awaitPromise=false；selector 先按工具契约校验再以 JSON 字符串安全嵌入 JS，不接受模型自由表达式。
- 脚本仅读取 DOM：快照截取标题/地址/文本(≤12000 字符)/标题(≤40)/链接(≤80)；文本查询与表格读取设元素与行列上限；CDP exceptionDetails 或非对象值统一映射固定 BROWSER_TOOL_FAILED，不向模型泄露原始值。
- test/browser_cdp_session_test.dart 2/2：本地合成 WebSocket CDP 服务经真实 CdpClient + 工具注册表完成快照、queryText 命中/缺失、readTable，核对只发固定表达式且 selector 正确 JSON 编码；非对象 CDP 结果报固定错误且不泄露 secret-raw，非法 selector 同步请求前零新请求。与 browser_tools_test 合并 4/4、定向分析干净；全量结果见交付汇总。
- 仍为合成 CDP 服务验证：尚未把该客户端接到正式应用内 ArkWeb；实际页面 DOM 风控、登录态隔离、CSP/脚本执行差异、交互工具与生产 P7 安全装配未验证，不向模型开放真实网页。
