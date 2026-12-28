# P10 校本功能外置清单（2026-12-22）

> 现行状态（2026-12-28）：默认包已移除内置校本模块，`PluginMarketplaceConfig.defaults` 的发现源为空列表，用户粘贴 GitHub/AtomGit 仓库链接自动定位 `catalog.json`（兼容 raw 清单地址）或离线导入签名包。本页其余内容为 2026-12-22 盘点时的基线记录，其中的文件行数与残留清单不代表当前实现。
>
> 扫描基线：`main`（0bd50dc 与远端同步后）；统一插件仓库 `GridNova-Campus-SWUST-Plugins` 提交 `24597b1`。
>
> **第5轮进展（2026-12-22，完成）**：`models.dart` 移除含学校名称与域名的 `SourceKind` 枚举，`SourceAccount.kind` 改为原始字符串保留；`net/session.dart` 归档至 `sources/swust-auth/session.dart`，调试记录器移除会话挂勾/导出；关于对话框、欢迎页、课程详情/列表、考试详情、设置提示、AI 设置、主题/日历 UID 等文案中性化。旧保险库 `pdfPlan` 原始 JSON、旧 `sources/campus` 字段新增回归并原样 round-trip。`flutter analyze` 无问题、`flutter test` **516/516** 通过。仅插件市场默认发现 URL 仍包含统一插件仓库标识（分发配置例外，已在 PRODUCT_EDITION 说明）。
>
> **第4轮进展（2026-12-22）**：`auth/unified_auth|user_agents`、`net/rsa`、`fetch/aexp|jwglxt|matrix|calendar_fetcher|plan_links|plan_pdf|generic_parser|registry`、`school/degree_courses`、`sync/sync_engine`、`ui/widgets/captcha_dialog|sync_changes_sheet` 已迁入插件仓库 `sources/` 并从主干删除；对应 11 个旧测试文件归档。`AppState` 移除整套认证/数据源/同步/培养方案PDF方法、默认来源预置与自动同步调度；`fetch/adapter.dart` 收缩为唯一通用 `FetchBundle` 契约；`VaultDocument.pdfPlan` 改为原始 JSON 保留以兼容旧数据；调试页移除会话导出。`flutter analyze` 无问题，`flutter test` **516/516** 通过。
>
> **第3轮进展（2026-12-22）**：移除 UI 层残留的校本认证/同步入口：`settings_page.dart` 不再订阅学籍/登录/同步状态；`home_page.dart` 删除同步进度条；`timetable_page.dart` 删除登录态空态、数据源管理/立即同步分支与对应方法、导入。分析无问题，测试 624/624 通过（数量未变，全部为通用核心用例）。
>
> **第2轮进展（2026-12-22）**：SWUST 校历/放假/讲次分带/作息来源数据已从 `lib/core/campus_time.dart` 迁到插件仓库 `sources/swust-calendar/campus_time_swust.dart`；主干移除 `school.dart` 最后残留、课表网格节假日标记、抓取器对 `builtinTermOf` 的依赖；对应专用测试从主干移除。分析无问题，测试 624/624 通过。
>
> **第1轮进展（2026-12-22）**：`lib/school/swust_school.dart`、`lib/school/school.dart` 与孤儿 UI `sources_page.dart`、`calendar_page.dart`、`credit_model.dart`、`grade_analytics.dart` 已迁入插件仓库 `sources/` 并从主干删除；`AppState.school`、初始化内置学校注册、`vault.dart` 的学校档案兜底已移除；`Schedule.swust` 中性化为 `Schedule.defaults`。全量分析无问题，测试 635/635 通过。

## 1. 已集中到统一插件仓库

位置：`GridNova-Campus-SWUST-Plugins/sources/`（`sources/README.md` 为目录说明）。

- `sources/swust-innovation/`：创新实践班/特色培养独立 Flutter 包（`innovation.dart`、`innovation_classes.dart`、`src/compat.dart`、测试）。
- `sources/swust-legacy/`：此前从默认应用 `lib/`、`test/` 物理撤出的成绩、考试、综合页、培养方案、学分、AI 工具设置等源码与测试，统一归档；仍依赖旧宿主内部路径，属于待解耦迁移源码，未伪装为可安装制品。
- 主工作区不再保留 `third_party/swust_plugins` 散落副本；该目录此前被 `.gitignore` 忽略，现在源码只在插件仓库集中维护。
- 可安装制品仍只有 `plugins/cn.swust.campus-index/0.1.0/`，`catalog.json` 指向它；源码迁移不会自动改变商店索引。

## 2. 主应用 lib/ 仍残留的校本实现

| 模块 | 文件（行数） | 残留内容 | 目标归属 |
| --- | --- | --- | --- |
| 学校档案 | `lib/school/swust_school.dart`（177） | `SwustSchool` 校名、CAS/教务/图书馆 URL、校历/作息/节假日、通识学分规则、常用入口、电话、班车、场馆、aTrust 提示 | `sources/swust-school/` |
| 学校抽象与注册表 | `lib/school/school.dart`（204） | 通用 `SchoolProfile` 接口混用 `SwustHoliday`/`models` 类型；`SchoolRegistry.fallback` 默认为注册后的学校 | 保留通用接口到宿主核心，去掉具体学校回退与 `Swust` 命名 |
| 培养方案/学位课 | `lib/school/degree_courses.dart`（252） | 教务 PDF 学位课、培养方案、学分匹配规则；`vault`、`Adapter`、`plan_pdf`、`app_state` 引用 | `sources/swust-jwglxt/` 或 `sources/swust-plans/` |
| 作息与校历数据 | `lib/core/campus_time.dart`（362） | 文件头与 `Schedule.swust`（12 节西南科大作息）、`swustBands`、`swustCalendar`（2026-2028 开学日）、`builtinTermOf`、`SwustHoliday` 与 `swustHolidays` | 通用 `Schedule` 类型保留主干；全部 SWUST 默认数据与节假日移入 `sources/swust-calendar/` |
| 统一认证 | `lib/auth/unified_auth.dart`（548） | 西南科技大学 CAS/手机号登录、密码/RSA/验证码、会话票据、四套教务系统探测与端点 | `sources/swust-auth/` |
| 网络辅助 | `lib/net/rsa.dart`（152）、`lib/net/session.dart`（530）、`lib/auth/user_agents.dart`（127） | RSA/CAS 相关工具、aTrust/校园网提示与校本会话逻辑、UA 中的西科标识 | 通用 HTTP/会话宿主能力保留；学校专属提示/密钥协议/UA 移入 `sources/swust-auth/` |
| 教务抓取 | `lib/fetch/jwglxt.dart`（1559）、`matrix.dart`（215）、`aexp.dart`（507）、`calendar_fetcher.dart`（354）、`plan_links.dart`（624）、`plan_pdf.dart`（186）、`registry.dart`（31） | 新教务/旧教务/实验教务端点、登录、抓取、HTML/PDF 解析与内置注册；部分仅被注册表/彼此引用 | 按系统迁入 `sources/swust-jwglxt/`、`swust-matrix/`、`swust-aexp/`、`swust-calendar/` |
| 抓取基础层 | `lib/fetch/adapter.dart`（236）、`parsers.dart`（385）、`generic_parser.dart`（348） | 接口/通用解析工具与校本字段混杂；需逐项保留通用部分、移走学校特定字段 | 宿主保留通用解析基础，学校特定规则迁出 |
| 数据模型 | `lib/data/models.dart`（约 1250 行） | `SourceKind` 的展示名与学校 URL（jwxt.swust.edu.cn、matrix.dean.swust.edu.cn、sjjx.dean.swust.edu.cn/swust/）；其他成绩/考试/培养方案模型为通用领域数据，保持兼容 | `SourceKind` 的学校元数据移入插件；通用领域模型与序列化兼容保留 |
| 保险库默认值 | `lib/data/vault.dart`（1491） | 顶部 `registerBuiltinSchools()` 副作用、`this.schedule = Schedule.swust`、学校档案回退引用 | 移除默认注册；默认作息改为通用核心默认；旧文档读写兼容 |
| 应用状态 | `lib/ui/state/app_state.dart`（约 2370 行） | `school` getter、`schoolSyncPluginInstalled` 条件注册、`schedule` 兜底取学校档案、教务登录/同步/来源/培养方案相关方法与状态 | 通用课表/个人数据/插件宿主留在主干；校本认证、来源、同步、培养方案动作迁入插件边界或从主干移除 |
| 同步引擎 | `lib/sync/sync_engine.dart`（453） | `registerBuiltinAdapters`、`UnifiedAuth`、四套教务系统同步路径 | 通用同步编排/加密保险库保留；学校适配器注册与登录流程迁入插件 |
| 孤儿 UI 页面（已迁出） | `sources/swust-legacy/sources_page.dart`、`calendar_page.dart`、`credit_model.dart`、`grade_analytics.dart` | 校内数据源管理、校历、学分/培养方案页面与模型，2026-12-22 已从 `lib/ui/` 移除 | 已归集到 `sources/swust-legacy/` |
| 默认插件市场源（已处理） | `lib/plugins/marketplace/marketplace_discovery.dart` | 盘点时 `officialGithub`/`officialAtomGit` 名称与 URL 硬编码为校本市场；2026-12-24 已改为默认空发现源，商店框架只保留通用配置 | 已完成：学校仓库索引由用户显式添加，不写进默认纯核心 |
| UI 文案 | `lib/ui/widgets/about_dialog.dart`、`welcome_page.dart`、`timetable_page.dart`、`widgets/*` 等 | 关于页校名与“教务系统”说明；欢迎页/课表空态/详情中面向西南科技大学用户的文案；主题命名注释 | 改为通用个人课表/提醒文案；学校文案随插件提供 |

## 3. 测试与验证依赖

- `test/` 中约 31 个文件直接引用 `swust/SWUST/西南科技大学/jwglxt/aexp/matrix/教务/校历/创新实践/培养方案` 等关键字；重点耦合：`aexp_test.dart`、`parser_test.dart`、`core_test.dart`、`repository_test.dart`、`plan_links_test.dart`、`plan_pdf_test.dart`、`regression_test.dart`、`sync_requests_test.dart`、`crypto_vault_test.dart`。
- 迁移原则：学校适配器测试迁入统一插件仓库对应源码目录；通用领域/保险库兼容测试保留主干，改为通用夹具或兼容数据；每轮同步报告 `flutter analyze` 与 `flutter test` 结果。

## 4. 推荐执行顺序（WIP=1）

1. 先清理孤儿 UI 与默认文案/市场默认学校源，快速缩小默认包中的学校字符串。
2. 拆分 `campus_time.dart` 与 `school.dart`，迁出 `SwustSchool`、SWUST 校历/节假日/学分规则；把 `vault/app_state/models` 的默认值改为通用核心值。
3. 迁出 `unified_auth`、RSA/会话校本部分与 `fetch/` 全部学校教务适配，移除 `sync_engine` 的内置注册；保留通用接口/解析工具。
4. 全量测试改为通用夹具，扫描 `lib/` 不再出现学校名称/域名/系统名；更新总计划、`PRODUCT_EDITION.md` 与插件仓库迁移表。
5. 每轮收尾：验证 → 主仓库提交推送 `origin main`（GitHub+AtomGit）→ 插件仓库有改动则提交推送双远端。
