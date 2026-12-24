# AI 助手多提供商设置与 DeepSeek Anthropic 兼容端点验收（C6，2026-12-24）

## 环境

- 主机：`main` 当前调试包，`flutter build apk --debug --no-pub --target-platform android-x64`
- 设备：Android 模拟器 `emulator-5554`（AVD `gridnova_api36`，1080×2400，Android 16 / API 36），包 `cn.gridnova.campus.debug`
- 数据：未配置真实 API Key，未发送真实提供商请求；只保存公开模型/协议/端点配置。

## DeepSeek Anthropic 兼容端点结论

- 官方《使用 Anthropic API》（https://api-docs.deepseek.com/zh-cn/guides/anthropic_api）：`base_url = https://api.deepseek.com/anthropic`；Anthropic SDK 在 base URL 后请求 `/v1/messages`，应用使用完整端点 `https://api.deepseek.com/anthropic/v1/messages`。
- 支持 `x-api-key` 或 Bearer；`anthropic-version` 被接受/忽略；`thinking: {type: enabled}` 支持；消息可携带 user 图片 `source.type=base64`；`deepseek-flash` 支持图片。HTTP 层仍由应用限制 HTTPS 与无内嵌凭据。
- 当前接入范围：工作台非流式 `ProviderAgentClient.complete`、工具调用/结果与图片块。Anthropic SSE 流式与服务端联网工具内容块回传尚未实现，不在本轮宣称兼容。

## 实现

- `lib/plugins/agent/agent_provider_settings.dart`
  - `AgentProviderProfile`：provider、`AgentProviderProtocol`（`openAiChat` / `anthropicMessages`）、model、完整 baseUrl、DeepSeek deepThinking。
  - 默认：OpenAI `gpt-4o-mini` / `https://api.openai.com/v1/chat/completions`；Anthropic `claude-3-5-haiku-latest` / `https://api.anthropic.com/v1/messages`；DeepSeek `deepseek-flash` / `https://api.deepseek.com/chat/completions`。
  - 文件：应用支持目录 `gridnova_campus/agent_chats/providers.json`，格式 `gridnova.agent-provider-settings` v1，按提供商保存；损坏/未知字段回到默认；无 API Key。
  - 校验：模型非空且 ≤120；URL 须为 HTTPS、有 host、无 userInfo、无 fragment。
- `lib/plugins/agent/agent_providers.dart`
  - `AnthropicMessagesAdapter` 增加可选 `provider`、`baseUrl`、`deepSeekThinking`；DeepSeek 时发送 `thinking`，Anthropic 图片块使用 `image/source(base64, media_type, data)`，响应解析 `thinking` 块。
  - `ProviderAgentClient` 对 DeepSeek provider + Anthropic Messages 适配器执行一致校验并通过 `AgentKeyVault` 读取 DeepSeek Key，使用 `x-api-key`。
- `lib/ui/agent_workbench_page.dart`
  - 提供商选择保持不变；新增协议分段按钮、完整 HTTPS 端点输入框、模型名、保存/恢复默认。
  - DeepSeek 下提供「使用 DeepSeek Anthropic 兼容端点」快捷设置与「DeepSeek 深度思考」开关。
  - 提供商切换时保存当前有效配置并载入目标配置；运行前校验并自动保存有效配置；API Key 仍使用原有按提供商安全存储。

## 自动化

- 新增 `test/agent_provider_settings_test.dart` 4 条通过：
  1. 默认值与本地文件读写、损坏回退、不含 `api_key`/`sk-`；
  2. HTTPS/凭据/fragment/空模型校验；
  3. DeepSeek Anthropic 兼容请求 `x-api-key`、`anthropic-version`、`thinking`、图片块与 `thinking` 响应解析；
  4. 工作台选择 DeepSeek、切换 Anthropic 端点、修改模型/深度思考、保存并在新页面恢复。
- 原 `test/agent_workbench_test.dart` 注入内存提供商设置仓库，4 条通过。
- `flutter analyze --no-pub` 无问题；`flutter test --no-pub` **691/691** 通过。

## 模拟器验收

1. 构建/安装 debug APK，进入 AI 页 → 右上「模型与工具设置」，工作台显示提供商、接口协议、模型名称、完整接口地址、保存/恢复默认。
2. 选择 DeepSeek 后显示 `deepseek-flash` 与 `https://api.deepseek.com/chat/completions`；点「使用 DeepSeek Anthropic 兼容端点」并打开「DeepSeek 深度思考」，点保存后读取私有文件：
   `{"format":"gridnova.agent-provider-settings","formatVersion":1,..."deepseek":{"protocol":"anthropicMessages","model":"deepseek-flash","baseUrl":"https://api.deepseek.com/anthropic/v1/messages","deepThinking":true}}`
3. 强停冷启动，重新进入工作台并选择 DeepSeek，协议保持 Anthropic Messages 选中、端点仍为 `/anthropic/v1/messages`、深度思考仍开启。截图：`build/emulator-smoke/c6-workbench.png`、`build/emulator-smoke/c6-deepseek-saved.png`、`build/emulator-smoke/c6-deepseek-restarted.png`。
4. `adb logcat -d -t 600 '*:E'` 未见 `RenderFlex`、`overflowed`、`FATAL EXCEPTION`、`AndroidRuntime` 或 `Unhandled Exception`。

## 未验证 / 后续

- 用用户自己的有效 API Key 对 OpenAI、Anthropic、DeepSeek OpenAI/Anthropic 兼容端点发真实请求，归 C7 本机手工冒烟；自动化只用测试占位密钥。
- Anthropic SSE 流式、DeepSeek Anthropic 服务端联网工具/引用回传、动态模型能力探测未实现。
- 自定义第三方 OpenAI/Anthropic 兼容网关的鉴权差异未在设备验证，当前按标准 Bearer / x-api-key 行为处理。
- 鸿蒙模拟器/真机验收归 C7；本轮只覆盖 Android API 36。
