# 格新校园 v4.0.2

> 原名「西科小格子」。v4.0.0 起更名。

---

## 修产物文件名

v4.0.1 的 Release 产物还叫 `xikexiaogezi-v4.0.1-android-arm64-v8a.apk`——这是「西科小格子」的拼音，最早写进 CI 时留下的。

八处全改成 `gridnova-campus`：

```
gridnova-campus-v4.0.2-android-arm64-v8a.apk
gridnova-campus-v4.0.2-android-armeabi-v7a.apk
gridnova-campus-v4.0.2-android-x86_64.apk
gridnova-campus-v4.0.2-android-universal.apk
gridnova-campus-v4.0.2-ios-unsigned.zip
gridnova-campus-v4.0.2-windows-x64.zip
gridnova-campus-v4.0.2-linux-x64.tar.gz
gridnova-campus-v4.0.2-macos.zip
```

之前几轮替换品牌时漏了这一项——`xikexiaogezi` 是拼音而不是英文标识符，没被匹配到。

---

## ⚠️ 这是全新应用

包名 `cn.swust.black` → `cn.gridnova.campus`。**老用户收不到自动更新，必须卸载重装**。

旧版数据在 `cn.swust.black` 私有目录里，新版读不到。想保留：旧版「设置 → 安全 → 导出备份」→ 新版「设置 → 安全 → 从备份恢复」。

---

## 品牌迁移汇总（v4.0.0 起）

| 项 | 之前 | 现在 |
|---|---|---|
| 中文名 | 西科小格子 | **格新校园** |
| 英文名 | SWUST Black | **GridNova Campus** |
| Android 包名 | `cn.swust.black` | `cn.gridnova.campus` |
| Dart 包名 | `swust_black` | `gridnova_campus` |
| GitHub | `SWUST-Black` | `GridNova-Campus` |
| 产物前缀 | `xikexiaogezi` | `gridnova-campus` |

---

## 测试

211 个测试全过。

---

## 下载

| 平台 | 文件 | 说明 |
|---|---|---|
| Android | `gridnova-campus-*-android-arm64-v8a.apk` | **推荐**。绝大多数手机选这个，体积最小 |
| Android | `gridnova-campus-*-android-armeabi-v7a.apk` | 老机型（32 位）选这个 |
| Android | `gridnova-campus-*-android-x86_64.apk` | 模拟器 / x86 平板选这个 |
| Android | `gridnova-campus-*-android-universal.apk` | 分不清架构就选它，体积最大但一定能跑 |
| iOS | `gridnova-campus-*-ios-unsigned.zip` | **未签名**，需要自备证书重签才能装真机 |
| Windows | `gridnova-campus-*-windows-x64.zip` | 解压后运行 `gridnova_campus.exe` |
| Linux | `gridnova-campus-*-linux-x64.tar.gz` | 解压后运行 `bundle/gridnova_campus` |
| macOS | `gridnova-campus-*-macos.zip` | 首次打开需在「系统设置 → 隐私与安全性」里放行 |

---

## 数据安全

所有数据存在本机，不上传任何服务器，不采集任何使用数据。

抓取时直连学校系统，不经过第三方服务器。

数据用 AES-256-GCM 加密，密钥托管在系统密钥库。打开应用不需要密码，但把数据文件拷到别的设备也解不开。

---

**作者**：LiteBlackSheep
**协议**：MIT
**项目**：https://github.com/MakeBlackSheepGreat/GridNova-Campus