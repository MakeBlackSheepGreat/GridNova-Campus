# AI 助手会话历史持久化验收（C4，2026-12-24）

## 环境

- 主机：`main` 当前调试包，`flutter build apk --debug --no-pub --target-platform android-x64`
- 设备：Android 模拟器 `emulator-5554`（AVD `gridnova_api36`，1080×2400，Android 16 / API 36），包 `cn.gridnova.campus.debug`
- 数据：只使用合成会话夹具；未配置真实 DeepSeek API Key，未发送真实模型请求，未触及个人数据。

## 存储设计

- 文件：应用支持目录 `gridnova_campus/agent_chats/chats.json`
- 格式：`gridnova.agent-chat-history` / `formatVersion: 1`
- 上限：100 个会话、每会话 400 条消息、编码后约 200000 字节；超限时保留最近会话
- 写入：`chats.json.tmp` flush 后 rename 原子替换；失败不影响当前对话使用
- 容错：损坏 JSON、非本格式、非法字段返回空列表
- 凭据边界：只保存 `role`/`text`/`reasoning`/时间，不保存 API Key、请求头或 Cookie

## 自动化

- `test/deepseek_history_test.dart` 6 条通过：
  1. 文件保存后重新打开保留会话、消息与 reasoning，原始 JSON 不含 `api_key`/`sk-`；
  2. 损坏或非本格式文件返回空列表；
  3. 会话数上限截断；
  4. UI 保存会话、历史抽屉、切换、重命名后继续发送保留标题、删除；
  5. 重启自动恢复最近会话并保留多轮上下文；
  6. 生成期间切换会话，旧会话回复不写入当前会话。
- `flutter analyze --no-pub` 无问题；`flutter test --no-pub` **675/675** 通过（新增 6 条）。

## 模拟器验收

1. 构建并安装 debug APK；通过 `run-as` 向私有目录写入合成 `chats.json`（两条会话、各两条消息，含 reasoning）。
2. 冷启动进入 AI 页，UI 树显示「历史对话」「AI 助手」「V4.1」「已深度思考」「复制」；自动打开最近会话并显示合成问答正文，未见旧本地模型入口。
3. 点按「历史对话」打开左侧抽屉，UI 树显示「合成验收：绩点说明」「合成验收：旧会话」及各自「2 条消息」；截图确认列表、选中态与抽屉布局正常。
4. 首次截图发现 AppBar 模型按钮使标题栏横向溢出 1px；将模型短标签改为 `V4.1`/`V4 Pro`、增加完整模型 Tooltip、收紧按钮尺寸后重建安装，复验截图无溢出，`logcat -d -t 500 '*:E'` 未见 `RenderFlex`、`FATAL EXCEPTION` 或 `AndroidRuntime`。
5. 证据（build 不纳入版本控制）：`build/emulator-smoke/ai-chat-c4-restored-fixed.png`、`build/emulator-smoke/ai-chat-c4-history.png`、`build/emulator-smoke/c4-ai-restored-layout.json`、`build/emulator-smoke/c4-ai-drawer-layout.json`。

## 未验证 / 后续

- 真实 DeepSeek API 往返与真实 Key 配置仍归 C7 用户本机手工冒烟；自动化与设备验收只使用测试占位 Key/无 Key 路径。
- 设备上的删除/重命名/发送操作由 Widget 测试覆盖，模拟器仅验证合成历史加载与展示，未写入真实会话。
- 鸿蒙设备验收归 C7；当前 `hdc` 设备未在本轮验收范围。
