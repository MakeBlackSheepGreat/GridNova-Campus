# 内置浏览器

内置浏览器是核心原生插件 `browser`，不是外部跳转占位。

## 打开策略

- 默认（系统初始化）：普通 HTTP(S) 链接使用内置浏览器。
- `BrowserLinkLauncher.open(context, uri)` 统一处理仓库、反馈、发行版、开源许可等链接。
- 内置浏览器页面右上角始终有「用外部浏览器打开」按钮；外部浏览器不可用时给出提示。
- 设置 → 浏览器 → 默认打开链接 可切换内置（默认）或外部。
- 单条链接可传 `preferBuiltIn: true` 声明优先内置；非 HTTP(S) 的 tel/mailto 等交系统外部处理。
- 设置保存到本地加密保险库 `browserOpenMode`，旧保险库缺省时回退 `builtIn`。

## 实现与平台

- 页面：`lib/plugins/browser/in_app_browser_page.dart`。
- 原生插件：`lib/plugins/modules/browser_plugin.dart` 注册根插件 `browser` 并贡献设置分组。
- **使用系统 WebView**：Android 使用系统 `android.webkit.WebView`（`webview_flutter` 4.14.1）；iOS/macOS 使用系统 `WKWebView`（`webview_flutter_wkwebview`）；Windows 使用系统 Microsoft Edge WebView2（`webview_flutter_windows` 1.3.2，需要系统已安装 WebView2 Runtime）。
- Linux（WebKitGTK）与 HarmonyOS（ArkWeb）尚未接入嵌入式系统 WebView；当前这两个平台打开内置浏览器时显示明确降级页，保留地址与外部浏览器按钮；不会静默假装已完成嵌入。Windows WebView2 初始化失败时同样显示错误并可切换外部浏览器。
- WebView 只导航 http/https；file/content/javascript 等 scheme 被拦截，可由系统处理的 scheme 尝试交外部应用。

## 验证

- `test/browser_link_policy_test.dart`：默认内置/用户外部/单链接优先策略；内嵌内容渲染与右上角外部按钮；无 WebView 平台降级页与外部按钮；默认方式持久化与非法值拒绝。
- `test/plugin_descriptor_test.dart`：真实 browser 原生插件存在，旧的 browser.* 幽灵子项不再存在。