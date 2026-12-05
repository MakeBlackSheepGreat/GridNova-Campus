package cn.swust.black

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject

/**
 * 提醒任务的数据与调度。
 *
 * 设计要点：
 *
 * 1. **用 AlarmManager 而不是 WorkManager**。WorkManager 的最小粒度是
 *    15 分钟且不保证准时，上课提醒要求精确到分钟。
 *
 * 2. **每次同步后整体重排**。不增量维护——课表一变（调课、换周次），
 *    增量很容易留下陈旧任务。整体重排的代价是几十次 setExact，
 *    完全可以接受。
 *
 * 3. **只排未来 7 天**。再远的任务意义不大（课表随时可能变），
 *    而且 Android 对 pending alarm 数量有软上限。
 */
object ReminderScheduler {
    private const val PREFS = "swust_reminders"
    private const val KEY_PAYLOAD = "payload"

    /** 一条待触发的提醒。 */
    data class Reminder(
        val id: Int,
        val triggerAtMillis: Long,
        val channel: String,
        val title: String,
        val body: String,
        val subText: String?,
    )

    /**
     * 接收闹钟触发，弹出通知。
     */
    class Receiver : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            val channel = intent.getStringExtra("channel") ?: NotifyChannels.CLASS
            val title = intent.getStringExtra("title") ?: return
            val body = intent.getStringExtra("body") ?: ""
            val subText = intent.getStringExtra("subText")
            val id = intent.getIntExtra("id", 0)

            NotifyChannels.ensure(context)
            val n = NotifyBuilder.build(
                context = context,
                channel = channel,
                title = title,
                body = body,
                subText = subText,
            )
            NotifyBuilder.show(context, id, n)
        }
    }

    /**
     * 用新的提醒列表替换全部已排任务。
     *
     * @return 实际排成功的数量
     */
    fun reschedule(context: Context, reminders: List<Reminder>): Int {
        cancelAll(context)

        val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
            ?: return 0

        // 精确闹钟权限：Android 12+ 需要单独授权，没授权时降级为
        // setAndAllowWhileIdle（可能延迟几分钟，但不会完全不触发）
        val canExact = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            am.canScheduleExactAlarms()
        } else {
            true
        }

        var scheduled = 0
        val now = System.currentTimeMillis()

        for (r in reminders) {
            if (r.triggerAtMillis <= now) continue

            val pi = pendingIntent(context, r)
            try {
                if (canExact) {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        am.setExactAndAllowWhileIdle(
                            AlarmManager.RTC_WAKEUP, r.triggerAtMillis, pi
                        )
                    } else {
                        am.setExact(AlarmManager.RTC_WAKEUP, r.triggerAtMillis, pi)
                    }
                } else {
                    am.setAndAllowWhileIdle(
                        AlarmManager.RTC_WAKEUP, r.triggerAtMillis, pi
                    )
                }
                scheduled++
            } catch (e: SecurityException) {
                // 精确闹钟权限被拒，跳过这条
            }
        }

        // 记下 payload，用于取消时重建 PendingIntent
        savePayload(context, reminders)
        return scheduled
    }

    /** 取消全部已排提醒。 */
    fun cancelAll(context: Context) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
            ?: return
        for (r in loadPayload(context)) {
            try {
                am.cancel(pendingIntent(context, r))
            } catch (e: Exception) {
                // 忽略：任务可能已经触发过
            }
        }
        savePayload(context, emptyList())
    }

    private fun pendingIntent(context: Context, r: Reminder): PendingIntent {
        val intent = Intent(context, Receiver::class.java).apply {
            putExtra("id", r.id)
            putExtra("channel", r.channel)
            putExtra("title", r.title)
            putExtra("body", r.body)
            putExtra("subText", r.subText)
        }
        return PendingIntent.getBroadcast(
            context,
            r.id,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    private fun savePayload(context: Context, reminders: List<Reminder>) {
        val arr = JSONArray()
        for (r in reminders) {
            arr.put(JSONObject().apply {
                put("id", r.id)
                put("at", r.triggerAtMillis)
                put("ch", r.channel)
                put("t", r.title)
                put("b", r.body)
                if (r.subText != null) put("s", r.subText)
            })
        }
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putString(KEY_PAYLOAD, arr.toString()).apply()
    }

    private fun loadPayload(context: Context): List<Reminder> {
        val raw = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(KEY_PAYLOAD, null) ?: return emptyList()
        return try {
            val arr = JSONArray(raw)
            (0 until arr.length()).map { i ->
                val o = arr.getJSONObject(i)
                Reminder(
                    id = o.getInt("id"),
                    triggerAtMillis = o.getLong("at"),
                    channel = o.getString("ch"),
                    title = o.getString("t"),
                    body = o.getString("b"),
                    subText = if (o.has("s")) o.getString("s") else null,
                )
            }
        } catch (e: Exception) {
            emptyList()
        }
    }
}
