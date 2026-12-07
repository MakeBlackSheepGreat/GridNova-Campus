package cn.gridnova.campus

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat

/**
 * 通知渠道与构建工具。
 *
 * 四个渠道分开：
 *   - 上课提醒：普通优先级，可关闭
 *   - 考试提醒：高优先级，带声音
 *   - 日程提醒：自建日程，普通优先级
 *   - 实时活动：低优先级，静默常驻（Android 16 Live Updates）
 *
 * 分开是因为用户可能想保留考试提醒但关掉每节课的提醒，
 * 合在一个渠道里就没法单独控制。
 */
object NotifyChannels {
    const val CLASS = "gridnova_class_reminder"
    const val EXAM = "gridnova_exam_reminder"
    const val EVENT = "gridnova_event_reminder"
    const val LIVE = "gridnova_live_update"

    /** 创建全部渠道。重复调用无害。 */
    fun ensure(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = context.getSystemService(NotificationManager::class.java) ?: return

        nm.createNotificationChannel(
            NotificationChannel(
                CLASS,
                "上课提醒",
                NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description = "每节课开始前推送课程名与教室"
                enableVibration(true)
            }
        )

        nm.createNotificationChannel(
            NotificationChannel(
                EXAM,
                "考试提醒",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "考试当天与开考前推送"
                enableVibration(true)
            }
        )

        nm.createNotificationChannel(
            NotificationChannel(
                EVENT,
                "日程提醒",
                NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description = "自己加的日程开始前推送"
                enableVibration(true)
            }
        )

        nm.createNotificationChannel(
            NotificationChannel(
                LIVE,
                "实时活动",
                // 实时活动必须低优先级：它常驻状态栏，
                // 用 HIGH 会一直响，用户会立刻关掉
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "上课进行中在状态栏显示剩余时间"
                setShowBadge(false)
                enableVibration(false)
                setSound(null, null)
            }
        )
    }

    /** 通知 id：用内容 hash 保证同一节课反复调度只更新不重复。 */
    fun idOf(vararg parts: String): Int = parts.joinToString("|").hashCode()
}

/**
 * 构建一条提醒通知。
 */
object NotifyBuilder {
    fun build(
        context: Context,
        channel: String,
        title: String,
        body: String,
        subText: String? = null,
        ongoing: Boolean = false,
        onlyAlertOnce: Boolean = true,
    ): Notification {
        val launch = context.packageManager
            .getLaunchIntentForPackage(context.packageName)
            ?.apply { flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP }

        val pi = PendingIntent.getActivity(
            context,
            0,
            launch,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val builder = NotificationCompat.Builder(context, channel)
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle(title)
            .setContentText(body)
            .setContentIntent(pi)
            .setAutoCancel(!ongoing)
            .setOngoing(ongoing)
            .setOnlyAlertOnce(onlyAlertOnce)
            .setPriority(
                if (channel == NotifyChannels.EXAM) NotificationCompat.PRIORITY_HIGH
                else NotificationCompat.PRIORITY_DEFAULT
            )

        if (subText != null) builder.setSubText(subText)

        return builder.build()
    }

    /** 发出通知。无权限时静默失败，不抛异常。 */
    fun show(context: Context, id: Int, n: Notification): Boolean {
        return try {
            if (!NotificationManagerCompat.from(context).areNotificationsEnabled()) {
                return false
            }
            NotificationManagerCompat.from(context).notify(id, n)
            true
        } catch (e: SecurityException) {
            // 没拿到 POST_NOTIFICATIONS 权限
            false
        } catch (e: Exception) {
            false
        }
    }
}
