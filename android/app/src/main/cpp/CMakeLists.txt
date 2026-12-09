# Needle 静态库的链接配置。
#
# libneedle.a 是预编译的 arm64 静态库，模型（.cact）已经烤进二进制里，
# 运行时不需要再下载权重——这一点和 FunctionGemma/Qwen 那两条路完全不同。
#
# ## 为什么 CMake 里也要拦 ABI
#
# build.gradle.kts 里的 defaultConfig.ndk.abiFilters 只影响 Java/Kotlin
# 那侧的打包，**不会限制 externalNativeBuild 的 CMake 目标**。实测加上
# 之后 Gradle 仍然会为 armeabi-v7a 调 CMake，然后链接时报
# 「incompatible with armelf_linux_eabi」。
#
# 所以在 CMakeLists 里直接 return()，让非 arm64 的配置空转。

cmake_minimum_required(VERSION 3.22.1)

project(needle_jni)

# 非 arm64 直接退出。ANDROID_ABI 由 AGP 注入。
if(NOT ANDROID_ABI STREQUAL "arm64-v8a")
    message(STATUS "Needle 只支持 arm64-v8a，跳过 ${ANDROID_ABI}")
    return()
endif()

add_library(needle_jni SHARED needle_jni.cpp)

# 预编译静态库。IMPORTED 表示「这个文件已经存在，别去编译它」。
add_library(needle STATIC IMPORTED)
set_target_properties(needle PROPERTIES
    IMPORTED_LOCATION "${CMAKE_CURRENT_SOURCE_DIR}/libneedle.a")

target_link_libraries(needle_jni
    needle
    android
    log)

target_include_directories(needle_jni PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}")
