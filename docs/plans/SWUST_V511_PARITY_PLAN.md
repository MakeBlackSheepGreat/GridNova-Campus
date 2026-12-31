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
- 第九次复核（`.48`/`.49`/`.50` 离线 + `.47`/`.50` 设备）：由「缺失」升「部分」11 条——`G-46`、`L-09`、`H-28`/`H-32`/`H-33`/`H-34`/`H-35`、`A-13`/`A-24`/`A-25`/`A-26`；`G-37`/`G-38` 由「缺失」升「已具备」，`G-26` 由「部分」升「已具备」（`.50` 设备：清空分数与 101 两种错误文案、清旧结果、重开回 3.50/3/85；切学期后趋势 3.06→2.88 与 80.6→80.1 仍在）；`G-27` 降「部分」（口径仍 5 行未随「只看不及格」收敛）；`I-10` 因 `.47` 退桌面一度降「部分」，`.50` 复测系统返回与左上返回都正常并恢复入口位置，按设备证据恢复「已具备」；`C-10`/`G-21`/`G-47`/`C-46`/`C-47`/`C-55`/`S-57`/`I-03`/`E-13`/`E-31`/`E-32`/`G-05`/`G-07`/`G-15`/`G-16`/`G-19`/`G-33` 只改证据。复跑结果：`.48` flows 6/6 与 ui_views `ALL PASS`、`.49` flows 3/3 与 ui_views 4/4、`.50` plan_pdf 5/5，`plugin_sdk validate` 对 `.50` 给出 `VALID`/digest `5dc85ac2…`。
- 第七次复核的 12 行修正保留：`E-13`/`E-14`/`E-21`、`C-15`/`C-30`/`C-31`/`C-33`/`C-34`/`C-36` 升「部分」（离线）；`G-08`/`G-09`/`G-17` 只改证据。
- 第八次复核（`.48` 离线）：`L-05` 升「已具备」；`C-35`/`C-37`/`C-38`、`L-16`/`L-23`、`A-35`/`A-36`/`A-37`/`A-39` 由「缺失」升「部分」；`C-10`/`C-33`/`C-34`/`C-36`/`C-39`/`C-40`/`C-42`/`C-44`、`L-09`/`L-13`/`L-15`/`L-18`/`L-19`/`L-20`/`L-24`、`A-27`/`A-30`/`A-34` 改证据与过期描述。
- 上一轮保留：`H-22` 升「已具备」；`E-03` 降「部分」；`C-41`/`C-42` 与 `G-29`/`G-30`/`G-31` 由「缺失」升「部分」（宿主 1.4.0 + `.46` 视图绑定，离线）；`S-55`~`S-60` 补设备证据（`S-57` 的双「周」在 `.47` 已修正）；`.47` 另把 `G-20`/`G-25`/`G-27`/`E-17` 升「已具备」。
- 352 条编号无缺号无重复，355 处行号引用（同文件多段行号按 1 处计）均落在 `v5.1.1` 源码行数内；复算命令见矩阵〈覆盖统计〉。
- `.50` 设备主验（隔离用户，`.47`→`.50` 商店更新）：成绩试算两种错误文案与清旧结果、学期标题「8 条」与分布 8 一致、两学期趋势、`C-10` 4 行只显示「已修」、方案页 11 条 160 学分与 1–5 学期 4/2/2/2/1 条、创新班返回链路、校历 9/1–1/18 与 7 个假期升序均通过；`logcat` 最近 1500 行无致命错误。缺陷：只看不及格未联动分布/口径/明细计数，方案页学院版本分行、统计上下排、组内顺序与「3.0」尾零，`C-10` 的「已修 X / Y」落到下一行。

## 12. 插件链 `.43`–`.50` 与设备口径

- 插件仓 `574be79` 已双推 `.43`–`.45`。本机 `plugin_sdk validate`：`.43`＝`3a4c8e7b…`、`.44`＝`9226cdee…`、`.45`＝`5bc0bc7d…`（补 `sortDate`）。`b6a76aa5…` 是补 `sortDate` 前的测试包，只用于设备取界面证据，不再作为制品标识。
- 链验证：`verify_v2_0_1_45_list_scope.dart` 9/9；`verify_v2_0_1_44_plan_pdf_records.dart` 对 `.45` 9/9；SDK validate 通过。`.43`–`.45` 未做正式发布签名、未进 `catalog.json`。
- 设备：`gridnova_api36` / `emulator-5554`，API 36，隔离测试用户空库。`.45` 测试包验签安装后导航未热更新，强退冷启动 2506 ms 出现五栏；保留数据卸载后底栏回到 3 项，按 `574be79` 验签重装 `5bc0bc7d` 无需重启即显示成绩/综合两栏、设置「登录与同步」v0.1.45 与五栏，未登录未同步。逐屏结论见验收记录第 4 节。
- `.46`：提交 `8d1e136`，`c1a954af…` 本地临时签名、SDK verify 通过；已由 `.45` 压缩包更新，设置立即显示 v0.1.46、五栏保留。`G-06` 空态成立但图标与落点不同，仍「部分」；`C-10` 只有 `passed` 两态；`refreshPlanState` 未接到 `plan.onLoad`。
- `.47`：提交 `7d52c62`、digest `ef28c08a…`，SDK 校验与两套验证器通过，已双推；同一隔离用户升 `.47`，设置显示 v0.1.47、五栏保留。调课历史「周二 第3-3节」已修正，空成绩态正常；合成备份恢复、成绩/学分/考试/校历逐屏结果见验收第 4 节。主仓全量 997/997、analyze 与格式检查通过。
- `.48`：由 `.47` 派生，已随插件本地 HEAD `180b367` 提交（push 被自动审批拒绝，属本地提交未推送），未签名、未进 `catalog.json`，没有单独上机（内容并入 `.50` 上机）。10:41 重新生成后 `verify_v2_0_1_48_flows.dart` 6/6、`verify_v2_0_1_48_ui_views.dart` `ALL PASS`（C-10 三态互斥、L-15/16/18、方案页合并/互斥/issue/零空标点/0 网络）。10:41 之前的两次失败（方案合并 `groupCount48`、`semesterSort48` 转型）属中间态，已作废。
- `.49`：从 `.48` 派生，只改成绩分析口径与试算接线——分布/逐课口径取 `gradesInScope`、趋势与最近对比取 `grades`、标题绑 `gradeFilteredCount`；`verify_v2_0_1_49_flows.dart` 3/3、`verify_v2_0_1_49_ui_views.dart` 4/4 通过。已随插件本地 HEAD `180b367` 提交（未推送），没有单独上机。
- `.50`：从 `.49` 派生，`loadPlanPdf` 在 `bytes` 与 `pdf_text` 之间加 `pdfMagicGuard`（`^JVBERi0` 锁到第 5 字节 `-`，失败文案「无法获取培养方案 PDF」），并补齐 `majorFilter.notMajorTokens`；`verify_v2_0_1_50_plan_pdf.dart` 5/5 通过。SDK 摘要：`.48`＝`6fa7cbd9…`、`.49`＝`03e63849…`、`.50`＝`5dc85ac2…`，5 套 flow/UI 验证器与 `validate_repo` 通过，未正式发布、未进 `catalog.json`。设备：宿主工作树 10:46 构建、启动 4731 ms，用本地 QA 临时签名 zip 从 `.47` 商店更新到 `.50`，无需重启显示 v0.1.50；试算两种错误、学期标题、两学期趋势、只看不及格缺陷见第 13 节。
- `G-26`：宿主 1.4.0 的 `grade_analysis` 已直接给出 `recentComparison` 与标量 `recentGpaLine`/`recentWeightedLine`，`.46` 视图绑定这两个标量；原先缺「取尾两项」op 的阻塞已解除。

## 13. 边界与下一步

- 真实账号登录、图形验证码、短信真实发码、三源真实同步与写回、真实培养方案 PDF 仍未验证，`S` 模块不登记「已具备」。
- 安装后刷新：新 1.4.0 宿主重装 `.45` 时未再复现首次测试包的未刷新，按观察记为已修复；未做代码级归因。
- 设备待修（`.50` 上机 + `.47` 实测）：切「只看不及格」后分布仍 8 条、计算口径仍 5 行、明细仍「共 8 门」，只有列表收敛到 1 门（`G-21`/`G-27`/`G-47`）；`.47` 的「标题 13 条、趋势只剩 1 学期」已在 `.50` 消失（`G-21` 学期维度、`G-26` 已具备）。`C-10` 四个要求已在 `.50` 设备上只显示「已修」，但「已修 X / Y」落到下一行；校历空态与 `C-34` 的 `refreshPlanState` 接线仍未在 `.50` 复核。创新班返回链路在 `.50` 已恢复（`I-10` 已具备）；培养方案学院/版本分行、统计上下排、组内顺序与「3.0」尾零（`C-36`/`C-37`/`C-38`）；成绩页首屏无成绩行、统计三列过高、进度入口与统计卡分离、试算排在分析之前（`G-05`/`G-07`/`G-15`/`G-16`/`G-19`）；考试页地点无图标且换行、待确认与已结束出现橙色空徽标、页标题仍是「成绩」（`E-13`/`E-31`/`E-32`）。像素级差异留 A9 同机型对照。
- `.57`/`.58`/`.59` 待设备：三版插件均未安装到模拟器（宿主 1.7.0 debug 已装 `emulator-5554` / `user12`，沿用 `.56` 插件与合成数据）；`.57` 的行卡圆角与行底距、tag 字号与底色、分数 19px、排序菜单 tooltip 与勾选，以及 `.58` 的实时学期选项与失效回退目前只有离线验证器证据，按第 5 节要求需在 `gridnova_api36` 装包后截图、读 UI 树并查 `logcat` 才可升「已具备」；像素级对照留 A9。

## 14. 插件链 `.58`–`.66` 与成绩页证据（2026-12-27）

- 版本链（当时插件仓 HEAD 为 `f97ab19`，`.58`–`.65` 已提交、`.66` 为工作树改动；`.66`/`.67` 后续随 `9a15074` 提交并双推）：`.58` 成绩范围实时链路（学期选项按成绩行生成、`gradeScope` 失效回退、范围行重算）、`.59` 关键词 `trim` + 大小写不敏感、`.60` 搜索框 `searchHeight 34`/`searchRadius 9`、`.61` 全页 `background: surface` + hero 主题角色、`.62` 加权为 0 输出「--」、`.63` UA 池、`.64` 学分「未安排」过期提示、`.65` 登录错误文案、`.66` 主题与成绩统计卡重排（标题行内嵌学期选择、绩点与满绩同行、右列「必修绩点」「加权平均分」两行、学分进度通栏、筛选单行且数值标签不折行）。`hostRange` 随之升到 `>=1.9.0 <2.0.0`。
- 状态与证据：`.66` 未签名、未进 `catalog.json`、未安装到任何设备；`docs/acceptance/` 没有 `.58`–`.66` 的记录，设备最后一次安装仍是 `.56`。本轮唯一实跑证据是 `flutter test third_party/swust_plugins_repo/tools/verify_v2_0_1_66_theme_grade_ui.dart` → 6/6 通过（V66/1 静态结构与 9 页 `surface`/零 `warm`；V66/2 SDK 解析与 `setGradeFilters` 0 网络回归；4 条 360/320dp × light/dark 的 hero 排版与无溢出断言）。首次直跑因 Windows 临时目录句柄错误失败，把 `TEMP` 指向仓库内目录后通过，属环境问题不是用例失败。
- 成绩页已对齐（离线）：统计卡 `gradient/radius 18/padding 12/paddingLeft 16`、选择器进标题行、主指标与 `/ 5.0` 同行、右列两行、学分进度通栏、筛选单行（`select` 课程类型 + `只看不及格`）、三类行内标签、排序菜单四项与 `sortTooltip`、`bars` 走各档最大值、**稳态**口径与分布取筛选后前 5 条与筛选后计数、试算校验改用 `min/max + errorText + rangeErrorText`、可达行改回「达到目标约需 X.X 分（按当前N门有效成绩计算）」。依据在矩阵 G 行内逐条标注 `0.1.66/views.json`、`flows.json` 与宿主 `lib/plugins/runtime/*` 行号。
- 筛选口径分两拍（`.66` 仍成立）：`refresh`/`setGradeSemester` 首帧只算「范围」结果（`anScopedBucket*`、`anScopedCount`、`anScoped` 的 `gradeExplanations`，默认范围时等于全量），页面 `actionFollowUps`（`0.1.66/views.json:2612-2618`）声明 `refresh → setGradeFilters`、`setGradeSemester → setGradeFilters`，follow-up 跑完才换成筛选后分布/计数/口径；趋势与最近两学期对比始终取 `grades` 全量。`0.1.66/flows.json` 与 `0.1.65` 逐字节相同（SHA-256 `3780D428…`），`.66` 只改 views，因此这不是 `.66` 新引入的行为。
- `.66` 时点的缺口（多数已在 `.67` 处理，余额见 §15）：`G-04` 下拉刷新与验证码分支未接线；`G-09` 「累计」徽标被 `.66` 移除；`G-12` 主指标字号 26px ≠ 36px；`G-15` 缺竖线分隔与关闭字号缩放；`G-16` 缺百分比与 chevron；`G-55` 「分」后缀判定口径比基准宽（无 `scoreText` 也会显示）。`.67` 处理后仍缺：`G-04` 的网络同步与验证码分支、`G-15` 的竖线分隔与字号缩放策略；像素级（`G-05`/`G-07` 边框/`G-19` 圆角 16/`G-57` 顶距）与真机表现留 A9。
- 下一步（设备恢复后）：先把 `.67` 装到 `gridnova_api36` 隔离用户，按矩阵 `G-04`/`G-06`/`G-08`/`G-09`/`G-12`/`G-15`/`G-16`/`G-21`/`G-27`/`G-44`/`G-45`/`G-50`/`G-55` 逐项点按取证（截图 + UI 树 + `logcat`），再决定这些行能否升「已具备」；`G-04` 的下拉已接线（`pullRefreshAction: refresh`），但仍是本地重算，真实网络同步与验证码分支未接；`G-09` 已在 `.67` 补回，一并复核。

## 15. 插件 `.67` 成绩卡补齐（2026-12-27）

- 版本：`.67` 由 `.66` 派生，已随插件仓 `9a15074` 提交并双推（`origin/main` 同 `9a15074`），但未签名、未进 `catalog.json`、未装设备。`manifest.json` 描述为本轮四项——统计卡补回「累计」徽标（G-09）、平均学分绩点升到 36px 并与 `/ 5.0` 同行（G-12）、学分进度补整数百分比与 `chevronRight` 入口（G-16）、分数「分」后缀改由布尔字段门控（G-55）；视图另把成绩页接上 `pullRefreshAction: "refresh"`（`0.1.67/views.json:2677`，G-04）。`flows.json` 相对 `.66` 只增加 `hasNumericScoreText` 透传，`views.json` 是 `.66` 之上的 UI 补丁；整数百分比由宿主快照直接给（`'creditRatioPercent': (creditRate * 100).round()`，`creditRate` 先 `clamp(0,1)`），不再由 flow 解析百分比文本。
- 证据：Kimi 侧产出的 `third_party/swust_plugins_repo/tools/verify_v2_0_1_67_grade_ui67.dart`（静态结构 + flow + widget 合成验证），本轮实跑 `flutter test …` → 6/6 通过：V67/1 静态结构（G-09/G-12/G-16/G-55）、V67/2 SDK 解析 + `setGradeFilters` 0 网络（含后缀字段透传与整数百分比）、4 条 360/320dp × light/dark 渲染用例；`G-04` 另有宿主 `test/declarative_pull_refresh_test.dart:591-625`，断言成绩页形态下拉执行 `refresh`、跟随 `setGradeFilters`，且不弹授权或同步确认。`docs/acceptance/` 仍无 `.58`–`.67` 记录，不能当设备验收。
- 台账：`G-09` 缺失→部分（徽标已按 `when gradeSemesterScope == ""` 补回，样式差为 12% 底色、w500、主色代替 `onHeroSecondary`）；`G-04` 缺失→部分（已接 `pullRefreshAction: refresh`，但 refresh 只做本地重算，未接 `SyncScope.grades` 网络同步与验证码）；`G-12`/`G-16`/`G-55` 保持部分只更新证据。该轮结束时 352 条 = 102 已具备 / 230 部分 / 20 缺失（G 14/46/0）。
- 遗留：`G-04` 的网络同步与验证码分支未接；`G-16` 的百分比与 `G-55` 的 `hasNumericScoreText` 所依赖的快照字段已随主仓 `f3879ee` 提交（`plugin_data_snapshot.dart` 的 `creditRatioPercent`、`hasNumericScoreText`）；`.67` 只有离线/合成证据，设备恢复后先装 `.67` 复验 `G-04`/`G-09`/`G-12`/`G-16`/`G-55`，再考虑升「已具备」。
- 协作边界：主仓 `f3879ee`（已双推，含成绩快照对齐与 `plugin_data_snapshot.dart` 两个字段）、插件仓 `9a15074`（已双推，含 `.66`/`.67`）；本切片只改 `docs/plans/SWUST_V511_PARITY_MATRIX.md` 与 `docs/plans/SWUST_V511_PARITY_PLAN.md`，未改代码、插件或测试。

## 16. 插件 `.68` 考试面板与宿主协议 1.12（2026-12-27）

- 版本：`.68` 由 `.67` 派生，随插件仓 `b63c68d` 提交并双推（`origin/main` 同 `b63c68d`），未签名、未进 `catalog.json`、未装设备；`hostRange >=1.12.0 <2.0.0`。宿主基线 `c597c22`（已双推，协议 1.12.0 新增 `disableTextScaling`）。
- 代码事实：考试分段顶部补「考试」页标题（20px、单行，`0.1.68/views.json:1372` 区）；最近卡课程名 `fontSize: 17` + 单行、信息行单行、学期行按 `nextExamSemesterLine` 守卫（E-13，`:1477-1505`）；考试行「日期块 + 信息列」布局，地点独立行 `place` 图标 + `placeLineText52` 单行、无地点不渲染（E-31，`:2046-2071`）；状态徽标改 `tag` + `dayTone52`、空 `dayText` 不渲染（E-32，`:1888-1920`）；GPA 主行加 `disableTextScaling`（`:181`，全页唯一一处）。
- 证据：`third_party/swust_plugins_repo/tools/verify_v2_0_1_68_exam_ui68.dart`，本轮实跑 `flutter test --no-pub …` → 6/6 通过：V68/1 manifest、`hostRange 1.12`、9 页结构、GPA 仅一处 `disableTextScaling`、E-13/E-31/E-32 静态断言；V68/2 SDK 解析 + builder `--check` + flows 32 字段上限与 0 网络合成；4 条 320/360dp × light/dark widget（含 1.3× 字号下 GPA 主行）。`docs/acceptance/` 仍无 `.58`–`.68` 记录。
- 台账：`E-13`/`E-31`/`E-32` 保持「部分」只更新证据；`G-15` 补「宿主已支持 `disableTextScaling`，`.68` 仅 GPA 主行启用，竖线分隔与右列 14px 差异仍在」。该轮结束时：352 条 = 102 已具备 / 230 部分 / 20 缺失（G 14/46/0、E 13/26/1）。
- 边界与下一步：`.68` 未签名、未上设备，E-13/E-31/E-32 与 G-15 只有离线/合成证据；设备恢复后装 `.68` 复验最近卡 17px 与单行、地点图标与省略、三态徽标与 3 天阈值、GPA 右列在 130% 字号下的表现，再考虑升「已具备」。本切片只改两份 parity 文档。

## 17. 台账重判与现行统计（2026-12-27）

- 版本基线：宿主 `c597c22`（协议 1.12.0，已双推）；插件仓 `0.1.68`＝`b63c68d`（已双推，未签名、未进 `catalog.json`、未装设备）。设备最后一次插件安装仍是 `.56`。
- 重判口径：按矩阵第 5 节证据要求逐条对照整条验收项，不按变量是否出现计完成。6 条「缺失」改「部分」：`A-38`（选择器齐、缺关键词兜底）、`A-40`/`A-41`（13/11 条池内容与基准逐字一致）、`A-42`（确定性轮换，缺 `roll()`/`fixed`/计数暴露）、`C-08`（阈值与一键全量齐备，缺验证码与基准视觉）、`C-28`（宿主 `tag` 默认值与基准 `_Tag` 一致，缺显式声明与设备记录）。
- 当时的现行统计（2026-12-27，已被第十八轮覆盖）：352 条 = 102 已具备 / 236 部分 / 14 缺失 / 0 不可判定；分模块 G 14/46/0、E 13/26/1、C 12/42/1、L 10/12/2、H 20/16/0、I 25/7/0、A 8/34/3、S 0/53/7。现行值见第 11 节与第 18 节（102/239/11）。
- 口径纠正：上一轮口头汇报的 103/229 是把状态列任意位置含「已具备」的行计入，`S-36` 实为「部分（…已具备…）」；按行首词归类的 102/230/20 正确。
- 边界：本节只改两份 parity 文档，未改代码、未签名、未上设备、未提交。

## 18. 插件 `.69`–`.79`、协议 1.13–1.17 与版本链（2026-12-28）

- 版本基线：宿主 HEAD `c597c22`（已双推），工作树把 `kHostProtocolVersion` 从 1.12.0 升到 1.17.0（`lib/plugins/contracts/host_version.dart:134`），新增 `heroSecondary`/`heroTertiary`、竖线 `divider`、`groupedCollection.showControls`、`group_rows.detailField`、`sumDecimals`/`sumTrimZeros`/`summaryTemplate`、`row.flex:0`、`toggle.iconOnly`、`warm` 跟随种子色与 flow `date_calc`；宿主改动未提交。插件仓 `0.1.69` 已暂存、`.70`–`.79` 未跟踪，全部未签名、未进 `catalog.json`、未装设备。
- 版本链（`builder --check` 全部 `check ok`）：`.69`←`.68`（成绩统计卡），`.70`←`.69`（验证码恢复 + 考试轻量同步），`.71`←`.70`（四段条 + 方案去尾零），`.72`←`.71`（方案头卡/学期组，协议 1.14），`.73`←`.72`（组头摘要/明细，协议 1.15），`.74`←`.73`（成绩卡重排，协议 1.16）；随后从 `.74` 并行分出 `.75`（考试行批次/地点/灰底日期块）、`.76`（学分与方案 UI）、`.77`（校历标题/整行学期切换/全年标记），`.78`←`.77`（`needCaptcha` 声明状态），`.79`←`.78`（综合页/创新班，UI 代理实现中）。`.79` 的考试页仍是 `.74` 形态（`locationText52` 在、`dateBgTone56` 无），学分/方案页也仍是 `.74` 形态（无 `planSemesterGroups76`、无 `segRate76*`），合并前不得把 `.75`/`.76` 结论写成现役。
- 验证器实跑（2026-12-28 00:40 前后，`TEMP`/`TMP` 指向 `build/tmp-flutter-temp`）：`.69` 10/11、`.70` 8/8、`.71` 22/23、`.72` 16/17、`.73` 15/16、`.74` 8/9、`.75` 5/6、`.76` 24/25、`.77` 6/7、`.78` 7/7（`dart run`，脚本式 `main`）、`.79` 6/6。每个 `flutter test` 的单点失败都是「协议精确值」用例（断言 1.13.0/1.14.0/1.15.0/1.16.0，实际 1.17.0），功能断言全过；验收文档里的 17/17、25/25、9/9、6/6 属协议 1.16 时点结论，现按「n/n−1，协议断言待更新」读。
- 证据文档：`.70`（8 项离线）、`.72`（17/17）、`.76`（25/25，含 320/360dp × light/dark × 1.0/1.3 共 16 组排版）各有 `docs/acceptance/` 记录；`.69`/`.71`/`.73`/`.74`/`.75`/`.77`/`.78`/`.79` 无独立验收文档。`0.1.77` 另有一份只读 UI 审计 `docs/acceptance/ui-audit-hub-innovation-auth-2026-12-28.md`，带模拟器截图，只覆盖综合页/创新班/数据源排版。
- 台账：`E-08`/`C-14`/`A-32` 由「缺失」升「部分」；`I-07`（`.77` 设备组头实测）、`H-03`/`H-06`/`I-04`/`A-08`（`.79` 设备复验）升「已具备」。`A-10` 在 `.46`–`.78` 确实缺分组，`.79` 已恢复并获设备截图确认，评级保持「已具备」。`G-09`/`G-12`/`G-15`/`G-16`、`E-13`/`E-27`/`E-30`/`E-31`/`E-32`/`E-33`、`C-13`/`C-15`/`C-16`/`C-36`/`C-37`/`C-38`/`C-39`、`A-13`/`A-25`/`A-26`/`C-08`、`L-13` 只更新证据，评级不变。现行 352 条 = 107 已具备 / 234 部分 / 11 缺失（G 14/46/0、E 13/27/0、C 12/43/0、L 10/12/2、H 22/14/0、I 27/5/0、A 9/34/2、S 0/53/7）。
- 设备口径：`.69`–`.79` 制品都未签名、未进 `catalog.json`；设备证据来自 `0.1.77` UI 审计与 `0.1.79` H/I/auth 复验两轮（`gridnova_api36`/`user12`、QA 临时签名、截图 `build/ui-audit/`）。`E-08`/`C-14`/`A-32` 无设备记录，不因实现补齐升「已具备」；成绩/考试/学分/方案/校历未做设备复验。
- 下一片：`.80` 见第 19 节；`.81`/`.82`/`.83` 的交付、验证器结果与台账见第 21 节（该节写于 `.83` 为链头时，现役链头已是 `.91`，见第 23 节）；`.82` 作为独立支线不单独计完成。
- 边界：本轮只改 `SWUST_V511_PARITY_MATRIX.md` 与本文件，未改代码、插件制品、`catalog.json` 或 `docs/acceptance/` 下他人新增文件，未提交。

## 19. 插件 `.80`、协议 1.18 与 E-21 / 取数口径复核（2026-12-28）

- 版本基线：宿主 HEAD `c597c22`（已双推），工作树把 `kHostProtocolVersion` 从 1.17.0 升到 1.18.0（`lib/plugins/contracts/host_version.dart:140`），新增 `date_calc.offsetMinutes`（缺省 0 保持 1.17 行为，取值 ±5256000 分钟，输入先 `toLocal()` 再按经过时长加减，输出日期/星期/周次与 `dateTime` 都按偏移后本地时间计算）；实现见 `lib/plugins/runtime/date_calc.dart:10-23`，用例见 `test/date_calc_flow_test.dart`（正向跨午夜、负向跨月、缺省不变、解析期 ±5256000 边界）。宿主改动仍未提交。
- `.80` 交付：由 `.79` 派生，`hostRange >=1.18.0 <2.0.0`，只改 flows `addReview` 与 `academics` 页 `addReview` 对话框。结束时间字段与 `reviewEnd`/`e`/`validDuration` 步骤移除，改由 `reviewEndCalc`（`date_calc`、`offsetMinutes: 90`、`input: reviewStartAt` → `reviewEndAt`）推导；对话框字段只剩 `reviewDate`/`reviewStart`；重复守卫「这场考试当天已有待完成的复习任务」与失败文案「保存失败，请检查所选时间」保留；`rescheduleReview` 与 `.79` 逐字节一致。`views.json` 与 `.79` 逐字节相同（sha256 `ff7b3adf…`）。
- 链路与静态验证：`python third_party/swust_plugins_repo/tools/build_v2_0_1_80.py --check` → `check ok`（manifest `e17ba567…`、flows `8281c620…`、views `ff7b3adf…`）；`python third_party/swust_plugins_repo/tools/validate_repo.py` → `OK catalog plugins=2 validated`；`verify_v2_0_1_80_exam_duration.dart` 的 V80/1 断言逐条按 JSON 复核成立（版本与 `hostRange`、描述 71 字与 `features` 20 条、「复习固定 90 分钟」末条、`reviewEndCalc` 为唯一 `date_calc`、`e`/`validDuration` 与写 `reviewEndAt` 的 `set` 步骤不存在、守卫与失败文案在流程内、`academics` 为唯一变化页、对话框字段为 `reviewDate`/`reviewStart`、页面无 `reviewEnd`），V80/5 的两条外部命令已单独执行通过。
- 运行时验证：`flutter test --no-pub third_party/swust_plugins_repo/tools/verify_v2_0_1_80_exam_duration.dart`（`TEMP`/`TMP` 指向 `build/tmp-flutter-temp`）→ 5/5 通过。期间出现过一次加载阶段失败，来源是并发改动：宿主工作树 `lib/plugins/runtime/declarative_views_v2.dart:2831-2833` 引用 `collectionSortFor`/`flat`/`subtitleInline` 时对应命名参数尚未落盘（`flutter analyze` 报 6 个 error），`.81` 侧落盘后同一条命令一次通过，与本切片制品无关。`.80` 仍不计入「已具备」结论：缺设备证据。
- 台账：无评级变动，352 条 = 107 已具备 / 234 部分 / 11 缺失 / 0 不可判定。`E-21` 从「90 分钟是对话框可编辑默认值」改为「由 `date_calc` 结构推导、23:30 起算落到次日 01:00」，剩余缺口只有设备证据（未签名、未上机，跨午夜结束时刻与 SnackBar 原文未在真机核对）。`E-22` 复核确认 `.80` 改期只传 `startAt`，宿主 `_AppStateCalendarBridge._saveEvent` 按 `start + (existing.endAt - existing.startAt)` 保留时长（`lib/ui/external_plugin_page.dart:1409-1414`），与基准 `exams_page.dart:176-186` 的 `start.add(event.endAt.difference(event.startAt))` 同义，不降级。
- 成绩取数口径（本轮复核，后续按此读）：v5.1.1 统计卡只随 scope 变化（`_StatsCard(stats: stats)`，`lib/ui/grades_page.dart:226-245`；统计来自 `statsFor`，`lib/ui/state/grade_exam_queries.dart:39-44`）；趋势与最近两学期对比始终全量跨学期（`semesterGradeTrend(allGrades)`，`:436`；`:505-520`）；`filteredGrades` 只喂五档分布（`:431`）、标题条数（`:456`）、前 5 条口径说明（`:522`）与明细。`G-21`/`G-27`/`G-59` 现有写法与该分工一致，不改评级、不改正文。
- `.81`/`.82` 边界：`.81` 尚无制品目录（正在做 `.75`/`.76` 两分支合流），`.82` 已有 `0.1.82/`、`verify_v2_0_1_82_auth_flows.dart` 与 `docs/acceptance/v2-0.1.82-auth-protocol.md`；两者都未定链头、未签名、无设备证据，统一按开发中处理，不参与任何统计。
- 边界：本节只改 `SWUST_V511_PARITY_MATRIX.md` 与本文件，未改代码、插件制品、`catalog.json` 或 `docs/acceptance/` 下他人新增文件；落地时主仓存在并发编辑，提交由集成轮统一处理。

## 20. 学校档案通用模型、注册表与协议 1.20（2026-12-28）

- 版本基线：宿主 HEAD `c597c22`（已双推），工作树把 `kHostProtocolVersion` 升到 `1.20.0`，新增 schemaVersion 2 的 `school.profile` 贡献；`plugin_manifest.dart` 允许该槽位省略 `flow`/`view`，其他槽位仍强制两者。清单契约副本 `third_party/swust_plugins_repo/spec/schemas/plugin_manifest.schema.json` 同步加入条件式 required 与 profile 字段。
- 通用模型：`lib/school/school_profile.dart` 定义 `SchoolProfile`，字段覆盖 A-43 的 `id`/`name`/`shortName`/`tagline`、`casBaseUrl`/`vpnHint`、`sourceKinds`、`defaultSchedule`/`calendar`/`holidays`/`bands`、`generalRequirements`、`campusLinks`、`contacts`/`shuttles`/`facilities`；所有子模型有独立 JSON 校验、数量上限、日期/时间/URL 检查和 `toJson` round-trip。文件内没有任何学校名、域名、校区或校本规则。
- 注册表与生命周期：`SchoolProfileRegistry` 按插件 id 保存来源，`replaceAll` 原子替换，同档案 id 冲突抛 `SCHOOL_PROFILE_CONFLICT`，`removePlugin`/`clear` 清除；空表 `fallback` 抛 `SCHOOL_PROFILE_REGISTRY_EMPTY`，不回落到默认学校。`PluginStoreService.refreshSchoolProfiles` 在安装、更新、启停、回滚、卸载后按启用插件集合重建；`AppState` 绑定商店时静默刷新，刷新失败不阻断首屏。
- 验证（合成、无网络、无真实账号、无设备）：`test/school_profile_registry_test.dart` 4/4（全字段 round-trip、非法字段/URL/日期、注册冲突、空表不回落、school.profile 只接受 schemaVersion 2 且无 flow/view），`test/school_profile_plugin_lifecycle_test.dart` 1 条（安装→停用→重新启用→无档案更新→卸载），`test/host_protocol_version_test.dart` 定向回归通过；插件仓库 schema JSON 解析和既有 `validate_repo.py` 待集成轮复跑。
- 台账：`A-43`/`A-45`/`L-24` 由「缺失」升「部分」，合计 352 条 = 107 已具备 / 237 部分 / 8 缺失（A 9/36/0、L 10/13/1）。未升级为「已具备」的原因：SWUST 插件尚未实际声明 profile，`.48` 的 `set` 常量与主页面内联渲染尚未迁移到注册表，未做设备与真实插件升级验收。
- 边界：本轮未改 `catalog.json`、未签名、未安装模拟器、未读取 `output/` 或 `captures/`；工作树保留并发代理改动，提交由集成轮统一处理。

## 21. 插件 `.81`/`.82`/`.83`、协议 1.19–1.20 与第二十轮台账（2026-12-28）

- 协议：1.19 补通用紧凑筛选参数（`select.compact`/`select.icon`、`toggle.icon`/`toggle.activeIcon`、`collection.searchTrailing`、`collapsible.flat`、`collectionSortFor`、`subtitleInline`）；1.20 补 `school.profile` 通用清单贡献，宿主按启用插件集合原子注册学校档案、停用/更新/卸载即移除，同 id 冲突拒绝，宿主不内置任何学校数据。常量在 `lib/plugins/contracts/host_version.dart:154`，说明见同文件 `1.19.0`/`1.20.0` 段。
- 宿主代码与测试：`lib/school/school_profile.dart`（强类型档案、`fromJson` 逐项校验、`toJson` 无损 round-trip）、`SchoolProfileRegistry`（按来源保存、`replaceAll` 原子替换、同 id 冲突拒绝、`removePlugin`/`clear`、空表回 `SCHOOL_PROFILE_REGISTRY_EMPTY`）、`PluginStoreService.refreshSchoolProfiles`（安装/更新/启停/回滚/卸载后重建）、AppState 绑定商店时静默刷新；测试 `test/school_profile_registry_test.dart`（4 条）与 `test/school_profile_plugin_lifecycle_test.dart`（安装→停用→启用→无档案更新→卸载）。
- 版本链：`.81`←`.80`，把 `.75` 考试面板、`.76` 学分/培养方案、`.79` 综合+创新+认证与 `.80` 复习 90 分钟合流，`hostRange >=1.19.0 <2.0.0`；`.82`←`.80`，独立做 CAS 短信登录协议对齐；`.83`←`.81`，累计叶子并在同一叶片重放 `.82` 的 auth patch，`hostRange >=1.19.0 <2.0.0`。三者均未签名、未进 `catalog.json`、未上设备。
- 验证器实跑（2026-12-28 本机，`TEMP`/`TMP` 指向 `build/tmp-flutter-temp`）：`.69` 11/11、`.70` 8/8、`.71` 23/23、`.72` 17/17、`.73` 16/16、`.74` 9/9、`.75` 6/6、`.76` 25/25、`.77` 7/7、`.78` 7/7（`dart run`）、`.79` 6/6、`.80` 5/5、`.81` 7/7、`.82` ALL PASS（4 项）、`.83` ALL PASS（4 项）。
- 协议断言修复结果：`.69`–`.81` 与 `.83` 已改为断言各自 manifest 的 `hostRange` 字符串、并要求 `kHostProtocolVersion` 非空或在范围内，原先每版出现的「n/n−1」单点失败（分别钉 `1.13.0`/`1.14.0`/`1.15.0`/`1.16.0`）已消失，本轮为全绿。仍有一处硬钉版本：`verify_v2_0_1_68_exam_ui68.dart:275` 的 `expect(kHostProtocolVersion, '1.12.0')` 在 1.20.0 下报 Expected `1.12.0` / Actual `1.20.0`，属测试断言过期，与 `.68` 制品无关。`.78`/`.82`/`.83` 为脚本式 `main(List<String>)`，用 `flutter test` 跑会在加载阶段报签名不匹配，须用 `dart run <file> <版本目录>`。
- `.81` 证据要点：`verify_v2_0_1_81_grade_ui81.dart` 断言 manifest/hostRange 1.19、完整保留 `.79` 的 H/I/auth、`.75`/`.76`/`.80` 分支标记、成绩区紧凑学期下拉与单一 `gradesList`、`searchTrailing` 方块开关、`emptyVariants` 三分支、320/360/400dp 雾蓝浅色无 RenderFlex 溢出、多学期+不及格+性质+关键词筛选下分布桶/条数/说明/明细同源 `filteredRows`、`refreshAcademics` 输出 `creditRatioPercentPlan` 与 `w62WeightedText`。
- `.83` 证据要点：`verify_v2_0_1_83_cumulative.dart` 断言 manifest、`views.json` 与基线逐字节一致、三条分支标记齐全、合并后的 auth flows（bind 门禁、`msg` 原文、execution 兜底、ticket）、复习窗口与方案/校历 flows、紧凑筛选 API 与成绩分析 flows。`.82` 的 auth 断言在同一叶片通过，因此 `.82` 不单独计为完成版本。
- 台账：`A-43`/`A-45`/`L-24` 由「缺失」升「部分」（宿主代码 + 合成测试；尚无真实 SWUST profile 资产与主页面消费），`H-32`~`H-35` 保持「部分」并补 profile 证据。现行 352 条 = 107 已具备 / 237 部分 / 8 缺失 / 0 不可判定（G 14/46/0、E 13/27/0、C 12/43/0、L 10/13/1、H 22/14/0、I 27/5/0、A 9/36/0、S 0/53/7）。设备侧只有 `.83` 内容的 QA `.84` 包装轮新增记录，按主会话口径不据此调整评级，设备状态一条未升。
- 成绩项：`.81` 的「分布/条数/说明/明细同源 `filteredRows`」是新增证据，但 `refreshAcademics` 仍以 `gradesInScope` 写 `gradeFilteredCount`，首帧为范围口径，且无设备像素证据，`G-21`/`G-27` 评级保持「部分」，只更新证据。
- 设备验收：user12 已完成 `.83` 内容的雾蓝主题与成绩三列验收（该三列是 `.81` 引入的偏离，v5.1.1 基准为左列主 GPA + 右列两行；QA 临时签名把内容包成 `0.1.84` 版本号规避商店同版本去重，`0.1.84` 不是正式制品、源码目录已移除；记录 `docs/acceptance/v2-0.1.83-theme-grade-trio-2026-12-28.md`，截图 `build/ui-audit/v084-grade-final.png`，logcat 零命中）。
- 质量门：宿主 `flutter test --no-pub` 1195/1195 通过、`flutter analyze --no-pub lib test tool` 无问题、`dart format` 0 改动；上一轮记录中的 Windows 临时目录 `tearDown` 偶发失败已在本次全量通过，记录不再写当前有失败。
- 下一步：把宿主改动、插件工作树与两份 parity 文档一起提交并 `git push origin main`；`verify_v2_0_1_68_exam_ui68.dart:275` 的硬钉版本断言待顺手修正（属测试断言，不改制品）。
- 边界：本节只改两份 parity 文档，未改代码、插件制品、`catalog.json` 或 `docs/acceptance/` 下他人新增文件，不覆盖 `A-43`/`A-45`/`L-24`/`H-32`~`H-35` 行内他人写入的证据。

## 22. 插件 `.84`–`.89`、协议 1.21–1.24 与 S-02 / S-48 收敛（2026-12-28）

- 协议：`lib/plugins/contracts/host_version.dart:188` 为 `kHostProtocolVersion = '1.24.0'`。1.21 补 `table_classify`/`parse_timetable_table` 与 `select.maxWidth`；1.22 补 `calendar.markLabels` 与 marks 文本 `label`；1.23 补 flow v2 `random_string`（字符集固定 62 个 ASCII 字母数字、随机源 `Random.secure()`、`length` 1..256 缺省 64、结果只写显式 `saveAs`、不进 trace 与日志，实现 `lib/plugins/runtime/random_string.dart`，解析在 `declarative_flow_parse_part.dart:2151` 起）；1.24 把 `extract.optional` 从 `format: regex` 扩到 `format: json`（路径缺失、下标无效、中间节点非容器三种情况写 `default`，`html` 仍拒绝）。能力说明已由实现轮写入 [PLUGIN_SDK.md](../PLUGIN_SDK.md) 的 1.23.0 / 1.24.0 两节，本切片不重复维护。
- 版本链：`.84`←`.83`（校历「我的日程」提醒分钟与文案、地点+提醒合并副行、`M/D HH:mm–HH:mm` 单行时段）、`.85`←`.84`（成绩学期下拉 `select.maxWidth=230`）、`.86`←`.85`（月历开 `markLabels`，节假日 8px「休」与 10px 等高占位）、`.87`←`.86`（`detectJwglxtSite` 26 步、`hostRange >=1.22.0`）、`.88`←`.87`（CAS 口令兼容分支、`hostRange >=1.23.0`）、`.89`←`.88`（站点识别四处提取改可选、`hostRange >=1.24.0`）。六版都在插件仓工作树、未跟踪、未做正式签名、未进 `catalog.json`、未装设备；现役链头 `.89`。`.84`/`.85` 的评级改动留给对应专项轮，本轮只登记链路与证据位置（`v2-0.1.84-calendar-agenda-ui-2026-12-28.md`、`v2-0.1.85-grade-semester-width-2026-12-28.md`）。
- `S-02`（`.87` + `.89`，缺失→部分）：探测走 `fetch_urls`，非 2xx 落 `ok:false`、传输异常落 `TRANSPORT_ERROR`，因此 404 与断网降级 `offline`、无证据降级 `unmatched`，与基线 try/catch 语义一致；证据取响应体四段 `jwglxt|zftal-ui|login_slogin|ZFSOFT`，含 `zftal-ui` 判 `jwglxt v5`。缺口两条：基线第五段证据 `server:ZFSOFT` 未实现——宿主虽已把 `server` 放进响应头白名单（`lib/plugins/runtime/io_session_network_transport.dart:447-453`），`.89` 流程却不声明 `saveHeadersAs`（`verify_v2_0_1_87_jwglxt_site.dart:188` 断言流程不含该键，`.89/flows.json` 全文也无此键）；真实站点可达性与真实 `Server` 头都没取证。因此 `S-02` 最多到「部分」。
- `S-48`（传输层修复，缺失→部分；证据 `docs/acceptance/v2-host-session-defaults-s48.md`）：`io_session_network_transport.dart` 补齐 `kHostHttpRequestTimeout` 25s（`:22`）、`kHostHttpIdleTimeout` 30s（`:25`）、桌面兜底 UA 与请求级覆盖（`:31`）、`autoUncompress`、`findProxy=DIRECT`（`_configureClient` `:479`）；`HostHttpResponseTrace`（`:41`）+ `redactTraceUri`（`:67`）让 onResponse 钩子只拿到方法、脱敏地址、状态、跳数、字节数与耗时，钩子异常不影响请求。证书策略从「按域放行」改为「插件会话 + 精确 HTTPS 源」白名单，来源是该插件清单已批准源，未批准源直接 `TLS_EXCEPTION_ORIGIN_NOT_APPROVED`（`HostTlsExceptionPolicy.forSessions` `:98`）；例外会话各用一个独立 `HttpClient`，主客户端 `badCertificateCallback` 恒为 `null`（`_clientFor` `:493`），换策略时 `updateTlsExceptionPolicy`（`:468`）回收例外连接但保留 Cookie 罐；同 host:port 上混入未授权会话时整体拒绝。这一改动同时解释了两件事：为何不再内置任何学校域名，以及为何共享连接池下必须按会话隔离客户端（同一 host:port 上 A 会话放行的连接会被 B 会话复用）。剩余缺口：生产侧没有「用户确认/撤销自签证书例外」的入口调用 `updateTlsExceptionPolicy`，TLS 例外同意层未接线，当前实际行为等价于严格校验；直连与超时只在合成传输下验证，真实 TLS 回环与设备记录都没有。
- `S-54`（`.88`，缺失→部分）：`recoverSessionCaptcha` 增加金智兼容分支——可选提取 `pwdDefaultEncryptSalt` 并只接受 16 位 ASCII 字母数字，`random_string(length:64)` 生成前缀拼明文（对应基准 `CasPasswordCipher.buildPlain`），有真盐时走 `aes_128_cbc_pkcs7`（key=iv=salt），无盐、短盐或含非字母数字盐一律原样明文提交；`casRandPrefix64`/`casBuildPlain88` 只留在解释器 `vars`，不 `emit`、不写 storage、不进 trace。base64/hex/BigInt 辅助导出仍未逐项对拍。
- `L-13`（`.86`，缺失→部分）：协议 1.22 的 `calendar.markLabels` 已落宿主（`declarative_views_v2.dart:2271-2286`、`declarative_page.dart:2734`），`.86/views.json:4053` 开 `markLabels` 并在 `:4095` 给节假日 mark 写 `"label": "休"`，日格按 10px 底部槽位等高。第十八轮「缺失」的前提（宿主无该参数、`lib/` 无「休」）已不成立；剩余是设备像素对照。
- 实跑证据（本机，`TEMP`/`TMP` 指向 `.tmp_flutter_test`）：宿主 `flutter test --no-pub` **1255/1255 通过**、`flutter analyze --no-pub lib test tool` 无问题；`test/random_string_flow_test.dart` 21 条、`test/io_session_transport_defaults_test.dart` 12 条（含按会话 TLS 例外、fail-closed 混入会话、重定向每跳重新登记、撤销后回收）、`test/io_session_response_header_allowlist_test.dart` 3 条（小写归一、多值 `server` 合并、轨迹不含 `Server` 值），三文件定向 36/36。插件验证器：`.86` 7/8、`.87` 6/6、`.88` `ALL PASS`、`.89` 5/5。两处过期断言：`verify_v2_0_1_68_exam_ui68.dart:275` 钉 `'1.12.0'`、`verify_v2_0_1_86_calendar_mark_labels.dart:162` 钉 `'1.22.0'`，在 1.24.0 宿主下各失败 1 条，属测试断言滞后。
- 台账：`S-02`/`S-48`/`S-54`/`L-13` 由「缺失」升「部分」，`S-51` 只补响应头小写合并与白名单证据。现行 352 条 = **107 已具备 / 241 部分 / 4 缺失 / 0 不可判定**（G 14/46/0、E 13/27/0、C 12/43/0、L 10/14/0、H 22/14/0、I 27/5/0、A 9/36/0、S 0/56/4），剩余缺失为 `S-10`/`S-20`/`S-31`/`S-32`。编号复核：352 个唯一编号无缺号无重复；按行首词统计前须还原 `C-50`/`S-46`/`S-53` 三行单元格内的转义竖线，否则得到 107/234/8 的错误分布。
- 设备边界：`emulator-5554` 在线、`user12`（GridNovaOfflineQA）在运行，模拟器刚从黑屏/锁屏恢复；`.84`–`.89` 没有任何安装、截图或 `logcat` 记录，本轮零设备升级。下一片要升「已具备」，先装 `.89` 签名包并留截图 + UI 树 + logcat，再按矩阵逐行点按。
- 边界：本节只改 `docs/plans/SWUST_V511_PARITY_MATRIX.md` 与本文件，未改 `docs/PLUGIN_SDK.md`、代码、插件制品、`catalog.json`、`output/`、`docs/probe/captures/`，不覆盖并发代理已写入的行内证据；工作树其他改动与提交由集成轮统一处理。

## 23. 插件 `.90`/`.91`、协议 1.25 与 S-10/S-20/S-31/S-32 收口（2026-12-28）

- 协议：`lib/plugins/contracts/host_version.dart:197` 为 `kHostProtocolVersion = '1.25.0'`，新增 `semester_terms` 与 `calendar_terms`。实现 `lib/plugins/runtime/academic_terms.dart`：`semesterIndexFromCode`（`:75`）/`termCodeForIndex`（`:88`）/`semesterIdFromParts`（`:99`）负责 `xqm` 与序号、学期 id 互转，`enumerateSemesterTerms`（`:183`）按学号前 4 位入学年倒序枚举，`CalendarTermRules`（`:231`）/`parseCalendarTermPayload`（`:264`）/`_totalWeeks`（`:310`）负责校历字段候选与 `ceil(天数/7).clamp(min,max)`。宿主只保留通用候选与规则，没有学校域名、接口路径或校历常量；flow 注册在 `declarative_flow.dart:90-91`，解析在 `declarative_flow_parse_part.dart:2151` 起，执行在 `declarative_flow.dart:1317`（学期）与 `:1412`（校历）。
- `.90`（成绩页前端）：只改 `pages.academics` 统计卡——学期 `select.maxWidth` 230→400，顶部恢复「左 36px GPA + `/ 5.0` + 10.5px 标签 → 1px 竖线（高 32、`hero` α0.14）→ 右列必修绩点/加权平均分（10.5px 标签 + 14px w600）」，学分进度内边距对齐；`flows.json` 与 `.89` 逐字节一致。主仓配合三处：`theme_md3.dart:130-132` 浅色 `surfaceContainer`/`surfaceVariant`/`surfaceContainerHigh` 恢复 `0.875/0.83/0.78` 公式（`#DBDEE3`/`#CFD2D8`/`#C2C5CC`）、`ambient_background.dart:41-42` 非玻璃模式回到纯 `ColoredBox` 底色、`declarative_page.dart` 紧凑下拉 `menuWidth: 272`。
- `.90` 设备证据（user12）：宿主 debug 包 + `.90` QA 临时签名包，`registry.json` 记录 `activeVersion=0.1.90`、`previousVersion=0.1.84`；截图 `build/ui-audit/v090-grade-top-view.png`、`v090-grade-menu.png`、`v090-grade-final.png` 与 UI 树 `v090-grade-top.json`、`v090-grade-final.json`；学期胶囊 `#DBDEE3`、页面底 `#F2F3F5`，菜单三项完整不省略，logcat 近 800 行零命中。只作为 G 行渲染证据，评级不上调。
- `.91`：`syncJwglxtLight`/`syncJwglxtFull` 删除手写 `extractTermYear`/`extractTermIndex`/`mapTermXqm`，改由 `semester_terms` 输出 `termYear`/`termXqm`（变量名与 emit 不变）；新增 9 步 `syncCalendarTerms`，四个候选的路径/方法/空表单/同址 `Referer` 全在插件清单，失败继续下一个，全失败或空表 `writeback:false`；校历页加「学期日期 + 同步校历」入口。`hostRange >=1.25.0 <2.0.0`，`views.json` 只改 `pages.calendar`。
- `.91` 验证：`build_v2_0_1_91.py --check` 幂等复现（`manifest 78907566…`、`flows 2ab50334…`、`views 9718e38a…`）、`validate_repo.py` `OK catalog plugins=2 validated`、`validate_v2_chain.py --from 0.1.90 --to 0.1.91` `errors=0 regressions=0`、`plugin_sdk validate` `VALID digest 29e7c9da…`、`verify_v2_0_1_91_terms.dart` 9/9。
- `.91` 设备证据（user12，**设备证据截至 `.91`**）：`gridnova_api36`／`emulator-5554` 飞行模式下用 QA 临时签名本地导入，设置页显示 `v0.1.91`（`activeVersion=0.1.91`）；校历页「同步校历」按钮、学期列表与月历正常加载（未点同步），成绩 GPA 卡保留；`logcat` 两段共 4000 行内 `FATAL EXCEPTION`/`FlutterError`/`RenderFlex overflowed`/应用级 `E`/校方域名命中 0；截图与 UI 树 `build/ui-audit/v091-device-qa/`（`01-launch`–`11-final-coldstart`、`logcat-final.txt`、`logcat-session.txt`），QA 包只留在 `build/`，`user0` 未动。该轮不升任何评级，真实网络同步、校历候选接口与验证码仍未验。
- 协议 1.26 / `parse_timetable_tables`（2026-12-28 收尾）：`host_version.dart:206` 升 `1.26.0`，新增整页课表自动扫描算子（注册 `declarative_flow.dart:89`、执行 `:1927-1953`、解析 `declarative_flow_parse_part.dart:3216`、实现 `generic_tables.dart:572`），按 `table_classify` 阈值只解析课表表并汇总课程/时段与来源表下标。该算子可消费 `.91` `syncMatrixFull` 的 `matrixPages` 输入形态，属 code-integrated：`.91/flows.json` 仍走 `parse_tables`，未替换。宿主全量用例按集成轮记录 **1301/1301 通过**（主会话复跑：`test/plugin_purge_data_test.dart` 单文件 9/9、`flutter test --no-pub --reporter compact --concurrency=1` 全量 1301/1301 全过）。`S-31`/`S-32` 维持「部分」：真实矩阵页无网络与设备验证，端到端未接线，不声称完成。
- S-31/S-32：宿主 `generic_tables.dart` 的 `classifyGenericTables`（`:290`）与 `parseTimetableTable`（`:484`）打分、列定位、字段推断与缺省值均与基准一致；本轮修 `mxs-` 稳定 ID 的周次改用 `cell.weeks`（`:458-461`）与分类/表头文本去 CR/LF（`:245`、`:399`），`test/generic_table_flow_test.dart` 15 条固定旧版合并、新版拆分两种结果。`.90`/`.91` 插件对两个算子零调用（仍用 `parse_tables`），端到端未接线，评级只到「部分」。
- S-48：后端已具备「插件会话 + 精确已批准源」授权与持久化（`PluginConsentStore` 的 `hasTlsExceptionConsent`/`rememberTlsExceptionConsent`/`revokeTlsExceptionConsent`/`tlsExceptionOriginsFor`）、策略接线（`AppState.refreshPluginTransportPolicy`）与重定向逐跳复核（`_checkOriginGrant` + 跨源剥离凭据头）；`lib/ui/` 仍无确认/撤销入口，用户无法在界面授予自签证书例外，评级保持「部分」。
- 过期断言（只记录，不改冻结脚本）：`verify_v2_0_1_68_exam_ui68.dart:275` 期望 `'1.12.0'`、`verify_v2_0_1_86_calendar_mark_labels.dart:162` 期望 `'1.22.0'`，在 1.25.0 宿主下各失败 1 条（同跑 12 passed / 2 failed），属测试断言滞后，与制品无关。
- 台账：`S-10`/`S-20`/`S-31`/`S-32` 由「缺失」升「部分」，`S-48` 与 `G-07`/`G-08`/`G-12`/`G-15`/`G-16` 只补证据。现行 352 条 = **107 已具备 / 245 部分 / 0 缺失 / 0 不可判定**（G 14/46/0、E 13/27/0、C 12/43/0、L 10/14/0、H 22/14/0、I 27/5/0、A 9/36/0、S 0/60/0）。
- 结论边界：缺失归零只是缺口分类清空，245 条仍是「部分」，A9 发布与总验收未开始，v5.1.1 整体对齐不得标为完成。设备安装验证已推进到 `.91`（飞行模式、未点同步），下一片是真实网络与真实教务链路：S 模块 60 条与 `S-20` 的 `syncCalendarTerms` 点按写回都依赖它，`S-10` 的真实页面学期样本同样未验。
- 边界：本节只改 `docs/plans/SWUST_V511_PARITY_MATRIX.md` 与本文件，未改代码、插件制品、`catalog.json`、`output/`、`docs/probe/captures/`，不覆盖并发代理已写入的行内证据。

本节结论止于 `.91`：`.92` 起 `syncMatrixFull` 已调用 `parse_timetable_tables`（`.90`/`.91` 的「零调用、端到端未接线」是当时状态），`.93` 起成绩页下拉改走 `gradesSync`，现行证据见第 24 节。

## 24. 插件 `.92`/`.93`、协议 1.26–1.27 与成绩下拉/课表扫描接线（2026-12-28）

- 协议：`lib/plugins/contracts/host_version.dart:212` 为 `kHostProtocolVersion = '1.27.0'`。1.26.0 新增 `parse_timetable_tables`（注册 `declarative_flow.dart:89`、执行 `:1927-1953`、解析 `declarative_flow_parse_part.dart:3216`、实现 `generic_tables.dart:572`），`headerRows` 取值 1..5、缺省 5，只收窄星期表头扫描范围。1.27.0 新增视图 v2 `row.mainAxisAlignment`（`declarative_views_v2.dart:933-947` 解析与校验，`declarative_page.dart:1552-1555` 渲染），取 `start`/`center`/`end`，缺省 `start`，未声明时与 1.26.0 行为一致；`<1.27.0` 宿主按未知字段抛 `VIEW_INVALID`。
- `.92`（←`.91`）：`syncMatrixFull` 从 83 步扩到 102 步，在 `matrixFetchLinks` 之后插入 `matrixScanTimetable`（`0.1.92/flows.json:10529-10536`，`op: parse_timetable_tables`、`tableSelector: table`、`headerRows: 5`、`allowEmpty: true`），把扫描到的课程/时段映射为中性 `courses`/`sessions` 并新增 4 个 emit；无课表时不产生待删除学期集合，旧课表保留。视图侧只改学分进度 trailing 行的 `mainAxisAlignment: "end"`（`0.1.92/views.json:453`，三个子槽 `flex [0,0,0]`），`hostRange >=1.27.0 <2.0.0`。验收记录 [v2-0.1.92-timetable-scan-2026-12-28.md](../acceptance/v2-0.1.92-timetable-scan-2026-12-28.md)。
- `.93`（←`.92`）：`pages.academics` 的 `pullRefreshAction` 由 `refresh` 改为 `gradesSync`（`0.1.93/views.json:3154`），新增 `sourceSync.gradesSync` 单源 `jwglxt`（`:3156-3160`，`enabledField: jwglxtEnabled`）与 `actionFollowUps.gradesSync → setGradeFilters`；`syncJwglxtGrades`（`0.1.93/flows.json:17227`，47 步）逐字节复用 `syncJwglxtFull` 的 24 步门禁与 5 步成绩逻辑，`refreshAcademics` 末尾追加 `g93ReadJwglxtEnabled`/`g93EmitJwglxtEnabled`（`:1730-1741`）投递 `jwglxtEnabled`。`onLoad`/`onTick` 保持本地 `refresh`，不为 `actions` 加兜底。验收记录 [v2-0.1.93-grade-pull.md](../acceptance/v2-0.1.93-grade-pull.md)。
- 宿主配合改动（工作树，未提交）：`ExternalPlugin` 对 `sourceSync[].action` 引用的已声明流程直接登记（`lib/plugins/runtime/external_plugin.dart:82`）并提供 `hasFlow`（`:37`）；`ExternalPluginPage` 组内动作改用 `hasFlow` 解析（`lib/ui/external_plugin_page.dart:871`），组成功后与普通动作共用 `_scheduleFollowUpsAfterSuccess`（`:345`、`:773`），并保持 `fromSourceSync` 分支不弹授权/同步确认。
- 本机实跑（`TEMP`/`TMP` 指向 `build/tmp-flutter-temp`）：`flutter test --no-pub third_party/swust_plugins_repo/tools/verify_v2_0_1_92_timetable.dart third_party/swust_plugins_repo/tools/verify_v2_0_1_93_grades_pull.dart` → 18 passed（`.92` 8/8、`.93` 10/10）；`flutter test --no-pub test/generic_table_flow_test.dart` → 26/26。全量套件、`flutter analyze`、`dart format` 未在本轮重跑，不引用历史数字充当本轮结果。
- 补测内容：`test/generic_table_flow_test.dart` 新增「表头落在第 4/5 行时与 `parse_timetable_table` 一致」（含 `headerRows: 3` 对第 4 行表头、`headerRows: 4` 对第 5 行表头按 `PARSER_TABLE_INVALID` 失败）与「默认周次与显式 1 周按同一键去重」（无周次与「1周」得到同一 `mxs-` id，跨表重复只留 1 条时段）；旧版对拍助手的 id 编码同时改为按缺省后的 `{1}`（`test/generic_table_flow_test.dart:240`），与宿主 `generic_tables.dart:458-461` 同口径。
- 台账：`G-04` 换实现证据（`.92` 的 `refresh` → `.93` 的 `gradesSync` 单源下拉，10/10 合成通过），`S-31`/`S-32` 从「插件零调用」改为「`.92` 源码级接线 + 8/8 验证」，`G-16` 补协议 1.27 的 `mainAxisAlignment: end`。四行评级均不动，合计仍为 **107 已具备 / 245 部分 / 0 缺失 / 0 不可判定**。
- 证据边界（第二十三轮时点；`.93` 设备安装与 followUp 单次调度更新见第 25 节）：`.92`/`.93` 未签名、未进 `catalog.json`、未生成 `.gnplugin`、当时未安装到任何设备；设备证据当时停在 `.91`（`user12`、飞行模式、`activeVersion=0.1.91`）。真实教务登录、真实成绩页与验证码、真实矩阵页课表扫描结果、三源同步写回与网络受限场景全部未测；离线未知项不能视为已证明完成。`G-16` 还缺 v5.1.1 同机型同缩放对照截图，现役雾蓝 GPA 卡的对齐差已知仍在。
- 结论边界：本轮只推进了「代码 + 合成验证」这一段，A2/A4/A8 均未结项，A9 未开始，v5.1.1 整体对齐不得标为完成。

## 25. 协议 1.28.0、`S-13`/`S-14`、试算快照、followUp 单次调度与 `.93` 设备安装（2026-12-28）

- 协议：`lib/plugins/contracts/host_version.dart:220` 为 `kHostProtocolVersion = '1.28.0'`。`parse_timetable_table`/`parse_timetable_tables` 新增可选 `cellBlockSelector`（1..128 字符，`declarative_flow_parse_part.dart:3213-3231`、`:3281-3299`，实现 `generic_tables.dart:522`、`:574`、`:627`、`:653`、`:671`、`:746`、`:772`）：插件声明相对单元格选择器后，宿主对每个命中的星期列单元格先按子块读取保留 `<br>`/块级换行的文本并逐块解析课程，无子块命中时回退整格。新增 `parse_timetable_rows`（注册 `declarative_flow.dart:90`、执行 `:1963-1996`、解析 `declarative_flow_parse_part.dart:3301-3331`、实现 `generic_tables.dart:94`）：把 `parse_tables` 读出的列表行按 `name`/`courseName`、`weekday`、`slots`（可选 `teacher`/`location`/`weeks`）归一化为课程/时段，无可解析行且 `allowEmpty:false` 抛 `PARSER_TABLE_INVALID`「课表列表为空」。宿主不内置 `.kbcontent`、`#kblist` 或任何学校表头；依赖这两项能力的插件 `hostRange` 下限应写 `>=1.28.0`。
- `S-13` 单元格换行补测：`test/declarative_table_grid_test.dart:125`「单元格内换行保留，多课程行可由插件再拆分」与 `:146`「单元格内 `<br>` 与块级课程格保留换行边界」，本轮该文件 11/11；`#kbtable` 网格选择器与表头列映射仍在插件侧，插件尚未接线，评级保持「部分」。
- `S-14` 宿主能力已具备、插件接线中：宿主 `cellBlockSelector` 与 `parse_timetable_rows` 已落地，`test/generic_table_flow_test.dart` 的 `cellBlockSelector` 多课程拆分（`:1215`）、flow 透传（`:1262`）、列表行归一化（`:1300`）、flow 输出与 trace 不泄露课程名（`:1333`）、`#kblist` 合成链路（`:1369`）本轮全过（该文件 32/32）。截至本轮复核，插件仓没有 `0.1.94/` 目录，`.94` 接线由并行任务推进，`.92`/`.93` 未调用这两项能力，也无设备记录，评级维持「部分」，不得提前升「已具备」。
- GPA 试算数据面：`buildPluginDataSnapshot` 新增 `simGpa`/`simCredits`/`simCreditsText`（`lib/plugins/runtime/plugin_data_snapshot.dart:60-62`），取自 `grade_metrics.dart:80-117`：`credit > 0 且 score/gradePoint 至少一项` 的集合（含挂科），`simGpa = Σ(有效绩点×学分)/学分`。该集合与 v5.1.1 `simulateGpa` 的 `included` 同口径，补上 `gpa`（排除有效绩点 0）与 `totalCredit`（含全部记录）无法还原的 P 与 C。证据 `test/grade_trial_projection_vectors_test.dart` 本轮 3/3：快照字段断言（`simCredits=5`、`simGpa=12/5`、`simCreditsText='5.0'`）、3.3 反例（只有 `simGpa`/`simCredits` 能还原 v5.1.1 试算结果）、3-1~3-10 十组向量经 `gpa_projection` 复现 v5.1.1；原有 7 条向量测试与 `.54` 验证器保留。`G-39`/`G-41` 只补离线证据，不改评级。
- `sourceSync` followUp 单次调度修复：组成功后调用 `_scheduleSourceSyncGroupFollowUps`（`lib/ui/external_plugin_page.dart:391`、`:482`）只排一次组级 followUp 链，不并入 onLoad 刷新；组内单源（`fromSourceSync`）在成功分支被排除（`:774-787`），不再各自派生 followUp，避免同一批同步多跑一轮流程与额外预览/提交事务。证据：`test/source_sync_flow_test.dart:714`「下拉执行 sourceSync 组成功后 followUp 只执行一次且不弹确认」与 `:761`「源同步组只跑组级 followUp 链，组内单源不再派生 followUp 或 onLoad」，本轮该文件 18/18；`test/external_plugin_source_sync_flow_test.dart` 4/4 覆盖 `sourceSync` 直接引用流程 id 的登记与拒绝规则。`G-04` 同步该证据，`gradesSync → setGradeFilters` 每批只跑一次。
- `.93` 设备证据（`user12`，2026-12-28）：`emulator-5554` 的 `user12`（GridNovaOfflineQA）装有宿主 `5.2.0-pre.8-debug`（`versionName=5.2.0-pre.8-debug`）与 `.93` QA 临时签名离线包，`registry.json` 记录 `activeVersion=0.1.93`、`previousVersion=0.1.91`、`source=local://bundle/v93-offline-qa.gnplugin.zip`；设置卡显示 v0.1.93；成绩页合成数据显示 3.65/80.1/3.59 与 37.0/54.0，绩点试算默认 3.50/3/85 输出 2.97 并判「目标超过五分制上限」；全程未触发网络请求，app PID 定向 logcat 错误筛选 0 命中；截图 `build/emulator-smoke/continuation-v93-grades.png`、`continuation-gpa-result.png`。该轮只构成安装链与合成数据渲染证据：界面与 v5.1.1 基准（左列主 GPA + 右列两行指标）结构一致，未做像素级视觉验收、不据安装链上调视觉评级；真实登录、真实成绩页、验证码与网络同步仍未验。
- 本机实跑汇总（`TEMP`/`TMP` 指向 `build/tmp-flutter-temp`）：`test/grade_trial_projection_vectors_test.dart` 3/3、`test/source_sync_flow_test.dart` 18/18、`test/generic_table_flow_test.dart` 32/32、`test/declarative_table_grid_test.dart` 11/11、`test/host_protocol_version_test.dart` 7/7、`test/external_plugin_source_sync_flow_test.dart` 4/4。全量套件、`flutter analyze`、`dart format` 未在本轮重跑，不引用历史数字充当本轮结果。
- 台账与边界：`S-13`/`S-14`、`G-39`/`G-41`、`G-04` 只更新证据，评级一条未升，合计仍为 **107 已具备 / 245 部分 / 0 缺失 / 0 不可判定**。`.94` 在本节时点未落盘，随后已接线并完成离线验证（见第 26 节），仍未安装到设备；`.92` 未安装；真实网络、真实课表/成绩页、三源写回与网络受限场景全部未测，离线未知项不能视为已证明完成。本轮只改 `docs/plans/SWUST_V511_PARITY_MATRIX.md` 与本文件，未改 SDK 文档、代码、插件仓或验收记录，不覆盖并行代理工作，不提交。


## 26. 协议 1.29.0、`scan_generic_page` 与插件 `.94`（2026-12-28）

- 协议：`lib/plugins/contracts/host_version.dart:221-227` 为 `kHostProtocolVersion = '1.29.0'`。`scan_generic_page` 属于 `kFlowOperationsV2`（`declarative_flow.dart:92`），v1 schema 走 `FLOW_UNKNOWN_OP` 拒绝；执行分支 `:2018-2045` 校验输入变量与 `saveAs` 后，经 `_tableHtmlSources` 取源、`GenericPageScanner.scanPages` 扫描，`broker.record` 只记录表/课程/时段/成绩/考试条数。解析 `declarative_flow_parse_part.dart:3335-3382` 接受 `input`/`saveAs` 与可选 `tableSelector`（默认 `table`）、`semesterId`、`cellBlockSelector`，选择器限 1..128 字符、`semesterId` 不超过 128 字符。
- 能力边界：`lib/plugins/runtime/generic_page_scan.dart` 的 `GenericPageScan` 与 `GenericPageScanner`（`:61`、`:78`、`:125`）按通用表头关键词分类课表/成绩/考试，输出 `tableCount`、`detectedKinds`、`courseCount`/`sessionCount`/`gradeCount`/`examCount` 与四类记录；单页 HTML 上限 `kGenericTableMaxHtmlBytes`、候选表上限 `kGenericTableMaxTables`（`generic_tables.dart:15-16`）。输入为单个 HTML、HTML 数组或 `fetch_urls` 结果数组（`{ok, body}`，`ok:false` 跳过、最多 32 份，`declarative_flow_helpers.dart:214-242`）。宿主不内置 `.kbcontent`、`#kblist` 或学校表头。
- 插件 `.94`：从冻结 `.93` 派生，`hostRange >=1.28.0 <2.0.0`，`syncMatrixFull` 102→121 步；`matrixScanTimetable` 增加 `cellBlockSelector: ".kbcontent, .kbcontent1"`（`0.1.94/flows.json:10542-10550`），网格无课程时按 `matrixCourseCount==0` 执行 19 步回退链（`parse_tables` 校本列别名 → `parse_timetable_rows`，`flows.json:10824`）；`views.json` 与 `.93` 逐字节一致。
- 验证与制品：`verify_v2_0_1_94_timetable_fallback.dart` 10/10；与 `.92` 8/8、`.93` 10/10 合并一次运行 28/28；`build_v2_0_1_94.py --check` 幂等复现（manifest `679fed6a…`、flows `36f558a1…`、views `763a3433…`）；`plugin_sdk validate` 为 `VALID`、digest `aa438cc5168e2f675b5633c0b1ac11f23e43fed5a98e0c41a144d6b82df3d2b1`。
- 签名与发布：只有 `build/emulator-smoke/cn.swust.campus-v2-0.1.94-offline-qa.gnplugin` 与 `.sig.json`（key `ed25519:759620ace4be14e0`，`artifactDigest` 与 SDK digest 同值）。该 QA 签名产物未进 `catalog.json`、未生成正式发布包、未上架，不构成发布状态。
- 台账：`S-34` 只换证据（通用扫描分类器与聚合模型已实现），因缺设备与真实页面样本保持「部分」；`S-14` 维持「部分」。按行重算合计仍为 **107 已具备 / 245 部分 / 0 缺失 / 0 不可判定**（G 14/46/0、E 13/27/0、C 12/43/0、L 10/14/0、H 22/14/0、I 27/5/0、A 9/36/0、S 0/60/0）。
- 边界：`user12` 的 `activeVersion` 仍为 `0.1.93`，`.94` 未安装；`.94` 的安装链、页面渲染、下拉同步与 logcat 均无记录，真实教务登录、真实矩阵页/成绩页/考试页 HTML、`detectedKinds` 分布、验证码与网络受限场景同样未验。A1/A2/A8 均未结项，A9 未开始。

## 2026-12-31 底座回滚：0.2.3 重新以 0.1.111 为基线

- 起因：本日早前的 0.2.0–0.2.2 轮把插件重写成 6 流程 / 11 页的瘦身版，`auth` 页被压成「统一身份认证卡 + 三个按钮 + 两个空列表」，v5.1.1 数据源页的校园网提示卡、身份卡三态、数据源分组与开关、轻量同步/全量双按钮全部丢失，A-01–A-19 在本轮制品上不再成立。
- 处置：`plugins-v2/cn.swust.campus-v2/0.2.3` 直接以 `0.1.111` 的 `manifest.json`/`flows.json`/`views.json` 为底座，仅改 `version` 为 `0.2.3` 并补 `requestBudget: 200`（0.1.111 无该字段，宿主默认 16 次不足以跑完 128 步登录流程）。
- 校验：`plugin_sdk validate` 为 `VALID`、digest `818bb1ebdde084275436b7af98444299be30d7868c99165382b511a9422022d8`；宿主侧 `ExternalPlugin.fromJson` 深解析通过（12 页）。
- 设备证据（`gridnova_api36` / `emulator-5554`）：导入 0.2.3 后「数据源」页实测出现校园网提示卡、「尚未登录 / 验证手机号后可同步全部教务系统」身份卡、「手机号登录」主按钮与「验证码恢复登录」次按钮、「暂无成功同步记录」、「数据源 2 / 3 已启用」、新教务系统 / 实验教务系统 / 旧系统（不建议使用 + 说明）/ 三张源卡带开关、底部「轻量同步」「全量」；综合页（校历与学业、常用教务系统、校园与生活）正常。截图 `build/emulator-smoke/auth-v511.png`、`build/emulator-smoke/hub-v511.png`。
- 代价与后续：0.2.x 轮里新增的 `selection`（选课与志愿）、`hall`/`bus`/`labJw`/`oldJw` 页不在 0.1.111 页集内，本次回滚后不再出现；若要保留，需要在 0.1.111 底座上单独移植页面与其流程，而不是继续维护那套瘦身重写。
- 未验：真实短信登录、选课/成绩/课表真实数据、矩阵与实验教务的抓取仍然未接通，与前几轮一致。

## 2026-12-31 细节收口：0.2.8（身份卡去重 + 字号色值）

- 移除：身份卡「验证码恢复登录」按钮及其说明文案（未登录态只剩「手机号登录」，重新验证态只剩「重新验证 / 退出」，与 v5.1.1 `sources_page.dart:472-496` 一致）。`recoverSessionCaptcha` 动作保留，数据源卡的验证码态仍在用（3 处）。
- 字号：源卡状态说明（`{{*StatusDetail}}`）改 10.5px + `muted`，对齐 v5.1.1 `sources_page.dart:622-625`。
- 事故：0.2.6 / 0.2.7 两个制品把 `styledText.color` 写成 `tertiary`，而 v2 视图的合法色值只有 `_v2Tones`（`surface/card/warm/hero/heroSecondary/heroTertiary/primary/accent/success/warning/danger/neutral/muted`）。`plugin_sdk validate` 只校验结构与清单，不查视图枚举，因此两个版本都是 VALID；直到导入时才被宿主深解析拦下：`VIEW_INVALID：pages.auth.root.children[6].children[1].children[0].color 无效`。设备上这两版从未写入安装记录（`registry.json` 仍停在 0.2.5），行为符合「解析不过就不写记录」的预期。
- 方法修正：插件制品在打包前必须跑一次宿主深解析（`ExternalPlugin.fromJson` 的临时 flutter test），不能只看 `plugin_sdk validate`。0.2.8 即按此流程验证后发布，digest `c5629a9f67e3c34cb5f872438d3c1edee1c660b1652ce5131b767688670251bd`。
- 设备证据：`emulator-5554` 导入 0.2.8 后 `registry.json` 的 `activeVersion` 为 `0.2.8`；数据源页身份卡只有「手机号登录」，源卡状态说明为小号浅色，底部「轻量同步 / 全量」3:2 完整可见。截图 `build/emulator-smoke/auth-028.png`。
