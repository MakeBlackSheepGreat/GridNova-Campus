pluginManagement {
    val flutterSdkPath =
        run {
            val properties = java.util.Properties()
            file("local.properties").inputStream().use { properties.load(it) }
            val flutterSdkPath = properties.getProperty("flutter.sdk")
            require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
            flutterSdkPath
        }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        // 注意：不要写 google()。
        // 本机实测 https://maven.google.com 完全不可达（TCP 建连后 20s 超时），
        // 而 Gradle 每次解析都会去试，于是构建会静默挂起。
        // 下面两个地址都能正常提供 Android 构件：
        //   1) 阿里云 google 镜像
        //   2) dl.google.com/dl/android/maven2（Google Maven 的真实后端）
        // 顺序很重要：官方源在前，镜像兜底。
        //
        // CI runner 在海外，访问 dl.google.com / Maven Central 是直连，
        // 而阿里云镜像对它反而是绕远路——镜像超时会导致整个解析失败
        //（CI 上出现过 "Could not resolve kotlin-stdlib:2.0.21"）。
        // 本地在国内，官方源走不通时自动落到镜像。
        maven { url = uri("https://dl.google.com/dl/android/maven2/") }
        mavenCentral()
        maven { url = uri("https://maven.aliyun.com/repository/google") }
        maven { url = uri("https://maven.aliyun.com/repository/gradle-plugin") }
        maven { url = uri("https://maven.aliyun.com/repository/public") }
        // 注意不要加 gradlePluginPortal()：它会 303 跳到 repo.maven.apache.org，
        // 在国内单线程只有约 0.1MB/s，而 kotlin-compiler-embeddable 是 50MB 的包。
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "8.11.1" apply false
    id("org.jetbrains.kotlin.android") version "2.2.20" apply false
}

include(":app")
