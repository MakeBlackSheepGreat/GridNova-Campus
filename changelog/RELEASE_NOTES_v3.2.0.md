# 格新校园 v3.2.0

> 西南科技大学本地校园管理中心。以课表为中心，辐射成绩、考试、实验安排。
> 纯本地存储，无云端、无遥测、无广告。

这一版给 AI 加了语音输入，并修掉课表格子的溢出。

---

## 一、AI 语音输入

### 怎么用

点底栏中间的蓝色球 → 输入框右侧有个麦克风 → 点一下开始说，再点停止。

说的话会实时填进输入框并解析：

| 你说 | 结果 |
|---|---|
| 明天下午三点开班会 | 新建日程（明天 15:00–16:00） |
| 下周一上午十点交作业 | 新建日程（下周一 10:00） |
| 下次考试是什么时候 | 查最近考试 |

解析出结果先显示确认卡，点「确认」才写入日历。

### 技术选型

用**系统语音识别**（Android `SpeechRecognizer` / iOS `Speech`），不是云端服务：

- 识别在设备上完成，**音频不出设备**——和「纯本地」的定位一致
- 不需要 API key、不产生流量
- 支持中文（`zh_CN`）

用 `speech_to_text` 包封装，四端（Android/iOS/Windows/macOS）都支持。

### 权限

- Android：`RECORD_AUDIO` + 声明语音识别服务查询
- iOS：`NSSpeechRecognitionUsageDescription` + `NSMicrophoneUsageDescription`

首次点麦克风会弹系统授权。

### 设备不支持时

如果设备没有语音识别服务（部分定制 ROM、模拟器），会显示「这台设备没有语音识别服务，用键盘输入吧」，键盘输入不受影响。

### 关于内置 Needle

你提过内置 Needle。我查了：[Cactus Compute 的 Needle](https://github.com/cactus-compute/needle) 是 26M 参数的工具调用模型，MIT 协议，通过 Cactus 引擎跑在设备上。

**这版还是没接**，原因：

1. 意图空间很小（建日程、查考试），规则解析能 100% 覆盖
2. 接它要在四端各写一遍原生推理桥，收益不抵成本
3. 规则方案零延迟、零内存、完全离线

但架构留好了：`AiCommand.parse()` 是唯一的解析入口，将来换成 Needle 只改这一个函数，UI 层不用动。

语音这一环已经补上——「语音 + 结构化解析」的完整链路通了。

---

## 二、修课表格子溢出

### 问题

部分周次（课名长的）每个格子显示红字「OVERFLOWED BY 12 PIXELS」，还带黄黑条纹。

### 原因

两个叠加因素：

1. **课名行数算多了**：`nameRows` 按格子高度反算，但没考虑「地点放不下」的情况——1 行课名 + 地点也可能超出去
2. **键盘弹出压缩课表**：`Scaffold` 默认 `resizeToAvoidBottomInset: true`，AI 面板一弹键盘，body 被压缩，格子高度骤减，原本放得下的内容就放不下了

### 修复

**a. 地点让位**

先判断放不放得下，放不下就不显示地点——宁可少显示一行，也不能让整个格子错位：

```dart
final locNeeded = hasLoc ? locSize * 1.3 + 3 : 0.0;
final showLoc = hasLoc && constraints.maxHeight - rowH >= locNeeded;
```

**b. 键盘不再压缩课表**

```dart
Scaffold(
  resizeToAvoidBottomInset: false,  // 键盘弹出不压缩 body
  ...
)
```

AI 面板自己用 `viewInsets` 避让键盘，不需要 Scaffold 帮忙。这样课表格子高度恒定，不会因为弹键盘而剧变。

### 走过的弯路

先后试过 `ClipRect` 和 `FittedBox` 兜底，都不对：

- `ClipRect` 只裁剪**绘制**，挡不住布局阶段的 `RenderFlex overflow` 警告
- `FittedBox` 会把长课名**横向缩到看不见**

正确做法是从根源消除压缩，而不是在末端硬裁。

---

## 三、你提的四项（v3.0.0 已完成）

确认一下都在：

| 需求 | 状态 |
|---|---|
| 考试页并入成绩页 | ✅ 成绩页顶部分段切换「成绩 / 考试」 |
| 综合页新增日历二级界面 | ✅ 综合 → 查看完整校历（学期列表 + 月历 + 放假安排 + 我的日程） |
| 底栏中间 AI 精灵球 | ✅ 蓝色渐变呼吸球 |
| 内置 Needle + 语音 | ⚠️ 语音 ✅ / Needle 未接（理由见上） |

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

**AI 完全本地运行**：文字解析走本地规则，语音识别走系统离线服务，输入内容不出设备。

---

**作者**：LiteBlackSheep
**鸣谢**：年少血热 · 旧梦 · 风吹雨
**协议**：MIT
**项目**：https://github.com/MakeBlackSheepGreat/GridNova-Campus
