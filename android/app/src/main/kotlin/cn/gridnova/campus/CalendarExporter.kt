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
 * 新事件全部写入后才替换旧日历，
 * 该专用日历中的手动改动会被重导覆盖。
 *
 * 只申请 READ/WRITE_CALENDAR，不碰其他日历。
 */
object CalendarExporter {
    private const val TAG = "CalendarExport"
    private fun account(context: Context) = if (context.packageName.endsWith(".debug"))
        "gridnova-campus-debug@local" else "gridnova-campus@local"

    private fun calendars(context: Context) = CalendarContract.Calendars.CONTENT_URI.buildUpon()
        .appendQueryParameter(CalendarContract.CALLER_IS_SYNCADAPTER, "true")
        .appendQueryParameter(CalendarContract.Calendars.ACCOUNT_NAME, account(context))
        .appendQueryParameter(CalendarContract.Calendars.ACCOUNT_TYPE, CalendarContract.ACCOUNT_TYPE_LOCAL)
        .build()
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
    internal fun interface WriteEvent { fun write(calendarId: Long, row: CalendarRow): Boolean }
    internal fun interface ChangeCalendar { fun change(calendarId: Long): Boolean }
    internal fun interface DiscardCalendar { fun discard(calendarId: Long) }

    /** Stage all new events before publishing the calendar and retiring the old one. */
    @VisibleForTesting
    internal fun replaceCalendar(
        rows: List<CalendarRow>,
        createCalendar: () -> Long?,
        writeEvent: WriteEvent,
        publishCalendar: ChangeCalendar,
        removePreviousCalendars: ChangeCalendar,
        discardNewCalendar: DiscardCalendar,
    ): Int {
        if (rows.isEmpty()) return 0
        val newId = try { createCalendar() } catch (e: Exception) {
            null
        } ?: return -2
        try {
            for (row in rows) {
                if (!writeEvent.write(newId, row)) {
                    discardNewCalendar.discard(newId)
                    return -2
                }
            }
            if (!publishCalendar.change(newId)) {
                discardNewCalendar.discard(newId)
                return -2
            }
            // The replacement is now live. Cleanup failure can leave duplicates,
            // but removing the valid replacement could lose all exported events.
            runCatching { removePreviousCalendars.change(newId) }
            return rows.size
        } catch (e: Exception) {
            try { discardNewCalendar.discard(newId) } catch (cleanup: Exception) {
                // The next successful export also removes unfinished calendars.
            }
            return -2
        }
    }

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
        val tz = zone.id
        val metadata = ContentValues().apply {
            put(CalendarContract.Calendars.ACCOUNT_NAME, account(context))
            put(CalendarContract.Calendars.ACCOUNT_TYPE, CalendarContract.ACCOUNT_TYPE_LOCAL)
            put(CalendarContract.Calendars.NAME, CAL_NAME)
            put(CalendarContract.Calendars.CALENDAR_DISPLAY_NAME, CAL_NAME)
            put(CalendarContract.Calendars.CALENDAR_COLOR, 0xFF4C8DFF.toInt())
            put(CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL,
                CalendarContract.Calendars.CAL_ACCESS_OWNER)
            put(CalendarContract.Calendars.OWNER_ACCOUNT, account(context))
            put(CalendarContract.Calendars.CALENDAR_TIME_ZONE, tz)
            put(CalendarContract.Calendars.VISIBLE, 0)
            put(CalendarContract.Calendars.SYNC_EVENTS, 0)
        }
        return replaceCalendar(
            rows = entries,
            createCalendar = {
                val uri = resolver.insert(calendars(context), metadata)
                uri?.let(ContentUris::parseId)
            },
            writeEvent = WriteEvent { calendarId, row ->
                val ev = row.event
                val values = ContentValues().apply {
                    put(CalendarContract.Events.CALENDAR_ID, calendarId)
                    put(CalendarContract.Events.TITLE, ev.courseName)
                    put(CalendarContract.Events.DTSTART, row.start)
                    if (row.rule == null) {
                        put(CalendarContract.Events.DTEND, row.start + ev.durationMinutes * 60_000L)
                    } else {
                        put(CalendarContract.Events.DURATION, "PT${ev.durationMinutes}M")
                        put(CalendarContract.Events.RRULE, row.rule)
                    }
                    put(CalendarContract.Events.EVENT_TIMEZONE, tz)
                    put(CalendarContract.Events.EVENT_LOCATION, ev.location ?: "")
                    put(CalendarContract.Events.DESCRIPTION, ev.teacher?.let { "教师：$it" } ?: "")
                    put(CalendarContract.Events.HAS_ALARM, 0)
                }
                try {
                    resolver.insert(CalendarContract.Events.CONTENT_URI, values) != null
                } catch (e: Exception) {
                    Log.w(TAG, "写入事件失败", e); false
                }
            },
            publishCalendar = ChangeCalendar { calendarId ->
                resolver.update(
                    ContentUris.withAppendedId(calendars(context), calendarId),
                    ContentValues().apply {
                        put(CalendarContract.Calendars.NAME, CAL_NAME)
                        put(CalendarContract.Calendars.CALENDAR_DISPLAY_NAME, CAL_NAME)
                        put(CalendarContract.Calendars.VISIBLE, 1)
                        put(CalendarContract.Calendars.SYNC_EVENTS, 1)
                    }, null, null,
                ) == 1
            },
            removePreviousCalendars = ChangeCalendar { keepId -> deleteOurCalendar(context, keepId) },
            discardNewCalendar = DiscardCalendar { id ->
                resolver.delete(ContentUris.withAppendedId(calendars(context), id), null, null)
            },
        )
    }

    /** 删除我们自己创建的日历（连带全部事件）。 */
    fun deleteOurCalendar(context: Context, exceptId: Long? = null): Boolean {
        if (!hasPermission(context)) return false
        val resolver = context.contentResolver
        return try {
            val filter = "${CalendarContract.Calendars.ACCOUNT_NAME} = ? AND " +
                "${CalendarContract.Calendars.ACCOUNT_TYPE} = ? AND ${CalendarContract.Calendars.NAME} = ?" +
                if (exceptId != null) " AND ${CalendarContract.Calendars._ID} != ?" else ""
            val args = mutableListOf(account(context), CalendarContract.ACCOUNT_TYPE_LOCAL, CAL_NAME)
            if (exceptId != null) args += exceptId.toString()
            val ids = mutableListOf<Long>()
            resolver.query(
                calendars(context), arrayOf(CalendarContract.Calendars._ID), filter, args.toTypedArray(), null,
            )?.use { cursor -> while (cursor.moveToNext()) ids += cursor.getLong(0) }
            var succeeded = true
            for (id in ids) {
                val removed = resolver.delete(ContentUris.withAppendedId(calendars(context), id), null, null) > 0
                if (!removed) succeeded = false
            }
            succeeded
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
