# v4.19.0

**Needle 2 接进来了，Android arm64 上真机跑通。**

## 接入方式

Needle 只发静态库，没有可 dlopen 的 .so，所以 Dart FFI 走不通。
链路是：

```
Dart → MethodChannel → NeedleChannel.kt → needle_jni.so → libneedle.a
```

自己写了一个 60 行的 JNI 桥把 `libneedle.a`（19.8 MB）链进一个 .so，
CMake 里用 `IMPORTED` 引入静态库。

模型 `needle2.cact`（13.1 MB）打在 assets 里，**不需要下载**。

## 真机实测数据

| 指标 | Needle 2 | FunctionGemma 270M |
|---|---|---|
| 模型体积 | **13.1 MB**（内置） | 241 MB（下载） |
| 峰值内存 | **462 MB** | 875 MB |
| prefill | **557 t/s** | — |
| decode | **317 t/s** | — |
| 首次可用 | 加载即用 | 要下载 |

速度快了不止一个数量级，内存占用只有一半。

## 三个坑

**ABI 限制不生效**。`defaultConfig.ndk.abiFilters` 只影响 Java 侧打包，
**不限制 externalNativeBuild 的 CMake 目标**。加了之后 Gradle 仍然会为
armeabi-v7a 调 CMake，然后报 `incompatible with armelf_linux_eabi`。
解法是在 CMakeLists 里 `if(NOT ANDROID_ABI STREQUAL "arm64-v8a") return()`。

**会话会累积**。Needle 的 C API 是进程全局单会话，不 reset 的话第三次
调用会把前两次的 `function_calls` 一起返回：

```
第 1 次问 dinner at cafeteria
第 3 次问 study at library
  → 返回两个 call，前一个是上一轮的
```

每次 `complete` 前先 `reset()` 解决。

**中文能力弱**。45M 参数、主要面向英文训练：

```
英文  dinner at cafeteria tomorrow 3pm
  → create_event(title="dinner at cafeteria")   ✓

中文  明天下午三点去二食堂吃饭
  → create_event(title="明天下午三点去二食堂吃饭")  ← 整句照抄
```

中文能触发正确的工具调用，但**不会拆分槽位**。所以架构上仍然是
「模型判断是不是日程 + 规则算日期地点标题」，和之前两个模型一致。

## 现在三个引擎

| 引擎 | 平台 | 体积 | 特点 |
|---|---|---|---|
| 规则解析 | 五端 | 0 | 零延迟，覆盖 70% |
| 本地模型 | 五端 | 241/468 MB | GGUF + llama.cpp |
| **Needle** | **仅 Android arm64** | **内置 13 MB** | 自带引擎，grammar 约束 |

Needle 的输出受 grammar 约束，**保证是合法 JSON**——不会像 0.5B 那样
吐「好的，请问谁想查询哪一天呢？」。这一点比另外两个模型稳。

