# P6 检查点：BYOK Agent 基础循环（离线）

- 日期：2026-12-22
- 状态：**P6 进行中**，仅核心库与离线单测；长期目标 active。实际日期以本机系统时区记录，不宣称真实联网验收。
- 规范与边界：[BYOK Agent 基础运行时](../AGENT_RUNTIME.md)。

## 已实现

- `lib/plugins/agent/agent_types.dart`：规范化消息/工具调用/用量、只读工具注册表、预算、取消、事件与结果、密钥与 HTTP 传输接口。
- `lib/plugins/agent/agent_providers.dart`：OpenAI Chat Completions 与 Anthropic Messages 非流式适配、系统消息/工具 schema/工具结果差异转换、用量归一化、`ProviderAgentClient` 带密钥脱敏错误摘要。
- `lib/plugins/agent/agent_loop.dart`：模型步骤、只读工具执行、顺序事件、maxSteps/maxToolCalls/maxTokens/timeout/cancel 状态机；无文件、Shell、进程或安装能力。

## 验证

- `test/agent_loop_test.dart` **8/8 通过**（详见运行时文档覆盖列表）；`flutter analyze --no-pub lib/plugins/agent test/agent_loop_test.dart` 无问题；新增文件格式化通过。
- 仅使用 fake HTTP 响应、脚本模型和合成只读工具；未调用 OpenAI/Anthropic 端点、未使用真实 API Key。
- 含 P6 的全量 Flutter 回归：**590/594 通过、4 失败**；新增 8 条 Agent 测试全部通过，失败集合仍为四条既有用例（欢迎页旧文案 3 条、通知页 Material 断言 1 条）。全量日志在本地忽略目录 `build/p6_full_test.log`。

## 未完成

应用内 BYOK 设置 UI、生产系统安全存储、流式与恢复、P7 固定提示词/安全钩子、P9 PTC 沙箱、真实供应商冒烟；因此当前不可作为可下载/已发布 Agent 功能。P3/P4 仍 active。

## 后续检查点：注入式 HTTP 传输（2026-12-22）

- 新增 `lib/plugins/agent/agent_http_transport.dart` 的 `IoAgentHttpTransport`，实现已有 `AgentHttpTransport` 接口，可供 `ProviderAgentClient` 注入。默认仅 `https://` 且拒绝凭据/片段/非法头/Host或逐跳头；`allowInsecureLoopback` 仅用于本地回环测试。关闭自动重定向（`followRedirects=false`、`maxRedirects=0`），3xx 原样返回状态与 JSON，不向跳转目标发第二次请求。
- 请求正文 UTF-8/JSON 编码并限大小；每阶段超时映射固定错误码 `AGENT_TRANSPORT_TIMEOUT`，TLS 握手为 `AGENT_TRANSPORT_TLS_ERROR`；响应流式累计超限立刻失败 `AGENT_TRANSPORT_RESPONSE_TOO_LARGE`，畸形 JSON/非对象报 `AGENT_TRANSPORT_RESPONSE_INVALID`。传输错误只返回固定消息，不带 URL、头或正文。
- `test/agent_http_transport_test.dart` **5/5 通过**：本地回环 HttpServer 经真实 `ProviderAgentClient`+`OpenAiChatAdapter` 解析响应、认证头正确且发送正文不含密钥；HTTPS/回环门禁与头注入拦截；3xx不跟随；超时、器限、畸形响应。仅使用合成 key 与回环合成服务，**没有调用真实 OpenAI/Anthropic**。
- 定向分析无问题；全量回归结果见本轮交付汇总。该传输库当前仍是可注入组件：没有 UI/安全存储、生产 App 装配或真实联网入口；P7 生产语义分类器/流式输出/审计/H6 等完成前不启用正式联网。

补充（同日）：第 5 条回环集成用例验证 `AnthropicMessagesAdapter` 经同一 `IoAgentHttpTransport`：`x-api-key` 只入请求头、不带 Authorization、`anthropic-version` 为 `2023-06-01`，请求体包含模型、宿主 system、max_tokens 且不含 key；本地合成 Messages 响应正确解析文本、`end_turn` 与 input/output usage。仍仅使用合成密钥与回环服务，不代表真实 Anthropic 在线验收。
