# ADR-003：鸿蒙内置浏览器以原生 ArkWeb 宿主为基线，受控 CDP 仅用于调试

- 状态：已接受（2026-12-22；P1 探针范围）
- 适用平台：HarmonyOS / ArkWeb；Android WebView 在 P8 做同构适配
- 相关：[总计划](../plans/README.md) P8、[验收记录](../acceptance/P1-probes.md)、[ADR-001](0001-external-plugin-runtime.md)

## 背景

内置浏览器需要极简 UI、系统 WebView 低内存、站点会话、Agent 交互取数与一致性标识。现有 Flutter 主应用在 `ohos/entry/src/main/ets/pages/Index.ets` 用 `FlutterPage` 嵌入；主工程 `ohos/build-profile.json5` 配置 compatible SDK 5.0.5(17)、target SDK 26.0.0，本机 Flutter 为 3.44.9+ohos-1.0.0。

在写生产浏览器前必须确认当前鸿蒙模拟器上 ArkWeb 可以渲染、可被宿主调试发现、CDP 核心域可用，并识别浏览器标识与真实视口差异。P1 使用独立工程 `prototypes/p1_runtime/ohos_arkweb_probe/`，未改动主应用页面，也未读取用户数据。

## 决策

1. **平台原生 ArkWeb 为鸿蒙端引擎**：使用 `@kit.ArkWeb` 的 `Web` 组件与 `webview.WebviewController`。P1 已实测独立 ArkUI 页面直接承载 ArkWeb 成功。P8 优先采用「原生 ArkUI 浏览器页 + 类型化宿主桥」，Flutter 侧只传会话、导航与结构化结果；平台视图内嵌只是备选，须另行验证生命周期与键盘行为。此边界让浏览器实现不绑死 Flutter 插件版本。
2. **调试面默认关闭**：探针调用 `WebviewController.setWebDebuggingAccess(true)` 获取证据；SDK 注释明确该开关有安全风险，建议发布版不使用。生产仅在 debug 诊断构建中开启，release 关闭，且不把 CDP 端口暴露到局域网或公网。P8 的 Agent 浏览器工具调用宿主桥，由宿主裁剪成导航、DOM/可访问性快照、点击、输入、读取指定 XHR/fetch 响应等工具；原始 CDP 不直接交给模型、插件或网页。
3. **设备调试走临时 HDC 转发**：由设备内 DevTools socket 发现目标页面，通过 `hdc fport tcp:<本地端口> localabstract:<socket>` 绑定回环，用后按完整规则删除；不修改全局 hdc 状态或其它转发。
4. **WebView 与 Flutter 的桥接放在 P8 首项**：验证原生页面启动、返回、会话保持、回调跨线程与错误码，再实现 UI。若原生页方案在体验或集成上失败，回退平台视图探针；两者都未改变声明式插件与 CDP 代理边界。
5. **BrowserProfile 是宿主能力而非站点欺骗开关**：UA、Client Hints、Accept-Language、视口、DPR、时区、平台与触控能力按设备/站点模板保持一致。P1 实测暴露的默认 UA/平台/触控差异说明「原样透传设备值」不足以得到一致配置；P8 要逐项验证可配置范围与真实站点兼容性。标识配置不用于代破验证码或绕过访问控制。

## P1 实测环境与结果

| 项 | 实测值 |
| --- | --- |
| 本机 HVD | 仅一个：`Mate XT2`，deviceType `triplefold`，deviceModel `PHEMU-FD03`，HarmonyOS 7.0.0(26.0.1)，API 26.0.1，x86_64，4 GB RAM，镜像子路径 `system-image/HarmonyOS-7.0.1/phone_all_x86/` |
| 三折叠屏幕 | 硬件报告单屏 1136×2232 / 1136×2232 / 1056×2232，双屏 2128×2232 / 2048×2232，三屏展开 3184×2232，density 480；归档 `Mate XT2.ini` 与实测 DMS 窗口尺寸一致 |
| HDC 目标 | `127.0.0.1:10100` TCP Connected；探针运行期间首进程 PID 32207 |
| 探针包 | `cn.gridnova.probe.p1`，独立于正式 `cn.gridnova.campus`；使用本机 DevEco Studio 工具链构建 debug HAP，8 秒余完成，未配置签名仍生成可安装的 unsigned HAP 到模拟器 |
| 渲染证据 | 探针启动后显示标题、`p1-arkweb-ready`、合成按钮与两行合成课表；截图存于本地 `build/p1_evidence/p1_screen.png`（未纳入版本控制） |
| 调试发现 | `/proc/net/unix` 有 `@webview_devtools_remote_32207`；回环转发后 `/json/version` 返回 HTTP 200，Protocol-Version 1.3，Browser `Chrome/144.0.7559.59`；`/json` 发现一个 resource 页面，标题匹配探针 |
| Runtime | `Runtime.enable`、`Runtime.evaluate` 读取 `window.__GN_PROBE__` 成功：标题匹配、合成表格 rows=2、language `zh-CN`、平台 `Linux x86_64`、UA 见下 |
| DOM | `DOM.enable`、`DOM.getDocument`、`DOM.querySelector(#probe-button)`、`DOM.getOuterHTML` 返回预期按钮标签 |
| Input | 通过 `Input.dispatchMouseEvent` 发送 mouseMoved、mousePressed、mouseReleased；随后 Runtime 读取按钮结果由待点击变为 `p1-button-clicked` |
| Network | `Network.enable` 后 Runtime 执行异步 `fetch(data:application/json,...)`，收到 requestWillBeSent、responseReceived、dataReceived、loadingFinished；`Network.getResponseBody` 返回 `{"ok":true}` 且非 base64 |
| 默认标识 | UA 为 `Mozilla/5.0 (Phone; OpenHarmony 7.0) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36  ArkWeb/7.0.0.117 Mobile`（含两个空格原样）；viewport `[1062,677]`、dpr=3、`navigator.maxTouchPoints=0`；resource 页设置 Cookie 后 `cookieVisible=false` |
| 证据文件 | 脱敏方法摘要和结果在 `build/p1_evidence/cdp_result.json`；保留的源码可重复构建与测试 |
| 清理 | 测试后已 force-stop 并卸载 `cn.gridnova.probe.p1`，删除临时转发与探针 build/.hvigor 生成物；模拟器保留正式应用 `cn.gridnova.campus`，未改其数据 |

`setWebDebuggingAccess`、`Web` 的 `src/controller/incognitoMode`、`WebviewController` 来自本机 DevEco SDK 类型声明与在线官方文档《使用 DevTools 工具调试前端页面》核对。P1 未运行完整站点 HTTPS、验证码、支付、下载、文件选择、定位等高权限路径。

## P1 标出的风险与 P8 必验项

- **系统 UA 与形态不一致**：三屏展开后 CSS 视口为 1062×677（约 1062dp 宽），UA 仍标 Mobile/Phone，触控点数报告 0。P8 必须提供设备/平板/桌面模板并验证 `Web` 可用的 UA/Client Hints 等接口；未能设置的项在宿主工具层注明，不做虚假声明。
- **Cookie 与会话隔离**：resource 页面不展示 Cookie。P8 要用本地合成 HTTPS 测试源验证 Cookie 持久、分区、无痕、清除、登出；探针禁止位置、摄像头、文件等未确认权限。
- **网络与响应读取范围**：已验证 data URL fetch 的 CDP 事件与响应体读取；真实 HTTPS XHR/fetch、跨域、重定向、缓存、大响应、二进制/编码与流式响应仍需验证。若 `Network` 的某项不可用，回退为 `Runtime.evaluate` 读取页面公开数据或同源 fetch 的宿主适配器，并记录能力矩阵；不假设全量 Chrome CDP 行为一致。
- **内存与稳定性**：P1 只确认可运行，没有性能基线。P8 要测冷启动、单/多标签页、后台驻留和退出释放；目标值在测量后确定。P1 未依赖 `Page.captureScreenshot`，避免已知挂起风险；最终 UI 截图由 `uitest screenCap` 采集。
- **Flutter 集成**：原生 ArkWeb 页与现有 Flutter 页之间的桥接、返回手势、焦点、键盘、折叠切换留到 P8；P1 不修改正式入口。
- **发布门**：release 构建中关闭调试开关并验证应用进程没有 DevTools 调试 socket；只允许显式诊断构建开启并记录审计。

## 后果

鸿蒙端浏览器和 Agent 取数有可运行的 ArkWeb/CDP 基线，可在 P8 沿宿主桥和 BrowserProfile 展开；Flutter 与原生页的集成成本被显式留作 P8 先导验证，不影响 P1 的运行时与清单决策。声明式插件不直接依赖 WebView 的内部实现。
