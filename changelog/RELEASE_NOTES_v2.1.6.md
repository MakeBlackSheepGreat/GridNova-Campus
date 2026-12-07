# 格新校园 v2.1.6

> 西南科技大学本地校园管理中心。以课表为中心，辐射成绩、考试、实验安排。
> 纯本地存储，无云端、无遥测、无广告。

这一版修一个**真正**的偏心问题——前两版都没修到根上。

---

## 问题：格子在虚线框内整体偏左

### 前两版为什么没修好

v2.1.3 我改了宽度来源（`contentWidth` → `realWidth`），v2.1.5 我改了 padding 对称和文字居中。

两次都有改善，但**格子相对网格线仍然系统性偏左 1~3px**。因为根因不在这些地方。

### 真正的根因：两个宽度不一致

加了一行日志才看出来：

```
[blocks] totalWidth=324.0  colWidth=46.2857   ← 格子用这个
[grid]   maxWidth=326.0    colWidth=46.5714   ← 网格线用这个
```

**差 2px**，`colWidth` 差 0.29px。

`realWidth` 的计算是：

```dart
realWidth = box.maxWidth - gutterWidth - kTimetableRightInset   // 324
```

但 `GridBackground` 放在 `Expanded` 里：

```dart
Expanded(
  child: SizedBox(
    width: realWidth,   // ← 这个 width 在 Expanded 里不生效
    ...
```

`Expanded` 会把子组件**强制撑满**剩余空间，`SizedBox` 的 `width` 被忽略。所以 `GridBackground` 拿到的是完整宽度 **326**。

结果：
- 格子按 `324/7 = 46.29` 定位
- 网格线按 `326/7 = 46.57` 画

格子永远落在网格线左侧，7 列累积下来就越差越多。

### 修复

把右侧留白从「减宽度」改成「外层 Padding」，让两边用同一个宽度：

```dart
return Padding(
  padding: const EdgeInsets.only(right: kTimetableRightInset),
  child: Row(
    children: [
      SizedBox(width: gutterWidth, ...),   // 时间栏
      Expanded(child: ...),                 // 课表区
    ],
  ),
);
```

`realWidth` 也要减去 `kTimetableRightInset`，因为 `Padding` 让 `Row` 的可用宽度变成了 `maxWidth - inset`：

```dart
final realWidth =
    (box.maxWidth - gutterWidth - kTimetableRightInset).clamp(0.0, 1e6);
```

### 验证

修复后日志：

```
[blocks] totalWidth=324.0  colWidth=46.2857
[grid]   maxWidth=324.0    colWidth=46.2857   ← 完全一致
```

像素测量（四列）：

| 列 | 偏差 |
|---|---|
| 1 | +0.8px |
| 2 | +0.8px |
| 6 | +1.2px |
| 7 | +1.2px |

从之前的 **−1 ~ −3px 系统性偏左**，变成 **+0.8 ~ +1.2px 的统一取整误差**，视觉上不可见。

---

## 前两版的改动仍然保留

- **v2.1.3**：右侧留白 2px、角标置顶
- **v2.1.5**：padding 左右对称、文字水平居中

这些改动本身是对的，只是没触及「两个宽度不一致」这个根因。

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
**协议**：MIT
**项目**：https://github.com/MakeBlackSheepGreat/GridNova-Campus
