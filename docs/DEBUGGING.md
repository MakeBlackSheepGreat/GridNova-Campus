# 调试与设备排查

> 2026-12-24 核对。外置前的校本登录/抓取调试工作流已归档至 [archive/pre-plugin-2026-12/DEBUGGING-legacy-workflow.md](archive/pre-plugin-2026-12/DEBUGGING-legacy-workflow.md)，仅作历史参考；当前调试以 Android 模拟器 Runbook、UI 树与 logcat 为主。

## 包与数据隔离

- debug 包：`cn.gridnova.campus.debug`；release 包：`cn.gridnova.campus`。两者 applicationId 不同，可同时安装且数据目录独立。
- 调试页面只在调试构建可见；`DebugRecorder.enabled` 同时要求 `kDebugMode` 且内置插件 `debug.fetchCapture` 启用。`fetchCapture` 在 `lib/plugins/app_plugins.dart` 的 `_defaultOverrides` 中默认关闭，调试面板位于 `lib/debug/debug_page.dart`，抓取记录器位于 `lib/debug/debug_recorder.dart`。
- 抓取记录为明文 HTTP 往返与 Cookie 信息，等价于短期会话凭据：只在本机调试使用，调试结束清空，不提交、不外传、不写入验收文档。

## 推荐流程（Android 模拟器）

按 [ANDROID_EMULATOR_RUNBOOK.md](ANDROID_EMULATOR_RUNBOOK.md) 操作：AVD `gridnova_api36`、SDK ADB、`flutter build apk --debug`、`adb install -r`、force-stop/start、`android layout` / `android screen capture` 与 logcat。

- Flutter 页面文字在 `android layout` 中通常出现在 `content-desc`，按文字点击使用 `desc=` 选择器；找不到时读取 `center` 坐标再用 `adb shell input tap`。
- 崩溃与异常：`adb logcat -d -t 200 '*:E'`，筛选 `FATAL EXCEPTION|AndroidRuntime|flutter`；同时确认 `topResumedActivity`。
- 插件授权/会话/写回问题：对照 [plugin-action-consent 验收](acceptance/plugin-action-consent-2026-12-24.md) 与[架构评审](plans/ARCHITECTURE_REVIEW.md) 的授权、隔离检查项；涉及真实账号/真实教务数据仅在用户授权的本机环境手工验证并记录覆盖边界。
- 持久化与升级问题：先查看 [DATA_COMPATIBILITY.md](DATA_COMPATIBILITY.md) 与 [TESTING.md](TESTING.md) 的旧保险库夹具回归，再在隔离包/隔离模拟器上复现；不要为排查问题清空真实用户数据。

## 相关文档

- [测试体系](TESTING.md) · [构建笔记](BUILD_NOTES.md) · [平台能力核对矩阵](PLATFORM_CAPABILITY_MATRIX.md) · [Android 模拟器 Runbook](ANDROID_EMULATOR_RUNBOOK.md)
