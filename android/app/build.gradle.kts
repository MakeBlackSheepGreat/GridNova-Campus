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

// 优先用 key.properties（本地覆盖 / 自定义），否则用仓库内置的固定 keystore
//
// 注意：这里用 rootProject.file() 而不是 file()。
// file() 相对于「模块目录」，在某些 Gradle 配置阶段解析会失败；
// rootProject.file() 是显式的、稳定的。
val bundledKeystore = rootProject.file("app/gridnova-release.keystore")


// 内置 keystore 的口令与别名。
//
// ## 这里为什么不再写死
//
// 原来这两行是硬编码的字面量，而 keystore 文件本身也在仓库里。
// 两者都在公开仓库 = 任何人都能签出**同证书**的 APK，用户分不清真假。
//
// 现在从环境变量读，读不到就退回 debug 签名——宁可出不了正式包，
// 也不把签名能力公开在源码里。
//
//   CI：用 GRIDNOVA_STORE_PASSWORD / GRIDNOVA_KEY_ALIAS 两个 secret
//   本地：export 同名环境变量，或写 android/key.properties（已 gitignore）
val bundledStorePassword: String? =
    System.getenv("GRIDNOVA_STORE_PASSWORD")
        ?: (keystoreProperties["storePassword"] as String?)
val bundledKeyAlias: String? =
    System.getenv("GRIDNOVA_KEY_ALIAS")
        ?: (keystoreProperties["keyAlias"] as String?)

// 只有「keystore 存在」还不够——口令拿不到同样签不了。
//
// 顺序要紧：Kotlin 脚本的顶层声明是按出现顺序求值的，
// 这里引用上面的 bundledStorePassword，放到前面会报
// 「must be initialized」。
val hasReleaseKeystore = keystorePropertiesFile.exists() ||
    (bundledKeystore.exists() &&
        !bundledStorePassword.isNullOrEmpty() &&
        !bundledKeyAlias.isNullOrEmpty())

// 构建时打印一次，方便排查「为什么还是 debug 签名」。
// 放在最后：它要用上面三个值，提前会报 must be initialized。
println("[signing] key.properties=${keystorePropertiesFile.exists()} " +
        "bundled=${bundledKeystore.exists()} path=${bundledKeystore.absolutePath} " +
        "→ ${if (hasReleaseKeystore) "release" else "debug"}")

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

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "cn.gridnova.campus"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            // 本地覆盖：key.properties 里指定自己的证书
            create("release") {
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
            }
        } else if (bundledKeystore.exists() &&
            !bundledStorePassword.isNullOrEmpty() &&
            !bundledKeyAlias.isNullOrEmpty()
        ) {
            // 有 keystore 且有口令：用仓库内置的固定 keystore。
            create("release") {
                storeFile = bundledKeystore
                storePassword = bundledStorePassword
                keyAlias = bundledKeyAlias
                keyPassword = bundledStorePassword
            }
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
