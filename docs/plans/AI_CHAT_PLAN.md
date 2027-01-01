# AI 助手对话页计划（DeepSeek 风格 + DeepSeek 官方 API）

> 制定日期：2026-12-24。依据用户 2026-12-24 指令：AI Agent 是新框架的核心新功能；AI 页对照标准 chatbot 页面设计，参考 DeepSeek 官方 App / 网页版；尝试接入 DeepSeek 官方账号登录。
> 与 [v5.1.1 强制对齐计划](SWUST_V511_PARITY_PLAN.md) 分开：AI 助手不纳入 5.1.1 对齐范围，旧本地模型 AI 不恢复。

## 1. 目标

- **对话页 UI**：对照 DeepSeek 官方 App / 网页版的聊天体验——品牌徽标与问候、建议问题卡片、气泡消息（用户右侧、助手左侧）、底部圆角输入栏与发送/停止按钮、深度思考开关、模型切换、新对话、复制、停止生成、多轮上下文。
- **DeepSeek 官方 API**：OpenAI 兼容接口 `https://api.deepseek.com/chat/completions`；模型 `deepseek-flash`（DeepSeek V4.1 Flash）与 `deepseek-v4-pro`；Bearer API Key；支持 `thinking: {type: enabled}` 与 `reasoning_effort`。
- **凭据**：格子 AI 密钥。API Key 只保存在本机安全存储（`DeviceAgentKeyVault`），不写日志、不进上下文、不传第三方。

## 2. DeepSeek 官方文档结论（2026-12-24 核对）

- 《首次调用 API》（https://api-docs.deepseek.com/zh-cn/）：`base_url (OpenAI) = https://api.deepseek.com`，`base_url (Anthropic) = https://api.deepseek.com/anthropic`，`api_key` 在 https://platform.deepseek.com/api_keys 申请；模型 `deepseek-flash`（已升级为 DeepSeek-V4.1-Flash-1017）与 `deepseek-v4-pro`；支持 `stream: true`，示例带 `thinking: {type: enabled}` 与 `reasoning_effort: high`。
- 《DeepSeek API》认证（https://api-docs.deepseek.com/zh-cn/api/deepseek-api）：HTTP Bearer Auth，使用前创建 API Key。
- 在 api-docs.deepseek.com 范围内未检索到面向第三方应用的账号登录 / OAuth 接口；官方账号登录只在 platform.deepseek.com 网页完成。
- 结论：无法以「DeepSeek 官方账号登录」作为第三方登录方式。应用采用官方文档的 API Key 路径：打开开放平台 → 用户自行登录并创建 API Key → 粘贴到应用内保存。不索取账号密码、不抓取 Cookie、不模拟登录。
- 《构建 Chatbot / 联网工具》（https://api-docs.deepseek.com/zh-cn/guides/web_tools）：`deepseek_web_search` 与 `deepseek_read_url` 是服务端托管工具，客户端只声明 `{"type": "..."}`，搜索、抓取与思考过程由服务端执行；要求使用 `deepseek-flash`。Chat Completions 流式在最终 delta 返回 `annotations` / `server_tool_calls`。无服务端工具执行的校园动作继续走客户端宿主工具循环。
- 《模型能力 / 图像理解》（https://api-docs.deepseek.com/zh-cn/guides/vision）：`deepseek-flash` 支持 JPEG/PNG/GIF/WebP 与 OpenAI 兼容 `image_url` Base64 data URL；应用侧采用更保守的单图 8 MiB 上限，避免移动端一次性构造过大请求。
- 《兼容协议 / 使用 Anthropic API》（https://api-docs.deepseek.com/zh-cn/guides/anthropic_api）：`base_url = https://api.deepseek.com/anthropic`，Anthropic SDK 在该 base URL 后请求 `/v1/messages`，因此完整端点为 `https://api.deepseek.com/anthropic/v1/messages`；`x-api-key`/Bearer 均可，支持 `thinking: {type: enabled}`、图片块与工具结果；`claude-*` 模型名存在服务端映射，应用直接填写 `deepseek-flash` / `deepseek-v4-pro` 更清晰。

## 3. 当前基础与本轮新增

已有：`AgentLoop`（步数/预算/取消/超时）、`HostSecurityPipeline`（H0–H5）、OpenAI/Anthropic 适配器、`ProviderAgentClient`、`IoAgentHttpTransport`（仅 HTTPS、限时限长）、`DeviceAgentKeyVault`、`AgentWorkbenchPage`（高级设置与工具工作台）。

本轮（C1）新增：

- `AgentProvider.deepseek`；`OpenAiChatAdapter` 支持 `provider`、`thinking`、`reasoningEffort`（仅对 DeepSeek 请求体生效）。
- `AgentLoop.run` 新增 `history` 参数，支持多轮对话上下文。
- `HostPromptPresets` 新增 `general_chat` 预设。
- `lib/ui/ai_chat_page.dart`：DeepSeek 风格对话页（欢迎态、建议问题、气泡消息、输入栏、发送/停止、深度思考开关、模型选择、新对话、复制、密钥配置 sheet）。
- AI 页签改由 `AiChatPage` 提供；原 `AgentWorkbenchPage` 保留并从对话页「模型与工具设置」进入。
- 单测：`test/deepseek_chat_test.dart`（适配器参数、历史消息、两轮对话、密钥配置）。

## 4. 阶段

### C1 DeepSeek 风格对话页 + 官方 API 基础 — 已完成（2026-12-24）

- [x] 欢迎态、建议问题、气泡消息、圆角输入栏、发送/停止、复制、新对话、模型选择、深度思考开关。
- [x] DeepSeek 官方 API 适配（endpoint、Bearer、模型、`thinking` / `reasoning_effort`）。
- [x] 格子 AI 密钥配置 sheet：说明无官方第三方登录/OAuth、打开开放平台、保存到本机安全存储。
- [x] 多轮上下文（`AgentLoop` history）与 `general_chat` 系统提示词预设。
- [x] 单测 4 条通过；模拟器验收见 `docs/acceptance/ai-chat-slice1.md`。

### C2 流式输出与停止 — 已完成代码与离线验收（2026-12-24）

- [x] SSE 解析（`data:` 行、`[DONE]`、增量 `delta.content` / `reasoning_content`、usage）；非法 JSON 与 HTTP 错误分类。
- [x] `IoAgentHttpTransport.stream`（仅 HTTPS、无重定向、大小/时延上限、取消即 abort）；`ProviderAgentClient.stream` 复用鉴权与脱敏；`AgentLoop` 流式增量与 `StreamIterator` 取消竞争。
- [x] 对话页实时渲染正文增量；停止按钮即时复位并保留已生成正文（空内容显示「已停止生成。」）。
- [ ] 真实 DeepSeek API 往返（需用户 API Key，仅本机手工冒烟，归 C7）。

### C3 深度思考展示 — 已完成代码与离线验收（2026-12-24）

- [x] `AgentModelResponse`/`AgentAssistantMessage`/`AgentRunResult` 携带 reasoning；流式与非流式均解析 `reasoning_content`。
- [x] 对话页折叠展示思考区：生成中显示「正在深度思考…」并自动展开，正文到达后收起为「已深度思考」，可点击展开/收起；正文与思考分离，复制仅复制正文。
- [x] 思考开关仍通过 `thinking` / `reasoning_effort` 下发；增量正文经 H5 `checkOutput`，reasoning 经脱敏。
- [x] 单测 6 条（`test/deepseek_streaming_test.dart`）与模拟器回归见 [ai-chat-c2-c3.md](../../docs/acceptance/ai-chat-c2-c3.md)。

### C4 会话与历史 — 已完成代码与合成数据设备验收（2026-12-24）

- [x] 左侧 `Drawer` 历史对话：会话列表（标题、消息数、选中态、空态）、`新对话`、点击切换。
- [x] 会话重命名（弹窗、40 字上限、保留用户标题不被后续发送覆盖）与删除（当前会话删除后回到空态）。
- [x] 首次发送自动创建会话，按首条用户消息自动生成标题；发送完成保存正文与 `reasoning`。
- [x] 本地 JSON 持久化：应用支持目录 `gridnova_campus/agent_chats/chats.json`，格式 `gridnova.agent-chat-history` / `formatVersion: 1`；最多 100 会话、每会话 400 消息、约 200000 字节；`.tmp` 后 rename；损坏/非本格式返回空列表；不保存 API Key。
- [x] 启动时按 `updatedAt` 倒序加载并自动打开最近会话；多轮上下文从历史恢复。
- [x] 修复发送期间切换会话的写回竞态：仅当会话仍为当前会话时写回，旧会话在取消后单独保存。
- [x] 新增 `test/deepseek_history_test.dart` 6 条（文件保存/重开、无 Key、损坏文件、配额、UI 列表/切换/重命名/删除、重启恢复、生成期间切换竞态）。
- [x] 模拟器合成数据验收：注入 `chats.json` 后冷启动，AI 页自动恢复最近会话「合成验收：绩点说明」并显示思考折叠/正文；历史抽屉列出两个会话与「2 条消息」；修复标题栏 1px 溢出后复验无 `RenderFlex`/`FATAL` 日志。见 [ai-chat-c4-history.md](../acceptance/ai-chat-c4-history.md)。

### C5 工具与多模态 — 已完成代码与合成/模拟器离线验收（2026-12-24）

- [x] 校园工具开关：默认关闭；打开后经 `AgentCampusToolCatalog` 复用 `CampusAgentActionBridge`，只暴露当前已启用插件声明且有宿主执行器的动作，以及无额外权限的 v2 `ai.tool` 只读 flow；写动作仍逐次显示宿主确认框，H3/H4/H5 拦截保持生效。
- [x] 工具偏好持久化：`gridnova_campus/agent_chats/preferences.json`（`gridnova.agent-chat-preferences` v1），保存 `webSearch`、`campusTools`；原子替换、损坏回安全默认值、不含凭据。
- [x] 流式工具调用：OpenAI 兼容 SSE 聚合 `delta.tool_calls` 分片；有校园工具时仍走流式，`reasoning_content` 在多轮工具历史中回传；工具结果摘要显示在回答下方。
- [x] DeepSeek 官方联网工具：按 2026-12-24 官方文档声明服务端工具 `deepseek_web_search`、`deepseek_read_url`（仅 `deepseek-flash`）；搜索/抓取由服务端执行，客户端不执行工具；解析流式 `annotations` 与 `server_tool_calls`，回答下方显示「参考来源」。
- [x] 图片理解：按 DeepSeek 官方文档为 `deepseek-flash` 提供单图输入（JPEG/PNG/GIF/WebP，按文件实际内容判定，应用限制 8 MiB）；OpenAI 兼容 `image_url` data URL；应用私有文件存储 `gridnova_campus/agent_chats/images/`，历史仅保存元数据并跨重启恢复缩略图；`deepseek-v4-pro` 下禁用并提示。
- [x] UI：底部增加「深度思考 / 联网搜索 / 校园工具」胶囊开关、图片按钮、待发送缩略图、移除操作；修复输入栏被应用浮动底栏遮挡，嵌入主壳时预留底栏与手势区。
- [x] 新增 `test/deepseek_tools_test.dart` 12 条；`flutter analyze --no-pub` 无问题，全量 `flutter test --no-pub` **687/687** 通过；模拟器验收见 [ai-chat-c5-tools.md](../acceptance/ai-chat-c5-tools.md)。
- [ ] 真实 DeepSeek API 联网搜索、图片理解与校园工具往返归 C7 用户本机手工冒烟；自动化只用合成 SSE、测试工具和合成图片。

### C6 多提供商兼容与设置 — 已完成代码与离线/模拟器验收（2026-12-24）

- [x] `AgentProviderSettings`：按 OpenAI / Anthropic / DeepSeek 分别保存协议（`OpenAiChat` / `AnthropicMessages`）、模型名、完整端点 URL 与 DeepSeek 深度思考开关；文件 `gridnova_campus/agent_chats/providers.json`（`gridnova.agent-provider-settings` v1），原子替换、损坏/非法项回默认、不保存 API Key。
- [x] 端点校验：要求 HTTPS、非空 host、禁止内嵌 `user:pass` 与 fragment；只保存公开配置，API Key 继续按提供商写入 `AgentKeyVault`。
- [x] 原生工作台：提供商切换自动加载该提供商已保存配置并保存上一个有效配置；可编辑协议、模型名、完整端点，提供「保存模型与接口」「恢复当前提供商默认」；DeepSeek 显示「使用 DeepSeek Anthropic 兼容端点」快捷设置与「DeepSeek 深度思考」开关。
- [x] 多协议客户端：OpenAI Chat 使用可选 `baseUrl` 的 `OpenAiChatAdapter`；Anthropic Messages 使用可配置 `provider` / `baseUrl` / `deepSeekThinking` 的 `AnthropicMessagesAdapter`，DeepSeek 兼容端点发送 `x-api-key`、`anthropic-version`、`thinking`，支持 Anthropic `image` Base64 块并解析 `thinking` 响应块。
- [x] Anthropic 兼容评估结论：DeepSeek 官方端点可用于非流式格子 AI 工作台与工具轮；当前 `AnthropicMessagesAdapter` 未实现 Anthropic SSE 流式与 DeepSeek 服务端联网工具块回传，保留为后续能力，不宣称完整等价。
- [x] 新增 `test/agent_provider_settings_test.dart` 4 条；工作台原有测试注入内存设置仓库；`flutter analyze --no-pub` 无问题，全量 `flutter test --no-pub` **691/691** 通过；模拟器实际保存并跨重启读取 DeepSeek Anthropic 端点，见 [ai-chat-c6-providers.md](../acceptance/ai-chat-c6-providers.md)。
- [ ] 真实 OpenAI/Anthropic/DeepSeek 往返、自定义网关兼容性与 C5 真实联网/图片/工具请求归 C7 用户本机手工冒烟。

### C7 验收 — 未开始

- Android 模拟器截图：欢迎态、对话气泡、密钥 sheet、深度思考、停止生成。
- 鸿蒙三折叠（`hdc` 设备在线时）；回归测试与 CI。

## 5. 边界

- API Key 只进安全存储；错误文本经 `redactProviderError` 脱敏；不进入日志、文档、提交或提示词。
- 不索取 DeepSeek 账号密码或 Cookie；官方未提供 OAuth 时不做模拟登录。
- 用户输入与模型输出走宿主安全管线（H0–H5），命中即失败关闭。
- 模型名称与参数随官方文档变化，更新前先核对 https://api-docs.deepseek.com/zh-cn/ 。
- 联网搜索与图片理解只对官方文档明确支持的 `deepseek-flash` 启用；切换到 `deepseek-v4-pro` 时不声明相应能力。

## 6. 状态表

| 阶段 | 状态 | 证据 |
| --- | --- | --- |
| C1 对话页 + DeepSeek API 基础 | 已完成（2026-12-24） | `test/deepseek_chat_test.dart`、`docs/acceptance/ai-chat-slice1.md` |
| C2 流式输出与停止 | 已完成代码与离线验收（2026-12-24）；真实 API 往返待 C7 手工冒烟 | `test/deepseek_streaming_test.dart`、[ai-chat-c2-c3.md](../acceptance/ai-chat-c2-c3.md) |
| C3 深度思考展示 | 已完成（2026-12-24） | `test/deepseek_streaming_test.dart`、[ai-chat-c2-c3.md](../acceptance/ai-chat-c2-c3.md) |
| C4 会话与历史 | 已完成代码与合成数据设备验收（2026-12-24） | `test/deepseek_history_test.dart`（6 条）、[ai-chat-c4-history.md](../acceptance/ai-chat-c4-history.md) |
| C5 工具与多模态 | 已完成代码与合成/模拟器离线验收（2026-12-24）；真实 API 往返待 C7 | `test/deepseek_tools_test.dart`（12 条）、[ai-chat-c5-tools.md](../acceptance/ai-chat-c5-tools.md) |
| C6 多提供商兼容 | 已完成代码与离线/模拟器验收（2026-12-24）；真实提供商往返待 C7 | `test/agent_provider_settings_test.dart`（4 条）、[ai-chat-c6-providers.md](../acceptance/ai-chat-c6-providers.md) |
| C7 验收 | 未开始 | |
