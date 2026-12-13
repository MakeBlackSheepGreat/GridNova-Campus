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

    fun advance(
        candidates: List<ReminderScheduler.Reminder>,
        registeredIds: Set<Int>,
        firedId: Int,
        windowSize: Int = DEFAULT_WINDOW,
    ): Advance? {
        require(windowSize > 0)
        if (firedId !in registeredIds || candidates.take(windowSize).none { it.id == firedId }) {
            return null
        }
        val remaining = candidates.filterNot { it.id == firedId }
        return Advance(remaining, remaining.take(windowSize))
    }
}
