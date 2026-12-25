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
const String kHostProtocolVersion = '1.3.0';
