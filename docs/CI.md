# CI 与发布

工作流定义在 [`.github/workflows/release.yml`](../.github/workflows/release.yml)。

---

## 触发方式

### 打 tag（自动建 Release）

```bash
git tag v2.0.0
git push origin v2.0.0
```

会依次执行：

```
test（analyze + test + 凭证扫描）
  ├── android  → 4 个 APK（按架构拆分）
  ├── ios      → 未签名 .app
  ├── windows  → zip
  ├── linux    → tar.gz
  ├── macos    → zip
  └── harmonyos → 未签名 arm64 HAP（复用 harmonyos.yml）
        ↓
     release（汇总全部产物，创建 GitHub Release）
       └── atomgit-release（同步发行版说明与全部附件到 AtomGit）
```

`test` 挂了后面六个平台都不会跑，避免浪费构建机时。向 `main` 推送和手动触发会构建全部平台的 artifact，但默认不创建 Release。

### 测试预发布（pre-release）

使用带后缀的标签即可触发完整打包和预发布，例如：

```bash
git tag -a v5.2.0-pre.5 -m "v5.2.0-pre.5 test prerelease"
git push origin v5.2.0-pre.5
```

- 标签名含 `-` 时，GitHub Release 使用 `--prerelease`，AtomGit 镜像同样以 `--prerelease` 创建/编辑发行版。
- 自动更新只读取正式版：GitHub 走 `/releases/latest`（天然排除 prerelease），AtomGit 读取时跳过预发布 tag/状态条目；稳定版用户不会收到测试包。
- 预发布说明文件按 `changelog/RELEASE_NOTES_<tag>.md` 读取，并在正文自动附加各平台下载表。

### 手动触发（只出 artifact）

仓库页 → Actions → Release → Run workflow。

默认**不创建 Release**，产物只在 Actions 页面的 Artifacts 里。勾选 `upload_release` 才会建。

### 同步发行版到 AtomGit

标签触发时，`release` 成功后会运行 `atomgit-release`：安装 `ag-cli`，用 `ATOMGIT_TOKEN` 登录，在 AtomGit 仓库创建或更新同名 Release，并并行上传 APK、ZIP、tar.gz、IPA、HAP 附件，最后逐项汇总退出码和日志。正文直接读取刚生成的 GitHub Release 正文。

- 需要在 GitHub 仓库 Secrets 中配置 `ATOMGIT_TOKEN`：AtomGit 私人令牌，具备目标仓库写权限。缺少时该任务显式失败，不会静默跳过。
- 标签需要已存在于 AtomGit。本地应使用包含 AtomGit 的 `origin` 多推送地址，并在发版时执行 `git push origin --tags` 或单独推送该标签。
- 发布流水线只同步 Git 标签、Release 说明与附件；Issues、PR、Wiki 等平台数据不在同步范围。

---

## 产物说明

### Android：按架构拆分

不再出三合一 APK。三合一会把 arm / arm64 / x64 三套 Flutter 引擎都塞进去，
体积约是单架构的 3 倍。

| 文件名 | 体积 | 适用 |
| --- | --- | --- |
| `xikexiaogezi-<tag>-android-arm64-v8a.apk` | ~18 MB | **推荐**，绝大多数手机 |
| `xikexiaogezi-<tag>-android-armeabi-v7a.apk` | ~16 MB | 老机型（32 位） |
| `xikexiaogezi-<tag>-android-x86_64.apk` | ~19 MB | 模拟器 / x86 平板 |
| `xikexiaogezi-<tag>-android-universal.apk` | ~52 MB | 分不清架构时的兜底 |

用 `--split-per-abi` 生成前三个，再单独构建一次 universal。
注意顺序：`--split-per-abi` 会覆盖 `app-release.apk`，
所以 universal 必须在 split 之后重新构建。

### 其他平台

| 平台 | 文件名 | 说明 |
| --- | --- | --- |
| iOS | `xikexiaogezi-<tag>-ios-unsigned.zip` | **未签名**，需自备证书重签 |
| Windows | `xikexiaogezi-<tag>-windows.zip` | 解压运行 `gridnova_campus.exe` |
| Linux | `xikexiaogezi-<tag>-linux.tar.gz` | 解压运行 `bundle/gridnova_campus` |
| macOS | `xikexiaogezi-<tag>-macos.zip` | 首次打开需在隐私设置里放行 |
| HarmonyOS | `gridnova-campus-<tag>-harmonyos-arm64-unsigned.hap` | **未签名** arm64 HAP；由 `harmonyos.yml` 使用 CPF Flutter OHOS + HarmonyOS 命令行工具构建，需用发布证书签名后安装 |

鸿蒙端与其余平台共用 `test` 质量门：`release.yml` 的 `harmonyos` 任务通过 `workflow_call` 复用 `harmonyos.yml`，构建结果上传为 `harmonyos-hap`，随后由 Release 汇总到 `dist` 并同步到 AtomGit。

### 为什么 iOS 是未签名的

签名需要 Apple 开发者证书（$99/年）和 provisioning profile。CI 上没有这些东西，
所以只能产出未签名包。想装到真机得自己用 Xcode 重签——这是 iOS 的硬性要求，
不是配置遗漏。

---

## 体积优化

v2.0 相比 v0.1 的 APK 体积减少了约 65%（52 MB → 18 MB），靠两件事：

### 1. 按架构拆包

见上。用户只下载自己架构的那一份。

### 2. 开启 R8 混淆与资源裁剪

`android/app/build.gradle.kts`：

```kotlin
isMinifyEnabled = true
isShrinkResources = true
proguardFiles(
    getDefaultProguardFile("proguard-android-optimize.txt"),
    "proguard-rules.pro",
)
```

单 arm64 包从 21.4 MB 降到 18.5 MB（-13.5%）。

**开启 R8 时会遇到的坑**：Flutter 引擎引用了 Play Core 的延迟组件
（`com.google.android.play.core.splitcompat.*`），但本工程没有引入该依赖，
R8 找不到类会直接失败：

```
ERROR: Missing classes detected while running R8.
ERROR: R8: Missing class com.google.android.play.core.splitcompat.SplitCompatApplication
```

在 `proguard-rules.pro` 里加 `-dontwarn` 解决：

```proguard
-dontwarn com.google.android.play.core.**
-dontwarn io.flutter.embedding.engine.deferredcomponents.**
```

这不影响功能：deferred components 只在 Google Play 分模块下发时用到，
我们不分模块，相关代码永远不会执行。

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

## Gradle 依赖下载失败

CI 上偶尔会看到：

```
Could not resolve org.jetbrains.kotlin:kotlin-stdlib:2.0.21
Gradle threw an error while downloading artifacts from the network
```

这是 runner 到 Maven 源的**瞬时抖动**，不是配置错误。两层防护：

### 1. 构建步骤带重试

两个 `flutter build apk` 步骤套了 `nick-fields/retry`，最多 3 次。
这类抖动重试基本都能过。

### 2. 仓库顺序：官方源优先，镜像兜底

`android/settings.gradle.kts` 里的顺序是：

```kotlin
maven { url = uri("https://dl.google.com/dl/android/maven2/") }
mavenCentral()
maven { url = uri("https://maven.aliyun.com/repository/google") }
maven { url = uri("https://maven.aliyun.com/repository/gradle-plugin") }
maven { url = uri("https://maven.aliyun.com/repository/public") }
```

**为什么官方源在前**：CI runner 在海外，访问 `dl.google.com` 和 Maven Central
是直连；而阿里云镜像对它反而是绕远路，镜像一超时就会拖垮整个解析。
本地在国内，官方源走不通时自动落到镜像。

---

## 本地复现 CI

```bash
# 和 CI 的 test job 一致
flutter analyze
flutter test
python tools/check_secrets.py --all

# Android（按架构拆分）
flutter build apk --release --split-per-abi

# Android（通用包）
flutter build apk --release --target-platform android-arm,android-arm64,android-x64

# 其他平台
flutter build windows --release
flutter build linux --release
flutter build macos --release
flutter build ios --release --no-codesign
```

---

## 已知限制

**Flutter 版本钉死在 3.44.9（Dart 3.12.2）**。工作流里写的是固定版本而不是 `stable`，
因为 Flutter 的小版本升级偶尔会引入破坏性变更，锁住版本能让构建可复现。
升级时改 `env.FLUTTER_VERSION`，同时更新本机 SDK。`webview_flutter_windows 1.3.2`
要求 Dart >= 3.12.0，因此旧的 3.41.5 / Dart 3.11.3 已不再满足依赖约束。

**macOS 任务显式使用 CocoaPods**。Flutter 3.44 默认启用 Swift Package Manager 自动迁移，而当前 macOS 工程仍使用自定义 Podfile；工作流在 macOS 构建前执行 `flutter config --no-enable-swift-package-manager`，避免自动迁移与 Podfile.lock 校验冲突。

**Linux 构建需要系统依赖**。工作流里装了 `libgtk-3-dev`、`libsecret-1-dev`
等七个包，少一个就会在 CMake 阶段失败。其中 `libsecret-1-dev` 是
`flutter_secure_storage_linux` 的硬依赖。

**没有缓存 Gradle 依赖**。首次构建 Android 约 3-5 分钟。
加缓存能快一些，但缓存失效时的排查成本更高，暂时不加。
## 插件链校验（`plugin-chain` 任务）

`release.yml` 里新增 `plugin-chain`，它和 `analyze`/`flutter-test`/`dart-package`/`android-jvm` 一起作为 `test` 聚合的前置：任何一项挂了，后面的平台构建都不会跑。

它守的是「用户装到的插件还能不能跑」，三件事都在这里做：

| 步骤 | 命令 | 守什么 |
| --- | --- | --- |
| 目录与签名 | `python third_party/swust_plugins_repo/tools/validate_repo.py` | catalog 收录的版本必须有制品与签名，字段与 schema 一致 |
| 版本链推导 | `python third_party/swust_plugins_repo/tools/validate_v2_chain.py --allow-regression --from 0.4.0` | 每个版本有验证器、生成脚本可复现、hostRange 与当前宿主协议匹配、分支改动不回退 |
| 链头可解析 | `flutter test --no-pub third_party/swust_plugins_repo/tools/verify_v2_0_5_20_artifact.dart` | 当前链头的 manifest/views/flows 能被宿主解析器接受，action 不悬空 |
| 发版链路彩排 | `dart run tool/plugin_sdk.dart keygen --out build/ci-release-key` + `release_plugin.ps1 -Rehearse` | 现场生成临时密钥，走完 校验→签名→离线包→改 catalog→仓库校验；证明链路可用，且不涉及真实私钥 |
| 测试模式无副作用 | `verify_no_side_effects.ps1` | 依次跑 `-DryRun`/`-OutDir`/`-Rehearse`，断言插件仓 `git status` 与跑之前一致（曾两次把 catalog 写进真实仓库） |

从 `0.4.0` 起算的原因：0.3.x 及更早的目录在各自发布时已验收并冻结，历史目录不再补生成脚本与验证器（口径写在脚本 `--help` 里）。

本地等价命令（提交前自查用）：

```bash
python third_party/swust_plugins_repo/tools/validate_repo.py
python third_party/swust_plugins_repo/tools/validate_v2_chain.py --allow-regression --from 0.4.0
flutter test --no-pub third_party/swust_plugins_repo/tools/verify_v2_0_5_20_artifact.dart
```
