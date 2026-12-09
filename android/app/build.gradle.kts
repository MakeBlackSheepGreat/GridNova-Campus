plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// ── 签名配置 ──────────────────────────────────────────────────
//
// ## 为什么仓库里直接放了 keystore
//
// 这个应用不上架应用商店，只通过 GitHub Release 分发。
// 签名的作用只有一个：**保证不同版本能用同一个证书**，
// 这样用户才能覆盖安装（Android 不允许签名不同的包互相覆盖）。
//
// 之前 CI 没有配 ANDROID_KEYSTORE_BASE64，Gradle 每次构建都会在
// runner 上临时生成一个 debug keystore——导致 v2.0 和 v2.1 的签名
// 指纹不同（a1f58fdd… vs 3947c386…），v2.1 装不上 v2.0。
//
// 现在把 keystore 直接放进仓库（开源分发项目的常见做法），
// 本地与 CI 都用它，签名永久固定。
//
// ## 安全性说明
//
// 这个 keystore 的密码是公开的，任何人都能拿它签一个「格新校园」。
// 但这不构成风险：
//   - 不上架商店，不存在「冒充发布」的攻击面
//   - 应用数据用 AES-256-GCM 加密，密钥在用户设备的系统密钥库里，
//     签名密钥拿不到任何用户数据
//   - 真正的完整性保障是 GitHub Release 的 SHA256 校验
//
// 如果有人 fork 后自己发版，建议换成自己的 keystore。
import java.util.Properties
import java.io.FileInputStream

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

// 签名材料只从**仓库外**拿：key.properties 或环境变量。
//
// ## 为什么仓库里不再放 keystore
//
// v1 到 v4.11 一直把 gridnova-release.keystore 放在仓库里，口令写在
// 这个文件里。两者都在公开仓库 = 任何人都能签出同证书的 APK，
// 用户分不清真假，装上一个假冒包会直接覆盖正版、不报签名冲突。
//
// 所以这里没有任何「内置证书」的分支：拿不到就一定是 debug 签名，
// 不给任何回退到仓库里那份证书的机会——它已经作废了。

// 构建时打印一次，方便排查「为什么还是 debug 签名」。
println("[signing] key.properties=${keystorePropertiesFile.exists()} " +
        "→ ${if (keystorePropertiesFile.exists()) "release" else "debug"}")

android {
    namespace = "cn.gridnova.campus"
    compileSdk = flutter.compileSdkVersion

    // 显式钉住 NDK 版本，而不是用 flutter.ndkVersion。
    //
    // 本项目没有任何 C/C++ 代码，但 AGP 仍需要 NDK 的 strip 工具来处理 Flutter 引擎的 .so，
    // 因此构建链上确实会用到 NDK。用 flutter.ndkVersion 会让 Flutter 去要求它内置的
    // 版本（如 28.2.13676358），在慢速网络下会触发 1GB 级别的额外下载。
    // 固定成本机已安装版本，构建即可稳定复现。
    ndkVersion = "28.2.13676358"

    // Needle 的 JNI 桥。
    //
    // Needle 只发静态库 libneedle.a，运行时没有可 dlopen 的 .so，
    // 所以 Dart FFI 那条路走不通。这里把它链进一个自己写的 .so，
    // Flutter 侧通过 MethodChannel 调用。
    externalNativeBuild {
        cmake {
            path = file("src/main/cpp/CMakeLists.txt")
            version = "3.22.1"
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "cn.gridnova.campus"
        // Needle 只提供 arm64-v8a 的静态库，其他 ABI 链接会失败
        // （ld.lld: incompatible with armelf_linux_eabi）。
        ndk {
            abiFilters.clear()
            abiFilters.add("arm64-v8a")
        }
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        // 只有一种来源：key.properties。
        //
        // CI 会在构建前把 secrets 里的证书解码出来、生成这个文件；
        // 本地就自己写一份（已被 gitignore）。没有它就走 debug 签名。
        if (keystorePropertiesFile.exists()) {
            create("release") {
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
            }
        }
    }

    // 裁掉用不上的原生库。
    //
    // llamadart 通过 hook/build.dart 在构建时拉三套推理后端进来：
    // LiteRT-LM、llama.cpp、Stable Diffusion。我们只用 llama.cpp，
    // 另外两套的 .so 白白占体积——libLiteRtLm.so 一个就 31 MB。
    //
    // 这些库不在 pubspec.lock 里（不是 Dart 依赖，是构建钩子下载的），
    // 所以只能在这里按文件名排除。排除后必须真机验证 AI 功能不崩。
    packaging {
        jniLibs {
            excludes += setOf(
                // LiteRT-LM：Google 的端侧推理运行时，本项目没用
                "**/libLiteRtLm.so",
                // Gemma 的约束解码器，跟着 LiteRT 来的
                "**/libGemmaModelConstraintProvider.so",
                // WebGPU 后端，Android 上走不到
                "**/libwebgpu_dawn.so",
                // Stable Diffusion，本项目没接图像生成
                "**/libstable_diffusion*.so",
                "**/libggml_shared.so",
            )
        }
    }

    buildTypes {
        debug {
            // 调试版与正式版并存：
            //   debug   → cn.gridnova.campus.debug    （可同时安装，独立的保险库目录）
            //   release → cn.gridnova.campus
            // applicationId 不同意味着两者是完全独立的 App，数据互不干扰。
            applicationIdSuffix = ".debug"
            versionNameSuffix = "-debug"
            isDebuggable = true
            isMinifyEnabled = false

            resValue("string", "app_name", "格新校园 Dbg")

            // 关闭 R8：保留完整符号，堆栈可读，便于定位问题。
            // release 变体单独开启，两者互不影响。
            isMinifyEnabled = false
            isShrinkResources = false

            // JNI 可调试，native 层能挂调试器
            isJniDebuggable = true
        }
        release {
            // 有正式 keystore 就用它，否则退回 debug 签名（可直接安装，不能上架）。
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            // R8 混淆 + 资源裁剪。
            //
            // 之前两项都关着，APK 里塞进了所有未被引用的资源
            // 和完整的未混淆代码。开启后一般能小 20~30%。
            //
            // Flutter 官方默认就是开启的，只是这个工程当初为了
            // 排查问题关掉了，之后没再打开。
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

flutter {
    source = "../.."
}

// Android 侧的 JVM 单测。
//
// 测的是纯逻辑：Flutter 传过来的 JSON 怎么解析、重复规则怎么生成。
// 这些地方出错不会崩，而是**静默返回空列表**——导出成功但日历里没东西，
// 用户以为导好了。正是最该钉死的那类代码。
//
// org.json 在 Android 上是系统自带的，JVM 单测里没有，所以显式补一个。
dependencies {
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303")
    compileOnly("androidx.annotation:annotation:1.9.1")
    testCompileOnly("androidx.annotation:annotation:1.9.1")
}
