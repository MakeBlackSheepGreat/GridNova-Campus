# 构建笔记（本机环境实测）

这份文档记录「在这台机器上把 APK 构建出来」踩到的全部环境问题。
换机器或换网络时，症状可能不同，但排查顺序是通用的。

---

## 最终可用的构建命令

```powershell
$env:JAVA_HOME = 'C:\Users\876762330\.jdks\jdk-21.0.11+10'
$env:FLUTTER_STORAGE_BASE_URL = 'https://storage.flutter-io.cn'
flutter build apk --release --target-platform android-arm64
```

产物：`build/app/outputs/flutter-apk/app-release.apk`

体积随构建选项变化很大：

| 配置 | 体积 |
| --- | --- |
| `--target-platform android-arm64`（单架构，无混淆） | 21.4 MB |
| 同上 + R8 混淆与资源裁剪 | 18.5 MB |
| 三合一 `android-arm,android-arm64,android-x64` | ~52 MB |

要出最小包：`flutter build apk --release --target-platform android-arm64`
（R8 已在 `build.gradle.kts` 里默认开启）

四个关键前提，缺一个都会失败：

| 前提 | 说明 |
| --- | --- |
| JDK 17–24 | Gradle 8.14.3 不支持 JDK 25，本机用 `.jdks\jdk-21.0.11+10` |
| `~/.gradle/init.d/mirrors.gradle.kts` | 覆盖 Flutter 内部 build 的仓库配置 |
| NDK `28.2.13676358` 真实存在 | AGP 需要它来 strip 引擎的 `.so` |
| `FLUTTER_STORAGE_BASE_URL` 指向国内镜像 | 引擎 AAR 从 `storage.googleapis.com` 下载会被 reset |

---

## 逐个问题与症状

### 1. `maven.google.com` 完全不可达

**症状**：Gradle 长时间无任何输出，CPU 不涨，`~/.gradle/caches` 没有新写入。看起来像死锁。

**排查**：

```powershell
curl.exe --noproxy '*' -s -o NUL -m 20 -w '%{http_code} %{time_total}s' `
  https://maven.google.com/com/android/tools/build/gradle/8.11.1/gradle-8.11.1.pom
# => 000 20.01s   （建连后无响应）
```

对比 `dl.google.com/dl/android/maven2/` 同一构件：`200 0.5s`。

**修法**：`settings.gradle.kts` 与 `build.gradle.kts` 里**不要写 `google()`**，
改用 `maven.aliyun.com/repository/google` + `dl.google.com/dl/android/maven2/`。

### 2. Flutter 内部 build 覆盖项目级仓库配置

**症状**：项目里已经去掉 `google()`，仍然卡住。

**原因**：`includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")` 是一个独立 build，
它的 `settings.gradle.kts` 写死了 `google() + mavenCentral()`，项目级配置管不到它。

**修法**：全局 init script `~/.gradle/init.d/mirrors.gradle.kts`，用 `beforeSettings` 重写：

```kotlin
beforeSettings {
    pluginManagement { repositories { clear(); /* 镜像 */ } }
    dependencyResolutionManagement { repositories { clear(); /* 镜像 */ } }
}
```

`beforeSettings` 对普通 build 和 included build 都生效。

### 3. `plugins.gradle.org` 的 303 跳到慢速源

**症状**：日志出现
`Downloading https://plugins.gradle.org/m2/.../kotlin-compiler-embeddable-2.0.21.jar`
之后长时间不动。

**原因**：该地址 303 重定向到 `repo.maven.apache.org`，国内单线程约 0.1 MB/s，
而这个包有 50 MB。

**修法**：不要 `gradlePluginPortal()`，交给阿里云镜像。

### 4. IPv6 黑洞

**症状**：连接建立后一直读不到数据（jstack 显示 `SSLSocketInputRecord.readFully`）。

**原因**：`dl.google.com` / `repo.maven.apache.org` / `storage.googleapis.com`
都有 AAAA 记录，但本机只有 Tailscale 的 ULA 地址、没有公网 IPv6 路由。
Java 默认 `preferIPv6Addresses=true`，会先试 IPv6。

**修法**：`gradle.properties` 的 `org.gradle.jvmargs` 加 `-Djava.net.preferIPv4Stack=true`。

### 5. NDK 版本（最曲折的一个）

**症状**：`Preparing "Install NDK (Side by side) 27.0.12077973"`，随后开始下载 1 GB+。

现象会随配置变化：删掉 `ndkVersion` 时 AGP 要 27.0.12077973；
用 `flutter.ndkVersion` 时 Flutter 要 28.2.13676358；
原因是 `jni` 插件（Flutter 新版插件的传递依赖）要求 28.2.13676358。

**为什么必须有 NDK**：本项目没有 C/C++ 代码，但 AGP 需要 NDK 的 `strip` 工具
来处理 Flutter 引擎的 `libflutter.so`。Flutter 甚至专门放了一个**空的 CMakeLists.txt**
（`flutter_tools/gradle/src/main/scripts/CMakeLists.txt`）来"骗" AGP 去下载 NDK，
文件里的注释原文：

> Empty file to trick the Android Gradle Plugin to download the NDK. This is because AGP
> requires the NDK in order to strip debug symbols from native libraries...

**注意**：伪造一个只有 `source.properties` 的空 NDK 目录**不行**——AGP 会真的去跑 CMake，
然后报 `Could not find toolchain file: ...\build\cmake\android.toolchain.cmake`。

**修法**：老老实实装完整 NDK，并让 AGP 期望的版本号存在：

```powershell
$sm = "$env:LOCALAPPDATA\Android\Sdk\cmdline-tools\latest\bin\sdkmanager.bat"
$env:JAVA_HOME = 'C:\Users\876762330\.jdks\jdk-21.0.11+10'
& $sm '"ndk;27.0.12077973"'     # 约 1 GB，本机下载约 25 分钟
```

若构建链另有组件要求别的版本（如 28.2.13676358），直接复制一份并改 `source.properties`：

```powershell
robocopy "$ndk\27.0.12077973" "$ndk\28.2.13676358" /E
# 再把 source.properties 里的 Pkg.Revision 改成 28.2.13676358
```

### 6. 引擎 AAR 下载被 reset

**症状**：

```
Could not GET 'https://storage.googleapis.com/download.flutter.io/io/flutter/x86_64_release/...pom'
> Got socket exception during request. It might be caused by SSL misconfiguration
> Connection reset
```

**修法**：`$env:FLUTTER_STORAGE_BASE_URL = 'https://storage.flutter-io.cn'`，
并用 `--target-platform android-arm64` 只构建真机需要的 ABI（顺带省掉 x86_64 的下载）。

**不要**同时设置 `PUB_HOSTED_URL` 为 `https://pub.flutter-io.cn`：
在本机实测会报 `Connection closed before full header was received, uri=//pub.flutter-io.cn%20:443`
（cmd 的 `set X=value && ...` 会把尾部空格带进 URL）。pub.dev 直连是通的，不需要换源。

### 7. namespace 与 MainActivity 包名不一致

**症状**：APK 装上了，点图标闪退。

**原因**：把 `namespace` 从 `cn.gridnova.campus.gridnova_campus` 改成 `cn.gridnova.campus` 时，
`MainActivity.kt` 仍在 `kotlin/cn/swust/black/gridnova_campus/` 且 `package cn.gridnova.campus.gridnova_campus`，
而 manifest 里是 `android:name=".MainActivity"`，会解析成不存在的 `cn.gridnova.campus.MainActivity`。

**修法**：把文件移到 `kotlin/cn/swust/black/MainActivity.kt` 并改 `package cn.gridnova.campus`。

### 8. Gradle daemon 注册表残留

**症状**：`Starting a Gradle Daemon, 6 stopped Daemons could not be reused`，之后无输出。

**修法**：

```powershell
Get-Process java | Stop-Process -Force
.\gradlew.bat --stop
```

必要时加 `--no-daemon`。

### 9. 设备端 adb 通道不稳定（未解决）

**症状**：`adb push` 偶尔极快（33.8 MB/s），但 `adb install` / `pm install` 挂住数分钟；
`adb shell echo` 超时而 `adb shell df` 正常。

**判断**：设备休眠（`dumpsys power` 显示 `mWakefulness=Asleep`）时更明显。
`adb shell input keyevent 224` 可以唤醒，但安装仍然间歇性无响应。

**绕过**：APK 已经完整生成并验证（`aapt dump badging` + `apksigner verify` 均正常），
直接把 `build/app/outputs/flutter-apk/app-release.apk` 拷到手机点击安装即可。

---

## APK 验证结果

```
package: name='cn.gridnova.campus' versionCode='1' versionName='0.1.0'
compileSdkVersion='36'
sdkVersion:'24'  targetSdkVersion:'36'
application-label:'GridNova Campus'
Signer #1 certificate DN: C=US, O=Android, CN=Android Debug

lib/arm64-v8a/libapp.so      6593 KB   ← Dart AOT 编译产物
lib/arm64-v8a/libflutter.so 11053 KB   ← Flutter 引擎
AndroidManifest.xml             7 KB
```

---

## 一次干净的完整构建（从零开始）

```powershell
# 1. 环境
$env:JAVA_HOME = 'C:\Users\876762330\.jdks\jdk-21.0.11+10'
$env:FLUTTER_STORAGE_BASE_URL = 'https://storage.flutter-io.cn'

# 2. 确认 init script 存在
#    ~/.gradle/init.d/mirrors.gradle.kts

# 3. 确认 NDK
Get-ChildItem "$env:LOCALAPPDATA\Android\Sdk\ndk"
# 应有 28.2.13676358 且 build\cmake\android.toolchain.cmake 存在

# 4. 构建
cd C:\Users\876762330\Desktop\projects\GridNova-Campus
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64
```

---

## R8 混淆开启后的报错

**症状**：

```
ERROR: Missing classes detected while running R8.
ERROR: R8: Missing class com.google.android.play.core.splitcompat.SplitCompatApplication
       (referenced from: void io.flutter.embedding.android.FlutterPlayStoreSplitApplication.<init>())
```

**原因**：Flutter 引擎引用了 Play Core 的延迟组件类，但本工程没有引入
`com.google.android.play:core` 依赖。R8 找不到类，默认视为错误。

**解决**：`android/app/proguard-rules.pro` 加两行：

```proguard
-dontwarn com.google.android.play.core.**
-dontwarn io.flutter.embedding.engine.deferredcomponents.**
```

不影响功能：deferred components 只在 Google Play 分模块下发时用到，
本应用不分模块。

---

## Gradle 依赖解析失败

**症状**：

```
Could not resolve org.jetbrains.kotlin:kotlin-stdlib:2.0.21
Gradle threw an error while downloading artifacts from the network
```

**原因**：到 Maven 源的网络抖动。CI 上尤其常见。

**解决**（两层）：

1. 构建命令套重试（CI 里用 `nick-fields/retry`）
2. 仓库顺序：官方源在前，镜像兜底

`android/settings.gradle.kts` 里的顺序要注意——CI runner 在海外，
访问 `dl.google.com` 是直连，走阿里云镜像反而绕远路，镜像超时会拖垮整个解析。
