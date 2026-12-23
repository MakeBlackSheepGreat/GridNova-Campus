# AI 助手流式输出、停止与深度思考验收（C2/C3，2026-12-24）

## 环境

- 主机：`main` 当前调试包，Android 模拟器 `emulator-5554`（API 36，1080×2400），包 `cn.gridnova.campus.debug`。
- 数据：未配置真实 DeepSeek API Key，未发送真实模型请求；所有流式断言使用合成 SSE 与可注入流客户端。

## C2 流式输出与停止

- `OpenAiChatAdapter` 新增 `stream: true` 请求字段与 `parseStream`：解析 `data:` SSE、忽略空行/注释/`event:`、识别 `[DONE]`，读取 `choices[0].delta.content`、`reasoning_content`、`finish_reason` 与顶层 `usage`；非法 JSON 抛 `MODEL_RESPONSE_INVALID`。
- `IoAgentHttpTransport` 实现 `AgentStreamingHttpTransport.stream`：仅 HTTPS、不跟随重定向、请求/响应大小与时延上限、请求头白名单与 `text/event-stream`；取消时 `HttpClientRequest.abort()` 并关闭流；非 2xx 状态转 `AGENT_STREAM_HTTP_<status>`。
- `ProviderAgentClient.stream` 复用 API Key 校验与请求构建，映射为 `PROVIDER_HTTP_<status>` 并对错误中的 API Key 脱敏；`AgentLoop` 在无工具对话场景消费增量，使用 `StreamIterator` 与 `AgentCancellation` 竞争，取消立即结束循环（不等待下一次服务端分片）。
- 对话页生成中实时追加 `reply.text`；点击停止后 `_busy` 复位为发送按钮，已生成的部分正文保留；空内容停止显示「已停止生成。」。

## C3 深度思考展示

- `AgentModelResponse`、`AgentAssistantMessage`、`AgentRunResult` 增加 reasoning 字段/`finalReasoning`；非流式响应解析 `message.reasoning_content`。
- 对话页收到 reasoning delta 时自动展开思考区并显示「正在深度思考…」，正文首个 delta 到达后收起思考区并显示「已深度思考」；点击「已深度思考」可展开/收起思考内容；正文与思考分离，复制只复制正文。
- 深度思考开关仍通过现有 `thinking` / `reasoning_effort` 发送；流式与非流式路径均保留最终 reasoning（经 `HostSecurityPipeline.redact`）。
- 流式输出每个增量前对累计正文执行 H5 `checkOutput`，命中即终止并返回固定提示；输入仍走 H0 闸门。

## 自动化

- 新增 `test/deepseek_streaming_test.dart` 6 条：SSE text/reasoning 增量与 usage/[DONE]；非法 SSE JSON 与 `parseResponse.reasoning_content`；流式 HTTP 429 映射与 Key 脱敏；`AgentLoop` 流式增量/最终 reasoning/usage；`AgentLoop` 流式取消保留已生成增量；对话页流式正文、思考折叠、停止后恢复发送状态。
- `flutter analyze --no-pub` 无问题；`flutter test --no-pub` 669/669 通过（新增 6 条）。
- 模拟器回归：安装 debug APK 后打开 AI 页，欢迎态、DeepSeek Flash、新对话、模型与工具设置、4 个建议问题、未配置 API Key 提示、深度思考开关与发送按钮正常；截图 `build/emulator-smoke/ai-chat-c2-regression.png`（build 不入库）。

## 未验证 / 后续

- 真实 DeepSeek API 流式往返需要用户自己的 API Key，按凭据边界不进入自动化；C7 真机/鸿蒙验收时由用户本机手工冒烟。
- 流式 tool_calls 聚合未实现；当前对话页工具列表为空，校园工具开关归 C5。
- 会话历史持久化、重命名/删除/新建列表归 C4；多提供商流式归 C6。
