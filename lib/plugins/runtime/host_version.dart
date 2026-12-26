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
const String kHostProtocolVersion = '1.12.0';
