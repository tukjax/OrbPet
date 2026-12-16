package com.orbpet.android.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.time.ZoneOffset
import java.time.ZonedDateTime

class ReminderSchedulerTest {
    @get:Rule
    val tempFolder = TemporaryFolder()

    @Test
    fun testReminderLifecycleAndRollover() {
        val baseTime = ZonedDateTime.of(2026, 12, 16, 10, 0, 0, 0, ZoneOffset.UTC).toInstant().toEpochMilli()
        val settings = UserSettings.defaultSettings(baseTime).apply {
            waterIntervalMin = 30
            standupIntervalMin = 60
        }
        val scheduler = ReminderScheduler(settings, baseTime, ZoneOffset.UTC)

        // Not due yet
        assertNull(scheduler.checkDue(baseTime + 10 * 60_000L))

        // Due at +30m
        assertEquals(ReminderKind.WATER, scheduler.checkDue(baseTime + 30 * 60_000L))

        // Snooze 10m
        assertEquals(ReminderKind.WATER, scheduler.snoozeActive(baseTime + 30 * 60_000L, 10 * 60_000L))
        assertNull(scheduler.active)
        assertNull(scheduler.checkDue(baseTime + 35 * 60_000L))
        assertEquals(ReminderKind.WATER, scheduler.checkDue(baseTime + 40 * 60_000L))

        // Complete
        assertEquals(ReminderKind.WATER, scheduler.completeActive(baseTime + 40 * 60_000L))
        assertEquals(1, scheduler.settings.waterCountToday)

        // Trigger standup and skip today
        scheduler.triggerNow(ReminderKind.STANDUP, baseTime + 41 * 60_000L)
        assertEquals(ReminderKind.STANDUP, scheduler.skipToday(baseTime + 41 * 60_000L))
        assertEquals(UserSettings.dayStamp(baseTime, ZoneOffset.UTC), scheduler.settings.standupSkippedDay)

        // Next day rollover resets counts
        val nextDay = ZonedDateTime.of(2026, 12, 17, 9, 0, 0, 0, ZoneOffset.UTC).toInstant().toEpochMilli()
        assertTrue(scheduler.syncToday(nextDay))
        assertEquals(0, scheduler.settings.waterCountToday)
        assertEquals(0, scheduler.settings.standupCountToday)
    }

    @Test
    fun testSettingsRoundTrip() {
        val file = File(tempFolder.root, "config.json")
        val now = 1_765_880_000_000L
        val original = UserSettings.defaultSettings(now).apply {
            skinId = "aurora_prism"
            colorChip = ColorChip.AURORA_BLUE.id
            scale = 0.95
            paused = true
            muted = true
            waterIntervalMin = 15
            standupIntervalMin = 90
            bondScore = 42
        }
        UserSettings.save(file, original)
        val loaded = UserSettings.load(file, now)
        assertEquals(original.skinId, loaded.skinId)
        assertEquals(original.colorChip, loaded.colorChip)
        assertEquals(original.scale, loaded.scale, 0.001)
        assertEquals(original.paused, loaded.paused)
        assertEquals(original.muted, loaded.muted)
        assertEquals(original.waterIntervalMin, loaded.waterIntervalMin)
        assertEquals(original.standupIntervalMin, loaded.standupIntervalMin)
        assertEquals(original.bondScore, loaded.bondScore)
    }
}
