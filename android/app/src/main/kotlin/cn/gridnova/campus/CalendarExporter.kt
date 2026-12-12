package cn.gridnova.campus

import android.Manifest
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.provider.CalendarContract
import android.util.Log
import androidx.annotation.VisibleForTesting
import androidx.core.content.ContextCompat
import org.json.JSONArray
import java.util.Calendar
import java.util.TimeZone

/**
 * 课程导出到系统日历。
 *
 * 做法：创建一条专用日历「格新校园」，所有课程事件写进去。
 * 重新导出时先删掉这条日历再重建——比逐条 diff 简单可靠，
 * 代价是用户如果手动改过某个事件，重导会覆盖。
 *
 * 只申请 READ/WRITE_CALENDAR，不碰其他日历。
 */
object CalendarExporter {
    private const val TAG = "CalendarExport"
    private const val ACCOUNT = "gridnova-campus@local"
    private const val CAL_NAME = "格新校园"

    data class CourseEvent(
        val courseName: String,
        val location: String?,
        val teacher: String?,
        /** 第一次上课的时间戳（毫秒） */
        val firstStartMillis: Long,
        val durationMinutes: Int,
        /** 第几周上课，1 基 */
        val weeks: List<Int>,
    )

    internal data class CalendarRow(val event: CourseEvent, val start: Long, val rule: String?)

    // firstStartMillis corresponds to the earliest week. Use local calendar days
    // so each occurrence keeps its wall-clock time across offset changes.
    internal fun rows(event: CourseEvent, zone: TimeZone): List<CalendarRow> {
        val weeks = event.weeks.distinct().sorted()
        if (weeks.isEmpty() || weeks.first() < 1 || event.durationMinutes <= 0) return emptyList()
        val rule = if (weeks.size > 1) buildRRule(weeks) else null
        if (rule != null) return listOf(CalendarRow(event, event.firstStartMillis, rule))
        return weeks.map { week ->
            val start = Calendar.getInstance(zone).apply {
                timeInMillis = event.firstStartMillis
                add(Calendar.DATE, 7 * (week - weeks.first()))
            }
            CalendarRow(event, start.timeInMillis, null)
        }
    }

    fun hasPermission(context: Context): Boolean {
        val read = ContextCompat.checkSelfPermission(
            context, Manifest.permission.READ_CALENDAR
        ) == PackageManager.PERMISSION_GRANTED
        val write = ContextCompat.checkSelfPermission(
            context, Manifest.permission.WRITE_CALENDAR
        ) == PackageManager.PERMISSION_GRANTED
        return read && write
    }

    /**
     * 导出全部课程。
     *
     * @return 写入的事件数；-1 表示没有权限
     */
    fun export(context: Context, events: List<CourseEvent>): Int {
        if (!hasPermission(context)) return -1

        val zone = TimeZone.getDefault()
        val entries = events.flatMap { rows(it, zone) }
        if (entries.isEmpty()) return 0
        val resolver = context.contentResolver
        deleteOurCalendar(context)

        // 1. 创建日历
        val tz = zone.id
        val calValues = ContentValues().apply {
            put(CalendarContract.Calendars.ACCOUNT_NAME, ACCOUNT)
            put(CalendarContract.Calendars.ACCOUNT_TYPE, CalendarContract.ACCOUNT_TYPE_LOCAL)
            put(CalendarContract.Calendars.NAME, CAL_NAME)
            put(CalendarContract.Calendars.CALENDAR_DISPLAY_NAME, CAL_NAME)
            put(CalendarContract.Calendars.CALENDAR_COLOR, 0xFF4C8DFF.toInt())
            put(CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL,
                CalendarContract.Calendars.CAL_ACCESS_OWNER)
            put(CalendarContract.Calendars.OWNER_ACCOUNT, ACCOUNT)
            put(CalendarContract.Calendars.CALENDAR_TIME_ZONE, tz)
            put(CalendarContract.Calendars.VISIBLE, 1)
            put(CalendarContract.Calendars.SYNC_EVENTS, 1)
        }

        val calUri = try {
            resolver.insert(CalendarContract.Calendars.CONTENT_URI, calValues)
        } catch (e: SecurityException) {
            Log.w(TAG, "创建日历失败", e); null
        } ?: return 0

        val calId = ContentUris.parseId(calUri)

        // 2. 写入事件
        var written = 0
        for ((ev, start, rrule) in entries) {
            val values = ContentValues().apply {
                put(CalendarContract.Events.CALENDAR_ID, calId)
                put(CalendarContract.Events.TITLE, ev.courseName)
                put(CalendarContract.Events.DTSTART, start)
                if (rrule == null) {
                    put(CalendarContract.Events.DTEND, start + ev.durationMinutes * 60_000L)
                } else {
                    put(CalendarContract.Events.DURATION, "PT${ev.durationMinutes}M")
                    put(CalendarContract.Events.RRULE, rrule)
                }
                put(CalendarContract.Events.EVENT_TIMEZONE, tz)
                put(CalendarContract.Events.EVENT_LOCATION, ev.location ?: "")
                put(CalendarContract.Events.DESCRIPTION,
                    ev.teacher?.let { "教师：$it" } ?: "")
                put(CalendarContract.Events.HAS_ALARM, 0)
            }
            try {
                if (resolver.insert(CalendarContract.Events.CONTENT_URI, values) != null) {
                    written++
                }
            } catch (e: Exception) {
                Log.w(TAG, "写入事件失败: ${ev.courseName}", e)
            }
        }
        return if (written == entries.size) written else -2
    }

    /** 删除我们自己创建的日历（连带全部事件）。 */
    fun deleteOurCalendar(context: Context): Boolean {
        if (!hasPermission(context)) return false
        val resolver = context.contentResolver
        return try {
            val cursor = resolver.query(
                CalendarContract.Calendars.CONTENT_URI,
                arrayOf(CalendarContract.Calendars._ID),
                "${CalendarContract.Calendars.ACCOUNT_NAME} = ?",
                arrayOf(ACCOUNT),
                null
            )
            val ids = mutableListOf<Long>()
            cursor?.use {
                while (it.moveToNext()) ids.add(it.getLong(0))
            }
            for (id in ids) {
                resolver.delete(
                    ContentUris.withAppendedId(CalendarContract.Calendars.CONTENT_URI, id),
                    null, null
                )
            }
            ids.isNotEmpty()
        } catch (e: Exception) {
            Log.w(TAG, "删除旧日历失败", e)
            false
        }
    }

    /**
     * 由周次列表生成 RRULE。
     *
     * 连续周（如 1-16）用 COUNT 表达最简洁；
     * 不连续（如 1,3,5,7）需要 BYWEEKNO，但 BYWEEKNO 是「年内的第几周」
     * 而不是「学期第几周」，语义不同。
     *
     * 所以这里对不连续的情况返回 null，由调用方改成逐周写入。
     */
    @VisibleForTesting
    internal fun buildRRule(weeks: List<Int>): String? {
        if (weeks.isEmpty()) return null
        val sorted = weeks.sorted()
        val isConsecutive = sorted.indices.all {
            it == 0 || sorted[it] == sorted[it - 1] + 1
        }
        return if (isConsecutive) {
            "FREQ=WEEKLY;COUNT=${sorted.size}"
        } else {
            null
        }
    }

    /** 把事件序列化成 JSON（给 Flutter 侧传参用）。 */
    fun parseEvents(json: String): List<CourseEvent> {
        return try {
            val arr = JSONArray(json)
            (0 until arr.length()).map { i ->
                val o = arr.getJSONObject(i)
                val weeksArr = o.getJSONArray("weeks")
                CourseEvent(
                    courseName = o.getString("name"),
                    location = if (o.has("location")) o.getString("location") else null,
                    teacher = if (o.has("teacher")) o.getString("teacher") else null,
                    firstStartMillis = o.getLong("start"),
                    durationMinutes = o.getInt("minutes"),
                    weeks = (0 until weeksArr.length()).map { weeksArr.getInt(it) },
                )
            }
        } catch (e: Exception) {
            emptyList()
        }
    }
}
