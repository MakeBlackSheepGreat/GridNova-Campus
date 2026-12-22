# P7 检查点：Agent 宿主安全钩子与固定提示词

- 日期：2026-12-22
- 状态：**P7 进行中**；H0–H5 核心与失败关闭已离线验证，未完成生产语义分类器校准、流式逐块输出、持久审计、H6 与正式接线。长期目标 active。
- 规范：[Agent 安全钩子与提示词预设](../AGENT_SECURITY.md)。

## 本轮实现

- `lib/plugins/agent/agent_security.dart`：`SafetyVerdict/SafetyClassifier`、关键词+字符混淆 `LexicalSafetyClassifier`、可分层 `LayeredSafetyClassifier`、固定 `HostPromptPresets`、`SecretRedactor`、`HostSecurityPipeline`（H0–H5 核心、异常失败关闭、工具结果不可信数据包装）。
- `lib/plugins/agent/agent_loop.dart`：接入可选宿主安全管线；H0 阻断不调用模型，H1 强制覆盖 system，H2 清洗上下文，H3 工具调用前拦截，H4 结果隔离，H5 候选输出丢弃；`AgentRunStatus.blocked/blockCode/blockMessage` 与 `securityBlocked` 事件。
- `lib/plugins/agent/agent_types.dart`：扩展 blocked 状态与结果字段。P6 的 8 条测试保持通过，安全管线缺省为空仅保留给协议/预算测试，生产装配须强制注入。

## 验证

- `test/agent_security_test.dart` **7/7 通过**：H0 直接/空白标点/零宽/角色扮演/leet；H1 预设覆盖/未知模板；Layered 语义标记与分类器异常；H2/H5 凭据脱敏；H3 工具参数违法阻断与超限；H4 闭合标签逃逸与结果脱敏；H5 非法输出丢弃/异常失败关闭。
- P6+P7：`test/agent_loop_test.dart test/agent_security_test.dart` **15/15 通过**；定向分析无问题；格式通过。
- 含 P7 的全量 Flutter 回归：**597/601 通过、4 失败**；新增安全测试 7 条全部通过，失败集合仍为四条既有用例（欢迎页旧文案 3 条、通知页 Material 断言 1 条）。全量日志在本地忽略目录 `build/p7_full_test.log`。

## 未完成 / 边界

- 正式语义分类器准确率/误报率/规避变体、真实模型输出红队与政策版本发布未验证；关键词第一层不是完整内容安全方案。
- 流式分块输出闸门、跨进程审计日志、H6 安装前审核、用户可见安全 UI、生产强制入口尚未接入。
- 尚未接入系统安全存储与真实网络；未调用真实模型、未使用真实 API Key。

## 追加加固：分类器超时失败关闭（2026-12-22）

- `HostSecurityPipeline` 新增 `classifierTimeout`（默认 5 秒，须大于零），`_classify` 对分类器 Future 使用 `.timeout`；超时进入既有失败关闭分支 `SECURITY_HOOK_FAILURE`，不调用模型或工具。覆盖 H0 输入、H3 工具参数、工具结果检查与 H5 输出共用路径。
- `test/agent_security_test.dart` 第 8 条使用永不完成的 `_NeverClassifier`，30ms 超时后断言 blocked、固定 code/message、messages 空、模型零调用、唯一 securityBlocked 事件。安全测试 8/8；与 AgentLoop、设计工作流合并 19/19。定向分析干净；全量结果见交付汇总。
- 超时后底层分类器 Future 若仍在运行不会被强制终止（Dart Future 语义），但其结果被忽略，无法放行本请求；生产分类器仍需自身超时与资源释放。正式语义分类器校准、持久审计、流式输出和 UI 仍待完成。

## 追加加固：工具结果正文内容闸门（2026-12-22）

- AgentLoop H4 原只做脱敏和不可信标签包装，没有对结果正文分类；新增包装后 `security.checkOutput`，违规时 tool result 不写入 messages、不再调用第二轮模型，保留已发生的一次模型调用和一次工具调用统计，状态 blocked、原始分类码、固定结果阻断提示、事件阶段 `toolResultContent`。
- `test/agent_security_test.dart` 新增第 9 条合成测试：工具返回显式违规短语，断言 blocked/ILLEGAL_CONTENT、blocks message 为结果阻断提示、模型请求仅1、工具调用1、无 ToolResultMessage、仅一条助手调用消息、事件不含违规正文。P6+P7+P9 定向 26/26 通过、定向分析干净；全量结果见交付汇总。
