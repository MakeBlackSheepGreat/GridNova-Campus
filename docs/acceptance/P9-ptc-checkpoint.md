# P9 检查点：PTC 受限程序沙箱与合成插件设计工作流

- 日期：2026-12-22
- 状态：**P9 进行中**，离线沙箱与脚本模型合成闭环；目标保持 active。规范：[PTC 沙箱](../PTC_SANDBOX.md)。
- 实现：`lib/plugins/agent/ptc_sandbox.dart` 新增严格 JSON 程序版本化解析、受限表达式解释器、只读工具沙箱、预算/超时/取消、可选 SecretRedactor、trace 与固定错误结果。

## 验证

- `test/ptc_sandbox_test.dart` **5/5 通过**；`flutter analyze --no-pub lib/plugins/agent test/ptc_sandbox_test.dart` 无问题；格式通过。
- 含 P9 的全量 Flutter 回归：**602/606 通过、4 失败**；新增 PTC 沙箱 5 条全部通过，失败集合仍为四条既有用例（欢迎页旧文案 3 条、通知页 Material 断言 1 条）。全量日志在本地忽略目录 `build/p9_full_test.log`。
- 未接真实模型、真实浏览器、真实账号或文件写入。

## 未完成

模型程序生成/H1 提示闭环、P7 安全红队管线强制绑定、P8 真实浏览器工具、插件提案 schema/预览/用户确认、合成校务端到端、真实提供商冒烟、应用 UI。P9 未结项。

## 后续检查点：提案校验与脚本模型合成闭环（2026-12-22）

- 新增 `lib/plugins/agent/plugin_proposal.dart`：`PluginProposal.fromPtcValue` 只接受 `{manifest,flows,views}` 并复用 P4 `PluginPackage.fromSources`、P1 `ExternalPlugin` 校验结构与兼容范围；`preview()` 返回草稿摘要与待确认标记；`approve(confirmed: true)` 仅生成内存 `ApprovedPluginDraft`（规范化制品字节与摘要），`confirmed:false` 报 `USER_CONFIRMATION_REQUIRED`，不会写工程、不签名、不安装。
- 新增 `lib/plugins/agent/plugin_design_workflow.dart`：脚本模型输出 PTC JSON（支持去除代码围栏）→ P7 固定提示与 H0/H5 → PTC 解析（失败带固定错误码重试，最多可配次数）→ `PtcSandbox` 执行注入的只读工具 → 提案结构校验（失败重试）→ awaitingConfirmation；任何安全阻断/沙箱错误直接返回 blocked/failed，不返回部分提案。
- `PtcSandbox` 新增 `$literal` 原样数据表达式（避免声明式流程中的 `$var` 模板被误当沙箱变量）及可选 `HostSecurityPipeline`：工作流强制注入，工具调用前 H3 授权/参数大小限制，工具结果使用宿主 redactor 脱敏。
- 新增 `test/plugin_design_workflow_test.dart` **3/3 通过**：脚本模型围栏输出、合成 `fixture.browser.snapshot` + `fixture.parse.table`（仅测试替身）调用、提案预览、拦截未确认、确认仅内存草稿且字节等于 SDK 从目录构建的制品；非法 PTC 文本/PROPOSAL_INVALID 分别重试成功与耗尽；H0 在模型前阻断、超过 H3 参数上限的已注册工具零执行。
- 相关回归：Agent P6/P7/P9 沙箱与 SDK 共 31 条通过；`flutter analyze --no-pub lib/plugins/agent lib/plugins/sdk test/plugin_design_workflow_test.dart` 无问题。当前使用脚本模型与测试内合成工具，**不代表真实模型具备自主设计能力**。
- 含 P9 工作流的全量 Flutter 回归：**605/609 通过、4 失败**；新增工作流 3 条全部通过，失败集合仍为四条既有用例（欢迎页旧文案 3 条、通知页 Material 断言 1 条）。本地全量日志在 `build/p9workflow_full_test.log`。

## 追加加固：PTC 工具结果内容闸门（2026-12-22）

- `PtcSandbox` 在注入 `HostSecurityPipeline` 时，对脱敏、限长后的工具返回值 JSON 调用 `security.checkOutput`；违规即 `_Abort(failed, code)`，不写入 `saveAs` 变量、不执行后续指令。此前仅 H3 参数/脱敏，未检查结果正文。
- `test/ptc_sandbox_test.dart` 增补第 6 条：工具返回含显式违法短语的合成结果，沙箱 failed / ILLEGAL_CONTENT / value 空 / toolCalls 1（第二个工具未执行）/ trace 空且不含原文。正常工具结果、脱敏与工作流 3 条测试保持通过。
- PTC 沙箱 **6/6**、与工作流合并 **9/9**；定向分析干净。全量结果见交付汇总。
