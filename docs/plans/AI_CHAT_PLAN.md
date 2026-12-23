# AI 助手对话页计划（DeepSeek 风格 + DeepSeek 官方 API）

> 制定日期：2026-12-24。依据用户 2026-12-24 指令：AI Agent 是新框架的核心新功能；AI 页对照标准 chatbot 页面设计，参考 DeepSeek 官方 App / 网页版；尝试接入 DeepSeek 官方账号登录。
> 与 [v5.1.1 强制对齐计划](SWUST_V511_PARITY_PLAN.md) 分开：AI 助手不纳入 5.1.1 对齐范围，旧本地模型 AI 不恢复。

## 1. 目标

- **对话页 UI**：对照 DeepSeek 官方 App / 网页版的聊天体验——品牌徽标与问候、建议问题卡片、气泡消息（用户右侧、助手左侧）、底部圆角输入栏与发送/停止按钮、深度思考开关、模型切换、新对话、复制、停止生成、多轮上下文。
- **DeepSeek 官方 API**：OpenAI 兼容接口 `https://api.deepseek.com/chat/completions`；模型 `deepseek-flash`（DeepSeek V4.1 Flash）与 `deepseek-v4-pro`；Bearer API Key；支持 `thinking: {type: enabled}` 与 `reasoning_effort`。
- **凭据**：BYOK。API Key 只保存在本机安全存储（`DeviceAgentKeyVault`），不写日志、不进上下文、不传第三方。

## 2. DeepSeek 官方文档结论（2026-12-24 核对）

- 《首次调用 API》（https://api-docs.deepseek.com/zh-cn/）：`base_url (OpenAI) = https://api.deepseek.com`，`base_url (Anthropic) = https://api.deepseek.com/anthropic`，`api_key` 在 https://platform.deepseek.com/api_keys 申请；模型 `deepseek-flash`（已升级为 DeepSeek-V4.1-Flash-1017）与 `deepseek-v4-pro`；支持 `stream: true`，示例带 `thinking: {type: enabled}` 与 `reasoning_effort: high`。
- 《DeepSeek API》认证（https://api-docs.deepseek.com/zh-cn/api/deepseek-api）：HTTP Bearer Auth，使用前创建 API Key。
- 在 api-docs.deepseek.com 范围内未检索到面向第三方应用的账号登录 / OAuth 接口；官方账号登录只在 platform.deepseek.com 网页完成。
- 结论：无法以「DeepSeek 官方账号登录」作为第三方登录方式。应用采用官方文档的 API Key 路径：打开开放平台 → 用户自行登录并创建 API Key → 粘贴到应用内保存。不索取账号密码、不抓取 Cookie、不模拟登录。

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
- [x] BYOK 密钥配置 sheet：说明无官方第三方登录/OAuth、打开开放平台、保存到本机安全存储。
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

### C4 会话与历史 — 未开始

- 会话列表、重命名、删除、新建（DeepSeek App 左侧历史）；本地持久化、跨重启保留。

### C5 工具与多模态 — 未开始

- 校园工具开关（复用受控 Agent 工具桥）、联网搜索评估；按 DeepSeek API 实际能力决定附件/图片支持。

### C6 多提供商兼容与设置 — 未开始

- 工作台保留 OpenAI / Anthropic / DeepSeek 选择；模型名与 baseUrl 可覆写；DeepSeek Anthropic 兼容端点评估。

### C7 验收 — 未开始

- Android 模拟器截图：欢迎态、对话气泡、密钥 sheet、深度思考、停止生成。
- 鸿蒙三折叠（`hdc` 设备在线时）；回归测试与 CI。

## 5. 边界

- API Key 只进安全存储；错误文本经 `redactProviderError` 脱敏；不进入日志、文档、提交或提示词。
- 不索取 DeepSeek 账号密码或 Cookie；官方未提供 OAuth 时不做模拟登录。
- 用户输入与模型输出走宿主安全管线（H0–H5），命中即失败关闭。
- 模型名称与参数随官方文档变化，更新前先核对 https://api-docs.deepseek.com/zh-cn/ 。

## 6. 状态表

| 阶段 | 状态 | 证据 |
| --- | --- | --- |
| C1 对话页 + DeepSeek API 基础 | 已完成（2026-12-24） | `test/deepseek_chat_test.dart`、`docs/acceptance/ai-chat-slice1.md` |
| C2 流式输出与停止 | 已完成代码与离线验收（2026-12-24）；真实 API 往返待 C7 手工冒烟 | `test/deepseek_streaming_test.dart`、[ai-chat-c2-c3.md](../acceptance/ai-chat-c2-c3.md) |
| C3 深度思考展示 | 已完成（2026-12-24） | `test/deepseek_streaming_test.dart`、[ai-chat-c2-c3.md](../acceptance/ai-chat-c2-c3.md) |
| C4 会话与历史 | 未开始 | |
| C5 工具与多模态 | 未开始 | |
| C6 多提供商兼容 | 未开始 | |
| C7 验收 | 未开始 | |
