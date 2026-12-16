package com.orbpet.android.core

import org.json.JSONObject
import java.io.File
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

data class UserSettings(
    var skinId: String = CoreConstants.DEFAULT_BUILT_IN_SKIN_ID,
    var colorChip: String = ColorChip.ORIGINAL.id,
    var scale: Double = 0.72,
    var movementMode: String = MovementMode.ROAM.id,
    var paused: Boolean = false,
    var muted: Boolean = false,
    var remindersPaused: Boolean = false,
    var waterIntervalMin: Int = 45,
    var standupIntervalMin: Int = 60,
    var waterCountToday: Int = 0,
    var standupCountToday: Int = 0,
    var checkinDay: String = "",
    var waterSkippedDay: String = "",
    var standupSkippedDay: String = "",
    var bondScore: Int = 0
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("skinId", skinId)
        put("colorChip", colorChip)
        put("scale", scale)
        put("movementMode", movementMode)
        put("paused", paused)
        put("muted", muted)
        put("remindersPaused", remindersPaused)
        put("waterIntervalMin", waterIntervalMin)
        put("standupIntervalMin", standupIntervalMin)
        put("waterCountToday", waterCountToday)
        put("standupCountToday", standupCountToday)
        put("checkinDay", checkinDay)
        put("waterSkippedDay", waterSkippedDay)
        put("standupSkippedDay", standupSkippedDay)
        put("bondScore", bondScore)
    }

    companion object {
        private val DAY_FORMAT: DateTimeFormatter = DateTimeFormatter.ofPattern("yyyy-MM-dd")

        fun dayStamp(nowMs: Long, zoneId: ZoneId = ZoneId.systemDefault()): String {
            return Instant.ofEpochMilli(nowMs).atZone(zoneId).toLocalDate().format(DAY_FORMAT)
        }

        fun validIntervalMin(v: Int, fallback: Int): Int {
            return if (v in OrbPetPresets.reminderIntervalOptions) v else fallback
        }

        fun defaultSettings(nowMs: Long = System.currentTimeMillis()): UserSettings {
            return UserSettings(checkinDay = dayStamp(nowMs))
        }

        fun load(file: File, nowMs: Long = System.currentTimeMillis()): UserSettings {
            val def = defaultSettings(nowMs)
            if (!file.isFile) return def
            return runCatching {
                val obj = JSONObject(file.readText(Charsets.UTF_8))
                val skinId = obj.optString("skinId", def.skinId).ifBlank { def.skinId }
                val chip = ColorChip.parse(obj.optString("colorChip", def.colorChip)).id
                val rawScale = obj.optDouble("scale", def.scale)
                val scale = if (rawScale.isNaN() || rawScale < 0.35 || rawScale > 2.0) def.scale else rawScale
                val mode = MovementMode.parse(obj.optString("movementMode", def.movementMode)).id
                val waterInt = validIntervalMin(obj.optInt("waterIntervalMin", 45), 45)
                val standupInt = validIntervalMin(obj.optInt("standupIntervalMin", 60), 60)
                val waterCnt = obj.optInt("waterCountToday", 0).coerceAtLeast(0)
                val standupCnt = obj.optInt("standupCountToday", 0).coerceAtLeast(0)
                val bond = obj.optInt("bondScore", 0).coerceAtLeast(0)
                val day = obj.optString("checkinDay", def.checkinDay).ifBlank { def.checkinDay }

                UserSettings(
                    skinId = skinId,
                    colorChip = chip,
                    scale = scale,
                    movementMode = mode,
                    paused = obj.optBoolean("paused", false),
                    muted = obj.optBoolean("muted", false),
                    remindersPaused = obj.optBoolean("remindersPaused", false),
                    waterIntervalMin = waterInt,
                    standupIntervalMin = standupInt,
                    waterCountToday = waterCnt,
                    standupCountToday = standupCnt,
                    checkinDay = day,
                    waterSkippedDay = obj.optString("waterSkippedDay", ""),
                    standupSkippedDay = obj.optString("standupSkippedDay", ""),
                    bondScore = bond
                )
            }.getOrElse { def }
        }

        fun save(file: File, settings: UserSettings) {
            file.parentFile?.mkdirs()
            val tmp = File(file.parentFile, "${file.name}.tmp")
            tmp.writeText(settings.toJson().toString(2) + "\n", Charsets.UTF_8)
            if (!tmp.renameTo(file)) {
                file.writeText(tmp.readText(Charsets.UTF_8), Charsets.UTF_8)
                tmp.delete()
            }
        }
    }
}

class ReminderScheduler(
    var settings: UserSettings,
    nowMs: Long = System.currentTimeMillis(),
    private val zoneId: ZoneId = ZoneId.systemDefault()
) {
    var active: ReminderKind? = null
        private set
    var nextWaterAtMs: Long
        private set
    var nextStandupAtMs: Long
        private set

    init {
        syncToday(nowMs)
        nextWaterAtMs = nowMs + settings.waterIntervalMin * 60_000L
        nextStandupAtMs = nowMs + settings.standupIntervalMin * 60_000L
    }

    fun syncToday(nowMs: Long): Boolean {
        val today = UserSettings.dayStamp(nowMs, zoneId)
        if (settings.checkinDay != today) {
            settings.checkinDay = today
            settings.waterCountToday = 0
            settings.standupCountToday = 0
            return true
        }
        return false
    }

    fun checkDue(nowMs: Long): ReminderKind? {
        syncToday(nowMs)
        if (settings.remindersPaused || active != null) return null
        val today = UserSettings.dayStamp(nowMs, zoneId)
        if (settings.waterSkippedDay != today && nowMs >= nextWaterAtMs) {
            active = ReminderKind.WATER
            return ReminderKind.WATER
        }
        if (settings.standupSkippedDay != today && nowMs >= nextStandupAtMs) {
            active = ReminderKind.STANDUP
            return ReminderKind.STANDUP
        }
        return null
    }

    fun triggerNow(kind: ReminderKind, nowMs: Long = System.currentTimeMillis()) {
        syncToday(nowMs)
        active = kind
    }

    fun completeActive(nowMs: Long = System.currentTimeMillis()): ReminderKind? {
        syncToday(nowMs)
        val done = active ?: return null
        active = null
        if (done == ReminderKind.WATER) {
            settings.waterCountToday++
            nextWaterAtMs = nowMs + settings.waterIntervalMin * 60_000L
        } else {
            settings.standupCountToday++
            nextStandupAtMs = nowMs + settings.standupIntervalMin * 60_000L
        }
        return done
    }

    fun snoozeActive(nowMs: Long = System.currentTimeMillis(), snoozeMs: Long = 10 * 60_000L): ReminderKind? {
        val kind = active ?: return null
        active = null
        if (kind == ReminderKind.WATER) {
            nextWaterAtMs = nowMs + snoozeMs
        } else {
            nextStandupAtMs = nowMs + snoozeMs
        }
        return kind
    }

    fun skipToday(nowMs: Long = System.currentTimeMillis()): ReminderKind? {
        syncToday(nowMs)
        val kind = active ?: return null
        active = null
        val today = UserSettings.dayStamp(nowMs, zoneId)
        if (kind == ReminderKind.WATER) {
            settings.waterSkippedDay = today
            nextWaterAtMs = nowMs + settings.waterIntervalMin * 60_000L
        } else {
            settings.standupSkippedDay = today
            nextStandupAtMs = nowMs + settings.standupIntervalMin * 60_000L
        }
        return kind
    }

    fun setWaterInterval(mins: Int, nowMs: Long = System.currentTimeMillis()) {
        settings.waterIntervalMin = UserSettings.validIntervalMin(mins, 45)
        nextWaterAtMs = nowMs + settings.waterIntervalMin * 60_000L
    }

    fun setStandupInterval(mins: Int, nowMs: Long = System.currentTimeMillis()) {
        settings.standupIntervalMin = UserSettings.validIntervalMin(mins, 60)
        nextStandupAtMs = nowMs + settings.standupIntervalMin * 60_000L
    }

    fun setPaused(paused: Boolean) {
        settings.remindersPaused = paused
        if (paused) {
            active = null
        }
    }
}
