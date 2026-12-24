# AI 助手工具、联网搜索与图片理解验收（C5，2026-12-24）

## 环境

- 主机：`main` 当前调试包，`flutter build apk --debug --no-pub --target-platform android-x64`
- 设备：Android 模拟器 `emulator-5554`（AVD `gridnova_api36`，1080×2400，Android 16 / API 36），包 `cn.gridnova.campus.debug`
- 数据：未配置真实 DeepSeek API Key，未发送真实模型请求；测试只使用合成 SSE、测试工具、合成会话与 1×1 合成 PNG。

## 官方能力结论

- DeepSeek《构建 Chatbot / 联网工具》：`deepseek_web_search` 和 `deepseek_read_url` 由服务端执行，客户端在 Chat Completions `tools` 中声明 `{"type": "deepseek_web_search"}` / `{"type": "deepseek_read_url"}`。文档要求使用 `deepseek-flash`；流式最终 delta 携带 `annotations` 与 `server_tool_calls`，回答引用位于 `annotations[].url_citation`。
- DeepSeek《图像理解》：`deepseek-flash` 支持 JPEG、PNG、GIF、WebP，OpenAI 兼容消息内容块为 `{"type":"image_url","image_url":{"url":"data:image/...;base64,..."}}`；格式由文件内容判断。应用采用单图 8 MiB 上限，低于官方 32 MiB 单图限制。
- 官方文档没有面向第三方应用的 DeepSeek 账号 OAuth；对话页继续使用 BYOK API Key，不保存账号密码/Cookie。

## 实现范围

### 工具偏好与校园工具

- 偏好文件：应用支持目录 `gridnova_campus/agent_chats/preferences.json`，格式 `gridnova.agent-chat-preferences` / `formatVersion: 1`，字段 `webSearch`、`campusTools`，默认均为 `false`；损坏/非本格式回到默认值；不保存 API Key。
- `AgentCampusToolCatalog` 复用 `CampusAgentActionBridge`，列出当前已启用插件声明且宿主有执行器的动作（模拟器实际显示「校园工具 · 11」）；外部插件只加入无额外权限的 `ai.tool` 只读 flow，不放宽已有授权。
- 写动作在进入处理器前调用宿主确认框，展示可读差异并说明可在「设置 → 最近操作」撤销；H3 工具参数检查、H4 结果隔离与 H5 输出检查继续生效。
- OpenAI 兼容 SSE 现在聚合 `delta.tool_calls` 的参数分片；工具调用后的下一轮流式请求保留 `reasoning_content`，并把 `annotations` / `server_tool_calls` 随 assistant 历史回传。

### DeepSeek 服务端联网工具

- 对话页增加「联网搜索」胶囊开关；开启且模型为 `deepseek-flash` 时，请求 `tools` 追加 `{"type":"deepseek_web_search"}` 与 `{"type":"deepseek_read_url"}`；客户端不执行这两个工具。
- 流式响应解析 `annotations` 与 `server_tool_calls`；对话页在回答下方显示「参考来源」及最多 6 个安全的 HTTP(S) 链接。
- 切换到 `deepseek-v4-pro` 时不声明联网工具，避免使用官方未承诺的模型能力。

### 图片理解

- 输入按钮从系统相册选择图片，按实际字节识别 JPEG/PNG/GIF/WebP；应用限制单图 8 MiB，设备端选图时缩小到最大宽 1600、质量 85。
- 选图后显示缩略图、文件名、发送目标说明与「移除」；发送时把原字节保存到 `gridnova_campus/agent_chats/images/`，历史 JSON 只保存图片 id/name/mimeType，跨重启恢复缩略图。
- 请求编码为 `image_url` Base64 data URL；`deepseek-v4-pro` 下禁用图片入口并提示切换 Flash。应用当前每次消息限制 1 张图，未实现 Files API 与多图并发。

### UI 布局

- 底部操作区现有「深度思考」「联网搜索」「校园工具」胶囊开关、图片按钮与发送/停止按钮。
- 修复初版截图中输入栏被应用内悬浮底栏遮挡的问题：对话页嵌入 `HomePageIntent` 时按底栏高度和系统手势区在 composer 下方留白；单独测试/复用页面不额外留白。

## 自动化

- `test/deepseek_tools_test.dart` 12 条通过：工具偏好文件/损坏回退/无凭据；服务端联网工具请求与 reasoning/引用回传；图片格式识别与 `image_url` 块；图片文件存储与历史元数据；SSE 工具调用分片聚合；流式工具执行与 H4/H5；校园工具目录；校园工具开关流式调用与持久化；联网搜索引用 UI；V4 Pro 禁用联网工具；图片发送与重启恢复；主壳底栏避让。
- `flutter analyze --no-pub` 无问题；`flutter test --no-pub` **687/687** 通过。

## 模拟器验收

1. 安装 debug APK，进入 AI 页，UI 树显示「历史对话」「AI 助手」「V4.1」「深度思考」「联网搜索」「校园工具 · 11」「添加图片」「发送」；输入栏位于悬浮底栏上方。截图：`build/emulator-smoke/ai-chat-c5-fixed.png`。
2. 点按「联网搜索」「校园工具 · 11」后读取私有偏好文件：`{"format":"gridnova.agent-chat-preferences","formatVersion":1,"preferences":{"webSearch":true,"campusTools":true}}`；强停冷启动后再次进入 AI 页，两项开关保持蓝框选中态。截图：`build/emulator-smoke/ai-chat-c5-toggled.png`、`build/emulator-smoke/ai-chat-c5-restarted.png`。
3. 将合成 1×1 PNG 推入模拟器相册，点「添加图片」打开系统 Photo Picker 并选中图片；返回 AI 页显示缩略图、文件名 `scaled_43.png`、「图片附件 · 发送到 DeepSeek 官方 API」与「移除」；私有目录生成 `files/gridnova_campus/agent_chats/images/img-*.img`。截图：`build/emulator-smoke/ai-chat-c5-image.png`。
4. 复验 `logcat -d -t 500 '*:E'` 未见 `RenderFlex`、`overflowed`、`FATAL EXCEPTION`、`AndroidRuntime` 或 `Unhandled Exception`。

## 未验证 / 后续

- 真实 DeepSeek API 的联网搜索、图片理解与校园工具往返需要用户自己的有效 API Key，按凭据边界不进入自动化，归 C7 本机手工冒烟。
- 未实现一次消息多图、Files API、图片本地内容安全分类与长期图片清理策略；当前依赖用户主动选图、8 MiB 上限和服务商处理。
- 鸿蒙真机/模拟器验收归 C7；本轮模拟器只覆盖 Android API 36。
