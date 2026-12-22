# P2 插件主干内核验收记录

- 日期：2026-12-22
- 范围：`lib/plugins/plugin_kernel.dart`、`lib/plugins/host_capabilities.dart`、`lib/plugins/app_plugins.dart`、`lib/data/vault.dart` 插件覆盖字段、`lib/ui/state/app_state.dart` 保险库绑定
- 数据：仅合成插件、临时目录、内存密钥库与合成保存失败；未接触真实账号、课表、成绩或设备数据
- 决策依据：[ADR-004](../adr/0004-plugin-kernel-p2.md)

## 1. 实现交付

| 能力 | 落点 | 说明 |
| --- | --- | --- |
| 依赖图求解 | `PluginKernel._buildOrder / _computeDesired` | 父子与显式 requires 稳定拓扑排序；缺依赖、自依赖、环与安装失败隔离 |
| 串行异步生命周期 | `_enqueue / _reconcile / _deactivate` | 连续开关串行；异步启用、停用、disposer；`close` 等待；失败回滚 |
| 增量重装 | `setOption` 协调路径 | 只重装目标插件，保持槽位拓扑顺序，无关插件不重建 |
| 真实持久化 | `AppSettings.pluginFlags` + `AppState` 绑定 | 开关覆盖写入加密保险库，重新打开恢复，保存失败双层回滚，旧文档默认空 |
| 默认值层 | `PluginKernel(defaults:)` | 用户覆盖 > defaults > 声明默认；生产抓取调试默认关闭不污染用户覆盖 |
| 类型化命令 | `PluginInstaller.registerCommand / invokeCommand` | 参数/返回值校验、处理器异常包装、全局 id 唯一、停用撤销 |
| 类型化事件 | `publishEvent / publish / onEvent` | 同步广播、主题与 payload 类型过滤、异常记账、监听自动取消 |
| 宿主能力 | `HostCapability / HostGrant / HostServiceRegistry` | 声明+授权双重校验、精确源范围、按插件作用域服务、默认无授权 |

## 2. 自动化验证

### P2 重点门禁（工作区根目录）

```powershell
flutter analyze --no-pub lib/plugins test/plugin_kernel_test.dart test/plugin_kernel_p2_test.dart test/plugin_vault_flags_test.dart
flutter test --no-pub test/plugin_kernel_test.dart test/plugin_kernel_p2_test.dart test/plugin_vault_flags_test.dart --reporter compact --timeout 20s
```

2026-12-22 实测：

- 静态分析：`No issues found!`。
- 测试：**26/26 通过**，其中旧 `plugin_kernel_test.dart` 5 条、新 `plugin_kernel_p2_test.dart` 19 条、`plugin_vault_flags_test.dart` 2 条。
- 依赖与隔离：验证逆序声明仍依赖优先安装/启用、逆序停用、环/自依赖/缺失依赖隔离、安装失败阻断依赖者、依赖重装失败撤下既有依赖者、onEnabledAsync 失败回滚、disposer 异常不阻断。
- 生命周期与并发：验证连续 `setEnabled(false/true/true)` 串行只产生一次真实停用与一次末次启用；选项变化只重装一个插件且贡献顺序稳定；`close` 等待异步停用与异步 disposer。
- 持久化：验证写入失败时内存值、槽位与旧持久值保持；恢复后重装生效；defaults 优先级与 reset 回落；useStore/detachStore；真实 AppState 在创建、关闭、重新初始化后恢复保险库 pluginFlags；模拟 Vault.save 抛错时内核与文档都保持旧值；调试抓取默认关闭。
- 命令与事件：验证类型化调用与错误包装、命令全局唯一与失败回滚、停用撤销、同步事件类型过滤、跨插件发布订阅、监听异常只记 warnings、停用取消订阅。
- 能力边界：验证按源精确匹配、未声明/未获批/类型不符都在安装期隔离失败；两个插件通过作用域工厂获得独立存储命名空间视图，同名键互不可见。

### 全量 Flutter 回归

命令：`flutter test --no-pub --reporter expanded --timeout 30s`，日志保存于本地忽略目录 `build/p2_full_test.log`。

结果：**571 条中 567 通过、4 失败**。4 条失败与本次 P2 修改无关，单独运行同样复现：

1. `test/app_test.dart` 三条欢迎/首屏用例断言旧说明标题「开始前请读完这份说明，它关系到你的数据安全」；工作区 HEAD 的 `lib/ui/welcome_page.dart` 已无该文案，两个相关文件本次均未修改。
2. `test/notification_page_status_test.dart` 一条触发现有 Flutter 框架断言：`ListTile` 位于带背景的 `DecoratedBox` 下导致 ink splash 不可见；本次未修改通知页。

这些既有失败保持未修复并如实记录，不把它们算作 P2 通过。P1 的 9 条运行时探针仍随全量套件通过。

### 全量静态分析

命令：`flutter analyze --no-pub`。结果 1 条既有 info：`lib/ui/campus_hub_page.dart:216` 使用已弃用的 `onReorder`；本次未修改该页面。P2 涉及文件与测试的定向分析无任何问题。

## 3. 证据与边界

- 修改范围不含任何具体业务页面/仓储 import 进入内核；`lib/plugins/plugin_kernel.dart` 只依赖 `dart:async`、`flutter/foundation.dart` 与 `host_capabilities.dart`。现有生产树继续使用原 `appPlugins` API，设置页与更新检查调用点无需改写。
- 未在鸿蒙模拟器重新安装 HAP 进行本 P2 的设备验收：P2 为纯 Dart/Flutter 内核与保险库设置逻辑，尚无新增原生通道；最终应用装配、三折叠/平板 UI 仍按 P11 验收。后续 P3 迁出页面时每个业务域再补设备证据。
- 内置插件仍属受信同进程代码，能力目录不是对抗恶意内置插件的强沙箱；生产持久命名空间后端、实际网络/浏览器/通知代理仍待 P3/P8。P4/P5 继续负责外部包签名与安装事务。
