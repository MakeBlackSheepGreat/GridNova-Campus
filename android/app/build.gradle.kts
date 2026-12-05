plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// ── 签名配置 ──────────────────────────────────────────────────
//
// 优先级：
//   1. android/key.properties 存在 → 用里面的正式 keystore
//   2. 否则 → 退回 debug 签名
//
// 退回 debug 签名是为了让 CI（以及没有证书的 fork）也能出可安装的包，
// 代价是不能上架应用商店。key.properties 已被 .gitignore 排除。
import java.util.Properties
import java.io.FileInputStream

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}
val hasReleaseKeystore = keystorePropertiesFile.exists()

android {
    namespace = "cn.swust.black"
    compileSdk = flutter.compileSdkVersion

    // 显式钉住 NDK 版本，而不是用 flutter.ndkVersion。
    //
    // 本项目没有任何 C/C++ 代码，但 AGP 仍需要 NDK 的 strip 工具来处理 Flutter 引擎的 .so，
    // 因此构建链上确实会用到 NDK。用 flutter.ndkVersion 会让 Flutter 去要求它内置的
    // 版本（如 28.2.13676358），在慢速网络下会触发 1GB 级别的额外下载。
    // 固定成本机已安装版本，构建即可稳定复现。
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "cn.swust.black"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
            }
        }
    }

    buildTypes {
        debug {
            // 调试版与正式版并存：
            //   debug   → cn.swust.black.debug    （可同时安装，独立的保险库目录）
            //   release → cn.swust.black
            // applicationId 不同意味着两者是完全独立的 App，数据互不干扰。
            applicationIdSuffix = ".debug"
            versionNameSuffix = "-debug"
            isDebuggable = true
            isMinifyEnabled = false

            resValue("string", "app_name", "西科小格子 Dbg")

            // 关闭 R8：保留完整符号，堆栈可读，便于定位问题。
            // release 变体单独开启，两者互不影响。
            isMinifyEnabled = false
            isShrinkResources = false

            // JNI 可调试，native 层能挂调试器
            isJniDebuggable = true
        }
        release {
            // 有正式 keystore 就用它，否则退回 debug 签名（可直接安装，不能上架）。
            signingConfig = if (hasReleaseKeystore) {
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
