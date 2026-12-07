# 格新校园 v2.1.1

> 西南科技大学本地校园管理中心。以课表为中心，辐射成绩、考试、实验安排。
> 纯本地存储，无云端、无遥测、无广告。

这一版只有一件事：**修 bug + 固定签名**。

---

## 一、修复：点「手机号登录」跳到综合页

### 现象

课表页（空态）点「手机号登录」，跳到了「综合」页而不是「数据源」。

### 原因

导航用的 tab 索引写错了：

```
0 课表 | 1 成绩 | 2 考试 | 3 综合 | 4 设置
```

数据源和账号登录都在「设置」页（tab 4），但代码里写的是 `goToTab(3)`。

### 影响范围

这个错误不止一处，全项目共 **5 处**硬编码 `goToTab(3)`：

| 位置 | 场景 |
|---|---|
| 课表页空态「手机号登录」 | 点登录按钮 |
| 课表页空态「去设置数据源」 | 未启用数据源时 |
| 成绩页空态「手机号登录 / 同步」 | 无成绩数据时 |
| 考试页空态「手机号登录 / 同步」 | 无考试安排时 |
| 同步前检查 | 未登录 / 未启用数据源 / 会话过期 |

### 修复

抽成顶层常量，避免以后再写错：

```dart
/// 「设置」页的索引——数据源、账号登录都在这一页。
///
/// tab 顺序：0 课表 / 1 成绩 / 2 考试 / 3 综合 / 4 设置
const int kSettingsTab = 4;
```

5 处调用全部改为 `goToTab(kSettingsTab)`。

---

## 二、修复：安装包签名不固定

### 现象

v2.1 装不上 v2.0，报「签名不一致」。

### 原因

两个版本都用 Android Debug 证书，但**指纹不同**：

| 版本 | SHA-256 |
|---|---|
| v2.0.0 | `a1f58fdd...42ceb8` |
| v2.1.0 | `3947c386...bc8d84e` |

CI 依赖 `secrets.ANDROID_KEYSTORE_BASE64`，但这个 secret **从未配置过**。Gradle 每次构建时在 runner 上临时生成 debug keystore——每台 runner 的随机种子不同，签名就不同。

### 修复

生成一个固定 keystore 提交到仓库（`android/app/gridnova-release.keystore`，有效期 30 年）。

构建优先级：

1. `android/key.properties`（本地覆盖 / fork 自定义）
2. `android/app/gridnova-release.keystore`（仓库内置，默认）
3. 都没有才退回 debug 签名

现在四个架构的签名完全一致：

```
DN: CN=GridNova Campus, OU=LiteBlackSheep, O=GridNova-Campus
SHA-256: d6af08c41f9cec292304c6dbc8154ae018b98a638ec6b6a028d9805b11cdc0ec
```

### 关于安全性

这个 keystore 的密码是公开的，任何人都能拿它签一个「格新校园」。但这不构成风险：

- 不上架商店，不存在「冒充发布」的攻击面
- 应用数据用 AES-256-GCM 加密，密钥在用户设备的系统密钥库里，签名密钥拿不到任何用户数据
- 真正的完整性保障是 Release 的 SHA256 校验

开源分发项目放固定 keystore 是常见做法。

---

## 三、修复：Release 产物没被替换

### 现象

重打 tag 后，Release 正文更新了，但 APK 还是上一次的。

### 原因

workflow 里 `gh release edit` **只更新正文，不替换 asset**。

### 修复

Release 已存在时，先删旧 asset 再传新的：

```bash
gh release view "$TAG" --json assets --jq '.assets[].name' | while read -r name; do
  case "$name" in
    *.apk|*.zip|*.tar.gz)
      gh release delete-asset "$TAG" "$name" --yes || true
      ;;
  esac
done
gh release upload "$TAG" dist/*.apk dist/*.zip dist/*.tar.gz --clobber
```

---

## 四、修复：Release 页面没有更新说明

### 现象

v2.1.0 的 Release 正文只有一段简短的下载表格，看不到任何更新内容。

### 原因

`RELEASE_NOTES_v2.1.0.md` 虽然提交了，但 workflow 里的正文是**硬编码**的，根本没读它。

### 修复

正文改为从仓库读取 `RELEASE_NOTES_<tag>.md`，找不到才退回摘要。

以后发版只需要在仓库里放一个 `RELEASE_NOTES_vX.Y.Z.md`，不用改 workflow。

---

## ⚠️ 升级须知

**如果你装过 v2.0.0 或 v2.1.0 的早期包，这次仍需先卸载一次。**

因为之前的包签名各不相同，而 Android 不允许签名不同的包互相覆盖。

从 **v2.1.1 起签名永久固定**，以后所有版本都能正常覆盖升级。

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

> **Windows / Linux 只有 x64**：Flutter 官方不发布 arm64 的 Linux SDK，也不支持 Linux 交叉编译（`Cross-build from Linux x64 host to Linux arm64 target is not currently supported`）；`build windows` 没有 `--target-platform` 参数。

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
