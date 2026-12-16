package com.wallit.wallit.backup

import java.util.Calendar

/**
 * مواعيد النسخ التلقائي. كل موعد هو "يوم"، والنسخة بتتعمل أول ما الموبايل
 * يقدر بعد بداية اليوم ده (أندرويد مش بيضمن ساعة بالظبط).
 *
 * - daily: كل يوم.
 * - weekly: يوم [weekday] من كل أسبوع (بترقيم Calendar: 1 = الأحد ... 7 = السبت).
 * - monthly: يوم [dayOfMonth] من كل شهر، ولو الشهر أقصر (مثلاً 31 في فبراير) بيبقى آخر يوم فيه.
 */
data class BackupSchedule(val frequency: String, val weekday: Int, val dayOfMonth: Int) {

    /** آخر موعد بدايته قبل أو عند [now]. */
    fun lastSlot(now: Calendar): Calendar {
        val c = startOfDay(now)
        when (frequency) {
            WEEKLY -> c.add(Calendar.DAY_OF_MONTH, -((c.get(Calendar.DAY_OF_WEEK) - weekday + 7) % 7))
            MONTHLY -> {
                if (c.get(Calendar.DAY_OF_MONTH) < clampDay(c)) {
                    c.set(Calendar.DAY_OF_MONTH, 1)
                    c.add(Calendar.MONTH, -1)
                }
                c.set(Calendar.DAY_OF_MONTH, clampDay(c))
            }
        }
        return c
    }

    /** الموعد اللي بعد [slot] مباشرة. */
    fun slotAfter(slot: Calendar): Calendar {
        val c = startOfDay(slot)
        when (frequency) {
            WEEKLY -> c.add(Calendar.DAY_OF_MONTH, 7)
            MONTHLY -> {
                c.set(Calendar.DAY_OF_MONTH, 1)
                c.add(Calendar.MONTH, 1)
                c.set(Calendar.DAY_OF_MONTH, clampDay(c))
            }
            else -> c.add(Calendar.DAY_OF_MONTH, 1)
        }
        return c
    }

    /** محتاجين نسخة دلوقتي؟ (مفيش نسخة من ساعة آخر موعد). */
    fun isDue(now: Calendar, lastRunMs: Long): Boolean = lastRunMs < lastSlot(now).timeInMillis

    /** بداية يوم النسخة الجاية: النهارده لو متأخرين، أو الموعد الجاي. */
    fun nextRun(now: Calendar, lastRunMs: Long): Calendar =
        if (isDue(now, lastRunMs)) startOfDay(now) else slotAfter(lastSlot(now))

    private fun clampDay(c: Calendar) = dayOfMonth.coerceIn(1, c.getActualMaximum(Calendar.DAY_OF_MONTH))

    companion object {
        const val DAILY = "daily"
        const val WEEKLY = "weekly"
        const val MONTHLY = "monthly"

        fun startOfDay(c: Calendar): Calendar = (c.clone() as Calendar).apply {
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
    }
}
