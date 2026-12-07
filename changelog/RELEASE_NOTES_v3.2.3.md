# 格新校园 v3.2.3

> 西南科技大学本地校园管理中心。以课表为中心，辐射成绩、考试、实验安排。
> 纯本地存储，无云端、无遥测、无广告。

这一版修「关掉液态玻璃后，很多组件看不清边界」。

---

## 问题

液态玻璃开着时，组件有模糊背景 + 色调 + 边缘高光，边界靠这些撑起来。

一关掉玻璃，卡片和页面背景几乎同色，边界消失——设置页、成绩页、综合页都有这个问题。

---

## 两个根因

### 一、关闭玻璃时根本没有边框

`GlassContainer` 的两条分支不对称：

```dart
// 开启玻璃：有默认边框
final edge = border ?? Border.all(color: glassBorderColor(context));

// 关闭玻璃：直接透传，调用方不传就是 null
if (!enabled) {
  return DecoratedBox(
    decoration: BoxDecoration(
      color: colorScheme.surfaceContainer,
      border: border,        // ← 多数调用方不传 → 没有边框
    ),
  );
}
```

而背景用的 `surfaceContainer` 和页面背景 `surface` 只差一档明度，浅色主题下几乎同色——整块卡片糊在背景里。

**修复**：关闭玻璃时也给默认边框，背景提到 `surfaceContainerHigh`。

### 二、`outline` 色值本身太淡

全项目有 **64 处**用 `AppTheme.outline` 作边框。这个色值原本是给分隔线调的，浅色下是 `#DDE1E8`——放在白底卡片上基本看不见。

| 主题 | 原值 | 新值 |
|---|---|---|
| 浅色 | `#DDE1E8` | `#CBD1DB` |
| 深色 | `#2A2D34` | `#383D47` |
| 浅色 tone | `0.70` | `0.62` |
| 深色 tone | `0.38` | `0.46` |

加深约 20%，64 处边框一次性改善。

---

## 新增

`nonGlassBorderColor(context)`：关闭玻璃时的卡片描边色。

用 `onSurface` 降透明度（浅色 16%、深色 22%），而不是主题的 `outline`——`outline` 是给分隔线用的，这里要的是「能看见一圈线」，取前景色更可靠。

---

## 验证

关闭液态玻璃后逐页检查：

- **设置页**：卡片、分隔线、底栏胶囊边界清晰
- **成绩页**：分段切换、绩点卡、成绩条目边界清晰
- **主题页**：色卡、滑杆容器边界清晰
- **交互页**：所有开关行边界清晰

---

## 升级说明

**从 v2.1.1 起签名已固定**，可以直接覆盖安装。

如果你习惯开着玻璃，这版也有改善——`outline` 加深后，玻璃边缘和分隔线都更清楚。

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
