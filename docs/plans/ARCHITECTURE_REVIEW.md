# 新版架构评审：现状、鉴权打断点与分阶段改进

> 评审日期：2026-12-24。代码基线：`main` 已提交 HEAD `666f21afbefd8acb736ebcfd6180bf3ec6c859f2`（下称 `666f21a`）。本文区分「HEAD 已提交基线」与「本批工作树交付（未提交）」：已提交结论均以 `git show 666f21a:<path>` 核对；本批工作树已按当前实现复核，0.1.35 已完成签名验签，设备/真实账号验收仍未执行。
>
> 审计边界：静态阅读 `lib/`、`docs/`、`test/`、`.github/workflows/`；未操作设备、真实账号、真实课表/成绩、`docs/probe/captures/` 或 `output/`；未重跑全量测试，已有测试数字只作为既有验收记录引用。
>
> 提交后核对（2026-12-24）：本文所称「本批工作树交付（未提交）」已随 `da896fd` 合入 `main`（含授权复用、`sourceSync` 直写、`plugin_session_store.dart`、写回事务与本文）；下文「工作树未提交」为审计时点表述。`da896fd` 基线保留默认注册的 `swustLegacy` 与默认校本市场源（§2 表末行）；本批已移除默认 `swustLegacy` 注册与源码、将默认发现源改为空列表并清理首页/设置旧过渡特判，同时完成授权收敛、来源数据隔离与 `purgeData` 路径清理（§7 P4 主体及 P0/P1 清理项已落地）。下文 §0–§10 相关审计描述仍指基线时点，不作为现行待办；现行实现与边界见 §0.1 与 [ARCHITECTURE.md](../ARCHITECTURE.md)。

## 0.1 四层归位与现行状态（2026-12-24）

- **UI 层**：主壳、课表/设置/AI 对话与工作台、插件商店/管理页、外部插件页面与弹窗（对应 §3.1 下半部分）。
- **通用核心层**：`AppState`、`Vault`、`Repository`、`AppSettings`、提醒/同步、平台桥与更新（对应 §3.1 上半部分）。
- **通用插件能力层**：编译期 `PluginKernel`、`PluginStoreService`/`PluginMarketplace`、声明式运行时 v2 与 HostBroker、授权/会话/存储/后台调度、Agent 与浏览器（对应 §3.1 中部）。
- **独立第三方插件层**：独立仓库签名发布的 `.gnplugin` 包及其页面/流程（如 `cn.swust.campus-v2` 0.1.35），通过宿主市场与受控能力运行，不进入主干源码。

**本批已实现（现行）**：

- **默认包与发现源**：已移除默认 `swustLegacy` 注册与源码、首页/设置旧过渡特判，默认发现列表为空；用户在插件商店粘贴 GitHub/AtomGit 仓库链接自动定位 `catalog.json`（兼容 raw 清单地址）或离线导入签名包。
- **授权与会话**：安装/更新确认写入 `install` 授权；停用/回滚按当前激活版本范围收敛授权（同范围保留、范围变化清理旧记录）；卸载与用户显式撤回清除授权/会话；外部页面无授权时非阻塞提示并引导管理页；后台仅复用有效授权；持久会话仅保存服务端显式有效期 Cookie 并以设备绑定加密文件进入待验证态。
- **数据与清理**：`planCourses`、`planRequirements` 按宿主 `sourceId` 作用域替换快照，`profilesBySource` 按来源保存学籍并保护兼容主记录；删除来源、备份/迁移、保存失败回滚与 `SyncDocumentCheckpoint` 均清理或恢复对应映射（见 [DATA_COMPATIBILITY.md](../DATA_COMPATIBILITY.md)）。`purgeData:true` 清理市场侧 `data/<id>` 与显式 `pluginStateDirectory` 下的真实 `plugin_state/<id>`，校验 pluginId、路径与符号链接，保留数据卸载不触碰 `plugin_state`（见 [PLUGIN_MARKETPLACE.md](../PLUGIN_MARKETPLACE.md)）。
- **销毁本地数据**：`AppState.destroyVault` 现经 `lib/data/local_data_wipe.dart` 按固定白名单清理保险库与备份、`plugin_store`、`plugin_state`、插件会话、`plugin_tasks`、`agent_chats`、`agent_api_key.*.txt`、`device_key.b64` 与打开计数；只处理数据根目录内的已知条目，不跟随符号链接，逐项返回结果，失败项通过 `statusMessage` 与数据管理页提示暴露。后台任务记录另由调度器每轮按已安装集合回收。

**历史基线与未对齐边界**：

- 本文 §0 摘要及 §1–§10 保留 `666f21a`→`da896fd` 审计时点记录；其中「停用/卸载/回滚仍清理授权」「默认 `swustLegacy`/默认校本源」「`purgeData` 漏删 `plugin_state`」「`planCourses`/`planRequirements`/`profile` 全局覆盖」等描述已被本批清理取代，仅作历史对照，不再作为现行待办。
- v5.1.1 对齐矩阵仍为后续推进项，以 [SWUST_V511_PARITY_PLAN.md](SWUST_V511_PARITY_PLAN.md) 为状态源、[SWUST_V511_PARITY_MATRIX.md](SWUST_V511_PARITY_MATRIX.md) 为基线快照、[SWUST_V511_TEST_VECTORS.md](SWUST_V511_TEST_VECTORS.md) 为对拍依据；`cn.swust.campus-v2` 0.1.35 仅完成签名与合成验证，真实登录后同步与设备验收未完成，当前不将成绩、考试、学分、校历、综合页等校本能力表述为已对齐或已验收。通用底座未完成项见 [SWUST_V2_RUNTIME_GAPS.md](SWUST_V2_RUNTIME_GAPS.md)。

## 0. 本批交付摘要（2026-12-24，工作树未提交；历史时点，已随 da896fd 合入）

> 历史基线说明：本节至 §10 记录 `666f21a` 基线与 `da896fd` 合入前的审计时点事实（含当时授权清理、默认校本模块/源、`purgeData` 路径与全局覆盖问题）。本批后续清理已改变这些行为；现行实现与边界以 §0.1、[ARCHITECTURE.md](../ARCHITECTURE.md) 与 [DATA_COMPATIBILITY.md](../DATA_COMPATIBILITY.md) 为准。

- **0.1.35 插件交付**：`cn.swust.campus-v2` 0.1.35 已由发布者签名并通过 `tool/plugin_sdk.dart validate` / `verify`；digest 为 `93a1998ff3bf1e5c1ac1c23b856de62199a8b7813d2761d9b005ab3800005041`，keyId 为 `ed25519:c152c23e418c28d8`，`plugin.gnplugin.zip` 四项与磁盘字节一致，签名后目录冻结。尚未做 0.1.35 模拟器/真机 UI 验收，也未做真实账号登录后的三源同步、学籍/培养方案写回或待验证 Cookie 恢复实测；0.1.34 的设备记录不能替代这些验证。
- **普通插件授权最终变动（历史时点；现行行为见 §0.1）**：商店安装/更新确认写入 `install` 用途授权（`permissionsConfirmed: true`），Agent 提案安装传 `false`，不自动授予用户权限；管理页显示「启用运行授权 / 撤回授权」；外部插件页面、`onLoad`、重建/冷启动命中授权时不再弹权限窗，无授权时显示非阻塞提示并引导到管理页；旧版 page/run 同意记录继续被 `hasRuntimeAuthorization` 兼容。当时验收边界选择在停用、卸载、回滚时清理授权；该策略已由本批授权生命周期收敛调整。
- **普通同步自动保存最终变动**：用户主动触发的 `sourceSync` 在有效授权、`data.write` 检查和逐源 dryRun 事务预览通过后直接提交写回，不再逐源弹「确认写回同步结果？」；整批结束只显示一次 SnackBar 摘要和「详情」sheet，源卡使用短状态（同步成功/同步失败/需要重新登录/未同步），只有全批实际提交成功才更新 `lastSuccessfulSyncAt`。旧 `source.adapter` 运行页点击同步后自动提交；非 `sourceSync` 的通用写回动作仍维持每次写回确认。
- **配套变动**：`background.sync` 只复用有效授权，无授权跳过且不写状态；外部导航 `ValueKey` 绑定 `pluginId/activeVersion/view/store.revision`，热更新/回滚/重装会重建页面状态；会话持久化只保存服务端明确设置 `Expires/Max-Age` 的 Cookie，纯会话 Cookie 重启后仍要求重新验证；学籍/培养方案写回与待验证会话恢复完成合成验证，D-35 后台同步/进度和 D-37 培养方案 PDF 仍待后续。

## 1. 结论摘要

1. **当前系统已经形成两层插件结构**：编译期 `PluginKernel` 负责内置模块、槽位和显隐；`PluginStoreService` + `PluginMarketplace` + `ExternalPlugin` 负责外部声明式插件的验签、安装、更新、回滚、启停、页面和流程运行。宿主边界已经具备权限源、Cookie 代理、存储命名空间、数据写回事务和安全审计的基础；仍存在两类「同名不同系统」的耦合，文档需要明确信任级别和调用入口。
2. **普通插件反复鉴权的根因是授权生命周期没有收敛到一个边界**：安装/更新确认、首次页面动作确认、源同步写回确认、停用/回滚清理授权分别处于四套路径；用户在权限、源和发布者未变化时仍会多次看到确认。已提交 HEAD 中，安装确认没有写入可复用的运行授权（`HEAD:lib/ui/plugin_store_page.dart:292-334`，`HEAD:lib/plugins/marketplace/plugin_store_service.dart:501-511`），页面/运行页首次动作需要单独确认（`HEAD:lib/ui/external_plugin_page.dart:142-201`，`HEAD:lib/ui/declarative_plugin_run_page.dart:122-186`），每次写回还要弹一次确认（`HEAD:lib/ui/external_plugin_page.dart:405-421`、`HEAD:lib/ui/external_plugin_page.dart:685-724`）。
3. **多源同步把重复确认放大为 O(源数量) 次**：`sourceSync` 按启用源串行执行，每个源的写回都调用 `_confirmWriteback`（`HEAD:lib/ui/external_plugin_page.dart:535-657`）；登录后自动执行全量同步时，同一流程会连续产生多次写回弹窗（`HEAD:lib/ui/external_plugin_page.dart:484-496`）。这直接对应「普通同步反复鉴权」的体验问题。
4. **当前目标应当是「普通操作一次授权、AI 保持逐次确认」**：安装/更新（或管理页显式启用）一次确认后，将权限、发布者、来源、插件身份和权限快照绑定为可撤回的持久授权；页面切换、停用再启用、回滚和后台同步不再重新询问。学校登录只在真实会话过期、服务端拒绝或用户主动登出时要求重新输入手机号/验证码。AI 的写动作预览与确认保留，并统一到同一宿主实现。
5. **存在会破坏用户信任的数据边界缺陷，需排在授权体验之前处理**：
   - 「清除数据并卸载」调用的 `purgeData` 删除 `plugin_store/marketplace/data/<pluginId>`（`HEAD:lib/plugins/marketplace/plugin_marketplace.dart:41-42`、`:271-274`），实际运行时 `FilePluginStorage` 写入 `dataDir/plugin_state/<pluginId>/state.json`（`HEAD:lib/ui/external_plugin_page.dart:314-322`、`HEAD:lib/plugins/runtime/plugin_background_scheduler.dart:47-52`），清除数据会漏删真实插件状态。
   - 「销毁本地数据」只删除保险库文件、备份和设备密钥并清理 `open_count`（`HEAD:lib/data/vault.dart:577-593`、`HEAD:lib/ui/state/app_state_backup_part.dart:147-164`），不会删除 `plugin_store`、`plugin_state` 和授权记录；插件数据仍留在磁盘。
   - HEAD 的后台调度器只检查 `enabled`，直接用 `PluginGrant.fromManifestApproved` 运行 `background.sync`，不校验授权记录（`HEAD:lib/plugins/runtime/plugin_background_scheduler.dart:56-99`）。停用或卸载会撤销授权（`HEAD:lib/plugins/marketplace/plugin_store_service.dart:352-373`），重新启用后在用户重新确认前就可能联网；本批工作树已补后台授权校验。
   - `Repository.merge` 对 `planCourses`、`planRequirements` 做全局整体替换（`HEAD:lib/data/repository_merge_part.dart:52-65`），没有按 `sourceId` 隔离；0.1.35 引入这三类写回后，多插件并存会产生互相覆盖风险。
6. **审计时点基线：默认包携带校本兼容内容和默认校本源（现行已移除，见 §0.1）**：`appPlugins` 曾默认注册 `swustLegacy`（`lib/plugins/app_plugins.dart:158-166`），`swust_legacy` 内含校名、校历、校园电话和 Agent 动作；`PluginMarketplaceConfig.defaults` 曾内置一个校本插件市场 AtomGit 源（`lib/plugins/marketplace/marketplace_discovery.dart:42-50`）。`docs/PRODUCT_EDITION.md` 当时记录了临时例外；本批已移除并恢复纯核心默认入口。
7. **性能与维护热点集中在巨型状态/渲染文件和全量重建**：`HomePage` 用 `IndexedStack` 常驻全部标签页（`lib/ui/home_page.dart:353-364`），UI 中有 29 处 `context.watch<AppState>()` 级别的整状态订阅；`main.dart` 把每次 `AppState` 通知都接到 `refreshHomeWidgets`（`lib/main.dart:63`），纯 UI 状态变化也会在 350ms 后重建整个 Widget 快照并调用平台桥（`HEAD:lib/ui/state/app_state.dart:128-145`）。外部插件每次 `describeActive`/`loadActive` 都重新读取并验签制品（`HEAD:lib/plugins/marketplace/plugin_marketplace.dart:280-318`、`:490-541`）。

## 2. 基线与本批交付状态

| 项目 | 已提交 HEAD `666f21a` | 当批工作树交付（da896fd 合入前历史快照） |
| --- | --- | --- |
| 插件授权 | 安装确认不入授权；首次页面动作 `ensureConsent` 写运行授权；停用/卸载/回滚 `revokePlugin`；没有安装授权复用 | 商店安装/更新确认写入 `install` 授权，`permissionsConfirmed` 默认 `false`；Agent 安装不写授权；管理页提供「启用运行授权 / 撤回授权」；外部页面/运行页无授权时显示非阻塞提示并转到管理页；当批停用/卸载/回滚均清理授权（现行已改为停用/回滚保留同范围授权、卸载/显式撤回清除，见 §0.1）；旧 page/run 记录兼容 |
| 源同步写回 | `sourceSync` 逐源调用 `_confirmWriteback`，多源即多次确认 | `sourceSync` 逐源 dryRun 后自动提交，不弹逐源确认；整批一次 SnackBar 摘要 + 详情 sheet；源卡短状态；只有全批成功才更新全局成功时间；非 `sourceSync` 通用动作仍逐次确认 |
| 后台同步 | 只检查 enabled，直接构造清单授权（安全缺口） | 调度器校验 `hasRuntimeAuthorization`，无授权跳过且不写状态；D-35 后台同步/进度仍列为未完成 |
| 会话登录 | 仅进程内脱敏会话，重启丢失；Cookie 仅在 `IoSessionNetworkTransport` 内存 | 新增 `plugin_session_store.dart`（设备绑定加密文件）与 `session_activate.verifyExisting` 流程；0.1.35 只持久化服务端明确设置 `Expires/Max-Age` 的 Cookie，纯会话 Cookie 重启后仍要求重新登录；0.1.35 尚未设备/真实账号验收 |
| 数据写回 | 覆盖 semesters/courses/sessions/grades/exams；dryRun 预览后确认；`DeclarativePluginRunner.commit` 缺少事务戳校验 | 增加 `planCourses`/`planRequirements`/`profile` 映射；`DeclarativePluginRunner` 增加状态/会话戳和空结果保护；旧 `source.adapter` 运行页自动提交；0.1.35 已签名验签，真实登录后的写回未实测 |
| 页面/版本热更新 | 外部页 `State` 没有随商店 revision 重建的 key（`HEAD:lib/ui/home_page.dart:105-113`） | `home_page.dart` 将 `activeVersion`、`view`、`store.revision` 放入 `ValueKey`，并有 `test/plugin_hot_update_navigation_test.dart` |
| 0.1.35 签名验收 | 尚无 0.1.35 签名记录 | 已签名并由 `tool/plugin_sdk.dart verify` 通过，digest `93a1998ff3bf1e5c1ac1c23b856de62199a8b7813d2761d9b005ab3800005041`、keyId `ed25519:c152c23e418c28d8`；zip 四项一致；未做 0.1.35 模拟器/真机测试 |
| 默认市场/校本模块 | 默认启用 `swustLegacy`，默认校本源 | 当批未移除（历史状态；本批已移除，见 §0.1） |

> 本批工作树改动来自并行交付，均已按当前实现核对；详细验收与未覆盖项见 `docs/acceptance/plugin-action-consent-2026-12-24.md`、`docs/acceptance/v2-0.1.35.md` 与 `docs/plans/SWUST_V511_PARITY_PLAN.md:253-259`。未提交改动不当作 HEAD 已发布结论。

## 3. 新版软件架构图

### 3.1 组件边界

```text
┌──────────────────────────── Flutter 宿主入口 main.dart ───────────────────────────┐
│ AppVersion / DebugRecorder / AppUpdateController                                  │
│ AppState (ChangeNotifier + 11 个 part 扩展)                                      │
│   ├─ Vault ── 设备密钥 + AES-GCM 保险库 + 原子备份文件                             │
│   ├─ Repository ── 课程/时段/成绩/考试/培养方案/日程的索引与合并                   │
│   ├─ AppSettings / BrowsingState / ScheduleEditHistory                            │
│   ├─ PluginStoreService ── 外部插件安装、信任、授权、更新、回滚                   │
│   ├─ IoSessionNetworkTransport ── 插件 Cookie Jar / 会话传输                       │
│   └─ PluginBackgroundScheduler ── background.sync 定时扫描                         │
└───────────────┬───────────────────────────────────────────────────────────────────┘
                │ 槽位/状态读取
┌───────────────▼───────────────────────────────┐      ┌──────────────────────────────┐
│ 内置编译期 PluginKernel (appPlugins)          │      │ 外部声明式插件 Store/Runtime │
│ timetable / aiAssistant / browser /           │      │ PluginMarketplace             │
│ appearance / update / swustLegacy / debug     │      │ PluginConsentStore            │
│ Slots: navTab / settings / aiTool / ...       │      │ ExternalPlugin               │
└───────────────────────────────────────────────┘      │ DeclarativePage / Flow       │
                                                       │ HostBroker                   │
                                                       │ Storage / Session / Calendar │
                                                       └──────────────┬───────────────┘
                                                              │ host calls
                                                              ▼
┌──────────────────────── 宿主页面与平台集成 ───────────────────────────────────────┐
│ HomePage: IndexedStack + 内建/外部分配的 navTab + 设置入口                       │
│ Timetable / AI Chat / Agent Workbench / Plugin Store / Plugin Manager           │
│ Browser WebView + CDP/Profile 离线基础 / MCP Host / Notification / Update        │
│ Vault.save() → Repository.merge() → Reminder/Calendar/Widget 刷新                │
└──────────────────────────────────────────────────────────────────────────────────┘
```

### 3.2 真实运行调用路径

#### A. 启动、解锁与后台

```text
main()
  → AppVersion.load() / DebugRecorder.init()
  → AppUpdateController 注入 AppState
  → runApp(GridNovaApp)
  → AppState.init()
      → Vault.init()（设备密钥可自动解锁）
      → Repository(Vault.document)
      → _ensureDefaults()（migrationVersion）
      → appPlugins.useStore(_VaultPluginFlagStore)
      → scheduleUpdateCheck() / rescheduleReminders()（延迟）
  → state.startPluginBackgroundTasks()
      → PluginBackgroundScheduler.start()
          → 每分钟 runDue()
          → 仅扫描已安装且 enabled 的插件
          → background.sync flow → HostBroker
          → 只写插件状态 last/status/error，不直接写保险库
```

证据：`lib/main.dart:37-73`、`HEAD:lib/ui/state/app_state.dart:279-302`、`HEAD:lib/ui/state/app_state_lifecycle_part.dart:4-41`、`HEAD:lib/plugins/runtime/plugin_background_scheduler.dart:36-129`。

#### B. 外部插件安装/更新

```text
PluginStorePage（或 Manager 导入本地 zip）
  → prepareLocalBundle / downloadAndVerify
      → 校验清单、大小、SHA-256、Ed25519 签名、宿主版本
  → 用户确认发布者、权限、精确源、摘要
  → PluginStoreService.installOrUpdate(userApproved:true)
      → _installOrUpdateCore
      → 首次发布者写入 trusted_publishers.json
      → PluginMarketplace.install/update
          → 校验候选与依赖
          → 暂存目录写入 .gnplugin / .sig.json / publisher
          → 登记 registry.json 并切换 activeVersion
      → revision.value++
  → HomePage._refreshExternalTabs() 重新读取已安装插件贡献
```

证据：`HEAD:lib/ui/plugin_store_page.dart:275-344`、`HEAD:lib/plugins/marketplace/plugin_store_service.dart:391-546`、`HEAD:lib/plugins/marketplace/plugin_marketplace.dart:129-198`、`:359-397`、`:490-541`。

#### C. 外部插件页面动作与同步写回

```text
HomePage 生成 ExternalPluginPage（当前 HEAD：固定 KeyedSubtree）
  → ExternalPluginPage._load()
      → PluginStoreService.loadActive()
      → 构造页面数据和 pluginHostContext
  → DeclarativePage 渲染
      ├─ 打开对话框/管理动作：onBeforeAction → _preflightAction
      │    → ExternalPluginPage._ensureGrant → consentStore.ensureConsent
      └─ onLoad/按钮：_runActionWithSeedChecked
           → _ensureGrant（HEAD 首次弹权限确认；后续命中指纹复用）
           → HostBroker(grants, transport, storage, calendar, session)
           → plugin.runFlow()
               → prompt / captcha / request / parse / map_records / ...
           → outputs
           → writeback:true 时：
               DeclarativeWritebackTransaction.preview()
                 → AppState.applyDeclarativeImport(dryRun:true)
                 → 深拷贝文档 → Repository.merge → 计数预览
               _confirmWriteback()（HEAD 每次弹）
               transaction.commit(confirmed:true)
                 → AppState.applyDeclarativeImport(dryRun:false)
                   → Repository.merge
                   → Vault.save()
                   → rescheduleReminders / _refreshCalendar
           → sourceSync：按启用源循环，逐源重复上面的写回确认
```

证据：`HEAD:lib/ui/external_plugin_page.dart:77-129`、`:239-421`、`:535-657`、`HEAD:lib/plugins/runtime/declarative_runner.dart:49-139`、`HEAD:lib/ui/state/app_state_import_part.dart:9-73`、`HEAD:lib/data/repository_merge_part.dart:7-235`。

#### D. 学校登录与会话

```text
插件页面登录 flow
  → prompt（手机号/密码/动态码）→ 宿主 PluginPromptDialog / _PromptDialog
  → captcha（图片验证码）→ 宿主 CaptchaDialog
  → request（CAS/JWGLXT 等 HTTPS 源）
      → HostBroker 校验 capability + origin
      → IoSessionNetworkTransport.send()
          → Cookie Jar（按 pluginId#session 隔离）
          → 自动附加 Cookie，不向插件暴露 Set-Cookie
  → session_activate 写入脱敏标识和时间
  → session_logout 清除内存 Cookie 和会话显示
  → 登录成功后的 afterLoginFullAction / afterLoginWeeklyAction 自动进入同步动作
```

证据：`HEAD:lib/plugins/runtime/declarative_flow.dart:169-200`、`:782-801`、`HEAD:lib/plugins/runtime/host_broker.dart:182-232`、`:228-284`、`HEAD:lib/ui/state/app_state_plugin_session_part.dart:13-75`。

#### E. AI 循环与写动作

```text
用户输入（AI 对话页 / Agent Workbench / 本地规则）
  → HostSecurityPipeline.checkInput（H0）
  → AgentLoop.run
      → 模型请求（OpenAI/Anthropic/DeepSeek BYOK）
      → 工具调用前 authorizeTool（H3）
      → 工具执行
          ├─ CampusAgentActionBridge → mutatesState
          │    → confirmMutation（AI 逐次确认弹窗）
          │    → AppState 写入 + ScheduleEditHistory
          └─ ExternalAgentTool → HostBroker（当前仅无权限插件工具）
      → 工具结果脱敏/封装（H4）
      → 输出检查（H5）
  → UI 状态与聊天历史落盘
```

证据：`HEAD:lib/plugins/agent/agent_loop.dart:58-88`、`:302-390`、`HEAD:lib/plugins/agent/campus_agent_actions.dart:69-106`、`HEAD:lib/ui/ai_chat_page.dart:164-230`、`lib/ui/agent_workbench_page.dart:330-394`、`HEAD:lib/plugins/agent/agent_security.dart:296-327`。

## 4. 普通权限与确认打断点清单

### 4.1 授权/登录/同步打断点

| 类别 | 页面/入口 | 触发 | 原因 | 是否重复 | 建议 | 证据（HEAD） |
| --- | --- | --- | --- | --- | --- | --- |
| 插件安装/更新 | 插件商店卡片、导入 zip | 点击安装/更新 | 展示发布者、权限、精确源、摘要；首次信任发布者 | 与运行页首次授权重复；更新时会与旧运行指纹不匹配再问 | 保留一次安装/更新确认；把确认结果写成可复用的持久授权，更新只改变版本时复用 | `lib/ui/plugin_store_page.dart:292-334` |
| 插件首次动作权限 | ExternalPluginPage / 运行同步页 | 首次页面动作、页面 `onLoad`、同步/表单动作 | 要求 `network.request`、`data.read`、`data.write` 等宿主能力 | HEAD 紧随安装确认重复；停用再启用、回滚后再次重复 | 本批已落地：安装/更新确认或管理页「启用运行授权」作为唯一授权点，无授权显示非阻塞提示并转到管理页 | `lib/ui/external_plugin_page.dart:142-201`、`lib/ui/declarative_plugin_run_page.dart:122-186` |
| 数据写回确认 | ExternalPluginPage | 每个 `writeback:true` 的输出 | 预览新增/更新课程、成绩、考试等后要求确认 | HEAD 是；`sourceSync` 每个启用源各弹一次，登录后自动同步还会连续弹 | 本批已落地：`sourceSync` 逐源 dryRun 后自动保存、整批一次摘要反馈；非 `sourceSync` 通用写回仍每次确认 | `lib/ui/external_plugin_page.dart:375-421`、`:535-657`、`:685-724` |
| 运行页写回 | DeclarativePluginRunPage | 点击「运行并生成预览」后再点「确认写回」 | 写回保险库前的显式按钮 | HEAD 与页面写回确认规则不一致；缺少状态/会话戳校验 | 本批已落地：`source.adapter` 点击同步后自动提交，补齐状态/会话戳和空结果保护；不额外叠权限弹窗 | `lib/ui/declarative_plugin_run_page.dart:270-299`、`:383-426` |
| 页面动作前置检查 | 声明式页面 v2 对话框/管理表单 | 打开表单前 `onBeforeAction` | 授权检查应在表单之前完成 | 与首次动作确认共用指纹时通常不重复；无 consent store 时会重复 | 保留检查顺序；统一到同一授权服务后移除弹窗实现 | `lib/plugins/runtime/declarative_page.dart:227-256`、`lib/ui/external_plugin_page.dart:217-227` |
| 源同步批量动作 | ExternalPluginPage 的 `sourceSync` | 登录后自动动作或用户点全量/轻量同步 | 串行执行多个源 | HEAD 为 N 个源 N 次确认；本批已消除逐源弹窗 | 本批已落地：逐源自动保存、失败继续、整批一次 SnackBar 摘要与详情 sheet；只有全部实际提交成功才更新成功时间 | `lib/ui/external_plugin_page.dart:535-657`、`lib/plugins/runtime/declarative_views.dart` 的 `sourceSync` 解析 |
| 学校登录输入 | 登录 flow 的 prompt | 登录动作、会话失效、首次登录 | 输入手机号/密码/动态码；无宿主明文凭据存储 | 进程重启会重复（HEAD）；工作树仅复用显式过期 Cookie | 登录输入只在真实会话失效时出现；跨重启用宿主加密会话存储；纯会话级 Cookie 遵循服务端策略，不人为延长 | `lib/ui/widgets/plugin_interaction_dialogs.dart:10-18`、`lib/plugins/runtime/declarative_flow.dart:169-200`、`lib/ui/state/app_state_plugin_session_part.dart:13-75` |
| 图片验证码 | flow 的 captcha | 服务端返回验证码挑战 | 需要用户识别图片 | 非重复鉴权；属于服务端挑战 | 保留；输入只进私有变量，不进 trace/output | `lib/plugins/runtime/declarative_flow.dart:420-436`、`lib/ui/widgets/plugin_interaction_dialogs.dart:21-29` |
| 插件停用/启用 | 插件管理页 | 开关 | 停用入口/页面 | 当批 `revokePlugin`（历史时点；现行停用保留同范围授权并收敛变化范围，见 §0.1） | 该历史验收边界已由本批授权生命周期收敛调整 | `lib/ui/plugin_manager_page.dart:316-322`、`lib/plugins/marketplace/plugin_store_service.dart:352-357` |
| 插件回滚 | 插件管理页 | 回滚到上一版本 | 切换 activeVersion | 当批 `rollback` 调用 `revokePlugin`（历史时点；现行保留同范围授权，见 §0.1） | 该历史验收边界已由本批授权生命周期收敛调整 | `lib/ui/plugin_manager_page.dart:374-382`、`lib/plugins/marketplace/plugin_store_service.dart:368-373` |
| 卸载与清除数据 | 插件管理页 | 点卸载/清除数据并卸载 | 删除包或用户数据不可逆 | 保留确认 | 保留二次确认；同时修复 `purgeData` 漏删 `plugin_state`，并在确认文案列出真实删除范围 | `lib/ui/plugin_manager_page.dart:104-129`、`lib/plugins/marketplace/plugin_marketplace.dart:239-278` |
| 撤回授权 | 插件管理页 | 点「撤回授权」 | 用户主动取消宿主能力授权 | 否，主动操作 | 保留；应清理运行授权、插件会话和待验证态，保留卸载数据策略的独立选择 | `lib/ui/plugin_manager_page.dart:132-141`、`lib/ui/state/app_state_plugin_session_part.dart:71-75` |
| 后台同步 | PluginBackgroundScheduler | 每分钟扫描到期 `background.sync` | 无需交互，应沿用授权 | HEAD 绕过授权校验；本批已补 `hasRuntimeAuthorization`，无授权跳过 | 后台不弹窗；必须有有效持久授权才运行，无授权时不发起网络、不写成功状态 | `lib/plugins/runtime/plugin_background_scheduler.dart:56-125` |
| 学校会话复用 | AppState + HostBroker | 页面切换、应用冷启动、同步前探针 | 使用服务端 Cookie/会话，不重复要求用户授权 | HEAD 重启后重复；0.1.35 只复用明确过期 Cookie | 三源共享同一插件会话；先静默 `session_verify/verifyExisting`，仅真实失效时弹登录；WebView 与 HTTP 会话需给出统一或明确的边界 | `lib/ui/state/app_state_plugin_session_part.dart:60-75`、`lib/plugins/runtime/host_broker.dart:182-232` |

> 上表「是否重复」保留 HEAD 对照；当批工作树已经把安装/启用授权复用和 `sourceSync` 自动保存落地，设备复验仍待执行。当批停用/卸载/回滚清理授权是该审计时点边界；现行停用/回滚保留同范围授权、卸载/显式撤回清除，见 §0.1。

### 4.2 用户数据、编辑与危险操作

| 类别 | 页面/入口 | 触发 | 原因 | 是否重复 | 建议 | 证据 |
| --- | --- | --- | --- | --- | --- | --- |
| 调课保存 | 课程详情/调课 sheet | 保存调课 | 预览影响范围、日期和冲突 | 单周无冲突也弹出，频率偏高 | 单周且无冲突改为直接保存并保留撤销；多周、覆盖或冲突时保留确认 | `lib/ui/session_edit_sheet.dart:64-158` |
| 恢复调课历史 | 调课修改历史 | 选择历史记录 | 替换当前调课 | 否 | 保留确认或改为可撤销动作 | `lib/ui/session_edit_sheet.dart:164-227` |
| 删除日程 | 日程列表左滑 | 删除 | 不可恢复 | 否 | 保留确认；提供统一撤销入口更好 | `lib/ui/event_list_page.dart:192-236` |
| 删除自定义课程 | 课程列表 | 删除 | 删除课程及全部时段 | 两个入口行为不一致：列表有确认，管理自定义课程直接删除 | 统一确认；管理页也应复用同一危险操作对话框 | `lib/ui/widgets/course_list_widgets.dart:194-220`、`lib/ui/widgets/custom_course_sheet.dart:606-621` |
| 导入课表 | 课表导入/ICS | 解析完成后导入 | 批量写入前展示预览 | 非重复鉴权；一次导入一次确认 | 保留批量预览，避免逐门课程确认 | `lib/ui/widgets/timetable_transfer.dart:140-221` |
| 从备份恢复 | 数据管理/欢迎页 | 选择明文备份后 | 覆盖数据和设置 | 否 | 保留不可逆确认；明确是否清除插件会话与插件数据 | `lib/ui/widgets/restore_backup.dart:54-78`、`lib/ui/data_management_page.dart:88-93` |
| 加密迁移导出/恢复 | 数据管理 | 打开迁移菜单/选包 | 设置迁移口令、覆盖本机数据 | 口令输入和覆盖确认是两步 | 保留口令与覆盖确认；避免对同一迁移包重复要求输入口令 | `lib/ui/data_management_page.dart:173-295` |
| 销毁本地数据 | 数据管理/欢迎页 | 点击销毁/清除 | 不可恢复删除 | 否；但当前实际删除范围不完整 | 保留二次确认；同时清理 `plugin_state`、`plugin_store`、插件会话、授权与缓存，或明确列出保留项 | `lib/ui/data_management_page.dart:298-322`、`lib/ui/welcome_page.dart:246-270`、`lib/ui/state/app_state_backup_part.dart:147-164` |
| 恢复插件默认 | 插件管理页 | 点击恢复默认 | 重置所有内置插件开关与顺序 | 否 | 保留确认；文案需说明是否影响第三方插件授权（当前不应影响） | `lib/ui/plugin_manager_page.dart:160-187` |
| 清空调试数据 | Debug 页 | 点击清空 | 删除录制快照 | 否，仅 debug | 保留；与数据管理危险操作保持相同二次确认风格 | `lib/debug/debug_page.dart:352-376` |
| 删除自定义主题 | 主题页 | 删除 | 删除本地样式 | 缺少确认但非权限 | 可提供撤销或确认；不纳入普通鉴权链路 | `lib/ui/theme_page_widgets.dart:935-945`、`lib/ui/state/app_state_preferences_part.dart:167-183` |
| 删除 AI 会话 | AI 对话抽屉 | 菜单删除 | 删除聊天历史 | 无确认；非权限确认 | 增加删除确认或最近删除；不应触发额外鉴权 | `lib/ui/ai_chat_page.dart:450-470`、`:1040-1061` |

### 4.3 系统权限与平台入口

| 类别 | 页面/入口 | 触发 | 原因 | 建议 | 证据 |
| --- | --- | --- | --- | --- | --- |
| 通知权限 | 通知设置 | 打开通知/提醒开关或点权限项 | Android/iOS 系统权限 | 保留系统提示；授权成功后不再重复弹应用级确认 | `lib/ui/notification_page.dart:133-153`、`:199-207` |
| 精确闹钟 | 通知设置 | 点精确闹钟权限 | 系统特殊权限 | 保留系统设置页跳转；状态只在页面刷新 | `lib/ui/notification_page.dart:210-220` |
| 忽略电池优化 | 通知设置 | 点电池优化权限 | 系统特殊权限 | 保留；明确这是可选可靠性设置 | `lib/ui/notification_page.dart:223-232` |
| 系统日历权限 | 通知设置 | 打开自动导出或重新导出 | Android 日历读写权限 | 保留系统授权；关闭自动更新不要求权限 | `lib/ui/notification_page.dart:558-572` |
| 安装 APK 权限 | 更新页 | 下载后调起系统安装 | 未知来源安装权限 | 保留系统安装确认；应用侧避免重复打开同一安装器 | `HEAD:lib/update/update_controller.dart:378-419`、`HEAD:lib/platform/platform_bridge.dart:428-443` |
| MCP 局域网暴露 | MCP 页 | 打开「允许局域网访问」 | 将服务从 loopback 暴露到局域网，使用一次性 token | 保留用户主动开关；可在首次开启时展示局域网和 token 说明，不在每次请求重复确认 | `lib/ui/mcp_page.dart:31-52`、`lib/mcp/mcp_host.dart:75-120`、`:205-218` |

### 4.4 AI 类确认（按用户约束保留）

| 类别 | 页面/入口 | 触发 | 原因 | 建议 | 证据 |
| --- | --- | --- | --- | --- | --- |
| AI 校园写动作 | AI 对话页 | 工具声明 `mutatesState` | 添加日程、调课、批量复习安排等写入本地数据 | 保留逐次预览确认；统一到一套 `AgentConfirmationService`，避免两个页面的对话框文案和行为分叉 | `HEAD:lib/ui/ai_chat_page.dart:193-230`、`HEAD:lib/plugins/agent/campus_agent_actions.dart:89-106` |
| AI 工作台写动作 | Agent Workbench | 同上 | 同上 | 保留；与 AI 对话页共用确认组件和撤销历史 | `lib/ui/agent_workbench_page.dart:357-394` |
| AI 插件提案/安装 | Agent Workbench | 开启安装工具后模型调用 `plugin.install_proposal` | 生成声明式插件并由本地发布者签名 | 保留宿主 H6 审核和用户确认；当前 `confirmed:true` 为固定值且页面开关默认开启，需要补提案预览、权限变更确认与持久策略说明 | `HEAD:lib/plugins/agent/agent_plugin_tools.dart:47-72`、`HEAD:lib/plugins/agent/agent_plugin_installer.dart:63-119`、`lib/ui/agent_workbench_page.dart:802-819` |

### 4.5 非鉴权弹层（不计入重复鉴权）

以下入口属于表单、选择器或结果预览，不要求权限，也不应增加鉴权确认：项目列表/课程/考试详情 sheet、课表样式与字号设置、课程别名输入、日程编辑与提醒选择器、空闲时间创建、AI 历史重命名、关于/开源许可、课表图片导出、自定义课程添加、插件商店添加发现仓库、MCP 配置复制。对应入口见 `lib/ui/widgets/`、`lib/ui/timetable/`、`lib/ui/ai_chat_page.dart:421-448`、`lib/ui/plugin_store_page.dart:346-390`。

## 5. 分领域架构分析

### 5.1 插件边界与宿主导航

**已有基础**

- 外部插件没有任意 Dart/脚本入口，清单只声明能力、精确 HTTPS 源、贡献、流程和视图；`HostBroker` 在每次 storage/data/session/request 调用时校验 capability 与 origin（`HEAD:lib/plugins/runtime/host_broker.dart:98-284`）。
- 外部包有 Ed25519 验签、摘要校验、依赖检查、循环依赖检查、暂存目录与 registry 原子切换（`HEAD:lib/plugins/marketplace/plugin_marketplace.dart:129-198`、`:399-541`）。
- 插件状态与插件商店授权分离：授权记录位于商店私有目录，插件状态在 `plugin_state`；设计方向正确。

**尚存边界问题**

1. **内置插件与外部插件的信任语义不同**：`PluginKernel` 的 `permissions`、`hostGrants`、`hostServices` 机制存在，但生产 `appPlugins` 没有给内置模块配置对应 host grant，内置模块直接通过闭包访问 `AppState`（`lib/plugins/app_plugins.dart:43-178`）。两类插件需要文档明确「编译期受信模块」「外部验签声明式插件」两条路径，权限规则分别说明，避免把内置模块的安全假设误套到外部包。
2. **主壳仍直接认识业务页面**：`SettingsPage` 直接 import 并打开 `AgentWorkbenchPage`、`PluginStorePage`、`PluginManagerPage`、`DataManagementPage`（`lib/ui/settings_page.dart:9-18`、`:41-83`、`:113-125`）；`HomePage` 保留 legacy tab id 和按标签名隐藏内置页的逻辑（`HEAD:lib/ui/home_page.dart:153-166`、`:180-195`）。这会使插件被停用或改名后入口/导航行为不一致。应把设置入口、AI 工作台和导航解析都收敛为槽位/稳定 id，移除硬编码具体页面和按显示标签去重。
3. **插件贡献与用户可见入口缺少权限摘要**：管理页展示插件名称、版本、启停，但「启用运行授权」若不展示权限/来源清单，用户无法做出知情授权。工作树新增管理页授权入口后，应在授权动作前展示或复用安装时的权限确认内容。
4. **本地生成插件签名私钥落盘位置**：`AgentPluginInstaller` 将 `signing-key.json` 直接写到 `plugin_store/agent_publisher/`（`HEAD:lib/plugins/agent/agent_plugin_installer.dart:39-54`）。它位于宿主私有目录且不在插件可读 `plugin_state`，但未使用系统安全存储/设备密钥加密。应迁移到 `flutter_secure_storage` 或设备绑定加密文件，保留旧密钥迁移回退。

### 5.2 校本遗留与产品边界

审计时点与 `docs/PRODUCT_EDITION.md` 的差异（历史基线；本批已移除默认校本模块、首页/设置旧过渡特判与默认发现源并恢复纯核心默认入口，见 §0.1）：

- `appPlugins` 默认注册 `swustLegacy`（`lib/plugins/app_plugins.dart:158-166`），且默认 `enabled=true`；`swust_legacy_plugin.dart` 贡献「成绩」「综合」、设置分组和 5 个 Agent 动作，并包含具体校本工具分组名称（`lib/plugins/modules/swust_legacy/swust_legacy_plugin.dart:148-254`）。
- `swust_campus_info.dart`、`campus_time_swust.dart`、`swust_general_requirements.dart` 含校名、校园电话、校车、节假日/通识规则。
- `PluginMarketplaceConfig.defaults` 内置一个校本插件市场 AtomGit 发现源（`lib/plugins/marketplace/marketplace_discovery.dart:42-50`），并在解码旧配置时强制保留该源（`:189-191`）。
- `HomePage` 以显示标签名匹配来隐藏内置 `academics`/`hub`（`HEAD:lib/ui/home_page.dart:153-166`），这是兼容补丁，不能替代 `contribution.id`/owner 的稳定去重。
- 现有旧保险库字段 `sources`、`campus`、`pdfPlan` 需要继续保留兼容（`HEAD:lib/data/vault.dart:29-91`、`:109-195`），但 `VaultDocument.fromJson/toJson` 当前没有通用未知字段暂存器；`docs/PRODUCT_EDITION.md:35-41` 要求的未知字段 round-trip 需要新增 `extra` 字段或显式 schema 升级，并在保存前测试。

迁移顺序建议：

1. 先把默认市场改为空列表/用户显式添加源，保留 `official-atomgit` 作为可勾选推荐源，并在首次打开插件商店时提供明确说明。
2. 将 `swustLegacy` 页面、Agent 动作、校园信息包迁出主干，作为独立插件或在外部插件包中保留；主干只保留 `VaultDocument` 旧字段原样读写和通用数据模型。
3. 删除 `HomePage` 对 `swustLegacy` 的标签特判，改用稳定 `id` 和明确优先级；若需要兼容旧插件，提供迁移映射表，停用显示文案匹配。
4. 迁移验收必须覆盖：不安装任何第三方插件时，默认导航/设置无学校入口，默认产物检索不到校名/域名/校历/名单；安装旧插件后原数据可见且不丢失；默认市场为空时仍可离线导入签名包。

### 5.3 数据、会话与同步写回

**数据边界与安全**

- 保险库使用设备密钥加密，写入采用临时文件 + 备份 + 原子替换（`HEAD:lib/data/vault.dart:525-567`）；基础可靠性好。
- 当前 `VaultDocument.fromJson/toJson` 采用固定字段白名单，未知字段会丢；这与 `docs/PRODUCT_EDITION.md:35-41` 的兼容承诺不一致，应在 schemaVersion 升级或 `extra` 容器中修复。
- `plugin_state` 是明文 JSON（`HEAD:lib/plugins/runtime/plugin_storage.dart:65-103`），位于数据目录，不受 `VaultDocument` 加密保护；它按插件命名空间隔离，但插件可以写入任意 JSON 值。当前未看到 store 写入凭据，但产品文档应明确「插件状态属于宿主可清理数据」并纳入销毁/清除逻辑。
- `purgeData` 路径与实际存储路径不一致是确定性 bug（见第 1 节）；应统一 `PluginStorageRoot` 或让 market 核心注入数据路径，写入测试验证 `清除数据并卸载` 后 `plugin_state/<pluginId>` 不存在、保留数据卸载后仍存在。
- `destroyVault` 需要清理：`plugin_state`、`plugin_store`（安装包/信任/授权）、`plugin_sessions.sbk*`、Agent 密钥/聊天历史（如属于本地数据）、缓存与 widget 快照；同时保留用户自己导出的外部备份。清理应失败关闭并给出可见结果，不能只在 `try/catch` 中静默忽略。

**会话持久化**

- HEAD 仅保存脱敏显示字段，重启后 `authState` 回到 `signedOut`（`HEAD:lib/ui/state/app_state_plugin_session_part.dart:13-75`）。本批工作树新增 `plugin_session_store.dart` 使用设备绑定加密并带 TTL/大小/来源校验，这是正确的方向。
- 0.1.35 明确只持久化服务端带 `Expires/Max-Age` 的 Cookie；纯会话 Cookie 重启后需要重新验证（`docs/acceptance/v2-0.1.35.md:68-73`）。这属于安全取舍，不能把它写成「所有重启都免登录」；如果用户目标包含服务端会话 Cookie 场景，需要单列产品决策和风险确认，不应偷偷延长过期时间。
- 需要明确的跨层会话边界：`IoSessionNetworkTransport` 的 Cookie Jar 与 `InAppBrowserPage` 使用的系统 WebView Cookie 存储互不共享（`HEAD:lib/plugins/runtime/io_session_network_transport.dart`、`lib/plugins/browser/in_app_browser_page.dart`）。当前插件用声明式 HTTP 登录，页面又用内置 WebView 打开学校入口，用户可能经历两次独立登录。应决定：统一由宿主会话代理提供 WebView/HTTP 共用会话，或在 UI 明确区分「浏览器内登录」和「同步会话」，并避免两条链路互相提示已登录。
- 会话恢复必须绑定 `pluginId + publisherKeyId + source + permission fingerprint + vaultBinding`，并与卸载、清除数据、切换保险库、撤回授权联动；本批已实现这些绑定，真实失败路径（损坏密文、缺失设备密钥、过期、越界域名）的设备/文件证据仍待补。

**写回事务**

- `DeclarativeWritebackTransaction` 在 HEAD 已有文档戳和会话戳，但 `DeclarativePluginRunner.commit` 没有；本批工作树已补齐后者（`WT:lib/plugins/runtime/declarative_runner.dart`）。建议将两者合并为一个提交实现，所有写回入口统一调用，避免一个页面校验、另一个页面漏校验。
- `sourceId` 隔离覆盖课表、成绩、考试，但 `planCourses/planRequirements` 缺少 source 归属并整体替换（`HEAD:lib/data/repository_merge_part.dart:52-65`）；`profile` 也按字段合并。0.1.35 引入这三类写回后，应先为培养方案和学籍设计来源字段/按来源快照策略，并增加多插件冲突测试。
- `AppState.applyDeclarativeImport` 的 dryRun 及回滚依靠整文档 JSON 深拷贝（`HEAD:lib/ui/state/app_state_import_part.dart:25-29`、`:41-44`），回滚字段写死；新增字段若漏入 `_restoreDocumentAfterImport` 会产生半提交状态。建议引入 `VaultDocumentSnapshot` 统一 capture/restore，或基于版本号和事务日志。
- 写回后会触发 `rescheduleReminders()` 与 `_refreshCalendar()`（`HEAD:lib/ui/state/app_state_import_part.dart:61-62`）；系统日历无权限时静默产生 `calendarWarning`。这属于合理的后台副作用，但应在同步结果页展示告警，避免用户以为全部完成。

### 5.4 UI、性能与重复逻辑

| 问题 | 代码实证 | 影响 | 改进 |
| --- | --- | --- | --- |
| 所有标签页常驻 | `HomePage` 用 `IndexedStack` 构建全部 tab（`lib/ui/home_page.dart:353-364`） | 后台标签页保留状态和 widget，但仍可能接收 `AppState` 通知 | 对非活动页使用 `TickerMode`+有界状态；按需挂载重型页面，返回时恢复滚动/表单状态 |
| 全状态订阅过多 | 29 处 `context.watch<AppState>()`，如设置、通知、MCP、日历、课表样式等 | 任何 `notifyListeners()` 都重建多个页面/弹层 | 用 `context.select` 精确切片或拆分 `ScheduleNotifier`/`SettingsNotifier`/`PluginNotifier` |
| Widget 刷新无条件触发 | `main.dart:63` 把每个 state 通知接到 `refreshHomeWidgets`；`app_state.dart:128-145` 350ms 后序列化整个仓库并调用平台桥 | UI 浏览状态、弹层状态变化也会触发小组件重算，增加主 isolate 和平台通道开销 | 只在文档数据版本或 `lastSuccessfulSyncAt` 变化时刷新；引入 `dataRevision` |
| 外部插件验签重复 | `describeActive`/`loadActive` 每次调用 `_readVerifiedPackage`，读取包和签名并验签（`HEAD:lib/plugins/marketplace/plugin_marketplace.dart:280-318`、`:490-541`） | HomePage 刷新、页面加载、管理页列表都可能触发重复 CPU/IO | 以 `(pluginId, version, digest)` 缓存验证结果；文件变更或更新时失效，缓存只存内存 |
| 文档戳 O(N) JSON | `DeclarativeWritebackTransaction._documentStamp` 对整个文档 `jsonEncode`（`HEAD:lib/plugins/runtime/declarative_runner.dart:132-135`），每次预览/提交多次调用 | 大型成绩/培养方案数据写回时卡顿 | 使用单调 `documentRevision` + 只读版本号；回滚/保存失败测试覆盖并发生变更 |
| 两套 AI 页面/配置 | `AiChatPage` 固定 DeepSeek 端点/模型并有自己的历史/偏好/确认（`HEAD:lib/ui/ai_chat_page.dart:27-53`、`:106-191`）；`AgentWorkbenchPage` 支持三提供商/协议/插件创作并有另一套配置与确认（`lib/ui/agent_workbench_page.dart:58-191`） | 模型设置、密钥入口、工具确认和轨迹展示行为分叉；用户需要知道去哪个页面 | 抽出单一 `AgentSession/AgentController` 服务：统一 provider 配置、密钥读取、历史、工具注册、安全管线和确认接口；两个 UI 只做不同布局/任务预设 |
| 两套权限/写回实现 | `ExternalPluginPage._ensureGrant`/`_confirmWriteback` 与 `DeclarativePluginRunPage._askPermission`/`_commit` 各自实现（`HEAD:lib/ui/external_plugin_page.dart:142-201`、`:685-724`；`HEAD:lib/ui/declarative_plugin_run_page.dart:122-186`、`:270-299`） | 授权指纹、会话桥、写回校验容易只修一处；runner 的 Broker 尚未接入 calendar/session（`HEAD:lib/plugins/runtime/declarative_runner.dart:166-179`） | 抽出 `PluginRunCoordinator`：统一 grant、prompt/captcha、session、dryRun、preview、commit、结果反馈；UI 只渲染状态 |
| 巨型声明式渲染器 | `declarative_page.dart` 3826 行、`declarative_views_v2.dart` 2548 行、`declarative_flow.dart` 1606 行 | 组件、数据绑定、对话框、表格、导航、缓存逻辑集中；新增控件回归面大 | 按 v2 节点类别拆文件；为渲染结果建立 golden/widget 回归；保留 v1 适配层并标记冻结 |

### 5.5 AI 架构

**成立的部分**

- BYOK 密钥使用 `DeviceAgentKeyVault`（`flutter_secure_storage`），模型请求通过统一 provider adapter；OpenAI/Anthropic/DeepSeek 设置结构清晰（`HEAD:lib/plugins/agent/agent_provider_settings.dart:150-247`）。
- `AgentLoop` 有最大步数、工具次数、超时、取消、用量统计；生产装配注入 `HostSecurityPipeline`，包含输入/输出/工具参数/结果封装（`HEAD:lib/plugins/agent/agent_loop.dart:58-88`、`:302-390`；`HEAD:lib/plugins/agent/agent_security.dart:296-380`）。
- `CampusAgentActionBridge` 对写动作要求 `confirmMutation`，并对每个写动作生成可读差异预览；AI 写动作的历史可撤销（`HEAD:lib/plugins/agent/campus_agent_actions.dart:89-186`）。
- PTC 解释器有指令/工具/迭代/时间/值大小限制（`HEAD:lib/plugins/agent/ptc_sandbox.dart:18-30`、`:105-200`），并经过安全授权。

**需要改进**

1. **合并两套 AI UI/配置**：见 5.4；同时让 `AiChatPage` 也使用统一 provider 设置，避免用户在一个页面保存 DeepSeek Anthropic 端点、另一个页面仍固定 DeepSeek 官方端点。
2. **把 AI 写确认做成宿主服务**：两个页面的 `_confirmMutation` 复制实现；应统一传入安全的 preview、撤销引用和工具调用 ID，防重复点击/并发调用导致两次确认或漏确认。确认应在工具真正执行前生效，不能只存在于 UI 回调非空判断。
3. **补齐 H6 插件安装确认**：当前 `AgentPluginInstaller.installFromProposal(confirmed: true)` 由工具直接传入，`AgentPluginTools` 没有向用户展示提案预览和权限变化；页面两个开关是页面状态（不持久）且 `_allowInstall` 默认开启（`lib/ui/agent_workbench_page.dart:75-77`、`:802-819`）。按总计划 H6「插件草稿、安装前须用户授权」的要求（`docs/plans/README.md:100`）和用户「除 AI 外」的约束，AI 安装应逐次展示 manifest/权限/签名身份并确认；开关只决定是否暴露工具，不能替代单次安装确认。
4. **PTC/提案工作流只在测试中装配**：`PluginDesignWorkflow` 没有生产调用点，生产工作台走直接 `AgentTool` 循环。若继续 PTC 路线，需要把它接入统一 AgentController 或明确降级为实验模块；不要在两个页面的说明文案中把它描述成已上线能力。
5. **AI 外部工具权限面**：`ai_chat_page` 与 `agent_workbench_page` 只加载 `manifest.permissions.isEmpty` 的插件工具（`lib/ui/agent_workbench_page.dart:196-228`、`lib/plugins/agent/agent_campus_tools.dart:66-100`），这是当前避免 AI 绕过授权的最小化做法。需要保留该约束，未来若要开放带权限工具，必须走同一 HostBroker 授权和逐次确认。

### 5.6 浏览器、MCP 与发布

- **浏览器**：`InAppBrowserPage` 使用系统 WebView/WebView2，启用 unrestricted JS 和导航委托（`lib/plugins/browser/in_app_browser_page.dart:120-165`）；`BrowserProfile`、`CdpClient`、`CdpBrowserReadSession` 目前主要是离线/测试基础，生产页面没有应用 BrowserProfile 或连接 CDP（全局搜索只看到 `browser_profile.dart`、`cdp_client.dart`、`browser_cdp_session.dart` 测试引用）。文档不能把这些写成已完成的生产能力；若启用 CDP，应坚持回环地址、会话认证和用后关闭。
- **MCP**：默认只监听 loopback，开启局域网时生成随机 token 并对请求校验 Bearer 或 query token（`lib/mcp/mcp_host.dart:75-120`、`:205-218`）；token 每次启动重新生成，符合降低长期凭据风险的设计。建议 `token` query 参数在 UI 提示中标注仅在受控环境使用，优先 Bearer。
- **发布**：
  - `release.yml` 在 `main` 和 `v*` tag 上跑 analyze、4 分片 flutter test、dart-package、Android JVM；但格式检查只在 `release.yml` 的 `dart-package` 里，`campus-checks.yml` 没有 format gate（`.github/workflows/release.yml:125-146`、`.github/workflows/campus-checks.yml:16-40`）。
  - runtime 模拟器任务只在 `workflow_dispatch` 运行且 `continue-on-error: true`（`.github/workflows/release.yml:182-204`、`:276-280`），tag 发布没有强制的设备/运行时门。
  - Android tag 必须有 `ANDROID_KEYSTORE_BASE64`，main 分支无证书时退回 debug 签名（`.github/workflows/release.yml:342-365`）；工作流注释仍提到 `android/app/gridnova-release.keystore`，但当前仓库没有该 tracked keystore（已核对 `android/` 文件列表），注释与真实密钥流程不一致。
  - Release 未生成统一 `SHA256SUMS` 资产，只提示用户自行 `sha256sum *`（`.github/workflows/release.yml:675-681`）；tag 与 `pubspec.yaml` 版本没有自动一致性检查；更新源下载的校验依赖发行资产自带 SHA-256，旧资产缺省时校验强度下降（`lib/update/update_client.dart:176-247`）。
  - 建议：把格式、静态分析、全量测试、Android JVM、至少一个模拟器 smoke 设为 tag 发布硬门；发布前校验 tag=`pubspec.version`；上传 `SHA256SUMS` 与签名状态清单；统一注释/签名文档，并把插件商店离线包的签名验签作为发布 smoke 的一部分。

## 6. 普通操作授权目标模型

### 6.1 授权对象和生命周期

建议把「宿主能力授权」与「学校登录会话」彻底分开：

- **能力授权（Consent）**：主体为 `(pluginId, publisherKeyId, source)`，权限快照为规范化 `(capability, origins)`；记录 `purpose=install/runtime`、`approvedAt`、`scope`。一次安装/更新确认或管理页显式授权写入记录。指纹变化才要求重新确认；版本号变化、页面切换、停用/启用、回滚不要求。
- **运行会话（Session）**：由宿主按插件保存加密 Cookie、会话键、服务端过期时间、发布者/来源/权限指纹、vault binding、masked identifier；不由插件页面持有密码或 Cookie。应用冷启动先静默验证，只有服务端拒绝时才显示登录/验证码。纯会话 Cookie 默认不持久化，若产品决定支持，必须单独显示风险开关和 TTL。
- **写回策略（WritebackPolicy）**：按 `(pluginId, sourceId, dataset)` 保存用户选择「自动写回」或「每次确认」。默认遵循用户目标：普通插件安装/启用授权后自动写回；高安全用户可显式开启逐次确认。任何策略都必须经过事务预览、保存失败回滚和可撤销快照。
- **危险操作（DangerousAction）**：删除保险库、清除插件数据、卸载并清数据、恢复覆盖本机备份、系统权限、APK 安装，继续保留明确确认；这些确认与授权复用互不替代。
- **AI 动作（AIMutation）**：保持每次写动作的预览和用户确认；AI 的插件安装提案增加 H6 确认。AI 不参与普通插件授权复用，避免将模型调用视为用户同意。

### 6.2 判定表

| 场景 | 是否需再次询问 | 说明 |
| --- | --- | --- |
| 首次安装插件 | 需要 | 展示发布者、权限、精确源、签名摘要；确认后可覆盖运行授权 |
| 更新插件，发布者/来源/权限快照不变 | 需要更新确认，但不重复问运行权限 | 更新确认本身是用户对制品版本的确认；权限未变时复用授权 |
| 更新插件，新增能力或源 | 需要 | 安装确认展示差异，写入新指纹；旧授权失效 |
| 同一插件再次打开页面/切页/冷启动 | 不需要 | 命中持久授权；无授权时显示拦截态和明确授权入口 |
| 停用后重新启用、回滚 | 不需要 | 保留授权，仅撤页面入口/运行时资源；显式「撤回授权」才清除 |
| 后台 `background.sync` | 不弹窗 | 有有效授权即可按启用源运行；无授权则跳过并记录可见状态 |
| 普通同步写回 | 默认不需要 | 一次授权覆盖同来源；结果统一展示，失败/取消不更新成功时间；可撤销 |
| 业务页面内请求新能力/新 origin | 需要 | 清单/授权指纹变化，显示新范围 |
| 学校登录首次/会话真失效 | 需要输入手机号/验证码/密码 | 与插件能力授权分开；`session_verify` 静默复用 |
| 显式撤回授权 | 不需要二次确认或仅轻确认 | 用户主动操作；立即清理运行授权与会话，保留数据由用户另行卸载选择 |
| 危险删除/恢复覆盖/系统权限 | 需要 | 不可逆或 OS 控制；保持明确确认 |
| AI 写动作与 AI 生成插件安装 | 需要 | 每次预览确认；H6 单次安装确认；不纳入普通授权复用 |

## 7. 分阶段优先级、依赖与验收

### P0：先修数据边界和安全缺口（最高优先级）

**依赖**：无。先于任何体验优化落地。

- 统一插件状态根目录：让 `PluginMarketplace`、`PluginBackgroundScheduler`、ExternalPluginPage、DeclarativePluginRunPage、Agent 工具使用同一个宿主 `PluginDataRoot`；`uninstall(purgeData:true)` 同时删除真实 `plugin_state/<pluginId>` 和 marketplace 数据目录，保留数据卸载不改动它。
- 扩展 `destroyVault`/「销毁本地数据」清理范围：插件状态、插件商店安装包/信任/授权、`plugin_sessions.sbk*`、Agent 密钥/历史、缓存和 widget 快照；给出每一项的结果与失败回滚/失败关闭策略。
- 后台调度器强制 `hasRuntimeAuthorization`（核对发布者、来源、权限快照、会话/存储能力），无授权时跳过并写状态；重新启用/回滚保留授权。
- 把所有写回入口统一到带 `stateStamp`/`sessionStamp` 校验的事务提交；`DeclarativePluginRunner` 与 `DeclarativeWritebackTransaction` 共用实现。
- 给 `planCourses`/`planRequirements`/`profile` 增加来源隔离；在多源并存下按 source 保留旧快照，空数据不覆盖已有值。

**验收**：

- 单元/Widget 测试覆盖：清除数据卸载后真实状态目录消失；保留数据卸载后状态仍在；销毁保险库后插件状态/商店/会话全部不可解密或不存在；后台无授权不发起网络；后台授权后只按启用源运行；两个插件同写培养方案不互相覆盖；写回中途文档/会话变更被拒绝且不半写。
- 不触碰真实设备与真实数据；如需模拟器，使用合成插件和隔离包，并按 `docs/ANDROID_EMULATOR_RUNBOOK.md` 记录。

### P1：收敛普通插件授权与同步写回（直接回应用户反对反复鉴权）

**依赖**：P0 的授权存储和后台校验必须先正确；否则复用授权会放大越权风险。

- 对外只暴露一个 `authorize` / `ensureAuthorized` 接口；安装/更新确认写入安装授权；管理页显式授权展示完整权限和来源；旧运行授权按 fingerprint 迁移兼容。
- 停用、启用、回滚不调用 `revokePlugin`；只有显式撤回、清除数据、权限/来源/发布者变更才失效。将 `revokePlugin` 从 `setEnabled(false)` 和 `rollback` 移除，必要时用 `suspendRuntime` 清内存会话。
- 写回确认改为按来源策略：默认普通同步自动写回，整轮同步完成后显示一份统一结果/详情；保留手动「每次确认」开关。`sourceSync` 不再逐源弹窗。
- 页面外部动作无授权时显示统一的「去授权」状态，不与表单/验证码弹窗叠加；授权后本次运行继续或提示重试，行为要固定并有测试。

> 历史审计时点：当批交付已经落地安装/更新授权写回、管理页启用/撤回、无授权非阻塞提示和 `sourceSync` 自动保存，当批仍按验收边界在停用/卸载/回滚时清除授权。后续本批已完成授权生命周期收敛：停用/回滚按当前激活版本范围保留同范围授权并清理变化范围，卸载与用户显式撤回清除授权（见 §0.1）；上面「停用/回滚保留授权」不再是后续待办。

**验收**：

- 合成插件从安装 → 首次同步 → 切页 → 冷启动 → 停用 → 启用 → 回滚，全程只有安装/更新确认，不再出现运行权限或逐源写回弹窗。
- 权限新增 origin、恢复旧版本权限扩大、显式撤回、清除数据四类场景分别重新授权；确认弹窗显示新权限差异。
- `sourceSync` 两源成功/失败/取消/离线/登录过期组合测试不误报「上次同步成功」；UI 只显示短状态和原始日志/详情。

### P2：学校会话复用与登录体验

**依赖**：P1 的授权模型、P0 的会话文件清理和设备密钥生命周期。

- 将 `PluginSessionStore` 正式接入 `AppState` 生命周期：解锁后恢复、锁定/切换保险库清理、卸载/撤回清理、过期清理；校验损坏密文、设备密钥缺失、目录越界和 TTL。
- 流程统一支持 `session_verify`/`session_activate.verifyExisting`；页面只展示 `authState/needsReauth/sessionRestorePending`，静默验证成功不弹登录。登录 sheet 仅在需要账号/验证码时打开。
- WebView 与声明式 HTTP 会话做架构选择：若需要共用登录，宿主提供受控 Cookie/Session 桥接并限制 origin；若不共用，页面明确显示会话所属层，避免「浏览器已登录但同步仍要求登录」的误解。
- 对纯会话 Cookie 保持当前不持久化的文档化策略，或提供单独风险开关；不得为减少弹窗而悄悄延长服务端 Cookie 生命周期。

**验收**：

- 合成服务器测试：显式过期 Cookie 冷启动恢复并静默验证；纯会话 Cookie 冷启动按要求重新登录；过期/无效/越界 Cookie 清理；登出后旧 Cookie 不再请求；切换保险库失效。
- 真实学校同步仍需在用户明确授权的真实环境单独做登录后验证，不能用合成测试替代；验收记录必须写明是否触及真实数据。

### P3：校验前端体验热点与同步一致反馈

**依赖**：P1/P2 的授权和写回入口稳定。

- 删除单周无冲突调课的额外确认；多周/冲突/覆盖保留确认。
- 统一自定义课程删除确认、插件安装/卸载确认和危险操作样式；统一恢复/导入预览摘要。
- 将同步结果、各源短状态、失败/取消/需要重新登录的反馈收口到一个 `SyncFeedback` 组件，避免逐源弹窗和重复 SnackBar。
- 对不涉及权限的表单/选择器不增加鉴权确认，保持轻量交互。

**验收**：交互回归覆盖单周/多周调课、删除课程两个入口、导入取消、备份恢复取消、网络离线/登录过期/部分源失败；全部在合成数据夹具下完成。

### P4：收口产品边界与外部化

**依赖**：P0 数据清理、P1 授权复用、P2 会话模型。

- 默认市场为空或只保留可关闭的推荐源；删除硬编码的校本插件市场默认展示策略。
- 将 `swustLegacy` 页面、Agent 动作和校园信息外置到插件仓库；默认主干不再 import 学校实现、不注册 `swustLegacy`、不携带校名/域名/校历规则。
- 旧保险库兼容：保留 `sources/campus/pdfPlan` 等旧字段原样 round-trip，并在安装对应插件后迁移；默认核心不解析、不联网。
- `HomePage`/`SettingsPage` 去掉按标签名称隐藏和直接页面 import，改用稳定 id/槽位；设置页中 AI 工作台也由 AI 插件槽位贡献或由宿主统一设置入口决定。

**验收**：

- 默认构建产物检索不到学校名称/域名/校名常量/名单；不安装外部插件时导航和设置无校本入口；默认市场为空。
- 安装外部校本插件后旧数据仍可见；停用/卸载撤下贡献且数据按策略保留；重新安装后仍可读。

### P5：AI 与发布工程化（在保留 AI 确认的前提下）

**依赖**：P0/P1 的宿主授权和确认服务；P4 不会阻塞 AI 验证闭环。

- 抽出统一 AI provider/密钥/会话/工具注册控制器，合并 `AiChatPage` 与 `AgentWorkbenchPage` 的配置与确认实现；保留 AI 写动作和安装提案的逐次确认。
- 补齐 H6：`plugin.install_proposal` 每次执行前展示提案摘要、权限/来源、签名身份并确认；开关只控制工具暴露，不代替确认。
- 明确 PTC/提案工作流的生产接线或标记为离线实验模块，更新文档避免把测试装配写成已上线。
- 发布门：`format`、analyze、全量 test、Android JVM、至少一个 runtime smoke 进入 tag 必要门；统一 Java/Flutter 版本；校验 tag 与 `pubspec.version`；生成 `SHA256SUMS`；修正 Android 签名注释与 secrets 流程；把签名插件离线导入作为 release smoke。

**验收**：AI 写动作每次都有预览确认且并发/取消不会漏确认；带权限的安装提案被 H6 阻断直到用户确认；发布 tag 流水线无格式/测试/版本不一致时不能进入 release 创建；下载页提供统一校验清单。

## 8. 迁移、风险与回滚计划

### 8.1 授权记录迁移

1. 现有 `plugin_consents.json`（v1，无 purpose）继续可读；读取时视为旧 runtime 授权。
2. 新记录增加 `purpose`/`scope`，保留 `formatVersion` 单调升级；已有旧记录能命中相同 fingerprint 时继续放行，避免升级后全量重问。
3. 停用/回滚不再删除记录；只有迁移后权限或发布者/来源变化生成不同 fingerprint，从而自然要求重新确认。
4. 写操作前先备份旧 `plugin_consents.json` 到应用内部可恢复临时文件；损坏时按未授权处理并允许管理页重新授权，不能静默放开所有插件。

### 8.2 会话与插件数据迁移

1. HEAD 没有持久会话文件，新增 `plugin_sessions.sbk` 不影响旧用户；首次启动生成空状态。失败读取按空会话，不阻断主应用。
2. 设备密钥、保险库迁移或清除后旧会话密文不可复用；显式清理 `plugin_sessions.sbk*`，避免密文残留造成误判。
3. 统一 `plugin_state` 路径前，先检测旧目录并迁移到 `PluginDataRoot`；迁移失败保留旧目录并标记「数据待处理」，不能直接删除。清除数据卸载时同时清理两个位置。
4. `VaultDocument` 增加未知字段保留或 schema 升级前，先运行旧保险库夹具回归；任何写回失败走文档级回滚。

### 8.3 校本外置迁移

1. 先发布外部 `cn.swust.campus-v2` 签名版本并验证离线导入、三源同步、会话恢复和学籍/方案写回。
2. 再用迁移开关关闭默认 `swustLegacy` 和默认校本源；保留一个版本周期的旧字段读取和用户提示，后续移除主干源码/资源与默认市场 URL。
3. 用户数据迁移只移动覆盖字段的解析归属，旧 JSON 字段和未知字段保留；卸载插件默认保留数据，清除数据需用户显式确认并清理真实目录。

### 8.4 风险控制

- **授权复用风险**：由权限/来源/发布者指纹、撤回入口、后台校验和危险操作独立确认共同约束；不允许仅按 `pluginId` 放行。
- **后台静默网络风险**：后台只在授权有效、来源精确匹配、插件已启用时运行；运行记录写插件状态，不保存 Cookie/HTML/凭据到日志。
- **会话持久化风险**：使用设备绑定加密、Cookie 大小/数量/域/过期上限、vault binding；纯会话 Cookie 不持久化；提供登出和撤回清理。
- **多源写回覆盖风险**：为每个数据集保留 source 所有权；培养方案/学籍按 source 快照合并，写入前 dryRun，保存失败回滚，冲突时显示差异，禁止静默覆盖。
- **迁移回滚**：每阶段保留旧授权/会话/数据路径读取能力至少一个发布周期；任何迁移失败回到只读旧数据并提示，不删除原文件。

## 9. 本批复核与剩余验证清单

仓库验收记录已覆盖安装授权写入、`sourceSync` 自动保存、后台授权校验、热更新导航和会话/写回合成测试；本轮只做静态审计，未重跑这些测试，也没有 0.1.35 设备验收。建议主代理收尾复核以下内容：

1. **授权与会话单测**：安装/更新/授权复用/撤回/停用/回滚/权限扩大/发布者变化/旧记录迁移；后台无授权跳过；清除/保留数据卸载的文件断言；会话损坏/过期/域越界/设备密钥缺失。
2. **写回事务单测**：sourceSync 多源成功/部分失败/取消；状态戳/会话戳变化拒绝；保存失败完整回滚；planCourses/planRequirements/profile 多来源隔离和空快照保留；统一结果反馈。
3. **Widget/交互测试**：插件管理授权入口显示权限；外部页面无授权态的跳转；普通同步不逐源弹窗；AI 写动作逐次确认；自定义课程删除和调课单周/多周分支。
4. **性能测试**：记录大型文档（例如数千条成绩/时段）下写回预览/提交、首页 widget 刷新、外部插件页加载的耗时和重建次数；对比使用 documentRevision、缓存验签和精准 selector 前后。
5. **发布门验证**：tag 版本与 `pubspec.yaml` 一致性、`SHA256SUMS` 资产、Android 正式签名/无证书失败路径、release runtime smoke 通过条件；默认包扫描无学校域名/校名/校本名单；离线签名插件导入验收。

## 10. 证据索引

- 入口与生命周期：`lib/main.dart:24-73`、`:198-339`；`HEAD:lib/ui/state/app_state_lifecycle_part.dart:4-41`；`HEAD:lib/ui/state/app_state.dart:128-145`、`:279-302`。
- 插件内核与贡献：`lib/plugins/plugin_kernel.dart:210-350`、`:353-430`；`lib/plugins/app_plugins.dart:43-178`；`lib/ui/home_page.dart:65-178`、`:307-364`。
- 授权与写回：`HEAD:lib/ui/plugin_store_page.dart:292-334`；`HEAD:lib/plugins/marketplace/plugin_store_service.dart:352-388`、`:499-546`；`HEAD:lib/plugins/runtime/plugin_consent.dart:47-291`；`HEAD:lib/ui/external_plugin_page.dart:142-201`、`:375-421`、`:535-724`；`HEAD:lib/plugins/runtime/declarative_runner.dart:49-235`；`HEAD:lib/ui/state/app_state_import_part.dart:9-108`。
- 数据与清理：`HEAD:lib/data/vault.dart:109-195`、`:525-593`；`HEAD:lib/data/repository_merge_part.dart:7-235`；`HEAD:lib/plugins/runtime/plugin_storage.dart:46-126`；`HEAD:lib/plugins/marketplace/plugin_marketplace.dart:239-278`、`:320-324`；`HEAD:lib/ui/state/app_state_backup_part.dart:147-164`。
- 会话与网络：`HEAD:lib/plugins/runtime/host_broker.dart:182-284`；`HEAD:lib/plugins/runtime/io_session_network_transport.dart:1-295`；`HEAD:lib/ui/state/app_state_plugin_session_part.dart:13-75`；`HEAD:lib/ui/widgets/plugin_interaction_dialogs.dart:10-152`；`lib/plugins/browser/in_app_browser_page.dart:120-165`。
- AI 与安全：`HEAD:lib/plugins/agent/agent_loop.dart:58-88`、`:302-390`；`HEAD:lib/plugins/agent/agent_security.dart:260-380`；`HEAD:lib/plugins/agent/campus_agent_actions.dart:69-186`；`HEAD:lib/plugins/agent/agent_plugin_tools.dart:47-72`；`HEAD:lib/plugins/agent/agent_plugin_installer.dart:39-119`；`lib/ui/ai_chat_page.dart:164-230`；`lib/ui/agent_workbench_page.dart:330-394`。
- 发布与更新：`.github/workflows/release.yml:61-280`、`:320-365`、`:601-770`；`.github/workflows/campus-checks.yml:16-40`；`.github/workflows/harmonyos.yml:28-100`；`lib/update/update_client.dart:176-247`。
- 现有验收与迁移背景：`docs/PRODUCT_EDITION.md:5-63`；`docs/plans/SWUST_V511_PARITY_PLAN.md:248-259`；`docs/acceptance/v2-0.1.34.md`；`docs/acceptance/v2-0.1.35.md`；`docs/acceptance/plugin-action-consent-2026-12-24.md`。
- 本批实现核对：`lib/plugins/runtime/plugin_consent.dart:308-328`、`lib/plugins/marketplace/plugin_store_service.dart:501-532`、`lib/ui/plugin_manager_page.dart:158-192`、`lib/ui/external_plugin_page.dart:164-195`、`:457-500`、`:658-758`、`lib/ui/declarative_plugin_run_page.dart:253-314`、`lib/plugins/runtime/plugin_background_scheduler.dart:65-86`、`lib/ui/home_page.dart:85-115`、`lib/plugins/runtime/plugin_session_store.dart`、`lib/plugins/runtime/declarative_runner.dart:166-279`。
