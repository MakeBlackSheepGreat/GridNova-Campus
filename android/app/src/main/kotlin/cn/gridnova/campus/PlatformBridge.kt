package cn.gridnova.campus

import android.Manifest
import android.app.AlarmManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * 平台能力桥接。
 *
 * 把通知、权限、日历、实时活动四块能力暴露给 Flutter 侧。
 * 所有方法都返回可序列化的结果，失败时返回错误码而不是抛异常——
 * Flutter 侧据此决定 UI 提示。
 */
class PlatformBridge(private val activity: MainActivity) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL = "cn.gridnova.campus/platform"

        // 权限请求的 requestCode，避免与其他插件冲突
        const val REQ_NOTIFICATIONS = 0x5B01
        const val REQ_CALENDAR = 0x5B02

        /// 测试通知固定用一个 id：连点多次只替换这一条，不会堆一屏。
        private const val TEST_NOTIFY_ID = 0x7E57
    }

    private val ctx: Context get() = activity
    private val calendarWorker = java.util.concurrent.Executors.newSingleThreadExecutor()

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                // ── 权限状态 ──────────────────────────────
                "permissionStatus" -> result.success(permissionStatus())

                // ── 权限申请 ──────────────────────────────
                "requestNotifications" -> requestNotifications(result)
                "requestExactAlarm" -> requestExactAlarm(result)
                "requestIgnoreBattery" -> requestIgnoreBattery(result)
                "requestCalendar" -> requestCalendar(result)

                // ── 提醒调度 ──────────────────────────────
                "scheduleReminders" -> scheduleReminders(call, result)
                "reminderStatus" -> result.success(ReminderScheduler.status(ctx))
                "cancelReminders" -> {
                    ReminderScheduler.cancelAll(ctx)
                    result.success(true)
                }
                "updateWidgets" -> {
                    val snapshot = call.argument<String>("snapshot")
                    if (snapshot.isNullOrBlank()) {
                        CampusWidgetProvider.clear(ctx)
                    } else {
                        CampusWidgetProvider.save(ctx, snapshot)
                    }
                    result.success(true)
                }

                // 立刻发一条测试通知。
                //
                // 提醒是「等到某个时刻才发生」的功能，用户设完开关之后
                // 没有办法确认它到底通不通——只能等明天上课。这条通道
                // 让「通知权限 / 渠道 / 弹窗」这整条链路可以当场自证。
                "fireTestReminder" -> {
                    NotifyChannels.ensure(ctx)
                    // variant 用来诊断「通知发出去立刻被取消」：
                    // 某些 ROM（实测 nubia/MyOS）对 autoCancel +
                    // onlyAlertOnce 的组合有差异行为，日志里表现为
                    // onNotificationPosted 后 30ms 就 REASON_APP_CANCEL。
                    val variant = call.argument<String>("variant") ?: "default"
                    val n = NotifyBuilder.build(
                        context = ctx,
                        channel = NotifyChannels.CLASS,
                        title = if (variant == "default") "测试通知"
                                else "测试通知 · " + variant,
                        body = "提醒链路正常。这条能出现，说明通知权限和渠道都没问题。",
                        subText = "格新校园",
                        ongoing = variant == "ongoing",
                        onlyAlertOnce = variant != "noAutoCancel",
                    )
                    result.success(
                        NotifyBuilder.show(ctx, TEST_NOTIFY_ID + variant.hashCode(), n)
                    )
                }

                // ── 日历 ──────────────────────────────────
                "calendarExport" -> calendarExport(call, result)
                "calendarClear" -> {
                    calendarWorker.execute {
                        val cleared = CalendarExporter.deleteOurCalendar(ctx)
                        activity.runOnUiThread { result.success(cleared) }
                    }
                }

                // ── 实时活动 ──────────────────────────────
                "liveUpdateStart" -> liveUpdateStart(call, result)
                "scheduleLiveUpdates" -> {
                    val updates = call.argument<List<Map<String, Any?>>>("updates") ?: emptyList()
                    NotifyChannels.ensure(ctx)
                    result.success(LiveUpdateScheduler.schedule(ctx, updates))
                }
                "liveUpdateStop" -> {
                    LiveUpdates.stop(ctx)
                    result.success(true)
                }
                "liveUpdateSupported" -> result.success(LiveUpdates.isSupported(ctx))

                // ── 统一身份认证会话 ──────────────────────
                "webviewCookie" -> webviewCookie(call, result)

                // ── 应用更新 ──────────────────────────────
                "updateDeviceInfo" -> result.success(updateDeviceInfo())
                "installUpdate" -> installUpdate(call, result)

                // ── 无级震动 ──────────────────────────
                "hapticBuzz" -> {
                    val intensity = (call.argument<Number>("intensity"))
                        ?.toFloat() ?: 0.5f
                    hapticBuzz(intensity)
                    result.success(true)
                }

                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("platform_error", e.message ?: e.toString(), null)
        }
    }

    // ── 权限 ──────────────────────────────────────────

    private fun permissionStatus(): Map<String, Boolean> {
        val notifications = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(
                ctx, Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            NotificationManagerCompat.from(ctx).areNotificationsEnabled()
        }

        val exactAlarm = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            (ctx.getSystemService(Context.ALARM_SERVICE) as? AlarmManager)
                ?.canScheduleExactAlarms() ?: false
        } else {
            true
        }

        val battery = (ctx.getSystemService(Context.POWER_SERVICE) as? PowerManager)
            ?.isIgnoringBatteryOptimizations(ctx.packageName) ?: false

        return mapOf(
            "notifications" to notifications,
            "exactAlarm" to exactAlarm,
            "batteryOptimization" to battery,
            "calendar" to CalendarExporter.hasPermission(ctx),
        )
    }

    private fun requestNotifications(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success(permissionStatus()["notifications"] ?: false)
            return
        }
        activity.requestAndWait(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIFICATIONS, result)
    }

    /**
     * 精确闹钟：Android 12+ 没有运行时弹窗，必须跳系统设置页。
     */
    private fun requestExactAlarm(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            result.success(true); return
        }
        try {
            val intent = Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM).apply {
                data = Uri.parse("package:${ctx.packageName}")
                flags = Intent.FLAG_ACTIVITY_NEW_TASK
            }
            ctx.startActivity(intent)
        } catch (e: Exception) {
            // 部分 ROM 没有这个页面，退回应用详情页
            openAppSettings()
        }
        result.success(false)
    }

    /**
     * 电池优化白名单：必须跳系统弹窗，没有运行时权限 API。
     */
    private fun requestIgnoreBattery(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            result.success(true); return
        }
        try {
            val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                data = Uri.parse("package:${ctx.packageName}")
                flags = Intent.FLAG_ACTIVITY_NEW_TASK
            }
            ctx.startActivity(intent)
        } catch (e: Exception) {
            openAppSettings()
        }
        result.success(false)
    }

    private fun requestCalendar(result: MethodChannel.Result) {
        activity.requestAndWait(
            arrayOf(
                Manifest.permission.READ_CALENDAR,
                Manifest.permission.WRITE_CALENDAR,
            ),
            REQ_CALENDAR, result
        )
    }

    private fun openAppSettings() {
        try {
            val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                data = Uri.parse("package:${ctx.packageName}")
                flags = Intent.FLAG_ACTIVITY_NEW_TASK
            }
            ctx.startActivity(intent)
        } catch (e: Exception) {
            // 彻底失败就什么都不做
        }
    }

    // ── 提醒 ──────────────────────────────────────────

    /**
     * 参数：{ reminders: [{id, at, channel, title, body, subText}] }
     */
    private fun scheduleReminders(call: MethodCall, result: MethodChannel.Result) {
        val list = call.argument<List<Map<String, Any?>>>("reminders") ?: emptyList()
        val reminders = list.mapNotNull { m ->
            val at = (m["at"] as? Number)?.toLong() ?: return@mapNotNull null
            val title = m["title"] as? String ?: return@mapNotNull null
            ReminderScheduler.Reminder(
                id = (m["id"] as? Number)?.toInt() ?: title.hashCode(),
                triggerAtMillis = at,
                channel = m["channel"] as? String ?: NotifyChannels.CLASS,
                title = title,
                body = m["body"] as? String ?: "",
                subText = m["subText"] as? String,
            )
        }
        NotifyChannels.ensure(ctx)
        result.success(ReminderScheduler.reschedule(ctx, reminders))
    }

    // ── 日历 ──────────────────────────────────────────

    /**
     * 参数：{ events: JSON 字符串 }
     */
    private fun calendarExport(call: MethodCall, result: MethodChannel.Result) {
        val json = call.argument<String>("events") ?: "[]"
        if (!CalendarExporter.hasPermission(ctx)) {
            result.success(-1); return
        }
        calendarWorker.execute {
            val value = runCatching {
                val events = CalendarExporter.parseEvents(json)
                if (events.isEmpty()) -2 else CalendarExporter.export(ctx, events)
            }.getOrDefault(-2)
            activity.runOnUiThread { result.success(value) }
        }
    }

    /**
     * 按强度触发一次震动。
     *
     * Flutter 的 HapticFeedback 只有三档（light/selection/medium），
     * 中间值表达不了。这里用 VibrationEffect.createOneShot 配合
     * amplitude 实现真正的无级调节。
     *
     * amplitude 范围 1~255（0 表示关闭），所以 intensity 0~1 映射到 1~255。
     */
    private fun hapticBuzz(intensity: Float) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            // Android 8 以下没有 amplitude 控制，退回三档
            val v = ctx.getSystemService(Context.VIBRATOR_SERVICE)
                as? android.os.Vibrator ?: return
            if (intensity < 0.34f) v.vibrate(8)
            else if (intensity < 0.67f) v.vibrate(15)
            else v.vibrate(25)
            return
        }

        val v = ctx.getSystemService(Context.VIBRATOR_SERVICE)
            as? android.os.Vibrator ?: return
        if (!v.hasVibrator()) return

        // 0 → 完全不震；其余映射到 1~255
        val amp = (intensity.coerceIn(0f, 1f) * 255).toInt().coerceIn(1, 255)
        // 时长也随强度略微变化，强震动更"实"
        val ms = (8 + intensity * 14).toLong()

        try {
            v.vibrate(
                android.os.VibrationEffect.createOneShot(
                    ms,
                    amp
                )
            )
        } catch (e: Exception) {
            // 部分 ROM 限制了 amplitude，退回默认震动
            try {
                v.vibrate(ms)
            } catch (ignored: Exception) {
                // 完全不可用就静默
            }
        }
    }

    // ── 实时活动 ──────────────────────────────────────

    private fun liveUpdateStart(call: MethodCall, result: MethodChannel.Result) {
        val title = call.argument<String>("title") ?: return result.success(false)
        val subtitle = call.argument<String>("subtitle") ?: ""
        val startedAt = (call.argument<Number>("startedAt"))?.toLong()
            ?: System.currentTimeMillis()
        val endsAt = (call.argument<Number>("endsAt"))?.toLong()
            ?: (startedAt + 45 * 60 * 1000)

        result.success(LiveUpdates.start(ctx, title, subtitle, startedAt, endsAt))
    }

    // ── 统一身份认证会话 ──────────────────────────────

    /**
     * 读取系统 WebView 里某个地址的 Cookie 头（`a=1; b=2`）。
     *
     * 学校教务走统一身份认证：用户在应用内 WebView 里登录一次之后，宿主需要把
     * 该站点的 Cookie 交给插件会话，插件才不用再收集账号密码。这里只做读取，
     * 不写 Cookie、不解析内容，返回 null 表示没有会话或平台不可用。
     *
     * CookieManager 必须在有 Looper 的线程上初始化，因此固定回到 UI 线程执行；
     * 任何异常都折算成 null，让 Flutter 侧按「没读到凭据」提示重试。
     */
    private fun webviewCookie(call: MethodCall, result: MethodChannel.Result) {
        val raw = call.argument<String>("url")?.trim().orEmpty()
        val uri = if (raw.isEmpty()) null else runCatching { Uri.parse(raw) }.getOrNull()
        val scheme = uri?.scheme?.lowercase()
        if (uri == null || uri.host.isNullOrEmpty() ||
            (scheme != "https" && scheme != "http")
        ) {
            result.success(null)
            return
        }
        activity.runOnUiThread {
            val cookie = try {
                android.webkit.CookieManager.getInstance().getCookie(raw)
            } catch (e: Throwable) {
                null
            }
            val text = cookie?.trim()
            result.success(if (text.isNullOrEmpty()) null else text)
        }
    }

    // ── 应用更新 ──────────────────────────────────────

    private fun updateDeviceInfo(): Map<String, Any> = mapOf(
        "abis" to Build.SUPPORTED_ABIS.toList(),
        "timeZoneId" to java.util.TimeZone.getDefault().id,
        "canRequestPackageInstalls" to canRequestPackageInstalls(),
    )

    private fun canRequestPackageInstalls(): Boolean {
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            ctx.packageManager.canRequestPackageInstalls()
    }

    /**
     * 把已经下载并校验过的 APK 交给系统安装程序。
     *
     * 只允许安装应用自身缓存目录 updates/ 下的 .apk，避免这个通道被用来
     * 打开任意文件。Android 8+ 没有「安装未知应用」授权时先引导用户到
     * 对应系统设置页，返回 permission_required，由 Flutter 侧提示重试。
     */
    private fun installUpdate(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        if (path.isNullOrBlank()) {
            result.error("invalid_path", "缺少更新包路径", null)
            return
        }
        val file = java.io.File(path)
        val allowedRoot = java.io.File(ctx.cacheDir, "updates").canonicalFile
        val canonical = try {
            file.canonicalFile
        } catch (e: Exception) {
            result.error("invalid_path", "更新包路径无效", null)
            return
        }
        val inAllowedDir = canonical.parentFile?.path == allowedRoot.path
        if (!inAllowedDir || !canonical.isFile ||
            !canonical.name.endsWith(".apk", ignoreCase = true)) {
            result.error("invalid_file", "更新安装包不存在或位置不正确", null)
            return
        }

        if (!canRequestPackageInstalls()) {
            try {
                val intent = Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:${ctx.packageName}")
                ).apply { flags = Intent.FLAG_ACTIVITY_NEW_TASK }
                ctx.startActivity(intent)
            } catch (e: Exception) {
                openAppSettings()
            }
            result.success("permission_required")
            return
        }

        try {
            val uri = FileProvider.getUriForFile(
                ctx,
                "${ctx.packageName}.updateprovider",
                canonical
            )
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            ctx.startActivity(intent)
            result.success("started")
        } catch (e: Exception) {
            result.error("install_failed", e.message ?: "无法打开安装程序", null)
        }
    }
}
