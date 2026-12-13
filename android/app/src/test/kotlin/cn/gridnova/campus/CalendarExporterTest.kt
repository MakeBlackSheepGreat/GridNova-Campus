package cn.gridnova.campus

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.TimeZone

/**
 * CalendarExporter 的纯逻辑测试。
 *
 * 为什么要测这两个函数：
 *
 *   - parseEvents 是 Flutter ↔ Kotlin 的接口边界。它出错不抛异常，
 *     而是 catch 住返回空列表——用户看到「导出成功」，打开日历一条都没有。
 *   - buildRRule 决定了整学期的课是被折叠成一条重复事件，还是逐周写进去。
 *     判断错了，课表在系统日历里就会错位。
 */
class CalendarExporterTest {
    private val zone = TimeZone.getTimeZone("Asia/Shanghai")
    private val sample = CalendarExporter.CourseEvent("实验", null, null, 1700000000000L, 90, listOf(8, 6, 8))

    private fun rows(count: Int = 2) = List(count) { CalendarExporter.rows(sample.copy(weeks = listOf(it + 1)), zone).single() }

    @Test
    fun `新日历完整写入后才发布并清理旧日历`() {
        val calls = mutableListOf<String>()
        val n = CalendarExporter.replaceCalendar(
            rows(), { calls += "create"; 42L },
            CalendarExporter.WriteEvent { id, _ -> calls += "write:$id"; true },
            CalendarExporter.ChangeCalendar { calls += "publish:$it"; true },
            CalendarExporter.ChangeCalendar { calls += "remove-old"; true },
            CalendarExporter.DiscardCalendar { calls += "discard:$it" },
        )
        assertEquals(2, n)
        assertEquals(listOf("create", "write:42", "write:42", "publish:42", "remove-old"), calls)
    }

    @Test
    fun `插入新事件失败时保留旧日历并清理临时日历`() {
        val calls = mutableListOf<String>()
        val n = CalendarExporter.replaceCalendar(
            rows(), { 43L },
            CalendarExporter.WriteEvent { _, _ -> calls += "write"; calls.size == 1 },
            CalendarExporter.ChangeCalendar { calls += "publish"; true },
            CalendarExporter.ChangeCalendar { calls += "remove-old"; true },
            CalendarExporter.DiscardCalendar { calls += "discard:$it" },
        )
        assertEquals(-2, n)
        assertEquals(listOf("write", "write", "discard:43"), calls)
    }

    @Test
    fun `创建或发布失败时旧日历保留`() {
        val calls = mutableListOf<String>()
        val createFailed = CalendarExporter.replaceCalendar(
            rows(), { null }, CalendarExporter.WriteEvent { _, _ -> true },
            CalendarExporter.ChangeCalendar { true }, CalendarExporter.ChangeCalendar { true },
            CalendarExporter.DiscardCalendar { calls += "discard" },
        )
        assertEquals(-2, createFailed)
        assertTrue(calls.isEmpty())
        val publishFailed = CalendarExporter.replaceCalendar(
            rows(1), { 44L }, CalendarExporter.WriteEvent { _, _ -> true },
            CalendarExporter.ChangeCalendar { false },
            CalendarExporter.ChangeCalendar { calls += "remove-old"; true },
            CalendarExporter.DiscardCalendar { calls += "discard:$it" },
        )
        assertEquals(-2, publishFailed)
        assertEquals(listOf("discard:44"), calls)
    }

    @Test
    fun `发布成功后清理旧日历失败仍保留新日历`() {
        val calls = mutableListOf<String>()
        val n = CalendarExporter.replaceCalendar(
            rows(1), { 45L },
            CalendarExporter.WriteEvent { _, _ -> true },
            CalendarExporter.ChangeCalendar { calls += "publish"; true },
            CalendarExporter.ChangeCalendar { calls += "remove-old"; false },
            CalendarExporter.DiscardCalendar { calls += "discard:$it" },
        )
        assertEquals(1, n)
        assertEquals(listOf("publish", "remove-old"), calls)
    }

    @Test
    fun `隔周课程只写实际周且不重复`() {
        val rows = CalendarExporter.rows(sample, zone)
        assertEquals(listOf(sample.firstStartMillis, sample.firstStartMillis + 14 * 86400000L), rows.map { it.start })
        assertTrue(rows.all { it.rule == null })
    }

    @Test
    fun `连续周保持单条重复事件 单周使用独立事件 空周不写入`() {
        fun plan(vararg weeks: Int) = CalendarExporter.rows(sample.copy(weeks = weeks.toList()), zone)
        assertEquals("FREQ=WEEKLY;COUNT=3", plan(7, 6, 8).single().rule)
        assertNull(plan(6).single().rule)
        assertTrue(plan().isEmpty())
    }


    // ── parseEvents ──────────────────────────────────────────

    @Test
    fun `解析完整字段`() {
        val json = """
            [{"name":"高等数学","location":"东八 A101","teacher":"张三",
              "start":1700000000000,"minutes":100,"weeks":[1,2,3]}]
        """.trimIndent()

        val events = CalendarExporter.parseEvents(json)

        assertEquals(1, events.size)
        val e = events[0]
        assertEquals("高等数学", e.courseName)
        assertEquals("东八 A101", e.location)
        assertEquals("张三", e.teacher)
        assertEquals(1700000000000L, e.firstStartMillis)
        assertEquals(100, e.durationMinutes)
        assertEquals(listOf(1, 2, 3), e.weeks)
    }

    @Test
    fun `可选字段缺失时为 null`() {
        // 地点和老师是可选的——没排教室的课不该让整条解析失败。
        val json = """
            [{"name":"体育","start":1700000000000,"minutes":90,"weeks":[5]}]
        """.trimIndent()

        val events = CalendarExporter.parseEvents(json)

        assertEquals(1, events.size)
        assertNull(events[0].location)
        assertNull(events[0].teacher)
    }

    @Test
    fun `空数组解析为空列表`() {
        assertTrue(CalendarExporter.parseEvents("[]").isEmpty())
    }

    @Test
    fun `坏 JSON 不抛异常而是返回空`() {
        // 这是刻意的：导出失败不该让应用崩掉。
        // 但正因为它静默，才必须有测试盯着——否则哪天解析全挂了也没人知道。
        assertTrue(CalendarExporter.parseEvents("not json").isEmpty())
        assertTrue(CalendarExporter.parseEvents("").isEmpty())
        assertTrue(CalendarExporter.parseEvents("{}").isEmpty())
    }

    @Test
    fun `缺必需字段时整条丢弃`() {
        // 少了 name 的那条解析不了，不应该把剩下的也带崩。
        val json = """
            [{"start":1700000000000,"minutes":100,"weeks":[1]}]
        """.trimIndent()
        assertTrue(CalendarExporter.parseEvents(json).isEmpty())
    }

    @Test
    fun `多条事件顺序保持不变`() {
        val json = """
            [{"name":"A","start":1,"minutes":45,"weeks":[1]},
             {"name":"B","start":2,"minutes":45,"weeks":[2]},
             {"name":"C","start":3,"minutes":45,"weeks":[3]}]
        """.trimIndent()

        val events = CalendarExporter.parseEvents(json)
        assertEquals(listOf("A", "B", "C"), events.map { it.courseName })
    }

    // ── buildRRule ───────────────────────────────────────────

    @Test
    fun `连续周生成按周重复`() {
        assertEquals("FREQ=WEEKLY;COUNT=3", CalendarExporter.buildRRule(listOf(1, 2, 3)))
        assertEquals("FREQ=WEEKLY;COUNT=16", CalendarExporter.buildRRule((1..16).toList()))
    }

    @Test
    fun `乱序的连续周也能识别`() {
        // Flutter 侧不保证有序，这里要先排序再判断。
        assertEquals("FREQ=WEEKLY;COUNT=3", CalendarExporter.buildRRule(listOf(3, 1, 2)))
    }

    @Test
    fun `不连续周返回 null 交给调用方逐周写`() {
        // RRULE 的 BYWEEKNO 是「年内的第几周」，不是「学期第几周」，
        // 语义对不上，所以不连续的只能逐条写。
        assertNull(CalendarExporter.buildRRule(listOf(1, 3, 5)))
        assertNull(CalendarExporter.buildRRule(listOf(2, 4)))
    }

    @Test
    fun `单周生成 COUNT=1`() {
        assertEquals("FREQ=WEEKLY;COUNT=1", CalendarExporter.buildRRule(listOf(7)))
    }

    @Test
    fun `空周返回 null`() {
        assertNull(CalendarExporter.buildRRule(emptyList()))
    }
}
