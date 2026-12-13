package cn.gridnova.campus

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

private const val WIDGET_PREFS = "campus_widgets"
private const val WIDGET_DATA = "snapshot"

abstract class CampusWidgetProvider : AppWidgetProvider() {
    protected abstract val layoutId: Int
    protected abstract fun content(snapshot: JSONObject): Pair<String, String>

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val snapshot = readSnapshot(context)
        ids.forEach { id ->
            val views = RemoteViews(context.packageName, layoutId)
            val (title, body) = content(snapshot)
            views.setTextViewText(R.id.widget_title, title)
            views.setTextViewText(R.id.widget_content, body)
            views.setTextViewText(R.id.widget_footer, "格新校园 · 点按打开")
            val intent = Intent(context, MainActivity::class.java).apply {
                action = Intent.ACTION_MAIN
                addCategory(Intent.CATEGORY_LAUNCHER)
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra("campus_widget", javaClass.simpleName)
                putExtra(
                    "route",
                    if (this@CampusWidgetProvider is ExamOverviewWidgetProvider) {
                        "/campus"
                    } else {
                        "/timetable"
                    },
                )
            }
            val pending = PendingIntent.getActivity(
                context, id, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            views.setOnClickPendingIntent(R.id.widget_root, pending)
            manager.updateAppWidget(id, views)
        }
    }

    companion object {
        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            listOf(
                NextClassWidgetProvider::class.java,
                TodayScheduleWidgetProvider::class.java,
                ExamOverviewWidgetProvider::class.java,
            ).forEach { provider ->
                val component = ComponentName(context, provider)
                val ids = manager.getAppWidgetIds(component)
                if (ids.isNotEmpty()) {
                    val intent = Intent(context, provider).apply {
                        action = AppWidgetManager.ACTION_APPWIDGET_UPDATE
                        putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
                    }
                    context.sendBroadcast(intent)
                }
            }
        }

        fun clear(context: Context) {
            context.getSharedPreferences(WIDGET_PREFS, Context.MODE_PRIVATE)
                .edit().remove(WIDGET_DATA).apply()
            refresh(context)
        }

        fun save(context: Context, raw: String) {
            context.getSharedPreferences(WIDGET_PREFS, Context.MODE_PRIVATE)
                .edit().putString(WIDGET_DATA, raw).apply()
            refresh(context)
        }

        private fun readSnapshot(context: Context): JSONObject = try {
            JSONObject(
                context.getSharedPreferences(WIDGET_PREFS, Context.MODE_PRIVATE)
                    .getString(WIDGET_DATA, "{}") ?: "{}",
            )
        } catch (_: Exception) {
            JSONObject()
        }

        internal fun json(context: Context): JSONObject = readSnapshot(context)
        internal fun clock(epoch: Long): String =
            SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date(epoch))
        internal fun date(epoch: Long): String =
            SimpleDateFormat("M月d日", Locale.getDefault()).format(Date(epoch))
        internal fun locked(snapshot: JSONObject): Boolean =
            snapshot.optBoolean("locked", false)
        internal fun expired(snapshot: JSONObject): Boolean {
            val generated = snapshot.optLong("generatedAt", 0L)
            if (generated <= 0L) return false
            val format = SimpleDateFormat("yyyyMMdd", Locale.ROOT)
            return format.format(Date(generated)) != format.format(Date())
        }
    }
}

class NextClassWidgetProvider : CampusWidgetProvider() {
    override val layoutId = R.layout.widget_next_class
    override fun content(snapshot: JSONObject): Pair<String, String> {
        if (locked(snapshot)) return "下节课" to "解锁应用后查看课表"
        if (expired(snapshot)) return "下节课" to "打开应用刷新今日安排"
        val list = snapshot.optJSONArray("nextClasses")
        if (list == null || list.length() == 0) return "下节课" to "暂无待上课程"
        val item = list.optJSONObject(0) ?: return "下节课" to "暂无待上课程"
        val time = CampusWidgetProvider.clock(item.optLong("startAt"))
        val place = item.optString("location").ifBlank { "地点待定" }
        return "$time · ${item.optString("name", "课程")}" to place
    }
}

class TodayScheduleWidgetProvider : CampusWidgetProvider() {
    override val layoutId = R.layout.widget_today_schedule
    override fun content(snapshot: JSONObject): Pair<String, String> {
        if (locked(snapshot)) return "今日课表" to "解锁应用后查看课表"
        if (expired(snapshot)) return "今日课表" to "打开应用刷新今日安排"
        val list = snapshot.optJSONArray("today")
        if (list == null || list.length() == 0) return "今日剩余课程" to "今天没有待上课程"
        val lines = (0 until minOf(4, list.length())).mapNotNull { index ->
            val item = list.optJSONObject(index) ?: return@mapNotNull null
            "${CampusWidgetProvider.clock(item.optLong("startAt"))}  ${item.optString("name")} · " +
                item.optString("location").ifBlank { "地点待定" }
        }
        return "今日剩余 ${list.length()} 节" to lines.joinToString("\n")
    }
}

class ExamOverviewWidgetProvider : CampusWidgetProvider() {
    override val layoutId = R.layout.widget_exam_overview
    override fun content(snapshot: JSONObject): Pair<String, String> {
        if (locked(snapshot)) return "近期安排" to "解锁应用后查看"
        if (expired(snapshot)) return "近期安排" to "打开应用刷新课程与考试"
        val lines = mutableListOf<String>()
        val today = snapshot.optJSONArray("today")
        if (today != null) {
            for (i in 0 until minOf(4, today.length())) {
                val item = today.optJSONObject(i) ?: continue
                lines += "${CampusWidgetProvider.clock(item.optLong("startAt"))}  ${item.optString("name")}"
            }
        }
        val exams = snapshot.optJSONArray("exams")
        if (exams != null && exams.length() > 0) lines += "考试"
        if (exams != null) {
            for (i in 0 until minOf(4, exams.length())) {
                val item = exams.optJSONObject(i) ?: continue
                lines += "${CampusWidgetProvider.date(item.optLong("startAt"))}  ${item.optString("name")} " +
                    item.optString("time")
            }
        }
        return "今日课程 · 近期考试" to lines.take(8).ifEmpty { listOf("暂无近期课程或考试") }.joinToString("\n")
    }
}
