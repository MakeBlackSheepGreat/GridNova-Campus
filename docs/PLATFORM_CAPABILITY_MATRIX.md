# 平台能力核对矩阵（2026-12-23）

> 范围：仅核对仓库自有原生实现与 Flutter 共享能力；不代表设备真机验收。检查方法：`lib/platform/platform_bridge.dart` 的 `cn.gridnova.campus/platform` 调用与方法、`android/app/src/main/kotlin`、`ios/Runner`、`ohos/entry/src/main/ets` 自有源码。

## 结论

Android 是当前唯一完整实现自有平台桥的目标；iOS 与 HarmonyOS 目前主要运行 Flutter 共享层，仓库内未找到对应 `cn.gridnova.campus/platform` 的自有 MethodChannel 处理器或桌面组件源码。此前把这些能力笼统描述为“多平台已支持”不准确；对外应表述为“核心课表/加密保险库/Flutter UI 跨平台，提醒/系统日历/桌面组件/应用内更新安装按平台逐步接入”。

| 能力 | Android | iOS | HarmonyOS | 证据/说明 |
| --- | --- | --- | --- | --- |
| 课表、调课、冲突、空闲查询、ICS/图片导出 | 已实现（Dart 共享） | 已实现（Dart 共享） | 已实现（Dart 共享） | `lib/data`、`lib/ui` 与平台无关 |
| 本地加密保险库/备份 | 共享 + 各平台密钥存储 | 共享 + 各平台密钥存储 | 共享 + 各平台密钥存储 | `lib/data/crypto.dart`、`device_key_store.dart` 与插件 |
| AI BYOK / 统一工作台 / 插件市场 / 内置浏览器策略 | Dart 共享；系统 WebView 已接入 | Dart 共享；系统 WKWebView 已接入 | Dart 共享；ArkWeb 暂降级外部打开 | `lib/ui/agent_workbench_page.dart`、`lib/plugins/browser/*` |
| 内置浏览器系统 WebView | Android WebView 已接入 | iOS/macOS WKWebView 已接入（macOS 同列） | 未接入 ArkWeb，降级外部打开 | Windows 桌面另有 WebView2；Linux 尚未接入 WebKitGTK |
| 平台桥 `cn.gridnova.campus/platform` | 已注册并处理 | 本次源码核对未找到自有处理器 | 本次源码核对未找到自有处理器 | `PlatformBridge.kt`；`ios/Runner` 仅见 App/Scene Delegate；`ohos/entry/src/main/ets` 仅见 EntryAbility/Index/插件注册 |
| 通知权限、本地/定时提醒、精确闹钟、开机重排、电池优化白名单 | 已实现 | 未在自有源码找到实现 | 未在自有源码找到实现 | Android `ReminderScheduler/ReminderQueue` 与 Manifest 权限 |
| 系统日历导出/清空/权限 | 已实现 | 未在自有源码找到实现 | 未在自有源码找到实现 | Android `CalendarExporter.kt` |
| 桌面组件快照/更新 | 已实现 | 未在自有源码找到实现 | 未在自有源码找到实现 | Android `CampusWidgets.kt` |
| 实时活动/Live Updates | 已实现/平台探测 | 未在自有源码找到实现 | 未在自有源码找到实现 | Android `PlatformBridge.kt` `liveUpdate*` |
| 应用内下载/安装更新（Android APK） | 已实现 | 不适用（打开发行页） | 当前为降级/外部流程 | `PlatformBridge.kt` `installUpdate`；更新页说明 |

## 对齐优先级

1. **P0 提醒能力**：iOS 接入 `UNUserNotificationCenter` 或可靠通知插件并补齐桥接；HarmonyOS 通过 EntryAbility 注册同一 MethodChannel，接入通知授权、本地提醒与重排。未接入时 Dart 层应明确显示“当前平台尚未接入系统提醒”，而不是静默成功。
2. **P1 系统日历**：iOS EventKit、HarmonyOS Calendar Kit 或等价能力；未接入时保留 ICS 导入导出作为通用可用路径。
3. **P2 桌面组件**：iOS WidgetKit、HarmonyOS Form Kit；复用现有 `updateWidgets` 快照协议，先定义跨平台快照 JSON 契约再分别实现。
4. **P3 可选增强**：实时活动、自更新安装属于平台特有增强，不阻塞基础课表可用性。

## 验收门（后续实现时）

- 每个平台增加 MethodChannel 方法级测试或原生单元测试，并在真机/模拟器验收记录中标注构建号、系统版本、合成数据。
- Dart 层在桥接不支持时返回可解释的降级状态，不把异常吞成成功。
- 在 README/平台文档中只声明已实际接入并有测试证据的能力。

## 2026-12-23 范围决定（用户授权“能做就做，不能做就算了，不强求”）

- 当前可验证且已完成的平台能力：Android 自有平台桥（提醒/系统日历/桌面组件/应用内更新安装）、Windows WebView2、Android/iOS/macOS 系统 WebView。
- iOS 与 HarmonyOS 的自有平台桥需要对应 Xcode/HarmonyOS 构建与真机环境才能可靠编译和验收；当前环境不具备该验证条件，因此不写入未经验证的原生桥代码，避免破坏现有构建。
- iOS/HarmonyOS 的提醒/系统日历/桌面组件/实时活动保持“未实现/降级”状态，属于非阻塞后续项，不强行推进，不影响基础课表、AI 工作台、插件市场与内置浏览器策略的跨平台 Flutter 共享能力。
- Dart 层对 PlatformBridge 仅在 Android 启用，不支持平台返回安全降级值，不会静默成功。
