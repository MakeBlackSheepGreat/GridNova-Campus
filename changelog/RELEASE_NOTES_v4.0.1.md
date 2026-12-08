# 格新校园 v4.0.1

> 原名「西科小格子」。v4.0.0 起更名。

---

## ⚠️ 这是全新应用

包名 `cn.swust.black` → `cn.gridnova.campus`。包名是应用在系统里的唯一身份，改了等于换了一个应用——**老用户收不到自动更新，必须卸载重装**。

旧版数据在 `cn.swust.black` 私有目录里，新版读不到。想保留：

1. 旧版「设置 → 安全 → 导出备份」
2. 新版「设置 → 安全 → 从备份恢复」

---

## 修 v4.0.0 的签名失败

v4.0.0 的 Android CI 挂了：

```
KeytoolException: Failed to read key gridnova-campus from store
"gridnova-release.keystore": keystore password was incorrect
```

原因：我改了 keystore 的**文件名**，顺手把 gradle 里的**别名和口令**也改成了新名字。

但 keystore 是个二进制文件，别名和口令是**创建时烧进去的**，改文件名不会改它们。文件里存的仍然是 `swust-black` / `（口令，已移至 GitHub Secrets）`，gradle 拿着新口令去解旧文件，自然报错。

**修复**：别名和口令还原成文件里的真实值，只保留文件名 `gridnova-release.keystore`。

之所以不重新生成 keystore：换密钥意味着新 APK 和 v2.1.1 之后的版本**无法互相覆盖安装**，等于把签名一致性也一起丢了。keystore 内部那两个字符串属于密钥文件本身，不是品牌。

本地 `flutter build apk --release` 已验证通过（19.5MB，签名正常）。

---

## 品牌迁移内容（v4.0.0 已完成）

| 项 | 之前 | 现在 |
|---|---|---|
| 中文名 | 西科小格子 | **格新校园** |
| 英文名 | SWUST Black | **GridNova Campus** |
| Android 包名 | `cn.swust.black` | `cn.gridnova.campus` |
| Dart 包名 | `swust_black` | `gridnova_campus` |
| GitHub | `SWUST-Black` | `GridNova-Campus` |
| 主类 | `SwustBlackApp` | `GridNovaApp` |

原生标识（Android Kotlin 包路径、iOS bundle、macOS、Windows 窗口标题、Linux app id）、应用内标识（通知渠道、日历 account、MethodChannel、广播 action、SharedPreferences、密钥 key、.ics PRODID）、文案（欢迎页 `GRIDNOVA CAMPUS`、关于页、设置页、README）全部同步。

**没动的**：学校域名（`cas.swust.edu.cn` 等真实外部地址）、历史 changelog 里的旧版本名（对已发布版本的事实记录）。

---

## 测试

211 个测试全过。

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