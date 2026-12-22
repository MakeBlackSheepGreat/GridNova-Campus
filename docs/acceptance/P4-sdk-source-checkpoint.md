# P4 检查点：插件 SDK、签名与双平台来源模型

- 日期：2026-12-22
- 状态：**P4 进行中**；SDK 与离线来源解析完成，真实仓库/远端验证与模板仓库尚未完成，长期目标保持 active。
- 相关规范：[插件 SDK 与发布来源](../PLUGIN_SDK.md)、[ADR-001](../adr/0001-external-plugin-runtime.md)、[ADR-002](../adr/0002-plugin-manifest-v1.md)。

## 1. 已落地

| 模块 | 文件 | 能力 |
| --- | --- | --- |
| 规范化与制品 | `lib/plugins/sdk/plugin_package.dart` | canonical JSON、目录入口校验、确定性 .gnplugin、摘要重算、非规范/额外字段/越界路径/大小上限拦截、交回 P1 `ExternalPlugin` |
| 发布者密钥与签名 | `lib/plugins/sdk/plugin_signing.dart` | Ed25519 生成、种子/公钥 JSON 恢复与指纹校验、分离签名、签名/摘要/公钥篡改拦截 |
| CLI | `lib/plugins/sdk/plugin_cli.dart`、`tool/plugin_sdk.dart` | keygen / validate / pack / verify / help；stdout 不回显私钥种子；错误码与退出码 |
| 来源模型 | `lib/plugins/sdk/plugin_source.dart` | GitHub/AtomGit 仓库、tree 子目录、release tag 解析；规范化来源；官方 raw 端点映射；拦截 http/凭据/查询片段/其他站点/点段遍历 |
| 发布描述与候选 | 同上 | `gridnova-release.json` v1、相对制品路径安全解析（保留 AtomGit ref 查询）、文件摘要校验、制品解析、发布者验签；注入式离线传输；http 传输基础错误/大小/超时控制 |

## 2. 验证

`flutter test --no-pub test/plugin_sdk_test.dart --reporter expanded --timeout 30s`：**8/8 通过**。

覆盖：同语义重排白名单字节一致、内容变化摘要变化、缺入口；摘要/非规范 JSON/额外字段/非法路径/未知版本拦截；密钥重建与正反验签；CLI keygen→pack→verify 闭环及种子不泄露；GitHub/AtomGit URL 与 raw 地址映射、非法输入拦截；两平台离线描述解析到同一候选包、制品摘要与签名防篡改、发布路径越界拦截。

其他实测：

- `flutter analyze --no-pub lib/plugins/sdk tool/plugin_sdk.dart` 无问题；新增源码格式化通过。
- `dart run tool/plugin_sdk.dart validate prototypes/p1_runtime/fixtures/demo_school` 实际退出码 0，输出 `VALID plugin=org.demo.timetable version=0.1.0 digest=b98bffee...`。
- 单测仅临时目录内生成测试密钥，结束后清理；未生成或提交生产签名密钥。
- 含 P4 的全量 Flutter 回归：**582/586 通过、4 失败**；新增 SDK 测试 8 条全部通过，失败集合仍为上轮四条既有用例（欢迎页旧文案 3 条、通知页 Material 断言 1 条）。全量日志保存在本地忽略目录 `build/p4_full_test.log`；分析/格式调整测试文件后 SDK 8 条再次通过。

## 3. 未完成 / 后续

- 未创建或推送 GitHub/AtomGit 独立插件模板仓库、CI 与签名发布流程；当前仅 SDK 与合成候选。
- 未对真实 GitHub raw 地址或 AtomGit API 拉取仓库文件/发布制品做在线冒烟；AtomGit 端点映射依据公开 API 文档，GitHub 根链接采用 raw HEAD 约定，均需真实仓库验证。
- 未实现镜像内容一致性比较、限流/重试/缓存、重定向逐跳同源限制、密钥轮换/吊销和 P5 发布者信任绑定；描述内嵌公钥只提供完整性/对应公钥验证，不等于用户已信任该发布者。
- 尚未把 SDK 拆成可独立发布的 Dart package；当前位于主干 `lib/plugins/sdk`，CLI 依赖 root 的 crypto/cryptography/http 依赖。P4 余项完成前不进入 P5 安装事务。

## 后续加固：流式有界来源传输（2026-12-22）

- `HttpPluginSourceTransport` 从 `package:http` 全量读取改为 `dart:io HttpClient` 流式 GET：默认仅无凭据/无片段 HTTPS，禁用重定向，超过 `maxBytes` 立刻失败，错误固定不泄露底层 URL/异常。`allowInsecureLoopback` 只用于合成本地服务测试。
- 新增 `test/plugin_source_transport_test.dart` **3/3 通过**：流式成功返回原始字节/URI；302 不跟随且目标请求计数为 0，默认拒绝明文回环及带凭据/片段 URI；超限与慢源超时固定错误。与 `test/plugin_sdk_test.dart` 合并 **11/11 通过**，定向分析干净。
- 全量回归结果见本轮交付汇总。真实 GitHub/AtomGit 在线拉取、重试/镜像/限流/缓存仍未验证，P4 保持 active。
