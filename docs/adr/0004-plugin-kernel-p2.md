# ADR-004：P2 插件主干内核与宿主契约

- 状态：已接受并落地（2026-12-22）
- 适用：`lib/plugins/plugin_kernel.dart`、`lib/plugins/host_capabilities.dart`、生产开关的保险库接线
- 相关：[P1 运行时基线](0001-external-plugin-runtime.md)、[威胁模型](../security/threat-model.md)、[P2 验收记录](../acceptance/P2-kernel.md)

## 背景

P1 前的内核只做同步全量重挂：没有依赖环检测，没有按依赖顺序安装，选项变化会导致无关插件的贡献和 disposer 一起重建；写 FlagStore 失败时内存覆盖值已先改，生命周期异常也缺少统一回滚；生产 `appPlugins` 只使用内存存储。P2 要在保持旧 API 可用和现有页面装配不变的前提下，建立后续业务迁移可依赖的宿主契约。

## 决策

### 1. 依赖图与求解

- 构造时收集父子树与显式 `requires`，校验 id 与选项 id；未知依赖、自依赖、父子隐式顺序与显式依赖冲突形成的环记入结构化失败。
- 对可求解节点执行稳定拓扑排序：依赖和父节点先于依赖者，兄弟按树声明顺序；`activationOrder` 公开用于诊断。
- 有效节点须满足：无结构失败、自身与祖先启用、全部 `requires` 有效且安装成功。安装失败的节点其依赖者不安装并写 `blockedReasons`，不把依赖者本身伪装成安装异常。
- `isEnabled` 是只读 O(1) 查询，不再递归求依赖。`failures`、`blockedReasons`、`unavailableReason(id)` 提供分层诊断。

### 2. 串行增量生命周期

- `setEnabled/setOption/resetOverrides/useStore/detachStore/close` 进入 Future 队列串行执行；连续快速开关按提交顺序完成，不交叉执行异步钩子。
- 旧 `GridPlugin.install/onEnabled/onDisabled` 与声明式同步回调保持兼容；异步插件覆盖 `onEnabledAsync/onDisabledAsync`，声明式糖新增同名异步参数。默认异步桥接只调用同步钩子一次。
- 首次装配只 `install`；由关到开或依赖恢复时依次 `install → onEnabledAsync`；停用时逆拓扑顺序执行 `onDisabledAsync → 该插件 disposer 撤销`。`close()` 等待全部异步释放，`dispose()` 兼容同步调用并触发同一条清理路径。
- 选项变化只重装该插件，不触发其 `onEnabled/onDisabled`，不影响无关插件；槽位贡献按最终拓扑顺序稳定返回，防止重装改变导航顺序。
- 安装、启用失败或依赖重装失败时，撤销该插件贡献、命令、监听与 disposer，并撤下不再有依赖的已启用插件。单个 disposer 或停用钩子异常记入 `warnings`，继续清理其他资源。
- `install` 只接受轻量同步注册；异步资源放入启用/停用钩子。`PluginInstaller` 绑定插件作用域，离开安装/活动态后写入槽位、注册命令/监听或请求服务会失败。

### 3. 开关持久化与回滚

- `FlagStore` 保持 `read()` 同步、`write()` 异步的接口。内核先写新覆盖，成功后才替换内存值并协调；写入抛错时内存、槽位和旧持久值保持原样。新增可选 `defaults` 形成「用户覆盖 > 宿主默认 > ToggleSpec 默认」优先级，`resetOverrides` 写空后回落到默认；生产调试采集默认关闭不再依赖写进用户覆盖。
- `AppSettings` 增加可选 `pluginFlags: Map<String, bool>`，随加密保险库 JSON 持久化，旧文档缺失按空集合读取。它是开关覆盖的单一可信存储，不包含任何个人抓取内容。
- `AppState` 在解锁、创建、迁移恢复与备份导入后调用 `appPlugins.useStore(_VaultPluginFlagStore(this))` 载入；销毁保险库时等待解绑。锁定时保留已载入的内核内存覆盖，后续解锁重新绑定并读取加密文档。
- `_savePluginFlags` 通过 `Repository.updateSettings → Vault.save` 提交，失败恢复旧设置并返回失败，适配器抛错交回内核；两层都保持原子回滚。应用版本不因新增可选字段提升文档 schemaVersion。

### 4. 类型化命令、事件与宿主服务

- 安装句柄新增 `registerCommand<A,R>(id, handler)`；内核 `invokeCommand<R>(id, [arguments])`。命令 id 在整个内核唯一，参数与返回值运行时校验，处理器异常包装成 `PluginException`，停用即撤销。
- 安装句柄新增 `publish/onEvent<T>`，宿主可 `publishEvent(topic, payload:, sourceId:)`。事件在宿主广播流上同步派发，主题精确匹配、payload 类型过滤，监听回调异常记 `warnings` 不影响其他监听；订阅随插件 disposer 自动取消。
- 新增 `HostCapability`（`storage.namespace`、`network.request`、`browser.session`、`notifications.local`）、`HostPermissionRequest`、`HostGrant` 与 `HostServiceRegistry`。插件只能取得宿主已提供、自己声明且获批的能力服务；未声明、未授权、类型不匹配均隔离为该插件安装失败。
- `HostGrant.fromApproved` 显式构造已批准集合，`allows(cap, origin:)` 与 `approvedOrigins(cap)` 供宿主网络/浏览器代理逐请求核对精确源；空授权无能力。`HostServiceRegistry.provide` 可传 `scopeFor(pluginId)`，每次解析生成插件自己的作用域对象，用于存储命名空间一类隔离；探针验证两插件写入同名键互不可见。

## 边界与后果

- **内置插件不是安全沙箱**：随包发布的内置插件与宿主同进程运行、共享 Dart 权限；能力声明与作用域服务是最小权限契约及统一代理入口，对抗恶意外部代码的隔离由 P1 声明式运行时、P4/P5 签名校验承担。P2 未改变这一点。
- P2 只建立能力声明、授权与类型化宿主服务目录；生产持久命名空间存储、真实网络/浏览器/通知代理在 P3/P8 按对应阶段接线。当前新增测试覆盖的是目录授权、源范围与作用域实例隔离，不表示这些后端已经可用。
- 纯 Dart 内核不引用任何具体业务页面或数据仓储；业务域契约与插件服务迁移归 P3。P1 外部运行时保持独立，不与 `GridPlugin` 混淆。

## 验证

详见 [P2 验收记录](../acceptance/P2-kernel.md)：旧内核 5 条、P2 内核契约 19 条、生产保险库开关 2 条均通过，相关静态分析无问题；全量 Flutter 571 条中 567 通过，4 条失败为既有欢迎页文案/通知页 Material 断言问题并已归类。三折叠/平板正式 UI 验收仍归 P11。
