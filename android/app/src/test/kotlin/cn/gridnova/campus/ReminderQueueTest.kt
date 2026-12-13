package cn.gridnova.campus

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ReminderQueueTest {
    private fun reminders(count: Int) = (0 until count).map { index ->
        ReminderScheduler.Reminder(
            id = index,
            triggerAtMillis = 10_000L + index,
            channel = "class",
            title = "Course $index",
            body = "",
            subText = null,
        )
    }

    @Test
    fun `候选队列排除过期并按时间排序`() {
        val list = listOf(reminders(3)[2], reminders(3)[0].copy(triggerAtMillis = 999), reminders(3)[0])

        assertEquals(listOf(0, 2), ReminderQueue.candidates(list, 1_000).map { it.id })
    }

    @Test
    fun `0 48 49 和 100 条使用固定注册窗口并逐条补排`() {
        for (count in listOf(0, 48, 49, 100)) {
            val queue = ReminderQueue.candidates(reminders(count), 0)
            assertEquals(minOf(count, 48), queue.take(48).size)
            if (count > 48) {
                val first = ReminderQueue.advance(queue, queue.take(48).map { it.id }.toSet(), 0)!!
                assertEquals(count - 1, first.candidates.size)
                assertEquals(listOf(1, 2, 3), first.nextWindow.take(3).map { it.id })
                assertEquals(48, first.nextWindow.size)
                assertEquals(47, first.candidates.indexOfFirst { it.id == 48 })
            }
        }
    }

    @Test
    fun `过期队列项或重复广播不改变候选队列`() {
        val queue = ReminderQueue.candidates(reminders(50), 0)
        val active = queue.take(48).map { it.id }.toSet()

        assertNull(ReminderQueue.advance(queue, active, 49))
        assertNull(ReminderQueue.advance(queue, active - 0, 0))
    }

    @Test
    fun `窗口内先前注册失败的候选会在下一次推进时重试`() {
        val queue = ReminderQueue.candidates(reminders(60), 0)
        val active = queue.take(48).map { it.id }.toSet() - 5
        val advance = ReminderQueue.advance(queue, active, 0)!!

        assertEquals(setOf(5, 48), advance.missingFrom(active).map { it.id }.toSet())
    }

    @Test
    fun `相同 PendingIntent id 冲突时分配替代 id 保留两条提醒`() {
        val list = listOf(reminders(2)[0], reminders(2)[1].copy(id = 0))

        val resolved = ReminderQueue.candidates(list, 0)
        assertEquals(2, resolved.size)
        assertEquals(2, resolved.map { it.id }.toSet().size)
    }
}
