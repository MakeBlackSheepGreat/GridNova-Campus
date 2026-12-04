# CI 与发布

工作流定义在 [`.github/workflows/release.yml`](../.github/workflows/release.yml)。

---

## 触发方式

### 打 tag（自动建 Release）

```bash
git tag v0.1.0
git push origin v0.1.0
```

会依次执行：

```
test（analyze + test + 凭证扫描）
  ├── android  → APK
  ├── ios      → 未签名 .app
  ├── windows  → zip
  ├── linux    → tar.gz
  └── macos    → zip
        ↓
     release（汇总全部产物，创建 GitHub Release）
```

`test` 挂了后面五个平台都不会跑，避免浪费构建机时。

### 手动触发（只出 artifact）

仓库页 → Actions → Release → Run workflow。

默认**不创建 Release**，产物只在 Actions 页面的 Artifacts 里。勾选 `upload_release` 才会建。

---

## 产物说明

| 平台 | 文件名 | 说明 |
| --- | --- | --- |
| Android | `xikexiaogezi-<tag>-android.apk` | 直接安装 |
| iOS | `xikexiaogezi-<tag>-ios-unsigned.zip` | **未签名**，需自备证书重签 |
| Windows | `xikexiaogezi-<tag>-windows.zip` | 解压运行 `swust_black.exe` |
| Linux | `xikexiaogezi-<tag>-linux.tar.gz` | 解压运行 `bundle/swust_black` |
| macOS | `xikexiaogezi-<tag>-macos.zip` | 首次打开需在隐私设置里放行 |

### 为什么 iOS 是未签名的

签名需要 Apple 开发者证书（$99/年）和 provisioning profile。CI 上没有这些东西，
所以只能产出未签名包。想装到真机得自己用 Xcode 重签——这是 iOS 的硬性要求，
不是配置遗漏。

---

## Android 签名

默认用 **debug 签名**，包能正常安装使用，但不能上架应用商店。

要出正式签名的包，配置这四个 Secret：

| Secret | 内容 |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | keystore 文件的 base64 |
| `ANDROID_KEY_ALIAS` | 密钥别名 |
| `ANDROID_KEY_PASSWORD` | 密钥口令 |
| `ANDROID_STORE_PASSWORD` | keystore 口令 |

生成 base64：

```bash
# Linux / macOS
base64 -w 0 release.keystore

# Windows PowerShell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("release.keystore"))
```

配置位置：仓库 Settings → Secrets and variables → Actions → New repository secret。

`android/app/build.gradle.kts` 里的逻辑是：`android/key.properties` 存在就用正式签名，
不存在就退回 debug 签名。CI 上有 Secret 时会自动生成这个文件。

---

## 本地复现 CI

```bash
# 和 CI 的 test job 一致
flutter analyze
flutter test
python tools/check_secrets.py --all

# 各平台构建
flutter build apk --release --target-platform android-arm,android-arm64,android-x64
flutter build windows --release
flutter build linux --release
flutter build macos --release
flutter build ios --release --no-codesign
```

---

## 已知限制

**Flutter 版本钉死在 3.41.5**。工作流里写的是固定版本而不是 `stable`，
因为 Flutter 的小版本升级偶尔会引入破坏性变更，锁住版本能让构建可复现。
升级时改 `env.FLUTTER_VERSION`，同时更新本机 SDK。

**Linux 构建需要系统依赖**。工作流里装了 `libgtk-3-dev` 等五个包，
少一个就会在 CMake 阶段失败。

**没有缓存 Gradle 依赖**。首次构建 Android 约 3-5 分钟。
加缓存能快一些，但缓存失效时的排查成本更高，暂时不加。
