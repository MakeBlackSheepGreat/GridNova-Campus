package cn.swust.black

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
        const val CHANNEL = "cn.swust.black/platform"

        // 权限请求的 requestCode，避免与其他插件冲突
        const val REQ_NOTIFICATIONS = 0x5B01
        const val REQ_CALENDAR = 0x5B02
    }

    private val ctx: Context get() = activity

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
                "cancelReminders" -> {
                    ReminderScheduler.cancelAll(ctx)
                    result.success(true)
                }

                // ── 日历 ──────────────────────────────────
                "calendarExport" -> calendarExport(call, result)
                "calendarClear" -> {
                    result.success(CalendarExporter.deleteOurCalendar(ctx))
                }

                // ── 实时活动 ──────────────────────────────
                "liveUpdateStart" -> liveUpdateStart(call, result)
                "liveUpdateStop" -> {
                    LiveUpdates.stop(ctx)
                    result.success(true)
                }
                "liveUpdateSupported" -> result.success(LiveUpdates.isSupported(ctx))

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
        activity.requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            REQ_NOTIFICATIONS
        )
        // 结果在 MainActivity.onRequestPermissionsResult 里回传，
        // 这里先返回当前状态，UI 会在下一帧刷新
        result.success(permissionStatus()["notifications"] ?: false)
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
        activity.requestPermissions(
            arrayOf(
                Manifest.permission.READ_CALENDAR,
                Manifest.permission.WRITE_CALENDAR,
            ),
            REQ_CALENDAR
        )
        result.success(CalendarExporter.hasPermission(ctx))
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
        val events = CalendarExporter.parseEvents(json)
        result.success(CalendarExporter.export(ctx, events))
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
}
