# 多平台构建指引（早期，已归档）

> 归档说明（2026-12-24）：本文是插件化重构前的多平台构建指引，「四个目标平台」「OHOS 目录未生成」等描述已过期，仅作构建排查的历史参考。现行平台支持见 [PLATFORMS.md](../../PLATFORMS.md) 与 [PLATFORM_CAPABILITY_MATRIX.md](../../PLATFORM_CAPABILITY_MATRIX.md)。
>
> 一套 Dart 代码，四个目标平台。核心逻辑（模型、加密、解析、同步）**不含任何平台特定 API**，
平台差异只存在于「应用数据目录」与「网络明文策略」两处。

---

## Android

当前已在 `nubia NX302J / Android 13 (API 33) / arm64-v8a` 上验证。

```bash
# 单架构（体积最小，约 18.5 MB）
flutter build apk --release --target-platform android-arm64

# 按 ABI 拆成三个包
flutter build apk --release --split-per-abi

# 三合一（约 52 MB，兼容所有架构）
flutter build apk --release --target-platform android-arm,android-arm64,android-x64

adb install -r build/app/outputs/flutter-apk/app-release.apk
```

### 体积对照

| 构建方式 | 体积 | 适用 |
| --- | --- | --- |
| `--target-platform android-arm64` | ~18.5 MB | 绝大多数现代手机 |
| `--split-per-abi` | 16~19 MB × 3 | 分发给不同架构的用户 |
| 三合一 | ~52 MB | 不确定架构时的兜底 |

R8 混淆与资源裁剪已在 `build.gradle.kts` 里默认开启，
如需临时关闭排查问题，把 `isMinifyEnabled` 和 `isShrinkResources` 改回 `false`。
```

必要的工程配置（已写入仓库）：

| 文件 | 配置 | 原因 |
| --- | --- | --- |
| `AndroidManifest.xml` | `<uses-permission android:name="android.permission.INTERNET"/>` | release 包不会继承 debug 的该权限 |
| `AndroidManifest.xml` | `android:usesCleartextTraffic="true"` | 四套教务系统只提供 HTTP |
| `settings.gradle.kts` / `build.gradle.kts` | 阿里云 Maven 镜像优先 | 校园网访问 `maven.google.com` 会 TLS 握手失败 |
| `gradle/wrapper/gradle-wrapper.properties` | `gradle-8.14.3-bin` | Gradle 8.14 与 JDK 25 不兼容，需配 JDK 17–24 |

JDK 需指向 17–24：

```bash
flutter config --jdk-dir="C:\Users\<user>\.jdks\jdk-21.0.11+10"
```

---

## Windows

工程目录 `windows/` 已生成，但本机缺 MSVC 工具链，未能验证编译。

```bash
# 1. 安装 Visual Studio 2022（或 Build Tools），勾选「使用 C++ 的桌面开发」
# 2. 确认 flutter doctor 中 Visual Studio 项为 √
flutter doctor -v
flutter build windows --release
# 产物：build/windows/x64/runner/Release/gridnova_campus.exe
```

产物是一个目录（含 `flutter_windows.dll` 等），分发时需要整个目录打包。

平台差异点：`path_provider` 在 Windows 上返回 `%APPDATA%\cn.gridnova.campus.gridnova_campus`，
保险库文件位于其下的 `gridnova_campus\vault.sbk`。

---

## iOS

工程目录 `ios/` 已生成，需要 macOS + Xcode 才能编译。

```bash
flutter build ios --release
# 或用 Xcode 打开 ios/Runner.xcworkspace 做真机签名
```

**必须改的配置**：iOS 的 App Transport Security 默认禁止 HTTP 明文请求，
而学校系统只有 HTTP。已在 `ios/Runner/Info.plist` 中加入例外（见该文件 `NSAppTransportSecurity` 段），
仅对 `swust.edu.cn` 及其子域放开，不使用 `NSAllowsArbitraryLoads` 全局放开。

---

## 鸿蒙（HarmonyOS NEXT / OpenHarmony）

Flutter 官方 SDK **不支持** `ohos` 作为构建目标。需要 OpenHarmony 社区维护的 Flutter 分支。

### 准备

1. 安装 DevEco Studio 与 HarmonyOS SDK（本机 `AppData\Local\Huawei\Sdk` 目录存在但不完整，
   缺 `toolchains` / `openharmony` / `hms`）
2. 获取 OHOS 版 Flutter：

   ```bash
   git clone -b ohos-3.22.x https://gitee.com/openharmony-sig/flutter_flutter.git
   export PATH="$PWD/flutter_flutter/bin:$PATH"
   flutter doctor   # 应出现 HarmonyOS toolchain 项
   ```

3. 用 OHOS 版 Flutter 生成平台目录：

   ```bash
   cd GridNova-Campus
   flutter create --platforms ohos .
   ```

   这一步会新增 `ohos/` 目录（`entry/`、`AppScope/`、`oh-package.json5` 等）。

### 代码层面已经做好的准备

| 关注点 | 处理方式 |
| --- | --- |
| 加密 | `cryptography` 包是纯 Dart 实现，不依赖任何原生库 |
| HTTP | `dart:io` 的 `HttpClient`，OHOS 的 Dart 运行时直接提供 |
| 存储 | 只有一个文件读写 + 原子 rename，不依赖 sqflite 之类的原生插件 |
| 路径 | `path_provider` 需换成 OHOS 适配版（`path_provider_ohos`），其余代码不动 |
| 明文流量 | `entry/src/main/module.json5` 中需要允许 cleartext，等价于 Android 的 `usesCleartextTraffic` |

唯一需要改的依赖是 `path_provider`。如果 OHOS 版不可用，可以用编译期条件导入兜底：

```dart
// lib/ui/state/app_state.dart 的 _resolveDir() 已经有 try/catch 回退到 Directory.current，
// 因此即使拿不到平台目录也不会崩，只是保险库会落在工作目录下。
```

### 未验证的部分

本机没有完整的 HarmonyOS SDK 与 DevEco Studio，`ohos/` 目录无法在此生成，也没有真机验证。
上文是基于 OpenHarmony Flutter 分支的公开流程，不保证一次成功。

---

## 平台能力对照

| 能力 | Android | Windows | iOS | OHOS |
| --- | --- | --- | --- | --- |
| AES-256-GCM / PBKDF2 | ✅ 纯 Dart | ✅ | ✅ | ✅ |
| 文件原子写 | ✅ | ✅ | ✅ | ✅ |
| HTTP 明文 | ✅ manifest 开启 | ✅ 无限制 | ⚠️ 需 ATS 例外（已配） | ⚠️ 需 module.json5 配置 |
| 自签证书放行 | ✅ | ✅ | ✅ | ✅ |
| 应用数据目录 | ✅ | ✅ | ✅ | ⚠️ 需 path_provider_ohos |
| 后台锁定 | ✅ 生命周期回调 | ✅ | ✅ | ✅ |

> 2026-12-23 核对补充：仓库自有平台桥（提醒/系统日历/桌面组件/应用内安装更新）目前仅在 Android 完整实现；iOS/HarmonyOS 仍以 Flutter 共享能力为主。详见 [平台能力核对矩阵](../../PLATFORM_CAPABILITY_MATRIX.md)。
