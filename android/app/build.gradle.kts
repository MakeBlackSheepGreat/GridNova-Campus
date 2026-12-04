plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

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

            // 允许通过 adb 备份应用数据（vault.sbk 仍是密文，这里只是为了
            // 便于把抓取到的调试快照取出，见 DebugRecorder）。
            resValue("string", "app_name", "SWUST Black Dbg")
        }
        release {
            // 本项目是本地自用工具，release 包使用 debug 签名以便直接安装。
            // 若要上架或长期分发，请替换为自己的 keystore。
            signingConfig = signingConfigs.getByName("debug")
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }
}

flutter {
    source = "../.."
}
