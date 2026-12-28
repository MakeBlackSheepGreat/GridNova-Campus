# ADR-002：外部插件清单与执行协议 v1

- 状态：已接受（P1 冻结，2026-12-22）
- 权威实现：`lib/plugins/contracts/plugin_manifest.dart`、`declarative_flow.dart`、`declarative_views.dart`、`external_plugin.dart`
- 相关：[ADR-001](0001-external-plugin-runtime.md)、[威胁模型](../security/threat-model.md)

本文冻结的是外部市场插件的 wire format v1。发布后 id、字段含义和已有操作码语义保持兼容；新增字段、枚举或操作码必须提升 schemaVersion 或引入宿主可协商的协议版本，并按迁移测试处理。v1 JSON 接受严格字段集，未知字段直接报错，防止笔误被静默忽略。

## 1. 包与清单

P1 探针以目录装载：`manifest.json` 由宿主固定读取，清单内 `entry` 指向两个单层相对 JSON 文件（当前夹具为 `flows.json` 与 `views.json`）。文件名只允许小写字母、数字、点、下划线、短横，并以 `.json` 结尾；出现路径分隔符或 `..` 时以 `MANIFEST_ENTRY_INVALID` 失败。P4 再将该结构封装成确定性归档，并增加签名、摘要与资源文件规则。

清单示例（合成夹具的脱敏版本）：

```json
{
  "schemaVersion": 1,
  "id": "org.demo.timetable",
  "name": "演示教务课表",
  "description": "合成校务系统课表探针，仅用于 P1 测试",
  "version": "0.1.0",
  "hostRange": ">=1.0.0 <2.0.0",
  "license": "MIT",
  "permissions": [
    {"capability": "network.request", "origins": ["https://jw.demo.invalid"]}
  ],
  "dependencies": [],
  "entry": {"flows": "flows.json", "views": "views.json"},
  "contributes": [
    {"slot": "source.adapter", "flow": "loginAndFetch", "view": "timetable"}
  ]
}
```

| 字段 | 必填 | v1 规则 |
| --- | --- | --- |
| `schemaVersion` | 是 | 整数 1；其他值为 `MANIFEST_SCHEMA_UNSUPPORTED` |
| `id` | 是 | 至少三段点分稳定小写标识：首段以 a-z 开始，各段含 a-z/0-9/短横，后续段以 a-z/0-9 开始；不随版本变化 |
| `name` | 是 | 非空文本 |
| `description` | 否 | 缺省空串；出现时为不超过 200 字的文本 |
| `version` | 是 | 严格 `MAJOR.MINOR.PATCH` 非负整数，无前导零；v1 不接受预发布/构建后缀 |
| `hostRange` | 是 | 宿主版本范围，见下 |
| `license` | 是 | 非空许可证文本，推荐 SPDX 标识 |
| `permissions` | 是 | 能力声明数组，可为空；默认无权限 |
| `dependencies` | 是 | 依赖声明数组，可为空；v1 字段必填，避免省略与空数组语义不清 |
| `entry` | 是 | 仅有 `flows`、`views` 两个单层相对 JSON 入口 |
| `contributes` | 是 | 非空贡献数组，每项有 `slot`、`flow`、`view`；装载时确认流程存在、页面存在 |

### 版本范围

v1 接受单独一个 `^X.Y.Z` 或 `~X.Y.Z`，或以空格分隔的比较子列表（`>=`、`<=`、`>`、`<`、`=`）。`^` 对主版本号大于 0 时锁到下一个主版本，0.x 时锁到下一个次版本，0.0.x 时锁到下一个补丁；`~` 锁到下一个次版本。v1 不支持 `||`、x 范围、预发布标签或通配符。依赖的 `range` 使用同一语法。

宿主在装载时比较自身协议/应用版本与 `hostRange`，不匹配则 `MANIFEST_HOST_INCOMPATIBLE`。版本解析与依赖求解分开：当前 `hostVersion = 1.0.0` 仅用于探针；P2 起宿主提供真实兼容版本，P5 的求解器按依赖范围选版本、检测环与冲突。

### 权限词表 v1

| capability | origins | 执行状态 |
| --- | --- | --- |
| `network.request` | 必填、非空 | P1 已实现代理校验；生产默认未授权 |
| `browser.session` | 必填、非空 | 词表与校验已存在；执行代理在 P8 接入授权浏览器会话，P1 不声称可用 |
| `storage.plugin` | 必须缺省或空 | 仅声明按插件隔离的存储命名空间，P2 实现持久化代理 |

源只接受精确 HTTPS 源：不得含用户信息、路径（根斜杠除外）、查询、片段或通配符；解析后小写主机并省去默认端口。任何网络动作在发出前由宿主代理核对已授予能力及已授权源集合。清单声明不自动等于授权。新增能力必须提升词表版本，旧宿主对未知能力报 `PERMISSION_UNKNOWN`。

### 依赖声明

每项只含 `id`（合法插件 id）与 `range`（合法范围）。自依赖和重复依赖 id 报 `MANIFEST_DEPENDENCY_INVALID`。v1 不做传递安装、可选依赖或版本冲突自动选择；这些属于 P4/P5 的市场核心。插件运行时不得自行加载依赖文件。

## 2. 流程文档与操作码

`flows.json` 为 `{"schemaVersion":1,"flows":{<flowId>:{...}}}`，根只允许这两个字段。流程对象只有 `id`、`steps`；id 与键名一致，步骤数 1..128，步骤 id 唯一且匹配 `^[a-z][a-zA-Z0-9]*$`。每个步骤都有 `id`、`op`，各操作码只允许其声明字段。

| `op` | 字段与语义 |
| --- | --- |
| `prompt` | `fields` 为 1..8 项；每项 `name`、`label`（不超过 32 字）、`kind` 取 text/phone/otp、`secret` 为布尔值。宿主表单采集后写入私有变量；当前 phone 限可选加号加 6–20 位数字，otp 限 4–8 位数字，文本不超过 128 字；空值/超长值报错 |
| `request` | `method` 为 GET 或 POST，`url` 为 HTTPS 且带主机、无用户信息，`responseType` 为 json 或 html，`saveAs` 为变量标识；POST 必须有 JSON 对象体，GET 不带体；html 类型只允许无体 GET。对象体通过 `{"$var":"变量名"}` 引用私有变量，其余为字面量 |
| `parse_table` | `input` 引用已保存的 HTML 变量，`tableSelector` 为不超过 128 字符的 CSS 选择器，`columns` 为非空表头到输出字段的映射（最多 16 列，字段名为小写驼峰），`saveAs` 为输出数据集名。读取 `thead th` 表头与 `tbody tr td`，去除首尾空白，忽略空行；无表、缺列、列数不足、空数据或超过 10,000 行报错 |

流程顺序执行；遇到失败立即停止，不返回半成品。当前默认最多 16 次网络请求，可由宿主下调。v1 没有表达式求值、循环、函数、模板拼接、动态代码、文件 API 或原生调用。后续若有必要可增加 `parse_json`、分页循环、条件分支、浏览器输入等新操作码，并在此先登记语义、限制与兼容要求。

请求成功后：json 响应必须为对象且 `ok === true`（探针合同），变量只保留解释器内部；html 保存为私有原文。只有 `parse_table` 的规范化结果进入 `FlowResult.outputs`。轨迹只记录步骤 id、输入字段元数据、HTTP 状态和行数，不记录输入值、Cookie、会话键、响应体或原始 HTML。

## 3. 视图文档

`views.json` 为 `{"schemaVersion":1,"pages":{<pageId>:{...}}}`。页面 id 小写驼峰，对象只含 `title`（不超过 64 字）、`root`。节点嵌套最多 12 层、总量最多 2048，超限报 `VIEW_LIMIT_EXCEEDED`。v1 节点：

- `list`：`bind`（输出数据集名）、`emptyText`（可省，默认空串）、`item`（子节点）。
- `card`：`title` 必填，`subtitle`、`trailing` 可省；值为字面文本或 `{"field":"字段名"}`。
- `text`：`value` 为字面文本或字段引用。

宿主 `DeclarativePage` 用 Material 列表与卡片渲染这些节点；没有 HTML 注入、脚本执行或任意 Widget 构造入口。数据缺失字段解析为空串，列表绑定非数组按空态处理。更多控件须先扩展此协议并同步宿主渲染器。

## 4. 稳定错误码（探针范围）

| 类别 | 错误码 |
| --- | --- |
| 清单 | `MANIFEST_INVALID`、`MANIFEST_SCHEMA_UNSUPPORTED`、`MANIFEST_ID_INVALID`、`MANIFEST_VERSION_INVALID`、`MANIFEST_HOST_RANGE_INVALID`、`MANIFEST_HOST_INCOMPATIBLE`、`MANIFEST_ENTRY_INVALID`、`MANIFEST_DEPENDENCY_INVALID` |
| 权限与代理 | `PERMISSION_UNKNOWN`、`PERMISSION_ORIGIN_INVALID`、`PERMISSION_ORIGIN_REQUIRED`、`PERMISSION_DENIED`、`PERMISSION_ORIGIN_DENIED`、`TRANSPORT_UNSAFE_URL`、`BROKER_REQUEST_INVALID` |
| 流程 | `FLOW_INVALID`、`FLOW_NOT_FOUND`、`FLOW_UNKNOWN_OP`、`FLOW_PROMPT_INVALID`、`FLOW_BUDGET_EXCEEDED`、`FLOW_HTTP_STATUS`、`FLOW_RESPONSE_INVALID`、`FLOW_VARIABLE_MISSING` |
| 解析与视图 | `PARSER_TABLE_NOT_FOUND`、`PARSER_COLUMNS_MISSING`、`PARSER_TABLE_INVALID`、`VIEW_SCHEMA_UNSUPPORTED`、`VIEW_INVALID`、`VIEW_NOT_FOUND`、`VIEW_TYPE_UNSUPPORTED`、`VIEW_LIMIT_EXCEEDED`、`CONTRIBUTION_NOT_FOUND` |

错误以 `PluginFailure(code, message)` 表示。错误消息可面向开发者定位，但不得拼接凭据、响应原文或个人字段值；面向用户的文案由宿主按 code 映射。失败码重命名需要兼容别名与迁移说明。

## 5. 与编译期内核的关系

现有 `GridPlugin`/`gridModule`/`gridFeature` 继续承载随主包发布的 Dart Widget 与业务服务；它们的开关、槽位和事件在 P2 演进。外部声明式插件不使用 `PluginInstaller`，不得注入闭包或 Widget。市场核心（P5）把已校验的外部包贡献映射为宿主槽位与命令；内置插件与市场插件同名 id 冲突时拦截装载，不静默覆盖。

## 6. 验收入口

`test/external_runtime_probe_test.dart` 覆盖正例、失败码、权限边界、输入脱敏与声明式渲染。修改本文或运行时须同步更新测试与[验收记录](../acceptance/P1-probes.md)；真实持久化、依赖求解与签名验证在后续阶段补齐。
