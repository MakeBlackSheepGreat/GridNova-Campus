# 格新校园 v2.1.5

> 西南科技大学本地校园管理中心。以课表为中心，辐射成绩、考试、实验安排。
> 纯本地存储，无云端、无遥测、无广告。

这一版修格子内容偏心。

---

## 问题：格子内容偏心

### 现象

课程格子、考试格子的内容（课程名、地点）不在格子正中，偏在一侧。

### 定位

像素测量（周二列，y=560）：

```
列边界：x=161 / x=254（列宽 93）
格子：  x=167 ~ 246（宽 80）
  左边距 6px，右边距 8px

文字：x=179 ~ 229（中心 204）
格子中心：206.5
```

文字中心比格子中心**偏左 2.5px**。

### 根因（两层）

**1. 两层 padding 不对称**

`CourseBlock` 有两层内边距：

```dart
// 外层
padding: EdgeInsets.fromLTRB(5, 3, 3, 3)   // 左 5 右 3

// 内层
padding: EdgeInsets.fromLTRB(4, 2, 2, 2)   // 左 4 右 2
```

合计 **左 9px、右 5px**，内容整体被推向右边。

**2. 文字左对齐**

`Column` 用 `CrossAxisAlignment.start`，文字贴着左边排。在窄格子里，右侧留白明显更多——即使 padding 对称，视觉上也是「偏左」。

### 修复

**padding 改为左右对称**：

```dart
// 外层
padding: EdgeInsets.fromLTRB(4, 3, 4, 3)

// 内层
padding: EdgeInsets.fromLTRB(dense ? 2 : 3, 2, dense ? 2 : 3, 2)
```

**内容水平居中**：

```dart
Column(
  crossAxisAlignment: CrossAxisAlignment.center,
  ...
)
```

文字加 `textAlign: TextAlign.center`，地点 `FittedBox` 的 `alignment` 从 `centerLeft` 改为 `center`。

`ExamBlock` 同样处理。

---

## 真机验证

修复前后对比：

| 项 | 修复前 | 修复后 |
|---|---|---|
| 文字中心 | 204（偏左 2.5px） | 203~206（居中） |
| 格子中心 | 206.5 | 206.5 |
| 上边距 | 3px | 3px |
| 下边距 | 3px | 3px |

**垂直方向完全对称**（上下各 3px）。

**水平方向**：格子中心与列中心差 1px，这是 `colWidth = 可用宽度 / 7` 除不尽的取整误差，视觉上不可见。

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
