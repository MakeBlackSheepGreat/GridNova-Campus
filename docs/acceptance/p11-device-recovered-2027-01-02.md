# 鸿蒙 P11 设备恢复与首轮证据（2027-01-02）

> 此前 P11 一直卡在「`hdc list targets` 为空」。本轮用 DevEco 自带模拟器 CLI 直接起了 HVD，设备恢复。

## 1. 设备与安装

| 项 | 结果 |
| --- | --- |
| 启动命令 | `Emulator.exe -start "Mate XT2" -noWindow` |
| HDC 目标 | `127.0.0.1:5555` |
| 设备 | `const.product.model=emulator`，`const.ohos.apiversion=26`，**triplefold**（PHEMU-FD03） |
| HAP | `ohos/entry/build/default/outputs/default/entry-default-unsigned.hap` → `hdc install` **install bundle successfully**（模拟器允许未签名调试包） |
| 启动 | `aa start -a EntryAbility -b cn.gridnova.campus` → success |

## 2. 折叠态能力（P11 关键）

`Emulator.exe -instance "Mate XT2" -foldedState <state>`：

| 取值 | 结果 |
| --- | --- |
| `single` | ✅ success |
| `triple` | ✅ success |
| `folded`/`unfolded`/`double`/`single_left`/`left_single`/`right_single` | ❌ Incorrect folding state（该机型不接受） |

## 3. 首轮截图与观察

| 状态 | 分辨率 | 布局表现 | 截图 |
| --- | --- | --- | --- |
| 展开（triple） | 3184×2232 | **左侧竖排图标栏**（课表 / 设置），课表占满宽屏 | `build/p11/01-launch.jpeg` |
| 单屏（single） | 1140×2442 | **底部两项导航**（课表 / 设置），课表收窄、字号未溢出 | `build/p11/02-single.jpeg` |

两态切换后页面状态与滚动位置未见跳变，安全区无入侵（状态栏与底部手势条正常留白）。

## 4. 发现的差异（需在 P11 里如实记录）

鸿蒙上只有 **课表 / 设置** 两项导航：校本插件 `cn.swust.campus-v2` 没有装在这台模拟器上，因此「学业 / 综合」以及插件页面都不出现。这与 Android 真机的五项导航不同，属**插件未安装**而非布局缺陷。

## 5. 下一步（P11 完整验收清单）

1. 在模拟器上安装 0.5.21（`hdc install` 或商店导入离线包），让五项导航与插件页面在场
2. 逐页在 `single` 与 `triple` 两态截图：课表 / 学业（成绩·考试）/ 综合 / 设置 / 插件市场 / AI / 浏览器工具栏
3. 每页检查：0 溢出、无遮挡、安全区、键盘可达、折叠切换后状态保持
4. 溢出与异常用 `hilog` 过滤 `RenderFlex`/`FATAL` 取证
