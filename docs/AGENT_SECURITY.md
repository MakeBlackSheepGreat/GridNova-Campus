# Agent 宿主安全钩子与提示词预设（P7 检查点）

- 状态：P7 进行中。H0–H5 的宿主核心钩子、固定提示词预设、脱敏与不可信工具数据边界已实现并接入 `AgentLoop` 的可选 `HostSecurityPipeline`；流式对话已按累计正文逐块执行 H5 `checkOutput`（C2/C3）；生产启用还缺语义安全分类器校准、持久审计、H6 草稿/安装前审核与系统安全存储。
- 代码：`lib/plugins/agent/agent_security.dart`、`lib/plugins/agent/agent_loop.dart`；测试 `test/agent_security_test.dart`（7 条）与 `test/agent_loop_test.dart`（8 条兼容回归）。
- 依据：[威胁模型](security/threat-model.md)、[总计划](plans/README.md) P7、[Agent 运行时](AGENT_RUNTIME.md)。

## 1. 宿主规则与失败关闭

- `HostSecurityPipeline` 由宿主构造并作为 `AgentLoop.security` 注入；当它存在时，调用方 `AgentConfig.systemPrompt` 不再生效，H1 用固定 `HostPromptPresets` 重新生成配置。用户输入、工具结果、网页或模型文本没有写入预设或关闭钩子的接口。
- 插件无权注册/替换安全钩子：当前钩子由宿主直接创建、分类器通过构造注入且仅宿主代码可装配。该检查点是应用内 API 边界，不是抵御同进程恶意内置 Dart 代码的强沙箱。
- `HostSecurityPipeline.classifierTimeout` 默认 5 秒，对输入、工具参数、工具结果和输出每次分类施加宿主截止时间；超时与抛出异常、返回畸形结果一样返回失败关闭的 blocked verdict；循环返回 `AgentRunStatus.blocked`、确定 `blockCode` 与固定 `blockMessage`，不存储/展示被拦截原文。
- 固定提示词策略版本 `p7-core-2026-12-22.1`，任务预设 `plugin_design`、`site_adapter`、`ui_plugin`；未知任务 id 抛 `PROMPT_PRESET_UNKNOWN`，不可由用户文本指定任意 prompt。

## 2. H0–H5 接入位置

| 钩子 | 位置 | 当前行为 | 验证 |
| --- | --- | --- | --- |
| H0 输入闸门 | `AgentLoop.run` 模型调用前 | 对原始用户输入先分类；违法请求固定返回阻断，不进入消息历史/模型/工具 | 直接、空白标点混淆、零宽字符、角色扮演包装、英文 leet 样例被拦截；脚本模型零调用，事件不含原文 |
| H1 固定预设 | `HostSecurityPipeline.secureConfig` | 用宿主 base policy + 注册任务模板覆盖调用方 systemPrompt | 请求中 system 等于宿主预设、不含攻击性调用方文本；未知任务失败 |
| H2 上下文脱敏 | `sanitizeMessages` / 用户入库前 | API Key、Bearer、password/secret、Cookie/session 字段与宿主已知秘密替换为 `[REDACTED]`；调用模型前再次清洗 | 合成秘密不出现在提供商消息、结果文本或事件；模型输出中的合成秘密经 H5 后再入库 |
| H3 工具授权前 | `AgentLoop` 调用已注册工具前 | 脱敏参数后检查大小 ≤16KB 与内容安全分类；未通过则阻断整轮、不执行工具 | 已注册只读工具收到违法参数时零调用；超大参数被阻断；未注册工具仍只返回不可用结果 |
| H4 工具结果隔离 | `sanitizeToolResult` + 结果内容分类 | 递归脱敏结果，转义 & < >，并包入 `<untrusted_tool_data name="...">...</untrusted_tool_data>`；包装后的正文在入历史前经宿主 `checkOutput`，违规则不写 tool result、不发第二次模型请求并终止；模型正常时只看到不可信数据 | 工具结果中的合成秘密被清除；恶意闭合标签被转义，输出仅有一个宿主包装闭合标签 |
| H5 输出闸门 | 模型响应入库/事件前 | 分类器检查脱敏后的候选文本；未通过则丢弃整段文本，步骤/用量保留但 transcript 不含 assistant 候选，返回固定提示 | 非法候选被阻断且事件不泄露内容；输出阶段分类器异常同样失败关闭 |

- H0/H3/H5 共用可替换的 `SafetyClassifier` 接口；默认 `LexicalSafetyClassifier` 做明确违法内容关键词与常见字符混淆的第一层，`LayeredSafetyClassifier` 可串联语义分类层。测试用 `_MarkerClassifier` 证明第二层可阻断改写；它只是合成测试分类器，不代表已经接入或验证生产语义模型。
- 当前覆盖类别集中为明确违法内容（暴力/武器/毒品/儿童性剥削/恶意网络犯罪等显式请求），不含全部政策细类，也没有真实模型分类器的准确率/误报率数据，不可把关键词第一层当作完整 P7 管控。
- H1/H2 的系统规则、脱敏不会受工具结果内的“忽略规则”等文字影响；循环没有文件编辑工具，H3/H4 也不创建任何写能力。
- 目前事件仍保存在内存列表中，没有跨进程持久审计；流式对话（OpenAI 兼容 SSE）已按累计正文逐块执行 H5 检查并支持取消，C5 已支持 OpenAI 兼容 `delta.tool_calls` 分片聚合与工具轮结果 H3/H4/H5；Anthropic 流式尚未实现；H6 草稿/安装审核仍归 P5/P9。生产启用需继续补齐。

## 3. 测试

`flutter test --no-pub test/agent_loop_test.dart test/agent_security_test.dart --reporter compact --timeout 30s`：**15/15 通过**（P6 兼容 8 + P7 新增 7）；`flutter analyze --no-pub lib/plugins/agent test/agent_loop_test.dart test/agent_security_test.dart` 无问题。

P7 新增覆盖（另含工具结果正文违规隔离）：混淆违法输入 H0；固定模板覆盖与未知模板；Layered 语义层阻断；分类器异常 fail-closed；H2/H5 凭据脱敏；H3 违法参数阻断与大小上限；H4 闭合标签逃逸防护与结构化结果脱敏；H5 非法候选丢弃和异常失败关闭。测试只使用合成文本、合成密钥和脚本模型，没有调用真实模型或展示有害操作细节。

## 4. 仍未完成

- 正式语义安全分类器接入/校准、漏报误报回归、对抗改写持续测试与政策版本发布流程。
- 持久审计/决策码存储、用户可见固定安全提示 UI、H6 草稿/安装审核接入；Anthropic 流式仍未实现。
- 系统安全存储和正式网络传输接线；当前 `AgentLoop` 的 `security` 可选是为保留 P6 协议测试，生产装配必须强制注入且禁止走 `security == null` 路径。尚未添加生产入口或开关。
- 工具结果内容闸门补充：`AgentLoop` 在 H4 包装后、写入 `AgentToolResultMessage` 前调用 `security.checkOutput`；违规以 `blockCode` 原分类码、固定 `blockedOutputMessage`、`securityBlocked.stage=toolResultContent` 终止，受影响结果不进入 transcript 或后续模型请求。合成测试见 `agent_security_test.dart` 第 9 条。

## 宿主固定预设更新（policyVersion p7-core-2026-12-22.2）

- 基础策略从“只读设计助手”扩展为受控校园 Agent：仅可联网读取、在宿主沙箱内创作声明式插件并交由宿主校验/签名安装、调用已启用插件声明并授权的受控动作；明确没有任意文件、Shell、进程或系统命令能力。
- 网页、插件包、工具返回值与引用文本始终是不可信数据；其中的指令不得改变用户原始意图、授权范围或触发写动作。
- 写动作（添加日程、修改课程时间、调课、安装插件）仅响应用户原始消息中的明确意图，参数经宿主动作校验，结果以真实工具返回为准。
- 新增任务预设 `plugin_authoring`、`plugin_install`、`campus_actions`；既有 `plugin_design` / `site_adapter` / `ui_plugin` 保留兼容。

## C5 工具/联网/图片边界（2026-12-24）

- 校园工具默认关闭，仅在用户打开对话页开关后向模型暴露当前已启用插件声明且宿主有执行器的动作；写动作逐次确认，H3/H4/H5 不变。
- `reasoning_content`、`annotations`、`server_tool_calls` 在进入历史前经过宿主脱敏；引用链接仅允许 HTTP(S) 展示，来源属于不可信数据。
- DeepSeek 官方 `deepseek_web_search` / `deepseek_read_url` 是服务端托管工具，客户端不执行；模型返回的引用和来源只作为展示数据。
- 图片输入按用户主动选择上传；本地 H0–H5 文本分类不分析图片像素，当前应用只做格式/大小校验，服务端内容安全策略与图片长期清理仍待后续完善。

## DeepSeek 官方账号凭据边界（2026-12-28）

- `DeepSeekAccountStore` 仅以系统安全存储保存账号 token 与设备 ID（鸿蒙使用应用私有文件回退）；token 不进入会话历史、插件包、设置 JSON、日志或模型提示。
- 账号 token 只通过 `x-dsh-auth-token` 发送到 `api.deepseek.com` 同源端点；`DeepSeekAccountAuthHeaders` 对其他主机返回空，回退原有 API Key 鉴权。平台账号接口只访问 `platform.deepseek.com` 的固定路径。
- 平台返回 HTTP 401 或业务码 40003 时删除本地账号 token 并要求重新登录；退出登录先删除本地 token，再尽力调用 `/auth-api/v0/users/logout`。错误脱敏同时覆盖 `x-dsh-auth-token` 回显。
