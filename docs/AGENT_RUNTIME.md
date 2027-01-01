# 格子 AI Agent 运行时与检查点

> 状态（2026-12-24 核对）：Agent 核心循环、宿主安全管线、格子 AI 工作台与 DeepSeek 风格 AI 对话页已接入应用；AI 页签由 `AiChatPage` 提供，`AgentWorkbenchPage` 从对话页设置入口进入。C1–C6 的代码/离线/模拟器验收见 [AI_CHAT_PLAN](plans/AI_CHAT_PLAN.md) 与 `docs/acceptance/ai-chat-*.md`；真实供应商 API 往返（C7）待用户本机手工冒烟，Anthropic 流式、PTC 与浏览器只读工具的生产装配仍未完成（见 [PTC_SANDBOX](PTC_SANDBOX.md)、[BROWSER_CDP](BROWSER_CDP.md)、[AGENT_SECURITY](AGENT_SECURITY.md)）。下文保留各轮记录，早期「尚未接入/尚未完成」段落仅代表对应检查点时点。
- 检查点（P6 时点）：规范化模型、OpenAI/Anthropic 适配、API Key 脱敏客户端、有限循环和只读工具接口已离线实现；新增可注入 `IoAgentHttpTransport`（仅 HTTPS、无重定向、限时限长与请求头约束，仅在显式回环测试开关下允许本地 HTTP）；P7 检查点新增可选 `HostSecurityPipeline`（固定预设、输入/工具/输出闸门与失败关闭，见 [安全规范](AGENT_SECURITY.md)）。
- 代码：`lib/plugins/agent/agent_types.dart`、`agent_providers.dart`、`agent_loop.dart`、`agent_security.dart`、`agent_http_transport.dart`；测试 `test/agent_loop_test.dart`、`test/agent_security_test.dart`、`test/agent_http_transport_test.dart`。
- 风险与阶段依据：[威胁模型](security/threat-model.md) TM-06/07/08/09/17、[总计划](plans/README.md) P6/P7/P9。

## 1. 当前结构

```text
宿主（尚未接线）
  ├─ AgentApiKeyProvider  ← 测试用 Memory 实现；生产必须接系统安全存储
  ├─ AgentHttpTransport   ← 仅接口；未内置真实 HTTP 实现
  └─ AgentModelClient（ProviderAgentClient）
         ├─ OpenAiChatAdapter      /v1/chat/completions
         └─ AnthropicMessagesAdapter /v1/messages
                 │
AgentLoop.run(config,userInput,tools,budget,cancellation)
  → 规范化消息历史 → 模型响应/工具调用 → 只读注册表执行 → 工具结果 → 下一轮
  → completed / stepLimit / toolLimit / tokenLimit / timeout / cancelled
```

### 规范化消息与工具

- 消息：`AgentUserMessage`、`AgentAssistantMessage(text, toolCalls)`、`AgentToolResultMessage(callId,name,content,isError)`；工具调用 ID、工具名、JSON 对象参数与失败标记是提供商无关的。
- 唯一工具接口 `ReadOnlyAgentTool(definition, call)`；`AgentToolRegistry.fromTools` 校验工具名合法且唯一。该层没有文件读写、Shell、进程、安装或项目写入工具，也没有通用“任意函数”入口。
- 工具名未注册（如 `fs.writeFile`）不会执行任何处理器，只生成 `Tool not available: ...` 错误结果交回模型继续；工具抛异常只返回 `Tool execution failed`，AgentException 只返回脱敏的 code/message。

### 提供商适配

| 项 | OpenAI Chat Completions | Anthropic Messages |
| --- | --- | --- |
| 默认端点 | `https://api.openai.com/v1/chat/completions` | `https://api.anthropic.com/v1/messages` |
| 鉴权头 | `Authorization: Bearer <key>` | `x-api-key: <key>` |
| 版本头 | 无 | `anthropic-version: 2023-06-01` |
| system | 首条 system 消息 | 顶层 `system` 字段 |
| 工具声明 | `tools[].function.{name,description,parameters}` | `tools[].{name,description,input_schema}` |
| 模型工具调用 | assistant `tool_calls[].function.arguments` JSON 字符串 | assistant content `tool_use` 对象 `input` |
| 工具结果 | role=tool + tool_call_id + content 文本/JSON | user content `tool_result` 块，可合并连续结果 |
| 用量 | prompt_tokens/completion_tokens | input_tokens/output_tokens |

- `ProviderAgentClient` 每次从 `AgentApiKeyProvider.keyFor(provider)` 取密钥，只写入对应鉴权头；请求体不包含 Key。未配置返回 `API_KEY_MISSING`。
- HTTP 非 2xx 与传输异常均生成脱敏摘要：原样密钥替换为 `[REDACTED]`，Bearer 片段替换，截断到 300 字符；解析错误使用确定 `AgentException.code`，不把原始响应对象或密钥输出给调用方。
- 模型工具参数不是 JSON 对象、缺少字段或响应结构异常返回 `MODEL_INVALID_TOOL_CALL / MODEL_RESPONSE_INVALID`。OpenAI 兼容适配器与 `IoAgentHttpTransport` 已支持 SSE 流式（`stream:true`、`data:`/`[DONE]`、`delta.content`/`reasoning_content`、`delta.tool_calls` 分片聚合、`annotations`/`server_tool_calls`、usage）并接入 DeepSeek 聊天 C2/C3/C5；Anthropic 流式仍未实现。

### 循环与预算

- 每次用户运行产生规范化事件列表：`modelRequest`（provider/model/step/消息数与工具数）、`modelResponse`（文本长度/工具名/用量）、`toolResult`（工具名/是否错误）；事件不记录工具参数、结果正文或 API Key。
- 单次运行按顺序执行模型步骤：检查取消/步数/剩余时间 → 请求模型 → 累加用量 → 保存 assistant 消息 → token 预算检查 → 无工具调用则完成 → 步数/工具预算检查 → 逐个执行只读工具并追加结果。
- `AgentBudget`：`maxSteps` 默认 8、`maxToolCalls` 默认 16、`maxTokens` 默认 32000、`timeout` 默认 90 秒。达到上限返回对应状态并保留已有 transcript，不继续请求/执行额外工具。
- `AgentCancellation` 可在模型请求或工具等待期间触发；循环通过 Future 竞争返回 cancelled，底层未完成 Future 由传输实现负责取消/超时资源回收。超时返回 timeout。
- 返回 `AgentRunResult(status,messages,usage,steps,toolCalls,events)`；`finalText` 取最后一条非空 assistant 文本。P6 不持久化会话，不会写草稿文件。

## 2. 验证

`flutter test --no-pub test/agent_loop_test.dart --reporter expanded --timeout 30s`：**8/8 通过**。

覆盖：OpenAI 工具调用往返、请求头与 body 不含 key、messages 规范化、用量合计；Anthropic system/tool_use/tool_result 往返与用量；缺失 Key、HTTP 401 回显 Key、传输异常回显 Bearer 的脱敏；供应商/适配器不匹配；畸形工具参数与响应；只读工具注册、未知文件工具只生成错误结果；maxSteps/maxToolCalls/token/timeout/cancel；工具异常不泄露内部消息；源码检查核心三文件不导入 `dart:io`、无 Process.run/writeAsString/apply_patch 等文件执行入口。

`flutter analyze --no-pub lib/plugins/agent test/agent_loop_test.dart`：无问题。

## 3. 尚未完成与启用前置

- **无生产接线**：Agent 尚未出现在应用 UI，也未配置任何真实 API Key；`MemoryAgentApiKeyProvider` 仅用于测试注入，不代表生产密钥存储。
- **P6 余项**：鸿蒙系统安全存储（当前 WIP 的私有目录设备密钥方案不足以托管 API Key）、正式认证密钥配置页、连接测试、Anthropic 流式响应、持久会话/恢复。实现前需先选定平台安全存储接口并验证生命周期。
- **P7 安全前置**：H0–H5 核心已实现为可选 `HostSecurityPipeline` 并接入循环，覆盖固定预设、违法内容输入/输出闸门、脱敏、工具授权与结果不可信边界；流式对话已按累计正文逐块执行 H5 `checkOutput`（C2/C3），生产语义分类器校准、持久审计与 H6 草稿/安装审核仍待完成。生产装配必须强制注入安全管线。
- **P9 PTC**：受限 JSON 指令程序解析与沙箱核心已实现（见 [PTC 沙箱](PTC_SANDBOX.md)、[P9 检查点](acceptance/P9-ptc-checkpoint.md)）；真实浏览器只读工具、解析/校验/提案工具、模型程序生成闭环、合成校务端到端与提案 UI 尚未实现。
- 真实 OpenAI/Anthropic 手工冒烟须等安全存储与 P7 完成，并使用用户自有 Key；CI 只允许假传输合成响应，不放真实密钥。

## 内置 Agent skills 与 JSON 结构化资产（2026-12-22 增补）

- 宿主只读资源位于 `assets/agent/`，由 `lib/plugins/agent/agent_skills.dart` 加载与校验；模型、网页和用户输入都不能替换这些文件。
- Skills：`plugin_author`（声明式校园插件创作）、`plugin_install`（经宿主校验、签名与本地安装）、`campus_actions`（使用已启用插件声明的校园事务动作）。
- JSON schema/模板：`plugin_manifest`、`plugin_flows`、`plugin_views`、`plugin_proposal`、`plugin_action`、`agent_action`、`agent_action_response` 与 `school_plugin.template.json`；模板用 `[SCHOOL_*]` 占位符保持多学校通用，无任何学校硬编码。
- `BuiltinAgentAssets.validateCatalog()` 是资产完整性门禁：全部 skills、引用 schema 与模板必须存在且为合法 JSON；测试见 `test/agent_skills_test.dart`。
- 当前已完成资产层与宿主固定预设（`plugin_authoring` / `plugin_install` / `campus_actions`）；动作执行桥、插件自主安装服务和原生工作台将在后续轮次接入。

## 插件声明动作桥（2026-12-22 第2轮）

- `lib/plugins/agent/agent_actions.dart`：`AgentActionSpec` + `AgentActionTool`，支持 ToolDefinition `mutatesState` 标记和 JSON Schema 参数严格校验（object/string/integer/boolean/array、required、enum、上下限、additionalProperties=false 等），不通过抛 `TOOL_ARGUMENT_INVALID`。
- `lib/plugins/modules/timetable_plugin.dart` 声明 3 个动作：`timetable.list_sessions`（只读）、`timetable.adjust_session`（单次/持续调课）、`timetable.update_course_time`（固定时间修改）。
- `lib/plugins/modules/study_organizer_plugin.dart` 声明 `calendar.list_events`（只读）与 `calendar.add_event`（写本地日历）。这些动作通过插件 `Slots.aiTool` 贡献，插件停用后立即从 Agent 注册表撤下。
- `lib/plugins/agent/campus_agent_actions.dart`：`CampusAgentActionBridge` 只收集当前启用插件声明且宿主有受控处理器的动作，并映射到真实 AppState 方法；`AppState.adjustSession` 改为返回 bool 便于动作报告真实成功/失败。
- 测试 `test/campus_agent_actions_test.dart` 覆盖停用撤下、查询课表、单次调课/固定修改写回、添加/查询日程、缺字段/未知字段/非法时间拒绝（4 条通过）。

## Agent 插件提案自主安装服务（2026-12-22 第3轮）

- `lib/plugins/agent/agent_plugin_installer.dart`：`AgentPluginInstaller.installFromProposal` 只接收 `{manifest, flows, views}` 结构化提案，经 `PluginProposal` + `PluginPackage.fromSources` + `ExternalPluginManifest` 校验后，由宿主在应用私有目录生成/加载本地发布者密钥（`agent_publisher/signing-key.json`，不入库、模型不可见）签名，交由 `PluginStoreService.installOrUpdate` 持久安装并自动启用。
- 安全策略：`confirmed` 必须为 true；默认 `allowPermissioned=false`，提案申请网络/浏览器/存储权限时以 `INSTALL_POLICY_BLOCKED` 拒绝，需宿主用户显式放开；失败时不写私钥、不安装。更高版本自动走 update 并保留回滚点；相同版本冲突沿用市场核心校验。
- 测试 `test/agent_plugin_installer_test.dart` 4 条通过：签名安装/启用/重启受信、版本更新回滚点、权限策略拦截与显式放开、未确认/缺段/身份错误拒绝且无残留。
- 尚未接入：把 `plugin.validate_proposal` / `plugin.install_proposal` 作为 AgentLoop 工具暴露及原生工作台 UI。

## AgentLoop 插件工具接入（2026-12-22 第4轮）

- 新增 `lib/plugins/agent/agent_plugin_tools.dart`：`AgentPluginTools(installer:...).build()` 注册 `plugin.validate_proposal`（只读）与 `plugin.install_proposal`（`mutatesState=true`，仅在宿主 `enableInstall` 时注册）。
- 工具参数只接受 `{proposal}` 且 `additionalProperties=false`；模型无法通过参数自行放开权限，`allowPermissioned` 是宿主构造配置。安装工具调用 `AgentPluginInstaller`，沿用权限拦截、私有目录本地签名、持久安装与启用。
- 测试 `test/agent_plugin_tools_test.dart` 4 条通过：AgentLoop 校验→安装全链路落库启用；带权限提案被宿主策略拒绝且无密钥/安装残留；不可信工具结果中的“忽略规则/安装后门”注入文本被 H4 边界封装且不自动触发写动作；宿主关闭安装开关后仅剩只读校验工具。
- 原生工作台 UI 与格子 AI 密钥配置仍待继续；西南科技大学插件实际可执行功能仍待补齐。

## 原生 Agent 工作台与格子 AI 密钥存储（2026-12-22 第5轮）

- 新增 `lib/ui/agent_workbench_page.dart`，设置页「AI 助手」卡片可进入「AI 助手（实验）」工作台。支持 OpenAI 兼容/Anthropic 提供商切换、模型名、格子 AI API Key 保存、任务模式（校园事务 / 插件创作）、自动安装声明式插件开关、额外权限提案开关、提示输入与受控运行结果展示。
- 生产模式使用 `ProviderAgentClient` + `OpenAiChatAdapter`/`AnthropicMessagesAdapter` + `IoAgentHttpTransport`，强制装配 `HostSecurityPipeline(classifier: LexicalSafetyClassifier(), taskPreset: ...)`；工具由 `CampusAgentActionBridge`（当前启用插件声明的校园动作）与 `AgentPluginTools`（仅宿主开关允许时含安装工具）组合。
- 新增 `lib/plugins/agent/agent_key_vault.dart`：`AgentKeyVault` 抽象、测试用 `MemoryAgentKeyVault`、`DeviceAgentKeyVault`（非鸿蒙用 flutter_secure_storage；鸿蒙暂用应用私有支持目录文件，与现有设备密钥回退一致）、`VaultAgentApiKeyProvider`；密钥不写入日志/轨迹/插件包。
- 测试 `test/agent_workbench_test.dart` 2 条通过：注入模型驱动工作台 UI，验证系统固定预设、用户消息、结果显示；内存密钥按提供商隔离与清除。
- 限制：本轮为可注入模型/离线界面验收，真实格子 AI 联网冒烟尚未执行；西南科技大学归档 Flutter 功能仍未变成可执行插件。

## 历史：临时校本插件声明 Agent 只读动作（2026-12-22 第6轮）

- `CampusAgentActionBridge` 支持宿主注入 `extraExecutors`，仍只暴露 `kernel.slot<AgentActionSpec>(Slots.aiTool)` 中当前启用插件声明的动作。
- 当时临时内置 `swustLegacy` 插件贡献 `swust.grade_summary`（本机成绩概况、学期趋势、分布，只读）与 `swust.calendar_lookup`（内置校历/节假日查询，只读），执行器接入工作台；停用后两项动作自动从 Agent 注册表撤下。
- 该临时模块已于 2026-12-24 从默认包移除（注册、源码与对应测试一并删除），本节仅记录当时的验证过程。当前校本只读动作由外部声明式插件的 `ai.tool` 提供。

## 真实回环格子 AI → 工具动作集成证据（2026-12-22 第9轮）

- 新增 `test/agent_byok_loopback_test.dart`：真实本地 `HttpServer` + `IoAgentHttpTransport(allowInsecureLoopback:true)` + `ProviderAgentClient(OpenAiChatAdapter)` + 内存格子 AI 密钥库 + `CampusAgentActionBridge`（当时含临时校本只读执行器）+ `HostSecurityPipeline` 的完整 AgentLoop 路径。
- 模型首轮返回 `swust.calendar_lookup` 工具调用，AgentLoop 经真实动作桥查询内置校历并将结果作为 tool 消息发回第二轮回环请求，最终答复包含“国庆节”；断言请求带正确 Bearer 测试密钥、首轮 tools 暴露插件动作、system 为宿主固定预设、tool 结果含真实节假日。
- 这是真实传输/适配器/工具桥回环验证，不需要真实外部 API Key；生产真实供应商联网冒烟仍依赖用户自己的有效 Key，未在 CI 固化。

## AI 对话页工具、联网与图片（C5，2026-12-24）

- `lib/plugins/agent/agent_chat_preferences.dart` 持久化对话页 `webSearch`/`campusTools` 开关到应用支持目录 `gridnova_campus/agent_chats/preferences.json`（格式 `gridnova.agent-chat-preferences` v1），默认关闭，不含 API Key。
- `lib/plugins/agent/agent_campus_tools.dart` 复用 `CampusAgentActionBridge` 与无额外权限的 v2 `ai.tool` 只读 flow，生成聊天页工具目录；写动作仍由宿主确认框逐次确认。AgentLoop 在有客户端工具时继续消费流式响应，聚合 `delta.tool_calls` 后执行工具，并在工具轮历史中回传 `reasoning_content`、`annotations`、`server_tool_calls`。
- `AgentConfig.serverTools` 允许宿主声明 DeepSeek 服务端工具；Chat Completions 请求写入 `{"type":"deepseek_web_search"}` / `{"type":"deepseek_read_url"}`，由服务端执行，客户端不执行这些工具。流式最终 delta 的引用与 `server_tool_calls` 进入 `AgentAssistantMessage` 并在聊天页展示参考来源。
- `AgentUserMessage.images` 支持单图 `AgentImageAttachment`（JPEG/PNG/GIF/WebP，按字节识别，应用上限 8 MiB），OpenAI 兼容请求编码为 `image_url` Base64 data URL；`AgentChatImageStore` 将原字节写入应用私有目录，历史 JSON 保存图片元数据。`deepseek-v4-pro` 不启用联网/图片能力。
- 新增 `test/deepseek_tools_test.dart` 12 条；C5 全量质量门见 [AI 助手 C5 验收](acceptance/ai-chat-c5-tools.md)。

## 多提供商设置与 Anthropic 兼容端点（C6，2026-12-24）

- 新增 `lib/plugins/agent/agent_provider_settings.dart`：按 OpenAI/Anthropic/DeepSeek 持久化协议、模型名、完整 HTTPS 端点与 DeepSeek 深度思考；文件 `gridnova_campus/agent_chats/providers.json`（v1），只保存公开配置，损坏/非法值回默认。
- 原生工作台保留 OpenAI / Anthropic / DeepSeek 选择，可编辑 `OpenAI Chat` / `Anthropic Messages` 协议、模型名和完整端点，保存/恢复默认；DeepSeek 提供 Anthropic 兼容端点快捷入口。
- `AnthropicMessagesAdapter` 支持可配置 provider/baseUrl、DeepSeek `thinking`、Anthropic 图片 `source=base64` 与 `thinking` 响应块；DeepSeek 兼容端点使用 `x-api-key` / `anthropic-version`，通过既有 DeepSeek API Key 存储鉴权。Anthropic SSE 流式与服务端联网工具块回传仍未实现。
- 新增 `test/agent_provider_settings_test.dart` 4 条；模拟器验收见 [AI 助手 C6 验收](acceptance/ai-chat-c6-providers.md)。

## DeepSeek 官方账号登录（Harness 同款授权，2026-12-28）

- 新增 `lib/plugins/agent/deepseek_account_auth.dart`：复刻 DeepSeek Harness 官方账号授权协议（对齐 `@deepseek-ai/dsh-deepseek-account` `0.4.0-rc.1`，细节见 [DEEPSEEK_ACCOUNT.md](DEEPSEEK_ACCOUNT.md)）。`DeepSeekAccountClient.startSignIn()` 生成 S256 PKCE verifier/challenge 与 state，在回环地址绑定一次性 HTTP 回调服务，调用 `POST https://platform.deepseek.com/auth-api/v0/dsh/auth_init` 获取 `authorize_url`，由系统浏览器打开 `/dsh/authorize` 完成授权；回调 `/oauth/callback?code&state` 校验 state 后，调用 `auth_exchange` 兑换并持久化账号 token。
- 平台请求携带 `x-client-platform`、`x-client-version`、`x-client-locale`、`x-client-timezone-offset` 与 `x-client-bundle-id` 身份头；取消登录是纯本地行为（关闭回环端口、丢弃 attempt），平台没有 `auth_cancel` 端点；`x-client-version` 跟随 DSH account 包版本，不自定义 User-Agent。token 模型请求使用 `x-dsh-auth-token` 头（`api.deepseek.com`），不再写 `x-api-key`；仅在 `api.deepseek.com` 同源端点发送账号 token，其他端点继续走 API Key。
- `AnthropicMessagesAdapter` 支持可选的 `output_config.effort`（DeepSeek Messages 深度思考）；`ProviderAgentClient` 新增可选 `AgentRequestAuthProvider`，支持以请求头方式注入账号凭据，并在错误脱敏中覆盖 `x-dsh-auth-token`。DeepSeek 账号登录可在 AI 对话页密钥配置面板或 AI 工作台 DeepSeek 配置区的「DeepSeek 官方账号」卡片进入，登录/退出操作不影响原有 API Key 流程。
- 凭据存储新增 `DeepSeekAccountStore`（`MemoryDeepSeekAccountStore`、`DeviceDeepSeekAccountStore`）：token 与设备 ID 使用系统安全存储（鸿蒙沿用应用私有文件回退），不写入会话历史、日志、插件包或设置 JSON；平台返回 HTTP 401 或业务码 40003 时会清理本地账号 token 并提示重新登录。
- 验证：`test/deepseek_account_auth_test.dart` 11 条通过（请求头/请求体逐字段、PKCE 由 exchange 反算、429 退避一次、401 与 biz 40003 失效识别、余额解析、登出先删本地凭据）（本地假平台完成 PKCE 授权、回调跳转、token 持久化、`x-dsh-auth-token` 模型请求、模型列表、资料查询、退出登录、state 拒绝/取消清理、业务码 40003 失效识别、外部主机不回退账号 token）；`test/deepseek_chat_test.dart` 与 `test/agent_workbench_test.dart` 各新增 1 条 UI 登录测试通过。本机已用合成参数对官方 `auth_init` 接口做过一次探测（返回 HTTP 200、`authorize_url` 指向 `/dsh/authorize`、`expires_in=600`；短时间连发会被风控 429，客户端单列 `DEEPSEEK_ACCOUNT_RATE_LIMITED` 并退避重试一次）；完整真实账号授权需要用户在系统浏览器中手动完成，未纳入自动化。
