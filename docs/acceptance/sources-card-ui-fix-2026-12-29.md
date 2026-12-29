# 数据源页卡片 UI 修复验收（2026-12-29）

> 环境：AVD `gridnova_api36`，`emulator-5554`，**user 12** 隔离档；宿主 `5.2.0-pre.9-debug`（协议 1.38.0），插件 `cn.swust.campus-v2` 0.1.106 → 0.1.107（QA 钥 `ed25519:759620ace4be14e0` 签名，仅本地验收）。
> 数据：全程 `install -r` + 插件「信任并更新」，未卸载、未清数据；`vault.sbk` 未被触碰。

## 1. 两处缺陷与根因

| 缺陷 | 根因 | 归属 |
| --- | --- | --- |
| 新教务卡「部分成功」下方约 200px 空白 | 卡内 4 条 `when`（syncing / failed / offline / needsLogin）在 `partial` 状态一条都不命中，但宿主列布局给每条**未命中分支照发一份 `gap`**，4×8dp + 面板内距 12dp = 51dp，dpr≈3.4 → **207 设备 px**，与截图 `y≈856 → y≈1063` 逐像素吻合 | 宿主（`_gapColumn`） |
| 实验教务卡错误文案出现两次 | `switchRow.subtitle` 与 danger 提示块同读 `*StatusDetail` | 插件（views） |

同时确认宿主会把「子节点全空」的 panel 连边框底色一起画出来（只留一块空底色），一并加保护。

## 2. 改动

**宿主**（[declarative_page.dart](</C:/Users/876762330/Desktop/projects/gridnova-campus/lib/plugins/runtime/declarative_page.dart>)）：`SizedBox.shrink` 视为「这里什么都没有」——列布局跳过它且不领 `gap`；`panel` 子节点全空时整块不渲染。回归 [declarative_v2_panel_blank_content_test.dart](</C:/Users/876762330/Desktop/projects/gridnova-campus/test/declarative_v2_panel_blank_content_test.dart>)。

**插件 0.1.107**（views-only，`flows.json` 与 0.1.106 逐字节相同）：

1. 三张源卡删除 `switchRow.subtitle`（重复来源）；
2. 新增 `partial` 提示块「最近错误 · 部分数据未获取」+ 详情（此前 partial 无正文）；
3. `none` / `success` 各补一行 caption 详情（`maxLines: 2`），把原来只靠副标题承载的摘要保留下来。

最终结构三卡一致：`switchRow`（无 subtitle）→ `when none` → `when success` → `when syncing` → `when failed/offline/needsLogin` → `when partial`。文案口径：**任何状态详情只出现一次**（有提示块时在块内，none/success 在正文行，syncing 只显示进度条）。

## 3. 逐状态实测高度（真实 0.1.107 视图，widget 层）

| 状态 | 修复前 | 修复后 | 卡底到最后一个可见内容的多余留白 |
| --- | --- | --- | --- |
| partial | 106dp（只剩标题，51dp 死空） | 153dp | 0（13dp = 内距 12 + 边框 1） |
| failed | 183dp | 159dp | 0（22dp = 内距 12 + 块内距 10） |
| offline / needsLogin | 177 / 189dp | 153dp | 0（24dp = 内距 12 + 块内距 8 + 边框） |
| syncing | 137dp | 113dp | — |
| success / none | 106dp（51dp 死空） | 116dp（有详情行） | — |

## 4. 设备复验（user12）

| 场景 | 结果 | 截图 |
| --- | --- | --- |
| success / none | 三卡均为「标题 + 状态标签 + 一行详情」，无空白；详情底 → 下一卡标题 134px（≈39.5dp，理论 34dp + 行盒），此前同状态为 207px | `build/ui-audit/r15-fixed-sources.png` |
| failed | 三卡均为「标题 + 同步失败 + 一块提示」，`最近错误 · 同步未完成` 与详情**各一次**，无重复副标题；详情底 → 下一卡标题 163px | `build/ui-audit/r15-failed-state.png` |

复现 failed 态的方法：把插件持久状态里的 `state_jwglxt/state_aexp/state_matrix` 临时改为 `failed`，重启进程后打开「登录与同步」；看完已用备份还原（还原后三卡回到「同步成功」，见同轮 `settings` 复查）。**partial 态在设备上无法离线复现**——它只能由一次真实同步的批次结果触发，登录需要短信验证码；该状态由第 3 节的 widget 实测覆盖。

## 5. 门禁

`flutter analyze --no-pub lib test tool` 无问题 · `flutter test --no-pub` **1671/1671** · `dart format` 0 变更 · `plugin_sdk validate 0.1.107` VALID · `verify_v2_0_1_107_parity` **11/11** · `build_v2_0_1_107.py --check` 幂等 · `validate_repo` / `validate_v2_chain 0.1.106..0.1.107` 通过。

## 6. 未做与已知

- `flows.json` 本轮零改动：`refreshSources` 已 127/128 步，宿主上限 128，算「按状态置空副标题」需要每源 +5 步会直接触发 `FLOW_INVALID`；要恢复流程侧算副标题，得先抬步数上限或拆子流程。
- `none` / `success` 卡比 0.1.106 高约 10dp（详情从 10.5px 副标题变 12.5px caption、可折 2 行），换取长摘要不被截断。
- 空字符串文本仍算「有内容」（宿主保护只认零尺寸占位）：本地 detail 存储为空时 `none`/`success` 会留 8dp 间隙，属极端情况。
- 插件仍是 QA 签名，`catalog.json` 未登记 0.1.107，正式发布需发布私钥签名并登记。
