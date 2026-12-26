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
const String kHostProtocolVersion = '1.6.0';
