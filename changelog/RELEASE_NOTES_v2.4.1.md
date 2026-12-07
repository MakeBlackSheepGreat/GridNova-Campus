# 格新校园 v2.4.1

> 西南科技大学本地校园管理中心。以课表为中心，辐射成绩、考试、实验安排。
> 纯本地存储，无云端、无遥测、无广告。

这一版修两个玻璃改造带来的回归问题，并把玻璃铺到整个界面。

---

## 一、11-12 节看不到了

### 现象

改成浮动底栏后，课表最后两节（11、12 讲）被底栏盖住。

### 根因

课表高度是 `LayoutBuilder` 量的：

```dart
final h = ((box.maxHeight - bandGap * 2) / slotCount)...
```

底栏从 `bottomNavigationBar` 槽位移到 `Stack` 里之后，`LayoutBuilder` 拿到的是**全屏高度**——课表按全屏铺满，最后两节自然落到屏幕外被底栏遮住。

之前改的 `bottomNavBudget` 只影响外层估算，实际渲染用的是 `LayoutBuilder`，所以改那个没效果。

### 修复

在 `LayoutBuilder` 里扣掉底栏实际高度：

```dart
double _bottomNavReserved(BuildContext context) {
  final safeBottom = MediaQuery.paddingOf(context).bottom;
  return 112 + safeBottom;
}
```

### 112 是怎么来的

M3 `NavigationBar` 的**内容高度**是 80，但实际渲染还要加上图标上下 padding 和文字标签——在 720×1612 @ 320dpi 的设备上实测底栏物理高 222px = **111 逻辑像素**。

一开始按 80 算，少了 31px，半节被盖住；改成 112 后 12 节全部完整显示。

---

## 二、玻璃只覆盖底栏

### 现象

切换液态玻璃后，只有底栏和弹窗有变化，整个界面看起来没差。

### 修复

把玻璃铺到所有视觉层：

| 位置 | 状态 |
|---|---|
| 顶部 AppBar | 新增 |
| 底部导航栏 | 已有 |
| 成绩统计卡 | 新增 |
| 学分进度卡 | 新增 |
| 每一行成绩 | 新增 |
| 每一张考试卡 | 新增 |
| 每一组设置项 | 新增 |
| 所有弹窗 | 已有 |

现在开玻璃和关玻璃的差异是整屏级别的。

### 卡片的模糊强度

卡片比底栏小，模糊按 `glassBlur × 0.6` 缩放（夹在 8~20 之间）——小面积上过度模糊会让内容看不清。

---

## 三、顺带完成

### 学位课标识

成绩行现在显示蓝色的「学位」标签。

教务系统没有「学位课」字段，按「必修」推断，文案写「学位」而不是「学位课」，避免让人误以为是官方名单。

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
