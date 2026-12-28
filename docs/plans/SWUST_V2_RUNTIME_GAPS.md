# 声明式底座能力缺口清单（v5.1.1 对齐用）

> 整理日期：2026-12-24，最近更新：2026-12-27（D-26，协议 1.17.0）。来源：[SWUST_V511_PARITY_MATRIX.md](SWUST_V511_PARITY_MATRIX.md) 的「需要的通用底座能力」列，对照当前 v2 运行时（`lib/plugins/runtime/declarative_views_v2.dart`、`declarative_flow*.dart`、`docs/PLUGIN_RUNTIME_V2.md`）。
> 原则：下列能力全部按通用能力设计，参数与数据由插件提供；不得在宿主写学校名称、域名、认证或校历规则。

## 1. 已有可复用，不计缺口

- 视图：`panel` `metric` `progress` `badge` `segmented` `collapsible` `collection`（`searchHint`/`filters`/`sorts`/`groupField`）`when`（`segment/equals`、`toggle/equals`、`var/varEquals`、`var/varNotEquals`）`button` `styledText` `row` `column` `divider` `spacer`；另有已落地的 `actionRow`、`sheet:row`、`chips`、`wrap`、`tag`、`bars`、`calendar`、`managedSections`、`groupedCollection`、`dialog`/`formSheet`（2026-12-26 起 `dialog` 字段支持 `min`/`max`/`exclusiveMin`/`errorText`/`rangeErrorText` 本地校验，`calendar` 为周一网格）；页面内 `routes`；`settings.entry`；页面动作动态 `prompt`。协议 1.6.0 起：`toggle` 支持 `valueVar`/`action`，`select` 支持静态 `options` 与 `debounceMs`，`collection` 支持 `searchAction/searchVar`、`filterAction/filterVar`、`sortAction/sortVar`，页面支持 `actionFollowUps`/`actionReloadOnLoad`；`collapsible` 支持 `countFrom`，标题/副标题 `{{count}}`/`{{filteredCount}}` 取下游集合过滤后行数（`test/declarative_filter_binding_test.dart`、`test/declarative_collapsible_count_test.dart`）。
- 流程：`request`（GET/POST、JSON/form、json/html/text/base64、状态/响应头/最终 URL）、`crypto`（RSA PKCS#1 v1.5、AES-128-CBC）、`extract`（html/json/regex）、`assert`、`captcha`（宿主回调）、`map_records`（path/regex/default/weeks 转换）、`set`、`emit`、`storage_read/write/remove`、`gpa_projection`（输出 2 位绩点文本、1 位所需分数或「不可达」、可达文本；`.54` 在其上补有效 N 门口径与两行试算原文）、`grade_stats`/`grade_analysis`（累计/必修/趋势/最近对比/逐课口径）。
- 宿主：`IoSessionNetworkTransport`（按插件隔离的内存 Cookie Jar、跨源清敏感头、不暴露 Cookie）、权限清单与 `data.read` 快照、`applyDeclarativeImport`（dryRun 预览、Repository.merge 按来源替换、失败回滚）、插件市场（签名、验签、安装、更新、回滚、启停）。

## 2. P0 通用界面组件缺口

| 编号 | 能力 | 说明 | 服务阶段 |
| --- | --- | --- | --- |
| D-01 | 对话框组件 | 标题、可滚动内容、文本输入（标签、键盘类型、校验）、按钮；打开与关闭后回填结果。用于绩点试算弹窗、确认类交互 | A2 |
| D-02 | 底部 sheet 组件 | 标题、可滚动内容、关闭按钮；用于考试详情、同步变更等 | A3/A8 |
| D-03 | 图表组件 | 分布条形图（含「非数值」计数）与学期趋势图，纯数据驱动、无第三方依赖 | A2 |
| D-04 | 月历组件 | 月份标题、周首、日格、日期标记（上课/放假）、上一月/下一月、日期点击回调 | A5 |
| D-05 | 行卡片与标签组件 | 成绩行（分数/绩点/学分/性质标签）、课程瓦片、考试卡、链接卡、班车卡、电话/设施卡；样式 token（配色/圆角/字号/间距）由插件传入，复用 v5.1.1 取值（0.1.22/0.1.23：`actionRow`、`sheet` row、`chips`、`divider` 缩进、`panel` 无内边距/`gap`、`row.flex` 已落地） | A2–A7 |
| D-06 | 分组标题与计数 | `SectionLabel` 等价物：标题 + 数量 + 可选徽标；`managedSections` 内置带图标标题，`_SectionLabel` 等价样式已具备。2026-12-26：`collapsible` 支持 `countFrom`，标题/副标题 `{{count}}`/`{{filteredCount}}` 跟随下游集合的本地搜索/筛选/排序结果（`test/declarative_collapsible_count_test.dart` 覆盖 8→1→8→6→0 与指定集合） | A3/A5/A6 |
| D-07 | 拖拽管理列表 | 拖动排序、固定/取消固定、显示/隐藏、恢复默认、保存与失败提示（`manage` + `managedSections` + 插件 `storage.plugin` 已落地 0.1.22） | A6 |
| D-08 | 选择器组件 | 范围/学期下拉、类型菜单、排序菜单、分段内二级筛选；2026-12-26：协议 1.6.0 起 `select` 支持静态 `options`、`valueVar` 种子与 `action`/`debounceMs`，`collection` 的筛选/排序 chip 可驱动流程变量（`test/declarative_filter_binding_test.dart`） | A2/A3/A4 |
| D-09 | 日期与时段选择 | 复习任务日期、时段（开始/结束）、冲突提示 | A3 |
| D-10 | 外链打开动作 | 系统浏览器打开、失败返回状态（不弹原生错误） | A6/A7 |
| D-11 | 带参路由与详情页 | 在现有 routes 上支持参数（课程/班级/考试 id）与返回 | A4/A7 |

## 3. P1 通用计算与格式化动作

| 编号 | 能力 | 说明 | 服务阶段 |
| --- | --- | --- | --- |
| D-20 | 成绩统计动作 | 平均学分绩点、加权平均分、必修绩点；原始绩点优先、零学分/文字成绩排除、学分加权；与 v5.1.1 `grade_analytics.dart` 对拍 | A2 |
| D-21 | 成绩分析动作 | 五档分布（0–59/60–69/70–79/80–89/90–100）、非数值计数、学期趋势 | A2 |
| D-22 | 试算弹窗接线 | 在现有 `gpa_projection` 上补弹窗、默认值 3.50/3/85、字段校验、结果与错误文案；2026-12-26：`.54 gradeInsights` 已输出「试算后绩点 X.XX」「达到目标约需 X.X 分（按当前 N 门有效成绩计算）」与不可达原文，纯 Dart 验证器 7 条向量通过；弹窗 UI 绑定与设备验收未做 | A2 |
| D-23 | 学分模型动作 | 已修/在修/未修判定、计划外课程、通识选修要求、进度、按性质/修读情况/建议学期分组与二级筛选（0.1.24：`groupedCollection` + 快照 `natureGroup/studyStatus/semesterGroup/statusTag/courseTypeTone/creditText/planMetaLine` 已落地） | A4 |
| D-24 | 考试状态动作 | 进行中/即将开始/时间待确认/已结束分组、倒计时、周次换算、最近考试选取 | A3 |
| D-25 | 搜索/筛选/排序动作 | 类型包含匹配（必修/限选/任选/体育）、3 种排序（学分/分数/绩点，稳定）、名称/内容搜索；2026-12-26：协议 1.6.0 起 `collection` 的 `searchAction/searchVar`、`filterAction/filterVar`、`sortAction/sortVar` 已接线（`test/declarative_filter_binding_test.dart`），`.51 setGradeFilters` 管线与 `.53 gradeScope` 范围过滤有纯 Dart 验证器；设备未导入 `.55` | A2/A3/A7 |
| D-26 | 日期与周次工具 | 学期起始日、周次、自然日差、ISO 日期解析与格式化。宿主侧 2026-12-27 新增协议 1.17.0 `date_calc`：ISO/`DateTime` 输入、可选学期起始日、标准化日期/时间、星期、自然日差、未截断周次与周一/周日区间，回归 `test/date_calc_flow_test.dart` 6 条；插件接线与设备验收未做 | A3/A5 |

## 4. P2 通用数据、会话与同步能力

| 编号 | 能力 | 说明 | 服务阶段 |
| --- | --- | --- | --- |
| D-30 | 插件数据集持久化 | 学期/课程/时段/成绩/考试/培养方案/校历/身份等多数据集命名空间存储，跨重启 | A8 |
| D-31 | 会话与凭据安全存储 | Cookie/会话跨重启保存，存宿主安全存储，不暴露给插件、trace、日志 | A8 |
| D-32 | 持久 Cookie 会话 | **宿主侧已闭环（2026-12-27 审计）**：`plugin_session_store.dart` 使用设备绑定 AES-GCM 独立文件，只保存明确过期 Cookie 与脱敏元数据；`AppState` 跨重启恢复先进入待验证态，绑定发布者/来源/权限指纹/保险库 salt，服务端复核后才 `signedIn`；停用、卸载、撤回授权、登出、记录/Cookie 过期、切库与绑定不符均清理，同范围版本更新/回滚保留。`test/plugin_session_persistence_test.dart` 9/9 覆盖跨重启、记录级 TTL、logout 三文件清理与同范围版本变化；真实设备/真实账号验收归 D-42 | A8 |
| D-33 | 验证码图片弹窗 | 宿主验证码 UI（现有 `captcha` 回调）；接入正式已安装插件运行器 | A8 |
| D-34 | 短信验证码状态 | 发送/倒计时/重发/错误文案，手机号校验 | A8 |
| D-35 | 同步任务与 background.sync | 宿主侧完成（2026-12-25 full suite 主验收 839/839 通过）：后台调度、宿主任务状态/步骤进度、全量/轻量档位路由、失败指数退避（封顶 60 分钟）、卸载即清理（商店 revision 订阅 + `pruneToInstalled` 兜底）；仍缺真实插件 `background.sync` 声明与设备验收——`0.1.37` 清单只有 `ui.navTab`×2 与 `settings.entry`，未声明后台贡献 | A8 |
| D-36 | 数据集写回动作 | 把流程输出写回应用数据（成绩/考试/培养方案/学籍/课表），支持 `planCourses/planRequirements/profile`、按来源替换、空快照保留旧值与失败回滚 | A8 |
| D-37 | 培养方案 PDF 下载与解析 | 通用宿主能力；链接发现放插件 flow；解析结果缓存与失败原因。宿主侧 2026-12-26 已落地通用 `pdf_text`：PDFium 文本提取、2 MiB 输入上限、页数/字符预算、`error`/`failedPages` 单页失败标记、`textEmpty` 与 `PDF_TEXT_EMPTY`（扫描版不再返回空成功）、`PDF_INPUT_*`/`PDF_PARSE_FAILED`/`PDF_ENGINE_UNAVAILABLE`/`FLOW_BUDGET_EXCEEDED` 稳定失败码，回归见 `test/pdf_text_runtime_test.dart` 12 条（真实 PDFium 解析本机合成 PDF + 桩引擎覆盖单页失败聚合）；解析结果缓存仍由插件用 `storage_write` 保存，培养方案页与附件链接发现属插件侧，D-37 未结项 | A4 |
| D-38 | 表格/HTML 解析覆盖 | 基于现有 `extract` + `map_records` 验证 5 类教务表格（jwglxt/aexp/matrix/generic）；不足处补通用解析动作。**部分完成（2026-12-26）**：新增 `parse_table_grid`（rowspan/colspan 网格、合并表头、单元格换行保留）与 `parse_table_index`（逐表枚举 `header/headerText/rowCount`，下标与网格同序）；表头分类与列语义仍由插件声明 | A8 |
| D-39 | 旧数据迁移映射 | 进行中：旧字段 round-trip 保持，`data.read` 新增只读归一化投影（培养方案课程/旧来源/脱敏认证状态、成绩匹配计数）；插件侧按自身来源规则采用旧方案的动作仍待插件实现 | A8 |

## 5. P3 发布与验收支撑

| 编号 | 能力 | 说明 | 服务阶段 |
| --- | --- | --- | --- |
| D-40 | 插件入官方 catalog | `cn.swust.campus-v2` 签名发布、摘要、权限/隐私声明、兼容 range | A9 |
| D-41 | 双形态设备验收 | Android 模拟器（当前在线）+ 鸿蒙三折叠（`hdc` 当前无设备，需重启 HDE 模拟器） | A9 |
| D-42 | 质量门 | `flutter analyze --no-pub`、`flutter test --no-pub`、插件仓库 `tools/validate_repo.py`、CI Release 工作流 | 全程 |

## 6. A1 实施顺序建议

1. 界面基础：D-01、D-02、D-04、D-05、D-08、D-09、D-10、D-11（先覆盖 A2 成绩页与 A3 考试页所需）。
2. 计算动作：D-20、D-21、D-22、D-24、D-25、D-26（以 [SWUST_V511_TEST_VECTORS.md](SWUST_V511_TEST_VECTORS.md) 为对拍）。
3. 数据与同步：D-30、D-31、D-32、D-33、D-34、D-35、D-36。
4. 进阶 UI：D-03、D-07、D-06、D-23；解析能力 D-37、D-38；迁移 D-39。

## 7. 备注

- 视觉 token（暖色纸张底、卡片圆角/阴影、分段 160ms 动画、标签配色等）直接按 v5.1.1 取值，通过插件样式参数与通用组件默认值对齐，不写进宿主分支。
- 现有 `gpa_projection` 的 `reachable` 文本输出已于 0.1.11 实测，见 `docs/acceptance/v2-draft-plugin-2026-12-23.md`。
- 本清单会随 A0 矩阵复核与 A1 实现更新；新增能力必须先证明通用性。

## 8. 实现进度（截至 2026-12-26）

原记录按切片逐段堆叠，且第 31、32 段各出现两次；本表按能力归并，`原切片` 仅作检索用，结论以本表为准。

| 能力 | 原切片 | 状态与证据 |
| --- | --- | --- |
| 计算、图表、对话框、sheet、选择器、日期与刷新 | 1–18 | 完成；`grade_stats`/`grade_analysis`/`credit_summary`/`exam_overview`/`date_math`/`select`/`groupedCollection`/`manage`/`onTick` 等已落地，验收见 `docs/acceptance/v2-0.1.12…0.1.29` |
| CAS 密码登录到课表预览 | 19 | 离线；真实账号与校园网未验（`v2-0.1.30-jwglxt-scrape.md`） |
| jw-base 只读接口 | 20 | `parse_table.tableIndex` 支持同选择器多表；0.1.31 页面已建 |
| 0.1.32 入口收口、内置浏览器、短信单流程 | 21 | 合成 + 签名 + 模拟器（到达登录表单，未发码） |
| 0.1.33 数据源页与三源卡 | 22 | 签名 + 模拟器（页面、表单可见） |
| 0.1.34 三源有界同步与来源隔离 | 23 | 签名 + 模拟器（授权记忆）；真实同步未验 |
| 0.1.35 学籍/培养方案写回、会话恢复 | 24 | 签名 + 合成；无设备；6 请求预算内 |
| D-35 任务状态、档位路由、退避、卸载清理 | 25/26/28 | 宿主侧完成（`plugin_tasks`、轻量优先、5→60 分钟退避、revision 清理）；缺真实插件 `background.sync` 与设备验收，不结项 |
| D-39 旧保险库只读投影 | 27 | 宿主 `legacy_vault_view` 完成；插件侧「采用旧方案」动作未做 |
| `when.varNotEquals` | 29 | 完成，考试分组用于非空守卫 |
| D-37 `pdf_text` | 30 | PDFium 文本提取、2 MiB 上限、单页失败标记、扫描版 `PDF_TEXT_EMPTY`；12/12；无设备 |
| D-38 表格网格与逐表枚举 | 31/34 | `parse_table_grid` 10 条、`parse_table_index` 8 条；真实页面未验 |
| 宿主协议 1.1.0 | 32 | 集中 `kHostProtocolVersion`；5 条用例 + 44 条回归 |
| HTTP 默认头、跳数与严格重定向 S-49 | 32/35 | 8 跳、每跳重设头、303/307 语义、`redirectMethodPolicy`；6+7+3 条；与基准仍有 301/302 差异 |
| 字符集识别 S-51 | 35 | `http_charset.dart` 嗅探 + GBK/GB18030/Big5/HKSCS 纯 Dart 解码器（严格失败宽松、lossy 标记）；11 条；剩余响应头小写合并、`close` 与真实网络页面 |
| 培养方案链接发现 C-49–C-55 | 31/36 | `extract_links` 元素覆盖、`<base>` 安全、PDF/下载语义、专业过滤；19+4 条；`.45` 仍未接新参数 |
| `request.urlVar` + 0.1.41 `loadPlanPdf` | 32 | 2/2 + 插件验证全 OK；C-48 记录识别在 `.44` |
| `match_records` + `extract.optional` | 37 | 14 条 + 28 条定向回归；协议 1.2.0；超时隔离 |
| `sort_list`/`fallback_value`/`filter_list` 范围运算 | 38 | 16 条 + 37 条定向；协议 1.3.0；`fallback_value` 至今无插件使用 |
| `.45` 生成器、考试与日程字段 | 39 | 9/9、`.44` 验证器对 `.45` 9/9；`validate` `5bc0bc7d…`；已验签上机，未登录未同步 |
| `.46` 视图、继承与流程 | 40 | 提交 `8d1e136`；继承 + 11 项真实执行器 + 9 项 UI 视图；`validate`/`verify` `c1a954af…`；临时签名时主仓 993/993；临时签名上机 |
| `.47` 空成绩、学期对比、考试/日历 | 41 | 提交 `7d52c62`、digest `ef28c08a…`；SDK 校验与两套验证器通过；已双推、升同一隔离用户 |
| `.48` 要求三态、方案头卡与校历上限 | 42 | 插件仓本地 HEAD `180b367`（由 `.47` 派生，已本地提交、未推送、未签名，digest `6fa7cbd9…`）；2026-12-26 10:41 重新生成后 `verify_v2_0_1_48_flows.dart` 6/6、`verify_v2_0_1_48_ui_views.dart` `ALL PASS`（C-10 三态互斥、L-15/16/18、方案页合并/互斥/issue/零空标点/0 网络）；10:41 之前的 C-10「期望 3 行、实际 4 行」与 `semesterSort48` 转型失败属中间态，已作废；未单独上机 |
| `.49` 成绩分析口径拆分与试算校验 | 43 | 由 `.48` 派生（digest `03e63849…`）；分布与逐课口径取 `gradesInScope`（`gradeFilteredCount` 供标题与条形 `max`）、趋势与最近对比取 `grades`；试算字段补 `min`/`max`/`exclusiveMin`/`errorText`/`rangeErrorText`；`verify_v2_0_1_49_flows.dart` 3/3、`verify_v2_0_1_49_ui_views.dart` 4/4；未单独上机 |
| `.50` PDF 魔数与专业过滤词表 | 44 | 由 `.49` 派生（digest `5dc85ac2…`）；`pdfMagicGuard` 用 `^JVBERi0` 锁到第 5 字节 `-`（失败文案「无法获取培养方案 PDF」），`majorFilter.notMajorTokens` 补通用词；`verify_v2_0_1_50_plan_pdf.dart` 5/5；`plugin_sdk validate` `VALID`；已用本地 QA 临时签名 zip 在隔离用户上机，未正式发布 |
| 宿主协议 1.4.0 | — | `grade_analysis` 的 `recentComparison`/标量行/`explanations` 与 `plan_lookup`/`degree_match`；主仓 997/997、analyze 与格式检查通过 |
| 宿主协议 1.5.0 | — | 视图 `dialog` 本地数字校验（`errorText`/`rangeErrorText`、`min`/`max` 闭区间、`exclusiveMin`、`number`/`decimal`）、方案只读快照字段（`planCourseRows`/`planTotalCredits`/`planRequirementsActive`/`planIssueText`）与 `assert.containsVar`/`notContainsVar`；`.48` 的 `hostRange` 取 `>=1.5.0` 依赖该批能力，定义见 `lib/plugins/contracts/host_version.dart:25-31`。`.49` 的 `G-37`/`G-38` 走对话框本地校验，`assert.containsVar` 已由 `reviewDatePrefix` 使用，`C-47` 只差把专业名/年级判定接到该断点 |
| 宿主协议 1.17.0 | — | D-26 宿主侧 `date_calc`：ISO/`DateTime` 输入、可选起始日、日期/时间、星期、自然日差、未截断周次与自然周区间；`test/date_calc_flow_test.dart` 6 条、`lib`/`test` analyze 通过；插件接线与设备验收未做 |
| D-32 持久 Cookie 会话 | — | 2026-12-27 宿主侧审计结项：设备绑定加密、待验证恢复、精确绑定、记录/Cookie 过期、logout `.sbk/.bak/.tmp` 清理、同范围版本更新/回滚保留；`test/plugin_session_persistence_test.dart` 9/9；真实设备/账号未验 |

未结项：D-11 带参路由完善、D-26 插件接线与设备验收、D-30/D-31 数据与凭据存储、D-33 验证码弹窗、D-34 短信状态、D-36 全量写回、D-37 缓存与插件入口、D-40–D-42 发布与双形态验收。D-35 与 D-37 仍不结项。
