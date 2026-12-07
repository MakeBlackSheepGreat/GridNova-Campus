# 格新校园 v2.3.0

> 西南科技大学本地校园管理中心。以课表为中心，辐射成绩、考试、实验安排。
> 纯本地存储，无云端、无遥测、无广告。

这一版重做液态玻璃，按 Material 3 Expressive 规范实现，效果终于看得出来了。

---

## 为什么之前看不出来

三个原因叠加，每一个都足以让玻璃失效：

### 1. 背景是纯色

模糊纯色得到的还是纯色。玻璃的价值在于「透出背后有内容」，背景什么都没有，模糊就没意义。

### 2. Scaffold 背景盖住了光斑

`Scaffold.backgroundColor` 是不透明的 `scaffoldBackgroundColor`，它画在 `body` **下面**，把 body 里的渐变层整个盖住了。

### 3. 底栏在 `bottomNavigationBar` 槽位

那个槽位会把 body 的高度压缩到「屏幕 − 底栏」。内容永远到不了底栏下面，玻璃层下面永远是空背景。

---

## 修复

### 动态渐变背景

新增 `AmbientBackground`：在页面底层画四团柔和的色斑（`primary` / `tertiary` / `secondary`），玻璃层叠上去才有东西可模糊。

按 M3E 的动态着色原则，色斑从**语义 token** 取，换主题时背景跟着变——不是硬编码的装饰色。

### Scaffold 改透明

```dart
Scaffold(
  backgroundColor: Colors.transparent,  // 让 body 的光斑透出来
  body: AmbientBackground(...),
)
```

### 底栏改成浮动

从 `bottomNavigationBar` 槽位移到 `Stack` 里：

```dart
body: AmbientBackground(
  child: Stack(
    children: [
      content,                                    // 铺满全屏
      Positioned(bottom: 0, child: navBar),       // 玻璃浮在上面
    ],
  ),
)
```

现在课表网格会延伸到屏幕最底部，底栏玻璃能透出第 11、12 节的网格线。

---

## 按 M3E 规范调的参数

参考 [Android 17 Design Language](https://github.com/libnyanpasu/clash-nyanpasu/blob/c56767d93a7d3f9277baedadcef32e67e0cc5fa8/.agents/skills/m3-expressive-ui/references/android17-and-adaptive.md) 的规范：

| 参数 | 规范值 | 之前 | 现在 |
|---|---|---|---|
| 模糊 | 16~24 | 28（过大，糊成一片） | **20** |
| 色调不透明度 | 72%~86% | 55%（太透，几乎看不见） | **78%** |
| 色调来源 | 语义 token | `surfaceContainerHigh`（灰） | **`surface`**（更接近透明） |
| 边框 | `outlineVariant` 45% | 无 | 有 |

### 边缘高光

按规范加了「外侧高光 + 内侧阴影」两笔：

```dart
// 外圈高光：上边最亮，往下渐弱（光从上方打下来）
canvas.drawRRect(rrect.deflate(0.5), highlightPaint);

// 内阴影：下边更深，制造厚度
canvas.drawRRect(rrect.deflate(1.8), innerPaint);
```

只有模糊的话看起来像磨砂塑料，加上这两笔才有玻璃的质感。

---

## 关闭玻璃 = 省电模式

| | 开启 | 关闭 |
|---|---|---|
| 背景 | 渐变光斑 + 模糊 | 纯色 |
| 底栏 | 半透明浮动 | 不透明 |
| 渲染 | `BackdropFilter` 逐帧模糊 | 纯色填充，无额外开销 |

桌面端（Windows / Linux）自动降级为「半透明无模糊」——保留色调和边缘高光，去掉 CPU 密集的模糊运算。

---

## 效果对比

| | 开启玻璃 | 关闭玻璃 |
|---|---|---|
| 顶部 | 蓝紫渐变光斑 | 纯灰白 |
| 底栏 | 能透出网格线 | 不透明实色 |
| 整体 | 有层次与深度 | 纯平 |

---

## 关于「按规范更浓郁」

规范要求的参数区间是保守的（保证对比度和性能）。这一版在区间内取了偏浓的值：

- 模糊 20（区间中位）
- 不透明度 78%（区间偏上）

如果还想要更浓，到 **主题 → 玻璃质感** 手动调：模糊调到 24、透明度调到 85% 就是上限了。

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
