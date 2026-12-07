# 格新校园 v2.2.1

> 西南科技大学本地校园管理中心。以课表为中心，辐射成绩、考试、实验安排。
> 纯本地存储，无云端、无遥测、无广告。

这一版只修一个问题：**软件内出现了两个不同的版本号**。

---

## 问题

设置页「关于」显示 `v0.1.0`，点进去的弹窗却显示 `v2.2.0`。

同一台设备上看到两个版本号，不知道哪个是真的。

## 原因

版本号散在**三处**，各自独立维护：

| 位置 | 值 | 说明 |
|---|---|---|
| `pubspec.yaml` 的 `version:` | `2.2.0+10` | 真正打进 APK 的 |
| `about_dialog.dart` 的 `kAppVersion` | `'2.2.0'` | 手动同步的常量 |
| `settings_page.dart` | `'v0.1.0'` | **从项目第一天起就没改过** |

前两处因为我每次发版都手动改，还算同步；第三处完全被忘了。

## 修复

新增 `lib/core/app_version.dart`，用 `package_info_plus` 读**运行时**版本——也就是 `pubspec.yaml` 里写的那一个。

```dart
class AppVersion {
  static String get version => _version;      // 2.2.1
  static String get display => 'v$_version';  // v2.2.1
  static String get full => ...;              // v2.2.1 (11)
  static Future<void> load() async { ... }    // 启动时调一次
}
```

两处 UI 都改成读它：

- `settings_page.dart`：`'v0.1.0 · ...'` → `'${AppVersion.display} · ...'`
- `about_dialog.dart`：`'v$kAppVersion · $kAuthor'` → `'${AppVersion.display} · $kAuthor'`

`kAppVersion` 常量删掉了。

## 现在改版本只需要改一处

```yaml
# pubspec.yaml
version: 2.2.1+11
```

软件内两处自动同步，不用再手动改常量。

## 验证

截图确认：

| 位置 | 修复前 | 修复后 |
|---|---|---|
| 设置页「关于」 | `v0.1.0` | `v2.2.1-debug` |
| 「关于」弹窗 | `v2.2.0` | `v2.2.1-debug` |

`-debug` 后缀是 debug 包自带的（`versionNameSuffix`），release 包显示 `v2.2.1`。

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
