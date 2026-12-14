package cn.gridnova.campus

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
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
    fun `同一编号重新排程后拒绝旧时间的广播`() {
        val queue = reminders(1)
        val time = queue.single().triggerAtMillis
        assertTrue(ReminderQueue.acceptsTrigger(queue, setOf(0), 0, triggerAtMillis = time))
        assertFalse(ReminderQueue.acceptsTrigger(queue, setOf(0), 0, triggerAtMillis = time - 1))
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

    @Test
    fun `窗口第 48 条触发后补排第 49 条且保留延迟的已登记提醒`() {
        val queue = ReminderQueue.candidates(reminders(49), 0)
        val active = queue.take(48).map { it.id }.toSet()

        assertTrue(ReminderQueue.acceptsTrigger(queue, active, 47))
        val advance = ReminderQueue.advance(
            queue, active, 47, nowMillis = 10_047L,
        )!!

        assertEquals(48, advance.candidates.size)
        assertEquals(48, advance.nextWindow.size)
        assertEquals(48, advance.nextWindow.last().id)
        assertEquals(47, advance.candidates.indexOfFirst { it.id == 48 })
        assertEquals((0..46).toList(), advance.nextWindow.dropLast(1).map { it.id })
        assertEquals(listOf(48), advance.missingFrom(active - 47).map { it.id })
        assertFalse(ReminderQueue.acceptsTrigger(advance.candidates, active - 47, 47))
    }

    @Test
    fun `Doze 延迟的已登记提醒仍被接受而重复广播不再触发`() {
        val queue = ReminderQueue.candidates(reminders(49), 0)
        val active = queue.take(48).map { it.id }.toSet()
        val delayedNow = 10_030L

        assertTrue(ReminderQueue.acceptsTrigger(queue, active, 0))
        val advance = ReminderQueue.advance(
            queue, active, 0, nowMillis = delayedNow,
        )!!

        // 已过期但系统仍持有闹钟的 id 1..29 不能被清理；未来项 30..48 照常推进。
        assertEquals((1..48).toList(), advance.candidates.map { it.id })
        assertEquals(48, advance.nextWindow.size)
        assertEquals(listOf(48), advance.missingFrom(active - 0).map { it.id })
        assertFalse(ReminderQueue.acceptsTrigger(advance.candidates, active - 0, 0))
        assertNull(ReminderQueue.advance(advance.candidates, active - 0, 0, nowMillis = delayedNow))
    }

    @Test
    fun `已过期但从未登记的候补在推进时清理并让出窗口`() {
        val queue = ReminderQueue.candidates(reminders(51), 0)
        val active = queue.take(48).map { it.id }.toSet()

        // id 48 在等待期间过期且从未登记，id 49/50 仍是未来项。
        val advance = ReminderQueue.advance(
            queue, active, 0, nowMillis = 10_048L,
        )!!

        assertEquals((1..47).toList() + listOf(49, 50), advance.candidates.map { it.id })
        assertEquals(48, advance.nextWindow.size)
        assertTrue(advance.nextWindow.any { it.id == 49 })
        assertTrue(advance.nextWindow.none { it.id == 48 })
        assertEquals(listOf(49), advance.missingFrom(active - 0).map { it.id })
    }

    @Test
    fun `重启补排跨日过滤过期项并保持 48 条窗口与候补推进`() {
        val dayMillis = 86_400_000L
        val midnight = (1_800_000_000_000L / dayMillis) * dayMillis
        val base = midnight - 3 * 3_600_000L
        val saved = (0 until 54).map { index ->
            ReminderScheduler.Reminder(
                id = index,
                triggerAtMillis = base + index * 3_600_000L,
                channel = "class",
                title = "Course $index",
                body = "",
                subText = null,
            )
        }
        val nowAfterRestart = base + 4 * 3_600_000L + 1L

        val restored = ReminderQueue.candidates(saved, nowAfterRestart)

        // 重启前已过期 5 条，剩余 49 条跨越多个自然日且按绝对时间排序。
        assertEquals(49, restored.size)
        assertEquals((5..53).toList(), restored.map { it.id })
        assertTrue(restored.all { it.triggerAtMillis > nowAfterRestart })
        assertTrue(restored.map { it.triggerAtMillis / dayMillis }.toSet().size >= 3)

        val active = restored.take(48).map { it.id }.toSet()
        assertEquals((5..52).toList(), active.sorted())
        val advance = ReminderQueue.advance(
            restored, active, 5, nowMillis = nowAfterRestart,
        )!!
        assertEquals(48, advance.nextWindow.size)
        assertTrue(advance.nextWindow.any { it.id == 53 })
        assertEquals(listOf(53), advance.missingFrom(active - 5).map { it.id })
    }

    @Test
    fun `状态快照区分未来候选 已登记 候补与过期`() {
        val queue = reminders(4).mapIndexed { index, reminder ->
            reminder.copy(triggerAtMillis = 1_000L + index * 1_000L)
        }
        val snapshot = ReminderQueue.snapshot(queue, setOf(0, 2, 99), nowMillis = 2_500L)

        assertEquals(2, snapshot.candidateCount)
        assertEquals(1, snapshot.registeredCount)
        assertEquals(1, snapshot.waitingCount)
        assertEquals(2, snapshot.expiredCount)
        assertEquals(3_000L, snapshot.nextAtMillis)
    }
}
