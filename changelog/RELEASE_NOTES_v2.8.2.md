# 格新校园 v2.8.2

> 西南科技大学本地校园管理中心。以课表为中心，辐射成绩、考试、实验安排。
> 纯本地存储，无云端、无遥测、无广告。

这一版修一个影响所有页面的问题：列表最后一项被浮动底栏盖住。

---

## 问题

课表、成绩、考试、综合、设置——每个页面滚到底，**最后一项都被底栏遮掉一截**。

从截图看：考试成绩的「概率论与数理统计」、成绩页的「大学生职业生涯规划」都显示不全。

---

## 原因

底栏用 `Stack + Positioned` 浮在内容上，**不在 Scaffold 的 `bottomNavigationBar` 槽位里**。

那个槽位会自动给 body 让出高度；浮动布局不会——它只是画在上面，内容照旧铺满全屏。

而各页面的底部 padding 只有 32px：

```dart
padding: const EdgeInsets.fromLTRB(16, 8, 16, 32)  // ← 32 太小
```

底栏实际占 112px + 手势条安全区，32px 远远不够。

---

## 修复

在 `breakpoints.dart` 里定义公共常量：

```dart
/// 浮动底栏占的垂直空间。
const double kBottomNavHeight = 112;

/// 列表底部应该留的 padding：底栏 + 手势条 + 余量。
double bottomNavPadding(BuildContext context) =>
    kBottomNavHeight + MediaQuery.paddingOf(context).bottom + 12;
```

四个主 Tab 页面的 `ListView` 都改用这个值：

| 页面 | 之前 | 现在 |
|---|---|---|
| 成绩 | 32 | `bottomNavPadding(context)` ≈ 136 |
| 考试 | 32 | 同上 |
| 综合 | 32 | 同上 |
| 设置 | 40 | 同上 |

课表页不用改——它本来就用 `_bottomNavReserved()` 算可用高度，这次只是把常量统一到同一处。

---

## 112 是怎么来的

M3 `NavigationBar` 的内容高度是 80，但实际渲染还要加上图标上下 padding 和文字标签。在 720×1612 @ 320dpi 的设备上实测底栏物理高 222px = **111 逻辑像素**。

取 112 留 1px 余量。

---

## 验证

- 考试页：最后一场「概率论与数理统计」完整显示
- 成绩页：最后一条「大学生职业生涯规划…」完整显示
- 两者底栏上方都留有余量，不贴边

---

## 一个结构性问题

**浮动底栏需要每个页面自己让位置。**

这是用 `Stack + Positioned` 换来的代价——它让内容能延伸到玻璃层下面（玻璃才有东西可模糊），但布局系统不知道底栏存在。

现在统一用 `bottomNavPadding(context)` 收敛，以后加新页面记得带上。

---

## 升级说明

**从 v2.1.1 起签名已固定**，可以直接覆盖安装。

---

## 下载

| 平台 | 文件 | 说明 |
|---|---|---|
| Android | `*-android-arm64-v8a.apk` | **推荐**。绝大多数手机选这个，体积最小 |
| Android | `*-android-armeabi-v7a.apk` | 老机型（32 位）选这个 |
| Android | `*-android-x86_64.apk` | 模拟器 / x86 平板选这个 |
| Android | `*-android-universal.apk` | 分不清架构就选它，体积最大但一定能跑 |
| iOS | `*-ios-unsigned.zip` | **未签名**，需要自备证书重签才能装真机 |
| Windows | `*-windows-x64.zip` | 解压后运行 `gridnova_campus.exe` |
| Linux | `*-linux-x64.tar.gz` | 解压后运行 `bundle/gridnova_campus` |
| macOS | `*-macos.zip` | 首次打开需在「系统设置 → 隐私与安全性」里放行 |

---

## 校验

下载后可核对 SHA256：

```
sha256sum *
```

---

## 数据安全

所有数据存在本机，不上传任何服务器，不采集任何使用数据。

抓取时直连学校系统，不经过第三方服务器。

数据用 AES-256-GCM 加密，密钥托管在系统密钥库。打开应用不需要密码，但把数据文件拷到别的设备也解不开。

---

**作者**：LiteBlackSheep
**鸣谢**：年少血热 · 旧梦 · 风吹雨
**协议**：MIT
**项目**：https://github.com/MakeBlackSheepGreat/GridNova-Campus
