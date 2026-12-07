# 格新校园 v2.2.3

> 西南科技大学本地校园管理中心。以课表为中心，辐射成绩、考试、实验安排。
> 纯本地存储，无云端、无遥测、无广告。

这一版修三个「设置不生效」的 bug，并压缩成绩页的空白。

---

## 一、自定义主题预览不生效

### 现象

主题页调好色相 / 饱和度 / 明度，点「预览」没有任何变化。

### 原因

`AppTheme` 的颜色是**静态字段**，只有 `main.dart` 的 `Consumer` 重建时才会重新执行 `AppTheme.apply()`。

预览按钮的逻辑是：

```dart
void _preview() {
  activeCustomTheme = CustomThemeStyle(...);  // 改了全局变量
  setState(() {});                            // 只重建本页
}
```

`setState` 只重建 `ThemePage` 内部，**不会触发上层 `Consumer`**——所以静态字段没被重算，界面自然不变。

### 修复

新增 `AppState.refreshTheme()`：

```dart
void refreshTheme() {
  notifyListeners();
}
```

预览时调它，主动通知上层重建：

```dart
void _preview() {
  activeCustomTheme = CustomThemeStyle(...);
  setState(() {});
  context.read<AppState>().refreshTheme();  // ← 关键
}
```

**验证**：拖色相到 63°（黄绿）→ 点预览 → 整个页面从玫红切换成黄绿调，色卡边框、按钮文字、滑杆全部跟着变。

---

## 二、预测性返回手势失效

### 现象

交互页开了「预测性返回手势」，但返回时看不到跟手的预览动画。

### 原因

`_transitions()` 完全忽略了 `predictiveBack` 参数：

```dart
static PageTransitionsTheme? _transitions(bool predictiveBack) {
  if (pageTransition == 'default') return null;
  final builder = switch (pageTransition) { ... };
  return PageTransitionsTheme(builders: {
    TargetPlatform.android: builder,   // ← 不管 predictiveBack 是什么
    ...
  });
}
```

### 为什么这两者冲突

Android 的预测性返回是**系统级手势**：它需要在手势进行中实时拿到路由的「预览」，这个预览由平台默认的 `PredictiveBackPageTransitionsBuilder` 提供。

一旦换成自定义 builder，系统接管不到，手势直接失效。

### 修复

**开了预测性返回 → Android 用平台默认，其它平台仍用自定义**：

```dart
return PageTransitionsTheme(builders: {
  TargetPlatform.android: predictiveBack
      ? const PredictiveBackPageTransitionsBuilder()
      : builder,
  TargetPlatform.iOS: builder,
  TargetPlatform.windows: builder,
  TargetPlatform.macOS: builder,
  TargetPlatform.linux: builder,
});
```

代价是：**在 Android 上开了预测性返回，就不能用自定义转场**——这是系统限制，不是取舍。

---

## 三、成绩页空间利用

### 改动

学期选择器从独占一行改为**嵌进统计卡片内部**：

```
┌─────────────────────────────────────┐
│ [📅 全部修读记录 ▾]            [累计]│  ← 原来这行是独立的
│                                     │
│  3.50              必修绩点 3.51    │
│  平均学分绩点      加权平均分 84.9  │
│                    已获学分 57 / 57 │
│  [课程 31] [不及格 0]               │
└─────────────────────────────────────┘
```

省掉一整行 + 上下间距，约 **60px**。

标题「成绩」与卡片之间的空白也一并收紧。

### 之前已经压过的部分

v2.2.2 把搜索框、性质筛选、只看不及格合并成一行，省了约 90px。

这一版继续压，累计省下约 150px 垂直空间。

---

## 四、关于「交互页其他功能不生效」

我逐个核对了交互页的设置项，**这些都已接线**：

| 设置 | 实际生效位置 |
|---|---|
| 液态玻璃 / 模糊 / 透明度 | 底栏 + 4 个弹窗（`GlassContainer`） |
| 边界回弹 | `MaterialApp.scrollBehavior` |
| 长按快捷菜单 | 课程卡片 `onLongPress` |
| 下拉刷新 | 成绩页 / 考试页 `RefreshIndicator` |
| 动画速度 | `scaleDuration()` 全局缩放 |
| 震动强度 | `hapticClick()` → `VibrationEffect` |
| 显示滚动条 | `scrollbarTheme.thickness` |
| 横滑阈值 | 课表翻页判断 |

如果你实测某项仍然无效，麻烦告诉我是哪一项、在哪个页面操作——我针对性排查。

**一个已知限制**：动画速度只影响用了 `scaleDuration()` 的地方（目前是课表翻页和部分转场），不是全应用所有动画。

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
