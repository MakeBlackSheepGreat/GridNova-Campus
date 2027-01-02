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
## 6. 第二轮：课表/设置 双态取证（2027-01-02 12:31–12:33）

| 页面 | 单屏（1140×2442） | 展开（3184×2232） | 截图 |
| --- | --- | --- | --- |
| 课表 | 底部两项导航，周视图收窄、字号未截断 | 左侧竖排图标栏 + 满宽周视图 | `build/p11/02-single.jpeg`、`01-launch.jpeg` |
| 设置 | 整列铺满，分组「插件 / 外观与交互 / 课表与通知」 | 左栏导航 + **居中限宽列**（内容不铺满 3184 宽） | `build/p11/04-settings-single.jpeg`、`05-settings-triple.jpeg` |

**hilog 检查**：`hilog -x` 过滤 `RenderFlex|FATAL|Exception`，仅命中一条与本应用无关的系统 UI 通知（`common_exception` 上报），应用侧 0 命中。

**UI 树能力**：`Emulator.exe -instance "Mate XT2" -uiLayout -a` 会输出带 `id` 与 `bounds` 的控件树（落盘到 `Emulator/deployed/Mate XT2/uiLayout/analysis.md`），可据此按 id 点击（`-click <id>`）、按 bounds 判溢出，比坐标盲点更稳。

### 记录的差异（不判缺陷，待口径确认）

- 设置页「主题」副标题：鸿蒙显示 **默认蓝 · 浅色**，Android 真机显示 **雾蓝 · 浅色**。两处文案不一致，需确认是平台默认主题名不同，还是文案没有统一。

## 7. 仍未覆盖

- 学业 / 综合 / 插件市场列表与详情 / AI / 浏览器工具栏：这些页面要么来自校本插件（本机未装），要么需要进二级页；下一轮先在模拟器上装 0.5.21 再逐页取证。
- 折叠切换后的状态保持：本轮只做了两态各自截图，未做「单屏→展开→单屏」后的滚动位置与选择态对比。
## 8. 第三轮：当前代码的 HAP 打不出来（环境限制，2027-01-02 12:36–12:45）

模拟器上跑的是 **2026-12-22 构建的旧 HAP**（`app.json5` 里 `versionName=5.2.0-pre.4`，versionCode 107）。后果很直接：

| 观察 | 含义 |
| --- | --- |
| 商店能列出 0.5.21（可用插件 · 3） | 市场侧读取 catalog 正常 |
| 点「安装」→ **`安装失败：manifest 含未知字段：features, requestBudget`** | 旧宿主解析器不认识新 manifest 字段，**鸿蒙侧构建落后于主干** |
| 导航只有 课表 / 设置 | 旧构建 + 插件装不上，插件贡献的学业/综合页自然缺席 |

### 重打包尝试（两次，均失败）

```powershell
flutter_ohos\bin\flutter.bat build hap --debug --no-pub
```

```
ClientException with SocketException: ... (OS Error: ... errno = 1225), address = 127.0.0.1
Target dart_build failed: Error: Building native assets failed.
> hvigor ERROR: Failed :entry:default@FlutterTask...
```

失败点是 **native assets**（`pdfium_dart` 的本地构建助手）连接 `127.0.0.1` 被拒（errno 1225），两次复现一致。这是本机沙箱对**本地回环 socket** 的限制，不是代码问题——文件写入是放开的，网络不是。

### 因此 P11 的真实状态

| 项 | 状态 |
| --- | --- |
| 设备（三折叠模拟器） | ✅ 可用，`single`/`triple` 两态可切换 |
| 课表 / 设置 双态取证 | ✅ 已完成（§6） |
| 学业 / 综合 / 插件市场详情 / AI / 浏览器 | ❌ 需要当前代码的 HAP，本机打不出来 |
| 插件在鸿蒙上可用 | ❌ 旧构建装不了 0.5.21 |

**下一步（需要环境放开本地回环 socket，或换一台能构建的机器）**：

1. 在能构建的环境执行 `flutter build hap --debug`，或由 DevEco 打开 `ohos/` 直接 assemble
2. `hdc install` 新 HAP → 商店安装 0.5.21 → 复跑 §7 的逐页双态清单
### 8.1 追加诊断（2027-01-02 12:50）

| 尝试 | 结果 |
| --- | --- |
| `flutter config --no-enable-native-assets` 后重打 | `Package(s) objective_c pdfium_dart require the dart assets feature to be enabled` —— 关不掉 |
| 恢复 `--enable-native-assets` 后 `-v` 重打 | 栈指向 `flutter_tools/.../native_assets.dart:564 _runDartHooks`，`SocketException errno=1225 address=127.0.0.1 port=5xxxx` |

结论：失败发生在 **Dart build hooks 起本地服务**这一步，本机沙箱不允许回环连接，构建侧无法绕过（审批提示在本会话禁用）。配置已恢复为 `enable-native-assets: true`，不影响 Android 构建。
