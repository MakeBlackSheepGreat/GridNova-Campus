package cn.gridnova.campus

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject

object LiveUpdateScheduler {
    private const val PREFS = "gridnova_live_updates"
    private const val KEY_WINDOWS = "windows"

    private data class Window(
        val key: String,
        val title: String,
        val subtitle: String,
        val startedAt: Long,
        val endsAt: Long,
    ) {
        val id: Int get() = key.hashCode()
    }

    class Receiver : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            val title = intent.getStringExtra("title") ?: return
            val subtitle = intent.getStringExtra("subtitle") ?: "课程进行中"
            val startedAt = intent.getLongExtra("startedAt", 0L)
            val endsAt = intent.getLongExtra("endsAt", 0L)
            if (endsAt <= System.currentTimeMillis()) return
            NotifyChannels.ensure(context)
            LiveUpdates.start(context, title, subtitle, startedAt, endsAt)
        }
    }

    fun schedule(context: Context, values: List<Map<String, Any?>>): Boolean {
        cancelRegistered(context)
        val now = System.currentTimeMillis()
        val windows = values.mapNotNull { value ->
            val key = value["key"] as? String ?: return@mapNotNull null
            val title = value["title"] as? String ?: return@mapNotNull null
            val startedAt = (value["startedAt"] as? Number)?.toLong()
                ?: return@mapNotNull null
            val endsAt = (value["endsAt"] as? Number)?.toLong()
                ?: return@mapNotNull null
            if (endsAt <= startedAt || endsAt <= now) return@mapNotNull null
            Window(
                key,
                title,
                value["subtitle"] as? String ?: "课程进行中",
                startedAt,
                endsAt,
            )
        }
        save(context, windows)
        return register(context, windows)
    }

    fun restore(context: Context): Int {
        val saved = load(context).filter { it.endsAt > System.currentTimeMillis() }
        val count = saved.count { it.startedAt > System.currentTimeMillis() }
        return if (schedule(context, saved.map(::toMap))) count else 0
    }

    private fun register(context: Context, windows: List<Window>): Boolean {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
            ?: return false
        var success = true
        val exactAllowed = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || manager.canScheduleExactAlarms()
        for (window in windows) {
            if (window.startedAt <= System.currentTimeMillis()) {
                if (window.endsAt > System.currentTimeMillis()) {
                    LiveUpdates.start(
                        context,
                        window.title,
                        window.subtitle,
                        window.startedAt,
                        window.endsAt,
                    )
                }
                continue
            }
            val pending = pendingIntent(context, window)
            try {
                if (exactAllowed) {
                    manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, window.startedAt, pending)
                } else {
                    manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, window.startedAt, pending)
                }
            } catch (_: SecurityException) {
                success = false
                try {
                    manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, window.startedAt, pending)
                } catch (_: Exception) {
                    success = false
                }
            } catch (_: Exception) {
                success = false
            }
        }
        return success
    }

    private fun cancelRegistered(context: Context) {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        for (window in load(context)) {
            runCatching { manager.cancel(pendingIntent(context, window)) }
        }
    }

    private fun pendingIntent(context: Context, window: Window): PendingIntent {
        val intent = Intent(context, Receiver::class.java).apply {
            putExtra("title", window.title)
            putExtra("subtitle", window.subtitle)
            putExtra("startedAt", window.startedAt)
            putExtra("endsAt", window.endsAt)
        }
        return PendingIntent.getBroadcast(
            context,
            window.id,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun prefs(context: Context) =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            context.createDeviceProtectedStorageContext().getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        } else {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        }

    private fun save(context: Context, windows: List<Window>) {
        val array = JSONArray()
        windows.forEach { window ->
            array.put(JSONObject().apply {
                put("key", window.key)
                put("title", window.title)
                put("subtitle", window.subtitle)
                put("startedAt", window.startedAt)
                put("endsAt", window.endsAt)
            })
        }
        prefs(context).edit().putString(KEY_WINDOWS, array.toString()).apply()
    }

    private fun load(context: Context): List<Window> = runCatching {
        val array = JSONArray(prefs(context).getString(KEY_WINDOWS, "[]"))
        (0 until array.length()).mapNotNull { index ->
            val item = array.optJSONObject(index) ?: return@mapNotNull null
            Window(
                item.optString("key"),
                item.optString("title"),
                item.optString("subtitle"),
                item.optLong("startedAt"),
                item.optLong("endsAt"),
            )
        }
    }.getOrDefault(emptyList())

    private fun toMap(window: Window): Map<String, Any?> = mapOf(
        "key" to window.key,
        "title" to window.title,
        "subtitle" to window.subtitle,
        "startedAt" to window.startedAt,
        "endsAt" to window.endsAt,
    )
}
