package cn.gridnova.campus

/** Pure queue transitions for the rolling AlarmManager window. */
internal object ReminderQueue {
    const val DEFAULT_WINDOW = 48

    data class Advance(
        val candidates: List<ReminderScheduler.Reminder>,
        val nextWindow: List<ReminderScheduler.Reminder>,
    ) {
        fun missingFrom(registeredIds: Set<Int>): List<ReminderScheduler.Reminder> =
            nextWindow.filter { it.id !in registeredIds }
    }

    data class Snapshot(
        val candidateCount: Int,
        val registeredCount: Int,
        val waitingCount: Int,
        val expiredCount: Int,
        val nextAtMillis: Long?,
    )

    fun candidates(
        reminders: List<ReminderScheduler.Reminder>,
        nowMillis: Long,
    ): List<ReminderScheduler.Reminder> {
        val sorted = reminders.filter { it.triggerAtMillis > nowMillis }
            .sortedBy { it.triggerAtMillis }
        val reservedIds = sorted.map { it.id }.toSet()
        val assignedIds = mutableSetOf<Int>()
        return sorted.map { reminder ->
            if (assignedIds.add(reminder.id)) return@map reminder
            var replacement = reminder.id
            do {
                replacement = if (replacement == Int.MAX_VALUE) Int.MIN_VALUE else replacement + 1
            } while (replacement in reservedIds || replacement in assignedIds)
            assignedIds += replacement
            reminder.copy(id = replacement)
        }
    }

    fun acceptsTrigger(
        candidates: List<ReminderScheduler.Reminder>,
        registeredIds: Set<Int>,
        firedId: Int,
        windowSize: Int = DEFAULT_WINDOW,
        triggerAtMillis: Long? = null,
    ): Boolean {
        require(windowSize > 0)
        return firedId in registeredIds && candidates.take(windowSize).any {
            it.id == firedId && (triggerAtMillis == null || it.triggerAtMillis == triggerAtMillis)
        }
    }

    fun advance(
        candidates: List<ReminderScheduler.Reminder>,
        registeredIds: Set<Int>,
        firedId: Int,
        windowSize: Int = DEFAULT_WINDOW,
        nowMillis: Long? = null,
    ): Advance? {
        if (!acceptsTrigger(candidates, registeredIds, firedId, windowSize)) {
            return null
        }
        val stillRegistered = registeredIds - firedId
        val remaining = candidates.filterNot { it.id == firedId }
        // Overdue candidates that were never registered (for example while
        // waiting behind a full window during a delayed alarm burst) can no
        // longer be scheduled and must not keep occupying the rolling window.
        // Overdue registered reminders are kept: a Doze-delayed broadcast can
        // still arrive after its trigger time.
        val live = if (nowMillis == null) {
            remaining
        } else {
            remaining.filter { it.triggerAtMillis > nowMillis || it.id in stillRegistered }
        }
        return Advance(live, live.take(windowSize))
    }

    fun snapshot(
        candidates: List<ReminderScheduler.Reminder>,
        registeredIds: Set<Int>,
        nowMillis: Long,
    ): Snapshot {
        val future = candidates.filter { it.triggerAtMillis > nowMillis }
        val registered = registeredIds.intersect(future.map { it.id }.toSet())
        return Snapshot(
            candidateCount = future.size,
            registeredCount = registered.size,
            waitingCount = (future.size - registered.size).coerceAtLeast(0),
            expiredCount = candidates.count { it.triggerAtMillis <= nowMillis },
            nextAtMillis = future.minOfOrNull { it.triggerAtMillis },
        )
    }
}
