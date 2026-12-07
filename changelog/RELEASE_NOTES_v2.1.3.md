# 格新校园 v2.1.3

> 西南科技大学本地校园管理中心。以课表为中心，辐射成绩、考试、实验安排。
> 纯本地存储，无云端、无遥测、无广告。

这一版继续修课表排版，三个问题。

---

## 一、课程格子往下一讲溢出

### 现象

第二讲的课程格子会溢出到第三讲的位置，越往右越明显。

### 原因

`buildBlocks` 收到的是**外层估算的宽度**（`contentWidth = 屏宽 - 时间栏`），而 `GridBackground` 用 `Positioned.fill` 铺满**实际渲染宽度**。

两者相差一个右侧留白。格子按稍宽的 `colWidth` 定位，每一列都往右多占一点——累积到第 2、3 讲就能看出溢出。

### 修复

`_WeekPage` 改用 `LayoutBuilder` 量到的真实宽度：

```dart
final realWidth = (box.maxWidth - gutterWidth - kTimetableRightInset)
    .clamp(0.0, 1e6);
```

`buildBlocks` 的签名也改成接受宽度参数，不再依赖外层估算。

---

## 二、考试角标没有置顶

### 现象

「考试」角标只是水平居中了，垂直方向跟着内容一起居中，没有贴着格子顶部。

### 原因

`ExamBlock` 的内容是 `Center` + `Column(mainAxisSize: min)`——`Center` 把整个 `Column` 垂直居中了，角标自然也跟着居中。

### 修复

去掉 `Center`，`Column` 改用 `mainAxisAlignment: start` + `mainAxisSize: max`：

```dart
Column(
  mainAxisAlignment: MainAxisAlignment.start,   // 从顶部开始排
  crossAxisAlignment: CrossAxisAlignment.center, // 角标水平居中
  mainAxisSize: MainAxisSize.max,
  children: [角标, 课程名, 地点],
)
```

现在角标紧贴格子顶部，内容自上而下排列，底部留白。

---

## 三、周日列太靠右、列间距偏大

### 现象

- 周日那一列离屏幕右边缘太近，看起来挤
- 两天之间的距离似乎也大了一点

### 修复

新增右侧留白常量：

```dart
/// 课表右侧留白。
///
/// 周日那一列之前紧贴屏幕边缘，看起来挤。留 2px 让整块课表「透口气」，
/// 同时保证格子不会因为浮点误差被裁掉最后一条边。
const double kTimetableRightInset = 2.0;
```

这块留白从总宽度里扣掉，所以：
- 周日列右边有了空隙（实测距屏幕边缘 11px）
- 列宽略减，两天之间的距离也跟着收了一点

---

## 真机验证结果

截图逐像素测量（720×1612，背景色 `(237,239,242)`）：

| 项 | 课程格子 | 考试格子 | 结论 |
|---|---|---|---|
| 宽度 | 79~80px | 79px | 一致 |
| 高度 | 199px | 199px | 一致 |
| 列宽 | 93px | 93px | 相同 |
| 周日列距右边缘 | — | — | **11px**（原为贴边） |

**角标位置**：放大 3 倍确认，「考试」标签紧贴格子顶部，课程名与地点自上而下排列，无溢出。

---

## 升级说明

**从 v2.1.1 起签名已固定**，这一版可以直接覆盖安装。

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
