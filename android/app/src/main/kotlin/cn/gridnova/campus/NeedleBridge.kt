package cn.gridnova.campus

import android.content.Context

/**
 * Needle 的 Kotlin 侧封装。
 *
 * ## 为什么用 MethodChannel 而不是 Dart FFI
 *
 * Needle 只发静态库 libneedle.a，不是 .so。静态库会被链进最终的可执行
 * 文件，运行时磁盘上不存在一个可以 dlopen 的路径，Dart 的
 * DynamicLibrary.open() 找不到它。
 *
 * 所以链路是：Dart → MethodChannel → 这里的 JNI 方法 → needle_jni.so
 * → libneedle.a。多一层转发，换来不用自己处理符号解析。
 *
 * ## 模型从哪来
 *
 * needle2.cact 打在 assets 里（13.1 MB），首次调用时读进内存。
 * needle_load 要的是连续字节数组，而 AssetManager 返回的是流。
 */
object NeedleBridge {
    init {
        System.loadLibrary("needle_jni")
    }

    private external fun nativeLoad(cact: ByteArray): Int
    private external fun nativeInit(systemPrompt: String?, toolsJson: String?): Int
    private external fun nativeComplete(input: String, maxTokens: Int): String
    private external fun nativeReset()

    private var loaded = false

    /** 把 assets 里的 .cact 加载进内存。重复调用只加载一次。 */
    fun ensureLoaded(context: Context): Boolean {
        if (loaded) return true
        return try {
            val bytes = context.assets
                .open("flutter_assets/assets/ai/needle2.cact")
                .use { it.readBytes() }
            val rc = nativeLoad(bytes)
            if (rc < 0) {
                android.util.Log.e("NeedleBridge", "nativeLoad 返回 " + rc)
                false
            } else {
                loaded = true
                true
            }
        } catch (t: Throwable) {
            android.util.Log.e("NeedleBridge", "加载失败", t)
            false
        }
    }

    /** 初始化会话。needle_init 成功时返回缓存的 prefix token 数，
     * 可能是正数，只有负数才是失败。 */
    fun init(systemPrompt: String?, toolsJson: String?): Boolean {
        if (!loaded) return false
        return nativeInit(systemPrompt, toolsJson) >= 0
    }

    /** 推理。失败返回带 error 字段的 JSON。 */
    fun complete(input: String, maxTokens: Int = 256): String {
        if (!loaded) return "{\"error\":\"not loaded\"}"
        return try {
            nativeComplete(input, maxTokens)
        } catch (t: Throwable) {
            "{\"error\":\"exception\"}"
        }
    }

    fun reset() {
        if (loaded) nativeReset()
    }

    fun isLoaded(): Boolean = loaded
}
