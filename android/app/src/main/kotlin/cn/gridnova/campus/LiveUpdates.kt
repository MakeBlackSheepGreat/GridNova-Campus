package cn.gridnova.campus

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat

/**
 * Android 16 实时活动（Live Updates）。
 *
 * ## 这是什么
 *
 * Android 16（API 36）引入的新通知样式 `Notification.ProgressStyle`，
 * 让应用把「正在进行中的持续性事件」显示在状态栏胶囊、锁屏，
 * 以及支持机型（小米 HyperOS 3.1+、ColorOS 16、MagicOS 10、Pixel）
 * 的灵动岛 / 实时窗里。
 *
 * 典型场景就是上课：显示「高等数学 · 还剩 23 分钟」。
 *
 * ## 兼容性处理
 *
 * - API < 36：降级成普通的 ongoing 通知，只显示在通知栏
 * - API >= 36 但厂商没适配：系统会静默忽略 ProgressStyle，
 *   通知退化成普通样式，不报错
 * - 用户关闭开关：完全不发
 *
 * 所以这里的策略是「尽力而为」：能上就上，不能上也不影响功能。
 */
object LiveUpdates {
    private const val LIVE_ID = 0x5B0A

    /**
     * 开始一个实时活动。
     *
     * @param endsAtMillis 课程结束时间（用于进度条与倒计时）
     * @param startedAtMillis 课程开始时间
     */
    fun start(
        context: Context,
        title: String,
        subtitle: String,
        startedAtMillis: Long,
        endsAtMillis: Long,
    ): Boolean {
        NotifyChannels.ensure(context)

        val n = build(context, title, subtitle, startedAtMillis, endsAtMillis)
            ?: return false

        return try {
            val nm = context.getSystemService(NotificationManager::class.java)
            nm?.notify(LIVE_ID, n)
            true
        } catch (e: SecurityException) {
            false
        } catch (e: Exception) {
            false
        }
    }

    /** 结束实时活动。 */
    fun stop(context: Context) {
        try {
            context.getSystemService(NotificationManager::class.java)
                ?.cancel(LIVE_ID)
        } catch (e: Exception) {
            // 忽略
        }
    }

    private fun build(
        context: Context,
        title: String,
        subtitle: String,
        startedAtMillis: Long,
        endsAtMillis: Long,
    ): Notification? {
        val launch = context.packageManager
            .getLaunchIntentForPackage(context.packageName)
            ?.apply { flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP }
        val pi = PendingIntent.getActivity(
            context, 0, launch,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        // API 36+：尝试 ProgressStyle
        if (Build.VERSION.SDK_INT >= 36) {
            val styled = buildProgressStyle(
                context, title, subtitle, startedAtMillis, endsAtMillis, pi
            )
            if (styled != null) return styled
        }

        // 降级：普通 ongoing 通知
        return NotificationCompat.Builder(context, NotifyChannels.LIVE)
            .setSmallIcon(android.R.drawable.ic_menu_agenda)
            .setContentTitle(title)
            .setContentText(subtitle)
            .setContentIntent(pi)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setSilent(true)
            .setTimeoutAfter((endsAtMillis - System.currentTimeMillis()).coerceAtLeast(1L))
            .build()
    }

    /**
     * 构建 ProgressStyle 通知。
     *
     * 用反射调用：`Notification.ProgressStyle` 是 API 36 才有的类，
     * 直接引用会让 compileSdk < 36 的构建失败。反射保证在旧 SDK 上
     * 也能编译通过，运行时按版本分支。
     *
     * @return 构建成功返回通知，失败返回 null（调用方降级）
     */
    private fun buildProgressStyle(
        context: Context,
        title: String,
        subtitle: String,
        startedAtMillis: Long,
        endsAtMillis: Long,
        contentIntent: PendingIntent,
    ): Notification? {
        return try {
            val builder = Notification.Builder(context, NotifyChannels.LIVE)
                .setSmallIcon(android.R.drawable.ic_menu_agenda)
                .setContentTitle(title)
                .setContentText(subtitle)
                .setContentIntent(contentIntent)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setTimeoutAfter((endsAtMillis - System.currentTimeMillis()).coerceAtLeast(1L))

            val progressStyleClass = Class.forName("android.app.Notification\$ProgressStyle")
            val progressStyle = progressStyleClass
                .getConstructor()
                .newInstance()

            val segmentClass = Class.forName("android.app.Notification\$ProgressStyle\$Segment")
            val segment = segmentClass.getConstructor(Int::class.javaPrimitiveType)
                .newInstance(100)
            progressStyleClass
                .getMethod("setProgressSegments", List::class.java)
                .invoke(progressStyle, listOf(segment))

            val pointClass = Class.forName("android.app.Notification\$ProgressStyle\$Point")
            val pointCtor = pointClass.getConstructor(Int::class.javaPrimitiveType)
            progressStyleClass
                .getMethod("setProgressPoints", List::class.java)
                .invoke(progressStyle, listOf(pointCtor.newInstance(100)))
            val duration = (endsAtMillis - startedAtMillis).coerceAtLeast(1L)
            val elapsed = (System.currentTimeMillis() - startedAtMillis).coerceIn(0L, duration)
            progressStyleClass
                .getMethod("setProgress", Int::class.javaPrimitiveType)
                .invoke(progressStyle, ((elapsed * 100L) / duration).toInt())

            // Mark the end of class and let Android advance the progress.
            try {
                progressStyleClass
                    .getMethod("setStyledByProgress", Boolean::class.javaPrimitiveType)
                    .invoke(progressStyle, true)
            } catch (e: NoSuchMethodException) {
                // 该方法在某些版本上是隐藏的，忽略
            }

            // 绑定到 builder
            Notification.Builder::class.java
                .getMethod("setStyle", Notification.Style::class.java)
                .invoke(builder, progressStyle)

            builder.build()
        } catch (e: ClassNotFoundException) {
            // API < 36，没有这个类
            null
        } catch (e: NoSuchMethodException) {
            null
        } catch (e: Exception) {
            null
        }
    }

    /** 当前设备是否可能支持实时活动（仅用于 UI 提示，不保证真能显示）。 */
    fun isSupported(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < 36) return false
        // 即使 API 够，也要厂商适配。这里只做版本判断，
        // 厂商适配无法可靠探测，交给系统静默处理。
        return true
    }
}
