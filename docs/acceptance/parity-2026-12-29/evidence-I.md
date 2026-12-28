# 模块 I（创新实践班，32 条）复核证据

- 复核日期：2026-12-29
- 复核对象：`third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2/0.1.95/{views.json,flows.json}`（只读）+ 宿主 `lib/plugins/runtime/declarative_page.dart` / `lib/plugins/runtime/declarative_views_v2.dart` / `lib/ui/breakpoints.dart`
- 重要前提：矩阵原文的证据路径 `lib/ui/innovation_classes_page.dart`、`lib/data/innovation_classes.dart` **在当前代码中已不存在**（`Test-Path` 为 False）。创新班列表/详情已迁入 0.1.95 制品（`views.json` 的 `innovation`/`innovationDetail` 页 + `flows.json` 的 `innovationData` 动作），因此下列每条的「证据」都按当前实物重新锚定。
- 统计：**29 upgrade / 1 host-gap / 2 plugin-gap**

---

## I-01 [host-gap]
- 判定：入口路由、AppBar 19px、内边距 16/8/16/32 都已具备，唯独基准的「内容限宽 760」在声明式页里没有任何实现——宽屏下内容直接铺满。
- 证据：路由 `views.json:3939`（`openInnovation: innovation`）+ `views.json:4329-4331`（`title:创新实践班`、`titleSize:19`）↔ 宿主 `declarative_page.dart:295-299`（`fontSize: definition.titleSize ?? 20`）；内边距 `views.json:4450-4456`（16/8/16/32、`bottomNav:true`）↔ `declarative_page.dart:256-272`；缺失点：`declarative_page.dart:264-274` 的滚动体直接 `SingleChildScrollView`，全仓无 `ContentClamp`（仅 `lib/ui/breakpoints.dart:92-119` 定义，被 `lib/ui/event_list_page.dart:58,108`、`lib/ui/mcp_page.dart:78` 三处使用）；`lib/ui/breakpoints.dart:59-65` 的 `contentMaxWidth` 按断点给 720/960/1100/1280。判定依据：grep `760` 在 `lib/` 只命中 `event_list_page.dart:60,110` 与 `mcp_page.dart:80`，声明式运行时 0 命中。
- 修复点（仅 gap）：`lib/plugins/runtime/declarative_page.dart` → `build()` 的滚动体（264-274）用 `ContentClamp(maxWidth: <页面限宽>, child: scroll)` 包一层，或在 `PageDefinition`（`declarative_views.dart`）增 `contentMaxWidth` 字段、由 `views.json:4329` 声明 760；期望行为：手机（compact）不受影响，平板/桌面下创新班列表与详情正文居中且在限宽内。建议断言：以 1200×800 pump `innovation` 页，`tester.getSize(find.byType(SingleChildScrollView).first).width == 760`，且正文左缘 > 0（居中留白）；再以 360×800 断言宽度为 360（不限宽生效）。

## I-02 [upgrade]
- 判定：搜索框高 38、hint「搜索班级名称或内容」、前缀搜索图标、非空清除按钮齐备。
- 证据：高度默认 `declarative_views_v2.dart:3277`（`searchHeight = 38`）↔ 渲染 `declarative_page.dart:1899-1900`；hint `views.json:4354`；前缀图标 `declarative_page.dart:1911-1916`（`Icons.search_rounded` 17）；清除按钮 `:1917-1941`（`Icons.close_rounded`，tooltip「清空搜索」）。判定依据：四个可观测点全在前端代码里。
- 备注：基准圆角 10，实际渲染取 `kCardRadius(20)`（`declarative_page.dart:1952/1956/1960` 硬编码），而制品可声明的 `searchRadius`（`declarative_views_v2.dart:3278`，默认正为 10）被解析后丢弃——属宿主归一化 + 死参数，见文末跨行备注 A。

## I-03 [upgrade]
- 判定：`trim()`+小写后同时匹配 `name` 与 `body`，空查询不过滤（即恢复全部 25 班）。
- 证据：`declarative_page.dart:425-426`（`trim()` + `toLowerCase()`）与 `:433-445`（`searchFields.any(contains)`），搜索字段声明 `views.json:4350-4353`（`["name","body"]`）；空查询走 `query.isNotEmpty` 分支为假 → 不裁剪（`:433`）。测试：`test/declarative_group_article_test.dart`「v2 collection 分组、双字段搜索、动态统计与带参点击」实测覆盖双字段搜索与统计。

## I-04 [upgrade]
- 判定：招生简章入口的图标、标题、副标题、外链图标、点击跳转与静默失败齐备。
- 证据：`views.json:4360-4368`（`link variant:card`、`icon:description`、`label:招生简章`、`subtitle:历年招生简章在教务处网站，点击跳转`、`url:https://jwc.swust.edu.cn/cxbzsjz/list.htm`、`tone:accent`、`reportFailure:false`）↔ 渲染 `declarative_page.dart:2580-2620`（card 变体含 `open_in_new` 类尾部图标）↔ 静默失败 `:1049-1072`（`reportFailure:false` 时不弹 SnackBar）。判定依据：基准六要素逐条命中，URL 与 I-17 常量一致。
- 备注：`test/ui_alignment_audit_hub_innovation_test.dart:252-259` 仍断言「创新班页内无招生简章卡」——那是 0.1.77 的差距快照，0.1.95 已恢复该卡（`views.json:4360-4368`），见文末跨行备注 C。

## I-05 [upgrade]
- 判定：统计行为「N 个班 · M 个依托单位」，随搜索结果动态变化。
- 证据：文案声明 `views.json:4373-4385`（`value: "{{count}} 个班 · {{groups}} 个依托单位"`、`style:meta`(11px)/`color:muted`）↔ 宿主注入 `declarative_page.dart:1888-1893`（`statsRow = {count: rows.length, groups: groupKeys.length, …}`）与 `:2068-2074`（header 用 statsRow 渲染）；字号映射 `:1697`（`meta=11`）。实测断言：`test/ui_alignment_audit_hub_innovation_test.dart:256`（`12 个班 · 2 个依托单位`）。

## I-06 [upgrade]
- 判定：按 `host` 分组，组间「班级数降序 → 同数量按名称升序」，组内保持原始顺序。
- 证据：`declarative_page.dart:476-487`（先按 `groupField` 归组，再 `groups[b].length.compareTo(groups[a].length)` 降序、`a.compareTo(b)` 升序兜底）与 `:1126-1131`、`:2100-2104`（组内按 rows 原始顺序输出，不重排）；分组字段 `views.json:4356`（`groupField:host`）。测试：`test/declarative_group_article_test.dart`「v2 collection 分组、双字段搜索、动态统计与带参点击」。

## I-07 [upgrade]
- 判定：依托单位标题的 3×12 accent 竖条、12px 加粗单位名、右侧「N 个」齐备。
- 证据：`declarative_page.dart:5311-5344`（`_V2CollectionGroupHeader`：`Container(width:3,height:12)` + `fontSize:12/FontWeight.w700` + 右侧 `countText`）；计数模板 `views.json:4357`（`groupCountTemplate: "{{count}} 个"`）↔ 求值 `declarative_page.dart:2095-2098`（按组注入 `count`）。判定依据：三个尺寸/字重/文案点逐值命中。

## I-08 [upgrade]
- 判定：班级条目为圆角卡片、名称 13.5px 加粗行高 1.35、摘要最多 2 行省略、右箭头、点击进详情。
- 证据：条目声明 `views.json:4387-4442`（`tap action:openDetail` + `seed`、`panel padding:12/paddingLeft:14`、名称 `style:cardTitle`、摘要 `style:tiny/color:muted/maxLines:2`、`chevronRight`）↔ 样式映射 `declarative_page.dart:1694`（`cardTitle=13.5`）、`:1707`（`w600`）、`:1724`（`height:1.35`）、`:1734-1735`（`maxLines`+ellipsis）；点击携带段落见 `test/declarative_group_article_test.dart`「ExternalPluginPage 点击列表项携带段落路由到详情并返回」。
- 备注：卡片圆角为宿主 `kCardRadius(20)`（基准 13），见文末跨行备注 A。

## I-09 [upgrade]
- 判定：无匹配时显示「没有匹配「query」的班级」，`query` 为实时搜索词。
- 证据：`views.json:4355`（`emptyText: 没有匹配「{{query}}」的班级`）↔ 渲染 `declarative_page.dart:2080-2090`（`:2086` `replaceAll('{{query}}', queryRaw)`）与 `:639-653`（`_resolveCollectionEmptyText`）；测试：`test/declarative_group_article_test.dart`「v2 paragraphs 渲染小标题竖条正文层级与空态」。

## I-10 [upgrade]
- 判定：详情页 AppBar 以班级名为标题 16px，正文按 `paragraphs` 逐段渲染，返回回列表。
- 证据：`views.json:4458-4463`（`title:{{className}}`、`titleSize:16`、`routes.back:innovation`）与 `:4469-4473`（`paragraphs bind:classParagraphs`）↔ 宿主标题 `declarative_page.dart:288-299`（`titleRef` 求值 + `fontSize: titleSize`）与段落渲染 `:2668-2741`；返回链路测试 `test/declarative_group_article_test.dart`「ExternalPluginPage 点击列表项携带段落路由到详情并返回」、`test/plugin_system_back_test.dart`「两级导航：工具栏 back 与系统 back 共享真实弹栈并恢复来源滚动」。

## I-11 [plugin-gap]
- 判定：小标题判定规则已不在宿主代码里（标题由制品离线预切），而预切结果把 19 条列表行误判成小标题，详情页会出现整句正文被渲染成 accent 标题。
- 证据：宿主只认 `paragraphs[].title` 非空与否（`declarative_page.dart:2683-2726`），无任何正则判定；误切实例 `flows.json:3900`（`1.100%的传-帮-带-创成长机会`）、`:3904`、`:3908`、`:3912`、`:3916`、`:3920`、`:3924`、`:3928`、`:3969`、`:3973`、`:3977`、`:3981`、`:3985`、`:3989`、`:4211`（`3.0，且无不及格科目。（五）具备良好的英语基础…` 整句成标题，最严重）、`:4470`、`:4474`、`:4478`、`:4482`。判定依据：grep `"title": "\d+[\.、]` 命中 19 条，全部是正文列表项而非小节名。
- 修复点（仅 gap）：`flows.json` 的 `innovationData` 各班级 `paragraphs` 需重切——把上述 19 条并入所属段的 `text`（保留换行/numbered 列表形态），仅保留 `^[一二三四五六七八九十]+、` 形态且长度 ≤ 20 的为 `title`；受影响班级：`inn03`（15 段）、`inn04`（13 段）、`inn17`（11 段）、`inn09`/`inn10`（8 段）。期望行为：详情页小标题只出现「一、」…「七、」式小节名，正文列表成段。建议断言：对制品数据做离线断言，每个 class 的 `paragraphs[].title` 满足 `^[一二三四五六七八九十]+、.{0,16}$`，且 `paragraphs.length` ∈ [5, 8]。因版本冻结，需发 `.96`。

## I-12 [plugin-gap]
- 判定：与 I-11 同源：19 个已知标题词的最长前缀匹配 + 「前缀 +8 字内遇标点截断」的拆分规则已无代码载体，拆分质量取决于离线人工整理，当前存在同一批 19 处误切。
- 证据：宿主无标题词表（grep `一二三四五六七八九十`/`班级简介` 在 `lib/` 的声明式运行时 0 命中，仅在制品 `flows.json` 的 `title` 字段出现）；误切实例同上 `flows.json:3900-3989`、`:4211`、`:4470-4482`；切分正确性对照（正面样例）：`flows.json:3802-3803`（`二、班级简介` 与正文已正确分离）。判定依据：规则搬迁后只剩结果，结果里 19 处不满足「标题 = 小节名」。
- 修复点（仅 gap）：与 I-11 合并为一次制品修复即可（同一批 19 条、同一个 `flows.json` 区域）；若要求规则可复现，建议在插件仓库侧保留一份离线切分脚本/规则说明（本仓库按版本冻结，脚本不入 `third_party/`），制品只提交结果。需 `.96`。

## I-13 [upgrade]
- 判定：小标题 accent 竖条 3×13、14px 加粗 accent、上 18 下 10，正文另起段距 8、13px/行高 1.75/textSecondary、段下 10——全部逐值命中。
- 证据：`declarative_page.dart:2685-2722`（`fromLTRB(2,18,2,10)`、`Container(width:3,height:13)`、`fontSize:14/w700/scheme.primary`、`SizedBox(height:8)`、`fontSize:13/height:1.75/scheme.onSurfaceVariant`）与 `:2728-2738`（无标题段：`fromLTRB(2,0,2,10)`、13/1.75）；测试：`test/declarative_group_article_test.dart`「v2 paragraphs 渲染小标题竖条正文层级与空态」。
- 备注：竖条圆角为 `kCardRadius`（`declarative_page.dart:2697`），3px 宽的条上等价于圆角矩形，无视觉影响。

## I-14 [upgrade]
- 判定：班级模型三字段齐备（并多出 summary/paragraphs）。
- 证据：`flows.json:3791-3796`（`id/name/host/summary/body/paragraphs` 单个班级对象），25 个班同构。
- 备注：迁移后 Dart 侧的 `InnovationClass` 已删除，字段由制品承载；基线行只要求三字段存在，故判 upgrade。

## I-15 [upgrade]
- 判定：段落合并（按换行拆、标点行并入上一段、标题行另起）在制品侧已生效，可用正例复核。
- 证据：`flows.json:3832`（body 原文含 `二、班级简介班级成立于\n220年9月，\n面向国家发展战略` 的断行）↔ `flows.json:3839-3841`（合并后 `paragraphs` 为 `title:二、班级简介` + 单段 `text:班级成立于220年9月，面向国家发展战略…`，断行被并入）。判定依据：标点/断行并入与标题另起两条规则在数据上可见。
- 备注：标题行另起规则的误触发见 I-11/I-12（19 处）；另有 `inn11`(6 段)、`inn24`(5 段) 少于七节，需与 5.1.1 原文核对是否本就缺节，暂不计为本轮缺口。

## I-16 [upgrade]
- 判定：摘要截断规则（超 62 字加「…」）在全部 25 个班上一致命中。
- 证据：`flows.json` 实测 25 条 `summary` 长度均为 63（62 字 +「…」），例 `flows.json:3794`（…`资源，面向全校选拔…专业…`）与 `:3831`（`班级成立于220年9月…重…`）。判定依据：脚本统计 25/25 全部 63 字符且尾字符为「…」。
- 备注：摘要「定位含『班级简介』段、续接至 ≥60 字」的定位逻辑已随算法离线化，只剩结果；本轮仅能复核截断阈值与形态，若要求逐段可复现需插件仓库侧保留规则说明。

## I-17 [upgrade]
- 判定：招生简章 URL 与基准常量逐字一致（载体从 Dart 常量改为制品字段）。
- 证据：`views.json:4365`（`https://jwc.swust.edu.cn/cxbzsjz/list.htm`），与 I-04 同一节点；宿主不再持有该校本常量（grep `kAdmissionGuideUrl` 在 `lib/` 0 命中），符合 `AGENTS.md` 的校本内容外置约束。

## I-18 [upgrade]
- 判定：25 个班的 name/host/summary/body/paragraphs 数据资产完整。
- 证据：`flows.json:3789-4750`（`innovationData.steps[0].value` 数组）；实测 `"id": "inn\d+"` 计数 25，`"host":` 计数 25，逐班段落数 5–15。
- 备注：`inn03`(15)/`inn04`(13)/`inn17`(11) 的段落数偏高来自 I-11 的误切；`inn11`(6)/`inn24`(5) 偏少，需与 5.1.1 原文核对（可能原就缺节）。

## I-19 [upgrade]
- 判定：依托单位「计算机科学与技术学院」3 个班。
- 证据：`flows.json:4408, 4498, 4720`（该单位 host 三处）；分组计数实测 3。（矩阵原文指向的 `innovation_classes.dart:564,613,758` 已随文件删除失效。）

## I-20 [upgrade]
- 判定：「信息与控制工程学院」3 个班。
- 证据：`flows.json:3997, 4034, 4071`；分组计数实测 3。

## I-21 [upgrade]
- 判定：「制造科学与工程学院」3 个班。
- 证据：`flows.json:3793, 3830, 3867`；分组计数实测 3。

## I-22 [upgrade]
- 判定：「国防科技学院」2 个班。
- 证据：`flows.json:3936, 4535`；分组计数实测 2。

## I-23 [upgrade]
- 判定：「环境与资源学院」2 个班。
- 证据：`flows.json:4371, 4683`；分组计数实测 2。

## I-24 [upgrade]
- 判定：「数理学院」2 个班。
- 证据：`flows.json:4297, 4334`；分组计数实测 2。

## I-25 [upgrade]
- 判定：「土木工程与建筑学院」2 个班。
- 证据：`flows.json:4186, 4227`；分组计数实测 2。

## I-26 [upgrade]
- 判定：「文学与艺术学院」2 个班。
- 证据：`flows.json:4108, 4145`；分组计数实测 2。

## I-27 [upgrade]
- 判定：「材料与化学学院」1 个班。
- 证据：`flows.json:4646`；分组计数实测 1。

## I-28 [upgrade]
- 判定：「分析测试中心」1 个班。
- 证据：`flows.json:4572`；分组计数实测 1。

## I-29 [upgrade]
- 判定：「工程技术中心」1 个班。
- 证据：`flows.json:4749`；分组计数实测 1。

## I-30 [upgrade]
- 判定：「航空航天学院」1 个班。
- 证据：`flows.json:4609`；分组计数实测 1。

## I-31 [upgrade]
- 判定：「体育与健康学院」1 个班。
- 证据：`flows.json:4260`；分组计数实测 1。

## I-32 [upgrade]
- 判定：「外国语学院」1 个班。
- 证据：`flows.json:4445`；分组计数实测 1。

---

## 跨行备注（不计入三选一）

A. **声明式运行时的圆角声明是死参数**：`V2PanelSpec.radius`（`declarative_views_v2.dart:41`，默认 20）与 `V2CollectionSpec.searchRadius`（`:3278`，默认 10）都被解析，但渲染处硬编码 `kCardRadius`（`declarative_page.dart:1669`、`:1952/1956/1960`）。因此 0.1.95 制品里创新班卡的 `radius:13`（`views.json:4401`）、详情页 `listPadding` 之外的圆角声明全部不生效。要么按字段渲染、要么删掉字段，避免制品作者误以为可调。
B. **静态文案与数据一致性风险**：综合页创新班入口副标题「25 个班」（`views.json:3524`）与班车「首班/末班/共 N 班」（`:3550`、`:3587`）都是手写常量，当前与 `flows.json` 数据（25 班、7/8 班）吻合，但数据变动时不会自动跟随（基准为运行时计算）。
C. **`test/ui_alignment_audit_hub_innovation_test.dart` 锁定 0.1.77 的差距快照**：`:11-12` 把夹具写死为 `.../0.1.77/views.json`，`:162-203`（H-03/H-20 横幅为蓝卡）、`:252-259`（I-04 无招生简章卡）、`:261-289`（innovationDetail `bottomNav=false`、`bottom=24`）断言的正是旧版的偏差。0.1.95 已修复三处（banner warning 橙、招生简章卡回归、`bottomNav:true`+`bottom:32`），因此该文件现在是「绿但过期」——它证明 0.1.77 的差距，不能作为 0.1.95 已达标的证据，也不会因 0.1.95 修复而变红。建议随 `.96` 一并重新锚定并把断言翻转为期望值。

## 本轮实跑的测试（真实输出尾部）

```
cd 'C:\Users\876762330\Desktop\projects\gridnova-campus'
flutter test --no-pub test/declarative_group_article_test.dart test/ui_alignment_audit_hub_innovation_test.dart \
  test/declarative_manage_test.dart test/hub_preferences_test.dart

00:02 +15: .../test/ui_alignment_audit_hub_innovation_test.dart: A-20 实测差距：登录 sheet 发送按钮整行宽 316 独占一行
00:02 +16: .../test/ui_alignment_audit_hub_innovation_test.dart: (tearDownAll)
00:02 +16: All tests passed!

exit code: 0
```

```
flutter test --no-pub test/plugin_system_back_test.dart test/regression_test.dart
00:01 +36: .../test/plugin_system_back_test.dart: 弹窗打开时系统返回优先关闭弹窗，隐藏 TickerMode 不拦截
00:01 +37: All tests passed!

exit code: 0
```

```
flutter analyze --no-pub lib test
Analyzing 2 items...
No issues found! (ran in 3.4s)

exit code: 0
```
