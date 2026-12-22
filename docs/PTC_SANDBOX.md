# PTC 风格受限程序与沙箱（P9 基础检查点）

- 状态：P9 进行中。已实现受限 JSON 指令程序解析与宿主沙箱；真实浏览器工具、模型生成程序、合成校务端到端设计流水线与提案 UI 尚未接入。核心库 `lib/plugins/agent/ptc_sandbox.dart`，测试 `test/ptc_sandbox_test.dart`（5 条）。
- 目标依据：[P9 总计划](plans/README.md)、[Agent 运行时](AGENT_RUNTIME.md)、[Agent 安全](AGENT_SECURITY.md)、[威胁模型](security/threat-model.md) TM-09。

## 1. 程序模型

模型/插件生成的不是 Dart/JS/Python，而是严格版本化的 JSON 程序（`format:"gridnova.ptc.program"`, `version:1`），大小不超过 64 KiB、嵌套不超过 8 层、总指令不超过 512、至少一个顶层 `return` 且只能位于最后。

| 指令 | 字段 | 语义 |
| --- | --- | --- |
| `let` | `name,value` | 评估表达式后深拷贝深 JSON 值到局部变量 |
| `push` | `name,value` | 向已初始化为数组的变量追加值（用于循环收集） |
| `call` | `tool,arguments,saveAs` | 仅调用宿主注册的 `ReadOnlyAgentTool`；arguments 须对象，结果保存到变量 |
| `if` | `condition,then[,else]` | 条件必须为布尔值；分支内禁止 `return` |
| `foreach` | `items,item[,index,maxIterations],steps` | 遍历数组，支持局部 item/index 变量并在结束后恢复作用域 |
| `return` | `value` | 仅顶层最后一条；返回值必须为有限 JSON 值 |

表达式只允许字面量与保留操作符对象：`{"$var":"name"}`、`{"$get":"var.a.0.b"}`、`$eq/$in`、`$not`、`$and/$or`、`$len`、`$literal`（原样 JSON 数据，内部保留键不参与求值）与嵌套对象/数组。未知指令、未知操作符、未注册变量/路径、非列表遍历、非布尔条件、非 JSON 值均以固定错误码失败。

## 2. 沙箱边界

- 解释器只依赖 `dart:async`、`dart:convert`、`dart:math`、只读工具/安全脱敏接口，不导入 `dart:io`；没有 eval、动态 import、文件、Shell、进程、网络或安装能力。工具必须调用方通过 `AgentToolRegistry` 显式注入，且类型只接受只读接口。
- `PtcBudget`：默认最多 512 条实际执行指令、24 次工具调用、200 次循环迭代、单值 256 KiB、45 秒总超时；达到预算返回 instructionLimit/toolLimit/iterationLimit/timeout，`value` 为空，不泄露部分结果。
- 工具调用等待期间可取消（`AgentCancellation`）；工具超时、取消、未知工具、执行异常返回 cancelled/timeout/failed 与安全错误码。普通工具异常不把堆栈回传。
- `PtcSandbox` 支持可选 `SecretRedactor` 与可选 `HostSecurityPipeline`：传入安全管线时，工具调用前执行 H3 `authorizeTool`（含参数大小上限），工具结果用宿主 redactor 递归脱敏、按大小限长后，再经同一宿主分类器检查；违规结果使整次执行失败、不写入变量、不执行后续指令。trace 只记录指令名、变量名、工具名，不记录参数、结果正文或模型上下文。直接实例化沙箱仍可选配安全管线；`PluginDesignWorkflow` 已强制传入，其他生产入口也必须如此。
- 返回 `PtcRunResult(status,value,toolCalls,instructions,iterations,errorCode,trace)`；程序无从写文件、签名、安装或调用宿主私有方法。

## 3. 验证

`flutter test --no-pub test/ptc_sandbox_test.dart --reporter expanded --timeout 30s`：**6/6 通过**；`flutter analyze --no-pub lib/plugins/agent test/ptc_sandbox_test.dart` 无问题。

覆盖：变量/只读工具/foreach/if/push/路径与集合表达式组合成合成课程摘要；未知格式/版本/指令/表达式/缺 return/嵌套 return/大小上限拦截；运行时未知工具与工具异常失败隔离；指令数/工具数/循环数/超时/取消预算；工具结果脱敏与超值限制；安全管线存在时违规工具结果被 H5 拦截、toolCalls 停在 1 且 trace 为空；源码不导入文件/进程 API。

## 4. 尚未完成

- 模型根据 H1 固定提示词生成 PTC 程序并校验重试的闭环；提案 schema、预览、用户确认、宿主草稿（Agent 无文件写出）。
- P8 真实浏览器只读工具与 P7 安全管线强制装配；SSRF/域范围/流式输出等 P7 未完成项。
- 以合成校务系统做「登录/用户验证码→课表/成绩取数→PTC 解析→插件提案」端到端夹具与真实提供商手工冒烟。
- 目前不可作为用户可用 Agent 功能或自动安装插件。

### P8/P9 合成集成证据（2026-12-22 增补）

- test/ptc_browser_workflow_test.dart 1 条：脚本模型只输出一个受限 JSON PTC 程序；PluginDesignWorkflow 固定安全预设生成后，沙箱通过 BrowserReadOnlyTools.registry(CdpBrowserReadSession(CdpClient)) 调用 browser.snapshot 与 browser.readTable，实际经本地合成 WebSocket CDP 服务返回页面快照/表格，再返回提案由宿主校验进入 awaitingConfirmation。
- 断言仅产生 2 次固定只读 Runtime.evaluate 表达式、selector 以 JSON 编码；toolCalls=2、提案 org.demo.timetable、脚本模型仅调用1次。该测试不复用旧 fixture.browser.snapshot 测试替身工具，覆盖受控 CDP 只读会话适配与 P7 强注入/ P9 沙箱/提案校验的组合；仍未用真实 ArkWeb、真实账号或真实模型。
