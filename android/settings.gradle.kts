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
        // 镜像优先，官方源兜底。
        //
        // ## 为什么不用 google()
        //
        // 本机实测 https://maven.google.com 完全不可达（TCP 建连后 20s
        // 超时），而 Gradle 每次解析都会去试，于是构建静默挂起。
        //
        // ## 为什么镜像排前面
        //
        // 上一版是官方源在前、阿里云兜底，理由写的是「CI runner 在海外，
        // 访问 dl.google.com 是直连，阿里云反而绕远路」。
        //
        // 实测这个判断是错的：v4.23.0 的 CI 就挂在这里——
        //
        //   Error resolving plugin [id: 'dev.flutter.flutter-plugin-loader']
        //   [!] Gradle threw an error while downloading artifacts
        //
        // 三次重试全失败，重跑一次才过。说明海外直连 dl.google.com 也
        // 不稳，而阿里云有全球 CDN，反而更可靠。
        //
        // 所以改成镜像优先：先试阿里云（快且稳），失败再落官方源。
        // 两个源都能提供同样的构件，顺序不影响正确性，只影响速度。
        maven { url = uri("https://maven.aliyun.com/repository/google") }
        maven { url = uri("https://maven.aliyun.com/repository/gradle-plugin") }
        maven { url = uri("https://maven.aliyun.com/repository/public") }
        maven { url = uri("https://dl.google.com/dl/android/maven2/") }
        mavenCentral()
        // 注意不要加 gradlePluginPortal()：它会 303 跳到
        // repo.maven.apache.org，在国内单线程只有约 0.1MB/s，
        // 而 kotlin-compiler-embeddable 是 50MB 的包。
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "8.11.1" apply false
    id("org.jetbrains.kotlin.android") version "2.2.20" apply false
}

include(":app")
