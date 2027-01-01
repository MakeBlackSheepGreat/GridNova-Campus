# 架构总览（2026-12-24）

> 本文是现行架构入口，按当前实现记录现状，规划能力不写成已实现。代码基线：`main` `e957a3b`（2027-01-02：`flutter test` 1775/1775、`analyze` 无问题；`docs/` 曾记录的 `da896fd`／779 项为历史基线）。本批已落地默认校本模块/预置发现源移除、授权生命周期收敛、来源隔离写回与 `purgeData` 清理等现行改动；更细的历史审计见[新版架构评审](plans/ARCHITECTURE_REVIEW.md)（其内容为审计时点基线，不代表当前待办），插件设计约束见[插件化架构](PLUGIN_ARCHITECTURE.md)，默认应用边界见[产品与插件边界](PRODUCT_EDITION.md)，重构历史与验收记录见[总计划](plans/README.md)。

## 四层结构

| 层 | 职责 | 主要落点 | 约束 |
| --- | --- | --- | --- |
| 1. UI 层 | 主壳、页面、弹窗、输入与布局 | `lib/ui/`（主壳与页面、`lib/ui/state/` 的 AppState 分片、`lib/ui/widgets/`） | 通过状态、插件槽位和运行时结果读取能力；遵守[布局规则](layout-rules.md)；不内置学校规则、域名或抓取解析 |
| 2. 通用核心层 | 与学校无关的数据、存储、同步、平台与更新底座 | `lib/core/`、`lib/data/`、`lib/school/`（通用学校档案模型与注册表，无校本默认值）、`lib/sync/`、`lib/platform/`、`lib/update/`、`lib/debug/`、`lib/fetch/adapter.dart`（中性 `FetchBundle` 契约）、`lib/mcp/`、`lib/plugins/plugin_kernel.dart`（编译期内核、槽位与开关） | 不包含学校名称、域名、认证/抓取/校历规则；档案只接受外部插件声明，空表不回落默认学校；加密保险库、旧数据兼容与密钥门禁见 [DATA_COMPATIBILITY.md](DATA_COMPATIBILITY.md) |
| 3. 通用插件能力层 | 插件运行时、SDK、市场、Agent、浏览器与通用内置模块 | `lib/plugins/runtime/`（声明式 flow/视图、HostBroker、授权/会话/存储、后台调度、写回事务）、`lib/plugins/sdk/`、`lib/plugins/marketplace/`、`lib/plugins/agent/`、`lib/plugins/browser/`、`lib/plugins/contracts/`、`lib/plugins/modules/`（课表、AI 助手、内置浏览器、学习组织、外观、更新、调试等通用模块） | 对 UI 提供稳定槽位/接口；对外部插件只暴露受控宿主能力；权限、签名、会话隔离与写回事务由宿主掌握 |
| 4. 独立第三方插件层 | 独立仓库签名发布的声明式插件（含校本能力与社区扩展） | 独立插件仓库的 `.gnplugin`/catalog；当前验证对象 `cn.swust.campus-v2`（如 `third_party/swust_plugins_repo/plugins-v2/`） | 不携带任意 Dart/ArkTS/原生库/脚本；经宿主商店/离线 zip 验签、授权、安装、更新、回滚、停用与卸载，默认不进入主干源码 |

依赖方向：UI → 通用核心层 / 通用插件能力层；通用插件能力层 → 通用核心层；独立第三方插件通过宿主运行时与 HostBroker 使用通用插件能力，不直接访问 UI、保险库或宿主文件系统。

## 现状要点

- **内置模块与外部插件分属两套机制**：编译期 `PluginKernel` 负责通用内置模块、槽位、依赖图、串行异步生命周期与 `pluginFlags` 显隐；外部声明式插件由 `PluginStoreService`、`PluginMarketplace`、`ExternalPlugin` 负责验签、安装、更新、回滚、启停、页面与流程运行（见 [ADR-004](adr/0004-plugin-kernel-p2.md)、[插件架构](PLUGIN_ARCHITECTURE.md)）。
- **普通插件授权与同步写回**：安装/更新确认写入 `install` 用途授权（`permissionsConfirmed` 默认 `false`，Agent 安装不写授权）；管理页提供「启用运行授权 / 撤回授权」；外部页面/`onLoad` 无授权时显示非阻塞提示并引导到管理页，旧版 page/run 记录继续兼容；停用与回滚按当前激活版本范围收敛授权（同范围保留、范围变化清理旧记录），卸载与用户显式撤回清除授权；`sourceSync` 在有效授权、`data.write` 校验与逐源 dryRun 预览通过后直接提交写回；后台 `background.sync` 只复用有效授权。
- **声明式运行时 v2 已覆盖的能力**：页面/动作/表单/验证码、插件独立存储、`settings.entry`、`ai.tool`、`background.sync`、`data.read`、`ui.navTab`、`sourceSync`、`school.profile`、dialog/sheet/calendar/collection/groupedCollection/manage/actionRow/formSheet、`data.write` 与持久会话恢复等；逐日期切片与协议见 [PLUGIN_RUNTIME_V2.md](PLUGIN_RUNTIME_V2.md)、[PLUGIN_SDK.md](PLUGIN_SDK.md) 与 `docs/acceptance/v2-*.md`。`school.profile` 只承载外部插件的通用档案数据，随启停/更新/卸载注册或清理，主干不内置任何学校；`calendar` 等组件属于通用宿主运行时能力，不代表任何校本插件的成绩、考试、学分、校历或综合页已与 v5.1.1 对齐；校本插件完成度见 [SWUST_V511_PARITY_PLAN.md](plans/SWUST_V511_PARITY_PLAN.md) 与验收记录。
- **来源隔离的学业数据**：`PlanCourse`/`PlanRequirement` 带可选 `sourceId`，`VaultDocument.profilesBySource` 按宿主 `sourceId`（含插件身份）保存学籍快照；`Repository.merge`、保存失败回滚、`SyncDocumentCheckpoint`、删除来源与备份/迁移路径均按来源保留或清理，空快照不覆盖已有数据，旧库无来源条目保持兼容；详见 [DATA_COMPATIBILITY.md](DATA_COMPATIBILITY.md)。
- **旧版保险库兼容投影**：`pdfPlan`/`sources`/`campus` 继续按原始 JSON 往返保存；`lib/data/legacy_vault_view.dart` 为 `data.read` 快照提供只读归一化视图（旧培养方案课程与成绩匹配计数、旧来源配置、脱敏认证状态），不写保险库或插件状态，不输出 Cookie、原始手机号、学号与姓名。旧 Cookie 无服务端有效期，按 D-32 规则不可转成持久会话；插件按自身来源规则采用旧方案的动作仍待插件实现，边界见 [PLUGIN_SDK.md](PLUGIN_SDK.md)。
- **默认包的校本模块与预置市场源已移除**：基线 `da896fd` 曾在 `appPlugins` 默认注册内置兼容模块 `swustLegacy`、在 `PluginMarketplaceConfig.defaults` 预置一个校本 AtomGit 发现源；本批已移除 `swustLegacy` 注册与源码、将默认发现源改为空列表，并清理首页/设置中的旧过渡特判。默认包按纯核心边界只注册通用内置模块；发现源由用户在插件商店显式添加 GitHub/AtomGit 仓库链接（自动定位 `catalog.json`，兼容 raw 清单地址），或通过「导入压缩包」离线安装签名 `.gnplugin.zip`。
- **AI 与浏览器**：AI 页签由 `AiChatPage` 提供（DeepSeek 风格对话页），`AgentWorkbenchPage` 承载 BYOK 工作台；Agent 具有宿主安全管线 H0–H5、无文件/Shell/进程工具、逐次写确认；内置浏览器使用系统 WebView（Android/iOS/macOS/Windows），Linux 与 HarmonyOS 尚为降级页，受控 CDP 仍为宿主离线/诊断基础（见 [AGENT_RUNTIME.md](AGENT_RUNTIME.md)、[AGENT_SECURITY.md](AGENT_SECURITY.md)、[BUILTIN_BROWSER.md](BUILTIN_BROWSER.md)、[BROWSER_CDP.md](BROWSER_CDP.md)）。

## 当前状态与边界（2026-12-24）

- **本批已落地**：默认 `swustLegacy` 与预置校本发现源移除（默认无发现源，用户在插件商店粘贴 GitHub/AtomGit 仓库链接自动定位 `catalog.json`，兼容 raw 清单地址或离线导入签名包）；授权生命周期收敛（安装/更新确认写授权，停用/回滚保留同范围授权并清理变化范围，卸载/显式撤回清除授权，后台仅复用有效授权）；`sourceSync` 在有效授权与 dryRun 后自动写回；`purgeData:true` 清理市场侧 `data/<id>/` 与显式 `pluginStateDirectory` 下的真实 `plugin_state/<id>/`，并校验 pluginId、路径与符号链接（见 [PLUGIN_MARKETPLACE.md](PLUGIN_MARKETPLACE.md)）；`planCourses`/`planRequirements`/`profilesBySource` 按宿主 `sourceId` 隔离，覆盖删除来源、回滚、备份/迁移与检查点路径（见 [DATA_COMPATIBILITY.md](DATA_COMPATIBILITY.md)）。
- **后续与未对齐边界**：`v5.1.1` 对齐矩阵仍为后续推进项，以 [SWUST_V511_PARITY_PLAN.md](plans/SWUST_V511_PARITY_PLAN.md) 为状态源、[SWUST_V511_PARITY_MATRIX.md](plans/SWUST_V511_PARITY_MATRIX.md) 为 2026-12-28 第二十轮台账（352 条，107 已具备 / 237 部分 / 8 缺失）、[SWUST_V511_TEST_VECTORS.md](plans/SWUST_V511_TEST_VECTORS.md) 为算法对拍依据；当前不把成绩、考试、学分、校历、综合页等校本插件能力表述为已与 v5.1.1 对齐或已验收，`cn.swust.campus-v2` 工作树已推进到 `.80` 与独立 `.82` auth 切片，但链头尚未合并、未正式签名，设备证据只覆盖 `.77`/`.79`，真实登录后同步与设备验收仍待补。真实账号与真实登录后同步仅按验收边界记录，通用底座未完成 D 项见 [SWUST_V2_RUNTIME_GAPS.md](plans/SWUST_V2_RUNTIME_GAPS.md)。

## 历史对照

- 插件化重构前的单体结构说明已归档至 [archive/pre-plugin-2026-12/ARCHITECTURE.md](archive/pre-plugin-2026-12/ARCHITECTURE.md)，仅作迁移对照。
- 重构阶段与逐轮证据见 [plans/README.md](plans/README.md) 的进度表与 [docs/acceptance/](acceptance/)；旧 12 阶段整改基线冻结在 [archive/campus-remediation-2026-12/README.md](archive/campus-remediation-2026-12/README.md)。
