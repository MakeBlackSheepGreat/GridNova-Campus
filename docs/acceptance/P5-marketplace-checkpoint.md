# P5 检查点：插件市场本地生命周期核心（离线）

- 日期：2026-12-22；状态：P5 进行中，目标 active。规范：[插件市场本地核心](../PLUGIN_MARKETPLACE.md)。
- 实现 `lib/plugins/marketplace/plugin_marketplace.dart`：本地 registry、受信与用户批准门禁、依赖检查、安装暂存/原子登记、更新/回滚、启停、完整性重验、卸载数据保留与清除、插件数据目录命名空间。
- 测试 `test/plugin_marketplace_test.dart` **8/8 通过**；相关 `lib/plugins/sdk` 与市场静态分析无问题。仅使用临时目录、合成 demo 包与测试密钥。
- 含 P5 的全量 Flutter 回归：**历史 612/616 通过、4 失败**；新增市场测试 8 条全部通过（含更新成环用例），失败集合仍为四条既有用例（欢迎页旧文案 3 条、通知页 Material 断言 1 条）。最新修复后全量 **623/623 通过、退出码 0**，日志 `build/p5_cycle_full.log`；原四条失败已于 P11 回归基线清零。未进行真实远端拉取、UI 或鸿蒙实机验收。

## 追加加固：更新闭包依赖环（2026-12-22）

- 原市场安装/更新只检查根候选各项依赖存在且版本满足，但更新一个已安装插件时，其新依赖与既有插件反向依赖可形成环。新增 `_checkNoDependencyCycle`：用候选清单替换目标当前清单，在全部已安装活跃版本依赖图上 DFS 三色检测；`install` 与 `update` 均在提交任何制品前执行。P1 清单一层已拦截自依赖，市场层保留防御性检查。
- `test/plugin_marketplace_test.dart` 增补“更新引入的相互依赖在提交前被依赖环检测拦截”：先安装 beta 0.1.0，再安装 alpha 依赖 beta ^0.1.0，随后尝试更新 beta 0.2.0 反向依赖 alpha ^0.1.0，返回 `DEPENDENCY_CYCLE`；断言 beta 活跃版本仍为 0.1.0、只保留 0.1.0、0.2.0 制品文件不存在、alpha 仍能加载。
- 最新定向市场测试 **8/8**，全量 Flutter **623/623 通过、退出码 0**；静态分析、格式与差异检查通过。模拟器仍 Offline，与该离线核心修复无关，P11 阻塞状态保持。

## 追加加固：登记与制品有界读取（2026-12-22）

- `PluginMarketplace` 新增 `maxRegistryFileBytes` 1 MiB、`maxArtifactFileBytes` 9 MiB、`maxMetadataFileBytes` 128 KiB；`_readBoundedText` 以文件流分块累计，超限立即停止并返回 `REGISTRY_INVALID` 或 `MARKET_CORRUPT`，避免被篡改的大登记/制品先完整读入内存。
- 第 9 条市场测试：正常安装后把落盘制品替换为超限字节，加载被 `MARKET_CORRUPT` 拦截；把登记文件写成超限内容，新实例首次 `get` 被 `REGISTRY_INVALID` 拦截。测试只写临时目录。
- 市场核心测试 **9/9**，定向分析干净；全量回归见本轮交付汇总。
