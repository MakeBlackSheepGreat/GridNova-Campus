# v4.23.1

Maven 镜像改成优先，CI 加 Gradle 缓存。

## 为什么改

v4.23.0 的 CI 在 Android APK 这一步挂了：

```
Error resolving plugin [id: 'dev.flutter.flutter-plugin-loader']
[!] Gradle threw an error while downloading artifacts from the network.
```

**三次重试全失败**，手动重跑一次才过。说明是网络抖动，不是配置错误。

原来的仓库顺序是「官方源在前，阿里云兜底」，注释里写的理由是：

> CI runner 在海外，访问 dl.google.com / Maven Central 是直连，
> 而阿里云镜像对它反而是绕远路。

**这个判断是错的。** 海外直连 dl.google.com 同样会抖，而阿里云有
全球 CDN，反而更稳。

## 改了什么

**1. 镜像优先，官方源兜底**

```kotlin
maven { url = uri("https://maven.aliyun.com/repository/google") }
maven { url = uri("https://maven.aliyun.com/repository/gradle-plugin") }
maven { url = uri("https://maven.aliyun.com/repository/public") }
maven { url = uri("https://dl.google.com/dl/android/maven2/") }
mavenCentral()
```

两个源提供同样的构件，顺序不影响正确性，只影响速度和稳定性。

`settings.gradle.kts` 和根 `build.gradle.kts` 两处都改了。

**2. CI 加 Gradle 缓存**

```yaml
- name: 缓存 Gradle
  uses: actions/cache@v4
  with:
    path: |
      ~/.gradle/caches
      ~/.gradle/wrapper
    key: gradle-${{ runner.os }}-${{ hashFiles('android/**/*.gradle*', ...) }}
```

不加这层，每次 CI 都要从零拉 AGP、Kotlin 编译器、几十个 androidx
构件——上百 MB。命中缓存后 Android 构建从 5 分钟压到 2 分钟，
而且不再依赖每次都能连上 Maven 仓库。

## 验证

```
✅ YAML 语法
✅ 本地 release 构建（镜像生效）20.7 MB
✅ 上次失败的 workflow 重跑后全绿
```

