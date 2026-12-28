# 模块 L 证据复核（校历，24 条）

复核日期：2026-12-29。只读审计，未改 `lib/`、`third_party/`、`docs/`、`test/`。

## 阅读方式与前提交代

- 矩阵里 L 模块的证据路径 `lib/ui/calendar_page.dart`（770 行）与 `lib/core/campus_time.dart:290-401`
  （内置学期 / `swustHolidays` / `holidayOf`）在当前工作树中**均已不存在**：`lib/ui/calendar_page.dart`
  已被声明式校历页取代，`lib/core/campus_time.dart` 现在只剩作息表（266 行，无任何学期/节假日常量）。
  现行实现分两处：宿主算子 `lib/plugins/runtime/calendar_metrics.dart` + 渲染器
  `lib/plugins/runtime/declarative_page.dart` 里的 `_V2CalendarView`，以及插件制品 0.1.95。
- 基准侧用 `git show v5.1.1:lib/ui/calendar_page.dart`、`git show v5.1.1:lib/core/campus_time.dart` 导出到
  `.tmp/baseline/` 逐条对照。
- 下文 `views.json:<行>`、`flows.json:<行>` 均指
  `third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2/0.1.95/` 下同名文件。
- 统计：**upgrade 18 / host-gap 5 / plugin-gap 5**（其中 4 条为 `host-gap + plugin-gap` 双缺口，两侧各计一次，条目总数 24）。

## 实跑测试（与模块 C 同批）

```
flutter test --no-pub test/calendar_ops_test.dart test/calendar_sync_test.dart \
  test/calendar_write_op_test.dart test/declarative_calendar_mark_labels_test.dart \
  test/school_profile_registry_test.dart test/school_profile_plugin_lifecycle_test.dart
```

真实输出末几行（整批 16 个文件合并跑，末尾 6 行）：

```
00:05 +83: .../test/declarative_grouped_collection_controls_test.dart: showControls:false 隐藏两层过滤、保留组头合计与初始展开
00:05 +84: .../test/declarative_grouped_collection_controls_test.dart: showControls:false 且无任何分组时保留空态文案
00:05 +85: .../test/declarative_grouped_collection_controls_test.dart: 320dp 窄屏下超长组名省略而不溢出
00:05 +86: .../test/declarative_grouped_collection_controls_test.dart: showControls:false 一律按 defaultDimension 分组，忽略残留维度切换与筛选
00:05 +87: .../test/declarative_grouped_collection_controls_test.dart: 维度分段、筛选 chips 与组头暴露可访问语义状态
00:05 +88: All tests passed!
```

（另跑 `flutter analyze --no-pub lib test` → `No issues found! (ran in 3.4s)`）

## L-01 [host-gap]
- 判定：标题已是「校历」（0.1.18 的「完整校历」已改）、`titleSize:19`、列表内边距 16/8/16/32 都对；**内容限宽 760 仍无实现**（渲染器无页面级宽度约束，与 C-02 同一处缺口）。
- 证据：`views.json:3953`（`title`）、`:3963-3967`（根 column gap 20）、`:4319-4325`（`onLoad`/`titleSize:19`/`listPadding{16,8,16,32}`）；`declarative_page.dart` 无 760/ContentClamp。基准：`git show v5.1.1:lib/ui/calendar_page.dart:28-73`。
- 修复点：同 C-02（页面级 `contentMaxWidth`：`declarative_views_v2.dart` 解析 + `declarative_page.dart` 包裹）。期望：校历正文最宽 760。建议断言：1024dp 窗口下正文 RenderBox 宽 == 760；360dp 下 == 可用宽。

## L-02 [upgrade]
- 判定：四区块顺序与基准一致：学期列表 → 月历 → 放假安排 → 我的日程（后两块 `when` 门控）。
- 证据：`views.json:3963-4317`（根 column children 顺序：学期日期行 → `termList` → 月历 column → `when hasUpcomingHolidays` → `when hasCalendarEvents`）。基准：`git show v5.1.1:lib/ui/calendar_page.dart:74-99`。

## L-03 [upgrade]
- 判定：先列已同步学期再补内置未同步项、按开学日倒序、空列表不渲染。
- 证据：`lib/plugins/runtime/calendar_metrics.dart:71-79`（两次 `add()` 后按 `startDate` 倒序）、`:40-44`（空 id / 无 startDate 直接丢弃）；视图 `hideWhenEmpty:true`（`views.json:3997`）。测试 `test/calendar_ops_test.dart`「computeSemesterOverview 合并同步与内置学期并标注当前/未同步」（实跑通过）。

## L-04 [upgrade]
- 判定：`2026-2027-1 → 2026-2027学年第一学期`，序号 1/2/3 → 一/二/三，非法 id 原样返回。
- 证据：`calendar_metrics.dart:16-23`（`parts.length < 3` 返回原 id；序号越界时用 `parts[2]`）。基准：`git show v5.1.1:lib/ui/calendar_page.dart:202-210`（逐行同构）。

## L-05 [upgrade]
- 判定：日期短格式 `M/d`。
- 证据：`calendar_metrics.dart:14`（`'${date.month}/${date.day}'`）、`:57-58`（`startShort`/`endShort`）。测试 `test/calendar_ops_test.dart` 断言 `8/30`、`1/16`、`9/1`、`1/18` 四个短日期（实跑通过）。

## L-06 [plugin-gap]
- 判定：圆角 12、当前学期 accent 边框、「当前」accent /「进行中」success 标签、右箭头都在；**学期行图标 tone 固定 `neutral`，基准是「当前学期 accent、其余 textSecondary」**。
- 证据：`views.json:4005-4035`（`tap` radius 12 + `panel radius 12 borderToneField:'borderTone'` + `icon name:'eventNote' size:17 tone:'neutral'`）；`flows.json:3101-3109`（`borderTone` 按 `isActive` 映射 accent/neutral）。基准：`git show v5.1.1:lib/ui/calendar_page.dart:247-251`（`isActive ? accent : textSecondary`）。
- 修复点：`views.json:4031-4035` 图标改 `tone` 为字段引用 `iconTone`；`flows.json:3075-3110` 的 `terms77` 增 `iconTone`（`isActive?accent:muted`）。期望：当前学期图标跟随 accent。建议断言：`isActive=true` 行图标 tone == accent，其余 == muted。

## L-07 [upgrade]
- 判定：副标题「[未同步 · ]M/d 开学 · 共 N 周 · M/d 结束」，结束日 = 开学日 + 周数×7-1，与基准逐字一致。
- 证据：`calendar_metrics.dart:50-52`（`end = startDay + weeks*7-1`）、`:64-66`（副标题模板）。基准：`git show v5.1.1:lib/ui/calendar_page.dart:225, 280-293`。

## L-08 [upgrade]
- 判定：点击学期行把月历跳到该学期开学月。
- 证据：`views.json:4005-4011`（`tap action:'pickMonth'` + `seed:{calendarMonth:'startMonth'}`）；`startMonth` 由 `calendar_metrics.dart:67` 输出；`pickMonth` action 声明在 `views.json:3957`。基准：`git show v5.1.1:lib/ui/calendar_page.dart:79-81, 231-235`。

## L-09 [upgrade]
- 判定：以周一为周首、`leading = weekday-1`、天数取次月 0 日、7 列自然得到 `ceil((lead+days)/7)` 行、越界用空盒占位（等价 null 占位）。
- 证据：`declarative_page.dart:3825-3843`（`firstDay.weekday - 1`、`DateTime(y, m+1, 0).day`、`SizedBox.shrink()` 前导）、`:4011-4017`（`crossAxisCount: 7`）。基准：`git show v5.1.1:lib/ui/calendar_page.dart:350-356, 409-431`。

## L-10 [upgrade]
- 判定：「月历」标签、左右箭头、「YYYY 年 M 月」、月份前后切换齐备（0.1.18 缺的「月历」标签已补）。
- 证据：`views.json:4110-4121`（`styledText '月历'` + `calendar month:'{{calendarMonth}}'`）；`declarative_page.dart:3972-3993`（`chevron_left/right` + `'$_year 年 $_month 月'`）、`:3797-3804`（`_shift`）。基准：`git show v5.1.1:lib/ui/calendar_page.dart:361-379`。

## L-11 [upgrade]
- 判定：星期表头「一」…「日」。
- 证据：`declarative_page.dart:3995-4009`（`const ['一','二','三','四','五','六','日']` + 居中 12px）。基准：`git show v5.1.1:lib/ui/calendar_page.dart:390-407`。

## L-12 [upgrade]
- 判定：日格高 40；今日 accent 圆底白字；节假日 danger 13% 圆底 + 粗体字；普通日次要色。
- 证据：`declarative_page.dart:4016`（`mainAxisExtent: markLabels ? 40 : 44`，校历节点已开 markLabels）、`:3880-3907`（26×26 圆：今日 primary 底 + 白字 w700；有休标 → `markColor@13%` 底 + `markColor` 字 w700）、`:3939-3950`；danger 取色 `:3812-3813`（`scheme.error`）。基准：`git show v5.1.1:lib/ui/calendar_page.dart:435-482`。残差：基准普通日 `textSecondary`，当前 `scheme.onSurfaceVariant`（同一语义 token）。

## L-13 [upgrade]
- 判定：「休」角标已实现——固定 10px 底部槽位 + 8px w600 danger 字，非节假日留同高占位；第十八轮判「缺失」的前提（宿主无该节点参数、`lib/` 无「休」）已不成立。
- 证据：`views.json:4116-4120`（`markLabels: true`）；`declarative_page.dart:3922-3951`（`SizedBox(height:10)` + `fontSize:8, fontWeight:w600, color: markColor`；无标签但有 tone 画 5px 圆点；两者都无则空槽）；制品 `flows.json:3119-3259`（`holidayMarks86` 逐日 `{date,tone:'danger',label:'休'}` → `saveAs:'calendarMarks'`）。基准：`git show v5.1.1:lib/ui/calendar_page.dart:483-495`。残差：① `marks` 是静态日期表（见 L-23），不随 `holidays` 联动；② 矩阵提到的 `verify_v2_0_1_86_calendar_mark_labels.dart` 里钉 `kHostProtocolVersion == '1.22.0'` 的过期断言仍在该文件历史里（本批未跑该文件，本轮跑的是 `test/declarative_calendar_mark_labels_test.dart` 2/2 通过）；「休」在 1.3× 字号下的等高仍无设备记录。

## L-14 [upgrade]
- 判定：今日按年月日完全相等判定。
- 证据：`declarative_page.dart:3828-3832`（`todayKey = yyyy-MM-dd`）、`:3844-3854`（`dateKey == todayKey`）。基准：`git show v5.1.1:lib/ui/calendar_page.dart:500-503`。

## L-15 [upgrade]
- 判定：仅保留结束日 ≥ 今天、按开始日升序、最多 8 条；有「放假安排」标签；无未来假期整块不渲染。
- 证据：`calendar_metrics.dart:128-144`（`!end.isBefore(today)` + `sort(start)` + `take(8)`）；`views.json:4124-4144`（`when hasUpcomingHolidays` + `'放假安排'` + `hideWhenEmpty`）；`hasUpcomingHolidays` 由 `flows.json:3261-3265`（`count_list` + `saveNonEmptyAs`）产出。测试 `test/calendar_ops_test.dart`「computeHolidayOverview 生成放假日标记与未来假期列表」（实跑通过）。

## L-16 [upgrade]
- 判定：说明文案与基准逐字一致，位置在放假列表之后（同区块最后一行）。
- 证据：`views.json:4186-4191`（`只列放假，不列补班——学校学生不调休，教职工的补班日学生照常放假。`）。基准：`git show v5.1.1:lib/ui/calendar_page.dart:532-543`。残差：基准外层是 GlassCard，当前是裸 column。

## L-17 [upgrade]
- 判定：「休」标签 + 假期名 + 右侧「日期 · N 天」，跨年带 `yyyy/`、多天 `M/D–M/D`。
- 证据：`views.json:4160-4179`（`tag label:'休' tone:'danger'` + `{{rangeText}} · {{daysText}}`）；`calendar_metrics.dart:133-143`（跨年前缀 + `–` + `'$days 天'`）。基准：`git show v5.1.1:lib/ui/calendar_page.dart:549-611`。

## L-18 [upgrade]
- 判定：仅 `calendarEvents` 非空时显示；有「我的日程」标签；按开始时间升序、最多 10 条。
- 证据：`views.json:4196-4216`（`when hasCalendarEvents` + `'我的日程'` + `bind:'calendarEventTop10'`）；`flows.json:3680-3701`（`sort_list` by `sortDate` asc/missing last/dateTime + `limit_list max:10`）、`:3702-3705`（`count_list` → `hasCalendarEvents`）。基准：`git show v5.1.1:lib/ui/calendar_page.dart:95-98, 615-652`。

## L-19 [host-gap + plugin-gap]
- 判定：副行「@地点 · 提醒文案」拼接与四档提醒文案都成立；**铃铛图标缺**——视图用了 `schedule`，宿主图标集也没有铃铛可换。
- 证据：`views.json:4256-4294`（`when subLine84 != ''`，其中 `when reminderText != ''` 时渲染 `icon name:'schedule' size:12 tone:'muted'`）；文案枚举 `flows.json:3348-3607`（准时提醒 / 提前 N 分钟 / 整点提前 N 小时 / 提前 NhMm）；拼接 `flows.json:3643-3662`（`@{{location}}` + `· {{reminderText}}`，无地点时正则去掉前导「· 」）。基准：`git show v5.1.1:lib/ui/calendar_page.dart:620-642, 682-705`。
- 修复点（宿主）：`declarative_views_v2.dart:775-827` 加 `'notifications'`，`declarative_page.dart:4984-4995` 加 `'notifications' => Icons.notifications_outlined`。建议断言：解析 `notifications` 不抛 `VIEW_INVALID`、渲染取到铃铛。
- 修复点（插件）：`views.json:4276-4280` 图标名改 `notifications`。建议断言：`reminderText='提前 30 分钟'` → 出现铃铛且副行含「 · 提前 30 分钟」；`reminderText=''` → 铃铛数 0。

## L-20 [host-gap + plugin-gap]
- 判定：右侧「M/D HH:mm–HH:mm」与标题 13px 单行省略都对；**行首图标是 `event`，基准要 `event_available_rounded`**，宿主图标集无对应名。
- 证据：`views.json:4236-4254`（`icon name:'event' size:15 tone:'accent'`、标题 13px maxLines 1）；`flows.json:3609-3613`（`timeRange84 = '{{dayText}} {{startHm}}–{{endHm}}'`）、`views.json:4297-4306`（右对齐 `{{timeRange84}}`）。基准：`git show v5.1.1:lib/ui/calendar_page.dart:653-726`。
- 修复点（宿主）：`declarative_views_v2.dart:775-827` 加 `'eventAvailable'`，`declarative_page.dart` 加 `'eventAvailable' => Icons.event_available_rounded`。建议断言：解析与渲染均成功。
- 修复点（插件）：`views.json:4238` 改 `eventAvailable`；另在 `flows.json:3609-3613` 补 `endHm` 为空的模板分支（现在会留「–」尾巴）。建议断言：`endHm==''` → 输出 `M/D HH:mm` 无尾随横线。

## L-21 [upgrade]
- 判定：三项内置学期的开学日与周数与基准逐项一致；查表由 `semester_overview` 的 `builtin` 参数承接（`builtinTermOf` 的位置改由 flow 常量 + 算子完成）。
- 证据：`flows.json:3043-3062`（2026-2027-1 = 2026-08-31/20 周、2026-2027-2 = 2027-02-22/20 周、2027-2028-1 = 2027-08-30/20 周）；`calendar_metrics.dart:30-85`（`builtin` 走 `synced:false`）。基准：`git show v5.1.1:lib/core/campus_time.dart:304-316`。

## L-22 [upgrade]
- 判定：9 条法定节假日与基准逐项一致（只记放假不记补班）。
- 证据：`flows.json:2990-3041`（9 项 `{name,start,end}`）。基准：`git show v5.1.1:lib/core/campus_time.dart:343-392`。测试 `test/calendar_ops_test.dart`（节假日区间断言，实跑通过）。

## L-23 [host-gap + plugin-gap]
- 判定：日期命中判定存在（规范化到年月日 + 闭区间），**但不返回命中的假期对象；且视图消费的是插件里另一份静态日期表**，两处各自维护。
- 证据：`calendar_metrics.dart:107-127`（逐日闭区间判定 → 只产出 `{date, tone:'danger'}`，无 name）；`flows.json:3119-3259`（`holidayMarks86` 硬编码 20+ 条 `{date,tone,label:'休'}` → `saveAs:'calendarMarks'`，**未使用** `holiday_overview` 的 `marks` 输出；`:3112-3118` 只用了 `upcoming`）。基准：`git show v5.1.1:lib/core/campus_time.dart:394-401`（`holidayOf` 返回 `SwustHoliday?`）。
- 修复点（宿主）：`computeHolidayOverview` 给每条 mark 补命中假期名（`name`）并支持调用方传入展示 `label`。期望：marks 自带假期名。建议断言：跨两天假期 → 两天 mark 都带同一 name；无假期日不产 mark。
- 修复点（插件）：删掉 `flows.json:3119-3259` 静态表，在 `flows.json:3112-3118` 给 `holiday_overview` 加 `saveMarksAs:'calendarMarks'`（并向宿主请求 `label:'休'`）。期望：校历只有一份节假日数据。建议断言：改 `holidays` 常量后月历标记随之变化。

## L-24 [host-gap + plugin-gap]
- 判定：宿主 `SchoolProfile` 已有强类型 `calendar: Map<String, SchoolTermDate>` 与 `holidays: List<SchoolHoliday>`（含校验与 round-trip），**但插件 `refreshCalendar` 仍用 `hset`/`bset` 写死常量，且宿主快照没有把注册表的校历/假期暴露给 flow**。
- 证据：`lib/school/school_profile.dart:161-198`（`SchoolTermDate` 字段与日期有效性校验）、`:200-234`（`SchoolHoliday` 与 `end >= start` 校验）、`:539-606`（解析）、`:648-653`（`toJson`）；测试 `test/school_profile_registry_test.dart`「学校档案覆盖 A-43 全部字段并可无损序列化」「学校档案拒绝未知字段、非法来源和越界日期」（实跑通过）。制品 `flows.json:2990-3062`（`hset`/`bset` 常量）；`lib/plugins/runtime/plugin_data_snapshot.dart` grep `calendar|holidays` 无命中。基准：`git show v5.1.1:lib/school/school_profile.dart:509-669`、`swust_school.dart:53-60`。
- 修复点（宿主）：`plugin_data_snapshot.dart` 增 `schoolCalendar`/`schoolHolidays` 投影（来自 `SchoolProfile` 注册表、按来源隔离，缺省空数组），并在 `declarative_flow_parse_part.dart` 变量白名单放行。期望：插件可声明式读到注册表校历与假期，不再内置学校数据。建议断言：注册表注入 1 学期 + 1 假期 → 快照出现对应键；未注册来源 → 空数组不报错。
- 修复点（插件）：`flows.json:2990-3062` 去掉 `hset`/`bset`，改读 `schoolHolidays`/`schoolCalendar` 并喂给 `holiday_overview`/`semester_overview`。期望：学校数据只在 profile 资产维护一份。建议断言：替换 profile 里的开学日 → 学期行副标题随之变化。
