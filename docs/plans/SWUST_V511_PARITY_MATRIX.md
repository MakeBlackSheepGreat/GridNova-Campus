# v5.1.1 校本功能与 UI 强制对齐矩阵

> 生成日期：2026-12-23。基准：git tag `v5.1.1`（commit `3e6b679`），行号均取自 `git show v5.1.1:<path>` 的真实源码行。
> 当前状态依据（2026-12-26 台账复核）：逐行核对 `cn.swust.campus-v2` 0.1.38（`third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2/0.1.38/` 的 `views.json`、`flows.json`、`manifest.json`）、宿主 `lib/` 当前实现、`test/` 合成测试与 `docs/acceptance/` 记录；0.1.11 基线结论仅在无新证据处保留。行内 `v2-0.1.xx*.md`、`v2-draft-plugin-2026-12-23.md`、`v511-baseline.md` 均指 `docs/acceptance/` 下的同名文件。
> 状态口径：已具备＝有设备/模拟器验收记录且与当前视图/流程一致；部分＝已实现但与 v5.1.1 形态/文案/范围有出入，或只有合成/静态回归而无设备记录；缺失＝当前代码未见实现；不可判定＝仓库内证据不足，需补指定证据（见文末「未能核实 / 待验收事项」）。合成回归与静态校验不计入设备验收；`0.1.36`–`0.1.38` 未签名、未做设备验收，因此不作为任何「已具备」依据。
> 复核方法（可复算）：① 从本页各行首词重算分布，命令与分类定义见〈覆盖统计〉；② 对「条目」列中 `「…」` 引用的产品文案做插件 0.1.38 制品全文检索（220 行有条目），命中的行逐条人工确认绑定关系；③ 对反引号标识符做 `lib/` 检索（170 行），用于发现与判定冲突；④ 逐模块对照 `docs/acceptance/` 与 `docs/plans/SWUST_V2_RUNTIME_GAPS.md` 切片记录，只把有代码/测试/记录支撑的变化写入状态。真实账号登录、三源真实同步与真实教务数据仍无任何设备证据。

**记录编号对照**（行内「0.1.x 实测」即下表编号，文档均在 `docs/acceptance/`）：

| 记录编号 | 验收文档 | 记录编号 | 验收文档 |
| --- | --- | --- | --- |
| 0.1.0–0.1.11 | `v2-draft-plugin-2026-12-23.md` | 0.1.22 | `v2-0.1.22-hub-manage.md` |
| 0.1.12 | 无独立文档（计划引用的 `v2-0.1.12-grades.md` 在仓库中不存在，结果散见于 `SWUST_V2_RUNTIME_GAPS.md` 第 4 切片与 0.1.13 记录） | 0.1.23 | `v2-0.1.23-hub-rows.md` |
| 0.1.13 | `v2-0.1.13.md` | 0.1.24 | `v2-0.1.24-credit-groups.md` |
| 0.1.14 | `v2-0.1.14.md` | 0.1.25 | `v2-0.1.25-exam-date-time.md` |
| 0.1.15 | `v2-0.1.15.md` | 0.1.26 | `v2-0.1.26-exam-semester.md` |
| 0.1.16 | `v2-0.1.16.md` | 0.1.29 | `v2-0.1.29-exam-review.md` |
| 0.1.17 | `v2-0.1.17.md` | 0.1.30 | `v2-0.1.30-jwglxt-scrape.md` |
| 0.1.18–0.1.19 | `v2-0.1.19.md` | 0.1.31 | `jw-base-0.1.31-services.md` |
| 0.1.20 | `v2-0.1.20.md` | 0.1.32 / 0.1.33 | `v2-0.1.32.md` / `v2-0.1.33.md` |
| 0.1.21 | `v2-0.1.21-innovation.md` | 0.1.34 | `v2-0.1.34.md`、`v2-0.1.34-emulator-2026-12-25.md` |
| 基准 v5.1.1 | `v511-baseline.md` | 0.1.35 / 0.1.36 | `v2-0.1.35.md` / `v2-0.1.36.md`（0.1.36 未签名，只作实现进度参考） |

`0.1.37`、`0.1.38` 没有独立验收文档：静态与合成回归记录见 `docs/plans/SWUST_V2_RUNTIME_GAPS.md` 第 28–32 切片；两者都未签名、未做模拟器/真机验收，本轮不把它们的任何陈述登记为「已具备」。

> 范围说明：`lib/ui/session_edit_sheet.dart`（调课表单）归入「教务抓取与同步」写回子节；`lib/school/school.dart` 的模型按用途分散登记在学分、校历、综合页、数据源四个模块。

## 1. 成绩模块（`lib/ui/grades_page.dart`、`lib/ui/grade_analytics.dart`、`lib/ui/state/grade_exam_queries.dart`）

| 编号 | 条目（控件/文案/交互/算法/数据字段） | v5.1.1 证据（文件+行号） | 当前 v2 草稿状态 | 目标实现 | 需要的通用底座能力 |
| --- | --- | --- | --- | --- | --- |
| G-01 | 满绩口径常量 `kMaxGpa = 5.0`（五分制，单科绩点=分数/10-5） | `lib/ui/grades_page.dart:24-30` | 部分（0.1.12 概览 3.37/80.3/3.29 与基准一致、0.1.9 试算 4.00/85.0 符合五分制；满分 5.0 常量无独立断言） | 统计与试算统一按 5.0 满绩 | 常量/计算动作 |
| G-02 | 分段条文案「成绩」「考试」，选中项 accent 底白字，160ms 动画 | `lib/ui/grades_page.dart:1482-1540` | 已具备（0.1.2、0.1.4 实测成绩/考试切换，`v2-draft-plugin-2026-12-23.md`；160ms 动画未逐帧对照） | 文案、配色、切换动画一致 | segmented（已有），样式对齐 |
| G-03 | 考试分段复用 `ExamsBody`，底部使用 `bottomNavPadding` 避让底栏 | `lib/ui/grades_page.dart:116-133` | 已具备（0.1.4 实测切到考试面板；底栏留白随 0.1.24 的 `bottomNavPadding` 落地，见 `v2-0.1.24-credit-groups.md`） | 成绩页内嵌考试页并保留底栏留白 | 分段联动、页面嵌套布局 |
| G-04 | 成绩页下拉刷新：仅 `pullToRefresh` 开启时执行 `SyncScope.grades` 同步并弹验证码框 | `lib/ui/grades_page.dart:203-210` | 缺失（0.1.35 成绩页无下拉刷新动作与验证码分支） | 下拉刷新触发成绩同步与验证码交互 | 下拉刷新、成绩同步动作、验证码组件 |
| G-05 | 成绩列表内边距 `16/8/16/bottomNavPadding` | `lib/ui/grades_page.dart:217-222` | 部分 | 间距与底栏避让一致 | 布局间距 |
| G-06 | 无成绩空态：`insights_outlined` 图标、标题「还没有成绩数据」、说明「同步一次教务系统后，这里会显示全部修读成绩与绩点统计。」、按钮「手机号登录 / 同步」跳设置页 | `lib/ui/grades_page.dart:138-156` | 部分（0.1.2 实测标题「还没有成绩数据」；说明文案与「手机号登录 / 同步」按钮只在考试空态实现，成绩空态无按钮） | 空态原文、图标、按钮跳转一致 | 空态组件、页面动作路由 |
| G-07 | 统计卡外观：渐变底、圆角 18、heroBorder 边框、内边距 16/12 | `lib/ui/grades_page.dart:677-687` | 部分（0.1.2 暖色底可见；圆角/边框/渐变未逐项对照） | 渐变、圆角、边框、内边距对齐 | 统计卡组件 |
| G-08 | 统计卡标题行内嵌学期选择器（`scopeSelector`） | `lib/ui/grades_page.dart:226-235, 691-706` | 缺失 | 选择器嵌入标题行 | 下拉选择组件 |
| G-09 | 「累计」徽标：仅累计范围显示 | `lib/ui/grades_page.dart:707-726` | 缺失 | 条件显示徽标 | when 条件渲染（已有） |
| G-10 | 隐藏成绩图标按钮：tooltip「隐藏成绩」/「显示成绩」，`visibility_outlined`/`visibility_off_outlined` | `lib/ui/grades_page.dart:727-738` | 部分（0.1.13 实测「隐藏成绩/显示成绩」切换；眼睛图标与 tooltip 未对照） | 图标按钮、tooltip、状态切换一致 | 隐私开关、状态绑定 |
| G-11 | 隐藏后统计卡文案「绩点、均分和成绩已隐藏」 | `lib/ui/grades_page.dart:742-753` | 已具备（0.1.13 实测隐藏后显示「绩点、均分和成绩已隐藏」，`v2-0.1.13.md`） | 隐藏态替换主指标区 | 条件渲染 |
| G-12 | 主指标：平均学分绩点 2 位小数、36px、后缀「/ 5.0」、标签「平均学分绩点」 | `lib/ui/grades_page.dart:768-823` | 部分（0.1.12/0.1.13 实测三列指标数值正确；36px 与「/ 5.0」后缀未实现） | 主指标层级与「/ 5.0」一致 | 统计卡组件 |
| G-13 | 必修绩点：`requiredCredit > 0` 时显示「必修绩点」2 位小数 | `lib/ui/grades_page.dart:838-845` | 部分（0.1.4 三列含必修绩点；显示条件未验收） | 条件显示与格式一致 | 指标组件 |
| G-14 | 加权平均分：「加权平均分」1 位小数，`weightedAverage <= 0` 显示「--」 | `lib/ui/grades_page.dart:846-852` | 部分（0.1.4 有该指标；「--」边界未验收） | 格式与兜底文案一致 | 指标组件 |
| G-15 | 主次指标排版：竖线分隔、标签 10.5px、数值 14px、关闭全局字号缩放防溢出 | `lib/ui/grades_page.dart:759-768, 826-833, 896-918` | 缺失 | 固定排版与缩放策略一致 | 布局组件 |
| G-16 | 学分进度通栏：仅 `hasPlan` 显示；「学分进度」+百分比 0 位小数（clamp 0–100）+「已修/需修」1 位小数+「查看」+chevron+进度条；整条点击打开学分页 | `lib/ui/grades_page.dart:236-244, 864-867, 1297-1396` | 部分（0.1.17 实测「学分进度」进度条与「查看学分进度」按钮；v5.1.1 为整条可点通栏，形态未对齐） | 通栏可点卡片与跳转 | 进度条组件、页面路由 |
| G-17 | 学期范围选择器：tooltip「切换学期」、首项「全部修读记录」+各学期名、选中勾/加粗、圆角 13 菜单/11 触发器、offset(0,44) | `lib/ui/grades_page.dart:158-163, 929-1030` | 缺失（成绩页无学期下拉，「全部修读记录」是静态文本） | 下拉菜单、哨兵「全部」、选中态一致 | 下拉选择组件 |
| G-18 | 范围失效回退：选中 semesterId 已不存在时回退到「全部」 | `lib/ui/grades_page.dart:165-169` | 缺失（成绩页无学期范围状态，回退分支不存在） | 同步后自动回退 | 选择状态绑定 |
| G-19 | 成绩分析折叠卡：标题「成绩分析」、副标题「分布、学期变化与计算口径」、圆角 16 | `lib/ui/grades_page.dart:437-451` | 部分（0.1.12 实测折叠卡与副标题；圆角 16 未对照） | 折叠卡文案与样式一致 | collapsible（已有），卡片样式 |
| G-20 | 隐藏成绩时整块成绩分析不渲染 | `lib/ui/grades_page.dart:429-430` | 缺失（0.1.35 视图的分析卡未包在 `hideGrades` 条件内） | 隐藏态隐藏分析卡 | 条件渲染 |
| G-21 | 分布区块标题「当前筛选分布（N 条）」 | `lib/ui/grades_page.dart:453-459` | 部分（视图为「当前筛选分布（{{gradeCount}} 条）」；无设备逐字记录） | 标题随筛选结果计数 | 分析动作 |
| G-22 | 五档分布条「90–100」「80–89」「70–79」「60–69」「0–59」+「非数值成绩」，条宽=count/maxCount，右侧计数 | `lib/ui/grades_page.dart:431-435, 461-480`；`lib/ui/grade_analytics.dart:54-84` | 部分（0.1.12 实测分布条；六档标签含「非数值成绩」已实现，条宽比例未对照） | 六档标签、比例条、计数 | 分布图组件 |
| G-23 | 趋势区块标题「各学期绩点趋势」 | `lib/ui/grades_page.dart:482-488` | 部分（视图含该标题，与 0.1.12 分析页同屏；无单独设备记录） | 趋势区标题 | 趋势组件 |
| G-24 | 趋势空态「暂无可计算的数值成绩」 | `lib/ui/grades_page.dart:489-493` | 缺失（空态文案为「暂无学期趋势」，与 v5.1.1 不同） | 空态文案一致 | 条件渲染 |
| G-25 | 学期趋势行：`semesterId`、副标题「N 门 · X 学分 · 加权均分 Y」、右侧绩点 2 位小数 | `lib/ui/grades_page.dart:495-504` | 部分（视图有 semesterId、「N 门 · X 学分 · 加权均分 Y」与绩点行；设备未逐行记录） | 逐学期摘要行与格式 | 趋势组件、计算动作 |
| G-26 | 最近两学期对比：分割线+「最近两个学期对比」+「semA gpa → semB gpa」+「加权均分 x → y」 | `lib/ui/grades_page.dart:505-520` | 缺失（无「最近两个学期对比」节点） | trend≥2 时展示对比两行 | 趋势组件 |
| G-27 | 计算口径说明：取筛选后前 5 条，展示「课程名 · explanation」 | `lib/ui/grades_page.dart:521-529` | 缺失（无前 5 条计算口径说明） | 前 5 条口径说明 | 计算动作、列表渲染 |
| G-28 | 趋势算法：按 `semesterId` 分组，仅计 `credit>0` 且 `score`/`gradePoint` 至少一项；gpa=Σ(有效绩点×学分)/学分；加权均分仅计有分数课程；按 `semesterId` 升序 | `lib/ui/grade_analytics.dart:86-124` | 部分（`grade_analysis` 动作与 `test/grade_metrics_test.dart` 已覆盖趋势输出；分组/排序口径未与 5.1.1 逐项对拍） | 同输入同输出 | 分析计算动作 |
| G-29 | 口径文案：学分≤0 →「学分为零或缺失，不计入学分加权统计」 | `lib/ui/grade_analytics.dart:127-132` | 缺失 | 原文文案 | 计算动作 |
| G-30 | 口径文案：无分数且无绩点 →「成绩为文字状态，且没有教务绩点，不计入数值绩点」 | `lib/ui/grade_analytics.dart:133-138` | 缺失 | 原文文案 | 计算动作 |
| G-31 | 口径文案：原始绩点/低于 60 计 0/公式「成绩 / 10 - 5」+「；按 X 学分加权」 | `lib/ui/grade_analytics.dart:139-148` | 缺失 | 三分支原文一致 | 计算动作 |
| G-32 | 绩点试算入口：仅未隐藏成绩时显示，`calculate_outlined` 图标+「预计成绩与目标绩点试算」 | `lib/ui/grades_page.dart:252-255, 541-545` | 部分（0.1.9、0.1.13 实测入口文案；图标与隐藏联动未对照） | 入口样式与隐藏联动 | 按钮组件、页面动作 prompt |
| G-33 | 试算交互形态：`AlertDialog` 弹窗，标题「绩点试算」 | `lib/ui/grades_page.dart:557-561` | 已具备（0.1.13 实测弹窗标题「绩点试算」与三字段，`v2-0.1.13.md`） | 对话框形态 | 对话框组件 |
| G-34 | 试算默认值：目标绩点「3.50」、预计课程学分「3」、预计分数「85」 | `lib/ui/grades_page.dart:552-554` | 已具备（0.1.13 实测默认 3.50 / 3 / 85） | 预填默认值一致 | prompt 默认值 |
| G-35 | 试算字段标签「目标绩点（0–5）」「预计课程学分」「预计分数（0–100）」，数字键盘 decimal | `lib/ui/grades_page.dart:566-586` | 部分（字段为「目标绩点（0–5）」「预计学分」「预计分数（0–100）」+ decimal；第二字段名与基准「预计课程学分」不同） | 标签与键盘类型一致 | prompt 表单字段 |
| G-36 | 试算按钮：「关闭」与「计算」 | `lib/ui/grades_page.dart:601-636` | 已具备（0.1.13 实测按钮「关闭」「计算」，已脱离 0.1.9 的「继续」） | 按钮文案与关闭/计算行为 | 对话框动作 |
| G-37 | 试算错误：任一字段非数字 →「请输入有效数字」，清空结果 | `lib/ui/grades_page.dart:608-617` | 缺失 | 非数字校验提示 | 校验动作 |
| G-38 | 试算范围错误：`ArgumentError` →「请检查目标绩点、课程学分和预计分数范围」，清空结果 | `lib/ui/grades_page.dart:628-632` | 缺失 | 越界校验提示 | 校验动作 |
| G-39 | 试算结果：「试算后绩点 X.XX」+可达「达到目标约需 X.X 分（按当前N门有效成绩计算）」 | `lib/ui/grades_page.dart:591-596` | 部分（0.1.13 实测「试算后绩点 3.01」；可达行仍为「所需预计分数 X」，未用基准「达到目标约需 X.X 分（按当前N门有效成绩计算）」原文） | 结果两行原文 | 计算动作、结果渲染 |
| G-40 | 试算不可达文案「按输入学分计算，目标超过五分制上限」 | `lib/ui/grades_page.dart:595` | 已具备（0.1.13 实测不可达分支显示该原文；0.1.11 已实测「可达」分支，见 `v2-draft-plugin-2026-12-23.md`） | 不可达分支原文 | 条件渲染 |
| G-41 | 试算算法：校验 0≤目标≤5、学分>0、0≤分数≤100；预计绩点分数<60 计 0 否则 `(分数/10-5).clamp(0,5)`；projected=(points+expected×projCredits)/(credits+projCredits)；required=(target×(credits+projCredits)-points)/projCredits；reachable=required≤5；requiredScore 按 required≤0→0、<1→60、否则 `((required+5)×10).clamp(0,100)` | `lib/ui/grade_analytics.dart:151-198` | 部分（`test/v511_gpa_projection_vectors_test.dart` 8 条向量 + 0.1.9/0.1.13 设备样本；边界与「按当前N门有效成绩」样本数口径未覆盖） | 公式、边界、样本数一致 | 计算动作 |
| G-42 | 搜索框：hint「搜索课程」、前缀搜索图标、后缀清除按钮、高 34、圆角 9 | `lib/ui/grades_page.dart:263-326` | 已具备（0.1.2 实测搜索框「搜索课程」，`v2-draft-plugin-2026-12-23.md`；清除按钮与 34 高/9 圆角未对照） | 搜索框与清除交互一致 | 输入框组件 |
| G-43 | 搜索算法：`trim().toLowerCase()` 后按 `courseName` 包含匹配 | `lib/ui/grades_page.dart:184-189` | 部分（有搜索框；匹配字段与大小写规则未见验收） | 课程名不区分大小写包含 | 筛选动作 |
| G-44 | 类型筛选选项「全部」「必修」「限选」「任选」「体育」；匹配 `courseType+nature` 包含，体育看 `courseName` 含「体育」 | `lib/ui/grades_page.dart:60-74, 1193-1203` | 部分（0.1.2 以 Chips 展示五选项；v5.1.1 为下拉菜单，匹配规则未见验收） | 菜单形态与包含匹配一致 | 下拉菜单、筛选动作 |
| G-45 | 只看不及格开关：`error_outline_rounded` 图标、tooltip「只看不及格」、激活为 danger 配色 | `lib/ui/grades_page.dart:334-341, 1241-1285` | 部分（0.1.14 实测「只看不及格/显示全部」切换，`v2-0.1.14.md`；方形图标与 danger 激活配色未对照） | 方形图标开关与激活态 | 筛选开关 |
| G-46 | 筛选管线顺序：不及格 → 类型 → 关键词 → 排序 | `lib/ui/grades_page.dart:176-190` | 缺失（v2 组合顺序未见记录） | 叠加顺序一致 | 筛选管线 |
| G-47 | 明细标题行：「成绩明细」+数量或「已隐藏」+展开/收起图标，点击整行切换折叠 | `lib/ui/grades_page.dart:347-375` | 部分（0.1.35 明细区无独立标题行/数量/折叠节点） | 标题、计数、折叠一致 | 折叠组件 |
| G-48 | 隐藏态明细占位文案「成绩明细已隐藏」 | `lib/ui/grades_page.dart:385-389` | 已具备（0.1.13 实测「成绩明细已隐藏」） | 隐藏态文案一致 | 条件渲染 |
| G-49 | 明细空态三分支：「没有匹配「query」的课程」/「没有不及格记录」/「这个学期暂无成绩」 | `lib/ui/grades_page.dart:392-405` | 部分（现有空态为「还没有成绩数据」「没有不及格的课程」；三分支原文中的学期分支不存在） | 三分支原文与触发条件 | 条件渲染 |
| G-50 | 排序菜单：tooltip「排序方式」、默认标签「排序」、选项「默认顺序」「按学分」「按成绩」「按绩点」、当前项勾选、激活 accent | `lib/ui/grades_page.dart:377-381, 1400-1476` | 部分（排序项为「分数从高到低/学分/课程名」，无「排序方式」tooltip 与「默认顺序」，与基准四项文案不同） | 选项、标签、勾选一致 | 下拉菜单组件 |
| G-51 | 排序算法：学分/分数/绩点均降序，缺值按 0/-1/-1 处理；默认顺序保持原列表 | `lib/ui/grades_page.dart:80-100` | 部分（已有分数/学分/课程名三种排序；缺值 0/-1/-1 与「默认顺序」保持原列表未对拍） | 排序规则同输入同输出 | 排序动作 |
| G-52 | 成绩行卡片：GlassCard 圆角 13、内边距 14/12、底边距 8、不及格 danger 边框 | `lib/ui/grades_page.dart:1050-1059` | 缺失（audit 明确当前非原版密集卡片样式） | 卡片结构、圆角、边框对齐 | 成绩行卡片组件 |
| G-53 | 成绩行标题：课程名 14px 单行省略+「重修」标签（`nature` 含重修）+`courseType` 标签+「学位课」标签（`pdfPlan` 命中） | `lib/ui/grades_page.dart:1066-1100` | 部分（v2 有成绩行；三类标签及判定未见验收） | 标签文案、颜色与判定一致 | 标签组件、学位课匹配动作 |
| G-54 | 成绩行副行：「X 学分 · 绩点 Y」（可带学期） | `lib/ui/grades_page.dart:1101-1112` | 部分 | 拼接格式一致 | 行渲染 |
| G-55 | 成绩行右侧分数：`scoreText ?? score ?? '--'`，19px 粗体；≥85 success、≥70 accent、其余 warning、不及格 danger；有 `score` 且 `scoreText` 时追加小字「分」 | `lib/ui/grades_page.dart:1041-1048, 1119-1144` | 部分 | 颜色阈值与「分」后缀一致 | 行渲染 |
| G-56 | 行内小标签样式：圆角 4、9px 加粗、12% 透明底色 | `lib/ui/grades_page.dart:1153-1176` | 缺失 | 视觉样式对齐 | 标签组件 |
| G-57 | 分段条顶部避让：`topBarInset(context) + 4` | `lib/ui/grades_page.dart:1492-1500` | 部分 | 悬浮顶栏避让一致 | 安全区布局 |
| G-58 | 学期列表数据源：`semestersWithGrades` 仅含有成绩的学期、按 `startDate` 倒序；「全部」标签「全部修读记录」 | `lib/ui/state/grade_exam_queries.dart:55-64` | 缺失 | 学期下拉数据规则一致 | 查询动作 |
| G-59 | `statsFor(semesterId)`：null 取累计统计，指定学期取 `statsOf` | `lib/ui/state/grade_exam_queries.dart:39-44` | 部分（v2 范围联动未见验收） | 范围联动统计 | 查询动作 |
| G-60 | `gradesFor(semesterId)`：null 取全部成绩，指定学期取 `gradesOf` | `lib/ui/state/grade_exam_queries.dart:47-52` | 部分 | 范围联动列表 | 查询动作 |

## 2. 考试模块（`lib/ui/exams_page.dart`、`lib/ui/state/grade_exam_queries.dart`）

> 源文件核对：`v5.1.1` 的考试页没有「全部考试/进行中/即将开始/时间待确认」状态筛选控件，页面按 `ExamPhase` 分组并以分组标题展示（`lib/ui/exams_page.dart:248-275, 335-345`）；「全部考试」是学期范围下拉的首项文案（`:231-235`）。计划 A3 中提到的「状态筛选」在基准源码中不存在，矩阵按源码登记。

| 编号 | 条目（控件/文案/交互/算法/数据字段） | v5.1.1 证据（文件+行号） | 当前 v2 草稿状态 | 目标实现 | 需要的通用底座能力 |
| --- | --- | --- | --- | --- | --- |
| E-01 | `nearestUpcomingExam`：仅取 `ExamPhase.upcoming`，按 `startsAt` 升序取第一场 | `lib/ui/exams_page.dart:20-25` | 已具备（0.1.13 实测最近一场取 12/24 考试而非 12/26、1/6，`v2-0.1.13.md`） | 最近一场考试选择算法一致 | 考试状态计算动作 |
| E-02 | `reviewExamDateChanged`：复习任务 `relatedExamAt` 与考试当前日期不同（年月日任一不同）时显示「改期」 | `lib/ui/exams_page.dart:27-35` | 部分（宿主快照按年月日比较生成 `examDateChanged`，0.1.38 视图以 `when` 渲染「改期」徽标；无专项测试与设备记录） | 日期变更判定一致 | 计算动作、条件渲染 |
| E-03 | 无考试空态：`event_note_outlined` 图标、标题「还没有考试安排」、说明「教务系统公布考试安排后，同步一次就会显示在这里，\n并自动计算倒计时与考场信息。」、按钮「手机号登录 / 同步」跳设置页 | `lib/ui/exams_page.dart:220-228` | 已具备（0.1.29 实测空态原文、`eventNote` 图标与「手机号登录 / 同步」按钮，`v2-0.1.29-exam-review.md`） | 空态原文、图标、按钮跳转一致 | 空态组件、页面动作路由 |
| E-04 | 学期范围：首项「全部考试」+有考试学期；失效范围回退全部 | `lib/ui/exams_page.dart:230-245`；`lib/ui/state/grade_exam_queries.dart:77-86` | 已具备（0.1.26 实测「全部考试」+学期下拉与过滤；0.1.29 实测无效范围回退并跨重启恢复） | 学期下拉数据与回退规则一致 | 下拉选择组件、查询动作 |
| E-05 | 按 `ExamPhase.values` 分组；组内无日期排最后，已结束组按时间倒序，其余正序；最近一场考试从「即将开始」组移除 | `lib/ui/exams_page.dart:247-269` | 部分（0.1.38 视图四组齐备并用 `varNotEquals: 0` 守卫；`verify_v2_0_1_38_exam_flow.dart` 合成覆盖相位、排序与最近一场移除；无设备） | 分组与排序算法一致 | 考试状态计算动作 |
| E-06 | 分组标签：「进行中」「即将开始」「时间待确认」「已结束」 | `lib/ui/exams_page.dart:270-275` | 部分（0.1.38 视图含「进行中」组，四个分组标签齐备；无设备复验） | 四个标签原文 | 分组渲染 |
| E-07 | 分组标题格式「${标签} · ${数量}」，仅非空组显示 | `lib/ui/exams_page.dart:335-345` | 已具备（0.1.13 实测「即将开始 · 2」「时间待确认 · 1」「已结束 · 2」） | 标题格式与空组隐藏 | 分组渲染 |
| E-08 | 下拉刷新：`pullToRefresh` 开启时执行 `SyncScope.exams` 并弹验证码框 | `lib/ui/exams_page.dart:277-285` | 缺失（考试页无下拉刷新与验证码交互；`v2-0.1.29-exam-review.md` 亦列为未覆盖） | 下拉同步考试与验证码交互 | 下拉刷新、考试同步动作、验证码组件 |
| E-09 | 考试列表内边距：`Breakpoint.pagePadding / 8 / pagePadding / bottomPad` | `lib/ui/exams_page.dart:286-294` | 部分 | 间距与嵌入底部留白一致 | 布局安全区 |
| E-10 | 考试学期选择器：与成绩页同款外观，tooltip「切换学期」、日历图标、圆角 11、菜单圆角 13 | `lib/ui/exams_page.dart:296-301, 473-569` | 缺失 | 与 5.1.1 同款下拉 | 下拉选择组件 |
| E-11 | 失效复习任务提示卡：`event_busy_outlined` 图标、标题「${task.title} · 考试安排已取消或已移除」、副标题「请确认是否还需要这项复习任务。」、删除按钮 tooltip「删除复习任务」 | `lib/ui/exams_page.dart:303-319` | 部分（0.1.29 已实现失效任务独立区与标题/副标题；设备合成夹具验收仍列未覆盖） | 孤儿任务卡与删除交互一致 | 任务状态判定、日历事件删除 |
| E-12 | 最近一场考试卡头部：`primaryContainer` 底色、`push_pin_outlined` 图标、「最近一场考试」、右侧倒计时 | `lib/ui/exams_page.dart:372-393` | 已具备（0.1.13 实测「最近一场考试」+「还有 11 小时」；底色与图钉图标未对照） | 卡片结构与文案一致 | 考试卡片组件 |
| E-13 | 最近考试信息：课程名 17px；信息行用「 · 」拼接「M月D日」「开始时刻」「地点」「座位 no」；学期行「学期名 · 第 N 周」 | `lib/ui/exams_page.dart:394-409` | 缺失 | 字段顺序与拼接格式一致 | 周次计算动作 |
| E-14 | 复习任务行：完成态 `check_circle`/未完成 `menu_book_outlined`；文本「${title} · ${M/D HH:mm}」；未完成显示「待完成」；日期变化显示「改期」；关闭图标 tooltip「删除复习任务」 | `lib/ui/exams_page.dart:411-441` | 缺失 | 任务行样式、状态、按钮一致 | 日历任务组件、条件渲染 |
| E-15 | 添加复习按钮：`add_task_rounded` 图标，文案「安排复习」，已有任务时为「再加一项」 | `lib/ui/exams_page.dart:442-449` | 已具备（0.1.29 实测「安排复习」→有任务时「再加一项」） | 按钮文案随任务数切换 | 按钮组件 |
| E-16 | 倒计时算法：无开始时间「时间待确认」；<60 分钟「还有 N 分钟」；<1440 分钟「还有 N 小时」；否则按自然日差「还有 N 天」 | `lib/ui/exams_page.dart:455-461` | 缺失 | 倒计时分支文案一致 | 时间计算动作 |
| E-17 | 日期格式：`M月D日` | `lib/ui/exams_page.dart:463` | 缺失 | 日期格式一致 | 格式化工具 |
| E-18 | 安排复习日期选择：初始为考试日前 3 天（不早于今天），`firstDate=今天`、`lastDate=考试日`，helpText「选择复习日期」 | `lib/ui/exams_page.dart:75-90` | 已具备（0.1.25 实测默认考试日前 3 天并受今日下限钳制、helpText 与日期禁用，`v2-0.1.25-exam-date-time.md`） | 日期选择范围与默认值一致 | 日期选择组件 |
| E-19 | 复习冲突校验：同一考试同一天已有未完成复习任务 → SnackBar「这场考试当天已有待完成的复习任务」 | `lib/ui/exams_page.dart:91-103` | 已具备（0.1.29 实测同名提示，`v2-0.1.29-exam-review.md`） | 冲突判定与提示原文 | 日历查询、校验动作 |
| E-20 | 复习时间选择：默认 19:00，选择早于当前时间 → SnackBar「请选择当前时间之后的复习时段」 | `lib/ui/exams_page.dart:104-121` | 已具备（0.1.25 实测默认 19:00 与 24 小时制选择器；0.1.29 实测过去时间提示原文） | 默认时间与过去时间校验 | 时间选择组件、校验动作 |
| E-21 | 写入复习任务：标题「${courseName}复习」、时长 90 分钟、`relatedExamId`、`relatedExamAt`；成功 SnackBar「复习任务已添加」/失败「保存失败，请检查所选时间」 | `lib/ui/exams_page.dart:122-132` | 缺失 | 写入字段与提示文案一致 | 日历任务写入动作 |
| E-22 | 改期复习任务：日期 helpText「重新安排复习日期」（初始值夹在今日至考试日）、时间初始为原开始时刻、过去时间拦截；保留标题/时长/地点/提醒/完成态更新；成功「复习安排已更新」/失败「保存失败，请重试」 | `lib/ui/exams_page.dart:135-191` | 已具备（0.1.29 实测改期回填、保存后保留原时段、提示「复习安排已更新」；失败文案「保存失败，请重试」未单独核对） | 改期流程、字段保留与提示一致 | 日期时间选择、日历任务更新 |
| E-23 | 倒计时自动刷新：`Timer.periodic` 每 1 分钟 `setState`，销毁时取消 | `lib/ui/exams_page.dart:194-204` | 已具备（0.1.29 `onTick` 每分钟刷新，隐藏路由暂停、重新可见时执行 `onLoad`，`test/declarative_components_test.dart`） | 每分钟刷新倒计时 | 页面定时刷新 |
| E-24 | 考试卡日期块：`M/D` 粗体、星期名、`第N周`（学期存在时） | `lib/ui/exams_page.dart:626-669` | 部分（视图日期块为 `dateShort`/`weekdayName`/`weekText` 三段；0.1.13 实测「12/26 周六 第17周」；粗体与字号未对照） | 日期块三段结构 | 考试卡片组件、周次计算 |
| E-25 | 星期名映射「周一」…「周日」 | `lib/ui/exams_page.dart:798-801` | 缺失 | 星期名一致 | 格式化工具 |
| E-26 | 天数算法：按自然日 0 点比较（跨零点算一天），避免 `inDays` 截断把明天显示为今天 | `lib/ui/exams_page.dart:584-595` | 缺失 | 自然日差算法一致 | 时间计算动作 |
| E-27 | 无日期考试紧凑行：圆角 11、`schedule_rounded` 图标、课程名 13px 单行省略、右侧「时间待定」 | `lib/ui/exams_page.dart:602-609, 760-796` | 缺失 | 紧凑行样式与文案一致 | 考试行组件 |
| E-28 | 临近考试高亮：`days 0..3` 且非 muted 时边框 warning 40% 透明 | `lib/ui/exams_page.dart:610-621` | 缺失 | 3 天内预警边框 | 条件样式 |
| E-29 | 考试时间文案：「时间待定」/「开始 - 结束」/「开始 开始 · 结束待定」三分支 | `lib/ui/exams_page.dart:691-698` | 缺失 | 三分支原文一致 | 条件渲染 |
| E-30 | 考试批次 `examBatch` 非空时展示在时间旁 | `lib/ui/exams_page.dart:700-701` | 缺失 | 批次字段渲染 | 字段渲染 |
| E-31 | 地点行：`place_outlined` 图标+「地点 · 座位 no」，无地点则不渲染，单行省略 | `lib/ui/exams_page.dart:704-729` | 缺失 | 地点与座位拼接规则一致 | 字段渲染 |
| E-32 | 右侧状态徽标：未结束且 `days≥0` 显示「进行中」/「今天」/「N 天后」，3 天内 warning 色 | `lib/ui/exams_page.dart:733-753` | 部分（0.1.13 实测「2 天后」「13 天后」；`dayText` 徽标固定 warning 色，未按 3 天阈值着色） | 徽标文案与颜色阈值一致 | 考试状态计算 |
| E-33 | 已结束卡片 muted：日期块灰底、标题次级色、边框不预警、无倒计时徽标 | `lib/ui/exams_page.dart:630-632, 662-664, 681-683, 618` | 缺失 | muted 样式一致 | 条件样式 |
| E-34 | 考试查询排序：`exams` 按 `startsAt` 升序、null 排最后 | `lib/ui/state/grade_exam_queries.dart:96-108` | 缺失 | 排序规则一致 | 查询动作 |
| E-35 | `examsFor(semesterId)`：null 返回全部考试，指定学期按 `semesterId` 过滤 | `lib/ui/state/grade_exam_queries.dart:67-74` | 已具备（0.1.26 实测选 2025-2026-2 后仅剩该学期 1 场考试） | 范围过滤一致 | 查询动作 |
| E-36 | `hasAnyExam`：判断全局是否存在考试记录 | `lib/ui/state/grade_exam_queries.dart:111` | 缺失 | 空态判定一致 | 查询动作 |
| E-37 | `upcomingExamsAt(now)`：未来 21 天内且开始时间晚于 now 或当前为 ongoing 的考试 | `lib/ui/state/grade_exam_queries.dart:114-122` | 缺失 | 21 天窗口与进行中纳入规则 | 时间计算动作 |
| E-38 | 考试页空/非空判定基于仓库 `document.exams` 全量数据 | `lib/ui/exams_page.dart:218-228` | 部分（0.1.4 有空态，判定口径未见记录） | 全量考试为空才显示空态 | 查询动作 |
| E-39 | 考试页嵌入成绩页时的 `bottomPad` 参数：传入则覆盖默认 `bottomNavPadding` | `lib/ui/exams_page.dart:52-63` | 部分（0.1.4 嵌入已验证） | 嵌入与独立页两种底部留白 | 布局参数 |
| E-40 | 状态筛选控件：v5.1.1 源码无此控件（仅分组标题与学期下拉） | `lib/ui/exams_page.dart:248-275, 335-345` | 已具备（按源码口径登记：0.1.35 考试页只有学期下拉与分组标题，无状态筛选） | 以 5.1.1 源码为准，不新增状态筛选；修正计划 A3 表述 | 无 |

## 3. 学分与培养方案模块（`lib/ui/credit_page.dart`、`lib/ui/credit_model.dart`、`lib/ui/plan_page.dart`、`lib/school/degree_courses.dart`、`lib/fetch/plan_pdf.dart`、`lib/fetch/plan_links.dart`、`lib/school/school.dart`、`lib/school/swust_school.dart`）

| 编号 | 条目（控件/文案/交互/算法/数据字段） | v5.1.1 证据（文件+行号） | 当前 v2 草稿状态 | 目标实现 | 需要的通用底座能力 |
| --- | --- | --- | --- | --- | --- |
| C-01 | 一级维度枚举标签「按性质」「按状态」「按学期」 | `lib/ui/credit_page.dart:36-48` | 已具备（0.1.24 实测三维度分段切换，`v2-0.1.24-credit-groups.md`） | 三维度分段控件 | segmented（已有） |
| C-02 | 学分页 AppBar 标题「学分修读进度」19px，内容限宽 760 | `lib/ui/credit_page.dart:76-88` | 部分（0.1.24 实测标题「学分修读进度」19px 与内部返回路由；内容限宽 760 未对照） | 标题与布局一致 | 页面路由、内容限宽 |
| C-03 | 无培养方案空态：`school_outlined` 图标、标题「还没有培养方案数据」、说明「在教务系统同步一次后，这里会显示培养方案的全部课程、\n已修学分与还差多少。」 | `lib/ui/credit_page.dart:85-86, 91-115` | 部分（0.1.8 实测空态为「暂无培养方案数据」；0.1.35 无三行原文空态，只有分组空态「这个筛选下没有课程」） | 空态原文与图标一致 | 空态组件 |
| C-04 | 页面区块顺序：总览卡→通识选修卡→教务培养方案要求卡（有数据时）→维度分段→二级筛选→分组列表→空筛选提示 | `lib/ui/credit_page.dart:142-202` | 部分（0.1.17/0.1.24 实测区块顺序为总览→通识→要求→三维度分组；间距 16/9/18 未对照） | 区块顺序与间距 16/9/18 对齐 | 页面布局编排 |
| C-05 | 一级维度切换：分段控件选中 accent 底白字、160ms；切换维度清空二级筛选 | `lib/ui/credit_page.dart:64-70, 163-168, 734-789` | 已具备（0.1.24 实测切换维度清空二级筛选并回到「全部」；160ms 动画未逐帧对照） | 分段交互与筛选联动 | segmented、状态绑定 |
| C-06 | 二级筛选项：仅分组数>1 时显示；首项「全部」，其余「$组名 · $数量」，横向滚动 chip | `lib/ui/credit_page.dart:171-178, 252-259, 793-848` | 已具备（0.1.24 实测「全部 / 必修 · 14 / 限选 · 2 / 任选 · 4」等动态计数 chips） | chip 选项与计数格式一致 | 筛选 chip 组件 |
| C-07 | 分组键与排序：性质按必修→限选→任选→其他；状态按已修→在修→未修；学期按字典正序且「未安排」最后 | `lib/ui/credit_page.dart:206-232, 234-250` | 部分（分组键与排序由宿主 `groupedCollection` 实现，0.1.24 实测组序正确；学期维度「未安排」垫底未逐项对拍） | 分组键与排序规则一致 | 分组动作 |
| C-08 | 数据过期提示：分组键为「未安排」且课程数>30 时显示提示条、「同步」按钮；文案「有 N 门课没有建议学期。教务系统其实给每门计划内课程都排了学期，这多半是本地数据过期——同步一次就好。」；点击执行全量同步并弹验证码，完成后 SnackBar 展示结果；忙碌态转圈 | `lib/ui/credit_page.dart:188-189, 1094-1167` | 缺失（阈值、提示条与一键同步都未接入，`v2-0.1.24-credit-groups.md` 列为未完成） | 阈值、文案、全量同步与忙碌态一致 | 条件渲染、全量同步动作、验证码 |
| C-09 | 筛选无结果文案「这个筛选下没有课程」 | `lib/ui/credit_page.dart:197-201` | 已具备（0.1.24 实测分组空态「这个筛选下没有课程」） | 空结果文案一致 | 条件渲染 |
| C-10 | 教务培养方案要求卡：仅 `requiredCredit>0` 节点显示；标题「教务培养方案要求」、说明「按教务系统同步的要求节点展示。课程替代和学分认定以学校审核结果为准。」；每行右侧「已满足」/「待教务核实」/「已修 X / Y 学分」 | `lib/ui/credit_page.dart:262-335` | 部分（0.1.17 实测标题、说明与 4 个节点「已修 X / Y 学分」；「已满足」「待教务核实」两态未实现） | 过滤条件、文案与三种状态一致 | 卡片组件、条件渲染 |
| C-11 | 通识选修卡：标题「通识选修」、右侧已得/要求（整数不带小数，小数 1 位）、图标随全满足切换、底部提示「通识选修学分已修满」或「距毕业还差 X 学分通识选修。教务系统不返回通识课分类，这里按课程名关键词认定；若与实际不符，把课程名反馈给开发者补规则。」 | `lib/ui/credit_page.dart:354-429, 492-493` | 部分（0.1.17 实测「通识选修 3 / 5」与「距毕业还差…」提示；「学分已修满」分支与数字格式切换未对照） | 卡片结构、数字格式与两套提示原文 | 卡片组件、学分计算动作 |
| C-12 | 通识子项行：圆点颜色（满足 success/未满足 outline）、要求名、证据行（命中课程名去重、排除与要求同名、用「、」连接）、右侧「已得 / 要求」 | `lib/ui/credit_page.dart:431-501` | 部分（0.1.17 实测「国家安全教育 1 / 1」「其他任选通识课 7 / 2」与命中课程名行；圆点颜色与去重/同名排除规则未对照） | 子项行与证据规则一致 | 计算动作、列表渲染 |
| C-13 | 总览卡主指标：「计划内已修 / 需修」1 位小数、右侧完成百分比 1 位小数；副行「计划内已修 / 需修学分 · 累计已修 X」 | `lib/ui/credit_page.dart:510-571` | 已具备（0.1.17 实测「37.0 / 54.0」「68.5%」「计划内已修 / 需修学分 · 累计已修 37.0」） | 主指标格式与副行原文 | 统计卡组件 |
| C-14 | 总览分段进度条：按必修已得/必修未得/选修已得/选修未得四段，flex 按 `value*10` 取整 | `lib/ui/credit_page.dart:574-594, 644-647` | 缺失（只有单条 progress，四段比例条未实现） | 四段比例条一致 | 分段进度条组件 |
| C-15 | 图例「必修 earned/total」「选修 earned/total」1 位小数 | `lib/ui/credit_page.dart:596-612, 696-730` | 缺失（0.1.35 学分页无必修/选修图例节点） | 图例文案与格式一致 | 图例组件 |
| C-16 | 次要指标：「在修」（>0 显示 1 位小数，否则「0」，success）、「还差」（1 位小数，warning） | `lib/ui/credit_page.dart:614-637, 651-694` | 部分（0.1.17 实测在修 7.0、还差 17.0；success/warning 配色与 0 值显示未对照） | 两项指标与颜色一致 | 指标组件 |
| C-17 | 修读状态：`StudyStatus` 文案「已修」「在修」「未修」；`completed` 优先，其次 `status=='1'` 为在修，其余未修 | `lib/ui/credit_model.dart:24-43` | 部分（0.1.24 实测状态维度 chips「已修 · 14 / 在修 · 2 / 未修 · 4」；判定优先级未对拍） | 状态判定与标签一致 | 计算动作 |
| C-18 | 通识达成计算：仅统计 `completed` 且 `matches(courseName, category)` 的课程；学分取 `credit ?? planCredit ?? 0`；`satisfied = earned >= required`；`remaining` 下限 0 | `lib/ui/credit_model.dart:61-104` | 部分（`match_requirements` 动作 + 0.1.17 实测三项通识学分；`credit ?? planCredit ?? 0` 与 remaining 下限未对拍） | 计算规则一致 | 计算动作 |
| C-19 | `evaluateGeneralRequirements` 逐项生成状态列表 | `lib/ui/credit_model.dart:107-112` | 部分（0.1.17 实测三项逐项结果；批量边界未对拍） | 批量评估一致 | 计算动作 |
| C-20 | 学期分组模型：`groupBySemester` 按 `semesterName ?? '未安排学期'`，未安排排最后、其余倒序；`SemesterGroup` 汇总学分/门数/已修学分/全完成 | `lib/ui/credit_model.dart:115-154` | 部分（0.1.24 实测按学期维度分组；「未安排」垫底与组内汇总字段未对拍） | 分组模型一致 | 分组动作 |
| C-21 | `CreditSummary` 口径：`planEarned=requiredEarned+electiveEarned`；`remaining=max(0, requiredTotal-planEarned)`；`ratio=planEarned/requiredTotal`（clamp 0–1） | `lib/ui/credit_model.dart:157-198` | 部分（0.1.17 实测 37.0/54.0、68.5%、必修 30.5/43.5、选修 6.5/10.5 与基准一致；clamp 边界未覆盖） | 口径与边界一致 | 计算动作 |
| C-22 | `CreditSummary.from`：计划内为 `inPlan`；已修为全部 completed；在修仅计划内；未修仅计划内 pending；必修按 `courseType` 含「必修」 | `lib/ui/credit_model.dart:201-229` | 已具备（0.1.17 实测 37.0/54.0、在修 7.0、还差 17.0 与 v5.1.1 一致，见 `v2-0.1.17.md`；口径由宿主快照与 `credit_summary` 提供） | 计划内外、在修/未修口径一致 | 计算动作 |
| C-23 | 分组默认展开：仅标题为「未修」的组默认展开 | `lib/ui/credit_page.dart:868-871` | 已具备（0.1.24 实测默认只有「未修」组展开） | 默认展开规则一致 | 折叠组件 |
| C-24 | 分组头：颜色圆点（必修/已修 accent、限选/在修 success、任选/未修 warning）、标题、`N 门`、`X.X 分`、展开图标；点击切换 | `lib/ui/credit_page.dart:879-958` | 已具备（0.1.24 实测「必修 / 14 门 / 43.5 分」等分组头、圆点与折叠；三色映射未逐色对照） | 圆点配色、计数、学分与展开 | 折叠组件、分组渲染 |
| C-25 | 课程瓦片标题行：课程名 12.5px 单行省略+性质标签（必修 accent，其他 success）+非已修状态标签（warning） | `lib/ui/credit_page.dart:970-1012` | 已具备（0.1.24 实测课程名 12.5 + 性质 tag + 未修 tag，已修不显示状态 tag） | 标题、标签颜色与条件 | 课程瓦片组件、标签 |
| C-26 | 课程瓦片副行：「建议 ${suggestedSemester}」与 `category` 用「 · 」拼接，9.5px | `lib/ui/credit_page.dart:1013-1027` | 已具备（0.1.24 实测「建议 2026-2027-2 · 专业课」；9.5px 未对照） | 副行拼接规则 | 字段渲染 |
| C-27 | 课程瓦片右侧：学分 1 位小数；已修且 `scoreText` 非空时追加成绩文本 | `lib/ui/credit_page.dart:1032-1056` | 部分（0.1.24 实测右侧学分 12.5 与已修课程成绩；1 位小数与追加规则未对照） | 学分与成绩展示规则 | 字段渲染 |
| C-28 | 课程标签样式：圆角 3、8.5px 加粗、13% 透明底色 | `lib/ui/credit_page.dart:1064-1088` | 缺失 | 标签样式一致 | 标签组件 |
| C-29 | 通识要求数据：国家安全教育 1 学分（匹配「国家安全」）、美育通识课 2 学分（匹配美育/艺术/音乐/美术/鉴赏/书画/舞蹈/戏剧）、其他任选通识课 2 学分（匹配「通识」） | `lib/school/swust_school.dart:67-88` | 已具备（0.1.17 实测国家安全教育 1/1、美育通识课 0/2、其他任选通识课 7/2，与基准一致，见 `v2-0.1.17.md`） | 三项要求与关键词迁入插件资产 | 学分规则数据资产 |
| C-30 | 通识匹配算法：`matchers` 为空返回 false；`'$courseName $category'` 包含任一非空关键词即命中 | `lib/school/school.dart:202-210` | 缺失 | 匹配规则一致 | 计算动作 |
| C-31 | `GeneralRequirement` 字段：name、credit、note、matchers | `lib/school/school.dart:177-200` | 缺失 | 数据模型与插件资产字段一致 | 通用模型 |
| C-32 | 学分页路由 `showCreditPage`：`Navigator.push(MaterialPageRoute)` | `lib/ui/credit_page.dart:29-33` | 已具备（0.1.8 实测页面内路由进入学分进度子页） | 与 5.1.1 相同的推入页 | 页面内 routes（已有） |
| C-33 | 培养方案页 AppBar「培养方案」；未获取到方案时展示 `picture_as_pdf_outlined` 图标与 `issue ?? '尚未获取培养方案 PDF'` | `lib/ui/plan_page.dart:23-42` | 缺失（0.1.35 无培养方案页；`pdfPlan` 只在宿主只读投影 `lib/data/legacy_vault_view.dart` 出现） | 页面入口、标题、空态一致 | 页面路由、空态组件 |
| C-34 | 培养方案空态说明「登录后执行全量同步，应用会自动从教务系统下载并解析你的培养方案。」+ 按钮「前往账号与同步」跳数据源页 | `lib/ui/plan_page.dart:44-57` | 缺失 | 说明与按钮跳转一致 | 页面动作路由 |
| C-35 | 已缓存方案但存在 issue 时的提示「$issue，以下为上次成功解析的内容。」 | `lib/ui/plan_page.dart:82-86` | 缺失 | 问题提示原文 | 条件渲染 |
| C-36 | 方案头卡：专业名、来源「教务系统 PDF · ${fetchedAt 本地时间前16位 ?? '已缓存'}」、「仅列出成功识别的课程，完整要求以教务原文为准。」、学院与「${version} 版」、统计「课程记录 N 条」「总学分 / —」 | `lib/ui/plan_page.dart:106-178` | 缺失 | 头卡字段、文案与空值符号一致 | 方案头卡组件 |
| C-37 | 学分数值格式：最多 2 位小数并去掉末尾 0，null 显示「—」 | `lib/ui/plan_page.dart:258-259` | 缺失 | 格式化规则一致 | 格式化工具 |
| C-38 | 学期区块：「第 N 学期」+「N 条 · X 学分」；同学期同课程（code+去空白/统一连字符后的名称）合并，多条显示「原表 N 条 · 学分（学时）」、右侧「待核对」，单条显示学分 | `lib/ui/plan_page.dart:180-256` | 缺失 | 合并与核对规则一致 | 分组动作、数据渲染 |
| C-39 | `DegreeCourse` 字段与 JSON：code、name（trim）、credit、semester、hours、isDegree | `lib/school/degree_courses.dart:7-44` | 缺失 | 字段与旧 `pdfPlan` JSON 兼容 | 数据模型/迁移映射 |
| C-40 | `DegreeCoursePlan` 字段与序列化：major/college/version/totalCredits/fetchedAt/courses/allCourses；`degreeCourses` 优先 `isDegree==true` 否则旧 `courses`；`bySemester` 忽略空学期；`toJson` 写 allCourses，`fromJson` 兼容 `degreeCourses` 与 `courses` | `lib/school/degree_courses.dart:46-127` | 缺失（旧 `pdfPlan` 需迁移且不丢） | 模型 round-trip 与旧格式兼容 | 数据模型、迁移映射 |
| C-41 | 学位课匹配：方案为空返回 false；课程名为空返回 false；循环学位课，双方 code 非空时按 code 相等判定（不等则 continue），否则按去空白（含全角空格）后的名称相等 | `lib/school/degree_courses.dart:129-166` | 缺失 | 匹配顺序与归一化规则一致 | 匹配动作 |
| C-42 | 专业匹配 `planFor`：精确相等优先；否则双向包含，取名称最长者；null/空返回 null | `lib/school/degree_courses.dart:168-186` | 缺失 | 匹配规则一致 | 匹配动作 |
| C-43 | `CreditProgress`：`ratio=earned/required`（clamp 0–1，缺要求返回 null）；`missingCredits=max(0, required-earned)` | `lib/school/degree_courses.dart:189-230` | 缺失 | 进度计算一致 | 计算动作 |
| C-44 | `computeProgress`：方案按 code/去空白名称建索引；成绩优先 code 命中否则名称命中；未命中且课程名非空记入 `unknown`；方案侧按 code 或名称判完成，累计学分，输出 completed/remaining/unknown | `lib/school/degree_courses.dart:232-291` | 缺失 | 对照算法一致 | 计算动作 |
| C-45 | 培养方案 PDF 获取前置与候选发现：缺专业 issue「未获取到学籍专业，请重新全量同步」；先取页面 PDF 链接，空则取详情链接（最多 2 个）并可回退同源菜单页；无候选 issue「教务页面未提供可识别的培养方案 PDF 链接」；默认 issue「培养方案 PDF 下载失败，请稍后重试」 | `lib/fetch/plan_pdf.dart:23-46` | 缺失 | 失败原因原文与候选顺序一致 | PDF 获取编排、页面加载 |
| C-46 | PDF 下载校验：`viewer.html?file=` 解析为同源且无 userInfo 目标；字节 5..24MB 且以 `%PDF-` 开头；最多尝试 3 个候选；页数>150 issue「培养方案页数过多，无法自动识别个人方案」；逐页提取文本交 `parsePlanPages` | `lib/fetch/plan_pdf.dart:10, 47-105` | 缺失 | 校验、限额、页数上限与失败文案一致 | PDF 下载、PDF 解析服务 |
| C-47 | PDF 文本校验：空文本 issue「PDF 缺少文本层，暂不支持扫描版」；专业名去空格与括号后需命中且含「培养方案/培养计划」，否则「无法确认 PDF 与当前专业匹配」；年级不符「培养方案 PDF 与当前年级不匹配」；含其他专业「培养方案 PDF 包含其他专业，无法确定个人课程」 | `lib/fetch/plan_pdf.dart:108-137` | 缺失 | 四类拒绝原因原文与判定一致 | PDF 解析动作、校验动作 |
| C-48 | 课程表识别：课程号 `[A-Z]{2,4}\d{5,7}`；列正则匹配学分/总学时/理论/实践/学期(1-12)/学位标记；课程名需含中文且≤65、距课程号≤360；总学时=理论+实践；按(code,学期,名称)去重；`isDegree` 仅当页含「学位课」且行有标记；版本取「20xx版」；无课程 issue「未识别到 PDF 中的课程表，请核对教务原文」 | `lib/fetch/plan_pdf.dart:138-192` | 缺失 | 解析规则、去重与失败文案一致 | 表格/PDF 文本解析动作 |
| C-49 | `planPdfLinks` 提取范围：`a/area[href]`、`iframe/frame/embed[src]`、`object[data]`、`object param`（仅父无 data 且 name 为 src/data/movie/url/file/href）；仅同源 http/https、无 userInfo、去除 fragment、按文档顺序去重 | `lib/fetch/plan_links.dart:23-67, 161-182` | 缺失 | 元素覆盖、同源与去重规则一致 | HTML 解析动作 |
| C-50 | `planDetailLinks`：链接文字匹配「(查看\|我的\|个人\|专业\|学生\|本科\|人才)*(培养方案\|培养计划)(查看\|查询\|详情\|预览)?」；排除自身/重复/不安全/已判定 PDF/非 PDF 扩展名 | `lib/fetch/plan_links.dart:70-93` | 缺失 | 个人方案详情页发现规则一致 | HTML 解析、筛选动作 |
| C-51 | 链接安全与文本采集：`<base href>` 仅在安全同源时生效；拒绝控制字符/反斜杠；查询参数中的绝对地址或 `//` 必须解析为同源 http(s)；标签文字采集 text/title/aria-label/alt/download 与子元素 img alt/title | `lib/fetch/plan_links.dart:99-159, 211-271` | 缺失 | 安全校验与标签聚合规则一致 | URL 解析、安全过滤 |
| C-52 | PDF 判定与非 PDF 排除：`type` 含 pdf、路径 `.pdf`、查询值含 `.pdf`（支持 URL 解码）或标签含 `.pdf`；明确指向 doc/xls/ppt/zip/图片/音视频/可执行等扩展名时排除 | `lib/fetch/plan_links.dart:273-309, 402-419` | 缺失 | 判定信号与扩展名黑名单一致 | 解析与过滤动作 |
| C-53 | 方案语义与负向过滤：正向「培养方案/培养计划」或拉丁词 plan/plans/curriculum；负向中文词表（通知/公告/名单/成绩/考试/补考/校历/课表/选课/学籍/奖学金等）与拉丁词（notice/announcement/schedule/timetable/exam/exams/grade/grades/transcript/roster/application/template/guide/faq），负向仅检查标签+文件名 | `lib/fetch/plan_links.dart:332-377, 432-433` | 缺失 | 正负词表逐项一致 | 解析与过滤动作 |
| C-54 | 下载语义：`download` 属性、路径/参数/标签含 download/downfile/filedown/getfile/attachment/attach/fujian/xiaza/下载/附件，或标签含 `.pdf`；无 PDF 信号时要求命中下载语义 | `lib/fetch/plan_links.dart:311-330, 435` | 缺失 | 下载入口判定一致 | 解析与过滤动作 |
| C-55 | 专业过滤：专业变体（原文、去括号后缀、去「专业」）归一化去空白与标点；组合文本含任一变体则保留；否则按「…专业」后缀、「培养方案」前专业名、纯专业名 token、路径/查询值 token 判定为其他专业；通用词表与「学院/学部/系/部/处/中心/办公室/委员会/学校」后缀不视为专业 | `lib/fetch/plan_links.dart:443-586, 589-690` | 缺失 | 专业包含、排除与通用词表一致 | 匹配动作 |

## 4. 校历模块（`lib/ui/calendar_page.dart`、`lib/core/campus_time.dart` 校历/节假日常量、`lib/school/swust_school.dart`、`lib/school/school.dart`）

> 说明：`lib/school/swust_school.dart:54-60` 的 `calendar`/`holidays` 直接引用 `lib/core/campus_time.dart` 的 `swustCalendar`/`swustHolidays`；这两个常量不在任务列的 31 个文件内，但属于校历模块的真实基准，行号同样取自 `git show v5.1.1:lib/core/campus_time.dart`。

| 编号 | 条目（控件/文案/交互/算法/数据字段） | v5.1.1 证据（文件+行号） | 当前 v2 草稿状态 | 目标实现 | 需要的通用底座能力 |
| --- | --- | --- | --- | --- | --- |
| L-01 | 校历页入口 `showCalendarPage` 推入；AppBar「校历」19px；内容限宽 760；列表内边距 pagePadding/8/pagePadding/32 | `lib/ui/calendar_page.dart:28-73` | 部分（0.1.18 实测由综合页进入，标题为「完整校历」，与基准「校历」不同；19px 与限宽 760 未对照） | 推入页、标题、限宽与边距一致 | 页面路由、内容限宽 |
| L-02 | 页面整体顺序：学期列表 → 月历 → 放假安排 → 我的日程（仅有日程时） | `lib/ui/calendar_page.dart:74-99` | 已具备（0.1.18 实测四区块顺序，`v2-0.1.19.md`） | 四区块顺序与间距 20 对齐 | 页面布局编排 |
| L-03 | 学期列表合并：先列已同步学期（`synced=true`），再补内置校历中未同步项（`synced=false`），按开学日倒序；空列表不渲染 | `lib/ui/calendar_page.dart:108-177` | 已具备（0.1.18 实测 4 条学期合并、开学日倒序，含 2 条「未同步」内置项） | 合并、排序与空隐藏规则一致 | 数据合并动作 |
| L-04 | 学期名转换：`2026-2027-1` →「2026-2027学年第一学期」，学期序号 1/2/3 映射「一/二/三」，非法 id 原样返回 | `lib/ui/calendar_page.dart:202-210` | 已具备（0.1.18 实测「2026-2027学年第一学期」「2027-2028学年第一学期」；非法 id 原样返回未覆盖） | 名称格式一致 | 格式化工具 |
| L-05 | 日期短格式 `M/d`（开学/结束日期） | `lib/ui/calendar_page.dart:199-200` | 缺失 | 日期格式一致 | 格式化工具 |
| L-06 | 学期行样式：圆角 12、当前学期 accent 边框与图标；标题后「当前」accent 标签或「进行中」success 标签；右箭头 | `lib/ui/calendar_page.dart:224-276, 298-302` | 部分（0.1.18 实测「当前」与「进行中」徽标、查看按钮；圆角 12 与 accent 边框未对照） | 标签条件、颜色与边框一致 | 列表项组件、标签 |
| L-07 | 学期行副标题：「[未同步 · ]M/d 开学 · 共 N 周 · M/d 结束」，结束日=开学日+周数×7-1 | `lib/ui/calendar_page.dart:225, 280-293` | 已具备（0.1.18 实测「未同步 · 8/30 开学 · 共 20 周 · 1/16 结束」，结束日推导一致） | 副标题格式与结束日算法一致 | 日期计算动作 |
| L-08 | 点击学期行把月历跳到该学期开学月 | `lib/ui/calendar_page.dart:79-81, 231-235` | 已具备（0.1.18/0.1.19 实测点「查看」后月历跳到 2027 年 8 月） | 月份联动 | 状态绑定 |
| L-09 | 月历网格算法：以周一为一周起点；`lead=(weekday-1)%7`；天数取次月 0 日；行数 `ceil((lead+days)/7)`；越界日返回 null 占位 | `lib/ui/calendar_page.dart:350-356, 409-431` | 缺失 | 网格计算与 5.1.1 一致 | 月历组件 |
| L-10 | 月历头部：「月历」标签、左右箭头、「YYYY 年 M 月」、月份前后切换 | `lib/ui/calendar_page.dart:361-379` | 已具备（0.1.18 实测「2026 年 12 月」与上月/下月按钮；「月历」标签未出现） | 月份切换交互与文案一致 | 月历组件 |
| L-11 | 月历星期表头「一」「二」「三」「四」「五」「六」「日」 | `lib/ui/calendar_page.dart:390-407` | 缺失 | 表头与顺序一致 | 月历组件 |
| L-12 | 日格样式：高 40；今日 accent 圆底白字；节假日 danger 13% 圆底 danger 粗体字；普通日 textSecondary | `lib/ui/calendar_page.dart:435-482` | 缺失 | 日格配色与字重一致 | 月历组件 |
| L-13 | 节假日「休」角标：节假日下方 8px danger 粗体「休」，非节假日留 10px 占位保持行高一致 | `lib/ui/calendar_page.dart:483-495` | 缺失 | 角标与占位高度一致 | 月历组件 |
| L-14 | 今日判定：年月日与系统当天完全相等 | `lib/ui/calendar_page.dart:500-503` | 缺失 | 今日高亮一致 | 日期工具 |
| L-15 | 放假安排列表：仅保留结束日≥今天、按开始日升序、最多 8 条；标签「放假安排」；无未来假期时整块不渲染 | `lib/ui/calendar_page.dart:508-531` | 部分（0.1.18 实测「放假安排」标签与未来假期升序；8 条上限与空块隐藏未对拍） | 过滤、排序、截断与空隐藏一致 | 列表渲染、条件渲染 |
| L-16 | 放假说明文案「只列放假，不列补班——学校学生不调休，教职工的补班日学生照常放假。」 | `lib/ui/calendar_page.dart:532-543` | 缺失（0.1.35 校历页无该说明文案） | 说明文案原文 | 静态文案 |
| L-17 | 节假日行：「休」标签+假期名+右侧日期（跨年带 `yyyy/`，多天显示 `M/D–M/D`）+「 · N 天」 | `lib/ui/calendar_page.dart:549-611` | 已具备（0.1.18 实测「休 元旦 2027/1/1 · 1 天」「休 清明节 2027/4/3–4/5 · 3 天」） | 日期范围与天数格式一致 | 日期格式化 |
| L-18 | 我的日程：仅 `calendarEvents` 非空时显示；标签「我的日程」；按开始时间升序、最多 10 条 | `lib/ui/calendar_page.dart:95-98, 615-652` | 部分（0.1.18 实测「我的日程」列表与「开始时间」排序；仍带搜索框与「日程」徽标，10 条上限未实现） | 排序、截断与标签一致 | 列表渲染 |
| L-19 | 日程副行：地点「@地点」与提醒文案（≤0「准时提醒」、<60「提前 N 分钟」、整小时「提前 N 小时」、其他「提前 NhMm」）用「 · 」拼接；有提醒时前置铃铛图标；无内容不渲染 | `lib/ui/calendar_page.dart:620-642, 682-705` | 部分（日程行显示地点与备注字段；「@地点」与提醒四分支文案均未实现） | 提醒文案四分支一致 | 提醒格式化 |
| L-20 | 日程行：图标 `event_available_rounded`、标题 13px 单行省略、右侧「M/D HH:mm–HH:mm」 | `lib/ui/calendar_page.dart:653-726` | 部分（日程行有标题、徽标与开始时间；图标与「M/D HH:mm–HH:mm」时间范围格式未对齐） | 行样式与时间段格式一致 | 列表项组件 |
| L-21 | 内置校历数据：`2026-2027-1` 2026-08-31 共 20 周、`2026-2027-2` 2027-02-22 共 20 周、`2027-2028-1` 2027-08-30 共 20 周；`builtinTermOf` 统一查表 | `lib/core/campus_time.dart:290-316` | 部分（内置学期已迁入插件 flow，0.1.18 实测 2027-2028-1/2026-2027-2 与 20 周；开学日与基准逐项未核对） | 学期开学日与周数迁入插件资产 | 内置数据资产 |
| L-22 | 内置法定节假日：中秋节 2026-09-15、国庆节 2026-10-01~07、元旦 2027-01-01、清明节 2027-04-03~05、劳动节 2027-05-01~05、端午节 2027-06-09、中秋节 2027-09-15、国庆节 2027-10-01~07、元旦 2028-01-01（只记放假不记补班） | `lib/core/campus_time.dart:318-392` | 部分（节假日子集已迁入，0.1.18 实测元旦/清明/劳动/端午/中秋/国庆；与 `swustHolidays` 逐项区间未核对） | 假期名称与区间迁入插件资产 | 内置数据资产 |
| L-23 | `holidayOf(day)`：规范化到年月日后按区间闭区间匹配，命中返回假期否则 null | `lib/core/campus_time.dart:394-401` | 缺失 | 日期命中算法一致 | 日期计算动作 |
| L-24 | 学校档案校历映射：`calendar` 把 `swustCalendar` 转为 `TermDate(year,month,day,weeks)`；`holidays` 返回 `swustHolidays` | `lib/school/swust_school.dart:53-60`；`lib/school/school.dart:166-167, 71-75` | 缺失 | 档案字段由插件资产提供 | 通用校历数据模型 |

## 5. 综合页模块（`lib/ui/campus_hub_page.dart`、`lib/school/swust_school.dart`、`lib/school/school.dart`）

| 编号 | 条目（控件/文案/交互/算法/数据字段） | v5.1.1 证据（文件+行号） | 当前 v2 草稿状态 | 目标实现 | 需要的通用底座能力 |
| --- | --- | --- | --- | --- | --- |
| H-01 | 综合页列表布局：内边距 pagePadding / `topBarInset+8` / pagePadding / `bottomNavPadding` | `lib/ui/campus_hub_page.dart:137-145` | 部分（0.1.20 实测综合页可滚动、下方区块可达；内边距取值未对照） | 顶部/底部安全区与边距一致 | 布局安全区 |
| H-02 | 右上「管理综合页」按钮：`tune_rounded` 图标 + 文案 | `lib/ui/campus_hub_page.dart:147-154` | 已具备（0.1.22 实测右上「管理综合页」与 tune 图标，`v2-0.1.22-hub-manage.md`） | 按钮位置、图标、文案一致 | 按钮组件、管理对话框 |
| H-03 | 入口访问说明横幅：`wifi_off_rounded` 图标、标题「入口访问说明」、正文「校历和校园档案离线可用。教务系统需连接校园网或先登录 aTrust。」、warning 配色圆角 13 | `lib/ui/campus_hub_page.dart:159, 872-917` | 部分（0.1.22 实测 wifi_off 图标 + warning 横幅；正文已改为含「点击后在内置浏览器打开」的新文案，与基准原文不同） | 横幅文案、图标、配色一致 | 提示横幅组件 |
| H-04 | 区块排序与显隐：`hubItemOrder` 已知项在前+缺失项补后；固定项优先且保持顺序；`hubHiddenItems` 过滤隐藏区块 | `lib/ui/campus_hub_page.dart:120-135, 162-167` | 部分（0.1.22/0.1.23 实测排序、固定、隐藏生效并持久化；区块集合为 6 个且含新增「教务服务」，与基准五区块不同） | 排序、固定、隐藏算法一致 | 设置持久化、排序动作 |
| H-05 | 五个区块标题与图标：「学习」`school_outlined`、「特色培养」`auto_awesome_outlined`、「校园班车」`directions_bus_outlined`、「校园电话」`call_outlined`、「校园服务」`location_on_outlined` | `lib/ui/campus_hub_page.dart:75-119, 347-375` | 部分（0.1.22 实测五区块标题与图标齐备；另新增「教务服务」区块，超出基准区块集） | 五区块标题、图标、顺序一致 | 分组标题组件 |
| H-06 | 页尾说明卡：info 图标+「这里的内容都是公开信息，不需要登录。校历数据内置在应用里，离线也能看。」 | `lib/ui/campus_hub_page.dart:169-170, 461-495` | 部分（0.1.22 实测页尾说明卡；文案追加「新增网页入口统一收口在「教务服务」等分组中。」） | 说明文案与卡片样式 | 静态卡片 |
| H-07 | 常用链接「新教务系统」：副标题「正方 jwglxt · 课表 / 成绩 / 考试」、图标 `school_outlined`、URL `https://jwxt.swust.edu.cn/`、内网标记 | `lib/ui/campus_hub_page.dart:37-43` | 已具备（0.1.23 实测行卡图标/副标题/内网徽标/open_in_new，`v2-0.1.23-hub-rows.md`；真实浏览器可达性未验证） | 标题、副标题、图标、外链跳转一致 | 链接卡片、外链打开 |
| H-08 | 常用链接「老教务系统」：副标题「矩阵教务 · 成绩与学籍」、图标 `history_edu_outlined`、URL `https://matrix.dean.swust.edu.cn/acadmicManager/`、内网标记 | `lib/ui/campus_hub_page.dart:44-50` | 已具备（0.1.23 实测行卡标题/副标题/徽标与 open_in_new；真实浏览器可达性未验证） | 同上 | 链接卡片、外链打开 |
| H-09 | 常用链接「实验教务系统」：副标题「正方 AEXP · 实验课表」、图标 `science_outlined`、URL `https://sjjx.dean.swust.edu.cn/aexp/`、内网标记 | `lib/ui/campus_hub_page.dart:51-57` | 已具备（0.1.23 实测行卡标题/副标题/徽标与 open_in_new；真实浏览器可达性未验证） | 同上 | 链接卡片、外链打开 |
| H-10 | 常用链接「一站式服务大厅」：副标题「各类校内办事入口」、图标 `apps_outlined`、URL `https://soa.swust.edu.cn/`、内网标记 | `lib/ui/campus_hub_page.dart:58-64` | 已具备（0.1.23 实测行卡标题/副标题/徽标与 open_in_new；真实浏览器可达性未验证） | 同上 | 链接卡片、外链打开 |
| H-11 | 链接行交互：整行点击 `launchUrl(externalApplication)`；打不开 SnackBar「打不开浏览器，链接：${url}」；异常 SnackBar「链接：${url}」；右侧 `open_in_new_rounded` | `lib/ui/campus_hub_page.dart:378-458` | 部分（0.1.23 实测整行外链打开与 open_in_new；外部浏览器可达性与「打不开浏览器」文案未逐条验证） | 外链打开与失败降级文案一致 | 外链打开动作、SnackBar |
| H-12 | 内网徽标文案「需校园网 / aTrust」，warning 色、圆角 4、8.5px 加粗、8.5%–12% 透明底 | `lib/ui/campus_hub_page.dart:841-869` | 已具备（0.1.5 实测徽标文案可见） | 徽标样式与 5.1.1 一致 | 徽标组件 |
| H-13 | 校历入口卡：`event_note_outlined` 图标、标题「查看完整校历」、副标题「月历 · 放假安排 · 我的日程」、右箭头；点击 `showCalendarPage` | `lib/ui/campus_hub_page.dart:973-1025` | 已具备（0.1.23 实测行卡：eventNote 图标 + 标题 + 副标题 + 右箭头，跳转校历页） | 卡片文案、样式与页面跳转一致 | 页面路由、入口卡片 |
| H-14 | 创新班入口卡：`groups_2_outlined` 图标、标题「2026 年创新实践班」、副标题「${kInnovationClasses.length} 个班 · 负责人、师资、培养模式」、右箭头；点击 `showInnovationClassesPage` | `lib/ui/campus_hub_page.dart:919-971` | 已具备（0.1.23 实测整卡入口 + 副标题「25 个班 · 负责人、师资、培养模式」，跳转创新班页） | 卡片文案与 25 班计数一致 | 页面路由、入口卡片 |
| H-15 | 班车卡片容器：无数据不渲染；线路间分割线 | `lib/ui/campus_hub_page.dart:508-525` | 部分（0.1.5 实测班车卡片可见；空数据隐藏与分割线未记录） | 容器与分隔样式一致 | 列表卡片组件 |
| H-16 | 班车行摘要：公交图标、`起点 → 终点`（最多 2 行省略）、副行「首班 X · 末班 Y · 共 N 班」、右箭头；点击打开底部 sheet | `lib/ui/campus_hub_page.dart:608-656` | 已具备（0.1.20/0.1.23 实测「首班 7:20 · 末班 16:00 · 共 7 班」摘要与 sheet 展开） | 摘要文案与展开入口一致 | 底部 sheet 组件 |
| H-17 | 班车全部时刻底部 sheet：透明背景、顶圆角 22、拖拽条 36×4、标题 `${from} → ${to}`、时刻 chip（accent 10% 底/28% 边框/圆角 9/13px 加粗）、备注文本 | `lib/ui/campus_hub_page.dart:532-606` | 已具备（0.1.23 实测 sheet 标题、7 个时刻 chips 与备注，`v2-0.1.23-hub-rows.md`；chip 透明度未逐值核对） | 底部 sheet 布局与时刻 chip 一致 | 底部 sheet 组件 |
| H-18 | 校园电话卡：无数据不渲染；每行点击 `launchUrl(tel:)`；失败 SnackBar「拨号失败，号码：${phone}」；异常 SnackBar「号码：${phone}」；急诊用 `local_hospital_outlined` 与 danger 色，其余 `call_outlined`；显示名称、备注、号码 | `lib/ui/campus_hub_page.dart:659-750` | 已具备（0.1.23 实测点急诊行进入系统拨号盘并显示 08162419120；两条失败提示文案未逐字核对） | 拨号交互、图标配色与失败提示一致 | 拨号动作、列表卡片 |
| H-19 | 校园服务卡：无数据不渲染；名称 14px、`detail` accent 色最多 2 行、`note` 10.5px；行间分割线 | `lib/ui/campus_hub_page.dart:752-807` | 已具备（0.1.23 实测设施单卡四行：名称 + accent detail（2 行）+ note + 分割线；14/10.5px 未对照） | 字段层级与样式一致 | 列表卡片 |
| H-20 | 通用卡片与分割线样式：surfaceContainer 底、圆角 14、outline 边框；分割线 indent/endIndent 16、粗细 0.5 | `lib/ui/campus_hub_page.dart:809-839` | 部分 | 视觉样式对齐 | 卡片组件 |
| H-21 | 管理对话框容器：标题「管理综合页入口」、宽 420 高 310 可重排列表、标题内边距与操作区内边距 | `lib/ui/campus_hub_page.dart:189-212` | 部分（0.1.22 实测标题「管理综合页入口」、说明与三按钮；宽 420/高 310 未对照） | 对话框尺寸、标题与布局一致 | 对话框组件、拖拽列表 |
| H-22 | 管理项拖动排序：左侧 `drag_handle_rounded` 手柄、`ReorderableDragStartListener`、语义标签「拖动排序 ${label}」、标题可换行 | `lib/ui/campus_hub_page.dart:213-222, 231-260` | 部分（0.1.22 实测左侧拖动柄与重排后顺序写入；语义标签「拖动排序 X」未核对） | 拖拽手柄、语义标签与重排结果一致 | 拖拽管理列表 |
| H-23 | 管理项固定开关：`push_pin`/`push_pin_outlined`，tooltip「取消固定」/「固定」，固定项 accent 色 | `lib/ui/campus_hub_page.dart:262-276` | 已具备（0.1.22 实测图钉「固定/取消固定」与保存后首块变为固定区块） | 固定切换与样式一致 | 拖拽管理列表 |
| H-24 | 管理项显隐开关：`visibility_off_outlined`/`visibility_outlined`，tooltip「显示入口」/「隐藏入口」 | `lib/ui/campus_hub_page.dart:277-291` | 已具备（0.1.22 实测眼睛「隐藏入口/显示入口」与保存后区块消失/恢复） | 显隐切换与样式一致 | 拖拽管理列表 |
| H-25 | 管理对话框按钮：「恢复默认」清空隐藏/固定并恢复五区块默认顺序、「取消」不保存、「保存」返回新设置 | `lib/ui/campus_hub_page.dart:305-330` | 已具备（0.1.22 实测「恢复默认」+保存后 `hub_pinned=[]`、`hub_hidden=[]` 与默认顺序） | 三按钮行为与文案一致 | 对话框动作、设置持久化 |
| H-26 | 管理保存：`updateSettings(result)`，失败 SnackBar「综合页设置保存失败，请重试」 | `lib/ui/campus_hub_page.dart:336-343` | 部分（0.1.22 实测 `hub_order/hub_pinned/hub_hidden` 写入插件 state.json 并跨冷启动生效；失败提示文案未核对） | 设置跨重启保留与失败提示 | 设置持久化 |
| H-27 | 管理项名称映射：calendar「学习与教务入口」、innovation「特色培养」、shuttle「校园班车」、contacts「校园电话」、facilities「校园服务」 | `lib/ui/campus_hub_page.dart:176-182` | 部分（0.1.22 实测五项名称；calendar 使用「学习」而非「学习与教务入口」，并新增「教务服务」项） | 五项管理名称原文 | 文案表 |
| H-28 | 学校档案常用入口数据：校历（官网校历页）、新教务、老教务（matrix.swust.edu.cn）、图书馆（均含副标题与内网标记） | `lib/school/swust_school.dart:92-117` | 缺失（综合页只有教务/校内系统链接，官网校历页与图书馆两条档案入口未迁入） | 档案字段迁入插件资产并明确使用位置 | 数据资产、通用模型 |
| H-29 | 学校档案常用电话数据：校医院急诊 0816-2419120（校本部 24 小时，emergency）、西山校区医务室 0816-6332173（24 小时应诊，emergency）、校园卡服务 0816-6089286（运维 6089289）、网络与信息化处 0816-6089289（校园网/一卡通系统故障） | `lib/school/swust_school.dart:125-145` | 已具备（0.1.20 实测四条名称/号码/备注，0.1.23 实测急诊 `localHospital` danger 图标） | 姓名/号码/备注/急诊标记迁入插件资产 | 数据资产 |
| H-30 | 学校档案班车数据：青义校区（油库）→ 西山校区（行政楼）7 班时刻与备注；西山校区（子云路）→ 青义校区（油库）8 班时刻与备注 | `lib/school/swust_school.dart:147-170` | 已具备（0.1.20 实测两线路 7/8 班时刻与两条备注） | 两线路起终点、时刻顺序、备注原样迁入 | 数据资产 |
| H-31 | 学校档案生活服务数据：图书馆 7:30–22:00（周五 17:30 关闭书库；本科生 5 册 90 天）、学生食堂 7 个及分布、游泳池分季节时段与购票说明、师生综合服务大厅说明 | `lib/school/swust_school.dart:172-196` | 已具备（0.1.20/0.1.23 实测四项设施名称、detail 与 note） | 四项设施名称、detail、note 迁入插件资产 | 数据资产 |
| H-32 | `CampusLink` 模型：title、subtitle、url、needsCampusNetwork | `lib/school/school.dart:214-228` | 缺失 | 通用模型字段一致 | 通用模型 |
| H-33 | `CampusContact` 模型：name、phone（保留原始格式）、note、emergency | `lib/school/school.dart:105-124` | 缺失 | 通用模型字段一致 | 通用模型 |
| H-34 | `ShuttleLine` 模型：from、to、times（保持原始写法不排序）、note | `lib/school/school.dart:126-147` | 缺失 | 通用模型字段一致 | 通用模型 |
| H-35 | `CampusFacility` 模型：name、detail、note | `lib/school/school.dart:149-164` | 缺失 | 通用模型字段一致 | 通用模型 |
| H-36 | 综合页离线公开属性：页面不依赖登录与业务数据（仅读 `settings` 与学校档案） | `lib/ui/campus_hub_page.dart:1-7, 71-74` | 已具备（0.1.20/0.1.22 实测未登录可完整浏览综合页各区块，0.1.22 冷启动后仍可用） | 未登录可完整使用全部区块与入口 | 本地数据读取 |

## 6. 创新班模块（`lib/ui/innovation_classes_page.dart`、`lib/data/innovation_classes.dart`）

> 证据口径：0.1.21 验收记录按 I-01..I-32 范围逐项核对（入口、搜索框与算法、招生简章、分组、条目、详情、数据），25 个班与 14 个依托单位（3/3/3/2×5/1×6）已迁入插件；见 `docs/acceptance/v2-0.1.21-innovation.md`。表中「已具备」均指该记录中的设备实测项，主题种子色/首行基线差异不计为条目失败。

| 编号 | 条目（控件/文案/交互/算法/数据字段） | v5.1.1 证据（文件+行号） | 当前 v2 草稿状态 | 目标实现 | 需要的通用底座能力 |
| --- | --- | --- | --- | --- | --- |
| I-01 | 入口 `showInnovationClassesPage` 推入；AppBar「创新实践班」19px；内容限宽 760；列表内边距 pagePadding/8/pagePadding/32 | `lib/ui/innovation_classes_page.dart:15-19, 61-78` | 已具备（0.1.21 实测经综合页进入、AppBar「创新实践班」19px 与系统返回；限宽 760 未对照） | 页面路由、标题、限宽与边距一致 | 页面路由、内容限宽 |
| I-02 | 搜索框：高 38、hint「搜索班级名称或内容」、前缀搜索图标、非空时清除按钮、圆角 10 | `lib/ui/innovation_classes_page.dart:81-129` | 已具备（0.1.21 实测 38 高、圆角 10、hint 与「清空搜索」按钮） | 搜索框样式与清除交互一致 | 输入框组件 |
| I-03 | 搜索算法：`trim()` 后小写，匹配 `name` 或 `body` 包含；空查询返回全部 25 班 | `lib/ui/innovation_classes_page.dart:49-59` | 已具备（0.1.21 实测 `IPCS` 由正文命中 1 班、`ZZZZ` 为 0 班、清空恢复 25 班） | 名称/正文双字段匹配一致 | 筛选动作 |
| I-04 | 招生简章入口：`description_outlined` 图标、标题「招生简章」、副标题「历年招生简章在教务处网站，点击跳转」、外链图标；点击 `launchUrl(externalApplication)` 打开 `kAdmissionGuideUrl`，失败不弹错误 | `lib/ui/innovation_classes_page.dart:218-273`；`lib/data/innovation_classes.dart:102-103` | 部分（0.1.21 为列表页卡片；0.1.32 起入口收口到综合页「特色培养」分组，创新班页内已无该卡） | 入口文案、外链与静默失败一致 | 外链打开动作 |
| I-05 | 统计行：「${list.length} 个班 · ${_grouped(list).length} 个依托单位」 | `lib/ui/innovation_classes_page.dart:136-146` | 已具备（0.1.21 实测「1 个班 · 1 个依托单位」「0 个班 · 0 个依托单位」动态变化） | 动态计数文案一致 | 统计文案 |
| I-06 | 分组算法：按 `host` 分组；组间按班级数降序、同数量按名称升序；组内保持 `kInnovationClasses` 原始顺序 | `lib/ui/innovation_classes_page.dart:31-45` | 已具备（0.1.21 实测首两组为信息与控制/制造科学各 3 个；合成测试覆盖 2/2/1/1 组序） | 分组排序规则一致 | 分组动作 |
| I-07 | 依托单位标题：accent 竖条 3×12、单位名 12px 加粗、右侧「N 个」 | `lib/ui/innovation_classes_page.dart:173-215` | 部分（0.1.21 实测分组标题与「N 个」计数；竖条 3×12 与 12px 未逐值核对） | 标题样式与计数格式一致 | 分组标题组件 |
| I-08 | 班级条目：圆角 13 卡片、名称 13.5px 加粗行高 1.35、摘要最多 2 行省略、右箭头；点击进入详情页 | `lib/ui/innovation_classes_page.dart:276-342` | 已具备（0.1.21 实测圆角 13 卡片、13.5px 班名、摘要 2 行省略、右箭头与点击跳转） | 条目样式、摘要截断与跳转一致 | 列表项组件、详情路由 |
| I-09 | 无匹配空态：「没有匹配「$_query」的班级」 | `lib/ui/innovation_classes_page.dart:158-164` | 已具备（0.1.21 实测「没有匹配「ZZZZ」的班级」） | 空态文案原文 | 空态组件 |
| I-10 | 班级详情页：AppBar 以班级名为标题 16px；正文按 `item.paragraphs` 逐段渲染 | `lib/ui/innovation_classes_page.dart:345-375` | 已具备（0.1.21 实测详情页 AppBar 为班级名 16px、正文按段渲染、系统返回回列表） | 详情页标题与段落顺序一致 | 详情路由、列表渲染 |
| I-11 | 小标题判定：`^[一二三四五六七八九十]+、` 开头，或「（」开头且长度≤20，或 `^\d+[.、]` 开头 | `lib/ui/innovation_classes_page.dart:381-395` | 部分（小标题由 `paragraphs` 节点渲染并由插件预生成；三条判定规则未逐项对拍） | 判定规则一致 | 文本解析动作 |
| I-12 | 小标题拆分：先按序号前缀取后文，在 19 个已知标题词中取最长前缀匹配；未命中退回「前缀+8 字内遇标点截断」；粘连正文从标题后切出并去除前导标点 | `lib/ui/innovation_classes_page.dart:397-457` | 部分（标题与正文拆分已在插件侧完成并实测显示；19 个标题词表与截断规则未逐项对拍） | 已知标题词表与拆分算法一致 | 文本解析动作 |
| I-13 | 段落样式：小标题带 accent 竖条 3×13、14px 加粗 accent、上 18 下 10；粘连正文另起段（距 8）；正文 13px 行高 1.75 textSecondary、下边距 10 | `lib/ui/innovation_classes_page.dart:459-510` | 部分（0.1.21 实测小标题竖条 + 加粗 + 正文层级；3×13 竖条与 13px/1.75 行高未逐值核对） | 标题/正文视觉层级一致 | 富文本段落组件 |
| I-14 | `InnovationClass` 模型：name、host、body | `lib/data/innovation_classes.dart:12-30` | 已具备（0.1.21 迁移时按 name/host/body 三字段写入插件 `innovationData`） | 数据字段与资产结构一致 | 通用模型 |
| I-15 | 段落合并算法：按换行拆分、去空行；仅标点行并入上一段；命中「一、」或「1.」等标题行或首行另起段，其余并入上一段 | `lib/data/innovation_classes.dart:31-50` | 部分（段落由插件预生成，0.1.21 实测分段显示正常；标点行并入与标题行另起的逐条规则未对拍） | 段落合并与 v5.1.1 输出一致 | 文本解析动作 |
| I-16 | 摘要算法：定位含「班级简介」的段，取其冒号后内容并续接后续段直到长度≥60，遇下一「一、」标题停止；找不到则取首个非标题段；结果超 62 字截断并加「…」 | `lib/data/innovation_classes.dart:52-99` | 部分（0.1.21 实测摘要两行省略；60/62 字阈值与「班级简介」定位规则未对拍） | 摘要生成规则一致 | 文本解析动作 |
| I-17 | 招生简章 URL 常量 `kAdmissionGuideUrl = https://jwc.swust.edu.cn/cxbzsjz/list.htm` | `lib/data/innovation_classes.dart:102-103` | 已具备（0.1.21 记录确认该 URL 迁入插件，当前由综合页招生简章入口使用） | URL 迁入插件资产 | 数据资产 |
| I-18 | 25 个创新实践班完整数据资产（name/host/body，含七类小节正文） | `lib/data/innovation_classes.dart:105-792` | 已具备（0.1.21 记录：25 个班名/依托单位/摘要/正文/段落与源码逐项一致） | 25 条正文逐字迁入并通过校验 | 插件数据资产 |
| I-19 | 依托单位「计算机科学与技术学院」3 个班（host 行 564、613、758） | `lib/data/innovation_classes.dart:564, 613, 758` | 已具备（0.1.21 分组实测，见本节说明） | 分组与成员一致 | 数据资产 |
| I-20 | 依托单位「信息与控制工程学院」3 个班（host 行 220、256、279） | `lib/data/innovation_classes.dart:220, 256, 279` | 已具备（0.1.21 分组实测首组「3 个」） | 分组与成员一致 | 数据资产 |
| I-21 | 依托单位「制造科学与工程学院」3 个班（host 行 109、133、156） | `lib/data/innovation_classes.dart:109, 133, 156` | 已具备（0.1.21 分组实测第二组「3 个」） | 分组与成员一致 | 数据资产 |
| I-22 | 依托单位「国防科技学院」2 个班（host 行 195、639） | `lib/data/innovation_classes.dart:195, 639` | 已具备（0.1.21 14 个依托单位 25 班宿主计数与分组实测）。 | 分组与成员一致 | 数据资产 |
| I-23 | 依托单位「环境与资源学院」2 个班（host 行 536、738） | `lib/data/innovation_classes.dart:536, 738` | 已具备（0.1.21 分组实测，2 班单位）。 | 分组与成员一致 | 数据资产 |
| I-24 | 依托单位「数理学院」2 个班（host 行 483、504） | `lib/data/innovation_classes.dart:483, 504` | 已具备（0.1.21 分组实测，2 班单位）。 | 分组与成员一致 | 数据资产 |
| I-25 | 依托单位「土木工程与建筑学院」2 个班（host 行 375、428） | `lib/data/innovation_classes.dart:375, 428` | 已具备（0.1.21 分组实测，2 班单位）。 | 分组与成员一致 | 数据资产 |
| I-26 | 依托单位「文学与艺术学院」2 个班（host 行 307、341） | `lib/data/innovation_classes.dart:307, 341` | 已具备（0.1.21 分组实测，2 班单位）。 | 分组与成员一致 | 数据资产 |
| I-27 | 依托单位「材料与化学学院」1 个班（host 行 717） | `lib/data/innovation_classes.dart:717` | 已具备（0.1.21 分组实测，1 班单位）。 | 分组与成员一致 | 数据资产 |
| I-28 | 依托单位「分析测试中心」1 个班（host 行 663） | `lib/data/innovation_classes.dart:663` | 已具备（0.1.21 分组实测，1 班单位）。 | 分组与成员一致 | 数据资产 |
| I-29 | 依托单位「工程技术中心」1 个班（host 行 774） | `lib/data/innovation_classes.dart:774` | 已具备（0.1.21 分组实测，1 班单位）。 | 分组与成员一致 | 数据资产 |
| I-30 | 依托单位「航空航天学院」1 个班（host 行 689） | `lib/data/innovation_classes.dart:689` | 已具备（0.1.21 分组实测，1 班单位）。 | 分组与成员一致 | 数据资产 |
| I-31 | 依托单位「体育与健康学院」1 个班（host 行 460） | `lib/data/innovation_classes.dart:460` | 已具备（0.1.21 分组实测，1 班单位）。 | 分组与成员一致 | 数据资产 |
| I-32 | 依托单位「外国语学院」1 个班（host 行 586） | `lib/data/innovation_classes.dart:586` | 已具备（0.1.21 分组实测，1 班单位）。 | 分组与成员一致 | 数据资产 |

## 7. 数据源与统一认证模块（`lib/ui/sources_page.dart`、`lib/ui/widgets/captcha_dialog.dart`、`lib/auth/unified_auth.dart`、`lib/auth/user_agents.dart`、`lib/school/school.dart`、`lib/school/swust_school.dart`）

| 编号 | 条目（控件/文案/交互/算法/数据字段） | v5.1.1 证据（文件+行号） | 当前 v2 草稿状态 | 目标实现 | 需要的通用底座能力 |
| --- | --- | --- | --- | --- | --- |
| A-01 | 数据源页 AppBar「数据源」19px；主体列表内边距 16/8/16/32 | `lib/ui/sources_page.dart:22-55` | 已具备（0.1.33 实测页面标题「数据源」，`v2-0.1.33.md`；19px 与内边距未对照） | 标题、布局与内边距一致 | 页面路由、页面布局 |
| A-02 | 校园网常驻提示：`wifi_tethering_rounded` 图标、标题「需要校园网环境」、正文「登录与同步必须连接 SWUST 校园网 WiFi，或先开启 aTrust VPN。\n在移动数据 / 校外网络下会提示登录失效或同步超时。」 | `lib/ui/sources_page.dart:317-365` | 已具备（0.1.33 实测数据源页常驻提示卡：wifiTethering 图标 + 标题 + 两行正文） | 提示卡文案、图标与配色一致 | 提示横幅组件 |
| A-03 | 校园身份卡状态：已登录 hero 渐变/未登录灰渐变；图标 `verified_user_rounded`/`warning_amber_rounded`/`person_off_outlined`；标题脱敏手机号或「尚未登录」；副标题「校园统一身份 · ${_ago}认证」或「验证手机号后可同步全部教务系统」；徽标「已登录」/「需重新验证」 | `lib/ui/sources_page.dart:367-470` | 部分（0.1.33 实测已登录/未登录/需重新验证三态、脱敏手机号、「校园统一身份 · X认证」与徽标；hero 渐变未实现） | 身份卡三态与文案一致 | 状态卡组件、会话状态数据 |
| A-04 | 身份卡按钮：未登录「手机号登录」打开登录 sheet；已登录「重新验证」+「退出」 | `lib/ui/sources_page.dart:472-496` | 已具备（0.1.33 实测「手机号登录」打开底部表单，已登录态有「重新验证」「退出」） | 按钮文案、图标与登录/退出交互一致 | 底部 sheet、动作绑定 |
| A-05 | 手机号脱敏：11 位显示 `前3****后4`，空显示「校园账号」；相对时间「刚刚/N 分钟前/N 小时前/N 天前/尚未」 | `lib/ui/sources_page.dart:502-514` | 部分（宿主 `_maskSessionIdentifier` 输出 `前3****后4`、`_formatRelativeSessionTime` 提供「刚刚/N 分钟前/N 小时前/N 天前/尚未」（`app_state_plugin_session_part.dart`）；空值「校园账号」与设备未对照） | 掩码与相对时间规则一致 | 格式化工具 |
| A-06 | 退出确认：标题「退出统一身份认证？」、正文「会清除本机保存的会话，下次同步前需要重新验证手机号。已同步的课表与成绩不受影响。」、按钮「取消」「退出」（danger）；确认后 `signOut` 并 SnackBar「已退出登录」 | `lib/ui/sources_page.dart:525-554` | 已具备（0.1.33 实测退出确认标题/正文与「已退出登录」提示；danger 配色未逐值核对） | 弹窗文案、按钮配色与退出行为一致 | 对话框组件、登出动作 |
| A-07 | 上次同步成功文案：「暂无成功同步记录」或「上次同步成功  ${yyyy-MM-dd HH:mm}」 | `lib/ui/sources_page.dart:64-69` | 部分（宿主注入 `lastSuccessfulSyncText`：`暂无成功同步记录` / `上次成功同步 yyyy-MM-dd HH:mm`；无设备逐字记录） | 两种状态文案一致 | 状态文案 |
| A-08 | 数据源分组头：「数据源」+右侧「${已启用} / ${总数} 已启用」 | `lib/ui/sources_page.dart:71-90` | 部分（视图为「数据源」+「{{sourceCountText}} / 3 已启用」；设备未见逐字记录） | 计数与标签一致 | 统计文案 |
| A-09 | 主力数据源卡顺序：新教务 `jwglxt`、实验教务 `aexp` | `lib/ui/sources_page.dart:91-96` | 部分（0.1.10 为「课表抓取」预览；未见双数据源开关卡） | 两卡顺序、状态与开关一致 | 数据源卡片组件 |
| A-10 | 旧系统分组（存在 matrix 时）：「旧系统」+「不建议使用」徽标+说明「矩阵教务是老系统，只提供部分成绩，接口也不稳定。新教务已经覆盖它的功能，除非新教务取不到数据，否则不用开。」+ matrix 卡 | `lib/ui/sources_page.dart:98-157` | 已具备（0.1.33 实测「旧系统」+「不建议使用」徽标、旧版说明与老教务卡） | 分组、徽标、说明原文与 matrix 卡一致 | 数据源卡片组件 |
| A-11 | 同步动作按钮：主按钮「轻量同步」（flex 3，FilledButton，refresh 图标/同步中 spinner）、次按钮「全量」（flex 2，OutlinedButton，cloud_download 图标），忙碌时禁用，高 46 | `lib/ui/sources_page.dart:229-275` | 部分（0.1.33 实测「轻量同步」「全量」双按钮与 46 高；flex 3/2 与 Outlined 样式未对照） | 双按钮布局、图标、禁用态一致 | 按钮组件、同步状态绑定 |
| A-12 | 同步提示文案：需全量时「首次登录自动全量同步。若未取到数据，可点「全量」重试。」；否则「轻量同步只更新本学期课表、考试和已启用的实验课。成绩可在成绩页下拉刷新。」 | `lib/ui/sources_page.dart:276-285` | 已具备（0.1.33 实测两套提示文案与首次登录/常规状态切换） | 两套提示原文与切换条件一致 | 条件渲染 |
| A-13 | 同步执行：全量→`SyncScope.full`、轻量→`SyncScope.weekly`，弹验证码；SnackBar 展示 outcome.summary 或 statusMessage 或「同步结束」，带「详情」动作打开同步变更 sheet | `lib/ui/sources_page.dart:290-314` | 缺失（jwglxt-sync 仅课表抓取预览，未写回、未接全量/轻量范围） | 范围、验证码、结果提示与详情入口一致 | 同步动作、验证码、同步变更 sheet |
| A-14 | 最近同步变更行：`compare_arrows_rounded` 图标、标题「最近一次同步变更」、副标题 `outcome.summary`、右箭头，点击打开变更 sheet | `lib/ui/sources_page.dart:160-168` | 已具备（0.1.33 实测「最近一次同步变更」行与详情 sheet） | 文案、图标与点击交互一致 | 同步变更 sheet |
| A-15 | 关于登录卡：标题「关于登录」、正文「学校的教务系统、实验系统、一站式大厅都用同一套统一身份认证，没有各自的账号密码。\n\n登录一次后得到的会话会加密保存在本机，短时间内访问任何校内系统都不必重复验证。会话过期时（通常数小时到数天），重新验证一次手机号即可。」 | `lib/ui/sources_page.dart:170-206` | 部分（0.1.35 更新「关于登录」为持久 Cookie 说明，0.1.38 视图保留该卡；无设备逐字记录） | 说明原文与卡片样式一致 | 静态卡片 |
| A-16 | 数据源卡外观与开关：已启用 accent 边框；类型图标/颜色 jwglxt 蓝 `school_rounded`、matrix 紫 `history_edu_rounded`、aexp 绿 `science_rounded`；标题+状态点（success/danger/warning/authRequired/默认灰，未同步文案「未同步」）；描述单行省略；`Switch.adaptive` 启用且无会话时先打开登录 sheet | `lib/ui/sources_page.dart:557-647, 1049-1085, 1087-1111` | 部分（0.1.33/0.1.36 三张源卡与图标、短状态徽标已实现；徽标色调固定 neutral，未按 success/danger/warning 分色） | 卡片视觉、状态色与开关联动一致 | 数据源卡片、状态映射 |
| A-17 | 数据源卡进度与错误：同步中显示进度条+progress.message；否则有 lastError 显示红色最多 2 行；有 lastSyncAt 显示「上次成功 ${_ago}」 | `lib/ui/sources_page.dart:650-700` | 部分（视图有「正在同步…」+progress、「需要重新验证手机号」「连不上学校服务器…」与上次成功行；单源 lastError 两行文本未实现） | 进度、错误、上次成功三类状态一致 | 同步进度绑定 |
| A-18 | 登录 sheet 头部：顶圆角 22、拖拽条 36×4、标题「统一身份认证」18px、副标题「学校所有教务系统共用这个身份。验证一次手机号，全部系统都能同步。」 | `lib/ui/sources_page.dart:822-850` | 已具备（0.1.33 实测登录底部表单标题「统一身份认证」与副标题原文；拖拽条尺寸未对照） | 底部 sheet 结构与文案一致 | 底部 sheet 组件 |
| A-19 | 登录手机号字段：标签「手机号」、输入框 hint「请输入绑定的手机号」、`phone_android_rounded` 前缀、maxLength 11、counter 隐藏、16px 字距 1.5 | `lib/ui/sources_page.dart:853-877` | 部分（0.1.34 实测「手机号」字段、hint「请输入绑定的手机号」与 `phoneAndroid` 前缀，`maxLength: 11`；counter 隐藏与 16px/1.5 字距未对照） | 字段样式、提示与长度限制一致 | 表单输入组件 |
| A-20 | 登录动态码字段与发送按钮：标签「短信动态码」、hint「6 位动态码」、`password_rounded` 前缀、maxLength 8、字距 3；按钮宽 116 高 52，文案「获取动态码」/「重新发送(${s}s)」/发送中 spinner | `lib/ui/sources_page.dart:880-934` | 部分（0.1.34 实测「短信动态码」「获取动态码」；`formSheet.actions.countdownSeconds` 已接线；116×52 与字距未对照） | 输入框与倒计时按钮一致 | 表单输入、倒计时按钮 |
| A-21 | 登录校验文案：手机号不匹配 `^1[3-9]\d{9}$` →「请输入正确的 11 位手机号」；动态码 `trim().length<4` →「请输入短信里的动态码」 | `lib/ui/sources_page.dart:741, 745-748, 781-788` | 部分（flow 校验文案含「请输入正确的 11 位手机号」「请输入短信里的动态码」；无设备记录） | 校验规则与两条文案原文 | 校验动作 |
| A-22 | 发送动态码：60 秒倒计时逐秒刷新；成功 info=result.message ??「动态码已发送，请查收短信」；失败 error=result.message ??「发送失败」 | `lib/ui/sources_page.dart:743-777` | 部分（`formSheet` 60 秒倒计时与成功/失败反馈有组件测试；未真实发码） | 倒计时、成功/失败文案一致 | 短信发送动作、定时器 |
| A-23 | 登录 sheet 反馈区：成功信息带 `check_circle_outline_rounded` success 色；错误盒 danger 10% 底/26% 边框/`error_outline_rounded`；提交中显示 syncProgress 进度条+message；提交按钮「登录」/白色 spinner；页脚「短信由学校统一身份认证平台下发。动态码有效期通常为 5 分钟。」 | `lib/ui/sources_page.dart:936-1041` | 部分（`formSheet` info/error/progress 反馈区有组件测试；无设备记录） | 反馈区、进度、按钮与页脚文案一致 | 表单反馈组件、同步进度绑定 |
| A-24 | 登录提交：成功取 `state.statusMessage ?? '登录成功'`，关闭 sheet 并 SnackBar；失败 `error = result.message ?? '登录失败'` | `lib/ui/sources_page.dart:779-815` | 缺失 | 成功/失败处理与文案一致 | 登录动作、SnackBar |
| A-25 | 验证码弹窗：`barrierDismissible: false`；`verified_user_outlined` 图标+标题「需要验证码」；展示 `challenge.hint`；图片区高 78 白底圆角 10，空字节显示「验证码图片获取失败」，加载失败显示「图片无法显示」 | `lib/ui/widgets/captcha_dialog.dart:14-23, 59-110` | 缺失（0.1.32 起图形验证码改由综合页内置浏览器官方入口手动兜底，插件无验证码弹窗） | 验证码弹窗结构、提示与两种降级文案 | 验证码图片组件、对话框 |
| A-26 | 验证码输入：仅允许字母数字、自动大写、maxLength 8、字号 20 字距 6 居中、hint「输入图中字符」、回车提交；空白不提交；按钮「取消」返回 null、「确定」返回 trim 后文本 | `lib/ui/widgets/captcha_dialog.dart:51-55, 112-155` | 缺失 | 输入过滤、样式与按钮返回值一致 | 验证码输入交互 |
| A-27 | `CasConfig` 常量：origin `http://cas.swust.edu.cn`；路径 `/authserver/login`、`/authserver/logout`、`/authserver/getMobileSmsLoginSetting`、`/authserver/getDynamicCode` | `lib/auth/unified_auth.dart:48-64` | 部分（0.1.32/0.1.35 短信开关、发码、登录与注销端点已迁入插件 flow；四条路径与基准逐项未核对） | CAS 地址与四个路径迁入插件配置 | 宿主 HTTP 会话、插件配置数据 |
| A-28 | UA 默认值与轮换：移动端 UA 用于 CAS、桌面端 UA 用于业务页；`rollUserAgents()` 每轮同步随机一组并整轮复用 | `lib/auth/unified_auth.dart:66-87`；`lib/auth/user_agents.dart:1-15` | 部分（jwglxt-sync 使用 CAS 登录；UA 池轮换未见记录） | 双 UA 与每轮随机规则迁入插件/宿主 | 会话 UA 覆盖能力 |
| A-29 | `loginUriFor(service)` 拼接 `?service=`；`openLoginPage` 用移动 UA 跟随重定向，非 2xx 抛「统一身份认证不可达（HTTP N）」；从页面提取 `execution` | `lib/auth/unified_auth.dart:156-179` | 部分（CAS 密码登录已做；execution 多级兜底规则未见验收） | 登录页打开、execution 提取与错误文案一致 | 带 Cookie 的 HTTP 会话 |
| A-30 | 短信登录可用性 `smsLoginAvailable`：GET 开关接口，`success==true && bind==true` 才为真；`sendSmsCode`：手机号校验失败「手机号格式不正确」，POST `mobile`，返回 ok/message/bound，默认文案「动态码已发送」/「发送失败」，非 JSON 对象「短信接口返回了非预期内容」，异常「请求失败：$e」 | `lib/auth/unified_auth.dart:181-225` | 部分（0.1.33 起 `getDynamicCode` 与短信开关路径在 `sendSmsCode` flow；未真实发码） | 短信接口协议与错误文案一致 | 短信发送服务、HTTP 会话 |
| A-31 | `loginWithSms`：校验失败文案「手机号格式不正确」「请输入短信动态码」；进度「打开统一身份认证」(0.15)、「提交登录」(0.45)；POST 字段 username/dynamicCode/execution/_eventId=submit/lm=dynamicLogin/geolocation；带 Referer/Origin 与移动 UA；异常「登录请求失败：$msg」 | `lib/auth/unified_auth.dart:227-270` | 部分（`loginWithSms` 提交 `dynamicCode` 并以服务列表断言证明；未真实登录） | 短信登录提交字段、进度与错误文案一致 | 短信登录服务、HTTP 表单 |
| A-32 | `loginWithPassword` 密码通道：GET 登录页并解析 execution；发现图形验证码时，无回调返回「该账号需要图形验证码」（needCaptcha=true）；取图后弹 `CaptchaChallenge(id:'cas', hint:'请输入统一身份认证的图形验证码')`；取消/空返回「已取消验证码输入」；POST username/password/execution/_eventId=submit/lm=usernameLogin/geolocation/captcha | `lib/auth/unified_auth.dart:272-338` | 缺失（0.1.30 曾恢复 CAS 密码通道，0.1.32 清理旧流程后移除；当前只有短信通道，图形验证码走内置浏览器手动） | 密码提交字段一致，并补图形验证码分支 | 验证码交互、HTTP 会话 |
| A-33 | `ensureService` 会话复用：GET 带 service 登录地址并跟随重定向；落到目标域或无登录表单即成功；仍为登录页返回「会话已失效，需要重新登录」；网络异常返回「连不上学校服务器，请确认已连接校园网或开启 atrust」（offline=true）；其他「校验会话失败：$e」；网络错误关键词含 socketexception/failed host lookup/connection refused/reset/closed/network is unreachable/no route to host/timeout/handshake | `lib/auth/unified_auth.dart:340-401` | 部分（0.1.35 用 `session_activate.verifyExisting` 复核待恢复会话；离线/失效区分与文案未逐条核对） | 会话复用、离线与会话失效的区分及文案一致 | 会话校验动作、网络错误分类 |
| A-34 | `isSessionAlive` 复用 `ensureService` 结果；`logout` GET 注销地址（失败忽略）并清空 CookieJar | `lib/auth/unified_auth.dart:403-421` | 部分（`signOut` → `session_logout` 已接线并清除运行会话；无设备复验） | 会话存活检测与注销清空一致 | 会话管理 |
| A-35 | 登录结果判定 `_interpretLogin`：302/303 且 location 含 `ticket=ST-...` → 成功并进度「认证通过，进入业务系统」(0.8)；location 含 login/error → 失败取页面错误文案或「账号或动态码不正确」；无 ticket 的跳转按成功；停留登录页 → 错误文案或「登录未通过，请检查手机号与动态码」，错误含「验证码」则 needCaptcha；落到业务页 200 → 进度「登录成功」(1.0)；其余「登录结果无法判定（HTTP N）」 | `lib/auth/unified_auth.dart:427-467` | 缺失 | 各分支判定与文案原文一致 | 登录状态机、HTTP 重定向控制 |
| A-36 | `_landedOnService`：仍停在 `cas.swust.edu.cn` 判失败；落到目标 host 判成功；否则以页面不含登录表单判成功 | `lib/auth/unified_auth.dart:469-485` | 缺失 | 落地判定规则一致 | HTTP 会话分析 |
| A-37 | 页面识别与提取：`_looksLikeLoginPage` 需含 dynamicCode 或 password 字段且含 `name="lm"`；`_extractExecution` 依次取 DOM `input[name=execution]` 非 `$` 值、正则兜底、固定「e1s1」；`_captchaSource` 从 img 的 src/id/class 含 captcha 或 code 识别 | `lib/auth/unified_auth.dart:487-528` | 缺失 | 页面识别、execution 与验证码图片发现规则一致 | HTML 解析动作 |
| A-38 | 错误文案提取 `_errorText`：按 `#msg/.alert-danger/.error/#errorDiv/.authError/#errormsg/#mobileError/.auth_error/.error-msg` 顺序取非空文本；否则扫描 span/div/p/li 中 ≤40 字且含「动态码/手机号/不存在/错误/失效/超过」的文本；`_isValidPhone` 正则 `^1[3-9]\d{9}$` | `lib/auth/unified_auth.dart:530-564` | 缺失 | 错误选择器顺序与关键词兜底一致 | HTML 解析动作 |
| A-39 | `CasServices` 常量与映射：jwglxt、matrix、aexp（`/swust/`）、aexpHome（`/aexp/stuIndex.jsp`）、soa；`forKind` 按 `jwglxt/matrix/aexp` 返回，默认 jwglxt | `lib/auth/unified_auth.dart:567-605` | 缺失 | 服务地址与映射迁入插件配置 | 插件配置数据 |
| A-40 | 移动端 UA 池 13 条：Chrome Android 5、Edge Android 2、Safari iOS 3、Firefox Android 2、微信内置浏览器 1 | `lib/auth/user_agents.dart:20-63` | 缺失 | 池内容与随机抽取一致 | UA 池数据/动作 |
| A-41 | 桌面端 UA 池 11 条：Chrome Windows 3、Edge Windows 2、Chrome macOS 2、Safari macOS 2、Firefox Windows 2 | `lib/auth/user_agents.dart:65-104` | 缺失 | 池内容与随机抽取一致 | UA 池数据/动作 |
| A-42 | `SyncUserAgents`：`roll()` 随机组合 mobile+desktop；`fixed` 固定组合（测试）；`mobileCount`/`desktopCount` 暴露池大小 | `lib/auth/user_agents.dart:106-147` | 缺失 | 组合模型与固定测试值一致 | 会话 UA 配置 |
| A-43 | `SchoolProfile` 接口字段：id/name/shortName/tagline、casBaseUrl/vpnHint、sourceKinds、defaultSchedule/calendar/holidays/bands、generalRequirements、campusLinks、contacts/shuttles/facilities | `lib/school/school.dart:34-100` | 缺失 | 插件资产与宿主档案接口字段对齐 | 通用学校档案模型 |
| A-44 | 学校档案身份与认证：id `swust`、name「西南科技大学」、shortName「西科」、tagline「西南科技大学本地校园管理中心」、casBaseUrl `https://cas.swust.edu.cn`、vpnHint「以下入口需先连接校园网或 aTrust」、sourceKinds `[jwglxt, aexp]` | `lib/school/swust_school.dart:17-46` | 部分（0.1.10 设置行使用校验名与版本；档案身份字段未作为通用模型接入） | 校本身份与认证配置迁入插件资产 | 插件元数据/配置 |
| A-45 | 学校注册表：`SchoolRegistry.register/byId/all`；`fallback` 无注册时抛「没有注册任何学校档案，检查 SchoolRegistry.registerBuiltin」；`resolve` 按 id 取不到回落默认；`registerBuiltinSchools` 注册 `SwustSchool` | `lib/school/school.dart:230-260`；`lib/school/swust_school.dart:199-202` | 缺失（v2 由外部插件提供且主干不得内置学校） | 主干不内置学校档案，插件加载时向通用注册表声明 | 学校档案注册能力 |

## 8. 教务抓取与同步模块（`lib/fetch/jwglxt.dart`、`lib/fetch/aexp.dart`、`lib/fetch/matrix.dart`、`lib/fetch/generic_parser.dart`、`lib/fetch/registry.dart`、`lib/sync/sync_engine.dart`、`lib/ui/widgets/sync_changes_sheet.dart`、`lib/ui/session_edit_sheet.dart`、`lib/net/session.dart`、`lib/net/rsa.dart`）

> 证据口径（2026-12-25 补注）：本模块进度以插件 flow 与 `docs/acceptance/v2-0.1.30-jwglxt-scrape.md`、`jw-base-0.1.31-services.md`、`v2-0.1.32.md`、`v2-0.1.33.md`、`v2-0.1.34.md`、`v2-0.1.35.md`、`v2-0.1.36.md` 为准。这些记录只覆盖静态回归、合成运行时回归与签名校验；真实账号登录、真实三源同步与写回、模拟器/真机与真实设备验收均未完成，因此本模块只把「已实现的只读流程」登记为「部分」，不因合成回归改判「已具备」。

| 编号 | 条目（控件/文案/交互/算法/数据字段） | v5.1.1 证据（文件+行号） | 当前 v2 草稿状态 | 目标实现 | 需要的通用底座能力 |
| --- | --- | --- | --- | --- | --- |
| S-01 | jwglxt 能力集：`timetable/grades/exams/profile`；模块号课表 `N2151`、考试 `N358105`、备选 `N105515`、学籍 `N100801` | `lib/fetch/jwglxt.dart:33-51` | 部分（0.1.31 盘点 19 个服务；0.1.35 `syncJwglxtFull` 6 请求覆盖课表/成绩/考试/学籍/培养方案；模块号与基准能力集未逐项核对） | 能力声明与模块号迁入插件 | 教务适配器接口 |
| S-02 | jwglxt 站点识别：探测 `/xtgl/login_slogin.html`，证据含 `jwglxt/zftal-ui/login_slogin/ZFSOFT/server:ZFSOFT`；含 zftal-ui 记 `jwglxt v5` | `lib/fetch/jwglxt.dart:58-82` | 缺失 | 检测证据与版本判定一致 | 站点检测动作 |
| S-03 | jwglxt 当前学期：GET `/kbcx/xskbcx_cxXsKb.html?gnmkdm=N2151`，解析 `xnm/xqm`，输出 `yyyy-(yyyy+1)-学期序号` | `lib/fetch/jwglxt.dart:84-96` | 部分（指定学期课表抓取已有；当前学期自动解析未见记录） | 当前学期发现规则一致 | 适配器查询动作 |
| S-04 | jwglxt 会话检测：GET `/xtgl/index_initMenu.html`，302 或含 `login_slogin`/「用户登录」判失效，含「主控菜单/gnmkdm/xtgl」判存活 | `lib/fetch/jwglxt.dart:98-113` | 部分（有 CAS 会话校验；具体探针路径未见） | 探针路径与判定关键词一致 | 会话校验能力 |
| S-05 | jwglxt CAS service 指向 `CasServices.jwglxt` | `lib/fetch/jwglxt.dart:115-116` | 部分 | service 地址一致 | 插件配置 |
| S-06 | jwglxt `fetchAll` 范围分派：`grades` 只抓成绩；`exams` 只抓本学期考试；`full` 抓校历→学籍→培养方案→全历史课表→成绩→全量考试；`weekly` 抓当前学期课表+当前学期考试；进度文案与五类 warning（学籍/培养方案/当前学期课表/成绩/考试未取到） | `lib/fetch/jwglxt.dart:121-232` | 部分（0.1.33–0.1.35 已有轻量/全量两档真实只读流程；不含历史学期课表枚举与校历抓取，进度与五类 warning 文案未对齐） | 范围矩阵、进度与警告文案一致 | 同步任务运行器、数据集写回 |
| S-07 | 培养方案抓取：主页面 `GET /xsxy/xsxyqk_cxXsxyqkIndex.html?echarts=1&gnmkdm=N105515`，进度「获取并解析培养方案 PDF」；调 `fetchPlanPdf`（menu=`/xtgl/index_initMenu.html`，下载上限 `maxPlanBytes`）；异常 issue「教务培养方案页面读取失败，请稍后全量同步」；节点正则取 `xfyqjd_id/yxxf/yqzdxf/sftg` 生成 `PlanRequirement`；节点名取 `data-content` 或「中文&nbsp;」否则用 id | `lib/fetch/jwglxt.dart:236-307, 386-397` | 部分（0.1.35 抓学业情况页、`[xfyqjd_id]` 要求节点与三张课程表；培养方案 PDF 触发与 issue 文案缺失） | 培养方案接口、PDF 触发、节点与命名规则一致 | HTTP 会话、PDF 服务、解析动作 |
| S-08 | 培养方案课程抓取：学号取 `profile.studentNo`，空则 GET `/xbsy/xbsy_cxGrxx.html` 从 `yhlybid` 提取；只抓叶节点（id 以 `wfx` 结尾或 `qtkcxfyq`/`cxcyqkxfyq`）；POST `/xsxy/xsxyqk_cxJxzxjhxfyqKcxx.html?gnmkdm=N105515`，表单 `fromXh_id=''、xfyqjd_id、xh_id`，AJAX 头 | `lib/fetch/jwglxt.dart:310-384` | 部分（`parsePlanRequirements`/`parsePlanCourseTables` 覆盖要求节点与三表；学号兜底与 AJAX 头未逐项） | 学号兜底、叶节点筛选与 POST 参数一致 | HTTP 表单、数据集写回 |
| S-09 | `parsePlanCourse` 字段映射：`KCMC`名称、`KCH`代码、`XF`学分、`JHXF`计划学分、`KCXZMC`性质、`KCLBMC`类别、`XDZT`状态、`CJ`分数/文本、`XNMC+XQMMC`实际学期；建议学期按 `JYXDXNMC+JYXDXQMC`→`CJXNMC+CJXQMC`→`expand(JYXDXNM)+JYXDXQMC`→`XNMC+JYXDXQMC` 兜底且后缀须为 1/2/3；`SFJHKC=='是'` 才 `inPlan` | `lib/fetch/jwglxt.dart:399-485` | 部分（`mapPlanCourses`/`planRequirements` 字段映射与 `parse_tables` 列别名；建议学期四级兜底未逐条对拍） | 字段映射、建议学期多源兜底与 inPlan 规则一致 | 表格/JSON 解析动作 |
| S-10 | 学期参数：`_resolveTerm` 从学期 id 反推 `(xnm,xqm)`，否则解析课表页 `select#xnm/xqm` 选中项或 hidden input，最后按月份 8 月切分兜底；`_enumerateTerms` 入学年取学号前 4 位（2015..当前年），否则当前年-3，逐学年倒序枚举秋(3)/春(12)；`xqm` 与序号映射 3↔1、12↔2、16↔3 | `lib/fetch/jwglxt.dart:487-601` | 缺失（0.1.0 为指定学期抓取） | 学期解析、枚举与双向映射算法一致 | 学期计算动作 |
| S-11 | 学籍抓取：GET `/xsxxxggl/xsgrxxwh_cxXsgrxx.html?gnmkdm=N100801`，字段 `xh_id/xh`、`xm`、`dwmc/jg_id`、`zymc/zy_id`、`bjmc/bj_id`、`nj/dqxnd`、`pycc/xz`，过滤空值与「null」，全空返回 null | `lib/fetch/jwglxt.dart:603-638` | 部分（0.1.35 新增该学籍端点与 `parse_html_records` 字段提取，合成回归通过；真实数据与空值过滤未验证） | 学籍字段映射与空值过滤一致 | 数据集写回 |
| S-12 | 课表抓取（JSON）：POST `/kbcx/xskbcx_cxXsKb.html?gnmkdm=N2151` 表单 `xnm/xqm/kzlx=ck`，HTTP 失败「课表接口返回 HTTP N」；优先 `kbList`，字段 `kcmc/xm/cdmc(cdmc_id)/jc(jcs)/zcd/xqj/xf/zhxs/kcxzmc`；跳过非法星期/节次；稳定 id `jw-…`/`jws-…`；空周次记 `{1}`；空课表抛「课表数据为空，可能是新学期尚未排课」；顶层 `xsxx` 回填 XH/XM/BJMC/ZYMC/NJDM_ID；仅抓到数据才登记学期 | `lib/fetch/jwglxt.dart:640-779` | 部分（`fetchTimetable` + `map_records` 字段映射、`filter_list` 丢弃坏行并写回 `courses/sessions`；稳定 id 与空课表文案未逐条） | JSON 字段、去重 id、学籍回填与空态一致 | 表格/JSON 解析、写回 |
| S-13 | 课表抓取（HTML 网格）：选择器 `#kbtable/.Nsb_r_list/table#kbtable`，缺表回退 `#kblist` 列表；找不到表格抛「未找到课表表格（#kbtable），页面结构可能已变化」；解析 `rowspan/colspan`、`pending` 列占用、表头「星期一/周一」定位列；无表头默认第 1 列节次、第 2–8 列周一至周日；空格子跳过；空结果抛「课表为空或全部解析失败」 | `lib/fetch/jwglxt.dart:781-933` | 部分（新增 `parse_table_grid` 展开 `rowspan/colspan` 与列占用；插件尚未接线，`#kbtable` 选择器与表头列映射仍在插件侧） | 网格选择器、跨行跨列与错误文案一致 | HTML 表格解析动作 |
| S-14 | 课表单元格与列表回退：单元格内 `.kbcontent/.kbcontent1/div` 多课程拆分；稳定 id 与周次 `WeekCodec`；`_timetableFromList` 用 `HtmlTable.parseAll` 找含「课程」表头，列 `课程/教师/地点/节次/周次/星期`，空结果抛「课表列表为空」；星期文本映射「星期一/周一/一」等 | `lib/fetch/jwglxt.dart:935-1081` | 部分（`parse_table_grid` 保留单元格换行；`.kbcontent` 多课程拆分与 `#kblist` 列表回退未接线） | 单元格拆分、列表解析与星期映射一致 | HTML 表格解析动作 |
| S-15 | 成绩抓取请求：POST `/cjcx/cjcx_cxXsgrcj.html?doType=query&gnmkdm=N305005`，表单 `xnm=''、xqm=''、kcbj=0、_search=false、nd、queryModel.showCount=300、currentPage=1`；带 Referer/X-Requested-With/Accept；非 2xx 时 302 抛「成绩查询被跳转到登录页，登录状态已失效」，其他「成绩接口返回 HTTP N」 | `lib/fetch/jwglxt.dart:1083-1139` | 部分（`fetchGrades` 走 `cjcx_cxXsgrcj.html?doType=query&gnmkdm=N305005`；请求头与 302 文案未逐项对拍） | 请求参数、请求头与错误文案一致 | HTTP 表单、会话失效识别 |
| S-16 | 成绩解析（JSON 优先，HTML 兜底）：遍历 `items`，按 `xnm/xqm` 归学期，缺省回退当前学期；无 items 解析 HTML 表头「课程名称/成绩/学分/绩点/课程代码/课程性质/学期」，跳过「合计」；空结果且 items 为空数组返回 `confirmedEmpty`，否则抛「未识别成绩数据」；返回成绩并按学期集合生成学期元数据 | `lib/fetch/jwglxt.dart:1141-1247` | 部分（`mapGradesRaw`/`filter_list` 走 JSON `items`；HTML 表头兜底与 `confirmedEmpty` 语义未实现） | 双通道解析、学期归档与空结果判定一致 | 表格解析动作、数据写回 |
| S-17 | 成绩字段映射：`_gradeFromMap` 取 `kcmc/courseName`、`kch/kch_id`、`xf/credit`、`cj/score`、`jd/gradePoint`、`kcxzmc/courseType`、`kcbj/nature`、`khfsmc/examType`；id `jg-stableId([sem,name])`；`_semesterIdFromGrade` 与 `_semesterIdFromText` 把学年学期文本归一到 `yyyy-(yyyy+1)-idx` | `lib/fetch/jwglxt.dart:1249-1293` | 部分（字段候选映射与学期归档由 `map_records`+`map_value` 完成；`jg-stableId` 与文本学期归一未逐条） | 全字段映射、id 稳定与学期文本解析一致 | 解析动作、写回 |
| S-18 | 考试抓取请求：POST `/kwgl/kscx_cxXsksxxIndex.html?doType=query&gnmkdm=<mod>`，模块 `N358105` 与备选 `N105515` 依次尝试；尝试当前学期，非 currentOnly 再试另一学期；全部失败抛「考试查询失败（$last）」；302「考试查询被跳转到登录页，登录状态已失效」，其他「考试接口返回 HTTP N」 | `lib/fetch/jwglxt.dart:1295-1380` | 部分（`fetchExams` 走 `kscx_cxXsksxxIndex.html?doType=query&gnmkdm=N358105`；模块备选与双学期回退未实现） | 模块/学期尝试顺序与错误文案一致 | HTTP 表单、同步范围 |
| S-19 | 考试解析：JSON `items` 取 `kcmc/courseName`、时间 `kssj/ksrq/examTime`、地点 `cdmc/ksdd/kscd/examPlace`、座位 `zwh/seatNo/seat`、类型 `ksfsmc/ksfs/examType/khfsmc`；占位词表「未放开不可查/未安排/暂无/待定/时间待定/null/-」视为空；HTML 兜底列表头同义列；`_splitExamTime` 支持「2026年1月12日」「2026/1/12」与 `HH:mm[-~至到]HH:mm`；空结果且 items 空数组返回 `confirmedEmpty`，否则「未识别考试数据」 | `lib/fetch/jwglxt.dart:1382-1548` | 部分（`mapExamsRaw` 覆盖课程/时间/地点/座位/类型并拆分 `kssj`；占位词表与 HTML 兜底未实现） | 字段候选、占位词、时间解析与空结果判定一致 | 解析动作、写回 |
| S-20 | 校历抓取：依次尝试 `/xtgl/index_cxXqlb.html`（无参/带 `gnmkdm=N2151`）、`/xqlb/xqlb_cxXqlb.html`、`/jcxx/xqlb_cxXqlb.html`；读取 `xqlbList/items/rows`，字段 `xnm/xqm/xqkssj(qsrq/startDate)/xqjssj(jsrq/endDate)`；周数 `ceil(天数/7).clamp(16,26)`，无结束日按 20；生成学期名「第一/第二/第三学期」 | `lib/fetch/jwglxt.dart:1550-1634` | 缺失 | 校历候选接口、字段与周数算法一致 | HTTP 表单、学期写回 |
| S-21 | 学期元数据优先级：`_parseDate` 兼容多种分隔并校验月日范围；`_guessSemester` 依次用运行时校历 `_calendar` → 内置 `builtinTermOf` → 兜底推算（秋 9/1、春 2/23、20 周），名称「第一/第二/第三学期」 | `lib/fetch/jwglxt.dart:1636-1702` | 部分（学期元数据由宿主当前学期 `activeSemesterId/StartDate/TotalWeeks` 与 `map_value` 提供；校历→内置→推算三级优先级未实现） | 日期解析与三级优先级一致 | 日期解析、数据合并 |
| S-22 | aexp 能力与站点识别：能力仅 `timetable`；路径 `/teachn/teachnAction/index.action`、`/aexp/stuIndex.jsp`；detect 访问 stuIndex 识别 `aexp/实践教学/stuIndex`（版本 AEXP）；`currentTermLabel` 返回 null；存活检测遇 `login.jsp`/「请输入用户名」判失效 | `lib/fetch/aexp.dart:40-107` | 部分（CAS 换票 + `/aexp/*` 路径与登录页失效判定在 flow；detect 证据与版本判定未实现） | 能力声明、站点识别与会话探针一致 | 教务适配器接口 |
| S-23 | aexp `fetchAll`：`full` 枚举当前学年往前 4 个学年（当前含已开始学期，历史含 -1/-2），`weekly` 只抓当前；会话预热依次 GET `/swust/`→`/aexp/stuIndex.jsp`→`/aexp/stuLeft.jsp`（带 Referer）；课表 URL 始终带 `currYearterm`，第 1 页无 `page.pageNum`，后续页 `pageNum=pageIndex+1`（`pageNum=1` 无效）；最多 20 页；进度「读取实验课表 第N页」 | `lib/fetch/aexp.dart:109-192` | 部分（当前学期 1..12 页有界分页与预热链；历史学年枚举缺失） | 预热链路、学期枚举、分页编号与进度文案一致 | HTTP 会话、同步任务、分页控制 |
| S-24 | aexp 错误与空表：`登录超时` 抛「实验教务会话已失效（登录超时）」(auth)；`越权访问` 记警告「实验课表访问失败，已保留本地记录」并中止该学期；非 2xx 记「实验课表请求失败，已保留本地记录」；表头含「课程+时间」且所有单元格为空或「暂无数据/暂无记录/没有记录」视为正常空表，否则警告「实验课表解析失败，已保留本地记录」；无新增课程且 page>0 停止；`confirmedEmpty = 无 session 且无警告`；仅登记有数据的学期；完成进度「完成，共 N 条实验安排」 | `lib/fetch/aexp.dart:210-306` | 部分（空表/超时/越权/停用 guards 有合成回归；warning 文案与学期登记未对齐） | 错误分类、空表判定、警告文案与学期登记一致 | 错误分类、数据合并 |
| S-25 | aexp 总页数读取：优先正则 `共 N 页`，兜底解析 `page.pageNum=N` 的「末页」链接取 N+1，默认 1 | `lib/fetch/aexp.dart:335-349` | 部分（`http_pages.totalPattern` 与 `maxPages` 覆盖页数读取；`page.pageNum` 末页兜底未对拍） | 页数解析规则一致 | 分页解析 |
| S-26 | aexp 课表解析：定位表头行（≥5 个 `th` 且首格含「课程」）；列 `课程名称/项目名称/上课时间/上课地点/指导老师`；`上课时间` 解析为单周单次 `第?N周 + 星期X + a-b节`；课程 id `ae-stableId([sem,courseName])`，`remark=项目名`；时段 id 含课程/周次/节次/地点，`topic=项目名`，地点经 `cleanLabPlace`，`weeks={单周}` | `lib/fetch/aexp.dart:351-485` | 部分（`parseAexpRows` 用 `parse_tables` 解析 `table.tablelist` 并解析「3周星期三7-8节」；课程/时段 id 规则未逐条） | 表头定位、列映射、单周语义与 id 规则一致 | 表格解析动作、写回 |
| S-27 | aexp 学期元数据：名称「第一/第二/小学学期」；开学日优先 `builtinTermOf`，否则秋 9/1、春 2/23，20 周（避免覆盖新教务校历） | `lib/fetch/aexp.dart:515-558` | 部分（学期名与开学日取宿主学期元数据；官方校历优先规则未对拍） | 官方校历优先与兜底规则一致 | 数据合并优先级 |
| S-28 | matrix 能力与站点识别：能力仅 `grades/exams`（明确排除课表）；门户路径 `index.cfm?event=studentPortal:DEFAULT_EVENT`；detect 访问门户识别 `acadmicManager/ColdFusion/教务管理系统/studentPortal/matrix`（版本 ColdFusion）；`currentTermLabel` 返回 null；存活检测 `cas.` 域或含 `name="password"` 判失效，含 `studentPortal/acadmicManager` 判存活 | `lib/fetch/matrix.dart:27-97` | 部分（门户路径与 `cas.` 失效判定在 flow；能力边界与 detect 未实现） | 能力边界、门户识别与存活判定一致 | 教务适配器接口 |
| S-29 | matrix `fetchAll`：GET 门户（跟随重定向），落在 `cas.` 域抛「老教务系统会话已失效，请重新同步以触发登录」；先扫描门户页；再发现功能入口并只取 `relevant`、最多 8 个，进度「发现 N 个功能入口」「读取 ${label}」；入口失败 warning「${label} 读取失败：$e」；全程无数据 warning「未从老教务系统中识别出可解析的数据表，可能该账号下本学期暂无数据」；无指定学期时补登记推算学期 | `lib/fetch/matrix.dart:99-173` | 部分（门户扫描 + `extract_links` 入口发现 + 多表解析；warning 文案与学期补登记未对齐） | 门户扫描、入口上限、警告文案与学期登记一致 | 页面抓取、通用表格解析、写回 |
| S-30 | matrix 入口发现与学期推算：遍历 `<a href>`，仅 http/https、跳过 `logout`/`javascript`、按 URL 去重、按 label 去重保留首个；相关关键词「课表/课程表/成绩/考试/安排/查询/学生课表/学期」；`_guessSemesterId` 8 月切分学年，`_guessSemester` 秋 9/1、春 2/23、20 周 | `lib/fetch/matrix.dart:175-229` | 部分（`extract_links` 关键词/排除/去重/同源已覆盖；`_guessSemesterId` 推算未实现） | 入口过滤、去重与学期推算一致 | HTML 解析、匹配动作 |
| S-31 | 通用表格分类 `GenericTableParser.classify`：课表得分「星期一/周一 +3、星期日/周七/周日 +3、节次 +2、星期 +1」，≥4 判课表；成绩得分「成绩 +3、学分 +2、绩点 +3、课程名称/课程名 +1」，≥3 判成绩；考试得分「考试时间 +3、考试地点/考场 +3、座位号 +2」，≥3 且大于成绩分判考试；否则 unknown | `lib/fetch/generic_parser.dart:13-50` | 缺失 | 打分阈值与优先级一致 | 表格识别动作 |
| S-32 | 通用课表解析：表头行（前 5 行内含「星期/周一」）建星期列映射；单元格按换行或 2+ 空格拆分，首行课程名，跳过含「星期/节次」；含「周+数字」解析周次；含「楼/室/馆/场/中心」或「字母数字-数字」判地点；其余为教师（含「周」则丢弃）；id `mx-…`/`mxs-…`；默认节次 1、默认周次 `{1}` | `lib/fetch/generic_parser.dart:52-124, 280-334` | 缺失 | 列定位、单元格字段推断与默认值一致 | 表格识别动作 |
| S-33 | 通用成绩解析：表头需在前 8 行同时含「课程」「成绩」；列 `课程名称/课程代码/学分/成绩/绩点/课程性质/考试性质`（含同义关键词）；跳过空名/含「课程名」/空成绩；`GradeRecord` id `mxg-stableId([sem,name])`，字段 name/code/credit/score/scoreText/gradePoint/courseType/examType | `lib/fetch/generic_parser.dart:126-179, 272-278` | 部分（`parseMatrixGrades*` 用 `parse_tables` 解析多表成绩与可选列；`mxg-stableId` 规则未对拍） | 表头定位、列候选与字段映射一致 | 表格解析动作、写回 |
| S-34 | 通用考试解析与页面扫描：表头含「课程」，列 `课程名称/考试时间/考试地点/座位`；`ExamRecord` id `mxe-stableId([sem,name])`；`scanPage` 遍历 `HtmlTable.parseAll`，按分类聚合 courses/sessions/grades/exams 与 `detectedKinds`，unknown 跳过；`GenericScan.isEmpty` 判断四列表全空 | `lib/fetch/generic_parser.dart:181-270, 336-388` | 部分（`parseMatrixExams*` 覆盖考试列；`scanPage` 分类器与聚合模型未实现） | 考试列映射、扫描聚合与空判定一致 | 表格解析动作 |
| S-35 | 适配器注册：`registerBuiltinAdapters` 幂等注册 `jwglxt/matrix/aexp` 工厂；`defaultAccountFor(kind)` 生成 `SourceAccount(id: kind.name, label: kind.label, baseUrl: kind.defaultBaseUrl)` | `lib/fetch/registry.dart:12-34` | 部分（三源由页面 `sourceSync` 编排启用源串行执行，未走基准的 adapter registry 工厂注册） | 三适配器注册与默认账号字段一致 | 教务适配器注册能力 |
| S-36 | 同步进度与结果模型：`SyncProgress`（sourceId/sourceLabel/progress/message/index/total，overall=(index+progress)/total）；`SourceSyncResult`（ok/message/report/needsCaptcha/needsLogin/recordCount/changes）；`SyncOutcome` 的 allOk/anyOk/needsLogin/totalRecords/changeCount/offline 与 summary 七种文案（无启用数据源、离线、需登录、部分未取到、同步完成、同步失败、N/M 成功） | `lib/sync/sync_engine.dart:27-122` | 部分（`sourceSync` 编排 + 后台任务进度/结果模型已具备；七种 summary 文案未逐条对齐） | 模型字段、汇总与文案一致 | 同步任务运行器、进度事件 |
| S-37 | 会话装载与回写：`sessionFrom` 从 `document.campus.cookies` 恢复 CookieJar 并挂调试记录；`persistSession` 写 phone/cookies/lastAuthAt 并保存保险库；`_saveOrWarn` 保存失败返回 false 并加入 warning「${context}失败：$e」 | `lib/sync/sync_engine.dart:138-187` | 部分（0.1.35 `restoreSession` 先探测再 `session_activate.verifyExisting`，失败回待验证态；跨重启 Cookie 持久化仍属 D-32 未完成） | Cookie 加密持久化、会话回写与保存失败可见 | 插件会话安全存储、数据持久化 |
| S-38 | `syncSource` 前置与认证：保险库锁定返回「保险库已锁定」；数据切换返回「本地数据已切换，请重新同步」；进度 0.05「校验统一身份认证」；离线返回「连不上学校服务器，请检查校园网」；认证失败写 `authRequired`、`lastError='需要重新验证手机号'`、进度「需要重新登录」、结果 needsLogin=true、message 兜底「登录状态已失效」 | `lib/sync/sync_engine.dart:189-283` | 部分（`authState/needsReauth/offline` 前置与进度写在 flow/storage；文案与落库状态未逐条） | 前置状态、认证失败落库与文案一致 | 同步任务、凭据错误状态、数据写回 |
| S-39 | `syncSource` 抓取合并：0.35「抓取数据」、0.92「合并数据」；空 bundle 且未 confirmedEmpty 时状态 partial、`lastError='本次未取到新数据，已保留上次结果'` 并回滚 checkpoint；非 full 或 aexp 移除已知学期防止覆盖校历；`repository.merge` 后由 `SyncSnapshot` 计算 changes；有 warning 记 partial 且 lastSyncAt 置空、`lastError='部分数据未取到，请查看同步详情'`；否则 success 更新 lastSyncAt 清错误；回写 cookies 并保存；保存失败回滚并标 failed「保存同步结果失败，请重试」；结果 message 为「课表、成绩和考试无变化」/「N 项变更」/失败文案 | `lib/sync/sync_engine.dart:285-386` | 部分（宿主 dryRun→事务写回、变更计数与失败回滚；checkpoint 与五类 warning 语义不同） | 合并、快照变更、状态机、回滚与结果文案一致 | 同步任务、事务写回、变更计算 |
| S-40 | `syncSource` 异常处理：异常消息透传；`forbidden/auth` 标 `authRequired`，其余 `failed`，写入 `lastError`；已合并的 pending checkpoint 回滚；保存状态失败回滚状态；finally 关闭自建会话 | `lib/sync/sync_engine.dart:387-424` | 部分（事务失败回滚与错误回传由宿主处理；异常分类文案未对拍） | 异常分类、回滚与收尾一致 | 同步任务、事务回滚 |
| S-41 | `syncAll`：每轮开始 `CasConfig.rollUserAgents()`；保险库锁定返回「保险库已锁定，请先解锁」；只取 `enabled && scope.includes(kind)`；空目标返回空结果；全部数据源共享一个会话顺序执行；文档切换中断；finally 统一回写 Cookie 并保存，失败回滚旧 campus；关闭会话 | `lib/sync/sync_engine.dart:426-490` | 部分（`sourceSync` 串行执行启用源并逐源反馈；UA 轮换与共享会话未实现） | 多源共享会话、目标筛选与统一回写一致 | 同步任务、UA 轮换、会话持久化 |
| S-42 | 同步变更 sheet 结构：`showModalBottomSheet`（safe area、可滚动、拖拽条），高度屏幕 72%，内边距 20/0/20/24；标题「同步变更」；副标题「本次同步读取 N 条记录，发现 M 项变化。」 | `lib/ui/widgets/sync_changes_sheet.dart:7-41` | 部分（插件页「最近同步详情」底部 sheet 已存在；72% 高度与两行副标题未对照） | sheet 形态、尺寸与两行文案一致 | 底部 sheet 组件 |
| S-43 | 同步变更内容：无结果时显示 summary；成功源显示 `sourceLabel`；无变更且无警告显示「课表、成绩和考试无变化」；warning 取「：」前文本警示色展示；失败源 ListTile 错误图标+`sourceLabel`+`message ?? '同步失败'` | `lib/ui/widgets/sync_changes_sheet.dart:44-66` | 部分（详情 sheet 显示源 label、摘要与失败信息；warning 分区未实现） | 分区顺序与空/警告/失败文案一致 | 底部 sheet、列表渲染 |
| S-44 | 变更条目：`before==null`→「新增」、`after==null`→「移除」、否则「更新」；标题「$label${change.category} · ${change.title}」；旧值行「原来  old」次级色；新值行「现在  current」accent 色 | `lib/ui/widgets/sync_changes_sheet.dart:74-103` | 部分（宿主写回预览提供变更条目；「新增/移除/更新」与前后值样式未对照） | 三类标签、标题拼接与前后值样式一致 | 变更渲染组件 |
| S-45 | `SessionCookie`：字段 name/value/domain/path/expires/httpOnly/secure/hostOnly；`isExpired`；`matches` 按 hostOnly 精确或域后缀、path 前缀、secure 仅 https、过期过滤；toJson/fromJson 字段完整 | `lib/net/session.dart:16-94` | 部分（audit：Cookie 仅应用内存共享；Cookie 模型字段未对照） | Cookie 字段、匹配与序列化一致 | 带 Cookie 的 HTTP 会话 |
| S-46 | `CookieJar`：键 `name\|domain\|path`；put 丢弃过期；absorb 解析 Set-Cookie；headerFor 按 path 长度降序拼 `name=value; `；has/valueOf；toJson/loadJson 跳过过期与坏条目；`parseSetCookie` 解析 Domain/Path/Expires/Max-Age/HttpOnly/Secure，默认 path 取目录 | `lib/net/session.dart:97-238` | 部分（内存 CookieJar 存在；跨重启持久化缺失） | Cookie 罐行为与 RFC 子集解析一致 | HTTP 会话、持久化 |
| S-47 | `HttpResult`：statusCode/url/bytes/headers/body；`isOk` 200–399；`header` 小写查表；`json` 解析失败返回 null；`SessionException` 携带 message/statusCode/url | `lib/net/session.dart:241-284` | 部分 | 响应模型字段与判定一致 | HTTP 会话 |
| S-48 | `AcademicSession` 默认配置：超时 25s、默认桌面 UA、`bypassSystemProxy=true`（直连）、onResponse 调试钩子；HttpClient `connectionTimeout`、`idleTimeout=30s`、自动解压、`findProxy=DIRECT`、自签证书仅放行 `swust.edu.cn` 与 `.cn` 域 | `lib/net/session.dart:287-334` | 缺失（v2 宿主 HTTP 能力未覆盖证书与直连策略） | 超时、直连、证书放行策略一致 | 带 Cookie 的 HTTP 客户端 |
| S-49 | `send` 请求流程：默认头 `Accept: text/html,application/json,*/*`、`Accept-Encoding: gzip, deflate`；按请求覆盖 UA；附 Cookie；表单按 UTF-8 urlencoded；支持 JSON 字节体；记录 onResponse；5 种 3xx 手动跟随最多 8 跳；303 改 GET 并清空 body；每跳吸收 Set-Cookie | `lib/net/session.dart:336-440` | 部分（宿主传输手动跟随重定向含 303 改 GET、逐跳吸收 Set-Cookie；默认头与 8 跳上限未逐条） | 请求头、表单编码、手动重定向与 Cookie 吸收一致 | HTTP 会话能力 |
| S-50 | PDF 下载与便捷方法：`downloadPdf` 带 `Accept: application/pdf` 与 Cookie，不自动重定向，非 200、`contentLength>maxBytes` 或累计超限抛 `FormatException('无法获取培养方案 PDF')`；提供 get/postForm/postJson 包装 | `lib/net/session.dart:442-506` | 部分（2026-12-26：flow v2 `request` 可带 `Accept`、Cookie 由宿主会话罐注入、非 2xx → `FLOW_HTTP_STATUS`、响应超 2 MiB → `FLOW_RESPONSE_TOO_LARGE`、`responseType:base64` 取字节交 `pdf_text`，由 `test/pdf_text_runtime_test.dart` 合成传输覆盖，无设备证据；差异：上限 2 MiB 而非 5..24 MB、无 `contentLength` 预检、传输层仍自动重定向、无 get/postForm/postJson 命名包装） | PDF 字节下载与限额一致 | PDF 下载能力 |
| S-51 | 响应头/解码/关闭：响应头小写并逗号合并；`decodeBody` 先取 Content-Type charset，否则嗅探前 4KB meta charset；`decodeWithCharset` 对 GBK/Big5 走 `GbkDecoder`，其余 UTF-8；`close` 强制释放；`GbkDecoder` 严格 UTF-8 失败后宽松解码并置 `lastDecodeLossy` | `lib/net/session.dart:516-593` | 缺失 | 字符集嗅探、解码降级与资源释放一致 | HTTP 会话能力 |
| S-52 | RSA 公钥解析：`RsaPublicKeySpec.fromBase64` 去空白/换行、base64url 转标准并补 `=`、去除前导 0；`fromHex` 去 `0x`、奇数位补 0，空指数默认 `10001` | `lib/net/rsa.dart:20-62` | 部分（flow v2 `crypto` 接受公钥并去空白；hex 形态与前导 0 归一未对拍） | 公钥解析规则一致 | 加密工具/宿主能力 |
| S-53 | RSA PKCS#1 v1.5 加密：块 `0x00\|\|0x02\|\|PS(≥8 非零随机字节)\|\|0x00\|\|M`，`c=m^e mod n`，定长大端输出；明文超 `k-11` 抛 `ArgumentError('明文过长：N 字节，RSA 块最多 K 字节')`；输出 base64 或大写 hex | `lib/net/rsa.dart:64-101` | 部分（`flow_crypto` 已实现 PKCS#1 v1.5 定长输出与明文上限；错误文案未对齐） | 填充、模幂、定长与两种编码一致 | 加密工具/宿主能力 |
| S-54 | RSA 辅助与金智密码兼容：base64 规范化、hex 编解码、BigInt 字节转换；`CasPasswordCipher.buildPlain` 生成 64 位随机字母数字前缀+密码明文；源码注明 SWUST CAS 无 `pwdDefaultEncryptSalt`，实测明文提交，该函数仅作兼容分支 | `lib/net/rsa.dart:103-172` | 缺失 | 辅助函数与兼容分支行为一致 | 加密工具 |
| S-55 | 调课表单打开与保存：`showModalBottomSheet`（透明、可滚动、safe area）；初始值取当前 `session` 的 weekday/startSlot/endSlot/location，默认「只调这一次」、不重复、重复到第 20 周；保存先确认影响，再调 `adjustSession`（含 selectedWeek、onlyThisWeek、weekday、startSlot、endSlot、repeatThroughWeek、location 空串转 null）并关闭 | `lib/ui/session_edit_sheet.dart:21-84` | 缺失 | 表单初值、默认选项与保存参数字段一致 | 底部 sheet、调课写回动作 |
| S-56 | 调课影响确认：按调整来源/`slotKey` 找原时段记录；计算受影响周（每周新增→当前周至指定周；只调这一次→当前周；从这次起→当前周至总周数内有原课的周）；逐周列出「第 N 周 · M/D 周X」；检查目标星期节次重叠课程并列出「发现课程冲突：A、B」（排除自身）；文案「将调整 N 周，目标节次为第 X–Y 节。」；按钮「返回修改」「确认保存」 | `lib/ui/session_edit_sheet.dart:86-163` | 缺失 | 影响周计算、冲突检测与确认弹窗文案一致 | 课表查询动作、对话框 |
| S-57 | 调课修改历史：无可恢复记录 SnackBar「这门课还没有可恢复的调课修改记录」；历史弹窗标题「调课修改历史」，条目显示「yyyy/M/d HH:mm」与旧调整「周X 第a-b节」（顿号连接）；选择后确认「恢复这次修改前的调课？」+「当前调课将被替换，已有课程提醒和系统日历导出会同步更新。」；按钮「取消」「恢复」；恢复成功关闭表单 | `lib/ui/session_edit_sheet.dart:165-232` | 缺失 | 历史列表、恢复确认与文案一致 | 调课历史查询、恢复动作 |
| S-58 | 调课表单头部与范围：标题「调课」17px；右上「修改历史」按钮；副标题「课程名 · 第 N 周 周X HH:mm-HH:mm」；影响范围三 pill「只调这一次 / 第 N 周」「从这次起一直改 / 保留原上课周次」「每周新增到指定周 / 适合固定调课或补课安排」；重复周下拉「重复到第几周」选项「第 i 周」（当前周..总周数） | `lib/ui/session_edit_sheet.dart:234-351` | 缺失 | 文案、选项互斥与下拉范围一致 | 表单组件、底部 sheet |
| S-59 | 调课表单其余控件：星期 7 个 chip「周一」…「周日」；节次起止下拉（选起始大于结束自动抬高结束）、中间「至」、下方显示新时间段；地点输入框 hint「留空表示不变」；保存按钮「保存」/「保存中…」禁用防重复提交 | `lib/ui/session_edit_sheet.dart:354-455` | 缺失 | 控件联动、提示与保存态一致 | 表单组件、时段选择 |
| S-60 | 节次下拉项格式：从 `minValue` 到 `schedule.slotCount`，文案「第 i 节  ${schedule.slotAt(i).start}」 | `lib/ui/session_edit_sheet.dart:574-620` | 缺失 | 选项格式与作息时间一致 | 表单组件、作息数据 |

## 覆盖统计

统计口径（2026-12-26 复核）：按本页每行「当前 v2 草稿状态」列首词归类，不按阶段或名义余数推算。复算命令：

```
pwsh -NoProfile -Command "$rows=@(); Get-Content docs/plans/SWUST_V511_PARITY_MATRIX.md -Encoding UTF8 | ForEach-Object { if ($_ -match '^\|\s*([A-Z])-(\d+)\s*\|') { $s=$_.Replace('\|','<PIPE>'); $c=$s.Trim('|').Split('|'); $st=$c[3].Trim(); $t=if($st.StartsWith('已具备')){'已具备'}elseif($st.StartsWith('部分')){'部分'}else{'缺失'}; $rows+=[pscustomobject]@{P=$matches[1];T=$t} } }; $rows | Group-Object T | ForEach-Object { \"$($_.Name)=$($_.Count)\" }; $rows | Group-Object P | Sort-Object Name | ForEach-Object { \"$($_.Name):\" + (($_.Group | Group-Object T | ForEach-Object { \" $($_.Name)=$($_.Count)\" }) -join '') }"
```

| 模块 | 编号前缀 | 条目数 | 已具备 | 部分 | 缺失 | 不可判定 |
| --- | --- | --- | --- | --- | --- | --- |
| 成绩 | G-01 ~ G-60 | 60 | 9 | 32 | 19 | 0 |
| 考试 | E-01 ~ E-40 | 40 | 13 | 9 | 18 | 0 |
| 学分与培养方案 | C-01 ~ C-55 | 55 | 12 | 14 | 29 | 0 |
| 校历 | L-01 ~ L-24 | 24 | 7 | 8 | 9 | 0 |
| 综合页 | H-01 ~ H-36 | 36 | 19 | 12 | 5 | 0 |
| 创新班 | I-01 ~ I-32 | 32 | 25 | 7 | 0 | 0 |
| 数据源与统一认证 | A-01 ~ A-45 | 45 | 8 | 22 | 15 | 0 |
| 教务抓取与同步 | S-01 ~ S-60 | 60 | 0 | 46 | 14 | 0 |
| **合计** | 8 个模块 | **352** | **93** | **150** | **109** | **0** |

说明：`I-19`~`I-32` 的 14 条依托单位行按 0.1.21 一次分组实测合并取证，逐条仍保留编号；`S` 模块无「已具备」是因为该模块没有任何真实账号同步或设备验收记录（见下节）。本轮 50 行状态有变：`A-05/07/15/19/20/21/22/23/30/31/34`、`E-02`、`S-07/08/09/12/13/14/15/16/17/18/19/21/22/23/24/25/26/27/28/29/30/33/34/36/38/39/40/41/42/43/44/49/52/53` 由「缺失」改为「部分」，`C-22`、`C-29` 由「缺失」改为「已具备」（`v2-0.1.17.md` 设备实测数值与基准一致），`E-05`、`E-06` 维持「部分」并更新 0.1.38 证据。`S-50` 由 0.1.37 台账复核时更新为「部分」（PDF 文本底座）。合计变化：已具备 91→93、部分 105→150、缺失 156→109。

## 未能核实 / 待验收事项

- 所有矩阵行的 v5.1.1 行号均来自 `git show v5.1.1:<path>` 实际源码，无「待核实」行号。
- `E-40`：计划 A3 提到的状态筛选控件在 v5.1.1 源码中不存在，矩阵与 0.1.35 插件都按「无此控件」处理；计划 A3 表述已在 2026-12-25 修正为「按分组标题 + 学期范围」。
- `0.1.11` 记录已存在：`docs/acceptance/v2-draft-plugin-2026-12-23.md` 有「0.1.11 试算可达状态模拟器实测（2026-12-24 01:05）」小节，实测 3.5/2/90 → 4.00/85.0/可达；不可达分支当时只有单测。后续 `v2-0.1.13.md` 已实测不可达文案，`G-40` 据此登记为已具备。
- 不可判定（仓库内证据不足，需补指定证据，不按名义余数登记）：像素级差异（字号/圆角/透明度，如 `G-05`、`G-07`、`G-15`、`C-28`、`E-24`、`L-06`、`L-12`、`L-13` 等）需同机型同缩放的 v5.1.1 对照截图；外部链接在真实浏览器/校园网下的可达性（`H-07`~`H-11`、`I-04`）需用户本机联网冒烟；真实教务登录、三源同步与写回（`S-01` 起整段）需真实账号授权后人工冒烟，合成回归不能替代。
- `S-52`、`S-53`：flow v2 `crypto` 支持公钥 RSA PKCS#1 v1.5 与 AES-128-CBC（`lib/plugins/runtime/flow_crypto.dart`），登记「部分」；`S-54` 的 64 位随机前缀/金智兼容分支与 hex 辅助导出无对应实现，维持「缺失」。`S-48`（直连/证书放行）、`S-51`（GBK/Big5 字符集嗅探）在宿主传输层没有对应实现（`io_session_network_transport.dart` 仅 UTF-8 解码），维持「缺失」。
- `A-16`、`A-17`：源卡状态色与单源 lastError 依赖宿主 `badge.toneField` 与失败状态桥；0.1.37 已接结构化最近错误，但「色调按 success/danger/warning 分色」与两行截断仍无设备记录，维持「部分」。
- 真实账号网络验收当前不可用：真实教务登录、图形验证码、短信真实发码、三源真实同步与写回（`S-01` 起整段、`A-27` 起相关行）没有真实账号授权与校园网/aTrust 条件，本页一律不登记「已具备」，只按合成/静态证据登记「部分」。
- `0.1.36`–`0.1.38`：插件目录均未签名、只做静态与合成运行时回归，未做设备验收，因此本页所有 0.1.36 之后的陈述仅作实现进度参考；`when.varNotEquals`、`parse_table_grid`、`pdf_text`、宿主协议版本 1.1.0 亦只有合成测试与代码证据。
