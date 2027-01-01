# v5.1.1 校本功能与 UI 强制对齐计划（新版底座 + 声明式插件）

> 制定日期：2026-12-23。基准：tag `v5.1.1`（commit `3e6b6799a9a47852af2ff09a5a491781be0240a0`，2026-12-21 17:42，拆分前的单体版本）。交付形态：`v5.2.0` 系列主干（薄底座）+ 统一插件仓库 `GridNova-Campus-SWUST-Plugins` 的 `cn.swust.campus-v2` 声明式插件（签名、进入官方 catalog）。
> 第二十轮状态（2026-12-28，历史，已被下方第二十三轮覆盖）：覆盖 `.69`–`.83` 制品与宿主协议 1.13–1.20，设备证据为 `.77`/`.79` 插件轮与 `.83` 内容的 QA `.84` 包装轮。该时点 A0 已完成，A1–A5、A8 进行中，A6/A7 基本完成，A9 未开始；矩阵 352 条 **107 已具备 / 237 部分 / 8 缺失 / 0 不可判定**；`.69`–`.83` 各版验证器本机实跑全部通过，宿主 full suite 1195/1195、`flutter analyze` 与 `dart format` 通过。版本链、协议字段与设备轮的细节保留在第 18/21 节与矩阵〈覆盖统计〉第二十轮段，不再作为现状引用。

> 第二十轮计数更正（2026-12-28，历史）：`L-24` 的宿主 `calendar`/`holidays` 档案字段已具备，故同轮 `A-43`/`A-45`/`L-24` 均为「部分」，该时点合计 352 条 **107 已具备 / 237 部分 / 8 缺失**（A 9/36/0、L 10/13/1；其余模块不变）。现行计数见下方第二十三轮段。

> 历史版本差异（0.1.32–0.1.42）见第 10 节；`.43`–`.45` 链与设备口径见第 12 节。

> 第二十二轮状态（2026-12-28，历史，已被下一段覆盖）：覆盖 `.84`–`.91` 制品与宿主协议 1.21–1.26，矩阵 **107 已具备 / 245 部分 / 0 缺失 / 0 不可判定**（L 10/14/0、S 0/60/0）。宿主当时为 `lib/plugins/contracts/host_version.dart:206` 的 `1.26.0`；插件链头 `.91`，未签名、未进 `catalog.json`、未正式上架。该轮评级变动 4 条（`S-10`/`S-20`/`S-31`/`S-32` 均「缺失」→「部分」），`S-48` 与 `G-07`/`G-08`/`G-12`/`G-15`/`G-16` 只补证据。宿主质量门该轮实跑 `flutter test --no-pub` 1301/1301、`flutter analyze --no-pub lib test tool` 无问题；`.91` 的 `builder --check`、`validate_repo`、`validate_v2_chain`、`plugin_sdk validate` 与 9 条验证器全部通过。详细台账见第 23 节与 [SWUST_V511_PARITY_MATRIX.md](SWUST_V511_PARITY_MATRIX.md)。

> 第二十三轮状态（2026-12-28，历史，已被下一段覆盖）：覆盖 `.92`/`.93` 源码与宿主协议 1.26–1.27，设备证据当时停在 `.91`。宿主 `lib/plugins/contracts/host_version.dart:212` 为 `1.27.0`（1.26 补 `parse_timetable_tables`，1.27 补视图 v2 `row.mainAxisAlignment`），宿主 HEAD `21c99fa` 工作树未提交；插件链头 `.93`（`.92`←`.91`、`.93`←`.92`），两版都在插件仓工作树、未跟踪、未签名、未进 `catalog.json`。矩阵保持 **107 已具备 / 245 部分 / 0 缺失 / 0 不可判定**。该轮本机实跑：`.92` 验证器 8/8、`.93` 验证器 10/10（同跑 18 passed），`test/generic_table_flow_test.dart` 26/26。详细台账见第 24 节。

> 第二十四轮状态（2026-12-28，历史口径，已被下一段覆盖）：覆盖宿主协议 1.28.0、`.93` 插件 QA 上机与 `.94` 接线中。宿主 `lib/plugins/contracts/host_version.dart:220` 为 `1.28.0`（新增 `cellBlockSelector` 与 `parse_timetable_rows`，宿主不内置 `.kbcontent`/`#kblist` 或学校表头），宿主 HEAD `21c99fa` 工作树未提交；插件仓链头仍为 `.93`，`.94` 正在并行接线，截至复核无 `0.1.94/` 目录。矩阵保持 **107 已具备 / 245 部分 / 0 缺失 / 0 不可判定**（G 14/46/0、E 13/27/0、C 12/43/0、L 10/14/0、H 22/14/0、I 27/5/0、A 9/36/0、S 0/60/0），本轮无评级变动。本机实跑：`grade_trial_projection_vectors_test` 3/3、`source_sync_flow_test` 18/18、`generic_table_flow_test` 32/32、`declarative_table_grid_test` 11/11、`host_protocol_version_test` 7/7、`external_plugin_source_sync_flow_test` 4/4。设备新增 `.93` 安装链证据：`user12` 装宿主 `5.2.0-pre.8-debug` 与 `.93` QA 临时签名离线包，`activeVersion=0.1.93`，设置卡 v0.1.93，成绩页合成数据 3.65/80.1/3.59 与 37.0/54.0、试算默认 3.50/3/85 输出 2.97 并判超五分制上限，无网络请求、app PID 定向 logcat 零命中（`build/emulator-smoke/continuation-v93-grades.png`、`continuation-gpa-result.png`）；界面结构按 v5.1.1 基准（左列主 GPA + 右列两行指标）核对一致，未做像素级视觉验收，不据安装链升视觉评级。`S-13`/`S-14`、`G-39`/`G-41`、`G-04` 只补证据；真实登录、真实课表/成绩页、验证码、三源写回、真实矩阵页扫描与网络受限场景仍未测；A9 未开始，245 条仍是「部分」。详见第 25 节与 [SWUST_V511_PARITY_MATRIX.md](SWUST_V511_PARITY_MATRIX.md)。
> 第二十五轮状态（2026-12-28，现行）：宿主协议 `1.29.0`（`lib/plugins/contracts/host_version.dart:221-227`），新增 flow v2 操作 `scan_generic_page`（注册 `declarative_flow.dart:92`、执行 `:2018-2045`、解析 `declarative_flow_parse_part.dart:3335-3382`，实现 `lib/plugins/runtime/generic_page_scan.dart:61`、`:78`、`:125`）：把 HTML 页面或页面数组一次扫描成课表/成绩/考试聚合，输入支持单个 HTML、HTML 数组与 `fetch_urls` 结果数组（`declarative_flow_helpers.dart:214-242`；`ok:false` 跳过、最多 32 份，HTML 上限 8 MiB、候选表 64，见 `generic_tables.dart:15-16`），宿主不内置学校表头。插件仓 `.94` 已落盘并接线（`hostRange >=1.28.0 <2.0.0`，`syncMatrixFull` 121 步、`cellBlockSelector` 与 `matrixCourseCount==0` 闸门回退 `parse_timetable_rows`，`views.json` 与 `.93` 一致）。本轮实跑：`.92`/`.93`/`.94` 验证器一次运行 28/28（8+10+10）、`test/generic_page_scan_test.dart` 10/10、`test/host_protocol_version_test.dart` 8/8、`build_v2_0_1_94.py --check` 幂等、SDK `VALID` digest `aa438cc5…`；签名只有 `build/emulator-smoke/cn.swust.campus-v2-0.1.94-offline-qa.gnplugin` 一份本地 QA 产物（key `ed25519:759620ace4be14e0`），未进 `catalog.json`、未上架。评级按行重算 352 条 **107 已具备 / 245 部分 / 0 缺失 / 0 不可判定**，`S-34` 因缺设备与真实页面样本只记「部分」。设备仍停在 `user12` 的 `.93`，`.94` 未安装，无设备验收与真实网络记录；详见第 26 节与 [SWUST_V511_PARITY_MATRIX.md](SWUST_V511_PARITY_MATRIX.md)。

> 第二十六轮状态（2026-12-28，现行；上一段「第二十五轮」保留为历史口径）：宿主协议 `1.31.0`（`lib/plugins/contracts/host_version.dart` 的 `kHostProtocolVersion`），`sourceSync` 组支持按数据集拆项与源级聚合/数据集明细。插件仓 `cn.swust.campus-v2` **0.1.95** 已用受控离线私钥签名并登记进 `catalog.json`（`channel: beta`、`hostRange >=1.31.0 <2.0.0`、发布者 `ed25519:c152c23e418c28d8`、digest `be130d7651cc9ac334e9bce31966da060027fd21024dac4a01351c2541d70f8d`、793,355 B，含 `plugin.gnplugin.zip`），随宿主 `v5.2.0-pre.9` 发布，是 v2 链首次正式上架。本轮实跑：`flutter test --no-pub third_party/swust_plugins_repo/tools/verify_v2_0_1_95_partial_sync.dart` **26/26**、`tool/plugin_sdk.dart validate/verify` 分别 `VALID`/`VERIFIED`、`python tools/validate_repo.py` 为 `OK catalog plugins=3 validated`、`python tools/validate_v2_chain.py --allow-regression` 为 `errors=0`（4 条 `0.1.82` 分支回退是已冻结的历史事实）。仍无真实账号、真实教务页面与设备验收，矩阵维持 352 条 **107 已具备 / 245 部分 / 0 缺失 / 0 不可判定**，不因上架升评级。此前「`.94` 未上架」的表述自本轮起只作历史记录；课程实时活动与原生课程闹钟的模拟器证据见 `v5.2.0-pre.9` 发布说明。

> 第十轮离线复核（2026-12-26，`.51`–`.55`）：宿主协议升 1.6.0（`toggle.valueVar/action`、`select` 静态 `options`、`collection` 搜索/筛选/排序动作、`actionFollowUps`/`actionReloadOnLoad`），`collapsible` 支持 `countFrom` 并以 `{{count}}`/`{{filteredCount}}` 取下游集合过滤后行数；宿主 `test` 1057 条通过、`analyze` 与 `format` 通过，`test/declarative_collapsible_count_test.dart` 覆盖成绩标题 8→1→8→6→0 与 `countFrom`。插件侧 `.51` 筛选管线、`.53 gradeScope`、`.54 gradeInsights`（试算原文、有效 N 门口径、累计/必修/趋势/逐课口径）均有纯 Dart verifier 实跑通过，`.55` flows 与 `.54` 逐字节一致。`.48`–`.55` 已本地提交（插件 HEAD `180b367`、宿主 HEAD `2c8f80e`），push 被自动审批拒绝，属「本地提交未推送」。模拟器当前仍是宿主 debug + 较早插件，未导入 `.52`–`.55` 视图补丁，以上不计插件设备验收。

> 第十一轮离线复核（2026-12-26，`.56` 考试切片与文档提交）：宿主本地 HEAD `b65a36b`（文档修正提交，代码提交 `2c8f80e`），插件本地 HEAD `180b367`，`.56` 在工作树。`.56` 后端补 `titleTone56`/`dateTone56`（finished→`muted`），`verify_v2_0_1_56_exams_api.dart` 与 `verify_v2_0_1_56_ui_views.dart` 均 `ALL PASS`（E-27 紧凑行、E-28 边框、E-29/E-31 时间与地点、E-33 muted、E-10 选择器、E-12/E-13/E-03 最近卡与空态，0 网络）。矩阵 E 行按离线证据记「部分」（E-10/E-27/E-28/E-31/E-33 由缺失升部分），模拟器未导入 `.56`，不升「已具备」；矩阵合计更新为 102 已具备 / 226 部分 / 24 缺失。

> 第十二轮设备复核（2026-12-26，`.56` 考试面板；历史记录，后续 `.57`/`.58` 未上机，现行口径见开头第二十三轮段）：AVD `gridnova_api36`、隔离用户 `user12`（`GridNovaOfflineQA`）安装宿主 debug 包 + `0.1.56` 插件（本地临时签名 QA 包，digest `f0bfaeb5…`），设置页显示 `v0.1.56`；插件仓本地 commit `a278626`，主仓本地 HEAD `b65a36b`。考试面板点按：全部考试、最近一场考试卡图钉图标与「11 天」提示、「时间待确认」无日期单行紧凑行、「已结束」组；`logcat` 无 `FATAL`/`AndroidRuntime`/`FlutterError`；截图 `build/emulator-smoke/v56-exams.png`（本地不入库）。边界：真实网络未测，`G-08` 因网络仍未测；成绩页首开 0 门已修复并实机复验：保留原隔离数据，首开 8 门、点「只看不及格」后 1 门「大学物理」，`logcat` 零错误。E 条目仍保持「部分」。记录见 [v511-offline-2026-12-26.md](../acceptance/v511-offline-2026-12-26.md) 第 4.7 节。

> 成绩明细 0 门修复（2026-12-26，已定位、已修、已实机复验）：根因是宿主 `external_plugin_page.dart` 的 `actionFollowUps` 排除 `onLoad` 来源，首开 `refresh` 不触发 `setGradeFilters`，`gradeFilteredRows` 缺失、`countFrom` 为 0（非插件版本或夹具重置）。最小修复允许 `source == onLoad` 执行跟随动作；新增 `test/external_plugin_onload_followups_test.dart` 覆盖首开顺序与 8 行、`共 8 门`。宿主全量 `test` 1058 条通过，`analyze` / `format` 通过。设备重装修复版宿主（保留原隔离数据）后复验：首开成绩明细 8 门、点「只看不及格」后 1 门「大学物理」，`logcat` 零错误；`G-47` 等仍记「部分」（视觉像素未逐项对照）。

> 第十三轮离线复核（2026-12-26，协议 1.7.0 与 `.57`/`.58` 成绩切片）：宿主协议升 1.7.0，新增声明式列表/标签/分数通用视觉参数（`collection.itemBottomPadding`、`listPaddingLeft/Top/Right/Bottom`、页面根 `listPadding`（含 `bottomNav`）、`collection.sortDefaultLabel`/`sortInactiveText`/`sortActivePrefix`/`sortTooltip`/`sortShowCheck`/`sortAccentActive`/`sortMenuIcon`/`sortItemHeight`、`tag.radius/fontSize/fontWeight/backgroundAlpha/paddingHorizontal/paddingVertical`、`styledText.fontSize`、`segmented.topInset`），全部可选、缺省渲染与 1.6.0 一致；字段说明见 `docs/PLUGIN_SDK.md`，回归 `test/declarative_grade_visuals_test.dart`（默认值不变、非法值拒绝）与 `test/host_protocol_version_test.dart`（1.7.0 集中校验）。插件侧 `.57` 在 `setGradeFilters` 追加 `retakeTag57`/`courseTypeTag57`/`degreeTag57`/`cardBorder57`/`scoreRaw57`/`scoreTextRaw57`/`hasScoreSuffix57`，并套用 1.7.0 视图参数（行卡圆角 13 与底距 8、tag 4/9px/12%、分数 19px、排序 tooltip「排序方式」与勾选/accent、`segmented.topInset` 4）；`.58` 把 `refreshAcademics`/`setGradeSemester` 的学期选项从 `exam_overview` 改为按成绩行直接生成，范围行保持快照原序；`.59` 把 `setGradeFilters` 的关键词段改为 `trim` + 大小写不敏感 `contains`（`DATA`/`data` 命中同一批课程），`views.json` 与 `.58` 逐字节一致。四个验证器（`verify_v2_0_1_57_grade_api.dart`、`verify_v2_0_1_57_ui_views.dart`、`verify_v2_0_1_58_grade_scope.dart`、`verify_v2_0_1_59_grade_search.dart`）原样直跑均 `ALL PASS`，`plugin_sdk validate` 对 `.57`/`.58` 均 `VALID`、`.59` 为 `VALID`（digest `3f5a86cf…`），插件仓 `validate_repo` 通过；宿主 `flutter test` 1063 通过、`analyze`/`format` 通过。设备侧本轮只装宿主 1.7.0 debug APK（`build/` 下，未入库）到 `emulator-5554` 隔离用户 `user12`，沿用设备上已有的 `.56` 插件与合成旧成绩数据：成绩页「共 8 门」，点排序弹出 `.56` 插件的默认顺序/按学分/按成绩/按绩点，点「按学分」后标题回写「排序：按学分」并清回默认，`logcat` 过滤 `FATAL`/`AndroidRuntime`/`FlutterError`/`VIEW_INVALID` 无输出。`.57`/`.58`/`.59` 插件未装，新样式字段不计设备通过；矩阵 `G-52`/`G-56` 由「缺失」升「部分」，合计 102 已具备 / 228 部分 / 22 缺失。记录见 [v511-offline-2026-12-26-round13.md](../acceptance/v511-offline-2026-12-26-round13.md)。

## 1. 目标

### 1.1 总目标

在「薄主干 + 声明式外部插件」形态下，把 v5.1.1 拆分前由主干内置的全部西南科技大学校本功能与 UI，用通用底座能力 + `cn.swust.campus-v2` 插件 1:1 复现。用户在 v5.2 上安装该插件后，看到的成绩、考试、学分与培养方案、校历、综合页、创新班、数据源与统一认证登录、教务同步等界面与功能，与 v5.1.1 原版一致。

### 1.2 「一模一样」的验收定义

- 界面：同一模拟器（Android 16 API 36，1080×2400）、同一字体缩放与深浅色下，逐屏对照 v5.1.1 的布局结构、组件顺序、配色、字号、圆角、图标、文案（逐字）、空态/错误态/加载态。
- 交互：入口位置、跳转路径、弹窗/底部表单、筛选/排序/搜索/分段切换、拖拽管理、取消与确认，逐步一致。
- 计算：绩点/加权/必修绩点、五分制换算、目标绩点试算、学分进度、成绩分析、考试状态与倒计时、周次计算，同输入同输出（精度、边界、不可达文案一致）。
- 数据：全量/轻量同步抓取的数据范围、写回保险库的结果、旧数据（含 `sources/campus`、`pdfPlan` 旧 JSON）迁移后不丢；设置跨重启保留。
- 入口：设置页中的「数据源」「培养方案」等校本入口、成绩页内考试分段、综合页各区块与子页，位置与 v5.1.1 一致。
- 边界：以上全部由通用底座能力 + 插件代码/资源实现；主干 `lib/` 不出现学校名称、域名、认证/抓取/校历规则（`docs/PRODUCT_EDITION.md` 的去标识约定不变）。

### 1.3 范围（v5.1.1 基准源码）

| 模块 | v5.1.1 基准源码（行数） |
| --- | --- |
| 成绩 / 考试 / 分析 | `lib/ui/grades_page.dart`(1469)、`lib/ui/exams_page.dart`(761)、`lib/ui/grade_analytics.dart`(188)、`lib/ui/state/grade_exam_queries.dart`(111) |
| 学分与培养方案 | `lib/ui/credit_page.dart`(1080)、`lib/ui/credit_model.dart`(192)、`lib/ui/plan_page.dart`(241)、`lib/school/degree_courses.dart`(252)、`lib/fetch/plan_pdf.dart`(186)、`lib/fetch/plan_links.dart`(624) |
| 校历 | `lib/ui/calendar_page.dart`(708)、校历/节假日常量（`lib/core/campus_time.dart`、`lib/school/swust_school.dart`） |
| 综合页 | `lib/ui/campus_hub_page.dart`(978) |
| 创新班 | `lib/ui/innovation_classes_page.dart`(477)、`lib/data/innovation_classes.dart`(780) |
| 数据源与统一认证 | `lib/ui/sources_page.dart`(1054)、`lib/ui/session_edit_sheet.dart`(592)、`lib/ui/widgets/captcha_dialog.dart`(151)、`lib/auth/unified_auth.dart`(548)、`lib/auth/user_agents.dart` |
| 教务抓取与同步 | `lib/fetch/jwglxt.dart`(1559)、`lib/fetch/aexp.dart`(507)、`lib/fetch/matrix.dart`(215)、`lib/fetch/generic_parser.dart`(348)、`lib/fetch/registry.dart`、`lib/school/swust_school.dart`(177)、`lib/sync/sync_engine.dart`(453)、`lib/ui/widgets/sync_changes_sheet.dart`、`lib/net/session.dart`、`lib/net/rsa.dart` |

**范围外（2026-12-24 用户确认）**：旧本地模型 AI（`lib/ai/inference_backend.dart`、`llm_engine.dart`、`local_model.dart`、`lib/ui/ai_engine.dart`、`ai_settings_page.dart`、`lib/ui/widgets/ai_orb.dart`）不纳入；主壳底部导航 v5.1.1 的 4 项与 v5.2 的 5 项（含 AI）差异不纳入对齐。AI Agent 是新框架的核心新功能，不属于 v5.1.1 对齐范围，另见 [AI 助手对话页计划](AI_CHAT_PLAN.md)。

### 1.4 硬约束

- 主干只承接通用能力；校本名称、域名、认证/抓取/校历/专业规则一律不得进入 `lib/`。
- 外部插件保持声明式边界：不携带任意 Dart、ArkTS、原生库或脚本。
- 凭据（账号、Cookie、验证码）只进宿主密钥库或临时会话，不进日志、文档、提交或子代理提示。
- 验收只用合成或脱敏夹具；真实教务账号仅限用户本机手工冒烟。
- 「骨架」「占位」「近似」「等价替代」一律不能结项。

## 2. 现状快照（2026-12-23）

- 主干已有声明式运行时 v2：`panel/metric/progress/badge/segmented/collapsible/collection/when/button`、页面内 `routes`、页面动作动态 prompt、`gpa_projection`、`storage`、`data.read` 快照、`settings.entry`、`when` 条件；`cn.swust.campus-v2` 0.1.95 已签名并登记进 catalog（beta，`hostRange >=1.31.0`）。
- 已入 catalog：仅 `cn.swust.campus-v2` 0.1.95（三源同步与声明式校本页面）；旧 `cn.swust.campus-index` 0.3.0 与 `cn.swust.jwglxt-sync` 0.1.0 已于 2026-12-28 下架并从仓库删除。
- 与 v5.1.1 的缺口见 [SWUST_V511_PARITY_MATRIX.md](SWUST_V511_PARITY_MATRIX.md)（2026-12-23 基于 0.1.11 的逐项基线，最新进度见第 7 节状态表）：成绩页样式与分析、试算弹窗、隐私遮蔽；校历月历；教务/大厅/创新班/班车子页真实查询；认证验证码/短信/aTrust；成绩/考试/培养方案抓取与写回；会话持久化；`background.sync`；正式 catalog 上架。
- 前置已收尾（2026-12-24，见第 9 节）：0.1.11 的 `reachable` 文本、`test/gpa_projection_flow_test.dart` 可达/不可达双分支断言与模拟器实测（3.5 / 2 / 90 → 4.00 / 85.0 / 可达）已落地，记录在 `docs/acceptance/v2-draft-plugin-2026-12-23.md` 的「0.1.11 试算可达状态模拟器实测」小节；不可达分支文案由 `docs/acceptance/v2-0.1.13.md` 实测补齐。

## 3. 对齐矩阵（初始）

| 模块 | 当前 v2 草稿（0.1.11） | 目标（= v5.1.1） | 需要底座新增的通用能力 |
| --- | --- | --- | --- |
| 成绩 | 暖色底、左列主 GPA + 右列两行指标、学分进度、分析占位、搜索/类型筛选/排序、空态 | 完整成绩页：统计卡与满绩五分制口径、范围选择器（全部/各学期）、绩点试算弹窗、成绩分析（分布 + 学期趋势）、成绩行卡片与标签、类型菜单、排序菜单、隐藏成绩开关与隐藏态、空态 | 对话框组件、趋势/分布图组件、成绩行卡片样式、分析计算动作、隐藏态绑定 |
| 考试 | 考试分段、空态、搜索、日期排序 | 下次考试卡片、学期范围、按状态分组（进行中/即将开始/时间待确认/已结束，v5.1.1 无状态筛选控件）、考试卡片、详情 sheet、复习任务添加（日期/时段/冲突校验）、嵌入成绩页的底部留白 | 底部 sheet 组件、日期时间选择、复习任务写入、考试状态/倒计时计算动作 |
| 学分 | 总览面板（已获/需修/未修）+ 培养方案课程列表空态 | 官方培养方案卡、通识选修要求卡、三维度（性质/修读情况/建议修读学期）、二级筛选、分组、课程瓦片、标签、过期提示 | 学分计算/分组动作、维度筛选组件、课程瓦片组件 |
| 培养方案 | 无；旧 `pdfPlan` 只作原始 JSON 保留 | 计划页（统计 + 学期区块）、PDF 链接发现→下载→解析→缓存、失败原因提示、全量同步触发 | 通用 PDF 下载解析、缓存与写回 |
| 校历 | 校历子页（日程数量、搜索、时间排序、列表） | 学期列表（已同步 + 内置合并、当前周标注、点击跳月）、月历（日格、上课/放假标记、月份切换）、法定节假日列表、我的日程 | 月历组件、日期标记与点击、内置数据资产 |
| 综合页 | 卡片骨架与 25 班徽标 | 常用链接（内网徽标）、校历/创新班入口、班车时刻（首末班 + 全部）、校园电话、校园服务/设施、aTrust 横幅、底部留白；综合页管理（拖动排序、固定、显示/隐藏、恢复默认、保存） | 拖拽管理列表、区块折叠展开、外链打开、设置持久化 |
| 创新班 | 入口卡片 | 按依托单位分组的 25 个班列表、班名/内容搜索、招生简章外链、班级详情（段落与小标题加粗）、无匹配空态 | 分组列表、搜索、详情路由、插件资产数据迁移 |
| 数据源与认证 | 设置入口 + 认证实验页（CAS 密码 + 指定学期课表抓取预览，未写回） | 账号与数据源完整 UI：校园网/aTrust 常驻提示、校园身份卡、三系统数据源卡与旧系统分组、全量/轻量同步按钮、上次同步成功、最近同步变更、登录 sheet（统一认证密码/短信验证码/图形验证码）、会话加密持久化与过期/登出 | 插件会话/凭据安全存储（跨重启）、带 Cookie 的 HTTP 会话、验证码图片与用户输入、短信发送 |
| 教务抓取与同步 | campus-v2 0.1.95 声明式三源同步（jwglxt/aexp/matrix）与登录页 | jwglxt 全量（课表/成绩/考试/培养方案/学籍）、aexp 实验课表、matrix 成绩与学籍、表格识别、全量/轻量同步与写回、同步变更 sheet、后台同步 | 同步任务运行器与 `background.sync`、多学期/多数据集写回、表格解析动作、插件数据持久化、旧保险库迁移映射 |

## 4. 阶段计划

### A0 基线冻结与前置收尾（下一轮 goal）

- [x] 收尾 0.1.11：补 `reachable` 输出断言（可达/不可达两分支）、模拟器验证、0.1.11 验收记录，提交并推送主仓库与插件仓库未推内容。（记录见 `docs/acceptance/v2-draft-plugin-2026-12-23.md`）
- [x] 逐文件从 `v5.1.1` 抽出用户可见条目，建立 `docs/plans/SWUST_V511_PARITY_MATRIX.md`，粒度为「一个控件 / 一条文案 / 一个交互 / 一条算法 / 一个数据字段」，每行标注 5.1.1 源文件与行号。
- [x] 构建 v5.1.1 调试包（与 v5.2 同一模拟器、同字体缩放、同深浅色），用合成数据截取每屏基准图，存入验收文档索引（图片留在忽略目录）。（12 张空数据 + 10 张合成数据，见 `docs/acceptance/v511-baseline.md`）
- [x] 把 5.1.1 的算法与规则写成测试向量：五分制绩点换算、加权平均、必修绩点、目标绩点试算、学分进度与维度、成绩分析/学期趋势、考试状态/倒计时/周次、同步合并规则。（100 组向量，8 条可执行测试）
- [x] 产出底座能力缺口清单：逐条列出 A2–A8 需要新增的通用 v2 组件/动作/宿主服务，附通用性说明。（D 项 31 条，见 `SWUST_V2_RUNTIME_GAPS.md`）
- [x] 修正总计划中 P10 状态矛盾与质量门数字。（`docs/plans/README.md` 2026-12-22 变更记录已把 P10 改为进行中，并重写测试数量）
- 退出条件：矩阵覆盖 v5.1.1 全部校本 UI/功能条目并有基准截图；测试向量可执行；底座缺口清单过评审；0.1.11 已提交并推送。

### A1 底座通用能力补齐

- [ ] 通用 UI 组件（按 A0 清单裁剪）：对话框、底部 sheet、趋势/分布图、月历、成绩/课程行卡片、标签、筛选/排序/分段控件、拖拽管理列表、区块折叠展开。
- [ ] 通用动作：成绩分析、学分计算与分组、考试状态/倒计时、绩点试算弹窗交互与校验（在既有 `gpa_projection` 上补齐）。
- [ ] 通用宿主服务：插件会话/凭据安全存储（跨重启）、带 Cookie 的 HTTP 客户端、验证码/短信交互、PDF 下载解析、表格识别、同步任务与 `background.sync`、多数据集写回。
- [ ] 每个能力补单测 + 一个合成场景设备验证。
- 退出条件：每个能力有测试与设备证据；主干无校本字样/规则；未用到的能力不提前加。

### A2 成绩页对齐

- [ ] 顶栏与统计卡：平均学分绩点/加权平均分/必修绩点、满绩五分制口径。
- [ ] 范围选择器：全部 + 各学期。
- [ ] 绩点试算弹窗（标题「绩点试算」、默认 3.50/3/85、字段校验、预计绩点/所需分数/可达性、不可达与超范围文案）。
- [ ] 成绩分析：分布面板 + 学期趋势图 + 非数值/零学分说明口径。
- [ ] 搜索、类型筛选（全部/必修/限选/任选/体育）、排序菜单（学分/分数/绩点）。
- [ ] 成绩行卡片：分数、单科绩点、学分、性质标签、稳定排序。
- [ ] 隐藏成绩开关：隐藏后「成绩明细已隐藏」「绩点、均分和成绩已隐藏」，状态跨重启。
- [ ] 空态文案、加载与错误态。
- [ ] 与 A3 考试分段同屏联动、底部留白。
- 退出条件：逐项有 v5.1.1 对照截图与设备证据，计算对拍通过。

### A3 考试页对齐

- [ ] 下次考试卡片（倒计时、考场信息）。
- [ ] 学期范围选择器；按状态分组（进行中/即将开始/时间待确认/已结束）的分组标题与排序，v5.1.1 无状态筛选控件。
- [ ] 考试卡片（时间、地点、座位、状态）与考试详情 sheet。
- [ ] 复习任务添加：日期与时段选择、已有任务冲突提示、保存/更新失败提示。
- [ ] 空态与底部留白。
- 退出条件：同 A2。

### A4 学分与培养方案对齐

- [ ] 学分修读进度页完整 UI：官方培养方案卡、通识选修要求卡、总览卡、三维度（性质/修读情况/建议修读学期）与二级筛选、分组列表、课程瓦片、标签、过期提示。
- [ ] 学分模型对拍：已修/在修/未修、计划外课程、通识选修学分边界。
- [ ] 培养方案页（统计 + 学期区块）。
- [ ] 培养方案 PDF 链接发现→下载→解析→缓存，全量同步触发，失败原因可读。
- [ ] 写回与旧 `pdfPlan` 数据迁移。
- 退出条件：同 A2，另加 PDF 解析夹具回归。

### A5 校历页对齐

- [ ] 学期列表：已同步与内置合并、当前周标注、点击跳到开学月。
- [ ] 月历：日格、上课/放假标记、月份切换、日期点击。
- [ ] 法定节假日列表（只标放假不标补班）。
- [ ] 我的日程。
- [ ] 内置校历与节假日数据迁入插件资产。
- 退出条件：同 A2。

### A6 综合页对齐

- [ ] 常用链接：新教务（教务/课表/成绩/考试）、老教务（成绩与学籍）、实验教务（实验课表）、一站式大厅，含「需校园网 / aTrust」徽标。
- [ ] 校历入口、特色培养/创新班入口、班车时刻（首末班 + 展开全部）、校园电话、校园服务/设施、aTrust 横幅。
- [ ] 综合页管理：拖动排序、固定/取消固定、显示/隐藏、恢复默认、保存与失败提示。
- [ ] 链接打开与失败降级。
- 退出条件：同 A2。

### A7 创新班对齐

- [ ] 25 个班与依托单位分组（单位多的在前，组内保持原序）。
- [ ] 班名/内容搜索与无匹配空态。
- [ ] 招生简章入口（外链，失败不弹错误）。
- [ ] 班级详情页（段落与加粗小标题）。
- [ ] `data/innovation_classes.dart` 数据迁入插件资产。
- 退出条件：同 A2。

### A8 数据源、统一认证与教务同步对齐

- [ ] 数据源页：校园网/aTrust 常驻提示、校园身份卡（手机号、会话状态、登录入口）、三系统数据源卡与旧系统分组、上次同步成功、同步变更、全量/轻量同步动作。
- [ ] 登录：统一认证 CAS 密码登录、短信验证码（发送/倒计时/错误）、图形验证码、会话保持/过期/登出、UA 轮换。
- [ ] 教务适配：jwglxt 全量（课表/成绩/考试/培养方案/学籍）、aexp 实验课表、matrix 成绩与学籍、`generic_parser` 表格识别。
- [ ] 同步：全量/轻量范围、进度、写回、同步变更 sheet、失败与重试、`background.sync` 任务。
- [ ] 凭据安全存储（跨重启），日志脱敏。
- [ ] 旧数据迁移：`sources/campus`、`pdfPlan` 旧字段 → 插件存储，回归覆盖。
- 退出条件：同 A2；认证与抓取以合成/受控夹具验收，真实账号只做用户本机手工冒烟。

### A9 正式发布与总验收

- [ ] `cn.swust.campus-v2` 进入官方 catalog（签名、摘要、权限、隐私声明、兼容 range）。
- [ ] v5.1.1 → v5.2 + 插件升级路径：安装引导、旧数据迁移、停用/卸载回退时主干仍可启动。
- [ ] 全量对齐矩阵逐项复核并签署「已完成」。
- [ ] Android 模拟器全流程 + 鸿蒙三折叠形态（需重新拉起 HDE 模拟器）截图验收。
- [ ] `flutter analyze --no-pub`、`flutter test --no-pub`、插件仓库校验、CI 全绿。
- 退出条件：对齐矩阵 100% 有证据；总计划状态更新为结项。

## 5. 每项完成的证据要求

1. 5.1.1 基准：源文件 + 行号 + 基准截图。
2. v2 实现：插件版本 + 源码/资产位置。
3. 自动化：对拍测试或单测（算法用测试向量，交互用 widget 测试）。
4. 设备：Android 模拟器截图 + UI 树 + logcat 无异常。
5. 记录：`docs/acceptance/` 验收文档 + 本计划状态表 + `docs/plans/README.md` 更新日志。

质量门：`flutter analyze --no-pub` 无问题；`flutter test --no-pub` 全通过；插件仓库 `tools/validate_repo.py` 通过；CI Release 工作流全绿。用例总数只作当轮记录，不代表当前 HEAD：2026-12-25 宿主 full suite 主验收 839/839 通过（D-35 收尾），历史另有 `da896fd` 779/779 与 0.1.34 轮 760/760；本页不把任一数字当作当前基线，每轮以当轮实测为准；第十三轮（2026-12-26，协议 1.7.0）宿主 `flutter test` 1063 通过、`flutter analyze` 与 `dart format` 通过，同样只作当轮记录；第二十轮（2026-12-28，协议 1.20.0）宿主 full suite `flutter test --no-pub` 1195/1195 通过、`flutter analyze --no-pub lib test tool` 无问题、`dart format` 0 改动，前一轮验收记录里 `test/app_state_plugin_store_test.dart` 的 Windows 临时目录 `tearDown` 偶发失败已在本次全量中通过，不再算当前失败。

## 6. 执行协议

- 一轮只聚焦一个主阶段，但应在同一轮连续完成多个相关切片，至少连续推进 60 分钟；达到 60 分钟且完成可验收里程碑时收尾，仅在上下文将耗尽、遇到外部阻塞或用户要求暂停时允许提前收尾。提交、推送和单次测试全过属于轮内检查点，不得作为短轮收尾理由。
- 具备 OpenCode Go 时，把范围明确的实现/审查/验证交给 `opencode-go/deepseek-v4.1-flash`；主代理负责计划、敏感判断、代码审查、测试与集成；模型不可用要明说，不得静默替换。
- 子代理只接收最少上下文，不给真实账号、凭据、个人数据。
- 阶段结束时更新本页状态表并写验收记录；每轮收尾时验证后提交并 `git push origin main`（GitHub + AtomGit 双推）；保留与任务无关的用户改动。
- 只使用合成/脱敏夹具做自动化与设备验收。

## 7. 状态表

| 阶段 | 状态 | 证据 | 备注 |
| --- | --- | --- | --- |
| A0 基线冻结与前置收尾 | 已完成（2026-12-24） | 矩阵 352 条、测试向量 100 组 + 8 条可执行、底座缺口 31 条、v5.1.1 基准截图 22 张、0.1.11 模拟器 | 同步变更 sheet 需先同步，归 A8 补采 |
| A1 底座通用能力补齐 | 进行中（第 1–32 切片） | 计算/图表/对话框/sheet/选择器/日历/刷新等，见第 10 节与各版本验收；协议 1.1.0–**1.28.0**（1.6.0：toggle/select/collection 控件动作接线、`collapsible.countFrom`；1.7.0 视觉参数；1.21.0：`table_classify`/`parse_timetable_table`/`select.maxWidth`；1.22.0：`calendar.markLabels` 与 mark `label`；1.23.0：flow `random_string`；1.24.0：`extract.optional` 支持 `format: json`；1.25.0：`semester_terms`/`calendar_terms`；1.26.0：`parse_timetable_tables` 整页课表扫描；1.27.0：视图 v2 `row.mainAxisAlignment`；1.28.0：`cellBlockSelector` 单元格多课程块与 `parse_timetable_rows` 列表行归一化）；第二十四轮定向实跑 `test/generic_table_flow_test.dart` 32/32、`test/declarative_table_grid_test.dart` 11/11、`test/grade_trial_projection_vectors_test.dart` 3/3、`test/source_sync_flow_test.dart` 18/18、`test/host_protocol_version_test.dart` 7/7、`test/external_plugin_source_sync_flow_test.dart` 4/4，全量套件未在本轮重跑 | 余 D-11、D-26、D-30 起 |
| A2 成绩页 | 进行中 | 0.1.12–0.1.15、0.1.39/0.1.40；设备：范围下拉可见「全部修读记录」，`.45` 空库曾出现重复范围与 0 分卡片，`.46` 空库改为原版空成绩态（G-06 仍「部分」）；`.49` 离线：分析拆分「筛选口径 vs 全量口径」、标题随筛选计数、试算 `errorText`/`rangeErrorText`；`.50` 设备上机：清空分数报「请输入有效数字」、101 报范围提示且都清旧结果、重开为 3.50/3/85（G-37/G-38 已具备），切学期标题「8 条」与分布合计一致（G-21），两学期趋势 3.06→2.88 与 80.6→80.1 仍在（G-26 已具备）；`.51` 离线筛选管线（不及格→类型→关键词→排序，标题 12→4→0）；`.53` 成绩范围流；`.54` 成绩洞察流（试算 7 条向量、N 门口径、趋势/逐课口径）；`.55` flows 与 `.54` 一致；`.56` 设备首开 0 门，根因宿主 onLoad 未执行 followUps，已修（widget 回归 + 全量 1058 条/`analyze`/`format` 通过），重装修复版宿主后实机 8→1 门（大学物理），`logcat` 零错误；`.57` 离线：`setGradeFilters` 追加 7 个成绩行派生字段（`retakeTag57`/`courseTypeTag57`/`degreeTag57`/`cardBorder57`/`scoreRaw57`/`scoreTextRaw57`/`hasScoreSuffix57`）+ 视图补丁（`itemBottomPadding` 8、`tag` 4/9px/12%、分数 19px、排序 tooltip 与勾选/accent、`segmented.topInset` 4），`verify_v2_0_1_57_grade_api.dart`、`verify_v2_0_1_57_ui_views.dart` 原样 `ALL PASS`；`.58` 把 `refreshAcademics`/`setGradeSemester` 改为按成绩行生成学期选项，`verify_v2_0_1_58_grade_scope.dart` `ALL PASS`（默认 8 行原序、两个有成绩学期、失效回退）；`.59` 补 G-43 关键词 `trim` + 大小写不敏感（`verify_v2_0_1_59_grade_search.dart` `ALL PASS`、SDK `VALID` digest `3f5a86cf…`、`views.json` 与 `.58` 一致）；设备只装宿主 1.7.0 debug + 既有 `.56` 插件，成绩页 8 门与排序菜单（默认顺序/按学分/按成绩/按绩点、标题回写并清回）点按通过，`.57`/`.58`/`.59` 插件未装 | G-47 计数需视图用 `{{count}}`；`.47` 设备遗留首屏无成绩行、统计三列过高、进度入口分离、试算顺序；像素留 A9 |
| A3 考试页 | 进行中 | 0.1.13/0.1.16/0.1.25/0.1.26/0.1.29；设备（空库）：空态跳数据源、三源卡与登录表单可见；`.56` 离线：后端 `titleTone56`/`dateTone56` + 考试视图补丁，`verify_v2_0_1_56_exams_api.dart` 与 `verify_v2_0_1_56_ui_views.dart` `ALL PASS`（E-10/E-27/E-28/E-31/E-33 升部分）；`.56` 设备（`user12`，宿主 debug + 0.1.56 QA 包 `f0bfaeb5…`）：设置显示 v0.1.56，考试面板「全部考试」、最近卡图钉与「11 天」、「时间待确认」无日期单行紧凑、「已结束」组，`logcat` 无致命错误 | 真实网络与 `G-08` 未测；成绩首开 8→1 已实机复验、像素未逐项对照；E 条目保持部分 |
| A4 学分与培养方案 | 进行中 | 0.1.17/0.1.24；0.1.41 `febc6ca`、0.1.42 `a4649fe`；`.45` 已验签上机，培养方案链未点按；`.48` 离线补要求三态（C-10，UI 验证器 `ALL PASS`）、空态入口与说明（C-33/C-34）、issue 提示（C-35）、头卡字段（C-36）、学分格式（C-37）、学期合并（C-38）；`.50` 离线补 `%PDF-` 魔数（C-46）与专业过滤通用词（C-55）；`.50` 设备：要求 4 行各只显示「已修」37/160、31.5/120、6.5/40、4/8，方案页 11 条 160 学分、1–5 学期 4/2/2/2/1 条合计 14/8/7/6/2、无空标点 | `C-10` 的「已修 X / Y」落在下一行；`C-36` 学院/版本分行、统计上下排；`C-38` 组内顺序；`C-37`「3.0」尾零；`C-45`–`C-48` 的 PDF 链仍只有离线证据；2 MiB 上限、3 候选重试、默认下载失败文案未做 |
| A5 校历 | 进行中 | 0.1.18/0.1.19；设备：无页内重复返回、12 月↔1 月；`.48` 离线：无假期/无日程整块隐藏（L-15/L-18）、说明文案（L-16）、日程升序 Top10；宿主 `_V2CalendarView` 已按周一网格渲染（L-09 升「部分」）；`.50` 设备：9/1 开学 · 1/18 结束、放假说明原文、7 个假期升序、日程 12/24 09:00–10:00 与 12/25 19:00–20:30、无搜索排序 | 余「休」角标（L-13）、日期详情与像素对照 |
| A6 综合页 | 基本完成 | 0.1.20/0.1.22/0.1.23；设备：管理入口同排、固定/隐藏/恢复默认、拖动排序与语义标签成立（H-22 已具备） | 外链可达性留 A9 |
| A7 创新班 | 基本完成（0.1.21） | 25 班 14 单位、搜索与详情；设备：`IoT` 1 班 1 单位、点左上角返回保留查询（I-03）；`.50` 系统返回与左上返回都正常并恢复入口位置（I-10 已具备） | `.47` 曾出现系统返回退桌面；招生简章外链未验 |
| A8 数据源、认证与同步 | 进行中 | 0.1.30–0.1.50；`.45`/`.46`/`.47` 上机；S-55~S-60 调课表单已点按；轻量/全量按钮、登录表单内 info/error、通用验证码弹窗均为离线核对（A-13/A-24/A-25/A-26 升「部分」）；真实登录、三源同步与写回未验 | D-35 后台声明仍缺，`catalog.json` 未改；验证码弹窗文案与输入规则未对齐 |
| A9 发布与总验收 | 未开始 | | |

第二十三轮对状态表的补充（2026-12-28，`.92`/`.93`，纯离线）：A2 的成绩页下拉不再走本地重算——`.93` 的 `academics` 声明 `pullRefreshAction: "gradesSync"` 与 `sourceSync.gradesSync` 单源 `jwglxt`（`0.1.93/views.json:3154-3160`），组动作 `syncJwglxtGrades`（`0.1.93/flows.json:17227`）复用 `syncJwglxtFull` 的门禁与成绩步骤，`verify_v2_0_1_93_grades_pull.dart` 10/10；`onLoad`/`onTick` 仍为本地 `refresh`，真实网络与验证码分支、设备下拉未验，`G-04` 维持「部分」。A4 的学分进度 trailing 行在 `.92` 加上 `row.mainAxisAlignment: "end"`（`0.1.92/views.json:453`），依赖协议 1.27.0，`.92` 未上机，`.90` 设备画面里的对齐差仍在，`G-16` 维持「部分」。A8 的 `syncMatrixFull` 在 `.92` 接入 `parse_timetable_tables`（`0.1.92/flows.json:10529-10536`，`headerRows: 5`、`allowEmpty: true`），`verify_v2_0_1_92_timetable.dart` 8/8，真实矩阵页与设备未验，`S-31`/`S-32` 维持「部分」。三处都不改变阶段结项状态。

第二十四轮对状态表的补充（2026-12-28，协议 1.28.0、`.93` 设备安装、`.94` 接线中）：A2 的 `.93` QA 临时签名离线包已装到 `user12`，成绩页合成数据显示 3.65/80.1/3.59 与 37.0/54.0，试算默认 3.50/3/85 输出 2.97 并判超五分制上限，全程无网络请求、app PID 定向 logcat 零命中；界面结构按 v5.1.1 基准（左列主 GPA + 右列两行指标）核对一致，未做像素级视觉验收，视觉评级不升。A1/A8 的课表能力：协议 1.28.0 补 `cellBlockSelector` 与 `parse_timetable_rows`，`S-13` 单元格换行测试（`test/declarative_table_grid_test.dart:125`、`:146`）与 `S-14` 的 `cellBlockSelector`/列表行/`#kblist` 合成链路（`test/generic_table_flow_test.dart:1215`、`:1262`、`:1300`、`:1333`、`:1369`）均通过；插件 `.94` 仍在接线，`S-14` 维持「部分」。A2 的试算数据面：快照补 `simGpa`/`simCredits`/`simCreditsText`，`test/grade_trial_projection_vectors_test.dart` 3/3 覆盖 3-1~3-10 向量与 3.3 反例，`G-39`/`G-41` 不改评级。宿主 `sourceSync` 组 followUp 收敛为组级单次调度，`test/source_sync_flow_test.dart:714`、`:761` 通过，`G-04` 同步该证据。各阶段均未结项。
第二十五轮对状态表的补充（2026-12-28，协议 1.29.0、`scan_generic_page`、`.94` 接线与本地 QA 签名）：A1/A8 的通用页面扫描已从「分类器未实现」推进到宿主能力落地——`GenericPageScanner.scanPage`/`scanPages`/`scanDocument`（`lib/plugins/runtime/generic_page_scan.dart:61`、`:78`、`:125`）按表头特征把页面拆成课表/成绩/考试并聚合，flow 操作 `scan_generic_page` 自 1.29.0 注册（`declarative_flow.dart:92`、执行 `:2018-2045`、解析 `declarative_flow_parse_part.dart:3335-3382`），输入接受 HTML、HTML 数组与 `fetch_urls` 结果数组（`declarative_flow_helpers.dart:214-242`），`test/generic_page_scan_test.dart` 10/10 与 `test/host_protocol_version_test.dart` 8/8（含 1.29 门禁）本轮全过；`S-34` 只换证据，因缺设备与真实页面样本维持「部分」。A8 的 `.94` 已接线并通过 `verify_v2_0_1_94_timetable_fallback.dart` 10/10（与 `.92` 8/8、`.93` 10/10 合计 28/28），`syncMatrixFull` 121 步、`cellBlockSelector` 与 `matrixCourseCount==0` 回退闸门齐备；`.94` 只有 `build/emulator-smoke` 下的本地 QA 签名离线包，未进 `catalog.json`、未上架，也未安装到 `user12`（`activeVersion` 仍为 `0.1.93`）。上述阶段均未结项；真实教务页面、真实网络与设备验收仍缺。

## 8. 风险与待决

- 声明式运行时表达能力：A0 盘点后，若 5.1.1 某界面无法用现有 v2 组件表达，在 A1 增加通用组件/动作；不得在宿主写校本专用分支。
- 真实教务登录（验证码/短信/aTrust）无法在自动化中用真实账号验收：用合成响应与录制形态夹具覆盖解析与状态机，真实链路只在用户本机手工冒烟。
- 会话与数据迁移复杂度高：旧保险库字段 `sources/campus`、`pdfPlan` 需保持 round-trip，迁移失败可回退。
- 旧本地模型 AI 不纳入对齐（2026-12-24 用户确认）；AI 助手另立 [AI 助手对话页计划](AI_CHAT_PLAN.md)。
- 鸿蒙 `hdc` 当前无设备在线，A9 前需重新拉起模拟器；当前 Android 模拟器 `emulator-5554` 在线。
- 文档漂移：P10 状态矛盾、质量门数字 516 已过期，A0 一并修正。

## 9. A0 执行记录（2026-12-24）

已完成：

- 0.1.11 收尾：`test/gpa_projection_flow_test.dart` 增加 `reachable` 输出断言（可达/不可达）；模拟器实测 3.5 / 2 / 90 → 4.00 / 85.0 / 可达；记录写入 [v2 草稿验收](../acceptance/v2-draft-plugin-2026-12-23.md)。
- [SWUST_V511_PARITY_MATRIX.md](SWUST_V511_PARITY_MATRIX.md)：352 条逐项矩阵（成绩 60、考试 40、学分与培养方案 55、校历 24、综合页 36、创新班 32、数据源与认证 45、教务抓取与同步 60），行号取自 tag `v5.1.1` 源码。
- [SWUST_V511_TEST_VECTORS.md](SWUST_V511_TEST_VECTORS.md)：100 组公式与测试向量；可执行部分落为 `test/v511_gpa_projection_vectors_test.dart`（7 组向量 + 1 组越界用例，共 8 条）。
- [SWUST_V2_RUNTIME_GAPS.md](SWUST_V2_RUNTIME_GAPS.md)：底座缺口 31 条（D-01–D-11、D-20–D-26、D-30–D-42，编号不连续，「D-01 至 D-42」不是 42 个条目）与 A1 实施顺序。
- [v5.1.1 基准验收](../acceptance/v511-baseline.md)：从 tag `v5.1.1` 构建 `5.1.1-debug`（versionCode 102）并采集 12 张基准截图（课表、成绩、考试、综合、综合管理弹窗、综合下半、校历、创新班列表/详情、设置、数据源、培养方案）。
- 质量门：`flutter analyze --no-pub` 无问题；`flutter test --no-pub` 606/606 通过。

A0 第 2 轮（合成数据基准，2026-12-24）：

- 新增 `test/fixtures/v511_synthetic_backup.json`：由 tag `v5.1.1` 模型代码生成的纯合成备份（2 学期、13 条成绩、6 场考试、20 条培养方案课程、4 个要求节点、2 条日程、11 条课程记录的 `pdfPlan`）。
- 在 v5.1.1 模拟器上通过「设置 → 从备份恢复」导入夹具，补采 10 张数据依赖基准截图（成绩总览、成绩分析、试算弹窗初始/结果、隐藏成绩、学分页按性质/按状态、考试有数据、培养方案有数据），清单与实测文案见 [v5.1.1 基准验收](../acceptance/v511-baseline.md)。
- 新确认：v5.1.1 考试卡片无详情弹窗；考试页无状态筛选；试算不可达文案为「按输入学分计算，目标超过五分制上限」。
- A0 退出条件全部满足（同步变更 sheet 需同步后采集，归 A8）。下一步 A1：按 [SWUST_V2_RUNTIME_GAPS.md](SWUST_V2_RUNTIME_GAPS.md) 补齐通用底座能力。
- 范围已确认（2026-12-24）：主壳底部导航差异与旧本地模型 AI 均不纳入对齐；AI Agent 作为新框架核心功能单独推进，见 [AI 助手对话页计划](AI_CHAT_PLAN.md)。

## 10. 版本执行记录（0.1.32–0.1.48，历史结论）

| 版本 | 交付要点 | 证据级别 |
| --- | --- | --- |
| 0.1.32 | 入口收口、内置浏览器、短信登录单流程、轻量/全量同步预览 | 合成 + 签名 + 模拟器（到达登录表单，未发码） |
| 0.1.33 | 数据源页复刻、三源卡、登录/退出、同步编排 | 签名 + 模拟器（页面与表单可见） |
| 0.1.34 | 顺序无关 `map_records`、AEXP/matrix 有界同步、三源开关 | 签名 + 模拟器（授权记忆） |
| 0.1.35 | 学籍/培养方案写回、会话恢复、逐源状态与底部反馈 | 签名 + 合成；无设备验收 |
| 0.1.36/0.1.37 | 逐源状态详情、源卡进度与结构化错误 | 静态 + 合成；未做正式发布签名、未上设备 |
| 0.1.38–0.1.40 | 考试分组守卫、成绩隐藏联动、试算入口、明细折叠 | 静态 + 合成；无独立验收文档 |
| 0.1.41/0.1.42 | 培养方案 PDF 候选、课程记录识别、学年分组 | 插件仓 `febc6ca`/`a4649fe`；离线 |
| 0.1.43–0.1.46 | 成绩范围与 PDF 记录、考试/日程字段；`.46` 视图（G-06 空态、C-10 两态、空态路由）；提交 `8d1e136` | 离线 + `.46` 临时签名上机（未登录、未同步） |
| 0.1.47 | 空成绩、学期对比与口径、考试分组、日历排序；提交 `7d52c62`、digest `ef28c08a…`，SDK 与两套验证器通过 | 已双推；`.47` 升同一隔离用户，设置 v0.1.47、五栏保留，未登录未同步 |
| 0.1.48 | 要求三态与可见门控、空态入口与 issue 提示、头卡字段、学分格式、学期合并；校历放假/日程上限与空态隐藏 | 插件仓本地 HEAD `180b367`（未推送、未签名）；`verify_v2_0_1_48_flows.dart` 6/6；`verify_v2_0_1_48_ui_views.dart` 在 C-10 行过滤断言失败 |

结论：0.1.36 起没有正式发布签名设备包，`.46` 仅本地临时签名上机；`.48` 仍只在本机工作树。A8 不结项，真实登录、真实同步与真实 PDF 未验证。

## 11. 台账复核与现行统计（2026-12-26）

- 九次复核已合并，中间统计（91/105/156、93/150/109、95/174/83、95/185/72、95/198/59、99/201/52、100/210/42、99/224/29、101/222/29）不再作为口径。现行（第二十四轮，插件 `.93` 工作树与 `.94` 接线中 + 宿主协议 1.26–1.28，覆盖到 2026-12-28）：352 条，107 已具备 / 245 部分 / 0 缺失 / 0 不可判定；分模块 G 14/46/0、E 13/27/0、C 12/43/0、L 10/14/0、H 22/14/0、I 27/5/0、A 9/36/0、S 0/60/0。第二十/二十一轮口径（107/237/8、107/241/4）只代表各自轮次结束时点；第二十二轮 `S-10`/`S-20`/`S-31`/`S-32` 由缺升部分，第二十三轮只补 `G-04`/`G-16`/`S-31`/`S-32` 证据，第二十四轮只补 `S-13`/`S-14`、`G-39`/`G-41`、`G-04` 证据与 `.93` 安装链设备记录；245 条仍为部分、A9 未开始，不能判为对齐完成。
- 第十四轮复核（2026-12-27，`.58`–`.66` 成绩切片，纯离线）：`G-15` 由「缺失」升「部分」（`.66` 主次指标改为左右两列 + 10.5px 标签 + 13.5px 数值，`verify_v2_0_1_66_theme_grade_ui.dart` 四条 360/320dp light/dark widget 断言无溢出）；`G-09` 由「部分」降「缺失」（`.66` 重排移除「累计」徽标，同验证器 `:263`/`:410` 断言不存在，属回归）。`0.1.66` 未跟踪、未签名、未进 `catalog.json`、未装设备；设备最后一次记录仍是 `.56`。本轮证据纠正覆盖 `G-04`/`G-06`/`G-07`/`G-08`/`G-12`/`G-13`/`G-14`/`G-16`/`G-17`/`G-18`/`G-19`/`G-21`/`G-22`/`G-27`/`G-29`~`G-32`/`G-39`/`G-41`/`G-43`~`G-46`/`G-49`/`G-50`/`G-53`/`G-55`，逐条证据见矩阵同编号行。
- 第十三次复核（协议 1.7.0 + `.57`/`.58`/`.59`；设备只装宿主 1.7.0 debug + 既有 `.56` 插件）：`G-52`/`G-56` 由「缺失」升「部分」（1.7.0 视觉参数 + `.57` 补丁脚本，`verify_v2_0_1_57_grade_api.dart`/`verify_v2_0_1_57_ui_views.dart` 均 `ALL PASS`）；`G-50`/`G-51`/`G-53`/`G-54`/`G-55`/`G-57`/`G-58`/`G-59`/`G-60` 只补离线证据，状态仍「部分」。三版插件未上设备，不升「已具备」（设备侧只验了宿主渲染既有 `.56` 插件的成绩页 8 门与排序菜单点按）；四个验证器（含 `.59` `verify_v2_0_1_59_grade_search.dart`）原样直跑 `ALL PASS`、`plugin_sdk validate` 均 `VALID`、`validate_repo` 通过，宿主 `flutter test` 1063、`analyze`/`format` 通过。
## 27. 2027-01-01 重算（0.2.x 重基线之后）

重算动机：台账最后一次更新停在插件 `0.1.94`、宿主协议 `1.29.0`，之后经历了 `0.2.3` 重新以 `0.1.111` 为基线、以及当前在用的 `0.4.1`（45 条流程，`hostRange >=1.39.0 <2.0.0`，宿主 `kHostProtocolVersion = '1.39.0'` 与之匹配）。旧计数不能再直接引用。

### 27.4 计数更正（2027-01-01 15:5x）

前几轮按「行首词」重算时把 3 行误判为「未标注」，原因是单元格正文里含有裸竖线 `` ` `` 内的 `|` 或转义符，导致简单 `split('|')` 错位。改用**反引号感知的分列**后复算：

| 口径 | 已具备 | 部分 | 缺失 | 未标注 |
| --- | ---: | ---: | ---: | ---: |
| 反引号感知分列（现行） | 351 | 0 | 0 | 1（C-50，单元格含裸竖线导致定位错位，正文含「已具备」） |

即：按文档记载，**352 条已无「部分」与「缺失」**；此前 20 条「部分」已在本轮逐条处理完毕（改判 19 条 + 实际修复 1 条）。

剩余工作不是改评级，而是**把 243 条引用 `0.1.x` 制品的证据换成现行 `0.4.x` + 宿主 1.39.0 的证据**——这是「重新取证」那一半要求。

## 28. 现行证据批次（2027-01-01）

**制品口径**：宿主协议 `1.39.0`、调试包由当前 `main`（`6deca41`）构建安装；插件 `0.4.4`（digest `0de169f4…`）已装机，`activeVersion=0.4.4`。

**设备**：真机 `320244685900`（NX302J），非模拟器。

**本批次覆盖**：G（成绩页）与 E（考试页）两个模块。取证材料：

| 材料 | 路径 | 内容 |
| --- | --- | --- |
| 成绩页 | `build/ev-g.png` | 成绩/考试切换、绩点统计卡、学分进度、成绩分析（分布 + 学期趋势）、绩点试算入口、明细搜索/筛选/排序 |
| 考试页 | `build/ev-e.png` | 最近一场考试（倒计时、地点、座位、安排复习）、时间待确认分组、已结束分组、同步考试、全部考试筛选 |
| 数据源页 | `build/d3.png` | 源卡「上次成功 24 天前」独立行、状态徽标 |
| 质量门 | `.test-run.log` | `flutter test` **1725/1725 通过**；`flutter analyze` 无问题 |

矩阵中 G、E 两模块原先引用 `0.1.x` 制品的行，已在本批次追加「现行证据」标注，指向本节与上述截图。其余模块（A/C/S/H/I/L）待下一批次。


### 28.1 第二批（H/I/L）

| 材料 | 路径 | 内容 |
| --- | --- | --- |
| 综合页 | `build/ev-h.png` | 入口访问说明卡、校历与学业分组、教务数据分组、右上排序入口 |
| 创新班 | `build/ev-i.png` | 搜索、招生简章跳转、25 个班·14 个依托单位、按学院分组与计数、班级简介 |
| 校历 | `build/ev-l.png` | 学期日期与「同步校历」、学期列表（未同步标记/开学日/周数/结束日/当前徽标） |


### 28.2 第三批（A/C/S 逻辑与协议类）

A、C、S 三模块的条目多数是流程结构、字段映射与协议行为，不靠页面截图取证。本批按「制品 + 测试」口径换证：

| 材料 | 内容 |
| --- | --- |
| 插件 `0.4.4` 制品 | `flows.json`（45 条流程）、`manifest.json`（`hostRange >=1.39.0`）、`views.json` |
| 宿主 `1.39.0` | `kHostProtocolVersion = '1.39.0'`，与插件 hostRange 匹配 |
| 全量测试 | `flutter test --no-pub` **1725/1725 通过**；`flutter analyze` 无问题 |
| 实跑链路 | 真机短信登录成功、jwxt/实验教务同步成功、验证码链路由 `test/captcha_semantics_test.dart` 两例锁定 |


## 29. 审计推翻与修复记录（2027-01-01 傍晚）

三个独立子代理按代码逐块审计后，推翻了第 27/28 节的部分结论，据此修复：

| 项 | 审计结论 | 本轮修复 |
| --- | --- | --- |
| 培养方案页 | 页面开关 `planPdfHasAny` 只由旧保险库 `pdfPlan` 投影，声明式导入从不写它，新装用户整页空态 | 宿主 `plugin_data_snapshot.dart` 改为**优先取当前仓库 `planCourses`**（旧保险库仅兜底），并补 `planCourseRowsFromRepository`/`planDegreeRowsFromRepository` 与 3 条回归测试 |
| 手册入口 | 「手动更新培养方案」藏在 `varEquals: true` 分支，空态点不到 | 插件 0.4.5 在空态分支加「从教务拉取培养方案」按钮 |
| 课表空结果 | `t95RequireTimetable` 用 `onFail: continue`，随后无条件写 `state=success` | 0.4.5 改为硬断言，空课表不再静默写成功 |
| 考试轻量 | 垃圾页/登录失效被当成「0 场考试」写成功 | 0.4.5 增加响应形状断言（响应须含 `items`） |

**仍未处理**（下一批）：实验教务 4 学年全盖当前学期、老教务课表缺失、`recoverSessionCaptcha`/`gpaTrial`/`gradeScope`/`detectJwglxtSite` 未接线或死流程、`supportedAppVersions` 不生效、`ai.tool` 对有权限插件一律排除、`session_renew_captcha` 空承诺。

**结论**：第 27/28 节的「352/352 已具备」是**文档口径**，已被本节的审计推翻；真实功能缺口以本节为准。

