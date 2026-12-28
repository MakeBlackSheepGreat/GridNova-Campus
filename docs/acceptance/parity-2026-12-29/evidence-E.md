# 模块 E（考试，40 条） 逐条对齐复核（parity-ge）

> 只读审计：未改 `lib/`、`third_party/`、`docs/`、`test/`，只新增本文件。
> 基准 = `git tag v5.1.1`（`git show v5.1.1:lib/ui/grades_page.dart` 1541 行 / `v5.1.1:lib/ui/exams_page.dart` 802 行 / `grade_analytics.dart` / `lib/ui/state/grade_exam_queries.dart`）。
> 现役制品 = 插件 `0.1.95`（`views.json` 7656 行、`flows.json`）；宿主 = 当前工作树 `lib/`。
> 判定口径：以**今天的代码/制品**是否满足基准描述为准（不以设备截图为准）。
> 统计：upgrade 29 / host-gap 5 / plugin-gap 2 / host-gap+plugin-gap 4

## 模块 E · 考试（40 条）

## E-01 [upgrade]
- 判定：只在 `upcoming` 相位里按开始时间升序取第一场。
- 证据：`lib/plugins/runtime/exam_metrics.dart:176-179`（`rows.where(phase=='upcoming')..sort(_compareAsc)` 后取 `first`；`sortKey = startsAt ?? date`，而 `startsAt == null` 的相位恒为 `pending`，故等价按 `startsAt` 升序）。基准 `v5.1.1:lib/ui/exams_page.dart:20-25`。

## E-02 [upgrade]
- 判定：年月日任一不同即置 `examDateChanged`，视图以「改期」入口消费。
- 证据：`lib/plugins/runtime/plugin_data_snapshot.dart:267-273`（逐项比较 year/month/day）；`0.1.95/views.json:1305-1318`（`when examDateChanged varEquals true` → `dialog label 改期`）。测试 `test/plugin_snapshot_exam_date_test.dart` 本轮通过。基准 `exams_page.dart:27-35`。

## E-03 [host-gap + plugin-gap]
- 判定：空态图标与两段文案完全一致，按钮落点仍是认证页而非设置页（与 G-06 同一根因）。
- 证据：`0.1.95/views.json:1042-1064`（`icon eventNote` → 宿主映射 `event_note_outlined`，`lib/plugins/runtime/declarative_page.dart:4973`；标题/说明原文；`button 手机号登录 / 同步 action openAuth`）。基准 `exams_page.dart:220-228`（`Icons.event_note_outlined`、`goToTab(kSettingsTab)`）。
- 修复点：同 G-06（宿主补 `openSettings` 动作、插件改绑）。

## E-04 [upgrade]
- 判定：首项「全部考试」+ 有考试学期 + 失效回退全部三项都在。
- 证据：`lib/plugins/runtime/exam_metrics.dart:125-152`（`semesterOptions` 首项 `全部考试`；`resolvedScope` 不在集合内则清空）；`0.1.95/views.json:1113-1122`（`select bind examSemesterOptions action setExamSemester`）。基准 `exams_page.dart:230-245`、`grade_exam_queries.dart:77-86`。

## E-05 [upgrade]
- 判定：四相位分组、已结束倒序、其余正序、无日期落最后、最近一场从「即将开始」移除，全部在算子内实现。
- 证据：`lib/plugins/runtime/exam_metrics.dart:260-267`（按 `ongoing/upcoming/pending/finished` 顺序，`finished` 用 `_compareDesc`，`upcoming` 跳过 `next`）、`:75-99`（空日期排最后）。测试 `test/exam_phase_test.dart`（4 例）与 `test/credit_exam_metrics_test.dart`「exam_overview 复现 v5.1.1 考试分组、下一场与展示文案」本轮通过。基准 `exams_page.dart:247-269`。

## E-06 [upgrade]
- 判定：四个分组标签原文一致（算子侧标签表 + 视图侧四个分组标题）。
- 证据：`exam_metrics.dart:101-106`（`进行中/即将开始/时间待确认/已结束`）；`0.1.95/views.json:1832/2256/2680/3104`（四组标题原文）。基准 `exams_page.dart:270-275`。

## E-07 [upgrade]
- 判定：分组标题为「标签 · 数量」且空组不渲染。
- 证据：`0.1.95/views.json:1829-1838`（`进行中 · {{count}}` + `hideWhenEmpty: true`）、`:2253-2260`、`:2677-2684`、`:3101-3108`；`count` 由宿主集合作用域注入（`declarative_page.dart:1888-1893`）。基准 `exams_page.dart:335-345`。

## E-08 [host-gap + plugin-gap]
- 判定：考试分段目前只有「同步考试」按钮，页面级下拉仍绑成绩同步，且下拉刷新没有总开关门控、也不弹验证码。
- 证据：`0.1.95/views.json:1066-1073`、`:1101-1110`（两处 `button 同步考试 action syncExamsLight`）；页面级 `pullRefreshAction: gradesSync`（`:3155`，考试分段共享同一页面与同一 `RefreshIndicator`，宿主 `declarative_page.dart:245-279`）。基准 `exams_page.dart:277-285`（`SyncScope.exams` + `showCaptchaDialog`）。
- 修复点（host-gap）：`declarative_page.dart` 让 `segmented`（或 `when segment`）能声明各自 `pullRefreshAction`（当前只有页面级一个），并把 `lib/ui/external_plugin_page.dart:466-473` 的 `_runPullRefresh` 接上 `AppState.pullToRefresh` —— 期望考试分段下拉跑考试同步、总开关关闭时不下拉；建议断言：分段 1 下拉派发的动作 id 为考试同步动作，且关闭设置时无派发。
- 修复点（plugin-gap）：`0.1.95/flows.json` 的 `syncExamsLight`（`:15766`）补宿主 `captcha` 操作（同 G-04）；`views.json` 声明分段级下拉动作。需 `.96`。

## E-09 [plugin-gap]
- 判定：左右与顶部内边距对齐 `pagePadding / 8 / pagePadding`，底部同样多出 8。
- 证据：同 G-05（`0.1.95/views.json:3148-3154` + `declarative_page.dart:256-263`）。基准 `exams_page.dart:286-294`（第四参为 `bottomPad`）。
- 修复点：同 G-05。

## E-10 [host-gap + plugin-gap]
- 判定：学期选择器与成绩页同款可用，但「切换学期」被渲染成输入框浮动标签而不是 tooltip，触发器也没有日历图标与 11 圆角。
- 证据：`0.1.95/views.json:1113-1122`（`select label 切换学期`，无 `icon`）；宿主非紧凑分支把 `label` 交给 `InputDecoration.labelText`（`declarative_page.dart:3432-3438`）。基准 `exams_page.dart:296-301, 473-569`（`tooltip 切换学期`、`Icons.calendar_month_rounded`、触发器 11 / 菜单 13）。
- 修复点（host-gap）：同 G-17（`select` 增 tooltip/圆角/勾选）。
- 修复点（plugin-gap）：`views.json:1114-1121` 给该 `select` 补 `"icon": "event"`，待宿主支持 tooltip 后把 `label` 语义迁移过去。需 `.96`。

## E-11 [host-gap + plugin-gap]
- 判定：失效任务卡的结构与文案齐备，但图标是 `event` 而非 `event_busy_outlined`，删除按钮也没有 tooltip。
- 证据：`0.1.95/views.json:1145-1150`（`icon event`）、`:1155-1165`（`{{title}} · 考试安排已取消或已移除` + `请确认是否还需要这项复习任务。`）、`:1167-1176`（`button label 删除 icon close`）。宿主图标表无 `eventBusy`（`declarative_page.dart:4957-5007`），`V2ButtonSpec` 无 tooltip 字段（`declarative_views_v2.dart:411-436`）。基准 `exams_page.dart:303-319`（`Icons.event_busy_outlined` + `IconButton(tooltip: '删除复习任务')`）。
- 修复点（host-gap）：`_v2IconData` 增 `eventBusy`；`V2ButtonSpec` 增 `tooltip`（或复用 `altLabel` 语义）—— 期望删除按钮 hover/长按有「删除复习任务」；建议断言：按钮外层的 `Tooltip.message == '删除复习任务'`。
- 修复点（plugin-gap）：`views.json:1147` 改 `eventBusy`，删除按钮补 tooltip 参数。需 `.96`。

## E-12 [upgrade]（2026-12-29 更正：原判 plugin-gap 属误读）
- 判定：**已具备**。面板声明了 `tone: primary`，渲染即 `primaryContainer@0.72`，与基准一致。
- 更正依据：`0.1.96` 构建校核时实测 `0.1.95/views.json:1406` 有 `"tone": "primary"`（`tone`/`radius:16`/`padding:14`/`gap:4` 写在 `children` **之后**，全文 `"tone": "primary"` 仅此一处且正是该面板）；原先只读了 `:1186-1187` 的对象头两行。
- 真渲染断言：`tools/verify_v2_0_1_96_parity.dart` V96/9 取该面板祖先 `Container` 的 `BoxDecoration.color`，等于 `primaryContainer.withValues(alpha: 0.72)` 且不等于 `surfaceContainer`（2026-12-29 实测通过）。
- 证据：`0.1.95/views.json:1186-1187`（`{"type": "panel", "children": [...]}`，无 `tone` → 渲染默认 `surface`，见 `declarative_page.dart:1635-1638`）、`:1192-1211`（`pushPinOutlined` + 文案 + `{{nextExamCountdown}}`）。基准 `exams_page.dart:372-393`（`Card(color: primaryContainer)`）。
- 修复点（plugin-gap）：`views.json:1186` 增 `"tone": "primary"`（宿主 `primary` 分支即 `primaryContainer`：`declarative_page.dart:1615-1618`）—— 期望卡片主色底；建议断言：该面板 `decoration.color` 等于 `colorScheme.primaryContainer.withValues(alpha: 0.72)`。需 `.96`。说明：本条原评级为「已具备」，按现役制品应回退为部分。

## E-13 [upgrade]
- 判定：课程名 17px 单行、信息行单行拼接、学期行按字段守卫三项与基准一致。
- 证据：`0.1.95/views.json:1214-1221`（17px、`maxLines 1`）、`:1222-1229`（`{{nextExamDetail}}`）、`:1230-1243`（`when nextExamSemesterLine varNotEquals ""`）；数据 `exam_metrics.dart:212-217`（` · ` 拼接）、`:254-256`（`学期名 · 第 N 周`）。基准 `exams_page.dart:394-409`。

## E-14 [host-gap]
- 判定：完成态/未完成图标、文本、待完成、改期四项都在，删除按钮缺 tooltip，且完成态图标是 outline 变体。
- 证据：`0.1.95/views.json:1262-1287`（`when completed` → `checkCircle` / `menuBook`）、`:1289-1292`（`{{title}} · {{startShort}}`）、`:1293-1304`（`待完成`）、`:1305-1318`（`改期`）、`:1355-1362` 附近（`button 删除`，无 tooltip）。宿主 `checkCircle → Icons.check_circle_outline_rounded`（`declarative_page.dart:4961`），`V2ButtonSpec` 无 tooltip。基准 `exams_page.dart:411-441`（`Icons.check_circle`、`IconButton(tooltip: '删除复习任务')`）。
- 修复点（host-gap）：图标表增 `checkCircleFilled`（`Icons.check_circle`）+ `V2ButtonSpec.tooltip` —— 期望完成态实心勾、删除按钮有 tooltip；建议断言：完成态 `Icon.icon == Icons.check_circle`、删除按钮 `Tooltip.message == '删除复习任务'`。

## E-15 [host-gap]
- 判定：文案与「已有任务时切换再加一项」都实现了，但基准的 `add_task_rounded` 图标无处可放。
- 证据：`0.1.95/views.json:1368-1404`（`dialog label 安排复习 altLabel 再加一项 altWhen hasReviewTasks`）；宿主 `declarative_page.dart:2237-2243`（纯文字 `OutlinedButton`），`V2DialogSpec` 无 `icon`。基准 `exams_page.dart:442-449`（`TextButton.icon(Icons.add_task_rounded)`）。
- 修复点（host-gap）：同 G-32（`V2DialogSpec.icon` + 图标表补 `addTask`）。

## E-16 [upgrade]
- 判定：三档倒计时与「时间待确认」兜底同函数实现，分钟/小时/自然日判定顺序一致。
- 证据：`exam_metrics.dart:49-60`（`start == null → 时间待确认`；`<60 → 分钟`；`<1440 → 小时`；否则按日期差 → 天）。测试 `test/credit_exam_metrics_test.dart`「exam_overview …展示文案」本轮通过。基准 `exams_page.dart:455-461`。

## E-17 [upgrade]
- 判定：日期格式 `M月D日` 一致。
- 证据：`exam_metrics.dart:204`（`'${date.month}月${date.day}日'`）。基准 `exams_page.dart:463`。

## E-18 [upgrade]
- 判定：默认复习日期＝考试日前 3 天并夹在当前日期下限，选择器上下界与 helpText 齐备。
- 证据：`0.1.95/flows.json:1260-1268`（`date_math offsetDays: -3 clampMinToday: true` → `reviewDefaultDate`）；`0.1.95/views.json:1369-1384`（`help 选择复习日期`、`min {{todayDate}}`、`max {{nextExamDate}}`）。基准 `exams_page.dart:75-90`。

## E-19 [upgrade]
- 判定：同一天已有未完成复习任务时拦截并给出原文提示。
- 证据：`0.1.95/flows.json` 的 `addReview`（`:1745` 起）含重复守卫断言，提示文案「这场考试当天已有待完成的复习任务」。基准 `exams_page.dart:91-103`。测试 `verify_v2_0_1_80_exam_duration.dart` V80/3（历史，本轮未跑）。

## E-20 [upgrade]
- 判定：复习时间默认 19:00，选择早于当前时间被宿主校验拦截。
- 证据：`0.1.95/views.json:1385-1391`（`keyboard time`、`default 19:00`）；宿主时间校验 `declarative_page.dart:4762-4765`。基准 `exams_page.dart:104-121`。

## E-21 [upgrade]
- 判定：时长做成结构量（90 分钟由 `date_calc` 推导），标题、关联考试、成功/失败文案保留。
- 证据：`0.1.95/flows.json:1798-1802`（`reviewEndCalc`：`op date_calc`、`offsetMinutes 90`）；`0.1.95/views.json:1393-1403`（`title 安排复习`、`successMessage 复习任务已添加`）；失败文案「保存失败，请检查所选时间」在同流程内。基准 `exams_page.dart:122-132`。

## E-22 [upgrade]
- 判定：改期回填、今日至考试日的夹取、只更新开始时刻而保留时长，均由宿主桥接保证。
- 证据：`0.1.95/views.json:1311-1338`（`rescheduleReview` + `help 重新安排复习日期` + `min {{todayDate}}` / `max {{nextExamDate}}`）；宿主 `lib/ui/external_plugin_page.dart:1409-1414`（缺 `endAt` 时按原时长补齐）。基准 `exams_page.dart:135-191`。

## E-23 [upgrade]
- 判定：页面 `tickSeconds = 60` 驱动每分钟刷新，隐藏路由暂停。
- 证据：`0.1.95/views.json:3125-3127`（`onLoad refresh` / `onTick refresh` / `tickSeconds 60`）；宿主 tick 生命周期 `lib/ui/external_plugin_page.dart:1650-1656` 附近（`TickerMode` 判定）。基准 `exams_page.dart:194-204`。

## E-24 [host-gap]
- 判定：日期块三段数据与配色字段都在，但卡片 15 圆角、日期块 10 圆角、左 14 内边距都落在宿主未实现的参数上。
- 证据：`0.1.95/views.json:1488-1494`（`panel radius 15 padding 10 paddingLeft 12 borderToneField dayTone52`）、`:1511-1517`（日期块 `radius 10`）、字体粗细/字号在 `:1700-1730` 段；宿主 `declarative_page.dart:1659-1671`（圆角恒 20、无 `paddingRight`）。基准 `exams_page.dart:612-670`（`radius 15`、`fromLTRB(14,12,12,12)`、日期块 `radius 10`、日期 14px w700 + `tabularFigures`）。
- 修复点（host-gap）：同 G-07 / G-52（panel 圆角 + `paddingRight`），另加 `styledText` 的 `tabularFigures`（同 G-12）。

## E-25 [upgrade]
- 判定：星期名映射表与基准同一张。
- 证据：`exam_metrics.dart:62-63`（`['周一' ... '周日'][weekday - 1]`）。基准 `exams_page.dart:798-801`。

## E-26 [upgrade]
- 判定：天数按自然日 0 点比较，跨零点算一天。
- 证据：`exam_metrics.dart:223-228`（`DateTime(y,m,d).difference(DateTime(y,m,d)).inDays`）。测试 `test/credit_exam_metrics_test.dart` 覆盖「明天＝1 天后」类断言。基准 `exams_page.dart:584-595`。

## E-27 [host-gap]
- 判定：紧凑行的图标、13px 单行、右侧「时间待定」与左 13 内距都对，只有圆角 11 不生效。
- 证据：`0.1.95/views.json:1426-1479`（`when dateShort varEquals ""` → `panel radius 11 padding 10 paddingLeft 13` + `icon schedule 14` + 13px + `时间待定`）；宿主圆角恒 20。基准 `exams_page.dart:602-609, 760-796`（`radius 11`、`horizontal 13 / vertical 10`）。
- 修复点（host-gap）：同 G-07 的 panel 圆角（`declarative_page.dart:1669`）。

## E-28 [host-gap]
- 判定：3 天内预警确实生效，但边框透明度是宿主固定的 26%，基准是 40%，且不可配。
- 证据：`0.1.95/views.json:1494`（`borderToneField dayTone52`）、`0.1.95/flows.json:538/730/922/1114`（`dayTone52`）；宿主 `declarative_page.dart:1647-1658`（`withValues(alpha: dark ? 0.45 : 0.26)`）。基准 `exams_page.dart:610-621`（`AppTheme.warning.withValues(alpha: 0.4)`）。
- 修复点（host-gap）：`V2PanelSpec` 增 `borderAlpha`（或按 tone 给 warning 单独 0.4）—— 期望 3 天内边框 40%；建议断言：3 天内卡片 `border.top.color.a ≈ 0.4`。

## E-29 [upgrade]
- 判定：三分支由哨兵字段互斥实现，文案与基准逐字一致。
- 证据：`0.1.95/views.json:1729-1743`（`startMark52 == ""` → `时间待定`）、`:1744-1757`（`endMark52 != ""` → `{{timeRange}}`）、`:1758-1768`（`startOnlyMark68 != ""` → `{{startTime}} 开始 · 结束待定`）。基准 `exams_page.dart:691-698`。

## E-30 [upgrade]
- 判定：批次非空时与时间同处一行渲染，空值不占位。
- 证据：`0.1.95/views.json:1615-1630`（`examBatchText52` 分支嵌在时间 `row` 内）。基准 `exams_page.dart:700-701`（同 `Wrap` 内）。

## E-31 [upgrade]
- 判定：地点行由 `location` 判空守卫，图标字形与基准相同，单行省略。
- 证据：`0.1.95/views.json:1785-1815`（`when location varNotEquals ""` → `icon place` + `placeLineText52` 单行）；宿主映射 `place → Icons.place_outlined`（`declarative_page.dart:4990`）；数据 `exam_metrics.dart:208-211`（`location · 座位 no`）。基准 `exams_page.dart:704-729`（`Icons.place_outlined` 12、11px 单行）。

## E-32 [upgrade]
- 判定：三态文案与「3 天内 warning」阈值由 `dayText` + `dayTone52` 分工实现，空值不再渲染空角标。
- 证据：`0.1.95/views.json:1496-1500`（`when dayText varNotEquals ""` 才渲染徽标）、`:1633-1641` 附近（`tag toneField dayTone52`）；数据 `exam_metrics.dart:218-229`（`进行中/今天/N 天后`）。基准 `exams_page.dart:733-753`。残留圆角 6 归 G-09 的宿主标签圆角缺陷。

## E-33 [upgrade]
- 判定：已结束卡的日期块灰底、标题次级色、无倒计时四项都由字段驱动。
- 证据：`0.1.95/views.json:1555-1560`（`toneField dateBgTone56`）、`:1461-1466`（`colorField titleTone56`）、`:1496-1499`（`dayText` 守卫使已结束不出徽标）；`0.1.95/flows.json:585/777/969/1161`（`dateBgTone56` finished → 灰）。基准 `exams_page.dart:630-632, 662-664, 681-683, 618`。

## E-34 [upgrade]
- 判定：考试按开始时间升序、缺失排最后。
- 证据：`0.1.95/flows.json:1234-1245`（`sort_list startsAtIso asc missing last kind dateTime`）+ `exam_metrics.dart:75-86`（`_compareAsc` 空值返回 1）。基准 `grade_exam_queries.dart:96-108`。

## E-35 [upgrade]
- 判定：范围为空返回全部考试，指定学期按 `semesterId` 过滤。
- 证据：`exam_metrics.dart:153-159`（`resolvedScope.isEmpty ? exams : where(semesterId == scope)`）。基准 `grade_exam_queries.dart:67-74`。

## E-36 [upgrade]
- 判定：`hasAnyExam` 直接取全量考试列表是否为空，并由视图作为空/非空门控。
- 证据：`exam_metrics.dart:276`（`'hasAnyExam': exams.isNotEmpty`）+ `0.1.95/views.json:1030-1033`、`:1080-1082`（两个分支都用它）。基准 `grade_exam_queries.dart:111`。

## E-37 [upgrade]
- 判定：21 天窗口用不闭区间取「晚于 now 且早于 now+21d」，再把 ongoing 并入。
- 证据：`0.1.95/flows.json:1198-1232`（`date_math offsetDays 21` → `filter_list afterVar/beforeVar inclusive:false` → `filter_list phase == ongoing` → `append_list`）、`:1247-1251`（计数）。基准 `grade_exam_queries.dart:114-122`。

## E-38 [upgrade]
- 判定：空/非空判定基于仓库全量考试（快照取 `examsFor(null)`）。
- 证据：`lib/plugins/runtime/plugin_data_snapshot.dart:13`（`state.examsFor(null)`）+ `exam_metrics.dart:276` + `0.1.95/views.json:1030-1082`。基准 `exams_page.dart:218-228`。

## E-39 [upgrade]
- 判定：v2 里考试是成绩页的一个分段，共用页面级 `listPadding`，不存在「嵌入时二次叠加底部留白」的问题（基准 `bottomPad` 参数的等价效果）。
- 证据：`0.1.95/views.json:1025-1029`（同页分段）+ `:3148-3154`（唯一 `listPadding`）+ 宿主 `declarative_page.dart:255-263`（只加一次 `bottomNavPadding`）。基准 `exams_page.dart:52-63`。

## E-40 [upgrade]
- 判定：现役也没有状态筛选控件，只有学期下拉与分组标题。
- 证据：`0.1.95/views.json:1113-1122`（仅学期 `select`）+ `:1829/2253/2677/3101`（四个分组标题），无状态筛选节点。基准 `exams_page.dart:248-275, 335-345`。


## 宿主根因汇总（跨模块，按影响行数排序）

| # | 根因 | 宿主定位 | 影响行 |
| --- | --- | --- | --- |
| 1 | `radius` / `searchRadius` / `tap.radius` 解析后渲染端从未使用，圆角恒为 `kCardRadius = 20` | 解析 `lib/plugins/runtime/declarative_views_v2.dart:41,666,1028,1971,2657,3119`；渲染 `declarative_page.dart:1669`（panel）、`:1848`（tag）、`:1951-1961`（搜索框）、`:3124`（折叠卡）、`:3503`（tap） | G-07、G-09、G-16、G-19、G-42、G-52、G-53、G-56、E-24、E-27、E-32、E-33 |
| 2 | 图标表缺 `insightsOutlined` / `eventBusy` / `addTask` / `calculate` | `declarative_page.dart:4957-5007` | G-06、G-32、E-11、E-15 |
| 3 | `select` 缺 tooltip / 触发器圆角 / 菜单圆角 / offset / 勾选加粗 | `declarative_views_v2.dart:382-409`；渲染 `declarative_page.dart:3327-3429`、`:3432-3438` | G-08、G-17、G-44、E-10 |
| 4 | `panel` 缺 `paddingRight` | `declarative_views_v2.dart:39-41`；渲染 `declarative_page.dart:1660-1665` | G-07、G-52、E-24 |
| 5 | `styledText` 缺 `letterSpacing` / `height` / `tabularFigures` | `declarative_views_v2.dart:55-74`；渲染 `declarative_page.dart:1689-1730` | G-12、G-55、E-24 |
| 6 | 声明式下拉未接 `pullToRefresh` 总开关；无分段级 `pullRefreshAction` | `lib/ui/external_plugin_page.dart:466-473`、`declarative_page.dart:245-279` | G-04、E-08 |
| 7 | `button` / `dialog` 无 `tooltip`，`dialog` 无 `icon` | `declarative_views_v2.dart:411-436,193-222`；渲染 `declarative_page.dart:2237-2243` | E-11、E-14、E-15、G-32 |
| 8 | `panel.borderToneField` 透明度固定 26%（基准预警 40%） | `declarative_page.dart:1647-1658` | E-28 |
| 9 | 宿主无「打开设置页」声明式动作 | `lib/ui/home_page.dart:28`；`declarative_page.dart:3121-3124` 的 `routes` | G-06、E-03 |

## 制品侧缺陷（改插件即可，但需 `.96`）

- **G-47**：`0.1.95/views.json:735` 的 `subtitle: "{{gradeDetailCountText}}"` 引用了制品里不存在的变量（flows 全文 0 命中），宿主对缺失变量返回空串 —— 明细标题行门数与「已隐藏」副标题实际为空。改 `共 {{filteredCount}} 门` 即可。
- **E-12**：`0.1.95/views.json:1186` 的「最近一场考试」面板无 `tone`，退化为默认 `surface`，丢了 `primaryContainer` 底色 —— 原「已具备」应回退。
- **G-05 / E-09**：`listPadding.bottom: 8` 与 `bottomNav: true` 叠加，底部比基准多 8。
- **G-53**：课程名未显式声明字号，落到宿主 `label` 的 13.5px（基准 14px）。

## 本轮实跑（真实输出末行）

```
# 第一批 5 个文件：grade_metrics_test / grade_parity_vectors_test / gpa_formula_test / exam_phase_test / credit_exam_metrics_test
00:01 +28: All tests passed!

# 第二批 14 个文件：gpa_projection_flow_test / gpa_ui_parity_test / grade_trial_projection_vectors_test / v511_gpa_projection_vectors_test / declarative_grade_visuals_test / declarative_trial_insights_ui_test / plugin_snapshot_exam_date_test / declarative_collapsible_count_test / declarative_bars_test / declarative_divider_node_test / declarative_text_scale_test / declarative_collection_search_test / declarative_row_main_axis_alignment_test / declarative_hero_tone_test / declarative_segment_bar_test
00:05 +82: All tests passed!
```

> 覆盖边界：这些测试覆盖算子与宿主渲染（前 5 条口径、趋势 4-5~4-9 向量、`exam_overview` 分组与倒计时、折叠计数、hero tone、分段栏），但**不覆盖**本报告列出的宿主缺口（`radius`、`select` 形态、`panel.paddingRight`、`styledText` 排版、下拉总开关），因此缺口在 110 条测试全通过的前提下依然存在。

