# 平台支持

> 2026-12-24 核对。当前仓库包含 `android/`、`ios/`、`ohos/`、`windows/`、`linux/`、`macos/` 平台工程；跨平台发布与构建矩阵见 [.github/workflows/release.yml](../.github/workflows/release.yml) 与 [CI.md](CI.md)，发行包命名见根 README「下载与平台」表。平台能力的权威核对矩阵为 [PLATFORM_CAPABILITY_MATRIX.md](PLATFORM_CAPABILITY_MATRIX.md)（2026-12-23 核对）：Android 是当前唯一完整实现自有平台桥的目标；iOS/HarmonyOS 的提醒、系统日历、桌面组件与应用内更新安装仍为未实现/降级状态，属于非阻塞后续项；课表、加密保险库、AI、插件市场与内置浏览器策略等 Dart 共享能力跨平台可用。

## 构建与运行

- **Android**：`flutter build apk --debug` / `--release`；本机 SDK、JDK 与网络环境问题见 [BUILD_NOTES.md](BUILD_NOTES.md)；模拟器安装、截图、UI 树与 logcat 流程见 [ANDROID_EMULATOR_RUNBOOK.md](ANDROID_EMULATOR_RUNBOOK.md)。
- **桌面与移动平台**：使用标准 Flutter 构建命令（`flutter build windows|linux|macos|ios|hap`）与 CI 工作流；CI 固定 Flutter `3.44.9`（Dart 3.12.2），平台差异、已知限制与构建依赖见 [CI.md](CI.md)。
- **HarmonyOS**：`ohos/` 为 Flutter OHOS 工程；构建与验收方式见 [CI.md](CI.md)、[ANDROID_EMULATOR_RUNBOOK.md](ANDROID_EMULATOR_RUNBOOK.md) 中记录的本机工具链说明及 `.github/workflows/` 中对应工作流。设备验收只使用合成数据。

## 内置浏览器与平台 WebView

Android 系统 WebView、iOS/macOS WKWebView、Windows WebView2 已接入；Linux（WebKitGTK）与 HarmonyOS（ArkWeb）尚未接入嵌入式系统 WebView，当前显示明确降级页并保留外部浏览器入口。详见 [BUILTIN_BROWSER.md](BUILTIN_BROWSER.md) 与 [BROWSER_CDP.md](BROWSER_CDP.md)。

## 历史资料

早期「多平台构建指引」（四目标平台、OHOS 目录尚未生成等描述）已归档至 [archive/pre-plugin-2026-12/PLATFORMS-build-guide-early.md](archive/pre-plugin-2026-12/PLATFORMS-build-guide-early.md)，仅作构建排查参考；其中过期断言以本文与平台能力核对矩阵为准。
