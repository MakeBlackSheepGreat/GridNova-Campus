package cn.gridnova.campus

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
 * 3. 限制系统闹钟数量。触发一条时从已排序的后备队列中补一条。
 */
object ReminderScheduler {
    private const val WINDOW = ReminderQueue.DEFAULT_WINDOW
    private const val PREFS = "gridnova_reminders"
    private const val KEY_PAYLOAD = "payload"

    /**
     * 取存储 payload 的 SharedPreferences。
     *
     * 优先用 device-protected 存储：BootReceiver 声明了
     * directBootAware，会在「用户还没解锁」的阶段运行，
     * 此时普通（credential-protected）存储读不到，
     * 只有 device-protected 区可用。
     *
     * Android 7 以下没有这个 API，退回普通存储——
     * 那些版本本来也不支持 direct boot。
     */
    private fun prefs(context: Context): android.content.SharedPreferences {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            val dp = context.createDeviceProtectedStorageContext()
            dp.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        } else {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        }
    }

    /** 一条待触发的提醒。 */
    data class Reminder(
        val id: Int,
        val triggerAtMillis: Long,
        val channel: String,
        val title: String,
        val body: String,
        val subText: String?,
    )

    private data class QueueState(
        val candidates: List<Reminder>,
        val registeredIds: Set<Int>,
        val lastUpdatedAtMillis: Long,
        val failureReason: String?,
        val valid: Boolean = true,
    )

    private data class RegistrationResult(
        val registeredIds: Set<Int>,
        val failureReason: String?,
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

            // A broadcast can be delivered again or can already be stale after
            // a reschedule. Only consume ids that are still registered in the
            // active window; otherwise a duplicate broadcast would show the
            // same notification twice. If the payload itself is unreadable,
            // keep delivering so a corrupted state file cannot lose alarms.
            val state = loadPayload(context)
            val active = ReminderQueue.acceptsTrigger(
                state.candidates, state.registeredIds, id, WINDOW,
                triggerAtMillis = if (intent.hasExtra("triggerAt")) intent.getLongExtra("triggerAt", 0L) else null,
            )
            if (state.valid && !active) {
                android.util.Log.i("GridNova", "Ignoring stale or duplicate reminder $id")
                return
            }

            try {
                NotifyChannels.ensure(context)
                val notification = NotifyBuilder.build(
                    context = context,
                    channel = channel,
                    title = title,
                    body = body,
                    subText = subText,
                )
                NotifyBuilder.show(context, id, notification)
            } catch (e: Exception) {
                android.util.Log.e("GridNova", "Failed to show reminder", e)
            } finally {
                advance(context, id)
            }
        }
    }

    /**
     * 用新的提醒列表替换全部已排任务。
     *
     * @return 实际排成功的数量
     */
    fun reschedule(context: Context, reminders: List<Reminder>): Int {
        val previous = loadPayload(context)
        val queue = ReminderQueue.candidates(reminders, System.currentTimeMillis())
        if (!savePayload(context, queue, emptySet(), null)) {
            savePayload(context, previous.candidates, previous.registeredIds, previous.failureReason, previous.lastUpdatedAtMillis)
            return previous.registeredIds.size
        }
        cancelScheduled(context, previous)
        val registered = register(context, queue.take(WINDOW))
        if (!savePayload(context, queue, registered.registeredIds, registered.failureReason)) {
            cancelScheduled(context, QueueState(queue, registered.registeredIds, System.currentTimeMillis(), registered.failureReason))
            savePayload(context, previous.candidates, emptySet(), previous.failureReason, previous.lastUpdatedAtMillis)
            val restored = register(context, previous.candidates.filter { it.id in previous.registeredIds })
            savePayload(context, previous.candidates, restored.registeredIds, restored.failureReason)
            return restored.registeredIds.size
        }
        return registered.registeredIds.size
    }

    private fun advance(context: Context, id: Int) {
        val state = loadPayload(context)
        val advanced = ReminderQueue.advance(
            state.candidates, state.registeredIds, id,
            nowMillis = System.currentTimeMillis(),
        )
            ?: return
        val stillRegistered = state.registeredIds - id
        if (!savePayload(context, advanced.candidates, stillRegistered, state.failureReason)) return
        val needed = advanced.missingFrom(stillRegistered)
        val newlyRegistered = register(context, needed)
        if (!savePayload(context, advanced.candidates, stillRegistered + newlyRegistered.registeredIds, newlyRegistered.failureReason)) {
            cancelScheduled(context, QueueState(advanced.candidates, newlyRegistered.registeredIds, System.currentTimeMillis(), newlyRegistered.failureReason))
        }
    }

    private fun register(context: Context, reminders: List<Reminder>): RegistrationResult {
        val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
            ?: return RegistrationResult(emptySet(), "alarm_manager_unavailable")

        // 精确闹钟权限：Android 12+ 需要单独授权，没授权时降级为
        // setAndAllowWhileIdle（可能延迟几分钟，但不会完全不触发）
        val canExact = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            am.canScheduleExactAlarms()
        } else {
            true
        }

        val scheduled = mutableSetOf<Int>()
        val now = System.currentTimeMillis()
        var failureReason: String? = null

        for (r in reminders) {
            if (r.triggerAtMillis <= now) continue

            val pi = pendingIntent(context, r)
            try {
                if (canExact) {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        try {
                            am.setExactAndAllowWhileIdle(
                                AlarmManager.RTC_WAKEUP, r.triggerAtMillis, pi
                            )
                        } catch (e: SecurityException) {
                            // Exact-alarm access may be revoked between the
                            // capability check and this call. Fall back to the
                            // inexact idle-safe alarm that is still permitted
                            // instead of dropping this and later reminders.
                            failureReason = "alarm_registration_denied"
                            am.setAndAllowWhileIdle(
                                AlarmManager.RTC_WAKEUP, r.triggerAtMillis, pi
                            )
                        }
                    } else {
                        am.setExact(AlarmManager.RTC_WAKEUP, r.triggerAtMillis, pi)
                    }
                } else {
                    am.setAndAllowWhileIdle(
                        AlarmManager.RTC_WAKEUP, r.triggerAtMillis, pi
                    )
                }
                scheduled += r.id
            } catch (e: SecurityException) {
                failureReason = "alarm_registration_denied"
            }
        }

        if (scheduled.size < reminders.count { it.triggerAtMillis > now } && failureReason == null) {
            failureReason = "partial_registration"
        }
        return RegistrationResult(scheduled, failureReason)
    }

    /**
     * 系统重启 / 时间变更后恢复全部提醒。
     *
     * 直接从 SharedPreferences 读回上次的 payload 重新 setExact，
     * **不需要 Flutter 引擎**——开机时 Dart 侧还没起来。
     *
     * 已经过去的提醒会被 reschedule 内部过滤掉（triggerAt <= now），
     * 所以重启后不会补发一堆过期通知。
     *
     * @return 恢复的条数
     */
    fun restore(context: Context): Int {
        val saved = loadPayload(context).candidates
        if (saved.isEmpty()) return 0

        return reschedule(context, saved)
    }

    /** 取消全部已排提醒。 */
    fun cancelAll(context: Context) {
        cancelScheduled(context, loadPayload(context))
        savePayload(context, emptyList(), emptySet(), null)
    }

    private fun cancelScheduled(context: Context, state: QueueState) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
            ?: return
        for (r in state.candidates.filter { it.id in state.registeredIds }) {
            try {
                am.cancel(pendingIntent(context, r))
            } catch (e: Exception) {
                // 忽略：任务可能已经触发过
            }
        }
    }

    private fun pendingIntent(context: Context, r: Reminder): PendingIntent {
        val intent = Intent(context, Receiver::class.java).apply {
            putExtra("id", r.id)
            putExtra("triggerAt", r.triggerAtMillis)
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

    private fun savePayload(
        context: Context,
        reminders: List<Reminder>,
        registeredIds: Set<Int>,
        failureReason: String?,
        updatedAtMillis: Long = System.currentTimeMillis(),
    ): Boolean {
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
        val payload = JSONObject().apply {
            put("version", 2)
            put("candidates", arr)
            put("registered", JSONArray().apply { registeredIds.forEach(::put) })
            put("updatedAt", updatedAtMillis)
            put("failureReason", failureReason)
        }
        return prefs(context).edit().putString(KEY_PAYLOAD, payload.toString()).commit()
    }

    private fun loadPayload(context: Context): QueueState {
        val raw = prefs(context).getString(KEY_PAYLOAD, null)
            ?: return QueueState(emptyList(), emptySet(), 0L, null)
        return try {
            val root = JSONObject(raw)
            val arr = root.getJSONArray("candidates")
            val candidates = (0 until arr.length()).map { i ->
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
            val registered = root.getJSONArray("registered")
            QueueState(
                candidates,
                (0 until registered.length()).map { registered.getInt(it) }.toSet(),
                root.optLong("updatedAt", 0L),
                root.optString("failureReason").takeUnless { it.isBlank() || it == "null" },
            )
        } catch (e: Exception) {
            // Migrate the original array-only candidate payload. Its first window
            // was the only set submitted to AlarmManager.
            runCatching {
                val legacy = JSONArray(raw)
                val candidates = (0 until legacy.length()).map { i ->
                    val o = legacy.getJSONObject(i)
                    Reminder(
                        id = o.getInt("id"),
                        triggerAtMillis = o.getLong("at"),
                        channel = o.getString("ch"),
                        title = o.getString("t"),
                        body = o.getString("b"),
                        subText = if (o.has("s")) o.getString("s") else null,
                    )
                }
                QueueState(candidates, candidates.take(WINDOW).map { it.id }.toSet(), 0L, "legacy_payload")
            }.getOrDefault(QueueState(emptyList(), emptySet(), 0L, "invalid_payload", valid = false))
        }
    }

    fun status(context: Context): Map<String, Any?> {
        val state = loadPayload(context)
        val snapshot = ReminderQueue.snapshot(
            state.candidates,
            state.registeredIds,
            System.currentTimeMillis(),
        )
        return mapOf(
            "candidateCount" to snapshot.candidateCount,
            "registeredCount" to snapshot.registeredCount,
            "waitingCount" to snapshot.waitingCount,
            "expiredCount" to snapshot.expiredCount,
            "nextAt" to snapshot.nextAtMillis,
            "lastUpdatedAt" to state.lastUpdatedAtMillis.takeIf { it > 0L },
            "failureReason" to state.failureReason,
        )
    }
}
