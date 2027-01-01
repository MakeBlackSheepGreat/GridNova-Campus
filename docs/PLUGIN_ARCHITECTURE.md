# 插件化架构

> 2026-12-27 更新。现行分层入口见 [架构总览](ARCHITECTURE.md)；现状审计、授权打断点与优先级见[新版架构评审](plans/ARCHITECTURE_REVIEW.md)；产品边界见[产品与插件边界](PRODUCT_EDITION.md)。

格新校园的插件体系位于四层架构中的「通用插件能力层」与「独立第三方插件层」：通用插件能力由主干提供，外部插件通过签名声明式包分发并由宿主受控执行。

## 1. 两套插件机制

| 机制 | 运行位置 | 适用范围 | 关键实现 |
| --- | --- | --- | --- |
| 编译期内置插件（`GridPlugin` / `PluginKernel`） | 随主包编译 | 课表、AI 助手、内置浏览器、学习组织、外观、更新、调试等通用模块，以及临时兼容模块 | `lib/plugins/plugin_kernel.dart`、`lib/plugins/app_plugins.dart`、`lib/plugins/modules/` |
| 外部声明式插件 | 独立仓库签名包，宿主解释执行 | 学校适配、校历规则、教务同步、社区扩展等可选能力 | `lib/plugins/runtime/`、`lib/plugins/marketplace/`、`lib/plugins/sdk/` |

两套机制共享稳定 id、槽位与权限词表，安装路径与信任级别分开；外部包不携带任意 Dart、ArkTS、原生动态库或通用脚本。ADR 记录：[ADR-001](adr/0001-external-plugin-runtime.md)、[ADR-002](adr/0002-plugin-manifest-v1.md)、[ADR-003](adr/0003-harmony-arkweb-cdp.md)、[ADR-004](adr/0004-plugin-kernel-p2.md)。

## 2. 内置插件内核

- 树形声明：`gridModule` / `gridFeature` 描述模块与子功能，支持 `requires` 依赖图、`options` 两级开关（`<pluginId>.enabled` 与 `<pluginId>.option.<optionId>`）；有效值随祖先链与依赖计算，生产开关持久化到保险库 `settings.pluginFlags`（`FlagStore`）。
- 生命周期与故障隔离：`install` 做轻量声明；`onEnabled`/`onDisabled`/异步 disposer 按插件归属登记与撤销；`install` 失败、依赖缺失/成环、异步启用失败只阻断自身或依赖者，并记入 `failures`/`warnings`。这些是进程内异常隔离，不构成安全沙箱。
- 槽位与贡献：`Slots` 覆盖 `navTab`、`route`、`settingsSection`、`homeCard`、`timetableOverlay`、`aiTool`、`syncStep`、`migration`、`startupTask`、`platformAction`、`ai.tool`、`background.sync` 等；UI 读取槽位与内核状态，不直接 import 业务模块。
- 命令、事件与服务目录：P2 补齐类型化命令/事件、宿主服务目录与能力声明；P3 起外壳与导航页已通过槽位装配。早期「三层模型」与迁移顺序草稿已被 ADR-004 与[总计划](plans/README.md)取代，不再作为验收依据。

## 3. 外部声明式插件运行时

- **制品与信任**：`.gnplugin` 为 UTF-8 canonical JSON 包（manifest、flows、views、README 等），支持确定性打包、SHA-256、Ed25519 发布者签名、发布者信任（TOFU）与 catalog@2 字段校验；导入方式包括商店发现源与离线 `.gnplugin.zip`。打包期只校验文件集合、清单与宿主兼容，声明式 flows/views 由宿主装载器（`lib/plugins/runtime/plugin_package_bridge.dart`）在安装、启用与运行时校验；`lib/plugins/sdk/` 只依赖 `contracts/`，不再引用 `runtime/`。协议与边界见 [PLUGIN_SDK.md](PLUGIN_SDK.md) 与 [PLUGIN_MARKETPLACE.md](PLUGIN_MARKETPLACE.md)。
- **清单与视图/流程**：manifest v2 声明页面、路由、设置贡献（`settings.entry`）、导航贡献（`ui.navTab`）、AI 只读工具（`ai.tool`）、后台任务（`background.sync`）、`source.adapter` 与无 flow/view 的 `school.profile` 通用学校档案；views 使用 v2 组件 AST（panel/divider/metric/progress/badge/tag/segmentBar/segmented/collapsible/collection/groupedCollection/manage/actionRow/formSheet/dialog/sheet/calendar/bars 等），flows 使用声明式操作码（HTTP 请求/会话、RSA/AES 预处理、提取/断言、`map_records`、`parse_table`、`data.write` 写回等）。逐日期切片记录见 [PLUGIN_RUNTIME_V2.md](PLUGIN_RUNTIME_V2.md) 与 [PLUGIN_SDK.md](PLUGIN_SDK.md)。宿主协议当前为 `1.21.0`（`kHostProtocolVersion`，定义在 `lib/plugins/contracts/host_version.dart`）：1.6.0 引入控件动作/变量绑定与 `actionFollowUps`/`actionReloadOnLoad`，1.7.0 新增 `collection` 间距与排序菜单文案/tooltip/勾选/accent 配置、页面根列表 `listPadding`、`tag` 视觉参数与 `styledText.fontSize` 覆盖，1.9.0 新增跟随 `Theme.colorScheme` 的语义色调 `hero`（强调卡填充/渐变/文字），1.12.0 新增 `row`/`styledText`/`metric` 的节点级 `disableTextScaling` 固定字号（父节点关闭后其子树继承），1.13.0 新增语义文字色 `heroSecondary`/`heroTertiary`（`onPrimaryContainer` 分别以 0.72/0.55 叠加 `primaryContainer`，可用于 `styledText.color`、`tag.tone` 等色调位，且 `tag` 前景色与底色分开推导）与 `divider` 的 `orientation`/`direction`、`height`（1..240，竖线必填）、`tone`/`toneField`、`alpha` 参数（横线缺省仍为 1px `outline` 35%，竖线按 `thickness` 固定宽度、不参与 `row` 的 `Expanded`），1.14.0 新增 `groupedCollection.showControls`（默认 `true`；`false` 时只隐藏维度分段控件与二级筛选 chips，分组标题/组内合计/`initialExpanded`/item 列表保持渲染，分组维度固定取 `defaultDimension`），1.15.0 新增 `group_rows` 的明细聚合 `detailField`/`detailAs`（成员行普通文本字段按输入顺序拼接，`detailSeparator` 缺省 `、`、`skipEmpty` 缺省 `true`）与 `groupedCollection` 的 `sumDecimals`（0..4，缺省 1）、`sumTrimZeros`（缺省 `false`）、`summaryTemplate`（支持 `{{count}}`/`{{sum}}`/`{{sumOf.<field>}}`/`{{group}}`，声明后组头右侧只渲染这一条文本），1.16.0 允许 `row.flex` 取 `0` 表示该槽位按内容取自然宽度、不参与剩余空间等分（用于下拉选择 + 累积标签 + 眼睛开关这类必须单行的紧凑控件），新增 `toggle.iconOnly`（只渲染眼睛图标，`label` 转为无障碍提示），并把 `warm` 色调与 `pages.<id>.background: warm` 从固定暖米色改为跟随主题种子色；1.20.0 新增 `school.profile`，档案随启用插件注册、停用/更新/卸载移除，宿主不提供任何校本默认值；1.21.0 新增 `table_classify`/`parse_timetable_table` 通用表格识别与课表解析、`select.maxWidth` 宽度上限；均向后兼容，缺省渲染与既有版本一致，依赖新字段的包须声明对应 `hostRange` 下限，字段细节见 [PLUGIN_SDK.md](PLUGIN_SDK.md) 的「主题跟随语义色调 hero」「节点级固定字号 disableTextScaling」「语义次级文字色与通用分隔线」「分组列表可选过滤控件 groupedCollection.showControls」「分组合计紧凑格式与合并组头 summaryTemplate」「紧凑单行控件与主题跟随 warm 色调」「school.profile 通用学校档案贡献」小节。
- **宿主边界（HostBroker）**：外部流程只能通过宿主代理访问网络、Cookie 会话、`data.read` 快照、数据写回、日历与插件存储；权限按能力与精确 HTTPS origins 批准，密钥与 Cookie 不暴露给插件变量、trace 或日志。
- **后台任务状态**：`background.sync` 的运行阶段、步骤进度与错误码由宿主 `PluginBackgroundTaskRegistry` 写入 `plugin_tasks/tasks.json`，不进入插件可写目录；`FlowStepObserver` 只暴露步骤位置与插件声明的步骤 id。贡献可选 `mode: light|full`，调度器每插件每轮只跑一个到期档位且轻量优先，失败按指数退避（`attempts`/`nextAttemptAt` 持久化），每轮按已安装集合清理卸载残留。
- **授权与生命周期**：商店安装/更新确认写入 `install` 用途授权；管理页提供「启用运行授权 / 撤回授权」；同一插件、发布者、来源身份与权限/源快照不变时，停用再启用与同范围回滚复用授权；来源身份经 `pluginSourceIdentity` 归一（本地安装包一律 `local://bundle`），换包文件名不算范围变化；停用与授权范围变化只挂起运行会话并保留加密记录，发布者变化、卸载与切换保险库才清除；AI 权限保持独立确认；后台任务校验有效授权后才运行。授权模型的后续收敛与当前取舍见架构评审 §6。
- **数据与写回**：写回走 dryRun 预览与事务提交，保存失败回滚；`DeclarativePage` 通过 `DeclarativeActionSource`（`user`/`onLoad`/`onTick`/`followUp`/`autoRun`）向宿主传递真实触发来源，其中 `autoRun` 承接页面级只读自愈声明（`pages.<id>.autoRun`：条件成立时自动执行一次已绑定的只读动作，写回类一律拒绝、失败静默），插件数据或 seed 无法伪造；显式点击普通写回在授权、`data.write` 与预览通过后直接提交，不再弹逐次「确认写回」；`onLoad`、`onTick`、自动后续写回以及绑定到 `onLoad`/`onTick` 的 `sourceSync` 被拒绝，同名显式点击仍按真实来源执行。其他成功动作触发的 `onLoad` 自动刷新与显式登录同步链分离：自动刷新只能只读更新，不能借 `followUp` 进入 `sourceSync` 写回组，也不能覆盖用户成功结果或 `StatusLabel/Tone`；仅用户明确触发的登录→同步链保留 `sourceSync` 自动编排。`planCourses`/`planRequirements` 与 `profilesBySource` 已按宿主 `sourceId` 隔离，空快照不覆盖、旧库无来源条目保留、删除来源与备份/检查点回滚同步清理或恢复，见 [DATA_COMPATIBILITY.md](DATA_COMPATIBILITY.md)；`plugin_state/<pluginId>`、`plugin_sessions.sbk`、`plugin_store` 的路径与清理规则见架构评审 §5。插件状态文件 `plugin_state/<pluginId>/state.json` 的写入与保险库同构：临时文件 → 轮转 `state.json.bak` → 原子替换，主文件缺失或损坏时回退备份；读取在进程内按「文件戳 + 写入代次」缓存，避免一次同步反复解析同一份状态。
- **会话与登录**：宿主 `IoSessionNetworkTransport` 按 `pluginId#session` 隔离 Cookie；持久会话把服务端明确设置 `Expires`/`Max-Age` 的 Cookie 原样保存，并在插件已授权的精确源范围内保存登录页签发的会话级 Cookie（按宿主 TTL 上限截断、记录里标 `sessionOnly`），都写进设备绑定加密文件 `plugin_sessions.sbk`；恢复先进入待验证态并经 `session_activate.verifyExisting` 复核。会话身份（`pluginSessionFingerprint`）只覆盖插件 id 与发布者密钥：安装来源、版本号与权限快照都不参与，因此正常升级、回滚与换安装包文件名不会丢登录态；来源与权限分别由授权记录和逐请求源白名单把关。记录比对结论分三态（恢复 / 挂起 / 清除），`pluginSessionFields` 同时输出 `authBlockReason` 与 `authBlockedText`，界面据此说明「需重新确认权限」而不是笼统的「尚未登录」。

## 4. Agent 与内置浏览器

- **BYOK Agent**：OpenAI/Anthropic/DeepSeek 适配器、统一循环、预算/取消、流式 SSE、DeepSeek 深度思考、工具调用、会话历史与图片理解已接入；AI 页签由 `AiChatPage` 提供，`AgentWorkbenchPage` 保留 BYOK 工作台。密钥只存本机安全存储（`DeviceAgentKeyVault`），不进入模型上下文、日志或插件包。详见 [AGENT_RUNTIME.md](AGENT_RUNTIME.md)。
- **宿主安全钩子**：H0–H5 管线覆盖输入闸门、固定提示词预设、上下文/工具参数/工具结果与输出检查，失败关闭；H6（草稿/安装前审核）与生产语义分类器、持久审计仍待补齐。详见 [AGENT_SECURITY.md](AGENT_SECURITY.md) 与 [威胁模型](security/threat-model.md)。
- **PTC 与浏览器**：PTC 受限 JSON 程序沙箱与合成闭环已实现，真实浏览器工具、模型生成闭环与生产装配未完成；内置浏览器使用系统 WebView，受控 CDP 仅绑定回环用于宿主诊断，详见 [PTC_SANDBOX.md](PTC_SANDBOX.md)、[BUILTIN_BROWSER.md](BUILTIN_BROWSER.md)、[BROWSER_CDP.md](BROWSER_CDP.md)。

## 5. 当前边界与残留（2026-12-24）

- 基线 `da896fd` 的默认包曾注册内置兼容模块 `swustLegacy` 并预置一个校本 AtomGit 发现源；本批已移除 `swustLegacy` 注册与源码、将默认发现源改为空列表（用户显式配置来源，旧用户已保存来源保留），默认包恢复 [PRODUCT_EDITION.md](PRODUCT_EDITION.md) 的纯核心入口；P4 剩余首页/设置入口收口继续。
- 外部插件仍需走签名、权限确认与受控宿主能力，禁止把任意原生代码、脚本或私钥纳入插件包；真实账号/真实教务数据仅限用户本机手工冒烟，自动化与设备验收使用合成夹具。
- 发布前需继续补齐的验证包括：授权/切换/回滚/权限扩大/后台无授权、清除/保留数据卸载、多来源写回、会话过期与损坏、真实双版本更新/回滚实机，以及默认构建无校本名称/域名/模块/默认源的发布扫描等；清单见架构评审 §9。

## 6. 相关文档

- [架构总览](ARCHITECTURE.md) · [新版架构评审](plans/ARCHITECTURE_REVIEW.md) · [重构总计划](plans/README.md) · [产品与插件边界](PRODUCT_EDITION.md)
- [插件 SDK](PLUGIN_SDK.md) · [插件市场](PLUGIN_MARKETPLACE.md) · [声明式 flow v2](PLUGIN_RUNTIME_V2.md) · [布局规则](layout-rules.md) · [测试体系](TESTING.md)
