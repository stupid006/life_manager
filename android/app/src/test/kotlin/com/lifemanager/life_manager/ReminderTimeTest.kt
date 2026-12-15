package com.lifemanager.life_manager

import java.util.Calendar
import java.util.TimeZone
import org.junit.Assert.*
import org.junit.Test

class ReminderTimeTest {
    @Test fun wallClockFollowsZoneAndValidatesDates() {
        val utc = TimeZone.getTimeZone("UTC")
        val shanghai = TimeZone.getTimeZone("Asia/Shanghai")
        val a = ReminderTime.millis("2026-12-15", 540, utc)
        val b = ReminderTime.millis("2026-12-15", 540, shanghai)
        assertEquals(8 * 60 * 60 * 1000L, a - b)
        for ((date, minute) in listOf("2026-02-30" to 540, "2026-12-15" to -1,
                "2026-12-15" to 1440, "not-date" to 540)) {
            try { ReminderTime.millis(date, minute, utc); fail("Invalid input accepted") }
            catch (_: IllegalArgumentException) { }
        }
    }
    @Test fun dstGapMovesForwardAndDeliveryCannotBeEarlyOrDuplicate() {
        val zone = TimeZone.getTimeZone("America/New_York")
        val target = ReminderTime.millis("2026-03-08", 150, zone)
        val actual = Calendar.getInstance(zone).apply { timeInMillis = target }
        assertEquals(3, actual.get(Calendar.HOUR_OF_DAY))
        assertEquals(30, actual.get(Calendar.MINUTE))
        assertFalse(ReminderTime.shouldDeliver(target, target - 1, false))
        assertTrue(ReminderTime.shouldDeliver(target, target + 1000, false))
        assertFalse(ReminderTime.shouldDeliver(target, target, true))
        assertFalse(ReminderTime.shouldDeliver(target, target + 86400001, false))
    }
}
