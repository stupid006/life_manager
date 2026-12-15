package com.lifemanager.life_manager

import java.util.Calendar
import java.util.TimeZone

/** Wall-clock reminders follow the device zone. DST gaps move forward by the gap. */
object ReminderTime {
    fun millis(date: String, minute: Int, zone: TimeZone = TimeZone.getDefault()): Long {
        require(Regex("\\d{4}-\\d{2}-\\d{2}").matches(date) && minute in 0..1439)
        val parts = date.split('-').map { it.toInt() }
        require(parts[0] in 1900..2100)
        val check = Calendar.getInstance(TimeZone.getTimeZone("UTC")).apply {
            clear()
            isLenient = false
            set(parts[0], parts[1] - 1, parts[2], 12, 0)
        }
        check.timeInMillis // Reject invalid dates before resolving DST in the device zone.
        return Calendar.getInstance(zone).apply {
            clear()
            set(parts[0], parts[1] - 1, parts[2], minute / 60, minute % 60)
        }.timeInMillis
    }

    fun shouldDeliver(target: Long, now: Long, delivered: Boolean): Boolean =
        !delivered && now >= target && now - target <= 24 * 60 * 60 * 1000L
}
