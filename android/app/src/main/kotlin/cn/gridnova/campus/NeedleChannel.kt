package cn.gridnova.campus

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Needle 的 MethodChannel。
 *
 * 推理放在单线程池里跑——needle_complete 是阻塞调用，
 * 而且 C API 是进程全局单会话，本来就不能并发。
 */
class NeedleChannel(private val activity: MainActivity) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL = "cn.gridnova.campus/needle"
    }

    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isAvailable" -> result.success(true)

            "load" -> worker.execute {
                val ok = NeedleBridge.ensureLoaded(activity)
                main.post { result.success(ok) }
            }

            "init" -> worker.execute {
                val sys = call.argument<String>("systemPrompt")
                val tools = call.argument<String>("toolsJson")
                val ok = NeedleBridge.init(sys, tools)
                main.post { result.success(ok) }
            }

            "complete" -> {
                val input = call.argument<String>("input") ?: ""
                val max = call.argument<Int>("maxTokens") ?: 256
                worker.execute {
                    val out = NeedleBridge.complete(input, max)
                    main.post { result.success(out) }
                }
            }

            "reset" -> worker.execute {
                NeedleBridge.reset()
                main.post { result.success(null) }
            }

            else -> result.notImplemented()
        }
    }
}
