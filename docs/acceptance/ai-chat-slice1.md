# AI 助手 DeepSeek 风格对话页验收（C1，2026-12-24）

## 环境

- 模拟器 `emulator-5554`（Android 16 / API 36，1080×2400）；调试包 `cn.gridnova.campus.debug`（v5.2.0-pre.8）。
- 构建：`flutter build apk --debug --no-pub --target-platform android-x64`（`PUB_CACHE=C:\gn_pubcache`、`TEMP/TMP=C:\gn_tmp`、`GRADLE_OPTS=-Dorg.gradle.daemon=false`），`adb install -r` 覆盖安装。
- 数据：未配置任何真实 DeepSeek API Key；未发送真实模型请求；未触及真实账号。

## 已实测

- 底部导航点「AI」进入新对话页：实际显示「AI 助手」标题、模型按钮「DeepSeek Flash」、「新对话」「模型与工具设置」图标、欢迎语「Hi，我是 AI 助手」、副标题「当前模型 DeepSeek V4.1 Flash · 可问学习、写作、计划或任何问题」、4 个建议问题（期末复习计划 / 绩点加权平均 / 课堂展示开场白 / 待办按优先级排序）、密钥提示条「尚未配置 DeepSeek API Key · 点此配置」、「深度思考」开关与圆角输入栏 + 发送按钮。证据 `build/emulator-smoke/ai-chat-empty.png`。
- 点密钥提示条弹出底部 sheet：标题「配置 DeepSeek API Key」，说明「DeepSeek 官方 API 使用 API Key 授权，未提供第三方应用的账号登录或 OAuth。请在 DeepSeek 开放平台登录后创建 API Key，再粘贴到下方；密钥只保存在本机安全存储。」，按钮「打开开放平台」「查看官方文档」「保存并开始对话」。证据 `build/emulator-smoke/ai-chat-key-sheet.png`。
- 点「打开开放平台」后系统浏览器（Chrome）被拉起到前台，确认 `launchUrl` 外链可用；返回应用正常。
- 点模型按钮弹出模型选择 sheet：DeepSeek V4.1 Flash（快速回答与日常任务）、DeepSeek V4 Pro（复杂推理与长文任务）。证据 `build/emulator-smoke/ai-chat-model-sheet.png`。

## 自动化

- `test/deepseek_chat_test.dart` 4 条通过：适配器 endpoint/Authorization/Bearer/thinking/reasoning_effort；`AgentLoop` 历史消息顺序；对话页欢迎态 + 两轮多轮上下文 + 新对话清空；未配置密钥时的配置入口与保存到 `MemoryAgentKeyVault`。
- `flutter analyze --no-pub` 无问题；全量 `flutter test --no-pub` 610/610 通过。

## 未覆盖

- 真实 DeepSeek API 往返（需要用户自己的 API Key，按凭据边界不进入自动化）；真实密钥手工冒烟由用户完成。
- 流式输出（SSE）、思考过程（`reasoning_content`）展示、会话历史持久化：分别列入 C2/C3/C4。
- 鸿蒙模拟器（`hdc` 当前无设备在线）。
