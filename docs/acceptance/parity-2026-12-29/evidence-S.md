# 模块 S 对齐复核（教务抓取与同步，60 条）

- 复核日期：2026-12-29
- 基线：`docs/plans/SWUST_V511_PARITY_MATRIX.md` 模块 S（S-01…S-60），清单副本 `build/parity/S.md`
- 制品：`third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2/0.1.95/{views.json,flows.json}`（只读）
- 宿主：`lib/`（Flutter 宿主 + 声明式 v2 运行时）
- 只读审计：未改 `lib/`、`third_party/`、`docs/`、`test/`；本文件为唯一新增产物

## 0. 证据基线说明（先纠正 S.md 里的失效路径）

`S.md` 的「证据」列引用 `lib/fetch/jwglxt.dart`、`lib/fetch/aexp.dart`、`lib/fetch/matrix.dart`、`lib/fetch/generic_parser.dart`、`lib/net/session.dart`、`lib/net/rsa.dart`、`lib/sync/sync_engine.dart`、`lib/fetch/registry.dart`、`lib/ui/widgets/sync_changes_sheet.dart`——**这些文件在当前仓库都不存在**。它们对应 v5.1.1 单体内核，现只以冻结参考源保留在 `third_party/swust_plugins_repo/sources/swust-*`。

现行等价物：

| 基线文件 | 现行位置 |
| --- | --- |
| `fetch/jwglxt.dart`、`fetch/aexp.dart`、`fetch/matrix.dart` | 插件 `0.1.95/flows.json` 的 `syncJwglxt*`、`syncAexp*`、`syncMatrixFull` |
| `net/session.dart` | `lib/plugins/runtime/io_session_network_transport.dart` + `host_broker.dart` |
| `net/rsa.dart` | `lib/plugins/runtime/flow_crypto.dart` |
| `sync/sync_engine.dart` | `lib/ui/external_plugin_page.dart`（`_runSourceSyncGroup`）+ `declarative_runner.dart` + `declarative_import.dart` |
| `fetch/generic_parser.dart` | `lib/plugins/runtime/{generic_tables,generic_page_scan,table_grid}.dart` |
| `fetch/registry.dart` | 插件 `views.json` 的 `sourceSync` 声明 |
| `ui/widgets/sync_changes_sheet.dart` | 无对应物（`external_plugin_page.dart` 的 `_showSyncDetailsSheet` 部分替代） |

因此下文所有 `文件:行号` 都是**今天这份仓库**的位置；`flows.json`/`views.json` 的行号指 `0.1.95` 制品。S.md 里旧行号（如 S-31 的 `generic_parser.dart:13-50`、S-32 的 `:52-124`）已无法定位到任何文件。

## 1. 逐条判定
## S-01 [upgrade]
- 判定：四条能力（课表/成绩/考试/学籍）各有一条独立 flow，基准点名的四个模块号全部在制品里。
- 证据：课表 `kbcx/xskbcx_cxXsKb.html?gnmkdm=N2151`（`flows.json:6670`）、考试 `kwgl/kscx_cxXsksxxIndex.html?gnmkdm=N358105`（`flows.json:6883`）、学籍 `xsxxxggl/xsgrxxwh_cxXsgrxx.html?gnmkdm=N100801`（`flows.json:19084`）、学业/培养方案 `xsxy/xsxyqk_cxXsxyqkIndex.html?echarts=1&gnmkdm=N105515`（`flows.json:12034`）；能力入口 `syncJwglxtTimetable/Grades/Exams/Profile/Plan`。测试：`test/source_sync_flow_test.dart` 26/26（引 `syncJwglxt*` 共 30 处）。
- 判定依据：能力集 ×4 与模块号 ×4 均落地；基准把 `N105515` 记作「考试备选」，现用作业情况页（备选考试见 S-18）。

## S-02 [plugin-gap]
- 判定：站点识别的四段响应体证据与版本判定已实现，第五段 `server:ZFSOFT` 缺；宿主侧能力已就绪，只差插件声明。
- 证据：`detectJwglxtSite` 26 步（`flows.json:16119` 起），证据取 `s02ProbeStatus/Ok/Url/FinalUrl/Body`（`:16142` 起）与四段 token（`s02TokJwglxt/s02TokZftalUi/s02TokLoginSlogin/s02TokZfsoft`），含 `zftal-ui` 判 v5（`s02Version`）。宿主：响应头白名单已含 `server`（`io_session_network_transport.dart:447-453`），`request` 支持 `saveHeadersAs`（`declarative_flow_parse_part.dart:125`、`:175`）；但 `fetch_urls` 的键集**不含** `saveHeadersAs`（`declarative_flow_parse_part.dart:3804-3812`），而探测用的正是 `fetch_urls`（`flows.json:16130`）。
- 修复点：制品 `flows.json` `s02ProbeTargets`/`s02ProbePages`（`:16119`/`:16130`）——把 `fetch_urls` 拆成逐目标 `request` 步骤并加 `saveHeadersAs: s02ProbeHeaders`，在 `s02EvidenceText` 拼 `server:` 段；`s02ProbeUrl` 缺失时给 `optional`/缺省。需 `.96` 新版本。断言：探测响应含 `Server: ZFSOFT` 时 `jwglxtSiteEvidence` 含 `server:ZFSOFT`；`detectJwglxtSite` 步骤集合含 `saveHeadersAs`。

## S-03 [upgrade]
- 判定：当前学期参数解析已实现，且与基准三级优先级一致。
- 证据：`flows.json:6647` 的 `s10SemesterTerms`（`op: semester_terms`，`saveXnmAs: termYear`、`saveXqmAs: termXqm`）；宿主 `resolveSemesterTerm`（`academic_terms.dart:147`）顺序为 学期 id → 页面选中项/隐藏域（`parseAcademicTermPage`，`:114`）→ 8 月切分兜底。测试：`test/academic_terms_flow_test.dart` 20/20。
- 备注（非 gap，供 S-10 参考）：制品把 `page` 绑到菜单页 `sessionPage`，若真实站点只在课表页出现 `select#xnm/xqm`，改绑属插件侧。

## S-04 [upgrade]
- 判定：会话存活/失效判定齐备，探针路径与基准不同但语义等价。
- 证据：`probeSession` GET `/xbsy/xbsy_cxJsxsMenuList.html`（`flows.json:6490`）；`requireSessionHost` 断言最终地址含 `jwxt.swust.edu.cn`（`:6590`）、`requireSessionNoLogin` 断言页面不含 `login_slogin`（`:6627`），失败文案「登录状态已失效，请重新验证手机号」。基准的 `302 → 失效` 由「302 后落到 `cas.swust.edu.cn` 故地址不含 jwxt」覆盖，`login_slogin` 标记同样覆盖。

## S-05 [upgrade]
- 判定：三源统一走同一 CAS 登录页，service 指向对应子系统。
- 证据：`flows.json:5560` 首次出现 `https://cas.swust.edu.cn/authserver/login?service=...`；jwglxt 分支为 `service=https%3A%2F%2Fjwxt.swust.edu.cn%2Fsso%2Fzfiotlogin`，aexp 为 `...%2Fswust%2F`（`:7331` `aexpCas`），matrix 为 `...index.cfm%3Fevent%3DstudentPortal%3ADEFAULT_EVENT`（`:8817` `matrixCas`）。

## S-06 [host-gap + plugin-gap]
- 判定：`full` 的范围分派已由插件声明 + 宿主串行执行，但「校历在批内」「全历史课表」「五类 warning」三项未满足。
- 证据（已具备）：`views.json` `pages/auth` 的 `sourceSync.fullSync` 声明 7 个数据集动作，顺序 课表→考试→培养方案→学籍→成绩→aexp→matrix；宿主 `_runSourceSyncGroup`（`external_plugin_page.dart:881-1172`）按声明串行执行、单源登录失效后仅跳过该源（`:919-951`）、部分成功聚合（`:1182-1190`）。测试：`test/source_sync_flow_test.dart` 26/26、`test/external_plugin_source_sync_flow_test.dart` 4/4。
- 修复点 1（host）：`declarative_flow.dart:38-98` 的 `kFlowOperationsV2` 全集**没有任何循环/迭代算子**，插件无法在一次 flow 内枚举学期并对每学期各发一次请求 → 需新增 `for_each`（或 `request_batch`：同一模板按列表展开）算子；期望行为：对输入列表逐项求值 `url`/`form` 模板并聚合结果数组。建议断言：两步模板 `for_each` 对 `['2024','2025']` 各发 1 次 GET，`saveAs` 得到 2 个响应体且顺序与列表一致；空列表时不发请求且不报错。
- 修复点 2（plugin）：`views.json` `pages/auth.fullSync` 与 `pages/credit.fullSync` 在课表动作前插入 `syncCalendarTerms`；课表动作改为按 `termOptions` 逐学期调用（依赖修复点 1）。
- 修复点 3（host）：五类 warning 通道缺失，见 S-39。

## S-07 [host-gap + plugin-gap]
- 判定：学业情况页抓取与要求节点解析已具备；培养方案 PDF 未纳入全量同步，且 PDF 失败文案没有写回通道。
- 证据（已具备）：`syncJwglxtPlan` 请求 `xsxyqk_cxXsxyqkIndex.html?echarts=1&gnmkdm=N105515&layout=default`（`flows.json:12034`）+ 3×`parse_tables` + `parse_html_records` 取 `[xfyqjd_id]`（`flows.json:18508`、`:18514`），节点名取 `data-content`（`:18520`）。
- 修复点 1（plugin）：培养方案 PDF 只在独立 flow `loadPlanPdf`（`flows.json:11906`，73 步）里触发，基准要求 `full` 内包含「获取并解析培养方案 PDF」→ 在 `syncJwglxtPlan` 末尾追加 `loadPlanPdf` 的等价步骤（`request` `responseType: base64` → `pdf_text`）。需 `.96`。
- 修复点 2（host）：`DeclarativeImportMapper.fromOutputs`（`declarative_import.dart:104-291`）只接受 `semesters/courses/sessions/grades/exams/planCourses/planRequirements/profile`，没有 `warnings`/`planIssue` 出口，导致「教务培养方案页面读取失败，请稍后全量同步」无处落地。期望行为：接受可选 `warnings: [string]` 与 `planIssue: string`，并入 `FetchBundle.warnings`（`lib/fetch/adapter.dart:21`、`:72`）与 `pdfPlanIssue`（`:42`），dryRun 预览可见且不改变写回判定。建议断言：输出 `warnings:['教务培养方案页面读取失败，请稍后全量同步']` 时 `writeback.warnings` 含该文案、`IMPORT_EMPTY` 不触发。

## S-08 [plugin-gap]
- 判定：学号兜底接口与培养方案课程 POST 在制品中完全缺失。
- 证据：`cxJxzxjhxfyqKcxx`、`yhlybid` 在 `flows.json` 全文 0 命中；`syncJwglxtPlan` 只解析学业页 HTML 三张表。
- 修复点（plugin，需 `.96`）：新增 POST `/xsxy/xsxyqk_cxJxzxjhxfyqKcxx.html?gnmkdm=N105515`，form `fromXh_id=''`、`xfyqjd_id`、`xh_id`，带 `X-Requested-With: XMLHttpRequest`；`profile.studentNo` 为空时先 GET `/xbsy/xbsy_cxGrxx.html` 从 `yhlybid` 取学号。断言：学号缺失且页面含 `yhlybid=2023xxxx` 时表单 `xh_id` 等于该值；只对叶节点（`wfx` 结尾或 `qtkcxfyq`/`cxcyqkxfyq`）发起请求。

## S-09 [plugin-gap]
- 判定：字段映射基本齐，但建议学期四级兜底与 `SFJHKC` 判 `inPlan` 未实现。
- 证据：`JYXDXNMC`、`SFJHKC`、`CJXNMC` 在 `flows.json` 0 命中；现有映射只到 `courseName/courseCode/credit/...`。宿主已提供 `fallback_value`（`declarative_flow.dart:81`）可组合多来源，故改动只在插件。
- 修复点（plugin，需 `.96`）：建议学期按 `JYXDXNMC+JYXDXQMC` → `CJXNMC+CJXQMC` → `JYXDXNMC`（`expand` 学年）→ `XNMC+JYXDXQMC` 四级兜底（用 `fallback_value` 链），后缀必须 1/2/3；`inPlan` 仅当 `SFJHKC=='是'`。断言：只给 `JYXDXNMC='2024'` 与 `JYXDXQMC='1'` 时 `semesterId='2024-2025-1'`；`SFJHKC='否'` 的课程 `inPlan=false`。

## S-10 [host-gap + plugin-gap]
- 判定：学期反推/枚举算法已在宿主落地，但结果不 emit、且运行时没有循环，多学期批抓无法表达。
- 证据：`academic_terms.dart` 的 `semesterIndexFromCode:75`、`termCodeForIndex:88`、`semesterIdFromParts:99`、`resolveSemesterTerm:147`、`enumerateSemesterTerms:183`，`indexCodes` 缺省 `['3','12','16']`（`:11`），入学年下限 2015；`semester_terms` op 已注册（`declarative_flow.dart:95`）。测试：`test/academic_terms_flow_test.dart` 20/20。
- 修复点 1（host）：同 S-06 修复点 1（缺循环算子）；`semester_terms` 的 `termOptions` 目前只写解释器 `vars`，没有对应 emit——缺的不是 emit 算子（`emit` 存在），而是「对列表逐项执行」的能力。
- 修复点 2（plugin）：`s10SemesterTerms`（`flows.json:6647`）补 `emit` 输出 `termOptions`，供页面显示可选学期；`page` 由菜单页改为课表页（需真网核对，标「需核对」）。断言：枚举 4 学期时 `termOptions` 长度为 4 且每项含 `semesterId/xnm/xqm`。

## S-11 [upgrade]
- 判定：学籍端点与七组字段选择器与基准逐一对应。
- 证据：`syncJwglxtProfile` POST `xsxxxggl/xsgrxxwh_cxXsgrxx.html?gnmkdm=N100801`（`flows.json:19084`）；`parseProfile` 用 `parse_html_records`（`flows.json:19136`）覆盖 `#xh_id|#xh`、`#xm`、`#dwmc|#jg_id`、`#zymc|#zy_id`、`#bjmc|#bj_id`、`#nj|#dqxnd`、`#pycc|#xz`，`allowEmpty: true` + 后续 `filter_list`/`assert` 处理全空。测试：`test/declarative_flow_v2_batch_test.dart` 7/7（含 `xsgrxxwh`/`xh_id` 夹具）。

## S-12 [upgrade]
- 判定：课表 JSON 抓取的表单、`kbList` 优先、字段映射与坏行过滤均具备。
- 证据：`fetchTimetable` POST `kbcx/xskbcx_cxXsKb.html?gnmkdm=N2151`（`flows.json:6667`），`mapCoursesRaw` 以 `items: kbList`、`itemsMissingAsEmpty: true`、`skipNonMapItems: true` 映射 `kcmc/kch/xf/...`（`flows.json:6696`）；`mapSessionsRaw` 后接 5 个 `filter_list`（weekday/start/end/weeks）丢弃坏行（`flows.json:6710` 起）。HTTP 非 2xx 由宿主统一抛 `FLOW_HTTP_STATUS`「步骤 X 返回状态 N」（`declarative_flow.dart:2443-2448`），文案与基准「课表接口返回 HTTP N」不同但语义一致。
- 备注（非 gap）：稳定 id 由 `kch`（课程号）派生（`flows.json:6704`），与基准 `jw-`/`jws-` 前缀不同，跨版本保持一致即可。

## S-13 [plugin-gap]
- 判定：宿主网格解析已具备 `rowspan/colspan` 与表头列映射，但制品里没有任何 flow 解析 `#kbtable`。
- 证据：`kbtable` 在 `flows.json` 0 命中；宿主 `parseHtmlTableGrids`（`table_grid.dart:238`）按 `rowspan/colspan` 展开覆盖格（`_buildGrid:155`、`_clampSpan:149`），`parseTimetableTable`（`generic_tables.dart:647`）按前 5 行定位「星期」表头（`:534`）、缺表头抛 `PARSER_TABLE_INVALID`「表格缺少星期表头」（`:541`）。测试：`test/declarative_table_grid_test.dart` 11/11。
- 修复点（plugin，需 `.96`）：新增课表 HTML 分支 flow：`request` 课表页 `responseType: html` → `parse_timetable_table`（`tableSelector: '#kbtable'`，失败回退 `#kblist` + `parse_timetable_rows`）。断言：合成 `#kbtable` 页（含 rowspan 合并格）产出课程/时段各 N 条；缺表时抛「未找到课表表格（#kbtable），页面结构可能已变化」（可由 `parse_timetable_table` 的 `PARSER_TABLE_INVALID` + 插件自定义文案实现）。

## S-14 [upgrade]
- 判定：同格多课程拆分与列表回退两项通用能力都已具备并被制品接线。
- 证据：`matrixScanTimetable` 带 `cellBlockSelector: '.kbcontent, .kbcontent1'`（`flows.json:9001-9009`）；`matrixListRows` → `matrixListTimetable`（`parse_timetable_rows`，`flows.json:9177`/`:9282`）做列表行归一化。宿主：`parseTimetableTables`（`generic_tables.dart:740`）、`_timetableCellsIn`（`:574`，无子块命中回退整格）、`cellBlockSelector` 校验（`:627`）。测试：`test/generic_table_flow_test.dart` 32/32（`cellBlockSelector` 多课程拆分 `:1215`、flow 透传 `:1262`、列表行归一化 `:1300`、trace 不泄露课程名 `:1338`）、`test/generic_page_scan_test.dart` 10/10。

## S-15 [upgrade]
- 判定：成绩请求的 URL、表单 7 项与 4 个请求头与基准逐字节一致。
- 证据：`fetchGrades`（`flows.json:16654`）POST `cjcx/cjcx_cxXsgrcj.html?doType=query&gnmkdm=N305005`，form `xnm:''`、`xqm:''`、`kcbj:0`、`_search:false`、`nd:1`、`queryModel.showCount:300`、`queryModel.currentPage:1`（另加 `sortName/sortOrder`），headers `User-Agent/Referer/X-Requested-With/Accept`。
- 备注（非 gap）：基准的「302 抛成绩查询被跳转到登录页」在现行传输层不可达——`io_session_network_transport.dart:603-648` 手动跟随 3xx，302 不会作为最终状态返回（见 S-50）。

## S-16 [host-gap + plugin-gap]
- 判定：JSON `items` 优先路径已具备；HTML 表头兜底与 `confirmedEmpty` 语义两端都缺。
- 证据：`mapGradesRaw` 以 `items: items`、`itemsMissingAsEmpty: true` 映射 `kcmc/kch/xf/cj/jd/kcxzmc/kcbj/khfsmc`（`flows.json:16679`），并按 `xnm/xqm` 归学期（`termIndex` 映射 `3/12/16`）；制品对成绩页只做 JSON 解析，**没有** `parse_tables` 分支（`cjcx` 相关 `parse_tables` 0 处）。
- 修复点 1（plugin，需 `.96`）：`syncJwglxtGrades` 在 JSON `items` 为空时追加 `responseType: html` 抓取 + `parse_tables`（表头 课程名称/成绩/学分/绩点/课程代码/课程性质/学期），跳过「合计」行。断言：合成 HTML 成绩表（含「合计」行）解析出 2 条成绩且不含合计。
- 修复点 2（host）：`DeclarativeImportMapper.fromOutputs` 在四类列表全空时直接抛 `IMPORT_EMPTY`「抓取结果没有可写回的标准化记录」（`declarative_import.dart:330-335`），基准要求「items 为空数组时返回 `confirmedEmpty` 而非抛错」。期望行为：输出含 `confirmedEmpty: true` 时返回空 bundle 并带该标记。断言：`outputs={'confirmedEmpty':true,'grades':[]}` 时 `fromOutputs` 不抛错且 `bundle.confirmedEmpty==true`；缺少该键时仍抛 `IMPORT_EMPTY`。

## S-17 [plugin-gap]
- 判定：8 个字段候选全部映射到位，但成绩 id 规则与基准不同。
- 证据：`mapGradesRaw` 已映射 `kcmc→courseName`、`kch→courseCode`、`xf→credit`、`cj→score/scoreText`、`jd→gradePoint`、`kcxzmc→courseType`、`kcbj→nature`、`khfsmc→examType`（`flows.json:16679-16790`）；id 为 `g-{{semesterId}}-{{courseCode}}-{{courseName}}-{{nature}}-{{examType}}-{{scoreText}}`（`flows.json:16704` 起），基准为 `jg-stableId([sem,name])`。
- 修复点（plugin，需 `.96`）：id 改回「学期 + 课程名」两元组语义（`g-{{semesterId}}-{{courseName}}`），否则课程号/成绩变动会让同一条成绩换 id，写回被记成「新增+移除」两条变更。断言：同一课程改分后 `changes` 只有 1 条「更新」而不是 2 条。

## S-18 [plugin-gap]
- 判定：考试模块号备选与双学期回退未实现，只试 `N358105` + 当前学期。
- 证据：`fetchExams` 只用一个 URL（`flows.json:6880`，`kscx_cxXsksxxIndex.html?doType=query&gnmkdm=N358105`），`N105515` 全文只出现在培养方案相关行（`5121`/`12034`/`12042`/`12154`/`12207`/`18387`）；无「先 N358105 再 N105515」「非 currentOnly 再试另一学期」的候选链。
- 修复点（plugin，需 `.96`）：考试改成候选列表（模块号 × 学期），任一成功即停，全失败抛「考试查询失败（$last）」。断言：`N358105` 返回 500、`N105515` 返回 200 时只发 2 次请求且结果非空；两个学期都失败时错误文案含最后一个原因。

## S-19 [plugin-gap]
- 判定：字段映射与时间拆分具备，占位词表与 HTML 兜底缺失。
- 证据：`mapExamsRaw`（`flows.json:6916`）映射课程/时间/地点/座位/类型并拆分 `kssj`；「未放开不可查」「待定」全文 0 命中（`未安排` 仅 1 处且在其它语义）。
- 修复点（plugin，需 `.96`）：对 `kssj/ksrq/cdmc/zwh` 等字段加占位词表（`未放开不可查/未安排/暂无/待定/时间待定/null/-` → 空），并补 `parse_tables` HTML 兜底。断言：`kssj='时间待定'` 时该场考试 `examDate==null` 且不计入「时间已定」视图；`cdmc='-'` 时 `location==null`。

## S-20 [upgrade]
- 判定：四个候选校历接口、字段候选、周数 clamp 与「全失败不写回」全部落地。
- 证据：`syncCalendarTerms` 9 步（`flows.json:16344` `s20CalendarTerms`），四个候选 `index_cxXqlb.html`（无参 / 带 `gnmkdm=N2151`）、`xqlb/xqlb_cxXqlb.html`、`jcxx/xqlb_cxXqlb.html`（`flows.json:16349-16396`），每个候选带 `POST` + 空表单 `xnm/xqm` + 同址 `Referer`，`allowEmpty: true`；宿主 `parseCalendarTermPayload`（`academic_terms.dart:264`）与 `_totalWeeks`（`:310`）实现 `ceil(天数/7).clamp(16,26)`、无结束日取 20；任一步失败继续下一候选由 flow 容错与 `assert` 决定。测试：`test/academic_terms_flow_test.dart` 20/20。
- 备注（非 gap）：`syncCalendarTerms` 目前挂在日历页按钮，不在全量同步组内（见 S-06 修复点 2）。

## S-21 [plugin-gap]
- 判定：日期解析与校历记录已具备，「校历 → 内置 → 推算」三级优先级的合成规则没有实现。
- 证据：宿主 `parseAcademicDate`（`academic_terms.dart:57`）已做「任意 1–2 个非数字字符分隔 + 月日范围校验」；`calendar_terms` op 已注册（`declarative_flow.dart:96`）。但 `builtinTermOf` 式内置校历表不存在，也没有「运行时校历缺失 → 退回内置 → 再退回推算」的组合逻辑（`grep builtinTerm` 0 命中）。按 `docs/PRODUCT_EDITION.md`，学校校历规则不得内置进宿主，故内置表只能由插件提供。
- 修复点（plugin，需 `.96`）：在插件侧声明内置校历常量（学期 id / 开学日 / 周数）并在 `semesters` 输出的 `fallback_value` 链里置于 `calendarTerms` 之后、`date_calc` 推算之前。断言：`calendarTerms` 为空且内置表含当前学期时，输出的 `startDate` 取内置值；内置表也缺失时按「秋 9/1、春 2/23、20 周」推算。

## S-22 [plugin-gap]
- 判定：aexp 的 CAS 换票与路径已在 flow，站点识别（detect）与版本判定没有对应 flow。
- 证据：`aexpCas`（`flows.json:7331`，`service=...sjjx.dean.swust.edu.cn%2Fswust%2F`）、预热 `aexpWarmIndex`/`aexpWarmLeft`（`/aexp/stuIndex.jsp`、`/aexp/stuLeft.jsp`）均存在；但制品 44 个 flow 中没有 `detectAexp*`/`detectMatrix*`，只有 `detectJwglxtSite`。能力边界（aexp 仅 `timetable`）在 `views.json` `sourceSync` 里体现为只发射课程/时段（`syncAexpLight` 步骤 74–78 只 emit `courses/sessions`）。
- 修复点（plugin，需 `.96`）：新增 `detectAexpSite`（访问 `stuIndex.jsp`，证据 `aexp/实践教学/stuIndex`，版本 `AEXP`）并在源卡片显示；断言：合成响应含四段证据时 `aexpSiteVersion=='AEXP'`，含 `login.jsp`/「请输入用户名」时判 `offline/needsLogin`。

## S-23 [host-gap + plugin-gap]
- 判定：当前学期有界分页与预热链已具备；历史学年枚举与「最多 20 页」不满足。
- 证据：`aexpPages`（`flows.json:7492`）`http_pages`：`firstUrl` 不带 `page.pageNum`、`nextUrlTemplate` 带 `page.pageNum={{page}}`、`pageStart:2`、`maxPages:12`、`totalPattern: 共\s*(\d+)\s*页`；预热 `aexpWarmIndex`（`flows.json` 7492 之前）/`aexpWarmLeft` 带 `Referer`。`syncAexpFull` 与 `syncAexpLight` 的步骤逐项相同（各 86 步），无历史学年。
- 修复点 1（host）：同 S-06 修复点 1（缺循环算子），否则「当前学年往前 4 个学年逐个抓」无法表达。
- 修复点 2（plugin，需 `.96`）：`maxPages` 由 12 改 20；`syncAexpFull` 用 `semester_terms`/`date_calc` 生成 4 个学年 × `currYearterm` 并逐学年调用课表 URL。断言：4 个学年时发起 4 次首屏请求，`currYearterm` 分别等于 4 个学年代码；第 2 页起 URL 含 `page.pageNum=2`。

## S-24 [host-gap + plugin-gap]
- 判定：超时/越权/空表守卫都在，但「越权访问」被当成硬失败而不是警告，且 warning 无落地通道。
- 证据：`aexpNoLoginTimeout` 断言页面不含「登录超时」，失败文案「实验教务会话已失效，请重新验证手机号」（`flows.json:7552`）；`aexpNoForbidden` 断言不含「越权访问」，失败文案「实验教务初始化失败（越权访问），请稍后重试」（`flows.json:7565`）；空表词表在 `aexpPages.stopIfContainsAny`（`暂无数据/暂无记录/没有记录`，`flows.json:7492`）。基准要求越权时**记 warning 并保留本地记录**，现行实现会让整个源失败并回滚。
- 修复点 1（host）：`declarative_import.dart` 增加 `warnings` 通道（同 S-07 修复点 2），并在 `_runSourceSyncGroup` 里把「有 warning 无数据」判 partial 而非 failed（`external_plugin_page.dart:1089`）。
- 修复点 2（plugin，需 `.96`）：`aexpNoForbidden` 由 `assert` 改为「emit warning + `writeback:false`」；学期登记仅在确有数据时写入。断言：响应含「越权访问」时 flow 不抛错、输出 `warnings` 含「实验课表访问失败，已保留本地记录」、`writeback==false`。

## S-25 [host-gap]
- 判定：`共 N 页` 与 `maxPages` 已支持，`page.pageNum=N` 末页兜底与「默认 1」未实现。
- 证据：`_HttpPagesStep` 执行段（`declarative_flow.dart:2419-2484`）只用 `totalPattern` 单正则（`readTotal`，`:2425-2435`），`nextUrlTemplate` 缺失时只抓 1 页；解析期键集仅 `totalPattern`（`declarative_flow_parse_part.dart:3836-3850`），没有第二个兜底正则，也没有「末页链接取 N+1」的分支。
- 修复点（host）：`_HttpPagesStep` 增 `totalFallbackPattern`（默认 `page\.pageNum=(\d+)`，命中值 +1 作为总页数）；`totalPattern` 未命中且无 `nextUrlTemplate` 时按 1 页结束。断言：页体只有 `page.pageNum=3` 的「末页」链接时共抓 4 页；两种模式都缺时只抓 1 页且不发第 2 次请求。

## S-26 [upgrade]
- 判定：aexp 表格定位、列别名与「3周星期三7-8节」的时间解析全部具备。
- 证据：`parseAexpRows` 用 `parse_tables` + `tableSelector: table.tablelist` + 列别名 课程名称/项目名称/上课时间/上课地点/指导老师（`flows.json:7572`）；`mapAexpSessionsRaw`（`flows.json:7666`）以 `星期([一二三四五六日天])`、`(\d+)\s*-\s*(\d+)\s*节`、`第?([1-9][0-9]?)\s*周` 三条正则拆出 weekday/startSlot/endSlot/week，`topic` 取项目名。测试：`test/fixtures/aexp_timetable.html` + `test/declarative_import_test.dart` 7/7、`test/lab_place_clean_test.dart` 10/10。

## S-27 [plugin-gap]
- 判定：学期名与开学日取宿主学期元数据，基准要求的「小学学期」名称与「官方校历优先」没有体现。
- 证据：宿主默认学期名模板为「{xnm}-{nextYear}学年{label}学期」，`label` 缺省 `['第一','第二','第三']`（`academic_terms.dart:14`、`:36`）；`CalendarTermRules.termLabels` 可配（`:233`），但 aexp 输出不经过校历解析，学期名直接来自 `activeSemesterName`。
- 修复点（plugin，需 `.96`）：aexp 输出的学期名在 `calendar_terms` 命中时优先取校历名，第三学期在 aexp 语境下显示「小学学期」。断言：`totalWeeks` 与 `startDate` 与校历一致（不被 aexp 推算覆盖）；第三学期 `name` 含「小学学期」。

## S-28 [plugin-gap]
- 判定：matrix 门户与失效判定在 flow，但 detect、能力边界（排除课表）都没对齐——现行 matrix flow 反而在抓课表。
- 证据：`matrixCas`（`flows.json:8817`，`service=...index.cfm%3Fevent%3DstudentPortal%3ADEFAULT_EVENT`）；`matrixNoLogin`/`matrixCasLanding` 两段断言（`:8930` 前后）。`syncMatrixFull` 步骤 40–71 是完整的课表链路（`matrixScanTimetable` `flows.json:9001` → `matrixListTimetable` `:9282` → 合并 courses/sessions），与基准「能力仅 grades/exams，明确排除课表」相反。
- 修复点（plugin，需 `.96`）：`syncMatrixFull` 移除课表链路（步骤 40–71），只保留 `parseMatrixGradesPortal`（`:9493`）/`parseMatrixExamsPortal`；新增 `detectMatrixSite` 识别 `acadmicManager/ColdFusion/教务管理系统/studentPortal/matrix`（版本 `ColdFusion`）。断言：`syncMatrixFull` 输出不含 `courses/sessions`；含 `studentPortal` 的响应判 `matrixSiteVersion=='ColdFusion'`。

## S-29 [plugin-gap]
- 判定：门户扫描与入口发现具备，warning 文案与「无数据补登记学期」缺失。
- 证据：`matrixExtractLinks`（`flows.json:8967`）→ `matrixFetchLinks`（`:8990`，`max: 8`）→ `matrixScanTimetable`；`requireMatrixData` 断言（`flows.json:9851`）失败即整源失败，没有「未从老教务系统中识别出可解析的数据表，可能该账号下本学期暂无数据」这类 warning；入口失败也没有「${label} 读取失败：$e」聚合。
- 修复点（plugin，需 `.96`）：入口失败改为收集 warning 继续；全无数据时输出 `warnings` + `writeback:false`（依赖 S-07 修复点 2 的宿主管道）。断言：8 个入口中第 3 个返回 500 时其余仍被解析，`warnings` 含该入口 label；全表未知时 `writeback==false` 且 `warnings` 含上述文案。

## S-30 [plugin-gap]
- 判定：链接遍历的同源/去重/排除已由宿主覆盖，8 月切分学期推算未在插件侧实现。
- 证据：宿主 `extract_links` op（`declarative_flow.dart:56`、执行 `:2308`）负责 http/https 过滤、`logout`/`javascript` 排除、URL 与 label 去重；制品只声明关键词与 `max:8`（`flows.json:8967` 起）。`syncMatrixFull` 的 `semesterId` 全部直接用 `{{activeSemesterId}}`（如 `flows.json:9630` `mapMatrixGrades`），没有「8 月切分推算」分支。
- 修复点（plugin，需 `.96`）：当前学期为空时用 `date_calc`（`declarative_flow.dart:79`）按 8 月切分推 `semesterId`，并按秋 9/1、春 2/23、20 周补登记学期。断言：无 `activeSemesterId` 且运行日 2026-07 时补登记 `2025-2026-2`、`startDate=2026-02-23`。

## S-31 [upgrade]
- 判定：分类打分项、阈值、优先级与只读前 3 行范围与基准一致（S.md 里的 `generic_parser.dart:13-50` 已失效）。
- 证据：`classifyGenericTable`（`generic_tables.dart:365`），课表 `星期一/周一 +3`、`星期日/周七/周日 +3`（`:382-386`）、`星期 +1`（`:387`）、`节次 +2`；`classifyGenericTables` 批量入口 `:421`。测试：`test/generic_table_flow_test.dart` 32/32（分类、表头拆分、表头落第 4/5 行、跨表去重）。

## S-32 [upgrade]
- 判定：通用课表解析的表头扫描、单元格拆分、周次/地点/教师判定与缺省 `1..1`/`{1}` 均已实现。
- 证据：`parseTimetableTable`（`generic_tables.dart:647`，`headScanRows` 缺省前 5 行 `:516`）、`parseTimetableTables`（`:740`，按 `headerRows` 复核星期表头 `:730`/`:762`）、稳定 id `mx-`（`:119`、`:576`）与 `mxs-`（`:135`）；单元格拆分走 `_timetableCellsIn`（`:574`）与 `cellBlockSelector`（`:627`）。测试：`test/generic_table_flow_test.dart` 32/32、`test/generic_table_sparse_rows_test.dart` 12/12。

## S-33 [upgrade]
- 判定：通用成绩解析的列别名、跳过规则与 `mxg-` 稳定 id 都已具备。
- 证据：`generic_tables.dart:888-911` 定位「成绩/分数」列并跳过空名/空成绩；`generic_page_scan.dart:240` 生成 `mxg-${stableId([semesterId,name])}`。
- 备注（非 gap）：matrix 专用链路 `mapMatrixGrades`（`flows.json:9630`）不写 `id`，由宿主 import 生成 `plugin-grade-…`（`declarative_import.dart:205`），语义同为「学期 + 课程名」，前缀与基准不同。测试：`test/generic_page_scan_test.dart` 10/10。

## S-34 [upgrade]
- 判定：页面扫描器已移植为宿主 `GenericPageScanner` 并有 `scan_generic_page` 算子，四类聚合与 `detectedKinds` 齐备。
- 证据：`GenericPageScanner.scanPage/scanPages/scanDocument`（`generic_page_scan.dart:61`、`:78`、`:125`），`mxe-` id（`:280`）；算子注册 `declarative_flow.dart:93`、执行 `:2063`、解析 `declarative_flow_parse_part.dart:3343-3389`。测试：`test/generic_page_scan_test.dart` 10/10（`tableSelector`+`cellBlockSelector` 透传 `:237`、`fetch_urls` 结果数组跳过 `ok:false` `:340`、trace 不泄露课程名 `:298`）。
- 备注（非 gap）：matrix 链路仍走 `parse_timetable_tables` + `parse_tables` 而不是 `scan_generic_page`，覆盖面等价但未复用同一算子。

## S-35 [upgrade]
- 判定：基准的 adapter 工厂注册在新架构里等价为「插件声明数据源 + 宿主按声明串行」，机制不同、能力等价。
- 证据：三源由 `views.json` 的 `sourceSync` 声明（`pages/auth`、`pages/credit`、`pages/academics`），每条含 `sourceId/action/enabledField/label`（等价 `defaultAccountFor(kind)` 的 id+label+来源）；宿主 `_runSourceSyncGroup`（`external_plugin_page.dart:881`）按启用位与声明顺序串行执行并聚合状态。测试：`test/source_sync_flow_test.dart` 26/26。
- 备注（非 gap）：`registerBuiltinAdapters` 的「幂等注册」语义由插件安装/启用的幂等性承接，宿主不再内置任何校本适配器（符合 `docs/PRODUCT_EDITION.md`）。

## S-36 [host-gap]
- 判定：逐源结果模型齐备（7 种聚合文案在宿主里以另一套措辞实现），但基准的 `SyncProgress`（index/total/overall）模型不存在。
- 证据：宿主结果模型为 `sourceSyncResults`/`sourceSyncDatasetResults`（`external_plugin_page.dart:60-67`、`:983-994`）与 7 种摘要分支（`:1059-1083`）；flow 侧只有 `observe(completed,total,stepId)` 进度回调（`declarative_flow.dart:252`、`:264`），没有 `(index+progress)/total` 的整体进度值，页面也没有「第 X/Y 个数据源」进度条数据。
- 修复点（host）：`external_plugin_page.dart` 在 `_runSourceSyncGroup` 循环里写 `syncOverall`（`(index + entryProgress) / enabled.length`）与 `syncCurrentSource`；`DeclarativeFlowRunner` 的 `observe` 透出到页面。期望行为：同步中 `syncOverall ∈ [0,1]` 单调不减，`syncCurrentSource` 等于当前 `label`。建议断言：3 个数据源的组，第 1 个完成后 `syncOverall≈0.33`；全部完成后 `syncOverall==1` 且 `syncBusy==false`。

## S-37 [upgrade]
- 判定：会话装载与 Cookie 回写已从「仅内存」升级到跨重启持久化，`S.md` 里「D-32 未完成」已不成立。
- 证据：`PluginSessionStore`（`plugin_session_store.dart:223-401`）以设备密钥加密落盘，记录 `maskedIdentifier`（脱敏手机号）、`activatedAt/expiresAt` 与 Cookie 列表（`:99-122`）；`restorePluginSessions`（`app_state_plugin_session_part.dart:450-499`）逐条校验 vault 绑定/指纹/来源/有效期后才恢复，任一不符即清除（`:386-397`）；`HostBroker.activateSession`（`host_broker.dart:247-261`）在 `authState!=signedIn` 时抛「会话状态保存失败，请重新登录」。测试：`test/plugin_session_persistence_test.dart` 9/9（含「停用/卸载/撤回授权/身份变化/切换保险库均拒绝恢复」「持久化失败按失败关闭」）。

## S-38 [host-gap]
- 判定：认证/离线前置与文案分散在 flow 与宿主，但「登录失效」判定只看 HTTP 401/403，真实场景（200 登录页）不会触发 needsLogin。
- 证据：flow 用 `assert` 判会话（`flows.json:6590`/`:6627`），失败抛 `FLOW_ASSERTION_FAILED`（`declarative_flow.dart:1620`），其 message 直接展示（`external_plugin_page.dart:195`）；但 `_isLoginError` 只认 `FLOW_HTTP_STATUS` 且消息含「返回状态 401|403」（`external_plugin_page.dart:1341-1347`），所以 `syncResultNeedsLogin` 恒为 false，页面不会切「需要重新登录」，也不会进入 re-auth 流程。离线判定只认 4 个 `SESSION_TRANSPORT_*` 码（`:1349-1357`），文案为「网络不可用」而非基准的「连不上学校服务器，请检查校园网」。
- 修复点（host）：①`_isLoginError` 增补 `FLOW_ASSERTION_FAILED` + 消息含「登录状态已失效|会话已失效|请重新验证手机号」的分支；②`_isOfflineError` 命中时页面文案统一为「连不上学校服务器，请检查校园网」；③`assert` 步骤支持 `errorKind: needsLogin` 让插件显式声明。期望行为：200 登录页 → `needsLogin==true`、源卡片「需要重新登录」。建议断言：合成传输返回 200 + 含 `login_slogin` 的页面时，结果 `needsLogin==true`、`summary` 不含「同步失败」。

## S-39 [host-gap]
- 判定：事务写回、dryRun 预览、变更计数与失败回滚都已有；但「空结果→partial 保留上次」「warning→partial」「七类文案」三项仍缺。
- 证据：`DeclarativeWritebackTransaction.preview/commit`（`declarative_runner.dart:57-126`）与 `DeclarativePluginRunner`（`:168-266`）实现 dryRun + 文档/会话双 stamp 过期检测 + 用户确认；`DeclarativeImportMapper` 在四类记录全空时抛 `IMPORT_EMPTY`（`declarative_import.dart:330-335`），没有 partial 通道；`FetchBundle.warnings`（`lib/fetch/adapter.dart:21`、`:72`）没有任何声明式入口写入。测试：`test/declarative_page_sync_writeback_test.dart` 9/9、`test/source_sync_flow_test.dart` 26/26（部分成功仍保留已写入数据）。
- 修复点（host）：①`declarative_import.dart` 接受 `warnings:[]` 与 `confirmedEmpty:true`（见 S-07/S-16）；②`external_plugin_page.dart:1059-1083` 在 `warnings` 非空时判 `partial`、`lastError='部分数据未取到，请查看同步详情'`、不更新 `lastSuccessfulSyncAt`；③空 bundle 且未 `confirmedEmpty` 时保留上次结果并给出「本次未取到新数据，已保留上次结果」。断言：输出空 `courses` 且 `confirmedEmpty:false` 时写回被跳过、`syncResultStatus=='partial'`、上次数据仍在。

## S-40 [upgrade]
- 判定：异常透传、写回前回滚与「会话变更即取消写回」均已在事务层实现。
- 证据：`commit` 在会话 stamp 变化时抛 `WRITEBACK_ACCOUNT_CHANGED`「确认前登录账号或会话状态已变化，已取消写回」、文档 stamp 变化时抛 `WRITEBACK_PREVIEW_STALE`（`declarative_runner.dart:239-256`）；`applyDeclarativeImport` 保存失败回滚全部快照字段并抛 `IMPORT_SAVE_FAILED`（`app_state_import_part.dart:8`）；组级异常统一落 `syncResultStatus:'failed'` 并分类 `needsLogin/offline`（`external_plugin_page.dart:1131-1161`）。测试：`test/declarative_page_sync_writeback_test.dart` 9/9、`test/plugin_session_persistence_test.dart` 9/9。

## S-41 [host-gap]
- 判定：串行执行、启用位过滤、空目标、共享会话语义齐备；UA 轮换缺失，且没有独立 `syncAll` 入口（改由页面组动作承担）。
- 证据：`_runSourceSyncGroup`（`external_plugin_page.dart:881-1172`）：只取 `enabledField==true` 的条目（`:895`）、同一 `sourceId+action` 去重（`:896`）、空目标返回「没有启用的数据源」（`:909`）、共享同一 `transport`（`:927`/`:960`）、`finally` 复位 busy（`:1162-1171`）。UA：`flows.json` 里 `ua.desktop` 出现 20 次、`ua.mobile` 8 次，但没有任何轮换池（`uaPool` 0 命中），宿主只有一个固定兜底 UA（`io_session_network_transport.dart:31`、`:557`）。
- 修复点（host）：组同步开始时按轮询推进 UA（等价 `CasConfig.rollUserAgents()`）：在 `external_plugin_page.dart` 组入口写 `ua.desktop`/`ua.mobile` 两个 storage 键（值来自宿主内置 UA 池），插件继续只从 storage 读。期望行为：连续两次同步使用的 UA 不同，且同一批内所有请求 UA 一致。建议断言：两次 `_runSourceSyncGroup` 后 `ua.desktop` 发生轮换；批量内 4 个请求的 `User-Agent` 全部相同。

## S-42 [host-gap]
- 判定：底部 sheet 的骨架（72% 高度、safe area、可滚动、拖拽条）已存在，标题/副标题/内边距与基准不同。
- 证据：`_showSyncDetailsSheet`（`external_plugin_page.dart:1514-1590`）：`isScrollControlled/useSafeArea/showDragHandle`（`:1518-1521`）、`height*0.72`（`:1523`）、`SafeArea(top:false)` + `SingleChildScrollView`（`:1527-1529`）；标题为「同步详情」（`:1536`）、副标题「本次各数据集的实际结果」（`:1542`）、内边距 `horizontal:20, vertical:16`（`:1530`）。基准要求标题「同步变更」、副标题「本次同步读取 N 条记录，发现 M 项变化。」、内边距 20/0/20/24。
- 修复点（host）：`_showSyncDetailsSheet` 增参 `records`/`changes` 计数并改用基准标题与副标题；内边距拆成 `EdgeInsets.fromLTRB(20,0,20,24)`。断言：`records=12, changes=3` 时副标题原文为「本次同步读取 12 条记录，发现 3 项变化。」；sheet 标题为「同步变更」。

## S-43 [host-gap]
- 判定：源 label + 状态 + 摘要已在 sheet 内，warning 分区、无变更文案与失败图标缺失。
- 证据：`_showSyncDetailsSheet` 逐项渲染 label/status/summary（`external_plugin_page.dart:1544-1581`），`tone` 只影响文字颜色（`:1563-1567`），无图标、无 warning 分组；「课表、成绩和考试无变化」「：」前文本警示色在全库 0 命中。
- 修复点（host）：同 S-39 的 warning 通道落地后，在 sheet 内加 warning 分区（取「：」前文本作标题、警示色）；无变更且无 warning 时首行「课表、成绩和考试无变化」；失败源换 `ListTile` + 错误图标 + `message ?? '同步失败'`。断言：仅 warning 无变更时 sheet 首行是「课表、成绩和考试无变化」且下一行是 warning 标题；失败源渲染 `Icons.error_outline`。

## S-44 [host-gap]
- 判定：变更数据模型已具备（`SyncSnapshot`），但没有任何 UI 消费它，`新增/移除/更新` 与前后值样式全缺。
- 证据：`SyncSnapshot.capture`（`lib/sync/sync_changes.dart:15`）与 `changesTo`（`:104`）已能产出 `(category, title, before, after)`；全库只有该文件自身引用 `SyncSnapshot`/`SyncChange`（`changesTo` 1 处、`SyncSnapshot` 3 处、`SyncChange` 3 处，均在 `sync_changes.dart`），`change.before` 0 命中 → **当前是死代码**。测试：`test/sync_changes_test.dart` 6/6（模型层已验）。
- 修复点（host）：在 `_showSyncDetailsSheet` 里接 `SyncSnapshot`：`before==null`→「新增」、`after==null`→「移除」、否则「更新」；标题 `'$label${category} · $title'`；旧值行「原来  old」次级色、新值行「现在  current」accent 色。期望行为：一次改分只产生 1 条「更新」并显示前后值。建议断言：`before='85'`、`after='90'` 时渲染文本含「现在 90」「原来 85」且标签为「更新」。

## S-45 [upgrade]
- 判定：Cookie 模型的 domain/path/hostOnly/secure/expires/matches/isExpired 语义与基准一致（`httpOnly` 有意不保留：Cookie 不离开宿主）。
- 证据：`_HostCookie`（`io_session_network_transport.dart:280-310`）：`isExpiredAt`（`:297`）、`matches` 按 `hostOnly` 精确 / 域后缀（`:302-306`）、path 前缀（`:307-308`）、`secure` 仅 https（`:300`）；持久化镜像 `PersistedSessionCookie`（`plugin_session_store.dart:23-97`）逐字段 `toJson/fromJson` 并对 name/domain/path/长度/CRLF 做校验。测试：`test/io_session_network_transport_test.dart` 4/4、`test/plugin_session_persistence_test.dart` 9/9。

## S-46 [upgrade]
- 判定：`CookieJar` 的全部语义都已实现，含 Set-Cookie 解析、过期丢弃、path 长度降序与坏条目跳过。
- 证据：`_HostCookieJar`（`io_session_network_transport.dart:312-378`）：键 `'${name}|${domain}|${path}'`（`:314`）、put 丢弃过期（`:366-370`）、`store` 解析 `Domain/Path/Expires/Max-Age/Secure` 且默认 path 取目录（`:324-353`）、`headerFor` 按 path 长度降序拼 `name=value; `（`:373-378`）。测试：`test/io_session_network_transport_test.dart` 4/4。

## S-47 [host-gap]
- 判定：功能上够用（flow 用 `assert`+`extract` 达成同样效果），但基准那组 API 形状（`isOk`/`header()`/`json`/带 statusCode+url 的异常）没有对应物，逐项对齐需要一个契约改动——存疑，按口径记 host-gap。
- 证据：`TransportResponse` 只有 `status/body/bodyBytes/headers/finalUri`（`host_broker.dart:47-64`），没有 `isOk`（200–399）、没有小写查表 `header()`、没有 `json` 容错解析；异常类型 `PluginFailure` 只有 `code/message`（`lib/plugins/contracts/plugin_manifest.dart`），不携带 `statusCode/url`。
- 修复点（host，需核对是否纳入本轮）：`TransportResponse` 增 `bool get isOk => status>=200 && status<400`、`String? header(String name)`（小写查表）、`Object? get json`（解析失败返回 null，不抛）；`request` 步骤失败时把 `statusCode`/`finalUri` 带进 `PluginFailure` 的诊断字段（不新增权限面）。断言：`status=302` 时 `isOk==true`；`body='{'` 时 `json==null` 且不抛；`header('Content-Type')` 与 `header('content-type')` 结果相同。

## S-48 [upgrade]
- 判定：25s 超时、30s 空闲、桌面兜底 UA、`autoUncompress`、`findProxy=DIRECT`、自签证书例外策略全部落地且已接线。
- 证据：常量 `kHostHttpRequestTimeout`/`kHostHttpIdleTimeout`/`kHostHttpDefaultUserAgent`（`io_session_network_transport.dart:22`/`:25`/`:31`）与 `_configureClient`（`:479-486`）设置 `connectionTimeout`/`idleTimeout`/`autoUncompress`/`findProxy`；`HostTlsExceptionPolicy`（`:81` 起）+ `AppState.refreshPluginTransportPolicy`（`app_state_plugin_session_part.dart:67`）。测试：`test/io_session_transport_defaults_test.dart` 12/12、`test/plugin_tls_exception_consent_test.dart`。
- 备注（非 gap）：S.md 记的「UI 无授权入口」仍成立，但那是 S-48 明确之外的入口问题，且不改变传输层默认值。

## S-49 [upgrade]
- 判定：默认头、8 跳上限、303 改 GET、逐跳吸收 Set-Cookie、UTF-8 urlencoded 表单全部与基准一致。
- 证据：`kHostHttpMaxRedirects = 8`（`:16`）、`kHostHttpDefaultAccept = 'text/html,application/json,*/*'`（`:19`）、默认 UA/`Accept-Encoding: gzip, deflate`（`:557-561`）、Cookie 注入（`:565-568`）、表单编码（`:576-587`）、逐跳 `Set-Cookie`（`:594-600`）、303/`strict` 语义（`:637-645`）、跨源剥离 `Authorization/Referer/Origin/X-CSRF*`（`:627-636`）。测试：`test/io_session_redirect_policy_test.dart` 8/8、`test/io_session_transport_defaults_test.dart` 12/12。

## S-50 [host-gap]
- 判定：PDF 走 `base64` + `pdf_text` 可行，但上限 2 MiB（基准 5..24 MB）、无 `contentLength` 预检、传输层无法「不自动重定向」。
- 证据：`maxResponseBytes = 2 * 1024 * 1024`（`io_session_network_transport.dart:384`，超限抛 `SESSION_RESPONSE_TOO_LARGE` `:653-654`）；`request` 只有 `redirectMethodPolicy: browser|strict`（`declarative_flow_parse_part.dart:177-184`），两种都跟随重定向（`:603-648`），没有 `followRedirects:false`；`pdf_text` 侧另有 `kPluginBinaryPayloadLimitBytes`（`pdf_text.dart:18`、`:21`）。测试：`test/pdf_text_runtime_test.dart` 12/12、`test/plan_pdf_flow_recipe_test.dart` 2/2。
- 修复点（host）：①`IoSessionNetworkTransport` 允许按请求覆盖上限（新增 `interface`/`requestOptions.maxBytes`，PDF 场景放到 24 MiB，仍受 2 MiB 文本默认值约束）；②`request` 步骤增 `maxBytes` 与 `followRedirects:false`，非 2xx 抛带状态码的错误；③`response.headers['content-length']` 早于读取时预检。断言：`content-length: 6 MiB` 且上限 24 MiB 时开始下载；上限 2 MiB 时不发正文读取就抛 `SESSION_RESPONSE_TOO_LARGE`；`followRedirects:false` 时 302 作为最终状态返回。

## S-51 [upgrade]
- 判定：charset 探测/GBK 解码/响应头小写合并与白名单都已实现（`close` 的差异是设计使然：每响应独立对象）。
- 证据：`lib/plugins/runtime/http_charset.dart` 的 `charsetFromContentType`/`charsetFromHtmlMeta`/`decodeHttpBody`；响应头小写 + 逗号合并 + 白名单（`io_session_network_transport.dart:441-453`、`:655-661`）。测试：`test/http_charset_test.dart` 18/18、`test/io_session_response_header_allowlist_test.dart` 3/3。

## S-52 [host-gap]
- 判定：base64 规范化与前导 0 归一已实现，`fromHex` 输入形态与「空指数默认 10001」缺失。
- 证据：`RsaPublicKeySpec.fromBase64`（`flow_crypto.dart:19-49`）去空白、`-_`→`+/`、补 `=`（`:21-28`）、去前导 0（`:32-38`）、长度校验（`:42`）；hex 只有**输出**（`_encodeBytes` `:96-98`），没有 hex 输入；空指数未处理（`exp.isEmpty` 直接报错 `:42`）。
- 修复点（host）：`flow_crypto.dart` 增 `RsaPublicKeySpec.fromHex` 与 `modulusHex`/`exponentHex` 解析分支（`crypto` 步骤按前缀 `0x`/纯 hex 自动判型），空指数回退 `0x010001`。断言：`modulusHex` 奇数位补 0 后与等值 base64 解析出同一 modulus；指数为空时 `e==65537`。

## S-53 [upgrade]
- 判定：RSA PKCS#1 v1.5 加密（`0x00 0x02 PS(非零) 0x00 M`）完整实现。
- 证据：`RsaPublicKeySpec.encryptPkcs1v15`（`flow_crypto.dart:54-83`）：长度校验 `mLen > k-11` 抛错（`:57-59`）、PS 全非零（`:65-71`）、`0x00` 分隔（`:72`）、`modPow` 后按 k 字节大端输出（`:74-82`）。测试：`test/pdf_text_runtime_test.dart` 与 `test/declarative_flow_v2_batch_test.dart` 覆盖 `crypto` 步骤路径（7/7）。

## S-54 [upgrade]
- 判定：金智密码兼容（64 位随机前缀拼接 + 可选 AES-128-CBC）已由宿主原语 + 插件步骤组合实现。
- 证据：`recoverSessionCaptcha` flow（`flows.json:15271`，61 步）内含 `pwdDefaultEncryptSalt` 提取与 `random_string(length:64)` 前缀分支；宿主原语 `flowRsaEncrypt`（`flow_crypto.dart:102`）与 `flowAes128CbcEncrypt`（`:118-142`，key/iv 必须 16 字节）。测试：`test/declarative_flow_v2_batch_test.dart` 7/7（含 `crypto` 步骤批量路径）。
- 备注（非 gap）：`buildPlain` 的导出函数形态不再需要——组合等价物是「`random_string(64)` + `set` 拼接」。

## S-55 [upgrade]
- 判定：表单打开方式、初值、默认范围、保存参数表与关闭行为全部与基准一致。
- 证据：`showSessionEditSheet` 透明 + `isScrollControlled` + `useSafeArea`（`lib/ui/session_edit_sheet.dart:27-33`）；初值取当前时段 weekday/start/end/location（`:47-52`）；默认「只调这一次」、不重复、重复到第 20 周（`:53-55`）；保存先确认再调 `adjustSession`，`repeatThroughWeek` 仅在重复模式传、`location` 空串转 null（`:66-85`）。测试：`test/session_adjust_test.dart` 9/9。

## S-56 [upgrade]
- 判定：影响周计算、逐周列表、冲突检测与两个按钮与基准一致。
- 证据：`_confirmImpact`（`session_edit_sheet.dart:87-161`）：按 `slotKey`（有 `adjustedFrom` 时取其 source）找原时段记录（`:92-99`）；三档影响范围（`:100-111`）；逐周「第 N 周 · M/D 周X」（`:138-139`、`_formatDate:163`）；冲突检测排除自身（`:116-124`）；文案「将调整 N 周，目标节次为第 X–Y 节。」（`:136`）、「发现课程冲突：A、B」（`:142`）；按钮「返回修改」「确认保存」（`:151`/`:155`）。测试：`test/session_adjust_test.dart` 9/9。

## S-57 [upgrade]
- 判定：历史弹窗、条目格式、恢复确认与恢复后关闭均与基准一致；唯一差异是基准 `'周${_dayNames[...]}'` 会渲染「周周二」，本仓库已修成「周二」，与本行目标一致。
- 证据：无可恢复记录 SnackBar（`session_edit_sheet.dart:170-173`）；标题「调课修改历史」（`:178`）；条目 `yyyy/M/d HH:mm`（`_formatHistory:232-233`）与顿号连接的旧调整（`:188-193`）；确认「恢复这次修改前的调课？」+「当前调课将被替换，已有课程提醒和系统日历导出会同步更新。」（`:213-214`）；「取消」「恢复」（`:218`/`:222`）；恢复成功即 `pop`（`:228-229`）。测试：`test/session_adjust_test.dart` 9/9（含「重复修改调课后可查看并恢复上一版」）。

## S-58 [host-gap]
- 判定：标题/右上入口/副标题/三 pill/重复周下拉都在，但标题字号是 18px（SheetTitle 统一规格）而不是基准的 17px。
- 证据：`SheetTitle(text: '调课', ...)`（`session_edit_sheet.dart:261-268`），注释明写「弹窗标题统一 18px」（`:260`）；副标题「课程名 · 第 N 周 周X HH:mm-HH:mm」（`:270-271`）；三 pill 文案与副文案逐字一致（`:286-319`）；重复周下拉「重复到第几周」/「第 i 周」且范围 当前周..总周数（`:324-339`）。
- 修复点（host，一行）：`SheetTitle` 增可选 `fontSize` 并在调课表单传 17。期望行为：仅调课表单标题为 17px，其它弹窗保持 18px。建议断言：读该 `Text` 的 `style.fontSize == 17`。备注：若团队决定以 18px 统一规格为准，则应改基准而不是改代码——需与主线确认后二选一。

## S-59 [upgrade]
- 判定：7 个星期 chip、起止下拉联动、「至」、新时间段、地点 hint 与保存防重复提交全部一致。
- 证据：`_dayNames` 7 项 chip（`session_edit_sheet.dart:350-357`）；起止下拉（`:363-393`），起始变更后自动抬高结束（`:370-373`）；中间「至」（`:376-382`）；下方新时间段文本（`:395-401`）；地点 hint「留空表示不变」（`:411`）；保存按钮 `_saving ? '保存中…' : '保存'` 且 `onPressed: _saving ? null : _save`（`:441-446`）。测试：`test/session_adjust_test.dart` 9/9。

## S-60 [upgrade]
- 判定：下拉项范围 `minValue..slotCount` 与文案「第 i 节  开始时间」（两个空格）逐字一致。
- 证据：`_SlotDropdown`（`session_edit_sheet.dart:529-574`）：循环 `for (var i = minValue; i <= count; i++)`（`:559`）与文案模板 `'第 $i 节  ${schedule.slotAt(i).start}'`（`:563`，源码里就是两个空格）；结束下拉以 `minValue: _startSlot` 传入（`:388`）。测试：`test/session_adjust_test.dart` 9/9。

## 2. 统计

| 判定 | 条数 | 条目 |
| --- | --- | --- |
| `upgrade` | 29 | S-01/03/04/05/11/12/14/15/20/26/31/32/33/34/35/37/40/45/46/48/49/51/53/54/55/56/57/59/60 |
| `host-gap` | 12 | S-25/36/38/39/41/42/43/44/47/50/52/58 |
| `plugin-gap` | 13 | S-02/08/09/13/17/18/19/21/22/27/28/29/30 |
| `host-gap + plugin-gap` | 6 | S-06/07/10/16/23/24 |
| 合计 | 60 | — |

按「离线可验证性」再切一刀：

- 完全离线可验（合成传输/HTML 夹具即可覆盖）：**S-11/12/13/14/15/16/17/18/19/25/26/31/32/33/34/36/37/38/39/40/41/42/43/44/45/46/47/48/49/50/51/52/53/54/55/56/57/58/59/60** 共 39 条。
- 离线可验但需真网样本才能判定「是否命中真实页面结构」：S-03/04/06/07/10/20/21/23/24/27/29/30 共 12 条（算法与状态机离线可验，真实 `select#xnm/xqm`、真实表格结构、真实学期名需真网核对）。
- 仅真网可验、本轮不纳入通过条件（与上一条部分重叠，S-38 两栏都算）：S-01/02/05/08/09/22/28/35/38 共 10 条中的「真实站点可达性/真实 Server 头/真实入口列表/真实登录失效页」部分——这些行的算法与声明可离线复核，但**真实站点行为本身离线不可验**，已在各行注明「需真网核对」。

## 3. 最值得先修的 5 个 host-gap（按影响行数排序）

1. **统一 warning / confirmedEmpty 写回通道**（`lib/plugins/runtime/declarative_import.dart` 的 `fromOutputs`，:104-291、`:330-335`）——一处改动解开 5 行：S-06（五类 warning）、S-07（`pdfPlanIssue` 文案）、S-16（`confirmedEmpty`）、S-24（越权访问降级为警告）、S-39（partial 判定与「已保留上次结果」）。现在四类列表全空即抛 `IMPORT_EMPTY`，插件无论抓到「合法空」还是「部分失败」都只能整源失败。
2. **同步变更 sheet 三行**（`lib/ui/external_plugin_page.dart` 的 `_showSyncDetailsSheet`，:1514-1590）——同一次改动闭合 S-42（标题/副标题/内边距）、S-43（warning 分区与无变更文案）、S-44（新增/移除/更新 + 原来/现在）。数据层 `SyncSnapshot`（`lib/sync/sync_changes.dart:15`、`:104`）已存在且有 6 条测试，但**当前是全库无消费者的死代码**。
3. **声明式运行时缺循环算子**（`lib/plugins/runtime/declarative_flow.dart:38-98` 的 `kFlowOperationsV2`）——一处新增解开 3 行：S-06（全历史课表）、S-10（多学期批抓）、S-23（aexp 4 个学年），并让 S-18（考试双学期回退）与 S-30（matrix 多入口跨学期）从「拼静态步骤」变成可维护写法。现在插件只能把每个学期手抄成一串固定步骤。
4. **登录失效判定只看 401/403**（`lib/ui/external_plugin_page.dart` 的 `_isLoginError`，:1341-1347）——影响 S-38 与 S-06 的「需要重新登录」分支。真实教务失效是 **200 + 登录页**（flow 用 `assert` 抛 `FLOW_ASSERTION_FAILED`），当前不会置 `needsLogin`，页面停在「同步失败」，用户拿不到「去重新登录」的入口。
5. **`http_pages` 缺末页兜底 + 页数上限不可配**（`lib/plugins/runtime/declarative_flow.dart:2419-2484`、解析期 `:3836-3850`）——影响 S-25；与 S-50 的 `maxResponseBytes=2 MiB`（`io_session_network_transport.dart:384`）一并修，因为 aexp 12 页与 PDF 24 MiB 都卡在同一组「宿主写死的量级」上。

其余 gap 的影响面：S-47（TransportResponse 便捷成员，1 行、需先定契约）、S-52（`fromHex`，1 行）、S-58（标题 17px，1 行且需与主线确认以代码还是基准为准）、S-41（UA 轮换，1 行）。

## 4. 实际跑过的测试（真实输出）

命令形式：`flutter test --no-pub <文件>`（Flutter 3.44.9）。全部 24 个与本模块相关的文件**逐个单独跑过**，最后一行如下：

```
test/academic_terms_flow_test.dart                    00:00 +20: All tests passed!
test/declarative_table_grid_test.dart                 00:00 +11: All tests passed!
test/generic_table_flow_test.dart                     00:00 +32: All tests passed!
test/generic_page_scan_test.dart                      00:00 +10: All tests passed!
test/generic_table_sparse_rows_test.dart              00:00 +12: All tests passed!
test/http_charset_test.dart                           00:00 +18: All tests passed!
test/io_session_network_transport_test.dart           00:00  +4: All tests passed!
test/io_session_redirect_policy_test.dart             00:00  +8: All tests passed!
test/io_session_response_header_allowlist_test.dart   00:00  +3: All tests passed!
test/io_session_transport_defaults_test.dart          00:00 +12: All tests passed!
test/pdf_text_runtime_test.dart                       00:00 +12: All tests passed!
test/plugin_session_persistence_test.dart             00:01  +9: All tests passed!
test/sync_changes_test.dart                           00:00  +6: All tests passed!
test/session_adjust_test.dart                         00:00  +9: All tests passed!
test/source_sync_flow_test.dart                       00:02 +26: All tests passed!
test/external_plugin_source_sync_flow_test.dart       00:00  +4: All tests passed!
test/source_isolated_plan_sync_test.dart              00:01  +9: All tests passed!
test/declarative_page_sync_writeback_test.dart        00:01  +9: All tests passed!
test/plan_pdf_flow_recipe_test.dart                   00:00  +2: All tests passed!
test/timetable_grid_test.dart                         00:00  +2: All tests passed!
test/declarative_table_index_test.dart                00:00  +8: All tests passed!
test/declarative_flow_v2_batch_test.dart              00:00  +7: All tests passed!
test/declarative_import_test.dart                     00:00  +7: All tests passed!
test/lab_place_clean_test.dart                        00:00 +10: All tests passed!
```

合计 **250** 条断言全绿，0 失败。另做过两次合并批跑（14 文件 `+166`、7 文件 `+60`），同样 `All tests passed!`。

未跑：`flutter analyze`（本轮结论全部基于 grep/read + 上述测试；`lib/` 未改动，分析结果不改变判定）。

## 5. 与 `S.md` 的差异摘要（供更新矩阵时替换状态列）

- 可整行改为「已具备」：S-01/03/04/05/11/12/14/15/20/26/31/32/33/34/35/37/40/45/46/48/49/51/53/54/55/56/57/59/60（29 条）。
- 证据行号需要换：全部 60 条的「证据」列（旧路径已不存在）。
- 需要新版本 `.96` 的：S-02/06/07/08/09/10/13/16/17/18/19/21/22/23/24/27/28/29/30（19 条，全部是插件侧改动）。
- 需要宿主改动的：S-06/07/10/16/23/24/25/36/38/39/41/42/43/44/47/50/52/58（18 条，其中 S-58 待与主线确认改代码还是改基准）。

