# 模块 C 证据复核（学分与培养方案，55 条）

复核日期：2026-12-29。只读审计，未改 `lib/`、`third_party/`、`docs/`、`test/`。

## 阅读方式与前提交代

- 矩阵里 C 模块的证据路径（`lib/ui/credit_page.dart`、`lib/ui/credit_model.dart`、`lib/ui/plan_page.dart`、
  `lib/school/degree_courses.dart`、`lib/school/school.dart`、`lib/school/swust_school.dart`、
  `lib/fetch/plan_pdf.dart`、`lib/fetch/plan_links.dart`）在当前工作树中**均已不存在**（`Test-Path` 全部为假）。
  现行实现分三处：宿主通用算子 `lib/plugins/runtime/{credit,degree,calendar}_metrics.dart` 与
  `declarative_flow_helpers.dart`，渲染器 `lib/plugins/runtime/declarative_page.dart`、
  `declarative_views_v2.dart`，插件制品 0.1.95 的 `views.json` / `flows.json`。
- 基准侧用 `git show v5.1.1:<file>` 导出到 `.tmp/baseline/` 逐条对照（基准源码未入库）。
- 下文 `views.json:<行>`、`flows.json:<行>` 均指
  `third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2/0.1.95/` 下同名文件。
- 统计：**upgrade 37 / host-gap 12 / plugin-gap 10**（其中 4 条为 `host-gap + plugin-gap` 双缺口，两侧各计一次，条目总数 55）。

## 实跑测试

```
flutter test --no-pub test/credit_exam_metrics_test.dart test/requirement_match_op_test.dart \
  test/degree_metrics_test.dart test/calendar_ops_test.dart test/calendar_sync_test.dart \
  test/calendar_write_op_test.dart test/declarative_calendar_mark_labels_test.dart \
  test/plan_link_discovery_flow_test.dart test/plan_pdf_flow_recipe_test.dart \
  test/school_profile_registry_test.dart test/school_profile_plugin_lifecycle_test.dart \
  test/source_isolated_plan_sync_test.dart test/plugin_data_snapshot_test.dart \
  test/declarative_grouped_collection_test.dart test/declarative_segment_bar_test.dart \
  test/declarative_grouped_collection_controls_test.dart
```

真实输出末几行：

```
00:05 +83: .../test/declarative_grouped_collection_controls_test.dart: showControls:false 隐藏两层过滤、保留组头合计与初始展开
00:05 +84: .../test/declarative_grouped_collection_controls_test.dart: showControls:false 且无任何分组时保留空态文案
00:05 +85: .../test/declarative_grouped_collection_controls_test.dart: 320dp 窄屏下超长组名省略而不溢出
00:05 +86: .../test/declarative_grouped_collection_controls_test.dart: showControls:false 一律按 defaultDimension 分组，忽略残留维度切换与筛选
00:05 +87: .../test/declarative_grouped_collection_controls_test.dart: 维度分段、筛选 chips 与组头暴露可访问语义状态
00:05 +88: All tests passed!
[stderr]
Flutter assets will be downloaded from https://storage.flutter-io.cn. Make sure you trust this source!
```

## C-01 [upgrade]
- 判定：三个一级维度（按性质/按状态/按学期）与分段切换均已实现，`segmented` 由渲染器统一渲染，选中项 primary 底 + onPrimary 字。
- 证据：`views.json:5153-5186`（`dimensions` 三项 label：「按性质」「按状态」「按学期」）；`lib/plugins/runtime/declarative_page.dart:1142-1185`（分段渲染 + 选中样式）；测试 `test/declarative_grouped_collection_test.dart`「v2 groupedCollection 切换维度、清空筛选、折叠分组与计数」（本轮 88 条全绿之一）。

## C-02 [host-gap]
- 判定：标题「学分修读进度」19px 已具备；**内容限宽 760 完全没有实现**——0.1.95 页面 spec 只有 `listPadding`，渲染器无页面级宽度约束。
- 证据：`views.json:4485`（页面 title）、`views.json:5372`（`titleSize:19`）、`:5373-5378`（`listPadding{16,8,16,24}`）；`declarative_page.dart` 全文 grep `760|ContentClamp|maxWidth: 7` 无命中；节点级 `maxWidth` 只存在于 `declarative_views_v2.dart:2546-2563`（select 节点）。基准：`git show v5.1.1:lib/ui/credit_page.dart:87` 的 `ContentClamp(maxWidth: 760, child: _buildBody(state))`（空态不受限宽）。
- 修复点：`declarative_page.dart` 承载 `listPadding` 的滚动容器上层加页面级 `contentMaxWidth`（`declarative_views_v2.dart` 页面 spec 解析处新增可选数值键；渲染时 `Center(child: ConstrainedBox(maxWidth: …))`）。期望：有数据时内容最宽 760、空态不限宽。建议断言：320/360/768/1024dp × 有/无 `hasPlan` 四组下内容 RenderBox 宽度 == `min(可用宽, 760)`，空态组 == 可用宽。

## C-03 [upgrade]
- 判定：空态三件套齐备且原文逐字一致（图标 → `Icons.school_outlined`、标题「还没有培养方案数据」、说明两行含 `\n`）。
- 证据：`views.json:4531-4549`（`icon name='school' size=40`、`:4539` 标题、`:4546` 说明）；`declarative_page.dart:4995`（`'school' => Icons.school_outlined`）。基准：`git show v5.1.1:lib/ui/credit_page.dart:98-110`。残差：图标 40 vs 基准 44；间距 gap 12 + padding 16/64/32 vs 基准 `all(32)` + 16/8。

## C-04 [upgrade]
- 判定：区块顺序与基准一致——过期提示条 → 总览卡 → 通识选修卡 → 教务要求卡 → 维度分段 → 二级筛选 → 分组列表 → 空筛选提示（后三者由 `groupedCollection` 内部按序产出，间距 9/18 与基准同值）。
- 证据：`views.json:4505-4530`（根 column 子节点顺序）+ `:4568`（`creditStaleVisible`）+ `:5151`（`creditGroups`）；`declarative_page.dart:1390-1418`（segmented → chips → 分组/空态）。基准：`git show v5.1.1:lib/ui/credit_page.dart:142-202`。残差：要求卡前间距 12 vs 基准 10。

## C-05 [upgrade]
- 判定：分段切换 `AnimatedContainer(160ms)`；切维度同时清空二级筛选（回到「全部」）。
- 证据：`declarative_page.dart:1151-1180`（`onTap` 里 `_groupedDimensions[key]=i; _groupedFilters[key]=null;`，`:1159` `duration: 160ms`；选中 `scheme.primary`/`onPrimary` 在 `:1163-1177`）。测试 `test/declarative_grouped_collection_test.dart`（实跑通过）。

## C-06 [upgrade]
- 判定：二级筛选仅分组数 >1 时出现，首项「全部」，其余「组名 · 数量」，横向滚动。
- 证据：`declarative_page.dart:1395`（`allKeys.length > 1`）、`:1397-1407`（横向 `SingleChildScrollView`；`:1402` `chip(node.filterAllLabel, null)`；`:1404` `chip('$group · ${allGroups[group]!.length}', group)`）。测试 `test/declarative_grouped_collection_controls_test.dart`「默认 true 时维度分段与二级 chips 逐项不变」（实跑通过）。

## C-07 [upgrade]
- 判定：性质按 `[必修,限选,任选,其他]`、状态按 `[已修,在修,未修]`、学期无 `order` 时字典序升序，「未安排」因 CJK 码位大于数字自然垫底（与基准显式置尾等价）。
- 证据：`views.json:5157-5162`（性质 order）、`:5172-5176`（状态 order）；`declarative_page.dart:1100-1112`（`rank()` + 兜底 `a.compareTo(b)`）；分组键 `lib/plugins/runtime/plugin_data_snapshot.dart:317-323`、`:303-316`。基准：`git show v5.1.1:lib/ui/credit_page.dart:217-250`。

## C-08 [plugin-gap]
- 判定：文案原句、>30 门阈值、三源 `sourceSync.fullSync`、根 column 首位都在；**缺提示条内的「同步」按钮/忙碌态/结果提示，且全量同步链路无 captcha 步骤**（0.1.95 全 flows 仅登录流程 1 处 `captcha`）。
- 证据：`views.json:4591`（提示原文）、`:4568-4600`（`panel tone=warning radius=12`，行内仅 icon + text）；`flows.json:2313-2372`（`creditStaleCount` = `semesterGroup=='未安排' && inPlan==true`；`creditStaleVisible` 0..30 全 false、`default:true`）；`captcha` op 仅 `flows.json:15536-15542`（CAS 登录）。基准：`git show v5.1.1:lib/ui/credit_page.dart:1094-1168`。宿主 captcha 能力已具备（`declarative_flow.dart:559-575`、`declarative_flow_parse_part.dart:692-698`），本条不需改宿主。
- 修复点：`views.json:4588-4598` 行内加 `{type:'button', label:'同步', tone:'warning', action:'<新全量同步 action>', loadingField:'syncBusy'}`；`flows.json` 新增该 action（按 `sourceSync.fullSync` 逐源请求，会话失效插 `{op:'captcha', image:…, hint:…}`，结束 `saveStatusAs` 供提示）。期望：点击即全量同步、需验证码弹图、完成出结果、执行中转圈。建议断言：首个 request 返回 401 → captcha op 被执行且 `syncBusy` true→false；`creditStaleCount=31` 出现按钮、`=30` 整条不渲染。

## C-09 [upgrade]
- 判定：筛选空态文案原句渲染。
- 证据：`views.json:5197`（`emptyText`）；`declarative_page.dart:1411-1415`（`shownRows.isEmpty` → 居中 `node.emptyText`）。测试 `test/declarative_grouped_collection_controls_test.dart`「showControls:false 且无任何分组时保留空态文案」（实跑通过）。

## C-10 [upgrade]
- 判定：标题/说明原句、`requiredCredit>0` 门控、三态互斥、数值右端对齐在 0.1.95 全部成立——0.1.95 行用 `flex:[1,0,0,0]`，`.50` 设备上「数值掉到下一行」的形态在产物里已不存在。
- 证据：`views.json:5040`（标题）、`:5053`（说明）、`:5017`（`planRequirementActiveCount != 0`）、`:5086-5135`（三分支 `status48`）、`:5137-5142`（`flex:[1,0,0,0]`）；`progressLabel` 生成 `flows.json:2888-2892`（固定 1 位）；三态判定 `plugin_data_snapshot.dart:140-144`。基准：`git show v5.1.1:lib/ui/credit_page.dart:262-335`。残差：图标 `menu_book` vs 基准 `rule_folder_outlined`（宿主图标集缺，见 C-33 同类）。

## C-11 [plugin-gap]
- 判定：标题、右侧「已得 / 要求」、两条提示原句、数字格式（整数不带小数、小数 1 位）都对；**缺「图标随全满足切换」与右侧数值 success 着色**。
- 证据：`views.json:4857-4862`（`icon name='school' tone='muted'` 固定）、`:4876`（`{{generalEarnedTotal}} / {{generalRequiredTotal}}` 无 color）、`:4986`（已修满）、`:5001`（距毕业还差）；数字 `credit_metrics.dart:88-92` 经 `flows.json:2234-2235` 写入。基准：`git show v5.1.1:lib/ui/credit_page.dart:368-408`（`check_circle_rounded/success` 与 `school_outlined/textSecondary` 切换、右侧 `success`/`textPrimary`）。
- 修复点：`views.json:4855-4862` 图标改 `when generalAllSatisfied` 双分支（`checkCircle`/`success` 与 `school`/`muted`）；`:4876` 加 `"color": {"field":"generalTotalTone"}` 并在 flows 里按 `satisfied` 映射 success/muted。期望：全满足时勾选图标 + success 数值。建议断言：三项全满足 → 取到 `Icons.check_circle_rounded`、右侧色 success；任一未满足 → `Icons.school_outlined`。

## C-12 [host-gap + plugin-gap]
- 判定：子项行结构（圆点 + 名称 + 证据行 + 右侧已得/要求）与「、」连接在；**宿主命中列表未去重、证据行排除依据是静态三名清单而非「排除与本项同名」（插件）**；圆点是 `●/○` 字形而非基准 6px 圆点。
- 证据：`credit_metrics.dart:114-123`（`matched.add` 无去重/同名排除）、`:135`（`matchedText: matched.join('、')`）；`views.json:4908-4925`（`tag` 承载 `dotPrefix`，`fontSize:7`、`backgroundAlpha:0`）；排除规则 `flows.json:2828-2834`（负向 lookahead 只排三个固定名）。基准：`git show v5.1.1:lib/ui/credit_page.dart:442-501`（6px 圆点；`matchedCourses.where((n) => n != status.name)` 后 `join('、')`）。
- 修复点（宿主）：`credit_metrics.dart:116-123` 用 `Set` 去重并跳过 `courseName == name` 的候选。建议断言：同名课程出现两次 → `matchedText` 只出现一次；命中课程名 == 要求名 → `matchedText == ''`。
- 修复点（插件）：`flows.json:2831` 的静态 lookahead 改为宿主输出「已排除同名」的字段；`views.json:4914-4925` 的 `tag` 换成真圆点（宿主补 `dot` 基础节点，或容器 + 装饰圆）。期望：去重、同名不重复显示、空证据整行不渲染。建议断言：3 门含「通识」的课 + 要求名「其他任选通识课」→ 证据行 3 项无重复。

## C-13 [upgrade]
- 判定：主指标「计划内已修 / 需修」与百分比均 1 位小数，副行原文逐字一致。
- 证据：`views.json:4625`（30px accent）、`:4637`（`/ {{creditRequiredTotalText}}`）、`:4649`（`{{creditRatioText}}` 17px）、`:4664`（副行原文）；数值 `credit_metrics.dart:59-84`（`toStringAsFixed(1)`、百分比 1 位）。测试 `test/credit_exam_metrics_test.dart`「credit_summary 复现 v5.1.1 学分修读进度总览」（实跑通过）。

## C-14 [host-gap + plugin-gap]
- 判定：四段进度条、高度 7、`(value*10).round()` 取整都对；**段序与配色与基准不同（插件），宿主 segmentBar 无 20% 透明 tone 变体（宿主）**。
- 证据：`views.json:4674-4703`（现序 = 必修已得 accent / 选修已得 success / 选修未得 muted / 必修未得 muted）；`declarative_page.dart:2892-2935`（`:2899` flex 取整、`:2926-2930` `_toneColor`，无 alpha 参数）。基准：`git show v5.1.1:lib/ui/credit_page.dart:574-594, 644-647`（必修已得 accent → 必修未得 `accent@20%` → 选修已得 success → 选修未得 `success@20%`）。测试 `test/declarative_segment_bar_test.dart`「segmentBar 四段按 value*10 取整分配 flex 并保持段序」（实跑通过，仅证明取整）。
- 修复点（宿主）：`declarative_views_v2.dart` 的 segmentBar item 加可选 `alpha`；`declarative_page.dart:2926-2931` 用 `.withValues(alpha: item.alpha ?? 1)`。建议断言：`alpha:0.2` 段色值 alpha ≈ 0.2。
- 修复点（插件）：`views.json:4677-4702` 改成 `ReqEarned(accent) → ReqPending(accent,.2) → EleEarned(success) → ElePending(success,.2)`。建议断言：四段 key 顺序 `segmentBar-0..3`、颜色依次 accent/accent@.2/success/success@.2，四值之和 1（误差 <1e-9）。

## C-15 [upgrade]
- 判定：图例「必修 earned/total」「选修 earned/total」1 位小数、同行自然宽。
- 证据：`views.json:4704-4746`（`●`9px + `必修 {{creditRequiredEarnedText}}/{{creditMandatoryTotalText}}`、`选修 {{creditElectiveEarnedText}}/{{creditElectiveTotalText}}`，11px，gap 18）；数值 `credit_metrics.dart:59`。基准：`git show v5.1.1:lib/ui/credit_page.dart:596-612, 696-730`。残差：基准圆点 7pt，当前 9px 字形 `●`。

## C-16 [host-gap]
- 判定：「在修」success、「还差」warning 与并排布局都对；**「在修」为 0 时仍输出「0.0」而非基准的「0」**。
- 证据：`views.json:4791`（`{{creditOngoingText}}` success）、`:4818`（`{{creditRemainingText}}` warning）；`credit_metrics.dart:63-64`（`'ongoingText': text(ongoingCredit)` 恒 1 位）。基准：`git show v5.1.1:lib/ui/credit_page.dart:620-626`（`ongoing > 0 ? toStringAsFixed(1) : '0'`）。
- 修复点：`credit_metrics.dart` 的 `computeCreditSummary` 中 `ongoingText` 改为 `ongoingCredit > 0 ? text(ongoingCredit) : '0'`。期望：0 显示「0」。建议断言：`ongoing==0 → ongoingText=='0'`；`ongoing==7.0 → '7.0'`。

## C-17 [upgrade]
- 判定：三态文案与优先级（completed → `status=='1'` 在修 → 其余未修）一致。
- 证据：`plugin_data_snapshot.dart:312-316`；消费点 `views.json:5171-5181`（order 与 tones）。基准：`git show v5.1.1:lib/ui/credit_model.dart:24-43`。测试 `test/plugin_data_snapshot_test.dart`（实跑通过）。

## C-18 [host-gap]
- 判定：只统计已完成、`matches` 命中、学分 `credit ?? planCredit ?? 0`、`remaining` 下限 0 都对；**`satisfied` 多一个 `credit > 0` 守卫，与基准 `earned >= required` 在 required=0 时结论相反**（本校准三项 credit 均 >0，不触发）。
- 证据：`credit_metrics.dart:18-23`、`:100`、`:119`、`:134`（`satisfied: credit > 0 && earned >= credit`）、`:139-146`。基准：`git show v5.1.1:lib/ui/credit_model.dart:80-103`（`satisfied => earned >= required`）。
- 修复点：`credit_metrics.dart:134` 改 `earned >= credit`。期望：required=0 视为已满足。建议断言：`requirements=[{name:'x',credit:0,matchers:[]}] → satisfied==true`（当前 false）。

## C-19 [upgrade]
- 判定：逐项生成状态列表成立（每个 requirement 产出一项 item）。
- 证据：`credit_metrics.dart:104-138`（逐项循环构造 `items`，含 name/credit/creditText/note/earned/satisfied/matchedText/matchedCount）。测试 `test/requirement_match_op_test.dart`「flow v2 match_requirements 通过 runFlow 输出列表与合计」（实跑通过）。

## C-20 [host-gap]
- 判定：学期分组可用（`groupedCollection` 按 `semesterGroup`），但**基准的 `groupBySemester`/`SemesterGroup`（`completedCredit`、`allCompleted`、未安排置尾 + 其余倒序）在宿主无等价物**；且基准按 `semesterName` 分组、当前按 `suggested ?? semesterName`，语义不同。
- 证据：`declarative_page.dart:1227-1241`（组内只算 count 与 `sumField` 之和）；`plugin_data_snapshot.dart:317-323`；`grep groupBySemester lib/` 无命中。基准：`git show v5.1.1:lib/ui/credit_model.dart:114-154`。
- 修复点：`credit_metrics.dart` 增 `groupCoursesBySemester(courses, {field:'semesterName'})` 输出 `{semester, credit, count, completedCredit, allCompleted}`（未安排置尾、其余倒序）并登记为 flow op；或复用 `groupedCollection` 已支持的 `{{sumOf.field}}`（`declarative_page.dart:1255-1266`）补 `completedCredit`。建议断言：3 学期 + 1 未安排 → 倒序且未安排在末；`completedCredit`/`allCompleted` 正确。需核对：0.1.95 视图未消费该模型，若确认不需要可降级「不适用」。

## C-21 [upgrade]
- 判定：`planEarned = requiredEarned + electiveEarned`、`remaining = max(0, requiredTotal - planEarned)`、`ratio` clamp 0–1 与基准逐式一致。
- 证据：`credit_metrics.dart:52-58`（`:54` 与 `:57` 两处 clamp）。测试 `test/credit_exam_metrics_test.dart`「credit_summary 复现 v5.1.1…」「计划外课程计入 earned，不计入培养方案进度」（实跑通过）。基准：`git show v5.1.1:lib/ui/credit_model.dart:190-198`。

## C-22 [upgrade]
- 判定：口径一致——计划内 `inPlan != false`、已修为全部 completed、在修仅计划内、未修仅计划内 pending、必修按 `courseType` 含「必修」。
- 证据：`credit_metrics.dart:29-51`。基准：`git show v5.1.1:lib/ui/credit_model.dart:201-229`。测试同 C-21（37.0/54.0、在修 7.0、还差 17.0 断言在本轮全绿文件内）。

## C-23 [upgrade]
- 判定：仅「未修」组默认展开。
- 证据：`views.json:5189-5191`（`initialExpanded:['未修']`）；`declarative_page.dart:1230-1234`（`putIfAbsent` 用 `initialExpanded.contains`）。

## C-24 [upgrade]
- 判定：分组头三色圆点、标题、`N 门`、`X.X 分`、展开图标、点击切换全部成立，色彩映射与基准一致。
- 证据：`views.json:5163-5167`（性质 tones）、`:5177-5181`（状态 tones）、`:5192-5196`（count/sum 模板 + `sumDecimals:1`）；`declarative_page.dart:1274-1374`（7px 圆点、13px w600 组名、count/sum、展开图标、`onTap` 折叠）。

## C-25 [upgrade]
- 判定：课程名 12.5px 单行省略、性质 tag（必修 accent / 其他 success）、非已修状态 tag（warning）都对。
- 证据：`views.json:5228-5237`（12.5、maxLines 1）、`:5239-5251`（`toneField:'courseTypeTone'`）、`:5252-5271`（`when statusTag != ''` → warning）；`plugin_data_snapshot.dart:345-346`。

## C-26 [upgrade]
- 判定：副行「建议 X · category」9.5px，拼接符「 · 」一致。
- 证据：`plugin_data_snapshot.dart:324-327`（`join(' · ')`）；`views.json:5275-5289`（micro/muted 9.5px、maxLines 1）。

## C-27 [upgrade]
- 判定：右侧学分固定 1 位小数；仅「已修」且 `scoreText` 非空时追加成绩。
- 证据：`views.json:5300-5309`（`{{creditFixed1}}`）、`:5316-5339`（`when scoreText != ''` 内嵌 `when studyStatus=='已修'`）；`creditFixed1` 拼装 `flows.json:2958-2976`（`{{cr76Whole}}.{{cr76Dec}}`）。

## C-28 [upgrade]
- 判定：标签 radius 3 / 8.5px / w600 / 13% 底色 / padding 4-1，且 0.1.95 在学分瓦片里**显式声明**这五个值（不只是走默认）。
- 证据：`views.json:5239-5251`；宿主默认同值 `declarative_views_v2.dart:661-682`、`:1965-1990`。基准：`git show v5.1.1:lib/ui/credit_page.dart:1064-1088`。

## C-29 [upgrade]
- 判定：三项通识要求的 name/credit/matchers 与基准逐项一致（国家安全教育 1 / 美育通识课 2 / 其他任选通识课 2）。
- 证据：`flows.json:2203-2237`（`match_requirements` 的 matchers：`国家安全` / `美育、艺术、音乐、美术、鉴赏、书画、舞蹈、戏剧` / `通识`）。基准：`git show v5.1.1:lib/school/swust_school.dart:67-88`。

## C-30 [upgrade]
- 判定：空 `matchers` → false；命中判定为 `'$courseName $category'` 含任一非空关键词。
- 证据：`credit_metrics.dart:108-119`（空串过滤 + `matchers.any(haystack.contains)`，haystack = `'${courseName} ${category}'`）。测试 `test/requirement_match_op_test.dart`「computeRequirementMatches 复现 v5.1.1 通识选修 3 / 5 与命中课程」（实跑通过）。基准：`git show v5.1.1:lib/school/school.dart:202-210`。

## C-31 [plugin-gap]
- 判定：`match_requirements` 已接受并透传 `note`（宿主完毕）；**缺口在制品：0.1.95 调用时未传 `note`，`views.json` 也无 `note` 绑定**，UI 不展示。
- 证据：宿主 `declarative_flow_parse_part.dart:1740-1765`（白名单 `name/credit/note/matchers`，note ≤120 字符）、`credit_metrics.dart:107,131`；制品 `flows.json:2200-2237`（无 note）、`views.json:4889-4960`（无 note 节点）。测试 `test/requirement_match_op_test.dart` 5 条含「透传 note：缺省为空串，不参与匹配」「拒绝非法 note」（实跑通过）。
- 修复点：`flows.json:2203-2232` 三项各补 `"note"`；`flows.json:2785-2834`（`generalReqsView76`）增 `noteText` 字段；`views.json:4926-4935` 名称下方加 `when noteText != ''` 的 10.5px muted 行。期望：有 note 展示、无 note 不占位。建议断言：缺省 → 节点数 0；传入 → 文本等于声明值。

## C-32 [upgrade]
- 判定：学分页作为独立二级页由声明式路由推入（学术页 `routes.openCredit → credit`，学分页 `routes.back → academics`），等价于基准 `Navigator.push(MaterialPageRoute)`。
- 证据：`views.json:3121-3124`（`routes:{openCredit: credit, openAuth: auth}`）、`views.json:5380` 一带学分页 `routes:{back: academics, openSources: auth}`；渲染器页面 routes 解析与 push 在 `declarative_page.dart`。基准：`git show v5.1.1:lib/ui/credit_page.dart:29-33`。

## C-33 [plugin-gap]
- 判定：标题「培养方案」、空态标题（`issue ?? '尚未获取培养方案 PDF'`）、说明原句、按钮落点都在；**图标是 `description`，基准要 `picture_as_pdf_outlined`**（宿主图标集无 `pictureAsPdf`，需宿主先补）。
- 证据：`views.json:7198-7242`（`icon name='description' size=40`、`:7220` 标题、`:7207-7215` issue 分支、`:7240` 按钮）；宿主 `declarative_views_v2.dart:775-827`（无 pictureAsPdf）、`declarative_page.dart:4984-4995`（映射）。基准：`git show v5.1.1:lib/ui/plan_page.dart:32-42`（`picture_as_pdf_outlined, size:48`）。
- 修复点：宿主 `declarative_views_v2.dart:775-827` 加 `'pictureAsPdf'`、`declarative_page.dart` 加 `'pictureAsPdf' => Icons.picture_as_pdf_outlined`；制品 `views.json:7200` 改 `"name":"pictureAsPdf"`、`size:48`。建议断言：解析不抛 `VIEW_INVALID`、渲染取到 `Icons.picture_as_pdf_outlined`。

## C-34 [upgrade]
- 判定：空态说明与按钮文案/落点与基准逐字一致（0.1.95 已把 `.48` 的改写文案改回基准原句）。
- 证据：`views.json:7228`（「登录后执行全量同步，应用会自动从教务系统下载并解析你的培养方案。」）、`:7240`（「前往账号与同步」+ `action:openSources`）。基准：`git show v5.1.1:lib/ui/plan_page.dart:44-57`。

## C-35 [plugin-gap]
- 判定：`planIssueText` 有值也有传递，**但「已缓存方案 + 有 issue」分支没有渲染「{{planIssueText}}，以下为上次成功解析的内容。」**。
- 证据：`views.json:7226-7300`（`when planPdfHasAny=true` 子树只有头卡/学期分组/手动更新/解析记录）；`flows.json:13740-13745`（`planIssueText` 透传）、来源 `plugin_data_snapshot.dart:114`。基准：`git show v5.1.1:lib/ui/plan_page.dart:82-86`。
- 修复点：`views.json:7262-7270`（头卡前）插 `when planIssueText != ''` 的 `styledText value='{{planIssueText}}，以下为上次成功解析的内容。'`。期望：只在列表顶部出现一次，空则不渲染残句。建议断言：`planIssueText='下载超时'` → 文本出现；置空 → 节点数 0。

## C-36 [upgrade]
- 判定：专业名、来源「教务系统 PDF · {fetchedAt 本地前 16 位 / 已缓存}」、「仅列出成功识别的课程…」、学院与「{version} 版」四分支、统计「课程记录 N 条 / 总学分（null→—）」全部具备。
- 证据：`views.json:7273`、`:7279`、`:7286`、`:7289-7330`（四分支）、`:7375-7402`；`plugin_data_snapshot.dart:126-132`（本地 `yyyy-MM-dd HH:mm` = 前 16 位，null → `已缓存`）。基准：`git show v5.1.1:lib/ui/plan_page.dart:106-178`。残差：头卡 `panel` vs 基准 `GlassCard`。

## C-37 [upgrade]
- 判定：学分文本「最多 2 位小数 + 去尾零 + null → —」由 `format_number` 一次实现，与基准 `_credit` 等价；学分页瓦片的固定 1 位属另一条规则（C-27）。
- 证据：`flows.json:13460-13468`（`decimals:2, trimZeros:true, nullText:'—'`）。测试 `test/plugin_data_snapshot_test.dart`（`formatNumberText` 口径，实跑通过）。基准：`git show v5.1.1:lib/ui/plan_page.dart:258-259`。

## C-38 [upgrade]
- 判定：学期区块「第 N 学期」+「N 条 · X 学分」、同学期同课程按 (code, 去空白/统一连字符 name) 合并、多条「原表 N 条 · 明细」+「待核对」、单条显示学分，全部成立。
- 证据：`flows.json:12445-12464`（`group_rows`：`keyFields:[semester,courseCode,courseName]`、`ignoreWhitespace`、`unifyHyphens`、`countAs:groupCount`、`sumFields`）；`views.json:7425-7470`（学期 order、`summaryTemplate:'{{count}} 条 · {{sum}} 学分'`、`sumDecimals:1, sumTrimZeros:true`、`showControls:false`）、`:7492-7543`（原表/待核对/单条学分）。基准：`git show v5.1.1:lib/ui/plan_page.dart:180-256`。残差：组头为 `groupedCollection` 胶囊，基准是 GlassCard 包整学期。

## C-39 [host-gap]
- 判定：插件侧行结构已等价（`courseCode/courseName/credit/semester:int/hours/isDegree` 全产出），**宿主 `PlanCourse` 仍缺 `isDegree` 与整数学期列**，落库/回写不产生基准形状。
- 证据：`flows.json:12386-12443`（`planPdfCourses` 字段含 `isDegree`、int `semester`）；`lib/data/models_planning_calendar.dart:151` 起的 `PlanCourse` 无 `isDegree`；`plugin_data_snapshot.dart:109-110`（`planCourseRows`/`planDegreeCourses` 只读旧 `pdfPlan`）。基准：`git show v5.1.1:lib/school/degree_courses.dart:7-44`。
- 修复点：`lib/data/models_planning_calendar.dart` 的 `PlanCourse` 加 `isDegree`（默认 false）与 `semesterNumber`（int?），`plugin_data_snapshot.dart:166-186` 投影带上两字段。期望：插件行可直接落 v2 模型且往返不丢。建议断言：`PlanCourse.fromJson(toJson())` 保持两字段；旧 JSON 缺字段取默认。需核对：若 v2 侧永不落库此形状可改判「不适用」。

## C-40 [host-gap]
- 判定：头卡字段由 `legacy_vault_view.plan` 只读投影满足，**但没有 `DegreeCoursePlan` 等价模型与 round-trip**。
- 证据：`plugin_data_snapshot.dart:111-117`、`:124-132`；`grep DegreeCoursePlan lib/` 无命中。基准：`git show v5.1.1:lib/school/degree_courses.dart:46-127`。
- 修复点：`lib/data/models_planning_calendar.dart` 新增 `DegreeCoursePlan`（major/college/version/totalCredits/fetchedAt/courses/allCourses；`bySemester` 忽略空学期；`toJson` 写 allCourses；`fromJson` 兼容 degreeCourses 与 courses），让 `plugin_data_snapshot.dart:124-132` 统一用它投影。建议断言：`fromJson(toJson())` 全字段相等；`degreeCourses` 非空优先；空学期归 allCourses。

## C-41 [upgrade]
- 判定：双方 code 非空时只按 code（不等不回退名称）；否则按去空白（含全角空格）名称相等；方案空/课程名空 → false。
- 证据：`lib/plugins/runtime/degree_metrics.dart:3-4`（去 `\s` 与 `\u3000`）、`:38-50`（`matchesCourse`）。测试 `test/degree_metrics_test.dart`「双方代码都非空时只比代码，不等不回退名称」「缺代码时按去空白名称匹配，空清单与空名称返回 false」（实跑通过）。基准：`git show v5.1.1:lib/school/degree_courses.dart:129-166`。

## C-42 [upgrade]
- 判定：精确相等立即命中；否则双向包含取归一化名称最长者；null/空白返回 null。
- 证据：`degree_metrics.dart:97-124`。测试 `test/degree_metrics_test.dart`「精确相等立即命中」「双向包含命中，取归一化名称最长者」「同长命中保留先出现的方案」「null、空白专业与空白方案名都不命中」（实跑通过）。基准：`git show v5.1.1:lib/school/degree_courses.dart:168-186`。

## C-43 [host-gap]
- 判定：`ratio` clamp 0–1 与 `remaining` clamp ≥0 具备；**缺要求时 `ratio` 记 0 而非 null，且无独立 `missingCredits` 字段**。
- 证据：`credit_metrics.dart:53-58`（`requiredTotal > 0 ? clamp : 0.0`）、`:79-80`。基准：`git show v5.1.1:lib/school/degree_courses.dart:189-230`。
- 修复点：`computeCreditSummary` 为 `requiredTotal<=0` 输出 `ratio: null`（`ratioText: ''`），并新增 `missingCredits = max(0, requiredTotal - planEarned)`（虽与 remaining 同值，独立暴露）。期望：无要求显示「—」而非「0.0%」。建议断言：`requiredTotal==0 → ratio==null && ratioText==''`；`missingCredits==remaining`。

## C-44 [host-gap]
- 判定：只有总量汇总，**没有「方案建索引 + 成绩优先 code 命中 + completed/remaining/unknown 三分」的逐课对照**。
- 证据：`credit_metrics.dart:29-85`（仅总额）；`degree_metrics.dart` 只有索引与查找；`grep computeProgress lib/` 无命中。基准：`git show v5.1.1:lib/school/degree_courses.dart:232-291`。
- 修复点：`degree_metrics.dart` 新增 `computeDegreeProgress(planCourses, grades)`：按 `courseCode` / `normalizeDegreeKey(name)` 建索引，成绩优先 code 命中否则名称命中，未命中且课程名非空记 `unknown`，输出 `completed/remaining/unknown` 与累计学分，并登记为 `degree_progress` op（`declarative_flow_parse_part.dart` 白名单同步）。建议断言：1 门 code 命中 + 1 门仅名称命中 + 1 门未命中 → completed 2 / unknown 1；名称含全角空格仍命中。

## C-45 [host-gap + plugin-gap]
- 判定：缺专业 issue 原文、三层候选顺序（preferred→attachment→detail）、无候选 issue 原文都在；**缺「培养方案 PDF 下载失败，请稍后重试」默认 issue（宿主无「请求失败→文案」能力）与同源菜单页回退（插件）**。
- 证据：`flows.json:12024-12029`（`majorGuard`）、`:12243-12251`（候选顺序 + `uniqueBy:'url'`）、`:12254-12259`（`linksGuard`）；宿主 request 失败直接抛 `FLOW_HTTP_STATUS`（`declarative_flow_steps.dart`）。基准：`git show v5.1.1:lib/fetch/plan_pdf.dart:23-46`。测试 `test/plan_pdf_flow_recipe_test.dart`「无候选链接、404、扫描版与损坏 PDF 各自给出稳定失败码」（实跑通过，证明 404 走错误码而非文案）。
- 修复点（宿主）：`declarative_flow_steps.dart` 的 request 步骤支持 `onError` 状态→文案映射（或 `defaultIssue`），把 `FLOW_HTTP_STATUS` 转成视图可见的 `planIssueText`。建议断言：404 时 `planIssueText == '培养方案 PDF 下载失败，请稍后重试'` 且 flow 不整体失败。
- 修复点（插件）：`flows.json:12254-12259` 前插「同源教务菜单页再抽一次链接」的重试。建议断言：主页 0 链接 + 菜单页 1 链接 → 仍进入下载阶段。

## C-46 [host-gap + plugin-gap]
- 判定：`%PDF-` magic 校验、>150 页 issue、逐页文本交 `match_records` 都对；**缺 5–24MB 字节区间校验（宿主上限仍 2MiB）与「最多 3 个候选」重试（插件只取候选 0）**。
- 证据：`flows.json:12280-12286`（`pdfMagicGuard ^JVBERi0`）、`:12288-12294`（`pdf_text maxPages:150`）、`:12303-12315`（`pageGuard lteVar`）、`:12261-12267`（只取 `0.url`）。基准：`git show v5.1.1:lib/fetch/plan_pdf.dart:10, 47-105`。测试 `test/plan_pdf_flow_recipe_test.dart`「培养方案 PDF 链路…」（实跑通过）。
- 修复点（宿主）：放宽 request/`pdf_text` 响应体上限到 ≥24MiB（或加 `maxBytes`）并回传 `byteLength`，`declarative_flow_steps.dart` 断言 5MB≤len≤24MB。建议断言：3MiB PDF 可过（当前被 2MiB 拦）；24MiB+1 报明确码。
- 修复点（插件）：`flows.json:12261-12267` 改为候选 1..3 循环，magic/page 失败继续下一候选，全失败才抛最后一条 issue。建议断言：候选 1 为 HTML + 候选 2 有效 PDF → 成功；三候选全失败 → 只报一次。

## C-47 [plugin-gap]
- 判定：空文本 issue 由宿主 `pdf_text` 的 `PDF_TEXT_EMPTY` 覆盖；**PDF 文本校验只断言「培养方案|培养计划」，缺专业名命中、年级不符、包含其他专业三条**。
- 证据：`flows.json:12333-12338`（`planGuard` 仅 `matches: 培\s*养\s*(?:方\s*案|计\s*划)`）。基准：`git show v5.1.1:lib/fetch/plan_pdf.dart:108-137`。
- 修复点：`flows.json:12333-12338` 之前补三步（专业名去空格括号后命中；年级不符；出现非本专业「…专业」token 即失败），三条 issue 用基准原文。建议断言：不含专业名 → 「无法确认 PDF 与当前专业匹配」；含「2025级」而当前 2026 级 → 「培养方案 PDF 与当前年级不匹配」；含两个专业名 → 「培养方案 PDF 包含其他专业，无法确定个人课程」。

## C-48 [upgrade]
- 判定：课程号 `[A-Z]{2,4}\d{5,7}`、行列正则（学分/总学时/理论/实践/学期 1-12/学位标记）、课程名含中文且 ≤64、总学时=理论+实践、(code,学期,名称) 去重、`isDegree` 需页含「学位课」且行有标记、无课程 issue 成立。
- 证据：`flows.json:12340-12357`（命名组正则 + `groupSum{hours=theory+practice}` + `groupNotEmpty:name`）、`:12359-12370`（`flags.isDegree.all`）、`:12371-12375`（`dedupeBy`）、`:12663-12669`（`courseGuard`）。基准：`git show v5.1.1:lib/fetch/plan_pdf.dart:138-192`。测试 `test/plan_pdf_flow_recipe_test.dart` 两条（实跑通过）。残差：「20xx版」改为由缓存方案 `planVersionText` 提供（`plugin_data_snapshot.dart:113`）。

## C-49 [upgrade]
- 判定：7 类来源、`<param>` 仅父无 `data` 且 name ∈ {src,data,movie,url,file,href}、同源 http(s)、无 userInfo、去 fragment、按文档顺序去重全部实现。
- 证据：`declarative_flow_helpers.dart:294-313`、`:478-501`、`:435-445`、`:998`、`:1059`、`:1087`。基准：`git show v5.1.1:lib/fetch/plan_links.dart:23-67, 161-182`。测试 `test/plan_link_discovery_flow_test.dart`「extract_links 解包预览页包裹并只保留同源 PDF 附件，丢弃 office/外站/新闻/脚本链接」（实跑通过）。残差：去重额外按 label。

## C-50 [upgrade]
- 判定：`planDetailLinks` 的链接文字匹配与「最多 2 个」均在，正则与基准同构。
- 证据：`flows.json:12204-12234`（`pdfSignal:'exclude'`、`labelPattern` 在 `:12232`、`max:2` 在 `:12233`）。注：C.md 该行正文在「这是我的\」「个人\」处被截断，按可读部分判定。

## C-51 [upgrade]
- 判定：`<base href>` 仅同源安全才生效、控制字符/反斜杠拒绝、查询参数内绝对地址或 `//` 必须同源 http(s)、标签文字 6 类来源全部常开。
- 证据：`declarative_flow_helpers.dart:521-533`、`:398`（`[\u0000-\u001F\u007F\\]`）、`:1039-1061`（解包后同源 + 无 userInfo + 去 fragment）、`:1005`、`:316-323`。基准：`git show v5.1.1:lib/fetch/plan_links.dart:99-159, 211-271`。

## C-52 [upgrade]
- 判定：PDF 四类信号与非 PDF 扩展名排除都在，`excludeExtensions` 可追加。
- 证据：`declarative_flow_helpers.dart:401-405`、`:326-331`、`:334-382`、`:987-994`、`:1069-1076`。基准：`git show v5.1.1:lib/fetch/plan_links.dart:273-309, 402-419`。测试 `test/plan_link_discovery_flow_test.dart`「未声明 pdfSignal 时不做 PDF 判定，包裹链接原样返回」（实跑通过）。

## C-53 [upgrade]
- 判定：正向匹配在「标签 + 路径 + 查询键值」上折叠全角/去空白/小写；负向只查标签 + 文件名类文本；中文词表不内置、由插件声明。
- 证据：`declarative_flow_helpers.dart:1014-1030`、`:418-433`、`:1077-1084`。基准：`git show v5.1.1:lib/fetch/plan_links.dart:332-377, 432-433`。

## C-54 [upgrade]
- 判定：`requireOrDownload` 在无 PDF 信号时要求下载语义，标记表可追加，非 PDF 扩展名仍否决。
- 证据：`declarative_flow_helpers.dart:384-396`、`:325-331` + `:1076`、`:991-994`。基准：`git show v5.1.1:lib/fetch/plan_links.dart:311-330, 435`。

## C-55 [upgrade]
- 判定：专业变体归一化、组合文本含变体即保留、否则按「…专业」后缀/方案关键词前专业名/纯专业名 token/路径与查询 token 判其他专业，机构后缀与通用词表由插件声明。
- 证据：`declarative_flow_helpers.dart:406-416`、`:900-967`（`_looksLikeMajorToken`）、`:1085`（`major.excludes`）；插件声明 `flows.json:12088-12110`。基准：`git show v5.1.1:lib/fetch/plan_links.dart:443-586, 589-690`。
