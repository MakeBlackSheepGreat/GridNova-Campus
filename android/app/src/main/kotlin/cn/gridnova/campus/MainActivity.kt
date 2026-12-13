package cn.gridnova.campus

import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    override fun getInitialRoute(): String =
        intent.getStringExtra("route") ?: super.getInitialRoute() ?: "/"

    private var bridge: PlatformBridge? = null
    private var widgetNavigation: MethodChannel? = null
    private var pendingPermissionResult: MethodChannel.Result? = null

    private var pendingCode = -1

    fun requestAndWait(names: Array<String>, code: Int, result: MethodChannel.Result) {
        if (pendingPermissionResult != null) {
            result.success(false)
            return
        }
        pendingPermissionResult = result
        pendingCode = code
        try {
            requestPermissions(names, code)
        } catch (e: Exception) {
            pendingPermissionResult = null
            result.success(false)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val b = PlatformBridge(this)
        bridge = b

        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            PlatformBridge.CHANNEL
        )
        channel.setMethodCallHandler(b)
        widgetNavigation = channel

        // 启动时确保通知渠道已创建
        NotifyChannels.ensure(this)
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent.getStringExtra("route")?.let { route ->
            widgetNavigation?.invokeMethod("openWidgetPage", route)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)

        val granted = grantResults.isNotEmpty() &&
                grantResults.all { it == PackageManager.PERMISSION_GRANTED }

        if (requestCode != pendingCode) return
        pendingCode = -1
        pendingPermissionResult?.success(granted)
        pendingPermissionResult = null
    }

    override fun onDestroy() {
        // 退出时不要取消提醒——提醒是跨会话的
        CampusWidgetProvider.clear(this)
        pendingPermissionResult?.success(false)
        pendingPermissionResult = null
        bridge = null
        widgetNavigation = null
        super.onDestroy()
    }
}
