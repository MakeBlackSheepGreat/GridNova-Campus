package cn.gridnova.campus

import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var bridge: PlatformBridge? = null
    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val b = PlatformBridge(this)
        bridge = b

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            PlatformBridge.CHANNEL
        ).setMethodCallHandler(b)

        // Needle 推理通道。只在 arm64 上编进 libneedle，其他 ABI 会在
        // System.loadLibrary 时抛异常，所以这里 catch 住——缺了这块功能
        // 不该让整个应用起不来。
        try {
            MethodChannel(
                flutterEngine.dartExecutor.binaryMessenger,
                NeedleChannel.CHANNEL
            ).setMethodCallHandler(NeedleChannel(this))
        } catch (t: Throwable) {
            android.util.Log.w("MainActivity", "Needle 通道不可用", t)
        }

        // 启动时确保通知渠道已创建
        NotifyChannels.ensure(this)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)

        val granted = grantResults.isNotEmpty() &&
                grantResults.all { it == PackageManager.PERMISSION_GRANTED }

        // 权限结果通过一个额外的通道事件回传给 Dart 侧。
        // 这里简化处理：直接让 Dart 下次查询状态即可，
        // 因为 UI 在权限弹窗关闭后会重新读 permissionStatus。
        pendingPermissionResult?.success(granted)
        pendingPermissionResult = null
    }

    override fun onDestroy() {
        // 退出时不要取消提醒——提醒是跨会话的
        bridge = null
        super.onDestroy()
    }
}
