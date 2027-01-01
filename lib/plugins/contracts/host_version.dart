/// 宿主插件协议版本。
///
/// 这是插件清单 `hostRange` 的判定基准，不是应用发布版本：它表示宿主当前提供给
/// 外部声明式插件的协议与通用能力集合。只新增向后兼容的能力时提升次版本号，
/// 移除或改变既有能力语义时才提升主版本号。
///
/// 1.1.0（2026-12-26）新增：`when.varNotEquals` 条件取反、`parse_table_grid`
/// 表格网格解析、`pdf_text` PDF 文本抽取。插件若要依赖这些能力，`hostRange`
/// 下限应写 `>=1.1.0`；未使用它们的旧插件 `>=1.0.0 <2.0.0` 仍可安装运行。
///
/// 1.2.0（2026-12-26）新增：`match_records` 文本分条匹配（按元素/页独立匹配、
/// 数值列校验、去重、页级标志）与 `extract.optional` 可选匹配。插件若要依赖
/// 这两项能力，`hostRange` 下限应写 `>=1.2.0`；未使用它们的旧插件不受影响。
///
/// 1.3.0（2026-12-26）新增：`sort_list` 列表排序、`fallback_value` 范围值回退，
/// 以及 `filter_list` 的成员过滤（`inVar`/`inFieldVar`）与日期窗口
/// （`afterVar`/`beforeVar`/`inclusive`）。插件若要依赖这些能力，`hostRange`
/// 下限应写 `>=1.3.0`。
///
/// 1.4.0（2026-12-26）新增：`grade_analysis` 的 `recentComparison`/
/// `hasRecentComparison`/`explanations` 输出（G-26、G-27、G-29~G-31），以及
/// `plan_lookup`、`degree_match` 两个通用匹配算子（C-41、C-42）。插件若要依赖
/// 这些能力，`hostRange` 下限应写 `>=1.4.0`；未使用它们的旧插件不受影响。
///
/// 1.5.0（2026-12-26）新增：视图 `dialog` 字段的本地数字校验
/// （`errorText`/`rangeErrorText`、`min`/`max` 闭区间、`number` 禁小数点、
/// `decimal` 允许小数，提交前拦截并内联报错）；以及 `planCourseRows`、
/// `planTotalCredits`、`planRequirementsActive`、`planIssueText` 等只读快照字段；
/// 以及 `assert` 的变量字面包含断言 `containsVar`/`notContainsVar`
/// （参考值缺失给 `FLOW_VARIABLE_MISSING`，空白或非文本视为无法证明命中）。
/// 插件若要依赖这些能力，`hostRange` 下限应写 `>=1.5.0`。
///
/// 1.5.1（2026-12-26）新增：`filter_list.fields`（多字段拼接后做文本谓词，
/// 用于 `courseType + nature` 这类拼接口径）、`filter_list.optionalVars`
/// （引用变量缺失、null 或空白时该谓词不生效，用于「筛选项=全部」时中性化）
/// 与 `filter_list.trimVar`（`containsVar` 的参考值先 trim 再匹配）。
/// 插件若要依赖这些能力，`hostRange` 下限应写 `>=1.5.1`。
///
/// 1.6.0（2026-12-26）新增：声明式视图控件可直接驱动流程变量与本地动作链。
/// `toggle` 支持 `valueVar`/`action`，`select` 支持静态 `options` 与 `debounceMs`
/// 并在 `action` 缺省时只写页面变量，`collection` 支持 `localFilterSort`、
/// `searchAction`/`searchVar`/`debounceMs`、`filterAction`/`filterVar`、
/// `sortAction`/`sortVar`（排序项可选 `value`）；页面可选 `actionFollowUps`
/// （动作成功后按序执行后续动作链）与 `actionReloadOnLoad`（限定哪些用户动作
/// 结束后自动触发 `onLoad`，缺省保持全部触发，配置了 `actionFollowUps` 的动作
/// 会在链尾按需追加 `onLoad`）。插件若要依赖这些能力，
/// `hostRange` 下限应写 `>=1.6.0`；未使用它们的旧插件不受影响。
///
/// 1.7.0（2026-12-26）新增：声明式列表与标签的通用视觉参数。
/// `collection` 支持 `itemBottomPadding`、列表 `listPaddingLeft/Top/Right/Bottom`
/// 与排序菜单 `sortDefaultLabel`、`sortInactiveText`、`sortActivePrefix`、
/// `sortTooltip`、`sortShowCheck`、`sortAccentActive`、`sortMenuIcon`、
/// `sortItemHeight`；页面根 `column` 支持 `listPadding`
/// （`left/top/right/bottom/bottomNav`）；`tag` 支持 `radius`、`fontSize`、
/// `fontWeight`、`backgroundAlpha`、`paddingHorizontal`、`paddingVertical`；
/// `styledText` 支持 `fontSize` 覆盖预设字号；`segmented` 支持 `topInset`。
/// 全部字段可选且默认值保持既有渲染行为；依赖它们的插件 `hostRange`
/// 下限应写 `>=1.7.0`。
///
/// 1.8.0（2026-12-26）新增：`collection` 搜索框可选视觉参数 `searchHeight`
/// （0..80，默认 38）与 `searchRadius`（0..24，默认 10）。缺省保持既有
/// 38 高、10 圆角；hint、前缀搜索图标与后缀清除按钮沿用既有行为。
/// 依赖这些字段的插件 `hostRange` 下限应写 `>=1.8.0`。
///
/// 1.9.0（2026-12-26）新增：通用语义色调 `hero`，随当前 `Theme.colorScheme`
/// 变化。`panel.tone`（含 `toneField`）为 `hero` 时填充取 `primaryContainer`，
/// `gradient: true` 时使用与旧版主题一致的 primaryContainer 浅渐变；
/// `styledText.color`（含 `{"field": …}` 动态引用）等文本色调为 `hero` 时取
/// `onPrimaryContainer`。既有 `warm` 固定琥珀色与默认色调行为不变；依赖
/// `hero` 的插件 `hostRange` 下限应写 `>=1.9.0`。
///
/// 1.10.0（2026-12-26）新增：页面级可选 `pullRefreshAction`，把下拉手势绑定到
/// 一个已声明的动作 id（`actions` 或 `sourceSync` 组），仅页面根为 `column`
/// 时可用；缺省不安装下拉刷新，渲染与 1.9.0 一致。启用后列表滚动视图采用
/// 始终可拖动策略，空内容页也能下拉，加载与失败反馈沿用既有动作链路。
/// 依赖该字段的插件 `hostRange` 下限应写 `>=1.10.0`。
///
/// 1.11.0（2026-12-26）新增：视图节点 `segmentBar` 分段进度条。`items` 为
/// 1..8 段，每段 `value` 为 0..1 的比例（数值字面量或 `{field: …}`/模板绑定），
/// 渲染时按 `value*10` 四舍五入得到 flex 参与剩余宽度分配，段色取 `tone`
/// 语义色（默认 `accent`）；全部段解析为零时渲染中性空轨道，缺变量、非数字、
/// 负值按 0 处理。可选 `height`（4..24，默认 10）、`label`、`trailing`。
/// 节点为纯展示，缺省不影响其它节点渲染；依赖它的插件 `hostRange` 下限应写
/// `>=1.11.0`。
///
/// 1.12.0（2026-12-27）新增：`row`、`styledText`、`metric` 可选
/// `disableTextScaling`（默认 `false`）。节点显式设为 `true` 时，该节点及其
/// 子树固定使用 `TextScaler.noScaling`，不随系统字体倍率放大；未设置或为
/// `false` 的节点仍按系统字号缩放。该能力用于固定宽度、已知会溢出的局部
/// 排版，默认行为与 1.11.0 一致；依赖它的插件 `hostRange` 下限应写
/// `>=1.12.0`。
///
/// 1.13.0（2026-12-27）新增：语义文字色 `heroSecondary`、`heroTertiary`
/// （`hero` 强调卡片上的次级/三级文字，取
/// `onPrimaryContainer` 以 72%/55% 叠加 `primaryContainer`，随当前
/// `Theme.colorScheme` 变化），可用于 `styledText.color`（含 `{field: …}`
/// 动态引用）、`tag.tone` 等既有色调位置；`tag` 底色与文字色分开推导，
/// 两个新色作为 `tag.tone` 时底色仍按 hero 派生。`divider` 节点新增可选
/// `orientation`（`horizontal`/`vertical`，等价别名 `direction`）、`tone`
/// 与 `toneField`（分隔线颜色取语义色）、`alpha`（覆盖基础色透明度）与
/// `height`（横线占位高度，竖线必填高度）；缺省行为与 1.12.0 一致。
/// 依赖这些字段的插件 `hostRange` 下限应写 `>=1.13.0`。
///
/// 1.14.0（2026-12-27）新增：`groupedCollection` 可选布尔 `showControls`
/// （默认 `true`）。设为 `false` 时只隐藏维度分段控件与二级筛选 chips，
/// 分组标题、组内合计、`initialExpanded` 初始展开与 item 列表保持渲染，
/// 分组维度固定按 `defaultDimension`；`true` 或缺省时渲染与 1.13.0 一致。
/// 依赖该字段的插件 `hostRange` 下限应写 `>=1.14.0`。
///
/// 1.15.0（2026-12-27）新增：`group_rows` 可选字符串明细聚合
/// `detailField`/`detailAs`（成员行普通文本字段按输入顺序拼接、默认去空、
/// 分隔符 `detailSeparator` 缺省 `、`、`skipEmpty` 缺省 `true`，宿主不做
/// 单位或业务词汇拼接）；`groupedCollection` 可选 `sumDecimals`（0..4，
/// 缺省 1）、`sumTrimZeros`（缺省 `false`）与 `summaryTemplate`
/// （支持 `{{count}}`/`{{sum}}`/`{{sumOf.<field>}}`/`{{group}}`，存在时
/// 组头右侧只渲染这一条文本）。全部缺省时输出与渲染与 1.14.0 一致；
/// 依赖这些字段的插件 `hostRange` 下限应写 `>=1.15.0`。
///
/// 1.16.0（2026-12-27）新增：`row.flex` 允许 `0`，表示该槽位按内容取
/// 自然宽度、不参与剩余空间等分，用于「下拉选择 + 累积标签 + 眼睛开关」
/// 这类必须保持单行的紧凑控件；`toggle` 新增可选布尔 `iconOnly`
/// （缺省 `false`），为 `true` 时只渲染眼睛图标并保留 `label` 作为无障碍
/// 提示。同时 `warm` 色调与 `pages.<id>.background: warm` 改为跟随主题
/// 种子色（旧版固定暖米色 `#FFF5E6`/`#FFF8EC`），浅色 `primaryContainer`
/// 明度由 0.91 调整为 0.85，恢复 5.1.1 统计卡的面板层级。
/// 依赖新字段的插件 `hostRange` 下限应写 `>=1.16.0`。
///
/// 1.17.0（2026-12-27）新增：flow v2 `date_calc`。只读日期/周次计算动作，
/// 输入 ISO 日期时间与可选学期起始日，按声明输出标准化日期、本地 ISO 时间、
/// 星期序号/名称、自然日差、未截断学期周次（开学前为 0）、学期起始日与
/// 目标日期所在周一/周日。缺少 `start` 时只允许日期/星期/周区间输出；
/// 引用 `dayOffset`/`week`/`termStart` 会在解析期拒绝。旧 `date_math`
/// 行为不变；依赖 `date_calc` 的插件 `hostRange` 下限应写 `>=1.17.0`。
///
/// 1.18.0（2026-12-27）新增：`date_calc.offsetMinutes`。可选分钟偏移，
/// 缺省 `0` 保持 1.17.0 行为；取值为 -5256000..5256000（±3650 天）整数。
/// 输入先按 `DateTime.toLocal()` 归一化，再按经过时长加减分钟，负值向过去
/// 移动；输出日期、星期、周次与 `dateTime` 均以偏移后的本地时间计算。
/// 依赖该字段的插件 `hostRange` 下限应写 `>=1.18.0`。
/// 1.19.0（2026-12-28）新增通用紧凑筛选控件参数（均可选，缺省行为不变）：
/// `select.compact`（无边框浮标的紧凑胶囊下拉、单行省略）与 `select.icon`
/// （胶囊前缀图标，取值来自通用图标白名单）；`toggle.icon` / `toggle.activeIcon`
/// （方块图标开关与激活态图标，`iconOnly` 时渲染紧凑 IconButton）；
/// `collection.searchTrailing`（与搜索框同一行右侧排列的紧凑筛选控件列表）；
/// `collapsible.flat`（无卡片底的无边框折叠标题区）、`collectionSortFor`
/// （从整页根节点按 id/bind 查找排序菜单来源集合）与 `subtitleInline`。
/// 依赖上述字段的插件 `hostRange` 下限应写 `>=1.19.0`。
///
/// 1.20.0（2026-12-28）新增 `school.profile` 通用清单贡献。schemaVersion 2
/// 插件可在 `profile` 中声明学校档案；该贡献不执行 flow、不引用 view。
/// 宿主按启用插件集合原子注册档案，停用、更新或卸载时移除对应项；同一
/// 档案 id 不允许被两个插件声明。宿主不内置任何学校档案或默认值。依赖
/// 该贡献的插件 `hostRange` 下限应写 `>=1.20.0`。
///
/// 1.21.0（2026-12-28）新增通用表格识别与课表网格解析：`table_classify`
/// 按表头关键词打分判定表格用途（课表/成绩/考试/未知），可选 `all` 枚举
/// 页面内全部表格；`parse_timetable_table` 在前 5 行内定位星期表头，按
/// 单元格换行或 2+ 空格拆分课程名、教师、周次与地点，节次缺省 1、周次
/// 缺省 `{1}`，输出 `courses`/`sessions` 中性行。宿主不内置学校域名、
/// 校名或校历常量；`select` 新增可选 `maxWidth`（24..1200），在紧凑与
/// 普通两种形态下覆盖内建宽度（紧凑缺省无图标 118 / 有图标 188），缺省
/// 渲染与 1.20.0 一致。依赖这些能力的插件 `hostRange` 下限应写
/// `>=1.21.0`。
///
/// 1.22.0（2026-12-28）新增通用 `calendar.markLabels`（可选布尔，缺省 `false`）
/// 与 marks 项可选文本 `label`。`markLabels` 为 `true` 时启用对齐 v5.1.1 的
/// 日格结构：26×26 圆底（今日 primary 底白字、带标签 mark 按 tone 色 13% 底与
/// 粗体字、普通日透明底 textSecondary 字）+ 固定 10px 底部槽位；带非空 `label`
/// 的 mark 在该槽位显示 8px w600 文字（如「休」），无标签但有 tone 的 mark
/// 仍显示原 5px 圆点，既无标签也无 mark 的日格保留 10px 占位，保证所有日格
/// 高度严格一致（网格 `mainAxisExtent` 为 40，与 v5.1.1 `_DayCell` 等高）。
/// `markLabels` 缺省或 `false` 时保持原「13px 日期 + 5px 圆点」
/// 渲染完全不变。依赖该参数的插件 `hostRange` 下限应写 `>=1.22.0`。
/// 1.23.0（2026-12-28）新增 flow v2 `random_string`。受限通用随机串生成：
/// 字符集固定为 62 个 ASCII 字母数字（`0-9`、`A-Z`、`a-z`），插件无法传入
/// 自定义字符集；随机源固定 `Random.secure()`；可选 `length` 为 1..256 整数，
/// 缺省 `64`（对齐 CAS 口令盐的 64 位字母数字前缀）；结果必须写入显式
/// `saveAs` 变量。生成值不进入 trace 或任何日志，只能经插件显式 `emit`
/// 离开流程。依赖该操作的插件 `hostRange` 下限应写 `>=1.23.0`。
///
/// 1.24.0（2026-12-28）把 `extract.optional` 从 `format: regex` 扩展到
/// `format: json`。可选提取在 JSON 路径缺失、数组下标无效、路径中间节点不是
/// 容器三种情况下不再抛 `FLOW_EXTRACT_NOT_FOUND`，而是写 `default`（缺省 `''`）；
/// 路径存在但值为 `null` 时沿用既有 `default` 回退。`default` 仍必须与
/// `optional: true` 同时声明且为标量，`format: html` 继续拒绝 `optional`。
/// 未声明 `optional` 的插件行为与 1.23.0 完全一致。依赖该能力的插件
/// `hostRange` 下限应写 `>=1.24.0`。
///
/// 1.25.0（2026-12-28）新增 flow v2 `semester_terms` 与 `calendar_terms`。
/// `semester_terms` 只读本地输入，按学期 id → 课表页 `select#xnm/xqm` 或
/// hidden input → 8 月分界的顺序解析当前学年学期，并按学号前缀入学年
/// 倒序枚举；`calendar_terms` 按声明顺序尝试多个校历候选请求，读取
/// `xqlbList/items/rows` 与可配置字段，按 `ceil(天数/7).clamp(min,max)`
/// 计算周数（无结束日取 `defaultWeeks`），并生成学期 id 与名称。两项均
/// 不内置学校域名、接口路径或校历常量；依赖它们的插件 `hostRange` 下限
/// 应写 `>=1.25.0`。
///
/// 1.26.0（2026-12-28）新增 flow v2 `parse_timetable_tables`：输入整页
/// HTML，按 `table_classify` 同一阈值遍历候选表，只解析判定为课表的表，
/// 输出汇总课程/时段与来源表下标、计数。分类与网格解析与
/// `table_classify`/`parse_timetable_table` 共用同一实现，`rowspan`/`colspan`
/// 覆盖格、`<br>` 换行、节次与周次缺省值均与 v5.1.1 `scanPage` 一致；可选
/// `headerRows`（1..5，缺省 5）只收窄星期表头扫描行数，不超出 v5.1.1 的
/// 前 5 行范围。宿主不内置学校域名、接口路径或固定表位；依赖该操作的插件
/// `hostRange` 下限应写 `>=1.26.0`。
///
/// 1.27.0（2026-12-28）视图 v2 `row` 新增可选字符串字段
/// `mainAxisAlignment`（`start`/`center`/`end`，缺省 `start`），用于控制
/// 行内子槽在水平主轴上的排列，支持自然宽 trailing 组贴右且左组保持紧凑。
/// 未声明时渲染行为与 1.26.0 完全一致；`<1.27.0` 宿主会按未知字段以
/// `VIEW_INVALID` 拒绝。依赖该参数的插件 `hostRange` 下限应写 `>=1.27.0`。
///
/// 1.28.0（2026-12-28）新增课表列表解析：`parse_timetable_table`/
/// `parse_timetable_tables` 接受可选 `cellBlockSelector`，按插件声明的
/// 相对单元格选择器把一个表格格拆成多个课程块；新增
/// `parse_timetable_rows`，把插件用 `parse_tables` 从列表型课表读出的行
/// 归一化为课程/时段。宿主不内置 `.kbcontent`、`#kblist` 或任何学校表头，
/// 选择器与列别名仍由插件声明；依赖这些能力的插件 `hostRange` 下限应写
/// `>=1.28.0`。
///
/// 1.29.0（2026-12-28）flow v2 新增 `scan_generic_page`：一次扫描 HTML 页面
/// 或页面数组中的全部候选表，按通用表头特征分类并聚合课表、成绩与考试；
/// 输出 `tableCount/detectedKinds/courseCount/sessionCount/gradeCount/examCount`
/// 与四类记录。选择器、学期与单元格块选择器均由插件声明，宿主不内置学校
/// 域名、表头或固定表位。依赖该操作的插件 `hostRange` 下限应写
/// `>=1.29.0`。
///
/// 1.30.0（2026-12-28）flow v2 新增 `text_sections`：把插件提供的正文按换行
/// 合并为段落，按中文序号/「（」短行/阿拉伯数字序号判定小标题，把标题与
/// 粘连正文切开（先取 `headingTitles` 词表的最长前缀，未命中退回「序号 +
/// 遇标点前至多 `fallbackHeadingMaxChars` 字」），并按 `summaryAnchor` 生成
/// 一句话摘要。小标题词表、摘要锚点与四项阈值全部由插件声明，宿主不内置
/// 任何中文词表、学校词语或课程结构。输出 `paragraphCount/headingCount/
/// summaryAnchorFound/summary/paragraphs`，输入上限 20000 字符，轨迹只记录
/// 段落数、标题数与摘要长度，不含正文。依赖该操作的插件 `hostRange` 下限
/// 应写 `>=1.30.0`。
///
/// 1.31.0（2026-12-28）`sourceSync` 组从「每源一项」放宽为「按数据集拆项」：
/// 单个组最多 16 项，允许同一 `sourceId` 出现多次，宿主按项独立执行与写回、
/// 逐项记录短状态与详情，并把同一数据源的所有项合并为该源的成功/部分成功/
/// 失败状态；全局同步时间仍要求整批全部成功。依赖该编排语义的插件
/// `hostRange` 下限应写 `>=1.31.0`。
///
/// 1.32.0（2026-12-29）对齐批次新增的可选能力：`button`/`actionRow` 的 `tooltip`、
/// `dialog.icon`/`iconTone`、`request.maxBytes`/`followRedirects`、
/// 页面级与源级的 `needsLoginAction`，以及插件数据快照里的 `schoolCalendar`/
/// `schoolHolidays`。这批全部可选、默认行为不变；依赖它们的插件 `hostRange`
/// 下限应写 `>=1.32.0`。
///
/// 1.33.0（2026-12-29）条件执行与图标补齐：`assert.onFail: 'continue'`（失败不中断，
/// 结果写进 `saveOkAs`，缺省名为 `<id>Ok`）与 `captcha.whenVar`（条件为真才弹验证码，
/// 跳过时该步的 `saveAs` 写空串）；`dialog.triggerIcon`（触发器前置图标）；
/// `icon.size` 上限由 40 放宽到 48；图标名单新增 `checkCircleFilled`。
/// 以上均可选、缺省行为不变；依赖它们的插件 `hostRange` 下限写 `>=1.33.0`。
///
/// 1.34.0（2026-12-29）流程能力：`repeat` 循环算子（`over`/`count` + `as`/`indexAs` +
/// `maxIterations` + 嵌套迭代体，迭代变量按轮还原、与顶层共用 id 命名空间）；
/// `request.onHttpError: 'continue'`（非 2xx 不中断，`saveBodyAs` 写响应体原文、
/// `saveStatusAs` 写状态）、`request.candidates`（1..8 个变体按序尝试，命中即停、
/// 命中下标写 `saveIndexAs`，命中判定为「2xx 且响应体非空」）。
/// 依赖这些能力的插件 `hostRange` 下限写 `>=1.34.0`。
///
/// 1.35.0（2026-12-29）声明即渲染：`tag.radius`（缺省 3）、`tap.radius`（缺省 0）、
/// 新增 `collapsible.radius`（缺省 G20）统一按声明值渲染，解析上限统一放宽到 32、
/// 渲染期一律钳到 `kCardRadius`(20)；此前这三处写死 G20，插件声明了也不生效。
/// 依赖这些能力的插件 `hostRange` 下限写 `>=1.35.0`。
///
/// 1.36.0（2026-12-29）两处收口：`session_renew_captcha` op（宿主侧「仅验证码续期会话」
/// 通道；当前宿主没有可重放凭据，调用返回 `SESSION_RENEW_UNSUPPORTED`，待 P7 安全存储
/// 接入后才可能成功）；`manage.failureText`（管理弹窗保存失败的逐字文案）。
/// 依赖这些能力的插件 `hostRange` 下限写 `>=1.36.0`。
///
/// 1.37.0（2026-12-29）三项交互能力 + 两个小补：`formSheet.fields[].action` 字段内联动作
/// （`actions[].width/height/loadingText`，解析校验 56..240 / 32..88 / 1..24）；
/// `runFlow` 的实时进度接进面板（`progressField`/`progressTextField`/`progressTextTemplate`）；
/// `segmented.pullRefreshActions` 分段级下拉与 `pullRefreshSkipField` 静默跳过；
/// 新 op `group_courses`（按学期分组的基准口径）；插件上下文新增 `pullToRefresh`。
/// 依赖这些能力的插件 `hostRange` 下限写 `>=1.37.0`。
///
/// 1.38.0（2026-12-29）三个收口：`panel.borderAlpha`（0..1，缺省沿用深浅色 0.26/0.45）；
/// `pdf_text`/`parse_table` 的步骤级 `onFail: 'continue'`（只吞内容级错误码，失败写
/// `saveErrorAs`，缺省 `<id>Error`）；新 op `normalize_text`（全角折半角 / 去全部空白 /
/// 可选小写）。依赖这些能力的插件 `hostRange` 下限写 `>=1.38.0`。
///
/// 1.39.0（2026-12-29）：`credit_summary` 追加分段条专用的四个比例
/// `saveSegReqEarnedAs` / `saveSegReqPendingAs` / `saveSegEleEarnedAs` /
/// `saveSegElePendingAs`（以及 `saveRequiredPendingAs` / `saveElectivePendingAs`），
/// 让分段条与图例用同一遍聚合，不再由插件侧重算分类与权重；同时 `segmentBar`
/// 的段宽分辨率从 10% 提到 0.1%（原来 56.5% 会被渲成 60%）。依赖这两项的插件
/// `hostRange` 下限写 `>=1.39.0`。
/// 1.40.0（2027-01-01）页面级只读自愈动作：`pages.<id>.autoRun`（1..4 项），
/// 每项 `{action, whenVar, whenEquals?, minIntervalSeconds?}`。条件成立时宿主
/// 自动执行一次该动作，来源标记为 `autoRun`：与 `onLoad` 同级受限——
/// `sourceSync` 组、`data.write` 写回一律拒绝，且失败静默（只写调试日志，
/// 不弹横幅）；同一页实例内每个声明只自动执行一次，条件由真变假后再成立可
/// 重来；`minIntervalSeconds`（0..3600，缺省 30）限制同一动作的自动尝试频率。
/// `action` 必须是本页 `actions` 的键，不能指向 `routes` 或 `sourceSync` 组。
/// 依赖该字段的插件 `hostRange` 下限写 `>=1.40.0`。
///
/// 1.41.0（2027-01-02）两处收口：
/// 1) `groupedCollection.expandAll`（布尔，缺省 false）：所有分组默认展开。
///    `initialExpanded` 只能写死分组名，而学分/校历这类页面的分组值来自数据
///    （性质、学期），作者无法枚举；v5.1.1 的对应页面是所有分组直接铺开，
///    声明式默认折叠会让用户只看到几个标题就以为「没有课程」。
/// 2) 路由子页执行自己的 `pages.<id>.onLoad`：进入学分、登录与同步、校历、
///    门户、培养方案等 route 目标页时，宿主在切页后按 `onLoad` 来源执行一次
///    该页声明的流程（`back` 不重跑）。此前切页后直接返回，这些页面的首屏
///    数据永远为空。
/// 依赖这两项行为的插件 `hostRange` 下限写 `>=1.41.0`。
const String kHostProtocolVersion = '1.41.0';
