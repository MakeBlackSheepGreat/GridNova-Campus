# 插件导入可诊断性验收（2026-12-31）

外部插件导入失败时，界面不再只给一条一闪而过的提示，也不会留下"装了但加载不出来"的幽灵安装。本记录对应主仓提交 `fe33c98`。

## 问题

导入 `cn.swust.campus-v2` 时出现过两个只有 logcat 才能看见的故障：

1. 视图契约不合法（`pages.auth.root.children[1].flex 须与 children 等长`）：安装记录被写入，应用加载插件时逐插件 try-catch 静默跳过，底部导航没有「成绩/综合」、设置里没有「登录与同步」，界面上看起来像没装。
2. 同版本内容变更后被 `VERSION_CONFLICT` 拒绝，界面只提示一句含糊的"相同版本已存在"，用户无从判断该改版本号还是该修内容。

## 改动

| 位置 | 行为 |
| --- | --- |
| `lib/ui/plugin_store_page.dart` | 导入链路在写安装记录之前调用 `prepared.package.toExternalPlugin(hostVersion:)` 做清单/流程/视图全量深解析，解析不过即抛出，`installOrUpdate` 不执行 |
| 同上 | 导入与安装失败改为 `_importError` 状态，界面常驻错误卡（图标 + 标题 + 后果说明 + 「知道了」），不再用 SnackBar |
| 同上 | `_friendlyError` 输出 `CODE：message`，`MarketException`/`PluginSdkException` 均带错误码，未知异常至少给类型名 |
| `lib/ui/plugin_manager_page.dart` | 已安装插件加载失败不再静默吞掉，记录到 `_thirdBroken` 并在卡片上标红「损坏，建议重装」，下方小字给出原始错误，启停与卸载保持可用 |

## 设备验收

环境：AVD `gridnova_api36`（`emulator-5554`），调试包 `cn.gridnova.campus.debug`，走 `android layout` / `android screen capture` / `adb shell input`。

### 1. 坏视图包被挡在安装记录之外

构造 `cn.swust.campus-v2 0.3.0` 测试包，把 `pages.auth.root.children[1].flex` 改成 `[0]`（children 为 3 个）。`plugin_sdk validate` 仍报 VALID —— 视图级约束只有宿主侧解析才查得到，这正是要在宿主侧加深度校验的理由。

设备表现：

```
导入 cn.swust.campus-v2-broken.zip 失败 · VIEW_INVALID: pages.auth.root.children[1].flex 须与 children 等长
该插件未写入安装记录。修正插件或改用新版本号后重试。
```

插件管理仍为 `第三方插件 · 1`、`v0.2.0 · 已启用`，没有新增版本、没有损坏项。截图 `build/emulator-smoke/import-error-card.png`。

### 2. 健康插件不误报

同一台设备上的 0.2.0 正常加载：底部导航含「课表 / 成绩 / 综合 / AI / 设置」，插件管理显示「西南科技大学校本助手 v2 · v0.2.0 · 已启用」，无损坏标记。截图 `build/emulator-smoke/healthy-final.png`。

### 3. 损坏安装被标红

为覆盖"已安装但读不出来"这条分支，向应用私有目录的已安装制品末尾追加 64 字节垃圾（真实场景对应文件损坏或被外部改写）：

```
损坏，建议重装：加载失败，该插件不会在应用里生效。
MARKET_CORRUPT：已安装插件完整性校验失败
```

卡片同时保留「撤回授权」「卸载」。截图 `build/emulator-smoke/broken-mark.png`。

验收后已把仓库内的 0.2.0 制品推回设备原位，插件恢复加载（导航重新出现「成绩/综合」）。

## 遗留

- 本次用 `adb shell run-as base64` 备份/还原应用私有制品时，取回的字节并不等价（还原后仍报 `MARKET_CORRUPT`），最终以仓库内制品 `plugin.gnplugin` 覆盖才恢复。设备侧备份不要依赖 base64 往返，改用 `adb pull` 或直接重装。
- `cn.swust.campus-v2` 的 0.2.1 目录已删除：与 0.2.0 内容完全相同、仅版本号不同，当初只是为了绕开 `VERSION_CONFLICT`，冲突状态已不存在。
- 真实短信登录联调、选课页真实数据仍待登录后验证。
