# 阶段交接单 · 2026-12-22

## 当前已完成

- P5 插件商店真实安装与管理垂直切片：真实下载/摘要/Ed25519/首次信任/安装/管理已上线并实机验收，见 [验收记录](../acceptance/P5-store-install-vertical-slice.md)。
- P10 剩余校本功能外置：全部西南科技大学专属源码已从主干 `lib/` 抽离并集中到统一插件仓库 `GridNova-Campus-SWUST-Plugins/sources/`；主干只保留通用核心、稳定宿主契约与旧保险库字段兼容。清单与逐轮记录见 [P10 外置清单](P10-inventory.md)。
- 当前质量门：`flutter analyze --no-pub` 无问题；`flutter test --no-pub` 516/516 通过。
- 默认核心不再注册学校档案、数据源或自动同步；`SourceAccount.kind` 作为旧字符串保留，`VaultDocument.pdfPlan` 作为原始 JSON 保留；旧 `sources/campus` 字段原样 round-trip，有升级回归覆盖。
- 每轮收尾提交并推送规则已写入 `AGENTS.md`；主仓库与统一插件仓库均同步 GitHub + AtomGit。

## 下一阶段建议（只开一个 goal）

目标草案：**为已安装的第三方声明式插件补齐正式运行入口**。在插件管理第三方卡片增加“打开”，仅对 enabled 插件调用 `PluginStoreService.loadActive(id)`；用宿主 `PromptHandler` 收集 flow 声明输入并通过 `HostBroker` 以最小授权运行 `ui.page` 贡献，最后以现有 `DeclarativePage` 渲染；停用/损坏/不兼容时给出可读错误；补测试并在模拟器打开官方 `cn.swust.campus-index` 页。

完成该入口后，再排：真实双版本更新→回滚实机验收、AtomGit 实机源、权限升级重新确认、失败中断恢复；以及把 `sources/` 中过渡归档的 Flutter 源码逐步改造成独立插件包或声明式流程并签名发布。

## 启动命令

```powershell
flutter analyze --no-pub
flutter test --no-pub
flutter build hap --debug --no-pub --no-codesign --target-platform ohos-x64
hdc list targets
```

模拟器截图/布局证据在忽略目录 `build/verification/`；不写入真实账号、Cookie、个人课表。
