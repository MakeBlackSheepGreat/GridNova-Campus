# P8 检查点：浏览器配置与回环 CDP 客户端（离线）及主应用 HAP 基线

- 日期：2026-12-22；状态：P8 进行中，整体目标 active。
- 核心实现：`lib/plugins/browser/browser_profile.dart`、`cdp_client.dart`；规范 [浏览器配置与受控 CDP 基础](../BROWSER_CDP.md)。离线合成测试 `test/browser_profile_cdp_test.dart` **6/6 通过**，定向分析无问题。
- 真实构建证据：`flutter build hap --debug --no-pub --no-codesign --target-platform ohos-x64` 成功（Hvigor 约 42.8s），产物 `build/ohos/hap/entry-default-unsigned.hap`，162,324,195 字节。该 HAP 使用 `hdc install -r` 覆盖安装到在线模拟器 `127.0.0.1:10100`，未卸载应用；随后 `aa start -a EntryAbility -b cn.gridnova.campus` 成功。
- 实机观察（仅基线，不等同 P11 最终验收）：原始截图 3184×2232，保存在本地忽略目录 `build/verification/gridnova_p8_runtime.jpeg` 与 `gridnova_p8_settings.jpeg`。展开大屏运行当前主应用，课表页左侧出现课表/成绩/综合/设置导航与空课表引导；点击设置后显示设置标题、样式化外观分组（主题/玻璃质感/动效/全局字号/手势与触感）以及后续课表与通知项。该证据支持当前调试包能启动且动态导航/设置贡献在展开形态可渲染，覆盖不等于所有页面、所有形态或业务完整回归。
- 未执行：外屏紧凑形态、半折/双折、页面全量点击、release 签名包、远程调试端口关闭验证。调试包可安装并非发布验收；HAP 未提交或对外发布。未读取或写入任何真实校务账号/抓取资料。
- 未完成：P8 原生 ArkWeb 桥、应用内受控 CDP、只读页面工具、会话隔离与域权限。含 P8 的全量 Flutter 回归：**618/622 通过、4 失败**；新增浏览器核心 6 条全部通过，失败集合仍为四条既有用例（欢迎页旧文案 3 条、通知页 Material 断言 1 条）。本地全量日志在 `build/p8_full_test.log`。

## P8 → P9 合成集成证据（2026-12-22）

- test/ptc_browser_workflow_test.dart 已验证真实 CdpClient + CdpBrowserReadSession + BrowserReadOnlyTools.registry 与 PluginDesignWorkflow / PtcSandbox / HostSecurityPipeline 的组合：脚本模型围栏输出 PTC 程序，经受控合成 CDP 服务执行 browser.snapshot 与 browser.readTable 两次固定只读调用，之后返回 {manifest,flows,views} 并由宿主校验进入 awaitingConfirmation。
- 断言只发送两条固定只读 Runtime.evaluate 表达式、selector 正确 JSON 编码、沙箱 toolCalls=2、脚本模型只调用一次；不复用旧 fixture 测试替身工具。证据仍为合成 WebSocket 服务与脚本模型，不代表正式 ArkWeb 页面或真实模型设计能力已验收。P8/P9 均保持 active。
