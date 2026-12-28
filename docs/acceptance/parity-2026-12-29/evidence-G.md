# 模块 G（成绩，60 条） 逐条对齐复核（parity-ge）

> 只读审计：未改 `lib/`、`third_party/`、`docs/`、`test/`，只新增本文件。
> 基准 = `git tag v5.1.1`（`git show v5.1.1:lib/ui/grades_page.dart` 1541 行 / `v5.1.1:lib/ui/exams_page.dart` 802 行 / `grade_analytics.dart` / `lib/ui/state/grade_exam_queries.dart`）。
> 现役制品 = 插件 `0.1.95`（`views.json` 7656 行、`flows.json`）；宿主 = 当前工作树 `lib/`。
> 判定口径：以**今天的代码/制品**是否满足基准描述为准（不以设备截图为准）。
> 统计：upgrade 46 / host-gap 9 / plugin-gap 2 / host-gap+plugin-gap 3

## 模块 G · 成绩（60 条）

## G-01 [upgrade]
- 判定：五分制满绩 5.0 的口径在算子、视图与试算三处一致，且被全区间测试锁住。
- 证据：`lib/plugins/runtime/grade_metrics.dart:20-27`（`(score / 10 - 5).clamp(0.0, 5.0)`）；`0.1.95/views.json:196`（`"/ 5.0"`）；试算边界 `lib/plugins/runtime/declarative_flow.dart:520-569`；测试 `test/gpa_formula_test.dart`（全区间逐点）与 `test/v511_gpa_projection_vectors_test.dart` 本轮通过。基准 `v5.1.1:lib/ui/grades_page.dart:30`（`kMaxGpa = 5.0`）。

## G-02 [upgrade]
- 判定：分段条文案、accent 底白字与 160ms 动画均由宿主 `segmented` 渲染，视图只声明选项。
- 证据：`0.1.95/views.json:22-30`（`options: ["成绩","考试"]`，`selected: 0`，`topInset: 4`）；渲染 `lib/plugins/runtime/declarative_page.dart:3195-3233`（`AnimatedContainer(duration: 160ms)`、选中 `scheme.primary` 底 + `onPrimary` 字）。

## G-03 [upgrade]
- 判定：考试分段复用同一渲染树且底部随页面 `listPadding.bottomNav` 让位底栏。
- 证据：`0.1.95/views.json:1025-1029`（`when segment gradesSegment equals 1`）；页面 `listPadding` 带 `bottomNav: true`（`views.json:3148-3154`）；宿主 `lib/plugins/runtime/declarative_page.dart:255-263`（`bottomNav` → `bottomNavPadding(context)`）。残差（底部多 8）见 G-05。

## G-04 [host-gap + plugin-gap]
- 判定：下拉确实已改为显式成绩同步，但缺「下拉刷新总开关」门控与真实验证码交互。
- 证据：`0.1.95/views.json:3155`（`pullRefreshAction: "gradesSync"`）、`:3156-3165`（`sourceSync.gradesSync` → `syncJwglxtGrades`，`enabledField: jwglxtEnabled`）；流程 `0.1.95/flows.json:16477`；宿主下拉执行 `lib/ui/external_plugin_page.dart:466-473`。
- 修复点（host-gap）：`lib/ui/external_plugin_page.dart` 的 `_runPullRefresh` + `lib/plugins/runtime/declarative_page.dart:245-253` 的 `pullEnabled` —— 期望读 `AppState.pullToRefresh`（现有设置 `lib/ui/state/app_state_ui_getters_part.dart:90`、`lib/data/app_settings.dart:349`）后短路；建议断言：设置关闭时下拉不派发动作、`pump` 后无 flow 运行记录。
- 修复点（plugin-gap）：`0.1.95/flows.json` 的 `syncJwglxtGrades`（`w78JwglxtCaptchaFlag` 分支 `:16557-16578` 只写 `captcha_jwglxt` 与提示文案）—— 期望改用宿主已注册的 `captcha` 操作（`lib/plugins/runtime/declarative_flow.dart:45`、解析 `lib/plugins/runtime/declarative_flow_parse_part.dart:692-700`、弹窗接线 `lib/ui/external_plugin_page.dart:608`），把用户输入拼进登录请求；需新版本 `.96`。建议断言：合成挑战下弹出验证码对话框且 `captcha_jwglxt` 为 false、空输入被拦截。

## G-05 [plugin-gap]
- 判定：左右与顶部内边距已对齐 16/8/16，底部比基准多出 8。
- 证据：`0.1.95/views.json:3148-3154`（`left 16 / top 8 / right 16 / bottom 8 / bottomNav true`）；宿主 `lib/plugins/runtime/declarative_page.dart:256-263`（`bottom = bottomNavPadding + listPadding.bottom`）。基准 `v5.1.1:grades_page.dart:217-222`（`EdgeInsets.fromLTRB(16, 8, 16, bottomNavPadding)`，无额外 8）。
- 修复点（plugin-gap）：`0.1.95/views.json` 的 `academics.listPadding.bottom` 改 `0`（或宿主在 `bottomNav: true` 时忽略 `bottom`）；建议断言：widget 测试取 `SingleChildScrollView.padding.bottom == bottomNavPadding(context)`。需 `.96`。

## G-06 [host-gap + plugin-gap]
- 判定：空态四要素文案与按钮齐备，但图标不是 `insights_outlined`、按钮落到认证页而非设置页。
- 证据：`0.1.95/views.json:47-51`（`icon name: menuBook`）、`:54-65`（标题/说明原文一致）、`:66-71`（`button 手机号登录 / 同步` + `action: openAuth`）；路由 `views.json:3123`（`openAuth → auth`）。基准 `v5.1.1:grades_page.dart:146-152`（`Icons.insights_outlined`、`goToTab(kSettingsTab)`）。
- 修复点（host-gap）：`lib/plugins/runtime/declarative_page.dart:4957-5007` 的 `_v2IconData` 增 `'insightsOutlined'`（并补 `eventBusy`/`addTask`/`calculate`，见 E-11/E-15/G-32）—— 期望映射到 `Icons.insights_outlined`；建议断言：`_v2IconData('insightsOutlined') == Icons.insights_outlined`。
- 修复点（plugin-gap）：`views.json:49` 改 `insightsOutlined`；`views.json:69` 需要「打开宿主设置页」的声明式动作（宿主目前只有插件内 `routes`，`lib/ui/home_page.dart:28` 的 `kSettingsTabId` 未暴露为动作）—— 期望新增宿主动作 `openSettings`，插件改绑；需 `.96`。

## G-07 [host-gap]
- 判定：hero 卡的渐变、圆角参数与内边距都已声明，但宿主把圆角写死 20、且不支持右内边距，18 与 16 两个值都不生效。
- 证据：`0.1.95/views.json:81-88`（`tone hero / gradient true / radius 18 / padding 12 / paddingLeft 16`）；宿主 `lib/plugins/runtime/declarative_page.dart:1659-1671`（`BorderRadius.circular(kCardRadius)`，`EdgeInsets.fromLTRB(paddingLeft, padding, padding, padding)`）；`kCardRadius = kRadius = 20`（`lib/ui/widgets/theme_page_kit.dart:25`、`lib/ui/theme.dart:23`）；`radius` 解析存在但从未被读 `declarative_views_v2.dart:41,1028`。基准 `v5.1.1:grades_page.dart:677-687`（`circular(18)`、`fromLTRB(16,12,16,12)`、`heroBorder`）。
- 修复点（host-gap）：`declarative_page.dart` 的 `V2PanelSpec` 分支改用 `BorderRadius.circular(node.radius)`，并给 `V2PanelSpec` 增 `paddingRight`（`declarative_views_v2.dart:32-53` + 解析）—— 期望 hero 卡渲染 18 圆角、右内边距 16；建议断言：`tester.widget<Container>(heroPanel).decoration` 的 `borderRadius == 18`、padding 右 16。

## G-08 [upgrade]
- 判定：统计卡首行就是学期选择器 + 累计徽标 + 隐藏开关，标题行内嵌结构成立。
- 证据：`0.1.95/views.json:90-149`（`row` 内 `select bind gradeSemesterOptions / action setGradeSemester`、`tag 累计`、`toggle hideGrades iconOnly`）；V66 断言（`verify_v2_0_1_66_theme_grade_ui.dart:400-403`，历史）。基准 `v5.1.1:grades_page.dart:226-235, 691-706`。残留的 tooltip/圆角归 G-17 的宿主 `select` 能力。

## G-09 [host-gap]
- 判定：累计徽标的显示条件、8% 底、字号字重与内距全部与基准同值，唯一不生效的是圆角。
- 证据：`0.1.95/views.json:118-133`（`when gradeSemesterScope varEquals ""` + `tag 累计 / radius 5 / fontSize 9.5 / w400 / backgroundAlpha 0.08 / padding 7,3 / tone heroSecondary`）；宿主标签渲染忽略 `radius`：`lib/plugins/runtime/declarative_page.dart:1841-1849`（恒 `kCardRadius=20`），`V2TagSpec.radius` 定义 `declarative_views_v2.dart:666` 但无消费点。基准 `v5.1.1:grades_page.dart:707-726`（`circular(5)`）。
- 修复点（host-gap）：`declarative_page.dart` 的 `V2TagSpec` 分支把 `BorderRadius.circular(node.radius)` 用上 —— 期望徽标 5、行内小标签 4、状态徽标 6；建议断言：`tag` 渲染的 `Container.decoration.borderRadius` 等于 spec 值（现有 `test/declarative_grade_visuals_test.dart:323` 只断言解析值，未断言渲染）。

## G-10 [upgrade]
- 判定：图标按钮、tooltip 双文案与眼形图标字形都由宿主在无 `icon` 时给默认实现。
- 证据：`0.1.95/views.json:136-141`（`toggle hideGrades label 隐藏成绩 altLabel 显示成绩 iconOnly true`）；宿主 `declarative_page.dart:2167-2178`（`on ? visibility_off_outlined : visibility_outlined`，`tooltip = on ? altLabel : label`）。基准 `v5.1.1:grades_page.dart:727-738`。

## G-11 [upgrade]
- 判定：隐藏态文案、配色与上下留白与基准一致。
- 证据：`0.1.95/views.json:318-341`（`when toggle hideGrades equals true` + 原文「绩点、均分和成绩已隐藏」+ `heroSecondary` + 上下 18）。基准 `v5.1.1:grades_page.dart:742-753`。

## G-12 [host-gap]
- 判定：36px 主指标、11px「/ 5.0」与 10.5px 标签都在，但基准要求的行高 1、字距 -1.2 与等宽数字宿主文本节点没有任何参数可表达。
- 证据：`0.1.95/views.json:178-221`（36 / 11 / 10.5，`disableTextScaling` 全覆盖）；宿主 `V2TextSpec` 只有 `style/color/align/maxLines/fontSize/disableTextScaling`（`declarative_views_v2.dart:55-74`），渲染 `declarative_page.dart:1689-1730` 只算字号/字重/行高映射。基准 `v5.1.1:grades_page.dart:788-798`（`height: 1`、`letterSpacing: -1.2`、`FontFeature.tabularFigures()`）。
- 修复点（host-gap）：`V2TextSpec` 增 `letterSpacing` / `height` / `tabularFigures` 三个可选字段并在 `declarative_page.dart` 的文本分支透传 —— 期望大号数字不再随字形抖动、行高 1；建议断言：`Text.style.letterSpacing == -1.2` 且 `fontFeatures` 含 `tabularFigures`。

## G-13 [upgrade]
- 判定：显示条件为「必修学分非 0」，与基准「必修学分 > 0」在实际数据（学分非负）上等价，两位小数由算子给出。
- 证据：`0.1.95/views.json:238-240`（`when statsRequiredCredit varNotEquals 0`）、`:250-269`（`statsRequiredGpaText`）；`grade_metrics.dart:104-105`（2 位小数）。基准 `v5.1.1:grades_page.dart:838-845`。说明：宿主 `when` 只有 `varEquals/varNotEquals/varName/toggle`（`declarative_views_v2.dart:3365-3383`），无法表达 `>`，故按等价处理。

## G-14 [upgrade]
- 判定：加权为 0 时输出「--」，1 位小数由算子统一给出。
- 证据：`0.1.95/flows.json:13129-13143`（正则 `^(?!0(?:\.0+)?$)([\s\S]+)$`，`default: "--"`）；`lib/plugins/runtime/grade_metrics.dart:103`（`toStringAsFixed(1)`）；绑定 `0.1.95/views.json:296-298`。基准 `v5.1.1:grades_page.dart:846-852`。

## G-15 [upgrade]
- 判定：竖线（1×32、hero 14%）、右列标签 10.5px、数值 14px、整行关闭字号缩放四项齐备。
- 证据：`0.1.95/views.json:224-231`（`divider vertical thickness 1 height 32 tone hero alpha 0.14`）；`:254/266`、`:290/302`（10.5 / 14）；`:159/175/246/282`（`disableTextScaling`）。基准 `v5.1.1:grades_page.dart:768-833`（`withNoTextScaling` + 同值）。

## G-16 [upgrade]
- 判定：学分进度条的通栏结构、`hasPlan` 门控、整数百分比、已修/需修、查看 + chevron、进度条与整条点击全部就位。
- 证据：`0.1.95/views.json:343-471`（`when hasPlan varEquals true` → `tap action openCredit` → `{{creditRatioPercentPlan}}%` → `{{creditPlanEarnedText}} / {{creditRequiredTotalText}}` → `查看` + `chevronRight` → `progress` → `mainAxisAlignment: end`）；百分比口径 `lib/plugins/runtime/plugin_data_snapshot.dart:42-44,76`（clamp 0..1 后 `round()`），流程侧 `0.1.95/flows.json:374-380`。基准 `v5.1.1:grades_page.dart:236-244, 864-867, 1297-1396`。

## G-17 [host-gap]
- 判定：学期选择器能用，但 tooltip、选中勾/加粗、触发器圆角 11、菜单圆角 13、offset(0,44) 这些基准形态宿主 `select` 一个都没有参数。
- 证据：`0.1.95/views.json:96-107`（`select compact icon event maxWidth 400`，无 tooltip 字段）；宿主 `V2SelectSpec` 仅 `label/bind/options/valueField/labelField/selected/action/seedField/debounceMs/compact/icon/maxWidth`（`declarative_views_v2.dart:382-409`），渲染为 `DropdownButton`（`declarative_page.dart:3327-3429`：`menuWidth` 固定 272、`borderRadius: kCardRadius`、无勾选无 offset）。基准 `v5.1.1:grades_page.dart:158-163, 929-1030`（`tooltip 切换学期`、`Offset(0,44)`、菜单 13、触发器 11、`check_rounded` + `w600`）。
- 修复点（host-gap）：`V2SelectSpec` 增 `tooltip` / `triggerRadius` / `menuRadius` / `menuOffset` / `showCheck` / `itemHeight` 并在 `declarative_page.dart:3327-3429` 的 compact 分支实现（勾选 + 加粗 + accent）—— 期望与基准同形；建议断言：widget 测试点击触发器后菜单项首行含 `Icons.check_rounded`，且 `DropdownButton` 外层 `Container.decoration.borderRadius == 11`。

## G-18 [upgrade]
- 判定：范围失效时回退「全部修读记录」的语义由流程显式实现（匹配为空则落回首项）。
- 证据：`0.1.95/flows.json:13035-13058`（`s58MatchOption` 过滤 → `s58MatchOrAll` 追加全部 → `extract 0.value`）；持久化 `:13078-13082`（`storage_write grade_semester_scope`）。基准 `v5.1.1:grades_page.dart:165-169`（`indexWhere == -1 → null`）。测试：`verify_v2_0_1_58_grade_scope.dart`（历史，本轮未跑）。

## G-19 [host-gap]
- 判定：标题/副标题与折叠行为就位，圆角 16 因宿主 `collapsible` 写死 20 而不生效。
- 证据：`0.1.95/views.json:480-484`（`collapsible title 成绩分析 subtitle 分布、学期变化与计算口径 initiallyExpanded false`）；宿主 `declarative_page.dart:3119-3126`（`BorderRadius.circular(kCardRadius)`，`V2CollapsibleSpec` 无 radius 字段，`declarative_views_v2.dart:344-367`）。基准 `v5.1.1:grades_page.dart:437-451`（`circular(16)`）。
- 修复点（host-gap）：`V2CollapsibleSpec` 增 `radius` 并在 `declarative_page.dart:3119-3126` 使用，插件侧 `views.json:481` 声明 16 —— 期望折叠卡 16 圆角；建议断言：折叠卡 `Container.decoration.borderRadius == 16`。

## G-20 [upgrade]
- 判定：隐藏成绩时分析卡与试算入口整块不渲染。
- 证据：`0.1.95/views.json:475-479`（`when toggle hideGrades equals false` 包住 `collapsible 成绩分析` 与 `dialog 绩点试算`）。基准 `v5.1.1:grades_page.dart:429-430`（`concealed → SizedBox.shrink()`）。

## G-21 [upgrade]
- 判定：标题条数取筛选后行数，稳态与基准同口径（首帧有一次范围口径的短暂态，随后被 follow-up 覆盖）。
- 证据：`0.1.95/views.json:487-489`（`当前筛选分布（{{gradeFilteredCount}} 条）`）；`0.1.95/flows.json:14612-14615`（`count_list` on `gradeFilteredRowsSorted`）与 `:14654-14658`（emit）；follow-up 声明 `views.json:3128-3138`。基准 `v5.1.1:grades_page.dart:453-459`。

## G-22 [upgrade]
- 判定：六档标签齐备，条宽按各档最大值归一（等价 count/maxCount），右侧计数由宿主固定宽度渲染。
- 证据：`0.1.95/views.json:491-531`（五档 + `非数值成绩`，未声明 `max`）；宿主 `declarative_page.dart:2766-2834`（`autoMax` 归一 + `FractionallySizedBox(widthFactor: value/max)` + 右侧计数宽 28）。档位数据来自筛选后行：`flows.json:14600-14652`。基准 `v5.1.1:grades_page.dart:431-480`（标签宽 76、计数宽 34、`count / maxCount`）。

## G-23 [upgrade]
- 判定：趋势区块标题存在且与分析卡同屏。
- 证据：`0.1.95/views.json:532-536`（`各学期绩点趋势`）。基准 `v5.1.1:grades_page.dart:482-488`。

## G-24 [upgrade]
- 判定：趋势空态文案与基准逐字一致。
- 证据：`0.1.95/views.json:542`（`emptyText: 暂无可计算的数值成绩`），宿主集合空态渲染 `declarative_page.dart:643`。基准 `v5.1.1:grades_page.dart:489-493`。

## G-25 [upgrade]
- 判定：趋势行三段（学期、门数·学分·加权、绩点两位小数）齐备。
- 证据：`0.1.95/views.json:552-582`（`{{semesterId}}` / `{{count}} 门 · {{creditText}} 学分 · 加权均分 {{weightedAverageText}}` / `{{gpaText}}`）；数值口径 `grade_metrics.dart:277-286`。基准 `v5.1.1:grades_page.dart:495-504`。

## G-26 [upgrade]
- 判定：最近两学期对比的绩点行与加权行都由算子拼好，视图只渲染，且仅在 ≥2 学期时出现。
- 证据：`lib/plugins/runtime/grade_metrics.dart:289-323`（`gpaLine` / `weightedLine` / `recentGpaLine`）；`0.1.95/views.json:584-613`（`when gradeRecentGpaLine varNotEquals ""`）；流程 `0.1.95/flows.json:13157-13160`。基准 `v5.1.1:grades_page.dart:505-520`。

## G-27 [upgrade]
- 判定：口径说明取筛选后前 5 条，格式「课程名 · explanation」与基准一致。
- 证据：`lib/plugins/runtime/grade_metrics.dart:312-314`（`grades.take(5)`）+ `:121-159`（`explainGradeCalculationOf`）；`0.1.95/flows.json:14600-14609`（输入是 `gradeFilteredRowsSorted`）；`0.1.95/views.json:619-636`（`{{courseName}} · {{explanation}}`）。基准 `v5.1.1:grades_page.dart:521-529`。测试 `test/grade_metrics_test.dart` 有专名用例「grade_analysis 输出前 5 条计算口径说明（G-27/G-29~G-31）」，本轮通过。

## G-28 [upgrade]
- 判定：分组、纳入条件、GPA 与加权口径、学期升序四项逐条对齐。
- 证据：`lib/plugins/runtime/grade_metrics.dart:239-287`（按 `semesterId` 分组 → 仅 `credit > 0 且 score/gradePoint 至少一项` → `Σ(有效绩点×学分)/学分` → 加权仅计有分数 → `grouped.keys..sort()` 升序）。测试 `test/grade_parity_vectors_test.dart`「学期趋势按 4-5~4-9 向量分组、过滤与升序」与 `test/grade_metrics_test.dart` 本轮通过。基准 `v5.1.1:lib/ui/grade_analytics.dart:86-124`。

## G-29 [upgrade]
- 判定：学分为零或缺失的口径文案与基准逐字一致。
- 证据：`lib/plugins/runtime/grade_metrics.dart:124-131`（`学分为零或缺失，不计入学分加权统计`）。测试 `test/grade_parity_vectors_test.dart`「逐课口径文案与有效绩点按 1-1~1-12 向量」本轮通过。基准 `grade_analytics.dart:127-132`。

## G-30 [upgrade]
- 判定：无分数且无绩点的口径文案与基准逐字一致。
- 证据：`grade_metrics.dart:135-142`（`成绩为文字状态，且没有教务绩点，不计入数值绩点`）。同上测试覆盖。基准 `grade_analytics.dart:133-138`。

## G-31 [upgrade]
- 判定：三个正向分支（原始绩点 / 低于 60 计 0 / 五分制公式）与「；按 X 学分加权」后缀齐备。
- 证据：`grade_metrics.dart:144-158`（`采用教务系统提供的原始绩点`、`成绩低于 60，按学校五分制公式计为 0`、`按学校五分制公式“成绩 / 10 - 5”换算`，末尾 `；按 $credit 学分加权`）。基准 `grade_analytics.dart:139-148`。

## G-32 [host-gap]
- 判定：入口文案、标题与隐藏联动都在，但基准的 `calculate_outlined` 图标无处可放——宿主对话触发按钮是纯文字 `OutlinedButton`。
- 证据：`0.1.95/views.json:641-648`（`dialog label 预计成绩与目标绩点试算 title 绩点试算`，无 icon 字段）；宿主 `V2DialogSpec` 无 `icon`（`declarative_views_v2.dart:193-222`），渲染 `declarative_page.dart:2237-2243`（`OutlinedButton(child: Text(...))`）。基准 `v5.1.1:grades_page.dart:252-255, 541-545`（`OutlinedButton.icon(Icons.calculate_outlined)`）。
- 修复点（host-gap）：`V2DialogSpec` 增 `icon`，`declarative_page.dart:2237-2243` 用 `OutlinedButton.icon`；`_v2IconData`（`:4957-5007`）补 `calculate`（`Icons.calculate_outlined`）—— 期望入口带计算器图标；建议断言：入口按钮的 `icon` 非空且等于 `Icons.calculate_outlined`。

## G-33 [upgrade]
- 判定：试算交互仍是弹窗，标题原文一致。
- 证据：`0.1.95/views.json:641-648`（`dialog` + `title: 绩点试算`）；宿主弹窗渲染 `declarative_page.dart:2229-2243`（触发）+ `_openV2Dialog`（AlertDialog 形态）。基准 `v5.1.1:grades_page.dart:557-561`。

## G-34 [upgrade]
- 判定：三个默认值与基准一致。
- 证据：`0.1.95/views.json:655/666/676`（`3.50` / `3` / `85`）。基准 `v5.1.1:grades_page.dart:552-554`。

## G-35 [upgrade]
- 判定：三字段标签原文与 decimal 键盘齐备。
- 证据：`0.1.95/views.json:654-683`（`目标绩点（0–5）`、`预计课程学分`、`预计分数（0–100）`，三处 `keyboard: decimal`）。基准 `v5.1.1:grades_page.dart:566-586`。

## G-36 [upgrade]
- 判定：按钮文案「关闭」「计算」与基准一致。
- 证据：`0.1.95/views.json:647-648`（`confirmLabel 计算`、`cancelLabel 关闭`）。基准 `v5.1.1:grades_page.dart:601-636`。

## G-37 [upgrade]
- 判定：非数字输入报「请输入有效数字」，且清空旧结果。
- 证据：`0.1.95/views.json:660/670/681`（`errorText: 请输入有效数字`）；宿主校验 `declarative_page.dart:4721-4739`（非数字/NaN/Infinity 直接返回 `errorText`）。测试 `test/gpa_projection_flow_test.dart`、`test/declarative_trial_insights_ui_test.dart` 本轮通过。基准 `v5.1.1:grades_page.dart:608-617`。

## G-38 [upgrade]
- 判定：越界输入报范围原文，`exclusiveMin` 表达「学分 > 0」。
- 证据：`0.1.95/views.json:661/671/682`（`rangeErrorText: 请检查目标绩点、课程学分和预计分数范围`）、`:672`（`exclusiveMin: true`）；宿主 `declarative_page.dart:4740-4750`。基准 `v5.1.1:grades_page.dart:628-632`。

## G-39 [upgrade]
- 判定：试算结果行与可达/不可达两分支都由流程与视图分工实现。
- 证据：`0.1.95/flows.json:14985` 起的 `gradeInsights`；`0.1.95/views.json:686-722`（`insightsProjectedLine` 非空才渲染，`insightsReachableText` 切「可达 / 不可达」）；算子 `lib/plugins/runtime/grade_metrics.dart:113-118`（`simGpa/simCredits`）。测试 `test/gpa_projection_flow_test.dart`、`test/gpa_ui_parity_test.dart`、`test/grade_trial_projection_vectors_test.dart`、`test/declarative_trial_insights_ui_test.dart` 本轮通过。基准 `v5.1.1:grades_page.dart:591-596`。

## G-40 [upgrade]
- 判定：不可达文案原文一致。
- 证据：`0.1.95/views.json:709-718`（`{{insightsUnreachableLine}}` 分支）；文案由 `gradeInsights` 输出。基准 `v5.1.1:grades_page.dart:595`。

## G-41 [upgrade]
- 判定：试算公式与边界（<60 计 0、clamp(0,5)、required≤5 判可达、requiredScore 三档）与基准同式，样本集合也已按 `credit>0 且 score/gradePoint 至少一项` 修正。
- 证据：`lib/plugins/runtime/declarative_flow.dart:520-569`（`gpa_projection`）；`0.1.95/flows.json:15-59`（`gpaTrial` 用 `simGpa`/`simCredits`）；`grade_metrics.dart:80-84, 113-118`。测试 `test/v511_gpa_projection_vectors_test.dart`（7 向量）与 `test/grade_trial_projection_vectors_test.dart`（3/3）本轮通过。基准 `grade_analytics.dart:151-198`。

## G-42 [host-gap]
- 判定：hint、高 34、前缀搜索图标、后缀清除按钮都在，圆角 9 因宿主把 `searchRadius` 写死丢弃而不生效。
- 证据：`0.1.95/views.json:746`（`searchHint: 搜索课程`）、`:764-765`（`searchHeight 34 / searchRadius 9`）；宿主 `declarative_page.dart:1899-1941`（前缀 `search_rounded 17`、后缀 `close_rounded`），边框恒 `BorderRadius.circular(kCardRadius)`（`:1951-1961`），`searchRadius` 解析 `declarative_views_v2.dart:3119-3123` 但无消费点。基准 `v5.1.1:grades_page.dart:263-326`（`circular(9)`、前缀 16、后缀 15）。
- 修复点（host-gap）：`declarative_page.dart:1951-1961` 三个 `OutlineInputBorder` 改用 `node.searchRadius` —— 期望搜索框 9 圆角；建议断言：`TextField.decoration.border.borderRadius == 9`。

## G-43 [upgrade]
- 判定：关键词先 trim，再大小写不敏感地按课程名包含匹配，空查询保持原序。
- 证据：`0.1.95/flows.json:14346-14356`（`sgfQueryTrim59` 正则取 `^\\s*(...)\\s*$`）、`:14381-14391`（`match_records` + `caseSensitive: false` + `allowEmpty`）、`:14407-14414`（按命中 id 过滤）。基准 `v5.1.1:grades_page.dart:184-189`。测试 `verify_v2_0_1_59_grade_search.dart`（历史 `ALL PASS`）。

## G-44 [upgrade]
- 判定：五项选项齐备，匹配规则（`courseType+nature` 拼接包含、体育按课程名）与基准同一实现思路。
- 证据：`0.1.95/views.json:801-818`（`select 课程类型` 五项：全部/必修/限选/任选/体育）；`0.1.95/flows.json:14278-14344`（`sgfTypeKindToken`/`sgfTypeNameToken` → `filter_list fields [courseType, nature] containsVar` → `filter_list field courseName containsVar`）；宿主多字段拼接后 `contains`：`declarative_flow.dart:693-736`。基准 `v5.1.1:grades_page.dart:60-74, 1193-1203`。残留的「课程性质」tooltip 属 G-17 同一宿主能力缺口。

## G-45 [upgrade]
- 判定：图标、tooltip 与激活态 danger 配色都由宿主图标型 toggle 渲染，图标字形与基准一致。
- 证据：`0.1.95/views.json:819-827`（`toggle gradeOnlyFailed label 只看不及格 altLabel 显示全部 icon errorOutline`）；宿主 `declarative_page.dart:2180-2211`（34×34、`Tooltip(label)`、激活 `scheme.error` 12% 底 + error 边框）+ 图标映射 `:4971`（`errorOutline → Icons.error_outline_rounded`）。基准 `v5.1.1:grades_page.dart:334-341, 1241-1285`。

## G-46 [upgrade]
- 判定：单管线串联顺序与基准四步一致，且不再有两个集合互相切换。
- 证据：`0.1.95/flows.json:14316-14447`（`sgfFailed` → `sgfTypeKind` → `sgfTypeName` → `sgfQuery*` → `sgfSortRows`）→ `:14450-14597`（decorate）→ `:14600-14658`（analysis + count + emit）。基准 `v5.1.1:grades_page.dart:176-190`。

## G-47 [plugin-gap]
- 判定：标题、展开/收起图标与整行折叠都在，但副标题绑定了一个制品里根本不存在的变量，数量实际渲染为空。
- 证据：`0.1.95/views.json:733-739`（`collapsible title 成绩明细 subtitle {{gradeDetailCountText}} countFrom gradesList`）；`gradeDetailCountText` 在 `0.1.95/flows.json` 全文 0 命中、`lib/` 内 0 命中；宿主模板解析对缺失变量返回空串（`declarative_page.dart:368-382`），而折叠标题作用域已注入 `count/filteredCount`（`:3037-3045`）。基准 `v5.1.1:grades_page.dart:347-375`（`已隐藏` 或 `${shown.length}`）。
- 修复点（plugin-gap）：`0.1.95/views.json:735` 把 subtitle 改为 `共 {{filteredCount}} 门`（隐藏态分支 `:963` 保持 `已隐藏`）—— 期望明细标题行显示筛选后门数；建议断言：`test/declarative_collapsible_count_test.dart` 同款手法断言切换到「只看不及格」后副标题由 8 变 1。需 `.96`。

## G-48 [upgrade]
- 判定：隐藏态占位文案一致（两处分支均含）。
- 证据：`0.1.95/views.json:976`、`:1010`（`成绩明细已隐藏`）。基准 `v5.1.1:grades_page.dart:385-389`。

## G-49 [upgrade]
- 判定：三分支空态齐备，触发条件按「查询非空 → 只看不及格 → 其它」分层。
- 证据：`0.1.95/views.json:747`（`emptyText 这个学期暂无成绩`）、`:748-759`（`emptyVariants`：`gradeQuery nonEmpty → 没有匹配「{{query}}」的课程`；`gradeOnlyFailed equals true → 没有不及格记录`）；宿主解析 `declarative_page.dart:643`。基准 `v5.1.1:grades_page.dart:392-405`。

## G-50 [upgrade]
- 判定：排序菜单的四项、默认标签、tooltip、勾选与激活 accent 全部由视图参数声明、宿主渲染。
- 证据：`0.1.95/views.json:770-800`（`sortDefaultLabel 默认顺序`、`sortInactiveText 排序`、`sortTooltip 排序方式`、`sortShowCheck true`、`sortAccentActive true`、`sortItemHeight 40`、三项 `sorts` 带 `value`）；宿主 `declarative_page.dart:720-752`。基准 `v5.1.1:grades_page.dart:377-381, 1400-1476`。测试 `test/declarative_grade_visuals_test.dart` 本轮通过（渲染级断言见 G-09 的说明）。

## G-51 [upgrade]
- 判定：三档降序 + 缺值落最后，默认顺序不排序（空 `fieldVar` 跳过键）。
- 证据：`0.1.95/views.json:778-800`（三档 `descending: true`）；`0.1.95/flows.json:14424-14447`（`sgfSortField` 空默认 + `sort_list missing: last`）。基准 `v5.1.1:grades_page.dart:80-100`（默认 0/-1/-1 + 降序）。说明：缺值落位与 0/-1 在降序下结果等价。

## G-52 [host-gap]
- 判定：行底距 8 与不及格 danger 边框都对，圆角 13 与左右 14 的内边距在宿主端无法生效。
- 证据：`0.1.95/views.json:769`（`itemBottomPadding 8`）、`:829-836`（`panel radius 13 padding 12 paddingLeft 14 borderToneField cardBorder57`）；`0.1.95/flows.json:14554-14562`（`passed → surface / danger`）；宿主 `declarative_page.dart:1659-1671`（圆角恒 20、无 `paddingRight`）。基准 `v5.1.1:grades_page.dart:1050-1059`（`radius 13`、`symmetric(horizontal: 14, vertical: 12)`）。
- 修复点（host-gap）：同 G-07（`V2PanelSpec.radius` + `paddingRight`）—— 期望成绩行卡 13 圆角、左右 14；建议断言：行卡 `decoration.borderRadius == 13` 且左右 `EdgeInsets` 都是 14。

## G-53 [host-gap + plugin-gap]
- 判定：三个标签的数据与配色都齐，标签圆角 4 被宿主丢弃；课程名实际 13.5px 而非基准 14px。
- 证据：`0.1.95/views.json:852-897`（`wrap` 内 课程名 + `retakeTag57`(warning) + `courseType`(neutral) + `degreeTag57`(accent)，三者 `radius 4 / fontSize 9 / w600 / alpha 0.12`）；数据 `0.1.95/flows.json:14534-14553`。宿主：标签圆角恒 20（`declarative_page.dart:1848`）、style `label` 字号 13.5（`:1696`），而视图未显式声明 `fontSize`（`views.json:857-863`）。基准 `v5.1.1:grades_page.dart:1066-1100`（课程名 14、`_MiniTag` 圆角 4、padding 5/1.5）。
- 修复点（host-gap）：标签分支改用 `node.radius`（同 G-09）。
- 修复点（plugin-gap）：`views.json:857-863` 给课程名补 `"fontSize": 14`（宿主 styledText 支持显式字号）—— 期望 14px 单行省略；建议断言：行内课程名 `Text.style.fontSize == 14`。需 `.96`。

## G-54 [upgrade]
- 判定：副行被流程剥掉课程类型前缀后正好是「X 学分 · 绩点 Y」，与基准拼接结果一致（列表不显示学期与基准同）。
- 证据：`lib/plugins/runtime/plugin_data_snapshot.dart:210-214`（`metaLine`）；`0.1.95/flows.json:14497-14503`（正则去掉首段 `courseType ·`）；`0.1.95/views.json:900-908`（`{{metaLine}}` 单行）。基准 `v5.1.1:grades_page.dart:1101-1112`（`showSemester: false`）。

## G-55 [upgrade]
- 判定：分数取值链、四档配色阈值、19px 与「分」后缀的门控条件与基准逐条一致。
- 证据：`plugin_data_snapshot.dart:199`（`scoreText ?? score ?? '--'`）、`:200`（`hasNumericScoreText`）、`:201-209`（`danger / >=85 success / >=70 accent / warning`）；`0.1.95/views.json:914-939`（19px + `color: scoreTone` + `when hasNumericScoreText` 才加「分」）。基准 `v5.1.1:grades_page.dart:1041-1048, 1119-1144`。

## G-56 [host-gap]
- 判定：行内小标签的 9px / w600 / 12% 底都对，圆角 4 被宿主写死 20。
- 证据：`0.1.95/views.json:866-875`（`radius 4 / fontSize 9 / w600 / backgroundAlpha 0.12`）；宿主 `declarative_page.dart:1841-1849`（半径不吃 `node.radius`）。基准 `v5.1.1:grades_page.dart:1153-1176`（`circular(4)`、padding 5/1.5）。
- 修复点（host-gap）：同 G-09。

## G-57 [upgrade]
- 判定：分段条顶部留白＝`topBarInset` + 视图声明值，与基准 `topBarInset(context) + 4` 同式。
- 证据：`0.1.95/views.json:29`（`topInset: 4`）；宿主 `declarative_page.dart:3235-3239`（`EdgeInsets.only(top: topBarInset(context) + node.topInset)`）。基准 `v5.1.1:grades_page.dart:1492-1500`。

## G-58 [upgrade]
- 判定：学期选项只含有成绩行的学期、按开学日倒序，首项「全部修读记录」。
- 证据：`0.1.95/flows.json:12919-13033`（按 `grades.semesterId` 去重 → 与 `semesters` 求交 → `sort_list sortDate desc missing last` → 追加全部项）；算子侧同类实现 `lib/plugins/runtime/exam_metrics.dart:125-147`。测试 `test/grade_parity_vectors_test.dart`/`verify_v2_0_1_58_grade_scope.dart`（后者历史）。基准 `v5.1.1:lib/ui/state/grade_exam_queries.dart:55-64`。

## G-59 [upgrade]
- 判定：范围切换后统计改为在范围内重算，与 `statsFor(scope)` 语义一致。
- 证据：`0.1.95/flows.json:13068-13076`（`gradesInScope`）→ `:13107-13127`（`grade_stats` 以范围内行重算 gpa/加权/必修/学分）。测试 `test/grade_parity_vectors_test.dart`「统计卡按 2-1~2-6 向量」与 `test/grade_metrics_test.dart`「flow v2 grade_stats 与 grade_analysis 通过 runFlow 输出」本轮通过。基准 `grade_exam_queries.dart:39-44`。

## G-60 [upgrade]
- 判定：范围为空时谓词中性、指定学期时按 `semesterId` 过滤，并保持快照原序。
- 证据：`0.1.95/flows.json:13068-13076`（`filter_list field semesterId equalsVar sg43Scope optionalVars: true`）、`:13101-13106`（emit `gradesInScope`）。基准 `grade_exam_queries.dart:47-52`。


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

