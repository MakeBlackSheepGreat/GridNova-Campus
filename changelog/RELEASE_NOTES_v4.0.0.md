# 格新校园 v4.0.0

> 原名「西科小格子」。这一版换品牌。

---

## ⚠️ 先说最重要的：这是全新应用

包名从 `cn.swust.black` 改为 `cn.gridnova.campus`。

**包名是应用在系统里的唯一身份**，改了就等于换了一个应用——老版本用户**收不到自动更新**，必须卸载重装。

旧版的本地数据存在 `cn.swust.black` 的私有目录里，新应用读不到。想保留数据的话：

1. 先在旧版里「设置 → 安全 → 导出备份」（明文 JSON）
2. 装新版后「设置 → 安全 → 从备份恢复」

---

## 一、名字

| 项 | 之前 | 现在 |
|---|---|---|
| 中文名 | 西科小格子 | **格新校园** |
| 英文名 | SWUST Black | **GridNova Campus** |
| Android 包名 | `cn.swust.black` | `cn.gridnova.campus` |
| 调试包名 | `cn.swust.black.debug` | `cn.gridnova.campus.debug` |
| Dart 包名 | `swust_black` | `gridnova_campus` |
| GitHub | `SWUST-Black` | `GridNova-Campus` |
| 主类 | `SwustBlackApp` | `GridNovaApp` |

## 二、目录迁移

```
projects/SWUST-Black/  →  projects/gridnova-campus/
```

`.git` 完整迁移，全部 46 个版本的历史都在。

原目录保留未动，确认新版没问题后再删。

## 三、动了什么

### 原生标识

- **Android**：`applicationId` 改 `cn.gridnova.campus`；Kotlin 包路径 `cn/swust/black/` → `cn/gridnova/campus/`，7 个源文件全部迁移并改 `package` 声明
- **iOS**：`PRODUCT_BUNDLE_IDENTIFIER`、`CFBundleDisplayName`（格新校园）、`CFBundleName`
- **macOS**：`PRODUCT_NAME`、`BUNDLE_IDENTIFIER`
- **Windows**：窗口标题的 Unicode 字面量（`\u897F\u79D1...` → `\u683C\u65B0...`）
- **Linux**：`BINARY_NAME`、`APPLICATION_ID`

### 应用内标识

- 通知渠道 ID：`swust_class_reminder` → `gridnova_class_reminder`（三个渠道全部）
- 日历 account：`swust-black@local` → `gridnova-campus@local`
- MethodChannel：`cn.swust.black/platform` → `cn.gridnova.campus/platform`
- 广播 action：`cn.swust.black.DEBUG_RESTORE` → `cn.gridnova.campus.DEBUG_RESTORE`
- SharedPreferences 名：`swust_reminders` → `gridnova_reminders`
- 密钥存储 key：`swust_black.device_key.v1` → `gridnova_campus.device_key.v1`
- .ics PRODID：`-//GridNova-Campus//格新校园//CN`
- 签名 keystore 文件名与别名

### 文件重命名

- `lib/core/swust_time.dart` → `lib/core/campus_time.dart`
- `lib/school/swust_profile.dart` → `lib/school/swust_school.dart`
  （保留 swust 是因为这个文件就是「西南科技大学的学校档案」，不是品牌）

### 文案

- 欢迎页大标题 `SWUST BLACK` → `GRIDNOVA CAMPUS`
- 关于页、设置页、README 全部同步

## 四、没动的

**学校域名必须保留**——那是真实存在的外部地址，改了就连不上了：

- `cas.swust.edu.cn`（统一身份认证）
- `jwxt.swust.edu.cn`（正方教务）
- `matrix.dean.swust.edu.cn`（矩阵教务）
- `sjjx.dean.swust.edu.cn`（实验教务）
- `soa.swust.edu.cn`（一站式大厅）

**历史 changelog 里的旧版本名也没改**——那是对已发布版本的事实记录，改了就不准了。

## 五、测试

211 个测试全过。`flutter analyze` 无问题。

APK 实测：
- `package: name='cn.gridnova.campus.debug'` ✅
- `application-label:'格新校园 Dbg'` ✅
- 应用正常启动，欢迎页显示 `GRIDNOVA CAMPUS` ✅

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

## 数据安全

所有数据存在本机，不上传任何服务器，不采集任何使用数据。

抓取时直连学校系统，不经过第三方服务器。

数据用 AES-256-GCM 加密，密钥托管在系统密钥库。打开应用不需要密码，但把数据文件拷到别的设备也解不开。

---

**作者**：LiteBlackSheep
**协议**：MIT
**项目**：https://github.com/MakeBlackSheepGreat/GridNova-Campus