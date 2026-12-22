# P1 先导探针与模拟器环境验收记录

- 日期：2026-12-22
- 范围：P1 的运行时、ArkWeb/CDP、威胁建模与 HVD profile 盘点。没有进入 P2 生产内核改造；没有执行三折叠/平板 UI 正式验收。
- 环境：Windows；Flutter 3.44.9+ohos-1.0.0 / Dart 3.12.2；DevEco Studio 本机 SDK；HDC 目标 `127.0.0.1:10100`；所有账号、业务数据与网页均为合成或本地探针内容。

## 1. 声明式外部插件探针

| 检查 | 结果 | 证据 |
| --- | --- | --- |
| 旧内核回归 | 5/5 通过 | `test/plugin_kernel_test.dart`，既有内核源码未改 |
| 外部运行时探针 | 9/9 通过 | `test/external_runtime_probe_test.dart` |
| 静态分析 | 无问题 | `flutter analyze --no-pub lib/plugins/runtime test/external_runtime_probe_test.dart` |
| 端到端合成路径 | 通过 | 手机号与验证码由宿主采集；POST 申请/验证；带会话 GET 课表；解析两行合成课程；Flutter 测试渲染标题与两张卡片 |
| 失败处理 | 通过 | 错误 OTP 停于 HTTP 401；非法手机号在发出请求前失败；超过请求预算；表格缺失；稳定错误码 |
| 权限边界 | 通过 | 缺授权、跨源请求均在传输层前失败且传输调用数为 0；明文 URL、通配源、未知能力、越界入口被清单拦截 |
| 脚本注入面 | 通过 | 未知操作码 `eval`、额外 `script` 字段、未知视图 `webview` 均失败；未知清单字段失败 |
| 输入与状态隔离 | 通过 | 轨迹 JSON 不含合成手机号、验证码、Cookie 名称、会话键、原始 HTML 标记；输出只有规范化课程行 |
| 依赖与版本 | 通过 | 宿主范围正反例、^/~ 语义、自依赖与非法版本被拒、合法依赖结构被接受；解析器/市场未实现 |

运行命令（工作区根目录）：

```powershell
flutter pub get
flutter analyze --no-pub lib/plugins/runtime test/external_runtime_probe_test.dart
flutter test --no-pub test/plugin_kernel_test.dart test/external_runtime_probe_test.dart --reporter compact --timeout 20s
```

2026-12-22 实测：分析 `No issues found!`；测试两组共 14 条通过。首次探针测试曾因 widget 测试在假时钟中读取真实文件而挂起，已改为同步读取夹具后通过；测试进程已终止。此记录是修复后结果。

探针位置：`lib/plugins/runtime/`（候选实现，尚未接入应用主流程）、`prototypes/p1_runtime/fixtures/demo_school/`（合成夹具）、`test/external_runtime_probe_test.dart`。运行时不是通用脚本引擎；传输为测试替身，未发送真实网络请求。

## 2. ArkWeb 与 CDP 探针

探针工程：`prototypes/p1_runtime/ohos_arkweb_probe/`，独立 bundle `cn.gridnova.probe.p1`；仅使用项目图标资源复制、无个人数据。构建使用 DevEco Studio 自带 hvigor 与 SDK，debug 模式生成 unsigned HAP。探针页面为 rawfile 合成表格与按钮。

| 检查 | 结果 | 证据 |
| --- | --- | --- |
| HAP 编译 | 通过 | hvigor `BUILD SUCCESSFUL in 8 s 183 ms`，34 个任务执行；仅缺签名配置警告 |
| 模拟器安装 | 通过 | unsigned HAP 安装返回 `install bundle successfully` |
| 启动渲染 | 通过 | `aa start` 成功；本地截图显示标题、`p1-arkweb-ready`、按钮和两行合成课表；前台包为本探针 |
| DevTools 发现 | 通过 | `/proc/net/unix` 发现 `@webview_devtools_remote_32207`；临时回环转发 `tcp:19223`；`/json/version` HTTP 200，协议 1.3 |
| Runtime | 通过 | 返回探针对象：marker 匹配、rows=2、viewport 1062×677、DPR=3、language zh-CN、platform Linux x86_64；完整 UA 记录于 ADR-003 |
| DOM | 通过 | getDocument、querySelector、getOuterHTML 返回按钮节点 |
| Input 交互 | 通过 | 分发鼠标按下/释放后按钮预期文本由 `p1-arkweb-ready` 更新为 `p1-button-clicked` |
| Network 响应 | 通过 | 合成 data fetch 产生请求/响应/数据/完成事件，Network.getResponseBody 返回 `{"ok":true}` |
| 临时资源清理 | 通过 | force-stop 并卸载探针；移除 tcp:19223 转发；`hdc fport ls` 为空；探针生成 build/.hvigor 已删除；正式包仍在，探针不在应用列表 |

证据保存在本地忽略目录 `build/p1_evidence/`：`p1_screen.png` 与脱敏后的 `cdp_result.json`。这些是 P1 可行性与截图，不是最终三折叠/平板 UI 验收。

### 未验证边界

- 独立 ArkUI 原生页嵌入已验证；与 `FlutterPage` 的桥接、返回、焦点与键盘属于 P8 首项工作。
- 仅验证 rawfile 页面与合成 data fetch；HTTPS 登录、Cookies 分区、桌面 UA/Client Hints 配置、真实 XHR 捕获与内存基线待 P8。
- 默认 UA 为 Phone/Mobile，展开视口 1062×677，`maxTouchPoints=0`；BrowserProfile 不得假定系统值天然一致。
- 探针将调试开关硬编码开启，只存在于探针源码；生产代码必须在 release 关闭并测试。

## 3. 鸿蒙模拟器 profile 盘点

命令参考：`Emulator.exe -list -details`、`hdc list targets -v`、`hdc -t 127.0.0.1:10100 shell hidumper -s WindowManagerService -a -a`。本机可用 HVD：

| profile | 类型 | 系统/API | 逻辑或物理显示 | 当前状态 |
| --- | --- | --- | --- | --- |
| Mate XT2 | triplefold | HarmonyOS 7.0.0(26.0.1) / API 26.0.1，x86_64，4GB | 单屏 1136×2232、1136×2232、1056×2232；双屏 2128×2232、2048×2232；三屏 3184×2232；density 480 | 已部署且在线，展开三屏下完成 ArkWeb 探针；UI 各折叠态在 P11 验证 |
| 额外平板 profile（可选） | 本机未部署 | 当前 `Emulator.exe -list -details` 仅返回 1 个 HVD | 本机 SDK image 目录仅见 `phone_all_x86` | 2026-12-22 用户确认三折叠展开大屏可作为平板 UI 替代，因此不再作为 P11 前置；如另行通过 DevEco Studio 准备平板镜像，再补充记录 |

P1 对 profile 的结论：本机没有已部署的额外平板镜像。**2026-12-22 更新**：用户确认三折叠展开大屏可以作为平板 UI 的替代品，因此最终验收采用 Mate XT2 的外屏紧凑态与展开大屏态，平板镜像不再阻塞 P11；如以后需要额外平板 profile，可由图形化 DevEco Studio 设备管理/镜像下载准备。当前 ArkWeb 探针截图只覆盖单页，仍不替代 P11 的多页面 UI 验收。

## 4. 文档与状态

- [ADR-001](../adr/0001-external-plugin-runtime.md)：外部声明式运行时。
- [ADR-002](../adr/0002-plugin-manifest-v1.md)：清单/流程/视图 v1 与错误码。
- [ADR-003](../adr/0003-harmony-arkweb-cdp.md)：ArkWeb 原生宿主与 CDP 实测、限制。
- [威胁模型](../security/threat-model.md)：保护对象、17 类威胁、处置阶段与残余风险。
- 本记录反映 P1 当时范围；后续阶段进度以总计划为准。运行时与平台先导探针有实测，未验证项已明确归属 P8/P11。
