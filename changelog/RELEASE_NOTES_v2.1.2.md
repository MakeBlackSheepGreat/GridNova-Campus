# 格新校园 v2.1.2

> 西南科技大学本地校园管理中心。以课表为中心，辐射成绩、考试、实验安排。
> 纯本地存储，无云端、无遥测、无广告。

这一版修课表格子的两个显示问题。

---

## 一、考试格子的宽度与课程格子不一致

### 现象

考试格子比课程格子窄，左右两边缩进更多，和课程格子对不齐。

### 原因

两处用的是**两套写死的参数**：

```dart
// 课程块
final gap = state.columnGap;          // 用户可配
final left = (day-1) * colWidth + gap;
final width = colWidth - gap * 2;

// 考试块（写死 1 / 2）
left: (day-1) * colWidth + 1,
width: colWidth - 2,
```

`columnGap` 默认比 1 大，所以课程格子更窄；但考试格子写死 1，反而更宽——两者必然对不齐。

### 修复

考试块改用与课程块完全相同的 `columnGap`：

```dart
final gap = state.columnGap;
left: (day - 1) * colWidth + gap,
width: colWidth - gap * 2,
```

---

## 二、考试格子的高度不一致且溢出

### 现象

考试格子高度和课程格子对不上，内容（尤其课程名较长时）会溢出到格子外面。

### 原因（三处）

**1. 高度少了 2px**

```dart
// 课程块
top: top, height: bottom - top

// 考试块
top: top + 1, height: bottom - top - 2
```

**2. 缺了内层 Padding**

课程块外层包了 `Padding(all: 1.5)`，考试块没有——内容直接顶到边框。

**3. 角标是固定高度，格子矮时挤爆**

`ExamBlock` 内部是 `Center` + `Column(mainAxisSize: min)`，角标（「考试」标签）占固定高度。格子只有一节课高时，角标 + 课程名 + 地点加起来超过可用高度，直接溢出。

### 修复

**统一定位与留白**：

```dart
top: top,
height: bottom - top,
child: Padding(padding: EdgeInsets.all(1.5), child: ExamBlock(...)),
```

**角标自适应**：格子高度不足 56px 时隐藏角标，只留课程名与地点。

```dart
final showBadge = c.maxHeight >= 56;
```

同时把角标的固定高度计入行数计算，避免再挤爆。

**内层留白对齐**：考试块从 `(4,2,4,2)` 改为 `(4,2,2,2)`，与课程块一致。

---

## 三、考试块补齐参数

之前 `ExamBlock` 的调用只传了 `exam` 和 `onTap`，字号、透明度、边框宽度全用默认值——和课程格子是两套。

现在传入与课程块相同的参数：

```dart
nameFontSize: state.courseFontSize,
locationFontSize: state.locationFontSize,
opacity: state.cardOpacity,
borderWidth: state.cardBorderWidth,
centerContent: state.centerCardContent,
```

**唯一的区别只剩「考试」角标**——这是有意的：角标居中置顶，其余完全一致。

---

## 现在两种格子的参数对照

| 参数 | 课程格子 | 考试格子 |
|---|---|---|
| left | `(day-1)*colWidth + gap` | 相同 |
| width | `colWidth - gap*2` | 相同 |
| top | `top` | 相同 |
| height | `bottom - top` | 相同 |
| 外层 Padding | `all(1.5)` | 相同 |
| 内层 Padding | `(4,2,2,2)` | 相同 |
| 字号推导 | `nameScale` 按宽度缩放 | 相同 |
| 透明度 / 边框 | 用户设置 | 相同 |
| 角标 | 无 | **「考试」居中置顶** |

---

## 升级说明

**从 v2.1.1 起签名已固定**，这一版可以直接覆盖安装，不需要卸载。

如果你装的是 v2.0.0 或 v2.1.0 的早期包，仍需先卸载一次。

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
