# 阶段交接单 · 2026-12-22 10:10

## 当前已完成

- 已执行并关闭本轮唯一目标：插件商店真实安装与管理垂直切片（P5/P10）。验收记录：[P5-store-install-vertical-slice.md](../acceptance/P5-store-install-vertical-slice.md)。
- 当前质量门：`flutter analyze --no-pub` 无问题；`flutter test --no-pub` 651/651 通过。
- 关键入口：`PluginStoreService`（下载/摘要/签名/信任/安装/更新/回滚/管理）、`PluginStorePage`（确认安装）、`PluginManagerPage`（第三方启停/回滚/卸载）。
- 尚未提交任何 git commit；不要清理工作区既有改动。

## 下一阶段建议（只开一个 goal）

目标草案：**为已安装的第三方声明式插件补齐正式运行入口**。在插件管理第三方卡片增加“打开”，仅对 enabled 插件调用 `PluginStoreService.loadActive(id)`；用宿主 `PromptHandler` 收集 flow 声明输入并通过 `HostBroker` 以最小授权运行 `ui.page` 贡献，最后以现有 `DeclarativePage` 渲染；停用/损坏/不兼容时给出可读错误；补测试并在模拟器打开官方 `cn.swust.campus-index` 页。

完成该入口后，再排：真实双版本更新→回滚实机验收、AtomGit 实机源、权限升级重新确认、失败中断恢复。P3 内部业务服务迁移与 P6–P9 新功能仍按路线图冻结到另行选定目标。

## 启动命令

```powershell
flutter analyze --no-pub
flutter test --no-pub
flutter build hap --debug --no-pub --no-codesign --target-platform ohos-x64
hdc list targets
```

模拟器截图/布局证据在忽略目录 `build/verification/`；不写入真实账号、Cookie、个人课表。
